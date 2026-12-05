class_name BreathTargetSystem
extends Control

signal target_hit
signal target_missed(damage: float)

@export_group("Health Display")
@export var max_health: float = 100.0
@export var starting_health: float = 100.0
@export var miss_damage: float = 12.0

@export_group("Targets")
@export var first_target_delay_seconds: float = 1.0
@export var target_interval_seconds: float = 4.8
@export var target_lifetime_seconds: float = 2.4
@export var target_size: Vector2 = Vector2(96.0, 96.0)
@export var auto_start: bool = true

var health: float = 0.0
var running: bool = false
var interval_multiplier: float = 1.0

var _target_active: bool = false
var _target_time_left: float = 0.0
var _spawn_time_left: float = 0.0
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
	set_process(false)
	if auto_start:
		start.call_deferred()


func start() -> void:
	if running:
		return
	running = true
	if not _target_active and _spawn_time_left <= 0.0:
		_spawn_time_left = maxf(first_target_delay_seconds, 0.0)
	_update_target_visibility()
	set_process(true)


func stop() -> void:
	running = false
	_target_active = false
	_update_target_visibility()
	set_process(false)


func reset() -> void:
	stop()
	interval_multiplier = 1.0
	_target_active = false
	_target_time_left = 0.0
	_spawn_time_left = maxf(first_target_delay_seconds, 0.0)
	start()


func set_interval_multiplier(multiplier: float) -> void:
	interval_multiplier = maxf(multiplier, 0.1)


func set_health_display(current: float, maximum: float) -> void:
	max_health = maxf(maximum, 1.0)
	health = clampf(current, 0.0, max_health)
	_update_health_ui()


func try_hit_target(screen_position: Vector2) -> bool:
	if get_tree().paused or not running or not _target_active:
		return false
	if not _circle.contains_screen_point(screen_position):
		return false

	_on_target_hit()
	return true


func get_save_state() -> Dictionary:
	return {
		"target_active": _target_active,
		"target_time_left": _target_time_left,
		"spawn_time_left": _spawn_time_left,
		"interval_multiplier": interval_multiplier,
	}


func restore_save_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	_target_active = false
	_target_time_left = 0.0
	_spawn_time_left = maxf(
		float(state.get("spawn_time_left", first_target_delay_seconds)),
		0.1
	)
	interval_multiplier = maxf(float(state.get("interval_multiplier", 1.0)), 0.1)
	_update_target_visibility()


func _process(delta: float) -> void:
	if get_tree().paused or not running:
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
	_spawn_time_left = maxf(target_interval_seconds * interval_multiplier, 0.25)
	_update_target_visibility()
	target_hit.emit()


func _miss_target() -> void:
	_target_active = false
	_spawn_time_left = maxf(target_interval_seconds * interval_multiplier, 0.25)
	_update_target_visibility()
	target_missed.emit(miss_damage)


func _update_target_visibility() -> void:
	if not is_node_ready():
		return
	_circle.visible = running and _target_active


func _update_health_ui() -> void:
	if not is_node_ready():
		return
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
