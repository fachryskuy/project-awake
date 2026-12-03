extends RigidBody2D

@export var crumb_scene: PackedScene
@export var hp := 3
@export var crumbs_per_chew := 5
@export var drag_strength := 20.0
@export var max_drag_speed := 1200.0
@export var screen_bounce := 0.6
@export var screen_margin := 30.0

var dragging := false

func _ready() -> void:
	input_pickable = true
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	add_to_group("food")

func _input_event(_vp, event: InputEvent, _idx) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = true
		gravity_scale = 0.0

func _input(event: InputEvent) -> void:
	if dragging and event is InputEventMouseButton and not event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = false
		gravity_scale = 1.0

func _physics_process(_delta: float) -> void:
	if dragging:
		var to_mouse := get_global_mouse_position() - global_position
		linear_velocity = (to_mouse * drag_strength).limit_length(max_drag_speed)

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	var rect := get_viewport_rect().grow(-screen_margin)
	var t := state.transform
	var v := state.linear_velocity
	if t.origin.x < rect.position.x:
		t.origin.x = rect.position.x
		v.x = absf(v.x) * screen_bounce
	elif t.origin.x > rect.end.x:
		t.origin.x = rect.end.x
		v.x = -absf(v.x) * screen_bounce
	if t.origin.y < rect.position.y:
		t.origin.y = rect.position.y
		v.y = absf(v.y) * screen_bounce
	elif t.origin.y > rect.end.y:
		t.origin.y = rect.end.y
		v.y = -absf(v.y) * screen_bounce
	state.transform = t
	state.linear_velocity = v

func chew() -> void:
	hp -= 1
	for i in crumbs_per_chew:
		var c: Node2D = crumb_scene.instantiate()
		get_parent().add_child(c)
		c.global_position = global_position + Vector2(randf_range(-12, 12), randf_range(-12, 12))
	if hp <= 0:
		queue_free()
