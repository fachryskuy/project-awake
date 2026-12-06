class_name BreathTargetSystem
extends Control

signal health_changed(value: float)
signal health_depleted
signal target_hit
signal target_missed

@export_group("Health")
@export var max_health: float = 100.0
@export var starting_health: float = 100.0
@export var miss_damage: float = 6.0
const HEARTBEAT_THRESHOLD_RATIO := 0.6

@export_group("Targets")
@export var first_target_delay_seconds: float = 1.0
@export var target_interval_seconds: float = 7.5
@export var target_lifetime_seconds: float = 6.0
@export var target_size: Vector2 = Vector2(120.0, 120.0)

var health: float = 0.0
var running: bool = true
var _target_active: bool = false
var _target_time_left: float = 0.0
var _spawn_time_left: float = 0.0
var _health_depleted: bool = false
var _health_tween: Tween

@onready var _health_heart: TextureProgressBar = %HealthHeart
@onready var _health_value: Label = %HealthValue
@onready var _circle: BreathTargetCircle = %RhythmCircle


func _ready() -> void:
	max_health = maxf(max_health, 1.0)
	health = clampf(starting_health, 0.0, max_health)
	_circle.size = target_size
	_circle.visible = false

	_spawn_time_left = maxf(first_target_delay_seconds, 0.0)
	_update_health_ui(false)
	_sync_heartbeat_sfx()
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
		SfxManager.stop_gameplay_sfx()
		health_depleted.emit()
		return
	_sync_heartbeat_sfx()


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
	_update_health_ui(false)
	_update_target_visibility()
	_sync_heartbeat_sfx()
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
	var scaled_target_size := _circle.size * Vector2(
		absf(_circle.scale.x),
		absf(_circle.scale.y)
	)
	var min_y := minf(120.0, maxf(viewport_size.y - scaled_target_size.y, 0.0))
	var max_x := maxf(viewport_size.x - scaled_target_size.x, 0.0)
	var max_y := maxf(viewport_size.y - scaled_target_size.y - 24.0, min_y)
	_circle.position = Vector2(
		randf_range(0.0, max_x),
		randf_range(min_y, max_y)
	)
	_circle.set_progress(0.0)
	_update_target_visibility()
	SfxManager.play_inhale()


func _on_target_hit() -> void:
	if not running or not _target_active:
		return

	_target_active = false
	_spawn_time_left = maxf(target_interval_seconds, 0.0)
	_update_target_visibility()
	SfxManager.play_exhale()
	target_hit.emit()


func _miss_target() -> void:
	_target_active = false
	_spawn_time_left = maxf(target_interval_seconds, 0.0)
	_update_target_visibility()
	SfxManager.stop_breathing()
	target_missed.emit()
	apply_damage(miss_damage)
	if not _health_depleted:
		SfxManager.play_heartbeat_once()


func _sync_heartbeat_sfx() -> void:
	if not running or _health_depleted or health <= 0.0:
		SfxManager.stop_heartbeat()
		return
	var ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	if ratio <= HEARTBEAT_THRESHOLD_RATIO:
		var intensity := clampf(1.0 - (ratio / HEARTBEAT_THRESHOLD_RATIO), 0.05, 1.0)
		SfxManager.set_heartbeat_intensity(intensity)
	else:
		SfxManager.stop_heartbeat()


func _exit_tree() -> void:
	SfxManager.stop_gameplay_sfx()


func _update_target_visibility() -> void:
	_circle.visible = running and _target_active


func _update_health_ui(animate: bool = true) -> void:
	var ratio := clampf(health / max_health, 0.0, 1.0)
	_health_value.text = str(roundi(ratio * 100.0)) + "%"
	_health_heart.max_value = max_health
	if _health_tween != null and _health_tween.is_running():
		_health_tween.kill()
	if animate:
		_health_tween = create_tween()
		_health_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_health_tween.tween_property(_health_heart, "value", health, 0.6)
	else:
		_health_heart.value = health
