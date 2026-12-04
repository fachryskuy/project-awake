extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const SURVIVAL_SCORE_PER_SECOND := 1
const FOOD_REQUEST_SCORE := 25
const AUTOSAVE_INTERVAL_SECONDS := 60.0
const MENU_SCENE := "res://Scene/main_menu.tscn"
const EATING_SCREEN_SCENE := preload("res://eating_system/eating_screen.tscn")

@export_group("Typing Integration")
@export var typing_drain_multiplier: float = 1.5

@onready var _breathing: BreathingSystem = $BreathingHUD
@onready var _health: HealthSystem = $HealthSystem
@onready var _typing: TypingSystem = $TypingSystem
@onready var _scheduler: RequestScheduler = $RequestScheduler
@onready var _difficulty: DifficultyDirector = $DifficultyDirector
@onready var _game_over: Control = %GameOverOverlay
@onready var _game_over_score: Label = %GameOverScoreLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _background: Sprite2D = $"Background(PlaceHolder)"
@onready var _left_eye: EyeMechanic = $EyeSplit/LeftEye
@onready var _right_eye: EyeMechanic = $EyeSplit/RightEye

var _background_origin: Vector2
var _score := 0
var _score_time_accumulator := 0.0
var _typing_drain_active := false
var _eating_screen: Control
var _autosave_timer := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_to_group("gameplay")
	_background_origin = _background.position
	_connect_signals()
	_update_score()

	var start_context := SaveManager.consume_start_context()
	var saved_data: Dictionary = start_context.get("data", {})
	var resume := str(start_context.get("mode", "")) == "resume"
	var difficulty_id := GameManager.selected_difficulty
	if not saved_data.is_empty():
		var campaign: Dictionary = saved_data.get("campaign", {})
		difficulty_id = str(campaign.get("base_difficulty", difficulty_id))
	GameManager.set_selected_difficulty(difficulty_id)

	GameManager.start_game()
	_difficulty.set_base_difficulty(difficulty_id)
	_health.start()
	_difficulty.start()
	_apply_difficulty()
	_scheduler.start()
	if resume:
		_restore_run(saved_data)
	else:
		_reset_input_state()
	_apply_difficulty()
	_update_score()

	SaveManager.begin_run_session()
	autosave_now()


func _exit_tree() -> void:
	if GameManager.state_changed.is_connected(_on_game_state_changed):
		GameManager.state_changed.disconnect(_on_game_state_changed)
	if SaveManager.is_run_session_active() and GameManager.is_playing():
		autosave_now()


func _connect_signals() -> void:
	if not _health.health_changed.is_connected(_on_health_changed):
		_health.health_changed.connect(_on_health_changed)
	if not _health.health_depleted.is_connected(_on_health_depleted):
		_health.health_depleted.connect(_on_health_depleted)
	if not _typing.request_started.is_connected(_on_typing_request_started):
		_typing.request_started.connect(_on_typing_request_started)
	if not _typing.request_succeeded.is_connected(_on_food_request_succeeded):
		_typing.request_succeeded.connect(_on_food_request_succeeded)
	if not _typing.request_failed.is_connected(_on_food_request_failed):
		_typing.request_failed.connect(_on_food_request_failed)
	if not _typing.idle_entered.is_connected(_on_typing_idle):
		_typing.idle_entered.connect(_on_typing_idle)
	if not _difficulty.difficulty_changed.is_connected(_on_difficulty_changed):
		_difficulty.difficulty_changed.connect(_on_difficulty_changed)
	if not GameManager.state_changed.is_connected(_on_game_state_changed):
		GameManager.state_changed.connect(_on_game_state_changed)


func _process(delta: float) -> void:
	if _eating_screen != null or not GameManager.is_playing():
		return

	if SaveManager.is_run_session_active():
		_autosave_timer += delta
		if _autosave_timer >= AUTOSAVE_INTERVAL_SECONDS:
			_autosave_timer = 0.0
			autosave_now()

	_health.set_oxygen_depleted(_breathing.oxygen <= 0.0)
	_health.set_eye_dryness(maxf(_left_eye.get_dryness_ratio(), _right_eye.get_dryness_ratio()))
	_difficulty.update_vitals(
		_health.health / maxf(_health.max_health, 0.001),
		_breathing.oxygen / maxf(_breathing.max_oxygen, 0.001)
	)

	_score_time_accumulator += delta
	var elapsed_seconds := int(_score_time_accumulator)
	if elapsed_seconds > 0:
		_score += elapsed_seconds * SURVIVAL_SCORE_PER_SECOND
		_score_time_accumulator -= elapsed_seconds
		_update_score()

	var viewport_width := get_viewport_rect().size.x
	var mouse_x := clampf(get_viewport().get_mouse_position().x, 0.0, viewport_width)
	var horizontal_offset := (0.5 - mouse_x / viewport_width) * BACKGROUND_PARALLAX_DISTANCE
	var target_x := _background_origin.x + horizontal_offset
	_background.position.x = lerpf(_background.position.x, target_x, 1.0 - exp(-10.0 * delta))


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_return_to_menu()
	elif event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		_open_eating_screen()


func _open_eating_screen() -> void:
	if _eating_screen != null or not GameManager.is_playing():
		return

	var screen := EATING_SCREEN_SCENE.instantiate() as Control
	screen.connect("return_to_game", _on_eating_screen_returned)
	_eating_screen = screen
	add_child(screen)
	# Keep the tree running so eating-world physics (food gravity, jaw) works.
	_suspend_gameplay()


func _on_eating_screen_returned() -> void:
	if _eating_screen == null:
		return

	_eating_screen.queue_free()
	_eating_screen = null
	_resume_gameplay()
	if GameManager.is_playing():
		autosave_now()


func _suspend_gameplay() -> void:
	_breathing.set_process(false)
	_health.set_process(false)
	_difficulty.set_process(false)
	_left_eye.set_process(false)
	_right_eye.set_process(false)
	_scheduler.set_paused(true)
	if _typing.is_active():
		_typing.set_process(false)


func _resume_gameplay() -> void:
	_breathing.set_process(true)
	_health.set_process(true)
	_difficulty.set_process(true)
	_left_eye.set_process(true)
	_right_eye.set_process(true)
	_scheduler.set_paused(false)
	if _typing.is_active():
		_typing.set_process(true)


# Future mechanics (typing, eating) scale oxygen drain through this.
func set_drain_multiplier(multiplier: float) -> void:
	_breathing.set_drain_multiplier(multiplier)


func _on_typing_request_started(_index: int, _text: String) -> void:
	_typing_drain_active = true
	_difficulty.set_challenge_active(true)
	_apply_difficulty()


func _on_typing_idle() -> void:
	_typing_drain_active = false
	_difficulty.set_challenge_active(false)
	_apply_difficulty()
	if GameManager.is_playing():
		autosave_now()


func _on_food_request_succeeded(_index: int) -> void:
	_difficulty.record_request_result(true)
	SaveManager.record_request_outcome(true)
	_score += FOOD_REQUEST_SCORE
	_update_score()


func _on_food_request_failed(_index: int, _reason: String) -> void:
	_difficulty.record_request_result(false)
	SaveManager.record_request_outcome(false)


func _on_difficulty_changed(_score: float, _phase: int) -> void:
	_apply_difficulty()


func _apply_difficulty() -> void:
	if _difficulty == null:
		return
	var drain_multiplier := _difficulty.get_effective_oxygen_drain_multiplier()
	if _typing_drain_active:
		drain_multiplier *= typing_drain_multiplier
	_breathing.set_drain_multiplier(drain_multiplier)
	_breathing.set_refill_multiplier(_difficulty.get_effective_oxygen_refill_multiplier())
	_scheduler.set_interval_multiplier(_difficulty.get_effective_request_interval_multiplier())
	_scheduler.set_recovery_multiplier(_difficulty.get_effective_recovery_multiplier())
	var eye_dryness_multiplier := _difficulty.get_effective_eye_dryness_accumulation_multiplier()
	var eye_recovery_multiplier := _difficulty.get_effective_eye_dryness_recovery_multiplier()
	_left_eye.set_dryness_multiplier(eye_dryness_multiplier)
	_left_eye.set_recovery_multiplier(eye_recovery_multiplier)
	_right_eye.set_dryness_multiplier(eye_dryness_multiplier)
	_right_eye.set_recovery_multiplier(eye_recovery_multiplier)
	_health.set_damage_multiplier(_difficulty.get_effective_hp_damage_multiplier())


func _update_score() -> void:
	_score_label.text = "SCORE %d" % _score
	_game_over_score.text = "Score: %d" % _score


func _restore_run(data: Dictionary) -> void:
	var run: Dictionary = data.get("run", {})
	if run.is_empty():
		return
	var gameplay: Dictionary = run.get("gameplay_state", {})

	_difficulty.restore_save_state(run.get("adaptive_difficulty_state", {}))
	_health.restore_save_state(
		gameplay.get("health", {"health": run.get("hp", _health.starting_health)})
	)
	_breathing.restore_save_state(
		gameplay.get("breathing", {"oxygen": run.get("oxygen", _breathing.starting_oxygen)})
	)

	var eyes: Array = gameplay.get("eyes", [])
	if eyes.size() > 0:
		_left_eye.restore_save_state(eyes[0])
	if eyes.size() > 1:
		_right_eye.restore_save_state(eyes[1])

	_score = maxi(int(run.get("score", 0)), 0)
	_score_time_accumulator = maxf(
		float(gameplay.get("score_time_accumulator", 0.0)), 0.0
	)
	_typing_drain_active = bool(gameplay.get("typing_drain_active", false))
	_typing.restore_save_state(gameplay.get("typing", {}))
	_scheduler.restore_save_state(gameplay.get("scheduler", {}))
	_difficulty.set_challenge_active(_typing_drain_active)


func _reset_input_state() -> void:
	_breathing.restore_save_state({"oxygen": _breathing.oxygen})


func _build_run_snapshot() -> Dictionary:
	return {
		"status": SaveManager.RUN_ACTIVE,
		"hp": _health.health,
		"max_hp": _health.max_health,
		"oxygen": _breathing.oxygen,
		"max_oxygen": _breathing.max_oxygen,
		"score": _score,
		"survival_time": _difficulty.get_survival_time(),
		"adaptive_difficulty_state": _difficulty.get_save_state(),
		"gameplay_state": {
			"score_time_accumulator": _score_time_accumulator,
			"typing_drain_active": _typing_drain_active,
			"health": _health.get_save_state(),
			"breathing": _breathing.get_save_state(),
			"eyes": [_left_eye.get_save_state(), _right_eye.get_save_state()],
			"typing": _typing.get_save_state(),
			"scheduler": _scheduler.get_save_state(),
		},
	}


func autosave_now() -> bool:
	if not SaveManager.is_run_session_active():
		return false
	return SaveManager.save_run(_build_run_snapshot())


func _on_game_state_changed(new_state: int, _previous_state: int) -> void:
	match new_state:
		GameManager.State.PLAYING:
			_game_over.visible = false
			_breathing.visible = true
		GameManager.State.PAUSED:
			autosave_now()
		GameManager.State.GAME_OVER:
			var snapshot := _build_run_snapshot()
			snapshot["status"] = SaveManager.RUN_GAME_OVER
			SaveManager.finish_run(snapshot)
			_stop_gameplay()
			_update_score()
			_game_over.visible = true
			_breathing.visible = false
		GameManager.State.TRANSITION:
			_stop_gameplay()


func _stop_gameplay() -> void:
	_difficulty.stop()
	_scheduler.stop()
	_typing.cancel_request()
	_typing_drain_active = false
	_difficulty.set_challenge_active(false)
	_breathing.stop()
	_health.stop()
	_breathing.set_drain_multiplier(1.0)
	_breathing.set_refill_multiplier(1.0)
	_left_eye.set_dryness_multiplier(1.0)
	_left_eye.set_recovery_multiplier(1.0)
	_right_eye.set_dryness_multiplier(1.0)
	_right_eye.set_recovery_multiplier(1.0)
	_health.set_damage_multiplier(1.0)


func _on_health_changed(current: float, maximum: float) -> void:
	_breathing.set_health_display(current, maximum)


func _on_health_depleted() -> void:
	GameManager.game_over()


func _on_retry_pressed() -> void:
	SaveManager.prepare_retry()
	GameManager.restart_game()
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	_return_to_menu()


func _return_to_menu() -> void:
	if SaveManager.is_run_session_active() and GameManager.is_playing():
		autosave_now()
	SaveManager.end_run_session()
	GameManager.return_to_menu()
	get_tree().change_scene_to_file(MENU_SCENE)
