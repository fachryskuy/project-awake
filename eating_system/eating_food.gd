class_name EatingFood
extends RigidBody2D

@export var crumb_scene: PackedScene
@export var hp := 3
@export var crumbs_per_chew := 5

var _dragging := false
var _drag_target := Vector2.ZERO
var _interpolation_mode_before_drag := Node.PHYSICS_INTERPOLATION_MODE_INHERIT


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	gravity_scale = 1.0
	lock_rotation = true
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	_drag_target = global_position
	add_to_group("food")


func start_drag() -> void:
	_dragging = true
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "food_pickup")
	_interpolation_mode_before_drag = physics_interpolation_mode
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	reset_physics_interpolation()
	freeze = true
	linear_velocity = Vector2.ZERO
	_drag_target = global_position


func drag_to(world_position: Vector2) -> void:
	_drag_target = world_position


func stop_drag() -> void:
	_dragging = false
	freeze = false
	linear_velocity = Vector2.ZERO
	physics_interpolation_mode = _interpolation_mode_before_drag
	reset_physics_interpolation()


func _physics_process(_delta: float) -> void:
	if _dragging and global_position.distance_squared_to(_drag_target) > 0.01:
		global_position = _drag_target


func chew() -> void:
	hp -= 1
	for _i in range(crumbs_per_chew):
		var crumb := crumb_scene.instantiate() as Node2D
		get_parent().add_child(crumb)
		crumb.global_position = global_position + Vector2(
			randf_range(-12.0, 12.0),
			randf_range(-12.0, 12.0)
		)
	var audio := get_node_or_null("/root/AudioManager")
	if hp <= 0:
		if audio != null:
			audio.call("play_sfx", "food_crumb_break")
		get_parent().queue_free()
	else:
		if audio != null:
			audio.call("play_sfx", "food_chew")
