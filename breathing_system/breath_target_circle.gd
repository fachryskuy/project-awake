class_name BreathTargetCircle
extends Control

const TARGET_TEXTURE: Texture2D = preload("res://assets/breath_ui/breath_hitcircle.png")
const APPROACH_TEXTURE: Texture2D = preload(
	"res://assets/breath_ui/breath_approachHitcircle.png"
)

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
	var hit_diameter := minf(size.x, size.y) * 0.56
	if hit_diameter <= 0.0:
		return

	var approach_diameter := lerpf(hit_diameter * 1.7, hit_diameter, _progress)
	draw_texture_rect(TARGET_TEXTURE, _centered_rect(hit_diameter), false)
	draw_texture_rect(
		APPROACH_TEXTURE,
		_centered_rect(approach_diameter),
		false
	)


func _centered_rect(diameter: float) -> Rect2:
	var texture_size := Vector2.ONE * diameter
	return Rect2((size - texture_size) * 0.5, texture_size)
