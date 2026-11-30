extends Control

const BACKGROUND_PARALLAX_DISTANCE := 32.0
const DRY_EYE_DAMAGE_PER_SECOND := 5.0
const DRYNESS_DAMAGE_THRESHOLD := 0.5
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
	get_viewport().size_changed.connect(_fit_background_to_viewport)
	_fit_background_to_viewport()
	_breathing.health_depleted.connect(_on_health_depleted)
	_typing.request_started.connect(_on_typing_request_started)
	_typing.request_succeeded.connect(_on_food_request_succeeded)
	_typing.idle_entered.connect(_on_typing_idle)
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
		viewport_size.x / texture_size.x,
		viewport_size.y / texture_size.y
	)
	_background.scale = Vector2.ONE * scale_factor
	_background_origin = viewport_size * 0.5
	_background.position = _background_origin


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://Scene/main_menu.tscn")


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


func _on_health_depleted() -> void:
	_breathing.visible = false
	_update_score()
	_game_over.visible = true
	get_tree().paused = true


func _on_retry_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://Scene/main_menu.tscn")
