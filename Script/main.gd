extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const SURVIVAL_SCORE_PER_SECOND := 1
const PLAYER_DIALOGUE_SCORE := 25
const AUTOSAVE_INTERVAL_SECONDS := 60.0
const MENU_SCENE := "res://Scene/main_menu.tscn"
const EATING_SCREEN_SCENE := preload("res://eating_system/eating_screen.tscn")
const LEVEL_DEFINITIONS := [
	preload("res://Script/dialogue_episode_01.gd"),
	preload("res://Script/dialogue_episode_02.gd"),
]

@onready var _breathing: BreathTargetSystem = $BreathingHUD
@onready var _health: HealthSystem = $HealthSystem
@onready var _typing: TypingSystem = $TypingSystem
@onready var _difficulty: DifficultyDirector = $DifficultyDirector
@onready var _game_over: Control = %GameOverOverlay
@onready var _game_over_title: Label = $GameOverOverlay/CenterContainer/VBox/Title
@onready var _game_over_score: Label = %GameOverScoreLabel
@onready var _next_level_button: Button = $GameOverOverlay/CenterContainer/VBox/RetryButton
@onready var _score_label: Label = %ScoreLabel
@onready var _dialogue_reader: DialogueReader = %DialogueBox
@onready var _background: Sprite2D = $"Background(PlaceHolder)"
@onready var _level_character: Sprite2D = $"Background(PlaceHolder)/LevelCharacter"
@onready var _left_eye: EyeMechanic = $EyeSplit/LeftEye
@onready var _right_eye: EyeMechanic = $EyeSplit/RightEye
@onready var _eat_button: Button = $EatButton
@onready var _game_music: AudioStreamPlayer = $InGameMusic

var _background_origin: Vector2
var _score := 0
var _score_time_accumulator := 0.0
var _current_level := 1
var _level_definition: LevelDefinition
var _stomach_progress := 0.0
var _dialogue_finished := false
var _level_completed := false
var _eating_screen: Control
var _autosave_timer := 0.0
var _was_hp_critical := false
var _was_eye_critical := false
var _game_over_sfx_played := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_start_game_music()
	add_to_group("gameplay")
	get_viewport().size_changed.connect(_fit_background_to_viewport)
	_fit_background_to_viewport()
	_connect_signals()
	_setup_ui_audio()
	_update_score()

	var start_context := SaveManager.consume_start_context()
	var saved_data: Dictionary = start_context.get("data", {})
	var resume := str(start_context.get("mode", "")) == "resume"
	var campaign: Dictionary = saved_data.get("campaign", {})
	var difficulty_id := GameManager.selected_difficulty
	_current_level = int(campaign.get("current_level", 1))
	if not saved_data.is_empty():
		difficulty_id = str(campaign.get("base_difficulty", difficulty_id))
	GameManager.set_selected_difficulty(difficulty_id)

	GameManager.start_game()
	_difficulty.set_base_difficulty(difficulty_id)
	_health.start()
	_difficulty.start()
	_breathing.start()
	_apply_difficulty()
	if resume:
		_restore_run(saved_data)
	_apply_difficulty()
	_update_score()

	if LEVEL_DEFINITIONS.is_empty():
		push_error("Main: no level definitions are registered.")
		return
	_current_level = clampi(_current_level, 1, LEVEL_DEFINITIONS.size())
	_level_definition = LEVEL_DEFINITIONS[_current_level - 1].new() as LevelDefinition
	if _level_definition == null:
		push_error("Main: level %d does not extend LevelDefinition." % _current_level)
		return
	_level_character.texture = _level_definition.get_character_art()
	_level_character.visible = _level_character.texture != null

	SaveManager.begin_run_session()
	autosave_now()
	if _dialogue_finished:
		_try_complete_level()
	else:
		_start_level_dialogue()


func _exit_tree() -> void:
	if GameManager.state_changed.is_connected(_on_game_state_changed):
		GameManager.state_changed.disconnect(_on_game_state_changed)
	if SaveManager.is_run_session_active() and GameManager.is_playing():
		autosave_now()


func _start_game_music() -> void:
	if _game_music == null or _game_music.stream == null:
		return
	var stream := _game_music.stream as AudioStreamMP3
	if stream != null:
		stream.loop = true
	_game_music.play()


func _fit_background_to_viewport() -> void:
	if _background == null or _background.texture == null:
		return
	var viewport_size := get_viewport_rect().size
	var texture_size := _background.texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var scale_factor := maxf(
		(viewport_size.x + BACKGROUND_PARALLAX_DISTANCE) / texture_size.x,
		viewport_size.y / texture_size.y
	)
	_background.scale = Vector2.ONE * scale_factor
	_background_origin = viewport_size * 0.5
	_background.position = _background_origin


func _connect_signals() -> void:
	if not _health.health_changed.is_connected(_on_health_changed):
		_health.health_changed.connect(_on_health_changed)
	if not _health.health_depleted.is_connected(_on_health_depleted):
		_health.health_depleted.connect(_on_health_depleted)
	if not _breathing.target_hit.is_connected(_on_breath_target_hit):
		_breathing.target_hit.connect(_on_breath_target_hit)
	if not _breathing.target_missed.is_connected(_on_breath_target_missed):
		_breathing.target_missed.connect(_on_breath_target_missed)
	if not _left_eye.eye_open_state_changed.is_connected(_on_eye_open_state_changed):
		_left_eye.eye_open_state_changed.connect(_on_eye_open_state_changed)
	if not _right_eye.eye_open_state_changed.is_connected(_on_eye_open_state_changed):
		_right_eye.eye_open_state_changed.connect(_on_eye_open_state_changed)
	if not _typing.dialogue_started.is_connected(_on_player_dialogue_started):
		_typing.dialogue_started.connect(_on_player_dialogue_started)
	if not _typing.dialogue_succeeded.is_connected(_on_player_dialogue_succeeded):
		_typing.dialogue_succeeded.connect(_on_player_dialogue_succeeded)
	if not _typing.dialogue_failed.is_connected(_on_player_dialogue_failed):
		_typing.dialogue_failed.connect(_on_player_dialogue_failed)
	if not _typing.idle_entered.is_connected(_on_typing_idle):
		_typing.idle_entered.connect(_on_typing_idle)
	if not _dialogue_reader.dialogue_finished.is_connected(_on_dialogue_finished):
		_dialogue_reader.dialogue_finished.connect(_on_dialogue_finished)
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

	_health.set_oxygen_depleted(false)
	_health.set_eye_dryness(maxf(_left_eye.get_dryness_ratio(), _right_eye.get_dryness_ratio()))
	var eye_critical := _health.is_eye_critical()
	if eye_critical and not _was_eye_critical:
		AudioManager.play_sfx("eye_dryness_critical")
	_was_eye_critical = eye_critical
	_difficulty.update_vitals(
		_health.health / maxf(_health.max_health, 0.001),
		1.0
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


func _input(event: InputEvent) -> void:
	if _eating_screen != null or not GameManager.is_playing():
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


func _unhandled_input(event: InputEvent) -> void:
	if _eating_screen != null or _dialogue_reader.is_active():
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_return_to_menu()
	elif event.keycode == KEY_E:
		get_viewport().set_input_as_handled()
		_open_eating_screen()
	elif event.keycode == KEY_F12:
		get_viewport().set_input_as_handled()
		_start_level_dialogue()


func _open_eating_screen() -> void:
	if _eating_screen != null or not GameManager.is_playing() or _stomach_progress >= 100.0:
		return

	AudioManager.stop_gameplay_sfx()
	AudioManager.play_sfx("ui_click")
	var screen := EATING_SCREEN_SCENE.instantiate() as Control
	screen.connect("return_to_game", _on_eating_screen_returned)
	if screen.has_signal("stomach_progress_changed"):
		screen.connect("stomach_progress_changed", _on_stomach_progress_changed)
	_eating_screen = screen
	add_child(screen)
	if screen.has_method("set_stomach_progress"):
		screen.call("set_stomach_progress", _stomach_progress)
	# Keep the tree running so eating-world physics (food gravity, jaw) works.
	_suspend_gameplay()


func _on_eating_screen_returned() -> void:
	if _eating_screen == null:
		return

	_eating_screen.queue_free()
	_eating_screen = null
	AudioManager.stop_gameplay_sfx()
	_resume_gameplay()
	if GameManager.is_playing():
		autosave_now()
		_try_complete_level()


func _on_stomach_progress_changed(value: float) -> void:
	_stomach_progress = clampf(value, 0.0, 100.0)
	if _stomach_progress >= 100.0 and _eating_screen != null:
		if _eating_screen.has_method("close_screen"):
			_eating_screen.call("close_screen")
	else:
		_try_complete_level()


func _suspend_gameplay() -> void:
	_breathing.set_process(false)
	_health.set_process(false)
	_difficulty.set_process(false)
	_left_eye.set_process(false)
	_right_eye.set_process(false)
	_dialogue_reader.set_process(false)
	_dialogue_reader.set_process_unhandled_input(false)
	_typing.set_process_unhandled_key_input(false)
	if _typing.is_active():
		_typing.set_process(false)


func _resume_gameplay() -> void:
	_breathing.set_process(true)
	_health.set_process(true)
	_difficulty.set_process(true)
	_left_eye.set_process(true)
	_right_eye.set_process(true)
	_dialogue_reader.set_process(true)
	_dialogue_reader.set_process_unhandled_input(true)
	_typing.set_process_unhandled_key_input(true)
	if _typing.is_active():
		_typing.set_process(true)


func _setup_ui_audio() -> void:
	AudioManager.attach_ui_button_sounds(_eat_button, "")
	AudioManager.attach_ui_button_sounds(_next_level_button, "ui_confirm")
	var menu_btn := get_node_or_null("GameOverOverlay/CenterContainer/VBox/MenuButton") as BaseButton
	if menu_btn != null:
		AudioManager.attach_ui_button_sounds(menu_btn, "ui_cancel")


func _on_breath_target_hit() -> void:
	var hp_ratio := _health.health / maxf(_health.max_health, 0.001)
	AudioManager.play_breath_hit(hp_ratio <= 0.35)


func _on_breath_target_missed(damage: float) -> void:
	AudioManager.play_sfx("breath_miss_gasp")
	AudioManager.play_sfx("damage_hit")
	_health.apply_damage(damage * _health.get_damage_multiplier())


func _on_eye_open_state_changed(is_open: bool) -> void:
	if GameManager.is_playing() and _eating_screen == null:
		AudioManager.play_eye_blink(is_open)


func _on_player_dialogue_started(_index: int, _text: String) -> void:
	AudioManager.play_sfx("type_request_appear")
	_difficulty.set_challenge_active(true)
	_apply_difficulty()


func _on_typing_idle() -> void:
	_difficulty.set_challenge_active(false)
	_apply_difficulty()
	if GameManager.is_playing():
		autosave_now()


func _on_player_dialogue_succeeded(_index: int) -> void:
	AudioManager.play_sfx("type_request_success")
	_difficulty.record_dialogue_result(true)
	SaveManager.record_dialogue_outcome(true)
	_score += PLAYER_DIALOGUE_SCORE
	_update_score()


func _on_player_dialogue_failed(_index: int, _reason: String) -> void:
	AudioManager.play_sfx("type_request_fail")
	_difficulty.record_dialogue_result(false)
	SaveManager.record_dialogue_outcome(false)


func _start_level_dialogue() -> void:
	if _level_definition == null:
		return
	_dialogue_reader.start_dialogue(
		_level_definition.get_dialogue_lines(),
		_level_definition.get_character_portrait()
	)


func _on_dialogue_finished() -> void:
	_dialogue_finished = true
	if GameManager.is_playing():
		autosave_now()
	_try_complete_level()


func _try_complete_level() -> void:
	if (
		_level_completed
		or not GameManager.is_playing()
		or not _dialogue_finished
		or _stomach_progress < 100.0
	):
		return
	if _eating_screen != null:
		if _eating_screen.has_method("close_screen"):
			_eating_screen.call("close_screen")
		return
	_complete_level()


func _complete_level() -> void:
	if _level_completed or not GameManager.is_playing():
		return
	_level_completed = true
	_stop_gameplay()
	_breathing.visible = false
	var has_next_level := _current_level < LEVEL_DEFINITIONS.size()
	var next_level := _current_level + 1 if has_next_level else 0
	var saved := SaveManager.complete_level(
		_build_run_snapshot(),
		_current_level,
		next_level
	)
	var title_color := Color(0.35, 0.9, 0.62, 1.0)
	if not saved:
		_game_over_title.text = "SAVE FAILED"
		title_color = Color(0.976, 0.443, 0.443, 1.0)
		_next_level_button.hide()
		push_error("Main: could not save level completion: %s" % SaveManager.last_error)
	else:
		_game_over_title.text = (
			"GAME COMPLETE!"
			if not has_next_level
			else "%s COMPLETE!" % _level_definition.get_level_name().to_upper()
		)
		if has_next_level:
			_next_level_button.text = "NEXT LEVEL"
			_next_level_button.show()
		else:
			_next_level_button.hide()
	_game_over_title.add_theme_color_override("font_color", title_color)
	_game_over.visible = true
	_update_score()
	GameManager.game_over()


func _on_difficulty_changed(_score: float, _phase: int) -> void:
	_apply_difficulty()


func _apply_difficulty() -> void:
	if _difficulty == null:
		return
	_breathing.set_interval_multiplier(_difficulty.get_effective_request_interval_multiplier())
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

	_current_level = int(gameplay.get("current_level", _current_level))
	_stomach_progress = clampf(float(gameplay.get("stomach_progress", 0.0)), 0.0, 100.0)
	_dialogue_finished = bool(gameplay.get("dialogue_finished", false))
	_difficulty.restore_save_state(run.get("adaptive_difficulty_state", {}))
	_health.restore_save_state(
		gameplay.get("health", {"health": run.get("hp", _health.starting_health)})
	)
	_breathing.restore_save_state(gameplay.get("breathing", {}))

	var eyes: Array = gameplay.get("eyes", [])
	if eyes.size() > 0 and eyes[0] is Dictionary:
		_left_eye.restore_save_state(eyes[0])
	if eyes.size() > 1 and eyes[1] is Dictionary:
		_right_eye.restore_save_state(eyes[1])

	_score = maxi(int(run.get("score", 0)), 0)
	_score_time_accumulator = maxf(
		float(gameplay.get("score_time_accumulator", 0.0)), 0.0
	)


func _build_run_snapshot() -> Dictionary:
	return {
		"status": SaveManager.RUN_ACTIVE,
		"hp": _health.health,
		"max_hp": _health.max_health,
		"oxygen": 100.0,
		"max_oxygen": 100.0,
		"score": _score,
		"survival_time": _difficulty.get_survival_time(),
		"adaptive_difficulty_state": _difficulty.get_save_state(),
		"gameplay_state": {
			"current_level": _current_level,
			"score_time_accumulator": _score_time_accumulator,
			"stomach_progress": _stomach_progress,
			"dialogue_finished": _dialogue_finished,
			"health": _health.get_save_state(),
			"breathing": _breathing.get_save_state(),
			"eyes": [_left_eye.get_save_state(), _right_eye.get_save_state()],
			"typing": _typing.get_save_state(),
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
			AudioManager.stop_gameplay_sfx()
			autosave_now()
		GameManager.State.GAME_OVER:
			AudioManager.stop_gameplay_sfx()
			if not _level_completed:
				if not _game_over_sfx_played:
					_game_over_sfx_played = true
					if _game_music != null and _game_music.playing:
						_game_music.stop()
					AudioManager.play_sfx("game_over")
				var snapshot := _build_run_snapshot()
				snapshot["status"] = SaveManager.RUN_GAME_OVER
				SaveManager.finish_run(snapshot)
				_stop_gameplay()
				_update_score()
				_game_over_title.text = "GAME OVER"
				_game_over_title.add_theme_color_override(
					"font_color", Color(0.976471, 0.443137, 0.443137, 1)
				)
				_next_level_button.text = "Retry"
				_next_level_button.show()
				_game_over.visible = true
				_breathing.visible = false
		GameManager.State.TRANSITION:
			AudioManager.stop_gameplay_sfx()
			_stop_gameplay()


func _stop_gameplay() -> void:
	_difficulty.stop()
	_typing.cancel_dialogue()
	_difficulty.set_challenge_active(false)
	_breathing.stop()
	_health.stop()
	_breathing.set_interval_multiplier(1.0)
	_left_eye.set_dryness_multiplier(1.0)
	_left_eye.set_recovery_multiplier(1.0)
	_right_eye.set_dryness_multiplier(1.0)
	_right_eye.set_recovery_multiplier(1.0)
	_health.set_damage_multiplier(1.0)


func _on_health_changed(current: float, maximum: float) -> void:
	_breathing.set_health_display(current, maximum)
	var ratio := current / maxf(maximum, 0.001)
	var hp_critical := current > 0.0 and ratio <= 0.25
	if hp_critical and not _was_hp_critical:
		AudioManager.play_sfx("critical_hp")
	_was_hp_critical = hp_critical


func _on_health_depleted() -> void:
	GameManager.game_over()


func _on_retry_pressed() -> void:
	if _level_completed:
		_start_next_level()
		return
	SaveManager.prepare_retry()
	GameManager.restart_game()
	get_tree().reload_current_scene()


func _start_next_level() -> void:
	var result := SaveManager.prepare_continue()
	if not bool(result.get("ok", false)):
		push_error("Main: could not load the next level: %s" % result.get("error", "unknown error"))
		return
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
