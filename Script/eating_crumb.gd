class_name EatingCrumb
extends RigidBody2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	gravity_scale = 1.0
	add_to_group("crumb")
