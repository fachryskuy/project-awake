extends AnimatableBody2D

@export var open_distance := 120.0
@export var follow_speed := 1500.0
@export var chew_threshold := 50.0
@export var chew_cooldown := 0.2
@export var chew_zone: Area2D

var closed_y := 0.0
var dragging := false
var grab_offset := 0.0
var cooldown := 0.0

func _ready() -> void:
	input_pickable = true
	closed_y = position.y

func _input_event(_vp, event: InputEvent, _idx) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = true
		grab_offset = position.y - get_parent().get_local_mouse_position().y

func _input(event: InputEvent) -> void:
	if dragging and event is InputEventMouseButton and not event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = false

func _physics_process(delta: float) -> void:
	cooldown -= delta
	if not dragging:
		return
	var target_y := clampf(
		get_parent().get_local_mouse_position().y + grab_offset,
		closed_y, closed_y + open_distance)
	var new_y := move_toward(position.y, target_y, follow_speed * delta)
	var closing_speed := (position.y - new_y) / delta
	position.y = new_y
	print("closing_speed: ", snapped(closing_speed, 1), " | di zona: ", chew_zone.get_overlapping_bodies())
	if closing_speed > chew_threshold and cooldown <= 0.0:
		for body in chew_zone.get_overlapping_bodies():
			if body.is_in_group("food"):
				body.chew()
				cooldown = chew_cooldown
