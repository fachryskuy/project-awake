extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const DRY_EYE_DAMAGE_PER_SECOND := 5.0

@onready var _breathing: BreathingSystem = $BreathingHUD
@onready var _game_over: Control = %GameOverOverlay
@onready var _background: Sprite2D = $"Background(PlaceHolder)"
@onready var _left_eye: EyeMechanic = $EyeSplit/LeftEye
@onready var _right_eye: EyeMechanic = $EyeSplit/RightEye

var _background_origin: Vector2


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_background_origin = _background.position
	_breathing.oxygen_depleted.connect(_on_oxygen_depleted)


func _process(delta: float) -> void:
	var viewport_width := get_viewport_rect().size.x
	var mouse_x := clampf(get_viewport().get_mouse_position().x, 0.0, viewport_width)
	var horizontal_offset := (0.5 - mouse_x / viewport_width) * BACKGROUND_PARALLAX_DISTANCE
	var target_x := _background_origin.x + horizontal_offset
	_background.position.x = lerpf(_background.position.x, target_x, 1.0 - exp(-10.0 * delta))

	var dry_eye_count := int(_left_eye.is_fully_dry()) + int(_right_eye.is_fully_dry())
	if dry_eye_count > 0:
		_breathing.apply_damage(DRY_EYE_DAMAGE_PER_SECOND * dry_eye_count * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://Scene/main_menu.tscn")


# Future mechanics (typing, eating) scale oxygen drain through this.
func set_drain_multiplier(multiplier: float) -> void:
	_breathing.set_drain_multiplier(multiplier)


func _on_oxygen_depleted() -> void:
	_breathing.visible = false
	_game_over.visible = true
	get_tree().paused = true


func _on_retry_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://Scene/main_menu.tscn")
