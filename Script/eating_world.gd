class_name EatingWorld
extends Node2D

signal stomach_progress_changed(value: float)
signal apple_consumed

const MAX_STOMACH_PROGRESS := 100.0
const RESPAWN_DELAY_SECONDS := 3.0
const FOOD_SPAWN_HEIGHT := 150.0
const FOOD_SCENE: PackedScene = preload("res://Scene/eating_food.tscn")

@onready var _stomach_label: Label = $StomachLabel
@onready var _spawn_point: Marker2D = $SpawnPoint
@onready var _throat_area: Area2D = $Rahmat/ThroatArea
@onready var _jaw: EatingJaw = $Rahmat/Jaw
@onready var _eating_wall: CollisionShape2D = $Rahmat/EatingAreaWall/CollisionShape2D

var _is_exiting := false
var _stomach_progress := 0.0
var _initial_food_spawned := false
var _dragging_food: EatingFood
var _falling_food: EatingFood
var _dragging_jaw := false
var _food_drag_offset := Vector2.ZERO
var _left_boundary: CollisionShape2D
var _right_boundary: CollisionShape2D
var _top_boundary: CollisionShape2D
var _floor_boundary: CollisionShape2D


func _ready() -> void:
	_create_world_boundaries()
	get_viewport().size_changed.connect(_update_world_boundaries)


func set_stomach_progress(value: float) -> void:
	_stomach_progress = clampf(value, 0.0, MAX_STOMACH_PROGRESS)
	_update_stomach_label()
	if not _initial_food_spawned:
		_initial_food_spawned = true
		_spawn_food()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index != MOUSE_BUTTON_LEFT:
			return
		var mouse_position := _event_to_world_position(mouse_event.position)
		if mouse_event.pressed:
			_begin_drag(mouse_position)
		else:
			_end_drag()
	elif event is InputEventMouseMotion:
		var motion_event := event as InputEventMouseMotion
		if not motion_event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			return
		var mouse_position := _event_to_world_position(motion_event.position)
		if is_instance_valid(_dragging_food):
			_dragging_food.drag_to(mouse_position + _food_drag_offset)
		elif _dragging_jaw:
			_jaw.drag_to(mouse_position)


func _process(_delta: float) -> void:
	for crumb_node in get_tree().get_nodes_in_group("crumb"):
		if crumb_node is EatingCrumb and _point_inside_area(_throat_area, crumb_node.global_position):
			crumb_node.get_parent().queue_free()

	if is_instance_valid(_falling_food) and _top_boundary.disabled:
		var food_shape := _falling_food.get_node("CollisionShape2D") as CollisionShape2D
		var rectangle := food_shape.shape as RectangleShape2D
		if _falling_food.global_position.y - rectangle.size.y * 0.5 * absf(_falling_food.global_scale.y) > 2.0:
			_top_boundary.set_deferred("disabled", false)
			_falling_food = null


func _begin_drag(mouse_position: Vector2) -> void:
	_dragging_food = _food_at(mouse_position)
	if _dragging_food != null:
		_food_drag_offset = _dragging_food.global_position - mouse_position
		_dragging_food.start_drag()
	elif _jaw.contains_point(mouse_position):
		_dragging_jaw = true
		_jaw.start_drag(mouse_position)


func _end_drag() -> void:
	if is_instance_valid(_dragging_food):
		_dragging_food.stop_drag()
	_dragging_food = null
	_dragging_jaw = false
	_jaw.stop_drag()


func _event_to_world_position(viewport_position: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * viewport_position


func _food_at(mouse_position: Vector2) -> EatingFood:
	for food_node in get_tree().get_nodes_in_group("food"):
		if not food_node is EatingFood:
			continue

		var food := food_node as EatingFood
		var collision_shape := food.get_node("CollisionShape2D") as CollisionShape2D
		if collision_shape.shape is RectangleShape2D:
			var rectangle := collision_shape.shape as RectangleShape2D
			var local_position := food.to_local(mouse_position)
			if Rect2(-rectangle.size * 0.5, rectangle.size).has_point(local_position):
				return food
	return null


func _point_inside_area(area: Area2D, point: Vector2) -> bool:
	var collision_shape := area.get_node("CollisionShape2D") as CollisionShape2D
	if not collision_shape.shape is RectangleShape2D:
		return false

	var rectangle := collision_shape.shape as RectangleShape2D
	return Rect2(-rectangle.size * 0.5, rectangle.size).has_point(
		collision_shape.to_local(point)
	)


func _spawn_food() -> void:
	if _is_exiting or _stomach_progress >= MAX_STOMACH_PROGRESS:
		return

	var food := FOOD_SCENE.instantiate() as Node2D
	if food == null:
		push_error("EatingWorld: could not instantiate the apple scene.")
		return
	var food_body := food.get_node("RigidBody2D") as EatingFood
	food_body.drag_right_limit = _get_food_drag_right_limit(food_body)
	food_body.chewed.connect(_on_food_chewed)
	food_body.consumed.connect(_on_apple_consumed)
	food.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(food)
	food.position = Vector2(_spawn_point.position.x, -FOOD_SPAWN_HEIGHT)
	_falling_food = food_body
	_top_boundary.set_deferred("disabled", true)
	food.tree_exited.connect(_on_food_gone)


func _get_food_drag_right_limit(food: EatingFood) -> float:
	var wall_shape := _eating_wall.shape as RectangleShape2D
	var food_collision := food.get_node("CollisionShape2D") as CollisionShape2D
	var food_shape := food_collision.shape as RectangleShape2D
	var wall_left := _eating_wall.global_position.x - wall_shape.size.x * 0.5 * absf(_eating_wall.global_scale.x)
	return wall_left - food_shape.size.x * 0.5 * absf(food_collision.global_scale.x)


func _create_world_boundaries() -> void:
	var boundaries := StaticBody2D.new()
	boundaries.name = "WorldBoundaries"
	boundaries.collision_layer = 1
	boundaries.collision_mask = 0
	add_child(boundaries)

	_left_boundary = _add_boundary_shape(boundaries, "LeftWall")
	_right_boundary = _add_boundary_shape(boundaries, "RightWall")
	_top_boundary = _add_boundary_shape(boundaries, "Ceiling")
	_floor_boundary = _add_boundary_shape(boundaries, "Floor")
	_update_world_boundaries()


func _add_boundary_shape(parent: StaticBody2D, shape_name: String) -> CollisionShape2D:
	var collision_shape := CollisionShape2D.new()
	collision_shape.name = shape_name
	collision_shape.shape = RectangleShape2D.new()
	parent.add_child(collision_shape)
	return collision_shape


func _update_world_boundaries() -> void:
	var viewport_size := get_viewport_rect().size
	var top_left := to_local(Vector2.ZERO)
	var bottom_right := to_local(viewport_size)
	var local_size := bottom_right - top_left
	var local_center := (top_left + bottom_right) * 0.5
	_set_boundary(
		_left_boundary,
		Vector2(100.0, local_size.y + 200.0),
		Vector2(top_left.x - 50.0, local_center.y)
	)
	_set_boundary(
		_right_boundary,
		Vector2(100.0, local_size.y + 200.0),
		Vector2(bottom_right.x + 50.0, local_center.y)
	)
	_set_boundary(
		_top_boundary,
		Vector2(local_size.x + 200.0, 100.0),
		Vector2(local_center.x, top_left.y - 50.0)
	)
	_set_boundary(
		_floor_boundary,
		Vector2(local_size.x + 200.0, 100.0),
		Vector2(local_center.x, bottom_right.y + 50.0)
	)


func _set_boundary(
	collision_shape: CollisionShape2D,
	shape_size: Vector2,
	position: Vector2
) -> void:
	var rectangle := collision_shape.shape as RectangleShape2D
	rectangle.size = shape_size
	collision_shape.position = position


func _on_food_chewed(amount: float) -> void:
	var previous_value := _stomach_progress
	_stomach_progress = clampf(previous_value + amount, 0.0, MAX_STOMACH_PROGRESS)
	if _stomach_progress != previous_value:
		_update_stomach_label()
		stomach_progress_changed.emit(_stomach_progress)


func _on_food_gone() -> void:
	_falling_food = null
	if _is_exiting:
		return
	_top_boundary.set_deferred("disabled", false)

	await get_tree().create_timer(RESPAWN_DELAY_SECONDS).timeout
	_spawn_food()


func _on_apple_consumed() -> void:
	apple_consumed.emit()


func _update_stomach_label() -> void:
	_stomach_label.text = "%d%%" % roundi(_stomach_progress)


func _exit_tree() -> void:
	_is_exiting = true
