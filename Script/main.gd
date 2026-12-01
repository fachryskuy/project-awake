extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const DRY_EYE_DAMAGE_PER_SECOND := 5.0
const DRYNESS_DAMAGE_THRESHOLD := 0.2
const SURVIVAL_SCORE_PER_SECOND := 1
const FOOD_REQUEST_SCORE := 25

@export_group("Typing Integration")
@export var typing_drain_multiplier: float = 1.5

@onready var _breathing: BreathingSystem = $BreathingHUD
@onready var _typing: TypingSystem = $TypingSystem
@onready var _scheduler: RequestScheduler = $RequestScheduler
@onready var _game_over: Control = %GameOverOverlay
@onready var _game_over_score: Label = %GameOverScoreLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _background: Sprite2D = $"Background(PlaceHolder)"
@onready var _left_eye: EyeMechanic = $EyeSplit/LeftEye
@onready var _right_eye: EyeMechanic = $EyeSplit/RightEye

var _background_origin: Vector2
var _score := 0
var _score_time_accumulator := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_to_group("gameplay")
	_background_origin = _background.position
	_connect_signals()
	_update_score()
	GameManager.start_game()
	_scheduler.start()


func _exit_tree() -> void:
	if GameManager.state_changed.is_connected(_on_game_state_changed):
		GameManager.state_changed.disconnect(_on_game_state_changed)


func _connect_signals() -> void:
	if not _breathing.oxygen_depleted.is_connected(_on_oxygen_depleted):
		_breathing.oxygen_depleted.connect(_on_oxygen_depleted)
	if not _typing.request_started.is_connected(_on_typing_request_started):
		_typing.request_started.connect(_on_typing_request_started)
	if not _typing.request_succeeded.is_connected(_on_food_request_succeeded):
		_typing.request_succeeded.connect(_on_food_request_succeeded)
	if not _typing.idle_entered.is_connected(_on_typing_idle):
		_typing.idle_entered.connect(_on_typing_idle)
	if not GameManager.state_changed.is_connected(_on_game_state_changed):
		GameManager.state_changed.connect(_on_game_state_changed)


func _process(delta: float) -> void:
	if not GameManager.is_playing():
		return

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

	var dry_eye_damage_scale := 0.0
	var left_dryness := _left_eye.get_dryness_ratio()
	var right_dryness := _right_eye.get_dryness_ratio()
	if left_dryness >= DRYNESS_DAMAGE_THRESHOLD:
		dry_eye_damage_scale += left_dryness
	if right_dryness >= DRYNESS_DAMAGE_THRESHOLD:
		dry_eye_damage_scale += right_dryness
	if dry_eye_damage_scale > 0.0:
		_breathing.apply_damage(DRY_EYE_DAMAGE_PER_SECOND * dry_eye_damage_scale * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_return_to_menu()


# Future mechanics (typing, eating) scale oxygen drain through this.
func set_drain_multiplier(multiplier: float) -> void:
	_breathing.set_drain_multiplier(multiplier)


func _on_typing_request_started(_index: int, _text: String) -> void:
	set_drain_multiplier(typing_drain_multiplier)


func _on_typing_idle() -> void:
	set_drain_multiplier(1.0)


func _on_food_request_succeeded(_index: int) -> void:
	_score += FOOD_REQUEST_SCORE
	_update_score()


func _update_score() -> void:
	_score_label.text = "SCORE %d" % _score
	_game_over_score.text = "Score: %d" % _score


func _on_game_state_changed(new_state: int, _previous_state: int) -> void:
	match new_state:
		GameManager.State.PLAYING:
			_game_over.visible = false
			_breathing.visible = true
		GameManager.State.GAME_OVER:
			_stop_gameplay()
			_update_score()
			_game_over.visible = true
			_breathing.visible = false
		GameManager.State.TRANSITION:
			_stop_gameplay()


func _stop_gameplay() -> void:
	_scheduler.stop()
	_typing.cancel_request()
	_breathing.stop()
	set_drain_multiplier(1.0)


func _on_oxygen_depleted() -> void:
	GameManager.game_over()


func _on_retry_pressed() -> void:
	GameManager.restart_game()
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	_return_to_menu()


func _return_to_menu() -> void:
	GameManager.return_to_menu()
	get_tree().change_scene_to_file("res://Scene/main_menu.tscn")
