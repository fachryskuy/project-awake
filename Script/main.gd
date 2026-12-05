extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const DRY_EYE_DAMAGE_PER_SECOND := 5.0
const DRYNESS_DAMAGE_THRESHOLD := 0.5
const SURVIVAL_SCORE_PER_SECOND := 1
const PLAYER_DIALOGUE_SCORE := 25
const AUTOSAVE_INTERVAL_SECONDS := 60.0
const MENU_SCENE := "res://Scene/main_menu.tscn"
const EATING_SCREEN_SCENE := preload("res://Scene/eating_screen.tscn")
const DIALOGUE_EPISODE_ONE := preload("res://Script/dialogue_episode_01.gd")

@onready var _breathing: BreathTargetSystem = $BreathingHUD
@onready var _typing: TypingSystem = $TypingSystem
@onready var _difficulty: DifficultyDirector = $DifficultyDirector
@onready var _game_over: Control = %GameOverOverlay
@onready var _game_over_score: Label = %GameOverScoreLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _dialogue_reader: DialogueReader = %DialogueBox
@onready var _background: Sprite2D = $"Background(PlaceHolder)"
@onready var _left_eye: EyeMechanic = $EyeSplit/LeftEye
@onready var _right_eye: EyeMechanic = $EyeSplit/RightEye
@onready var _eat_button: Button = $EatButton
@onready var _game_music: AudioStreamPlayer = $InGameMusic

var _background_origin: Vector2
var _score := 0
var _score_time_accumulator := 0.0
var _eating_screen: Control
var _autosave_timer := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_start_game_music()
	add_to_group("gameplay")
	get_viewport().size_changed.connect(_fit_background_to_viewport)
	_fit_background_to_viewport()
	_breathing.health_depleted.connect(_on_health_depleted)
	_typing.dialogue_succeeded.connect(_on_player_dialogue_succeeded)
	_typing.dialogue_failed.connect(_on_player_dialogue_failed)
	_update_score()

	var start_context := SaveManager.consume_start_context()
	var difficulty_id := GameManager.selected_difficulty
	var saved_data: Dictionary = start_context.get("data", {})
	if not saved_data.is_empty():
		var campaign: Dictionary = saved_data.get("campaign", {})
		difficulty_id = str(campaign.get("base_difficulty", difficulty_id))
	GameManager.set_selected_difficulty(difficulty_id)
	GameManager.start_game()
	_difficulty.set_base_difficulty(difficulty_id)
	_difficulty.start()
	_apply_difficulty()

	if str(start_context.get("mode", "")) == "resume":
		_restore_run(saved_data)
	SaveManager.begin_run_session()
	autosave_now()
	_start_episode_dialogue()


func _exit_tree() -> void:
	if SaveManager.is_run_session_active() and not _game_over.visible:
		autosave_now()


func _start_game_music() -> void:
	var stream := _game_music.stream as AudioStreamMP3
	if stream == null:
		push_error("Main: InGameMusic must use an MP3 audio stream.")
		return
	stream.loop = true
	_game_music.play()


func _process(delta: float) -> void:
	if SaveManager.is_run_session_active():
		_autosave_timer += delta
		if _autosave_timer >= AUTOSAVE_INTERVAL_SECONDS:
			_autosave_timer = 0.0
			autosave_now()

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

	var left_dryness := _left_eye.get_dryness_ratio()
	var right_dryness := _right_eye.get_dryness_ratio()
	var dry_eye_damage_scale := 0.0
	if left_dryness >= DRYNESS_DAMAGE_THRESHOLD:
		dry_eye_damage_scale += left_dryness
	if right_dryness >= DRYNESS_DAMAGE_THRESHOLD:
		dry_eye_damage_scale += right_dryness
	if dry_eye_damage_scale > 0.0:
		_breathing.apply_damage(DRY_EYE_DAMAGE_PER_SECOND * dry_eye_damage_scale * delta)

	_apply_difficulty()


func _fit_background_to_viewport() -> void:
	var viewport_size := get_viewport_rect().size
	var texture_size := _background.texture.get_size()
	var scale_factor := maxf(
		(viewport_size.x + BACKGROUND_PARALLAX_DISTANCE) / texture_size.x,
		viewport_size.y / texture_size.y
	)
	_background.scale = Vector2.ONE * scale_factor
	_background_origin = viewport_size * 0.5
	_background.position = _background_origin


func _unhandled_input(event: InputEvent) -> void:
	if _eating_screen != null or _dialogue_reader.is_active():
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return

	if event.keycode == KEY_F12:
		_start_episode_dialogue()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_return_to_menu()


func _open_eating_screen() -> void:
	if _game_over.visible or _eating_screen != null:
		return

	var screen := EATING_SCREEN_SCENE.instantiate() as Control
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.connect("return_to_game", _on_eating_screen_returned)
	_eating_screen = screen
	_dialogue_reader.set_process_unhandled_input(false)
	_typing.set_process_unhandled_key_input(false)
	if _typing.is_active():
		_typing.set_process(false)
	add_child(screen)


func _on_eating_screen_returned() -> void:
	if _eating_screen == null:
		return

	_eating_screen.queue_free()
	_eating_screen = null
	_dialogue_reader.set_process_unhandled_input(true)
	_typing.set_process_unhandled_key_input(true)
	if _typing.is_active():
		_typing.set_process(true)
	if _game_over.visible:
		get_tree().paused = true
	autosave_now()


func _input(event: InputEvent) -> void:
	if _eating_screen != null:
		return
	if not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _eat_button.get_global_rect().has_point(mouse_event.position):
		if _left_eye.is_point_open(mouse_event.position):
			_open_eating_screen()
			get_viewport().set_input_as_handled()
		return
	if (
		not _left_eye.is_point_open(mouse_event.position)
		and not _right_eye.is_point_open(mouse_event.position)
	):
		return
	if _breathing.try_hit_target(mouse_event.position):
		get_viewport().set_input_as_handled()


func _on_player_dialogue_succeeded(_index: int) -> void:
	_difficulty.record_dialogue_result(true)
	SaveManager.record_dialogue_outcome(true)
	_score += PLAYER_DIALOGUE_SCORE
	_update_score()


func _on_player_dialogue_failed(_index: int, _reason: String) -> void:
	_difficulty.record_dialogue_result(false)
	SaveManager.record_dialogue_outcome(false)


func _start_episode_dialogue() -> void:
	_dialogue_reader.start_dialogue(DIALOGUE_EPISODE_ONE.LINES)


func _update_score() -> void:
	_score_label.text = "SCORE %d" % _score
	_game_over_score.text = "Score: %d" % _score


func _on_health_depleted() -> void:
	_breathing.visible = false
	_update_score()
	_game_over.visible = true
	var snapshot := _build_run_snapshot()
	snapshot["status"] = SaveManager.RUN_GAME_OVER
	SaveManager.finish_run(snapshot)
	if _eating_screen == null:
		get_tree().paused = true


func _on_retry_pressed() -> void:
	get_tree().paused = false
	SaveManager.prepare_retry()
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	_return_to_menu()


func _apply_difficulty() -> void:
	if _difficulty == null:
		return
	_left_eye.set_dryness_multiplier(_difficulty.get_effective_eye_dryness_accumulation_multiplier())
	_left_eye.set_recovery_multiplier(_difficulty.get_effective_eye_dryness_recovery_multiplier())
	_right_eye.set_dryness_multiplier(_difficulty.get_effective_eye_dryness_accumulation_multiplier())
	_right_eye.set_recovery_multiplier(_difficulty.get_effective_eye_dryness_recovery_multiplier())


func _build_run_snapshot() -> Dictionary:
	return {
		"status": SaveManager.RUN_ACTIVE,
		"score": _score,
		"survival_time": _difficulty.get_survival_time(),
		"adaptive_difficulty_state": _difficulty.get_save_state(),
		"gameplay_state": {
			"score_time_accumulator": _score_time_accumulator,
			"health": _breathing.health,
			"eyes": [_left_eye.get_dryness_ratio(), _right_eye.get_dryness_ratio()],
		},
	}


func _restore_run(data: Dictionary) -> void:
	var run: Dictionary = data.get("run", {})
	if run.is_empty():
		return
	var gameplay: Dictionary = run.get("gameplay_state", {})
	_score = maxi(int(run.get("score", 0)), 0)
	_score_time_accumulator = maxf(float(gameplay.get("score_time_accumulator", 0.0)), 0.0)
	_difficulty.restore_save_state(run.get("adaptive_difficulty_state", {}))
	var health := float(gameplay.get("health", run.get("hp", _breathing.health)))
	if is_instance_valid(_breathing):
		_breathing.restore_save_state({"health": health})
	var eyes: Array = gameplay.get("eyes", [])
	if eyes.size() > 0:
		_left_eye.dryness = clampf(float(eyes[0]) * 100.0, 0.0, 100.0)
	if eyes.size() > 1:
		_right_eye.dryness = clampf(float(eyes[1]) * 100.0, 0.0, 100.0)
	_update_score()


func autosave_now() -> bool:
	if not SaveManager.is_run_session_active():
		return false
	return SaveManager.save_run(_build_run_snapshot())


func _return_to_menu() -> void:
	if SaveManager.is_run_session_active():
		autosave_now()
		SaveManager.end_run_session()
	get_tree().paused = false
	GameManager.return_to_menu()
	get_tree().change_scene_to_file(MENU_SCENE)
