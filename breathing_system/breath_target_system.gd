class_name BreathTargetSystem
extends Control

signal health_changed(value: float)
signal health_depleted
signal target_hit
signal target_missed

@export_group("Health")
@export var max_health: float = 100.0
@export var starting_health: float = 100.0
@export var miss_damage: float = 12.0

@export_group("Targets")
@export var first_target_delay_seconds: float = 1.0
@export var target_interval_seconds: float = 4.8
@export var target_lifetime_seconds: float = 2.4
@export var target_size: Vector2 = Vector2(96.0, 96.0)

var health: float = 0.0
var running: bool = true
var _target_active: bool = false
var _target_time_left: float = 0.0
var _spawn_time_left: float = 0.0
var _health_depleted: bool = false
var _health_fill_style: StyleBoxFlat

@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_value: Label = %HealthValue
@onready var _circle: BreathTargetCircle = %RhythmCircle


func _ready() -> void:
	max_health = maxf(max_health, 1.0)
	health = clampf(starting_health, 0.0, max_health)
	_health_bar.max_value = max_health
	_circle.size = target_size
	_circle.visible = false

	var health_fill := _health_bar.get_theme_stylebox("fill")
	if health_fill is StyleBoxFlat:
		_health_fill_style = health_fill.duplicate()
		_health_bar.add_theme_stylebox_override("fill", _health_fill_style)

	_spawn_time_left = maxf(first_target_delay_seconds, 0.0)
	_update_health_ui()
	health_changed.emit(health)


func try_hit_target(screen_position: Vector2) -> bool:
	if not running or not _target_active:
		return false
	if not _circle.contains_screen_point(screen_position):
		return false

	_on_target_hit()
	return true


func apply_damage(amount: float) -> void:
	if not running or _health_depleted or amount <= 0.0:
		return

	health = maxf(0.0, health - amount)
	_update_health_ui()
	health_changed.emit(health)
	if health <= 0.0:
		_health_depleted = true
		running = false
		_target_active = false
		_update_target_visibility()
		health_depleted.emit()


func get_save_state() -> Dictionary:
	return {
		"health": health,
		"depleted": _health_depleted,
	}


func restore_save_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	health = clampf(float(state.get("health", starting_health)), 0.0, max_health)
	_health_depleted = bool(state.get("depleted", health <= 0.0))
	running = not _health_depleted
	_target_active = false
	_update_health_ui()
	_update_target_visibility()
	health_changed.emit(health)
	if _health_depleted:
		health_depleted.emit()


func _process(delta: float) -> void:
	if not running:
		return

	if _target_active:
		_target_time_left -= delta
		_circle.set_progress(
			1.0 - _target_time_left / maxf(target_lifetime_seconds, 0.001)
		)
		if _target_time_left <= 0.0:
			_miss_target()
		return

	_spawn_time_left -= delta
	if _spawn_time_left <= 0.0:
		_show_target()


func _show_target() -> void:
	_target_active = true
	_target_time_left = maxf(target_lifetime_seconds, 0.1)
	var viewport_size := get_viewport_rect().size
	var min_y := minf(96.0, maxf(viewport_size.y - target_size.y, 0.0))
	var max_x := maxf(viewport_size.x - target_size.x, 0.0)
	var max_y := maxf(viewport_size.y - target_size.y - 24.0, min_y)
	_circle.position = Vector2(
		randf_range(0.0, max_x),
		randf_range(min_y, max_y)
	)
	_circle.set_progress(0.0)
	_update_target_visibility()


func _on_target_hit() -> void:
	if not running or not _target_active:
		return

	_target_active = false
	_spawn_time_left = maxf(target_interval_seconds, 0.0)
	_update_target_visibility()
	target_hit.emit()


func _miss_target() -> void:
	_target_active = false
	_spawn_time_left = maxf(target_interval_seconds, 0.0)
	_update_target_visibility()
	target_missed.emit()
	apply_damage(miss_damage)


func _update_target_visibility() -> void:
	_circle.visible = running and _target_active


func _update_health_ui() -> void:
	_health_bar.max_value = max_health
	_health_bar.value = health
	_health_value.text = str(roundi(health))
	if _health_fill_style == null:
		return

	var ratio := clampf(health / max_health, 0.0, 1.0)
	if ratio > 0.5:
		_health_fill_style.bg_color = Color("#34d399")
	elif ratio > 0.25:
		_health_fill_style.bg_color = Color("#fbbf24")
	else:
		_health_fill_style.bg_color = Color("#f87171")
