class_name EatingJaw
extends AnimatableBody2D

const GRAVITY := 980.0
@export var open_distance := 100.0
@export var follow_speed := 1500.0
@export var chew_cooldown := 0.2
@export var chew_zone: Area2D

var _dragging := false
var _ready_to_chew := false
var _grab_offset := 0.0
var _target_y := 0.0
var _cooldown := 0.0
var _fall_velocity := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	sync_to_physics = true
	_target_y = position.y


func contains_point(viewport_position: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = viewport_position
	query.collision_mask = collision_layer
	query.collide_with_bodies = true
	query.collide_with_areas = false

	for result in get_world_2d().direct_space_state.intersect_point(query):
		if result.get("collider") == self:
			return true
	return false


func start_drag(mouse_position: Vector2) -> void:
	_dragging = true
	_ready_to_chew = position.y > 8.0
	_fall_velocity = 0.0
	_grab_offset = position.y - get_parent().to_local(mouse_position).y
	_target_y = position.y


func drag_to(mouse_position: Vector2) -> void:
	var parent_mouse_y: float = get_parent().to_local(mouse_position).y
	var new_target_y := clampf(
		parent_mouse_y + _grab_offset,
		0.0,
		open_distance
	)
	if new_target_y > _target_y:
		_ready_to_chew = true
	elif new_target_y < _target_y and _ready_to_chew and _cooldown <= 0.0:
		if _chew_food_in_mouth():
			_ready_to_chew = false
	_target_y = new_target_y


func stop_drag() -> void:
	_dragging = false
	_fall_velocity = 0.0


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _dragging:
		var movement_y := move_toward(position.y, _target_y, follow_speed * delta) - position.y
		position.y += movement_y
		return

	_fall_velocity += GRAVITY * delta
	position.y = minf(position.y + _fall_velocity * delta, open_distance)
	if position.y >= open_distance:
		_fall_velocity = 0.0


func _chew_food_in_mouth() -> bool:
	for food_node in get_tree().get_nodes_in_group("food"):
		if food_node is EatingFood and _point_inside_chew_zone(food_node as EatingFood):
			food_node.chew()
			_cooldown = chew_cooldown
			return true
	return false


func _point_inside_chew_zone(food: EatingFood) -> bool:
	var collision_shape := chew_zone.get_node("CollisionShape2D") as CollisionShape2D
	if not collision_shape.shape is RectangleShape2D:
		return false

	var rectangle := collision_shape.shape as RectangleShape2D
	return Rect2(-rectangle.size * 0.5, rectangle.size).has_point(
		collision_shape.to_local(food.global_position)
	)
