class_name BreathTargetCircle
extends Control

@export var target_color: Color = Color("#fbbf24")
@export var moving_color: Color = Color("#5eead4")
@export var perfect_color: Color = Color("#34d399")
@export var line_width: float = 4.0

var _progress: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func set_progress(progress: float) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()


func contains_screen_point(screen_position: Vector2) -> bool:
	var local_position := get_global_transform_with_canvas().affine_inverse() * screen_position
	var center := size * 0.5
	var hit_radius := minf(size.x, size.y) * 0.28
	return local_position.distance_to(center) <= hit_radius


func _draw() -> void:
	var center := size * 0.5
	var hit_radius := minf(size.x, size.y) * 0.28
	if hit_radius <= 0.0:
		return

	var approach_radius := lerpf(hit_radius * 1.7, hit_radius, _progress)
	draw_circle(center, hit_radius, Color("#162a3a"))
	draw_arc(center, hit_radius, 0.0, TAU, 64, target_color, line_width, true)
	draw_arc(center, approach_radius, 0.0, TAU, 64, moving_color, line_width, true)
	draw_circle(center, hit_radius * 0.28, perfect_color)
