extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const DRY_EYE_DAMAGE_PER_SECOND := 4.0
const DRYNESS_DAMAGE_THRESHOLD := 1
const SURVIVAL_SCORE_PER_SECOND := 1
const PLAYER_DIALOGUE_SCORE := 25
const MENU_SCENE := "res://Scene/main_menu.tscn"
const ENDING_SCENE := "res://Scene/ending_cutscene.tscn"
const EATING_SCREEN_SCENE := preload("res://Scene/eating_screen.tscn")
const TUTORIAL_SCENE := preload("res://Scene/tutorial_overlay.tscn")
const TUTORIAL_LEVEL := 1
const DAY_CARD_FADE_SECONDS := 0.4
const DAY_CARD_HOLD_SECONDS := 1.0
const LEVEL_DEFINITIONS := [
	preload("res://Script/dialogue_episode_01.gd"),
	preload("res://Script/dialogue_episode_02.gd"),
	preload("res://Script/dialogue_episode_03.gd"),
]

@onready var _breathing: BreathTargetSystem = $BreathingHUD
@onready var _typing: TypingSystem = $TypingSystem
@onready var _difficulty: DifficultyDirector = $DifficultyDirector
@onready var _game_over: Control = %GameOverOverlay
@onready var _game_over_background: TextureRect = %GameOverBackground
@onready var _game_over_dim: ColorRect = $GameOverOverlay/Dim
@onready var _game_over_center: CenterContainer = $GameOverOverlay/CenterContainer
@onready var _game_over_title: Label = $GameOverOverlay/CenterContainer/VBox/Title
@onready var _game_over_time_label: Label = %GameOverTimeLabel
@onready var _time_label: Label = %TimeLabel
@onready var _dialogue_reader: DialogueReader = %DialogueBox
@onready var _background: Sprite2D = $"Background(PlaceHolder)"
@onready var _level_character: Sprite2D = $"Background(PlaceHolder)/LevelCharacter"
@onready var _additional_level_character: Sprite2D = (
	$"Background(PlaceHolder)/AdditionalLevelCharacter"
)
@onready var _left_eye: EyeMechanic = $EyeSplit/LeftEye
@onready var _right_eye: EyeMechanic = $EyeSplit/RightEye
@onready var _eat_button: Button = $EatButton
@onready var _next_level_button: Button = $GameOverOverlay/RetryButton
@onready var _game_music: AudioStreamPlayer = $InGameMusic
@onready var _pause_button: TextureButton = %PauseButton
@onready var _pause_menu: PauseMenu = %PauseMenu

var _background_origin: Vector2
var _score := 0
var _score_time_accumulator := 0.0
var _displayed_elapsed_seconds := -1
var _current_level := 1
var _level_definition: LevelDefinition
var _stomach_progress := 0.0
var _dialogue_finished := false
var _level_completed := false
var _eating_screen: EatingScreen
var _tutorial_running := false
var _tutorial_overlay: TutorialOverlay
var _day_card_active := false
var _paused_during_tutorial := false
var _tutorial_saved_process_modes: Dictionary = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_start_game_music()
	add_to_group("gameplay")
	get_viewport().size_changed.connect(_fit_background_to_viewport)
	_fit_background_to_viewport()
	_breathing.health_depleted.connect(_on_health_depleted)
	_typing.dialogue_succeeded.connect(_on_player_dialogue_succeeded)
	_typing.dialogue_failed.connect(_on_player_dialogue_failed)
	_dialogue_reader.dialogue_finished.connect(_on_dialogue_finished)
	_pause_button.pressed.connect(_on_pause_button_pressed)
	_pause_menu.resume_requested.connect(_on_pause_resume_requested)
	_pause_menu.load_checkpoint_requested.connect(_on_pause_load_checkpoint_requested)
	_pause_menu.main_menu_requested.connect(_on_pause_main_menu_requested)
	if not GameManager.state_changed.is_connected(_on_game_manager_state_changed):
		GameManager.state_changed.connect(_on_game_manager_state_changed)
	_update_time_display()

	var start_context := SaveManager.consume_start_context()
	var difficulty_id := GameManager.selected_difficulty
	var saved_data: Dictionary = start_context.get("data", {})
	var campaign: Dictionary = saved_data.get("campaign", {})
	_current_level = int(campaign.get("current_level", 1))
	if not saved_data.is_empty():
		difficulty_id = str(campaign.get("base_difficulty", difficulty_id))
	GameManager.set_selected_difficulty(difficulty_id)
	GameManager.start_game()
	_difficulty.set_base_difficulty(difficulty_id)
	_difficulty.start()
	_apply_difficulty()

	var start_mode := str(start_context.get("mode", ""))
	var is_resume := start_mode == "resume"
	var is_new_game := start_mode == "new_run"
	var starts_with_tutorial := _current_level == TUTORIAL_LEVEL and is_new_game
	if is_resume:
		_restore_run(saved_data)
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
	_additional_level_character.texture = _level_definition.get_additional_character_art()
	_additional_level_character.visible = (
		_additional_level_character.texture != null and not starts_with_tutorial
	)
	SaveManager.begin_run_session()
	# Tutorial hanya muncul saat Level 1 dimulai dari awal (bukan saat melanjutkan save).
	if starts_with_tutorial:
		_show_tutorial()
	else:
		_begin_level_flow()


func _begin_level_flow() -> void:
	if _dialogue_finished:
		_try_complete_level()
	else:
		_start_level_dialogue()


func _show_tutorial() -> void:
	var tutorial := TUTORIAL_SCENE.instantiate() as TutorialOverlay
	_tutorial_overlay = tutorial
	tutorial.setup(
		_left_eye,
		_right_eye,
		_breathing,
		_eat_button,
		_typing,
		_dialogue_reader,
		_level_definition.get_character_portrait()
	)
	_tutorial_running = true
	tutorial.eating_requested.connect(_open_eating_screen)
	tutorial.finished.connect(_on_tutorial_finished)
	# Musik tetap berbunyi walaupun game di-pause selama tutorial.
	_game_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(tutorial)
	get_tree().paused = true


func _on_tutorial_finished() -> void:
	_tutorial_running = false
	_tutorial_overlay = null
	SfxManager.play_approve()
	await _show_day_card(_current_level)
	_additional_level_character.visible = _additional_level_character.texture != null
	get_tree().paused = false
	_game_music.process_mode = Node.PROCESS_MODE_INHERIT
	_begin_level_flow()


func _show_day_card(day_number: int) -> void:
	_day_card_active = true
	var canvas := CanvasLayer.new()
	canvas.layer = 100
	canvas.process_mode = Node.PROCESS_MODE_ALWAYS

	var blackout := ColorRect.new()
	blackout.color = Color.BLACK
	blackout.modulate.a = 0.0
	blackout.mouse_filter = Control.MOUSE_FILTER_STOP
	blackout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(blackout)

	var day_label := Label.new()
	day_label.text = "Day %d" % day_number
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	day_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	day_label.add_theme_font_size_override("font_size", 42)
	day_label.add_theme_color_override("font_color", Color.WHITE)
	day_label.modulate.a = 0.0
	day_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blackout.add_child(day_label)
	add_child(canvas)

	var fade_in := canvas.create_tween().set_parallel(true)
	fade_in.tween_property(blackout, "modulate:a", 1.0, DAY_CARD_FADE_SECONDS)
	fade_in.tween_property(day_label, "modulate:a", 1.0, 0.25).set_delay(
		DAY_CARD_FADE_SECONDS
	)
	await fade_in.finished
	await get_tree().create_timer(DAY_CARD_HOLD_SECONDS, true).timeout

	var fade_out := canvas.create_tween().set_parallel(true)
	fade_out.tween_property(day_label, "modulate:a", 0.0, 0.2)
	fade_out.tween_property(blackout, "modulate:a", 0.0, DAY_CARD_FADE_SECONDS).set_delay(0.2)
	await fade_out.finished
	canvas.queue_free()
	_day_card_active = false


func _start_game_music() -> void:
	var stream := _game_music.stream as AudioStreamMP3
	if stream == null:
		push_error("Main: InGameMusic must use an MP3 audio stream.")
		return
	stream.loop = true
	_game_music.play()


func _process(delta: float) -> void:
	_score_time_accumulator += delta
	var elapsed_seconds := int(_score_time_accumulator)
	if elapsed_seconds > 0:
		_score += elapsed_seconds * SURVIVAL_SCORE_PER_SECOND
		_score_time_accumulator -= elapsed_seconds

	if floori(_difficulty.get_survival_time()) != _displayed_elapsed_seconds:
		_update_time_display()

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
	_background.scale = Vector2.ONE * scale_factor * 1.1
	_background_origin = viewport_size * 0.5 
	_background.position = _background_origin


func _exit_tree() -> void:
	if GameManager != null and GameManager.state_changed.is_connected(_on_game_manager_state_changed):
		GameManager.state_changed.disconnect(_on_game_manager_state_changed)


func can_toggle_pause() -> bool:
	return (
		not _game_over.visible
		and not _level_completed
		and _eating_screen == null
		and not _day_card_active
	)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return

	if event.keycode == KEY_ESCAPE:
		if not _pause_menu.is_open() and can_toggle_pause():
			if GameManager.pause_game():
				get_viewport().set_input_as_handled()
		return

	if _eating_screen != null or _dialogue_reader.is_active():
		return

	if event.keycode == KEY_F12:
		_start_level_dialogue()
		get_viewport().set_input_as_handled()


func _open_eating_screen() -> void:
	if _game_over.visible or _eating_screen != null or _stomach_progress >= 100.0:
		return

	SfxManager.play_click()
	var screen := EATING_SCREEN_SCENE.instantiate() as EatingScreen
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.return_to_game.connect(_on_eating_screen_returned)
	screen.stomach_progress_changed.connect(_on_stomach_progress_changed)
	screen.apple_consumed.connect(_on_apple_consumed)
	_eating_screen = screen
	_dialogue_reader.set_process_unhandled_input(false)
	_typing.set_process_unhandled_key_input(false)
	if _typing.is_active():
		_typing.set_process(false)
	add_child(screen)
	screen.set_return_allowed(not _tutorial_running)
	screen.set_stomach_progress(_stomach_progress)
	if _tutorial_running and is_instance_valid(_tutorial_overlay):
		# Pausing the SceneTree stops physics servers, so disable gameplay and unpause for eating.
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().paused = false
		_tutorial_overlay.on_eating_screen_opened()


func _on_eating_screen_returned() -> void:
	if _eating_screen == null:
		return

	_eating_screen.queue_free()
	_eating_screen = null
	_dialogue_reader.set_process_unhandled_input(true)
	_typing.set_process_unhandled_key_input(true)
	if _typing.is_active():
		_typing.set_process(true)
	if _tutorial_running and is_instance_valid(_tutorial_overlay):
		process_mode = Node.PROCESS_MODE_INHERIT
		get_tree().paused = true
		_tutorial_overlay.on_eating_screen_returned()
		return
	if _game_over.visible:
		get_tree().paused = true
		return
	_try_complete_level()


func _on_stomach_progress_changed(value: float) -> void:
	var was_full := _stomach_progress >= 100.0
	_stomach_progress = clampf(value, 0.0, 100.0)
	if not was_full and _stomach_progress >= 100.0:
		SfxManager.play_approve_2()
	if _stomach_progress >= 100.0 and _eating_screen != null:
		_eating_screen.close_screen()
	else:
		_try_complete_level()


func _on_apple_consumed() -> void:
	if _tutorial_running and _eating_screen != null:
		_eating_screen.close_screen()


func _on_dialogue_finished() -> void:
	# Dialog pembuka tutorial tidak dihitung sebagai dialog level.
	if _tutorial_running:
		return
	_dialogue_finished = true
	_try_complete_level()


func _try_complete_level() -> void:
	if (
		_level_completed
		or _game_over.visible
		or not _dialogue_finished
		or _stomach_progress < 100.0
	):
		return
	if _eating_screen != null:
		_eating_screen.close_screen()
		return
	_complete_level()


func _complete_level() -> void:
	if _level_completed or _game_over.visible:
		return
	_level_completed = true
	SfxManager.stop_gameplay_sfx()
	_breathing.visible = false
	_difficulty.stop()
	_update_time_display()
	var has_next_level := _current_level < LEVEL_DEFINITIONS.size()
	var next_level := _current_level + 1 if has_next_level else 0
	var saved := SaveManager.complete_level(
		_build_run_snapshot(),
		_current_level,
		next_level
	)
	var title_color := Color(0.35, 0.9, 0.62, 1.0)
	if not saved:
		_game_over_background.hide()
		_game_over_dim.show()
		_game_over_center.anchor_top = 0.0
		_game_over_center.anchor_bottom = 1.0
		_game_over_title.text = "SAVE FAILED"
		title_color = Color(0.976, 0.443, 0.443, 1.0)
		_next_level_button.hide()
		push_error("Main: could not save level completion: %s" % SaveManager.last_error)
		_game_over_title.add_theme_color_override("font_color", title_color)
		_game_over.visible = true
		GameManager.game_over()
		return

	SfxManager.play_approve()
	if has_next_level:
		_game_music.stop()
		GameManager.game_over()
		await _show_day_card(next_level)
		_start_next_level()
		return

	_game_music.stop()
	GameManager.begin_transition()
	var error := get_tree().change_scene_to_file(ENDING_SCENE)
	if error != OK:
		push_error("Main: could not load the ending cutscene scene.")


func _input(event: InputEvent) -> void:
	if _eating_screen != null or _pause_menu.is_open() or GameManager.is_paused():
		return
	if not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _pause_button.visible and _pause_button.get_global_rect().has_point(mouse_event.position):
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
	if _tutorial_running:
		return
	_difficulty.record_dialogue_result(true)
	SaveManager.record_dialogue_outcome(true)
	_score += PLAYER_DIALOGUE_SCORE
	_update_time_display()


func _on_player_dialogue_failed(_index: int, _reason: String) -> void:
	if _tutorial_running:
		return
	_difficulty.record_dialogue_result(false)
	SaveManager.record_dialogue_outcome(false)


func _start_level_dialogue() -> void:
	_dialogue_reader.start_dialogue(
		_level_definition.get_dialogue_lines(),
		_level_definition.get_character_portrait()
	)


func _get_formatted_elapsed_time() -> String:
	var elapsed_seconds := floori(_difficulty.get_survival_time())
	var minutes := floori(elapsed_seconds / 60.0)
	var seconds := elapsed_seconds % 60
	return "%02d:%02d" % [minutes, seconds]


func _update_time_display() -> void:
	var elapsed_seconds := floori(_difficulty.get_survival_time())
	var formatted_time := _get_formatted_elapsed_time()
	_time_label.text = "TIME %s" % formatted_time
	_game_over_time_label.text = "Time: %s" % formatted_time
	_displayed_elapsed_seconds = elapsed_seconds


func _on_health_depleted() -> void:
	SfxManager.stop_gameplay_sfx()
	_breathing.visible = false
	_difficulty.stop()
	_update_time_display()
	_game_over_background.show()
	_game_over_dim.color = Color(0.0156863, 0.027451, 0.0470588, 1.0)
	_game_over_dim.show()
	_game_over_center.anchor_top = 0.0
	_game_over_center.anchor_bottom = 0.62
	_game_over.visible = true
	SaveManager.end_run_session()
	if _eating_screen == null:
		get_tree().paused = true


func _on_retry_pressed() -> void:
	SfxManager.play_click()
	if _level_completed:
		_start_next_level()
		return
	get_tree().paused = false
	SaveManager.prepare_retry()
	get_tree().reload_current_scene()


func _start_next_level() -> void:
	var result := SaveManager.prepare_next_level()
	if not bool(result.get("ok", false)):
		push_error("Main: could not load the next level: %s" % result.get("error", "unknown error"))
		return
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	SfxManager.play_click()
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
			"current_level": _current_level,
			"score_time_accumulator": _score_time_accumulator,
			"health": _breathing.health,
			"eyes": [_left_eye.get_dryness_ratio(), _right_eye.get_dryness_ratio()],
			"stomach_progress": _stomach_progress,
			"dialogue_finished": _dialogue_finished,
		},
	}


func _restore_run(data: Dictionary) -> void:
	var run: Dictionary = data.get("run", {})
	if run.is_empty():
		return
	var gameplay: Dictionary = run.get("gameplay_state", {})
	_score = maxi(int(run.get("score", 0)), 0)
	_current_level = int(gameplay.get("current_level", _current_level))
	_score_time_accumulator = maxf(float(gameplay.get("score_time_accumulator", 0.0)), 0.0)
	_stomach_progress = clampf(float(gameplay.get("stomach_progress", 0.0)), 0.0, 100.0)
	_dialogue_finished = bool(gameplay.get("dialogue_finished", false))
	_difficulty.restore_save_state(run.get("adaptive_difficulty_state", {}))
	var health := float(gameplay.get("health", run.get("hp", _breathing.health)))
	if is_instance_valid(_breathing):
		_breathing.restore_save_state({"health": health})
	var eyes: Array = gameplay.get("eyes", [])
	if eyes.size() > 0:
		_left_eye.dryness = clampf(float(eyes[0]) * 100.0, 0.0, 100.0)
	if eyes.size() > 1:
		_right_eye.dryness = clampf(float(eyes[1]) * 100.0, 0.0, 100.0)
	_update_time_display()


func _on_pause_button_pressed() -> void:
	if not can_toggle_pause() or _pause_menu.is_open():
		return
	SfxManager.play_click()
	GameManager.pause_game()


func _on_game_manager_state_changed(
	new_state: GameManager.State,
	previous_state: GameManager.State
) -> void:
	if new_state == GameManager.State.PAUSED:
		_enter_pause_ui()
	elif previous_state == GameManager.State.PAUSED and new_state == GameManager.State.PLAYING:
		_exit_pause_ui()


func _enter_pause_ui() -> void:
	if _pause_menu.is_open():
		return
	SfxManager.stop_gameplay_sfx()
	_game_music.stream_paused = true
	_pause_button.visible = false
	if _tutorial_running:
		_paused_during_tutorial = true
		_tutorial_saved_process_modes.clear()
		for node in [
			_tutorial_overlay,
			_left_eye,
			_right_eye,
			_dialogue_reader,
			_typing,
			_breathing,
		]:
			if is_instance_valid(node):
				_tutorial_saved_process_modes[node] = node.process_mode
				node.process_mode = Node.PROCESS_MODE_DISABLED
	_pause_menu.open_menu(SaveManager.get_last_checkpoint_info())


func _exit_pause_ui() -> void:
	_pause_menu.close_menu()
	_game_music.stream_paused = false
	_pause_button.visible = true
	if _paused_during_tutorial:
		_restore_tutorial_pause_nodes()
		get_tree().paused = true


func _restore_tutorial_pause_nodes() -> void:
	for node in _tutorial_saved_process_modes.keys():
		if is_instance_valid(node):
			node.process_mode = _tutorial_saved_process_modes[node]
	_tutorial_saved_process_modes.clear()
	_paused_during_tutorial = false


func _on_pause_resume_requested() -> void:
	GameManager.resume_game()


func _on_pause_load_checkpoint_requested() -> void:
	var result := SaveManager.prepare_load_last_checkpoint()
	if not bool(result.get("ok", false)):
		_pause_menu.show_error(str(result.get("error", "Could not load the last checkpoint.")))
		return
	_pause_menu.close_menu(true)
	_restore_tutorial_pause_nodes()
	SfxManager.stop_gameplay_sfx()
	_game_music.stop()
	get_tree().paused = false
	GameManager.restart_game()
	get_tree().reload_current_scene()


func _on_pause_main_menu_requested() -> void:
	_pause_menu.close_menu(true)
	_restore_tutorial_pause_nodes()
	_return_to_menu()


func _return_to_menu() -> void:
	SfxManager.stop_gameplay_sfx()
	if SaveManager.is_run_session_active():
		SaveManager.end_run_session()
	get_tree().paused = false
	GameManager.return_to_menu()
	get_tree().change_scene_to_file(MENU_SCENE)
