class_name HealthSystem
extends Node

signal health_changed(current: float, maximum: float)
signal health_depleted

@export_group("Health")
@export var max_health: float = 100.0
@export var starting_health: float = 100.0

@export_group("Damage")
@export var oxygen_depletion_damage_per_second: float = 8.0
@export var eye_critical_damage_per_second: float = 5.0
@export_range(0.0, 1.0, 0.01) var eye_critical_threshold: float = 0.8

var health: float = 0.0
var oxygen_depleted := false
var eye_dryness := 0.0

var _active := false
var _depleted := false


func _ready() -> void:
	max_health = maxf(max_health, 1.0)
	starting_health = clampf(starting_health, 0.0, max_health)
	health = starting_health
	set_process(false)


func start() -> void:
	_active = true
	_depleted = false
	oxygen_depleted = false
	eye_dryness = 0.0
	health = starting_health
	health_changed.emit(health, max_health)
	set_process(true)


func stop() -> void:
	_active = false
	oxygen_depleted = false
	eye_dryness = 0.0
	set_process(false)


func set_oxygen_depleted(value: bool) -> void:
	oxygen_depleted = value


func set_eye_dryness(ratio: float) -> void:
	eye_dryness = clampf(ratio, 0.0, 1.0)


func is_eye_critical() -> bool:
	return eye_dryness >= eye_critical_threshold


func apply_damage(amount: float) -> void:
	if not _active or get_tree().paused:
		return
	_damage(amount)


func _process(delta: float) -> void:
	if not _active or get_tree().paused or _depleted:
		return

	var damage_per_second := 0.0
	if oxygen_depleted:
		damage_per_second += oxygen_depletion_damage_per_second
	if is_eye_critical():
		damage_per_second += eye_critical_damage_per_second
	if damage_per_second > 0.0:
		_damage(damage_per_second * delta)


func _damage(amount: float) -> void:
	if amount <= 0.0 or _depleted:
		return

	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	if health > 0.0:
		return

	_depleted = true
	set_process(false)
	health_depleted.emit()
