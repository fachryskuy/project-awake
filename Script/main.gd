extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const DRY_EYE_DAMAGE_PER_SECOND := 5.0
const DRYNESS_DAMAGE_THRESHOLD := 0.5
const SURVIVAL_SCORE_PER_SECOND := 1
const FOOD_REQUEST_SCORE := 25
const EATING_SCREEN_SCENE := preload("res://Scene/eating_screen.tscn")
const DIALOGUE_TEST_LINES: Array[Dictionary] = [
	{"name": "Rahmat", "text": "Kamu masih di sini?"},
	{"name": "Rahmat", "text": "Aku mulai lapar. Bisa ambilkan air hangat?"},
	{"name": "Kamu", "text": "Tentu. Aku akan mencarikannya."},
]

@onready var _breathing: BreathTargetSystem = $BreathingHUD
@onready var _typing: TypingSystem = $TypingSystem
@onready var _scheduler: RequestScheduler = $RequestScheduler
@onready var _game_over: Control = %GameOverOverlay
@onready var _game_over_score: Label = %GameOverScoreLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _dialogue_box: Control = %DialogueBox
@onready var _dialogue_name: Label = $DialogueBox/Name
@onready var _dialogue_text: Label = %DialogueText
@onready var _background: Sprite2D = $"Background(PlaceHolder)"
@onready var _left_eye: EyeMechanic = $EyeSplit/LeftEye
@onready var _right_eye: EyeMechanic = $EyeSplit/RightEye
@onready var _eat_button: Button = $EatButton

var _background_origin: Vector2
var _dialogue_tween: Tween
var _dialogue_line_index := -1
var _score := 0
var _score_time_accumulator := 0.0
var _eating_screen: Control


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().size_changed.connect(_fit_background_to_viewport)
	get_viewport().size_changed.connect(_update_dialogue_pivot)
	_fit_background_to_viewport()
	_update_dialogue_pivot()
	_breathing.health_depleted.connect(_on_health_depleted)
	_typing.request_succeeded.connect(_on_food_request_succeeded)
	_update_score()
	_scheduler.start()


func _process(delta: float) -> void:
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
	if _eating_screen != null:
		return
	if _dialogue_box.visible:
		if event.is_action_pressed("ui_accept"):
			_advance_dialogue()
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return

	if event.keycode == KEY_F12:
		_start_dialogue_test()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://Scene/main_menu.tscn")
	elif event.keycode == KEY_E:
		_open_eating_screen()


func _open_eating_screen() -> void:
	if _game_over.visible or _eating_screen != null:
		return

	var screen := EATING_SCREEN_SCENE.instantiate() as Control
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.connect("return_to_game", _on_eating_screen_returned)
	_eating_screen = screen
	add_child(screen)


func _on_eating_screen_returned() -> void:
	if _eating_screen == null:
		return

	_eating_screen.queue_free()
	_eating_screen = null
	if _game_over.visible:
		get_tree().paused = true


func _input(event: InputEvent) -> void:
	if _eating_screen != null:
		return
	if not event is InputEventMouseButton:
		return

	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _eat_button.get_global_rect().has_point(mouse_event.position):
		return
	if (
		not _left_eye.is_point_open(mouse_event.position)
		and not _right_eye.is_point_open(mouse_event.position)
	):
		return
	if _breathing.try_hit_target(mouse_event.position):
		get_viewport().set_input_as_handled()


func _on_food_request_succeeded(_index: int) -> void:
	_score += FOOD_REQUEST_SCORE
	_update_score()


func _start_dialogue_test() -> void:
	_dialogue_line_index = 0
	_show_dialogue_test_line()


func _advance_dialogue() -> void:
	if _dialogue_line_index < 0:
		hide_dialogue()
		return

	_dialogue_line_index += 1
	if _dialogue_line_index >= DIALOGUE_TEST_LINES.size():
		_dialogue_line_index = -1
		hide_dialogue()
		return

	_show_dialogue_test_line()


func _show_dialogue_test_line() -> void:
	var line: Dictionary = DIALOGUE_TEST_LINES[_dialogue_line_index]
	show_dialogue(line["text"], line["name"])


func show_dialogue(text: String, CName: String) -> void:
	_dialogue_text.text = text
	_dialogue_name.text = CName
	if _dialogue_tween != null and _dialogue_tween.is_running():
		_dialogue_tween.kill()
	if not _dialogue_box.visible:
		_dialogue_box.modulate.a = 0.0
		_dialogue_box.scale = Vector2.ONE * 0.96
		_dialogue_box.show()

	_dialogue_tween = create_tween().set_parallel(true)
	_dialogue_tween.tween_property(_dialogue_box, "modulate:a", 1.0, 0.22)
	_dialogue_tween.tween_property(_dialogue_box, "scale", Vector2.ONE, 0.28) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


func hide_dialogue() -> void:
	if not _dialogue_box.visible:
		return
	if _dialogue_tween != null and _dialogue_tween.is_running():
		_dialogue_tween.kill()

	_dialogue_tween = create_tween().set_parallel(true)
	_dialogue_tween.tween_property(_dialogue_box, "modulate:a", 0.0, 0.16)
	_dialogue_tween.tween_property(_dialogue_box, "scale", Vector2.ONE * 0.97, 0.16)
	_dialogue_tween.finished.connect(_on_dialogue_hidden)


func _on_dialogue_hidden() -> void:
	_dialogue_box.hide()


func _update_dialogue_pivot() -> void:
	_dialogue_box.pivot_offset = _dialogue_box.size * 0.5


func _update_score() -> void:
	_score_label.text = "SCORE %d" % _score
	_game_over_score.text = "Score: %d" % _score


func _on_health_depleted() -> void:
	_breathing.visible = false
	_update_score()
	_game_over.visible = true
	if _eating_screen == null:
		get_tree().paused = true


func _on_retry_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://Scene/main_menu.tscn")
