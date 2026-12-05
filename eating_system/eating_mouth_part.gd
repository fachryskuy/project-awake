@tool
class_name EatingMouthPart
extends Node2D
## Renders a modular, art-directed 2D vector component of Rahmat's mouth.
## Separated from physics collision shapes so visuals can be animated independently.

enum Part {
	MOUTH_INTERIOR,
	UPPER_HEAD,
	UVULA,
	UPPER_GUMS,
	UPPER_TEETH,
	UPPER_LIP,
	LOWER_JAW,
	TONGUE,
	LOWER_GUMS,
	LOWER_TEETH,
	LOWER_LIP,
}

const OUTLINE_INK := Color(0.141, 0.078, 0.078, 1.0)
const CAVITY_VOID := Color(0.055, 0.018, 0.028, 1.0)
const CAVITY_DEPTH := Color(0.105, 0.031, 0.052, 1.0)
const CAVITY_FOLD := Color(0.165, 0.048, 0.078, 1.0)
const THROAT_MUCOSA := Color(0.247, 0.078, 0.122, 1.0)
const PALATE_SHADOW := Color(0.310, 0.105, 0.155, 1.0)
const UVULA_BASE := Color(0.545, 0.196, 0.259, 1.0)
const UVULA_SHADOW := Color(0.384, 0.122, 0.173, 1.0)

const SKIN_BASE := Color(0.769, 0.561, 0.447, 1.0)
const SKIN_SHADOW := Color(0.588, 0.400, 0.314, 1.0)
const SKIN_LIGHT := Color(0.843, 0.651, 0.541, 1.0)
const SKIN_RECESS := Color(0.455, 0.295, 0.240, 1.0)

const LIP_BASE := Color(0.655, 0.318, 0.353, 1.0)
const LIP_SHADOW := Color(0.471, 0.204, 0.239, 1.0)
const LIP_SOFT := Color(0.745, 0.412, 0.439, 1.0)

const GUM_BASE := Color(0.690, 0.318, 0.357, 1.0)
const GUM_SHADOW := Color(0.490, 0.196, 0.235, 1.0)

const TOOTH_BASE := Color(0.933, 0.894, 0.824, 1.0)
const TOOTH_SHADOW := Color(0.816, 0.761, 0.675, 1.0)

const TONGUE_BASE := Color(0.796, 0.369, 0.420, 1.0)
const TONGUE_SHADOW := Color(0.576, 0.216, 0.275, 1.0)
const TONGUE_HIGHLIGHT := Color(0.867, 0.467, 0.514, 1.0)

@export var part: Part = Part.MOUTH_INTERIOR:
	set(value):
		part = value
		queue_redraw()

var _jaw_node: Node2D
var _last_jaw_y := -1.0


func _ready() -> void:
	if part == Part.MOUTH_INTERIOR and not Engine.is_editor_hint():
		_jaw_node = get_node_or_null("../Jaw") as Node2D
		if _jaw_node != null:
			_last_jaw_y = _jaw_node.position.y
	queue_redraw()


func _process(_delta: float) -> void:
	if part != Part.MOUTH_INTERIOR or Engine.is_editor_hint():
		return
	if _jaw_node == null:
		return
	if not is_equal_approx(_jaw_node.position.y, _last_jaw_y):
		_last_jaw_y = _jaw_node.position.y
		queue_redraw()


func _draw() -> void:
	match part:
		Part.MOUTH_INTERIOR:
			_draw_mouth_interior()
		Part.UPPER_HEAD:
			_draw_upper_head()
		Part.UVULA:
			_draw_uvula()
		Part.UPPER_GUMS:
			_draw_upper_gums()
		Part.UPPER_TEETH:
			_draw_upper_teeth()
		Part.UPPER_LIP:
			_draw_upper_lip()
		Part.LOWER_JAW:
			_draw_lower_jaw()
		Part.TONGUE:
			_draw_tongue()
		Part.LOWER_GUMS:
			_draw_lower_gums()
		Part.LOWER_TEETH:
			_draw_lower_teeth()
		Part.LOWER_LIP:
			_draw_lower_lip()


func _get_jaw_offset_y() -> float:
	if _jaw_node != null:
		return clampf(_jaw_node.position.y, 0.0, 120.0)
	var sibling := get_node_or_null("../Jaw") as Node2D
	if sibling != null:
		return clampf(sibling.position.y, 0.0, 120.0)
	return 100.0


func _draw_mouth_interior() -> void:
	# Track jaw opening so the cavity never peeks out underneath the closed chin.
	var jaw_y := _get_jaw_offset_y()
	var oral_bottom := 98.0 + jaw_y
	var throat_entry_y := 108.0 + jaw_y

	# Soft ambient-occlusion fade strictly inside the lip line (x=496..558) so no halo spills outside.
	var entrance_fade := PackedVector2Array([
		Vector2(496.0, 62.0),
		Vector2(558.0, 58.0),
		Vector2(558.0, oral_bottom),
		Vector2(496.0, oral_bottom - 4.0),
	])
	var fade_clear := Color(CAVITY_VOID.r, CAVITY_VOID.g, CAVITY_VOID.b, 0.0)
	draw_polygon(entrance_fade, PackedColorArray([fade_clear, CAVITY_VOID, CAVITY_VOID, fade_clear]))

	# Main oral & throat cavity body.
	var cavity := PackedVector2Array([
		Vector2(556.0, 58.0),
		Vector2(920.0, 56.0),
	])
	_append_cubic(
		cavity,
		Vector2(920.0, 56.0),
		Vector2(1055.0, 58.0),
		Vector2(1112.0, 88.0),
		Vector2(1112.0, 175.0),
		18
	)
	cavity.append(Vector2(1112.0, 656.0))
	cavity.append(Vector2(888.0, 656.0))
	cavity.append(Vector2(888.0, throat_entry_y))
	cavity.append(Vector2(556.0, oral_bottom))
	draw_colored_polygon(cavity, CAVITY_VOID)

	# Far-cheek / buccal recess behind the teeth and tongue.
	if jaw_y > 16.0:
		var mid_y := lerpf(68.0, oral_bottom, 0.5)
		var buccal_arch := _catmull_closed([
			Vector2(565.0, 66.0),
			Vector2(760.0, 64.0),
			Vector2(925.0, 82.0),
			Vector2(948.0, mid_y + 8.0),
			Vector2(888.0, oral_bottom - 2.0),
			Vector2(565.0, oral_bottom - 4.0),
			Vector2(550.0, mid_y),
		], 10)
		draw_colored_polygon(buccal_arch, CAVITY_DEPTH)

	# Pharynx & esophagus contour walls descending into ThroatArea.
	var pharynx_right := PackedVector2Array()
	_append_cubic(
		pharynx_right,
		Vector2(825.0, 60.0),
		Vector2(962.0, 60.0),
		Vector2(1062.0, 90.0),
		Vector2(1072.0, 200.0),
		18
	)
	pharynx_right.append(Vector2(1076.0, 656.0))
	pharynx_right.append(Vector2(1112.0, 656.0))
	pharynx_right.append(Vector2(1112.0, 165.0))
	_append_cubic(
		pharynx_right,
		Vector2(1112.0, 165.0),
		Vector2(1108.0, 84.0),
		Vector2(1045.0, 58.0),
		Vector2(920.0, 56.0),
		16
	)
	pharynx_right.append(Vector2(825.0, 56.0))
	draw_colored_polygon(pharynx_right, CAVITY_FOLD)

	# Front esophageal shading band along the left side of the throat shaft.
	var pharynx_left := PackedVector2Array([
		Vector2(888.0, throat_entry_y),
		Vector2(926.0, throat_entry_y + 12.0),
		Vector2(932.0, 656.0),
		Vector2(888.0, 656.0),
	])
	draw_colored_polygon(pharynx_left, CAVITY_DEPTH)

	# Subtle esophageal folds guiding the eye down into ThroatArea.
	for ring_y in [275.0, 365.0, 460.0, 555.0]:
		if ring_y < throat_entry_y + 24.0:
			continue
		var fold := _catmull_open([
			Vector2(932.0, ring_y),
			Vector2(1004.0, ring_y + 16.0),
			Vector2(1076.0, ring_y + 4.0),
		], 8)
		draw_polyline(fold, Color(0.165, 0.047, 0.078, 0.65), 2.5, true)


func _draw_upper_head() -> void:
	# Side-profile upper face, recessed palatal rim under the instructions, and back of head/neck.
	var outer := PackedVector2Array([
		Vector2(478.0, 56.0),
	])
	_append_cubic(
		outer,
		Vector2(478.0, 56.0),
		Vector2(482.0, 48.0),
		Vector2(496.0, 46.0),
		Vector2(516.0, 47.0),
		10
	)
	_append_cubic(
		outer,
		Vector2(516.0, 47.0),
		Vector2(635.0, 48.0),
		Vector2(745.0, 48.0),
		Vector2(820.0, 42.0),
		14
	)
	_append_cubic(
		outer,
		Vector2(820.0, 42.0),
		Vector2(898.0, 34.0),
		Vector2(972.0, 18.0),
		Vector2(1075.0, 14.0),
		16
	)
	outer.append(Vector2(1164.0, 14.0))
	outer.append(Vector2(1164.0, 660.0))
	outer.append(Vector2(1102.0, 660.0))
	outer.append(Vector2(1105.0, 165.0))
	_append_cubic(
		outer,
		Vector2(1105.0, 165.0),
		Vector2(1100.0, 96.0),
		Vector2(1045.0, 64.0),
		Vector2(920.0, 60.0),
		18
	)
	outer.append(Vector2(478.0, 60.0))
	draw_colored_polygon(outer, SKIN_BASE)

	# Smoothly blended darker cutaway rim behind HUD instructions (x=478..865, no harsh step).
	var upper_recess := PackedVector2Array([
		Vector2(478.0, 56.0),
		Vector2(496.0, 46.0),
		Vector2(795.0, 46.0),
		Vector2(885.0, 36.0),
		Vector2(885.0, 60.0),
		Vector2(478.0, 60.0),
	])
	var recess_colors := PackedColorArray([
		SKIN_RECESS,
		SKIN_RECESS,
		SKIN_RECESS,
		SKIN_BASE,
		SKIN_BASE,
		SKIN_RECESS,
	])
	draw_polygon(upper_recess, recess_colors)

	# Back-of-neck & ear-side shadow on the far right.
	var neck_shadow := PackedVector2Array([
		Vector2(1126.0, 14.0),
		Vector2(1164.0, 14.0),
		Vector2(1164.0, 660.0),
		Vector2(1124.0, 660.0),
	])
	_append_cubic(
		neck_shadow,
		Vector2(1124.0, 660.0),
		Vector2(1128.0, 430.0),
		Vector2(1136.0, 210.0),
		Vector2(1126.0, 14.0),
		16
	)
	draw_colored_polygon(neck_shadow, SKIN_SHADOW)

	# Inner mucosal throat wall lining along SideCollision (x=1102..1118).
	var throat_lining := PackedVector2Array([
		Vector2(1102.0, 660.0),
		Vector2(1105.0, 165.0),
	])
	_append_cubic(
		throat_lining,
		Vector2(1105.0, 165.0),
		Vector2(1100.0, 96.0),
		Vector2(1045.0, 64.0),
		Vector2(920.0, 60.0),
		18
	)
	throat_lining.append(Vector2(855.0, 60.0))
	throat_lining.append(Vector2(855.0, 50.0))
	_append_cubic(
		throat_lining,
		Vector2(920.0, 50.0),
		Vector2(1055.0, 54.0),
		Vector2(1118.0, 90.0),
		Vector2(1122.0, 165.0),
		18
	)
	throat_lining.append(Vector2(1118.0, 660.0))
	draw_colored_polygon(throat_lining, THROAT_MUCOSA)

	# Subtle cheekbone / temple contour on the upper right.
	var cheek_contour := _catmull_open([
		Vector2(968.0, 44.0),
		Vector2(1042.0, 38.0),
		Vector2(1112.0, 52.0),
	], 10)
	draw_polyline(cheek_contour, SKIN_SHADOW, 2.5, true)

	# Outer and inner ink outlines.
	var top_outline := PackedVector2Array()
	_append_cubic(
		top_outline,
		Vector2(486.0, 49.0),
		Vector2(540.0, 47.0),
		Vector2(735.0, 49.0),
		Vector2(820.0, 42.0),
		16
	)
	_append_cubic(
		top_outline,
		Vector2(820.0, 42.0),
		Vector2(898.0, 34.0),
		Vector2(972.0, 18.0),
		Vector2(1075.0, 14.0),
		16
	)
	draw_polyline(top_outline, OUTLINE_INK, 3.0, true)

	var inner_throat_line := PackedVector2Array()
	_append_cubic(
		inner_throat_line,
		Vector2(915.0, 60.0),
		Vector2(1045.0, 64.0),
		Vector2(1100.0, 96.0),
		Vector2(1105.0, 165.0),
		18
	)
	inner_throat_line.append(Vector2(1102.0, 660.0))
	draw_polyline(inner_throat_line, OUTLINE_INK, 3.0, true)


func _draw_uvula() -> void:
	var palate := PackedVector2Array([
		Vector2(675.0, 56.0),
		Vector2(954.0, 56.0),
		Vector2(974.0, 76.0),
	])
	_append_cubic(
		palate,
		Vector2(974.0, 76.0),
		Vector2(950.0, 76.0),
		Vector2(944.0, 102.0),
		Vector2(930.0, 104.0),
		12
	)
	_append_cubic(
		palate,
		Vector2(930.0, 104.0),
		Vector2(916.0, 104.0),
		Vector2(914.0, 76.0),
		Vector2(894.0, 70.0),
		12
	)
	_append_cubic(
		palate,
		Vector2(894.0, 70.0),
		Vector2(825.0, 68.0),
		Vector2(745.0, 65.0),
		Vector2(675.0, 61.0),
		10
	)
	draw_colored_polygon(palate, PALATE_SHADOW)

	var uvula_body := _catmull_closed([
		Vector2(918.0, 68.0),
		Vector2(939.0, 68.0),
		Vector2(940.0, 96.0),
		Vector2(928.0, 103.0),
		Vector2(917.0, 94.0),
	], 8)
	draw_colored_polygon(uvula_body, UVULA_BASE)

	var uvula_shade := _catmull_closed([
		Vector2(928.0, 72.0),
		Vector2(939.0, 72.0),
		Vector2(939.0, 96.0),
		Vector2(929.0, 102.0),
	], 6)
	draw_colored_polygon(uvula_shade, UVULA_SHADOW)

	var outline := PackedVector2Array()
	_append_cubic(
		outline,
		Vector2(715.0, 62.0),
		Vector2(825.0, 67.0),
		Vector2(900.0, 69.0),
		Vector2(914.0, 77.0),
		14
	)
	_append_cubic(
		outline,
		Vector2(914.0, 77.0),
		Vector2(916.0, 104.0),
		Vector2(930.0, 105.0),
		Vector2(940.0, 95.0),
		12
	)
	_append_cubic(
		outline,
		Vector2(940.0, 95.0),
		Vector2(944.0, 77.0),
		Vector2(952.0, 74.0),
		Vector2(974.0, 76.0),
		10
	)
	draw_polyline(outline, OUTLINE_INK, 2.2, true)


func _draw_upper_gums() -> void:
	# Smoothly scalloped gumline wrapping the upper tooth roots cleanly into the soft palate.
	var gums := PackedVector2Array([
		Vector2(494.0, 54.0),
		Vector2(704.0, 55.0),
	])
	_append_cubic(
		gums,
		Vector2(704.0, 55.0),
		Vector2(724.0, 57.0),
		Vector2(720.0, 62.0),
		Vector2(692.0, 63.0),
		10
	)
	gums.append(Vector2(494.0, 63.0))
	draw_colored_polygon(gums, GUM_BASE)

	var gum_top_shadow := PackedVector2Array([
		Vector2(494.0, 54.0),
		Vector2(716.0, 55.0),
		Vector2(716.0, 58.5),
		Vector2(494.0, 58.5),
	])
	draw_colored_polygon(gum_top_shadow, GUM_SHADOW)

	# Scalloped gum contour dipping slightly between teeth.
	var gum_line := _catmull_open([
		Vector2(496.0, 62.0),
		Vector2(530.5, 64.5),
		Vector2(558.5, 64.5),
		Vector2(595.5, 64.0),
		Vector2(638.5, 63.5),
		Vector2(684.0, 62.5),
		Vector2(716.0, 60.0),
	], 6)
	draw_polyline(gum_line, OUTLINE_INK, 2.2, true)


func _draw_upper_teeth() -> void:
	# Front incisor, slightly pointed canine, premolar, and two rounded molars.
	_draw_upper_tooth(502.0, 530.0, 60.0, 79.0, 6.0, 0.0)
	_draw_upper_tooth(531.0, 558.0, 60.0, 81.0, 7.0, 2.0)
	_draw_upper_tooth(559.0, 595.0, 60.0, 75.0, 7.0, 0.0)
	_draw_upper_tooth(596.0, 638.0, 60.0, 74.0, 8.0, -1.5)
	_draw_upper_tooth(639.0, 682.0, 60.0, 73.0, 8.0, -1.5)


func _draw_upper_tooth(
	x0: float,
	x1: float,
	top_y: float,
	bot_y: float,
	radius: float,
	center_cusp_offset: float
) -> void:
	var pts := _tooth_polygon(x0, x1, top_y, bot_y, radius, true, center_cusp_offset)
	var shade := PackedVector2Array([
		Vector2(x0 + 1.0, top_y),
		Vector2(x1 - 1.0, top_y),
		Vector2(x1 - 1.0, top_y + 5.0),
		Vector2(x0 + 1.0, top_y + 5.0),
	])
	draw_colored_polygon(pts, TOOTH_BASE)
	draw_colored_polygon(shade, TOOTH_SHADOW)
	_draw_closed_outline(pts, OUTLINE_INK, 2.2)


func _draw_upper_lip() -> void:
	# Integrated side-profile upper lip emerging smoothly from the philtrum into the mouth opening.
	var lip := PackedVector2Array()
	_append_cubic(
		lip,
		Vector2(494.0, 48.0),
		Vector2(478.0, 49.0),
		Vector2(465.0, 56.0),
		Vector2(463.0, 65.0),
		12
	)
	_append_cubic(
		lip,
		Vector2(463.0, 65.0),
		Vector2(464.0, 72.0),
		Vector2(484.0, 71.0),
		Vector2(503.0, 63.0),
		12
	)
	lip.append(Vector2(503.0, 53.0))
	draw_colored_polygon(lip, LIP_BASE)

	var lip_light := _catmull_closed([
		Vector2(482.0, 52.0),
		Vector2(469.0, 57.0),
		Vector2(468.0, 62.0),
		Vector2(486.0, 58.0),
	], 6)
	draw_colored_polygon(lip_light, LIP_SOFT)

	var lip_shade := _catmull_closed([
		Vector2(467.0, 65.0),
		Vector2(478.0, 70.0),
		Vector2(500.0, 64.0),
		Vector2(496.0, 60.0),
	], 6)
	draw_colored_polygon(lip_shade, LIP_SHADOW)

	# Continuous outer silhouette outline.
	var lip_outline := PackedVector2Array()
	_append_cubic(
		lip_outline,
		Vector2(494.0, 48.0),
		Vector2(478.0, 49.0),
		Vector2(465.0, 56.0),
		Vector2(463.0, 65.0),
		12
	)
	_append_cubic(
		lip_outline,
		Vector2(463.0, 65.0),
		Vector2(464.0, 72.0),
		Vector2(484.0, 71.0),
		Vector2(503.0, 63.0),
		12
	)
	draw_polyline(lip_outline, OUTLINE_INK, 3.0, true)


func _draw_lower_jaw() -> void:
	# Sculpted human lower jaw: soft mentolabial chin dip, rounded chin, curved mandible, and neck.
	var jaw_body := PackedVector2Array([
		Vector2(486.0, 88.0),
		Vector2(894.0, 102.0),
	])
	_append_cubic(
		jaw_body,
		Vector2(894.0, 102.0),
		Vector2(902.0, 104.0),
		Vector2(902.0, 122.0),
		Vector2(902.0, 145.0),
		10
	)
	jaw_body.append(Vector2(902.0, 665.0))
	jaw_body.append(Vector2(822.0, 665.0))
	_append_cubic(
		jaw_body,
		Vector2(822.0, 665.0),
		Vector2(834.0, 455.0),
		Vector2(834.0, 320.0),
		Vector2(786.0, 248.0),
		18
	)
	_append_cubic(
		jaw_body,
		Vector2(786.0, 248.0),
		Vector2(732.0, 232.0),
		Vector2(620.0, 200.0),
		Vector2(516.0, 180.0),
		18
	)
	_append_cubic(
		jaw_body,
		Vector2(516.0, 180.0),
		Vector2(464.0, 174.0),
		Vector2(452.0, 138.0),
		Vector2(470.0, 108.0),
		16
	)
	jaw_body.append(Vector2(486.0, 88.0))
	draw_colored_polygon(jaw_body, SKIN_BASE)

	# Under-chin, mandible, and neck cel-shading (light from upper-left).
	var jaw_shadow := PackedVector2Array([
		Vector2(474.0, 154.0),
	])
	_append_cubic(
		jaw_shadow,
		Vector2(474.0, 154.0),
		Vector2(565.0, 174.0),
		Vector2(715.0, 204.0),
		Vector2(804.0, 230.0),
		18
	)
	_append_cubic(
		jaw_shadow,
		Vector2(804.0, 230.0),
		Vector2(846.0, 280.0),
		Vector2(852.0, 425.0),
		Vector2(848.0, 665.0),
		16
	)
	jaw_shadow.append(Vector2(822.0, 665.0))
	_append_cubic(
		jaw_shadow,
		Vector2(822.0, 665.0),
		Vector2(834.0, 455.0),
		Vector2(834.0, 320.0),
		Vector2(786.0, 248.0),
		18
	)
	_append_cubic(
		jaw_shadow,
		Vector2(786.0, 248.0),
		Vector2(732.0, 232.0),
		Vector2(620.0, 200.0),
		Vector2(516.0, 180.0),
		18
	)
	_append_cubic(
		jaw_shadow,
		Vector2(516.0, 180.0),
		Vector2(486.0, 176.0),
		Vector2(474.0, 166.0),
		Vector2(474.0, 154.0),
		10
	)
	draw_colored_polygon(jaw_shadow, SKIN_SHADOW)

	# Subtle mucosal floor along the back of the tongue & throat-front wall (JawSideCollision).
	var mouth_floor_mucosa := PackedVector2Array([
		Vector2(695.0, 98.0),
		Vector2(894.0, 102.0),
	])
	_append_cubic(
		mouth_floor_mucosa,
		Vector2(894.0, 102.0),
		Vector2(902.0, 104.0),
		Vector2(902.0, 122.0),
		Vector2(902.0, 145.0),
		10
	)
	mouth_floor_mucosa.append(Vector2(902.0, 665.0))
	mouth_floor_mucosa.append(Vector2(882.0, 665.0))
	mouth_floor_mucosa.append(Vector2(882.0, 112.0))
	mouth_floor_mucosa.append(Vector2(695.0, 107.0))
	draw_colored_polygon(mouth_floor_mucosa, THROAT_MUCOSA)

	# Jawline crease defining the mandible curve.
	var mandible_crease := _catmull_open([
		Vector2(665.0, 156.0),
		Vector2(752.0, 182.0),
		Vector2(800.0, 232.0),
	], 8)
	draw_polyline(mandible_crease, SKIN_SHADOW, 2.5, true)

	# Outer chin/jaw/neck outline and inner throat-wall outline.
	var outer_outline := PackedVector2Array()
	_append_cubic(
		outer_outline,
		Vector2(470.0, 108.0),
		Vector2(452.0, 138.0),
		Vector2(464.0, 174.0),
		Vector2(516.0, 180.0),
		16
	)
	_append_cubic(
		outer_outline,
		Vector2(516.0, 180.0),
		Vector2(620.0, 200.0),
		Vector2(732.0, 232.0),
		Vector2(786.0, 248.0),
		18
	)
	_append_cubic(
		outer_outline,
		Vector2(786.0, 248.0),
		Vector2(834.0, 320.0),
		Vector2(834.0, 455.0),
		Vector2(822.0, 665.0),
		18
	)
	draw_polyline(outer_outline, OUTLINE_INK, 3.0, true)

	var throat_outline := PackedVector2Array()
	_append_cubic(
		throat_outline,
		Vector2(886.0, 102.0),
		Vector2(902.0, 103.0),
		Vector2(902.0, 120.0),
		Vector2(902.0, 145.0),
		10
	)
	throat_outline.append(Vector2(902.0, 665.0))
	draw_polyline(throat_outline, OUTLINE_INK, 3.0, true)


func _draw_tongue() -> void:
	# Smooth curved tongue resting cleanly along the lower jaw slope and tapering into the throat.
	var tongue := PackedVector2Array()
	_append_cubic(
		tongue,
		Vector2(536.0, 96.0),
		Vector2(538.0, 77.0),
		Vector2(588.0, 68.0),
		Vector2(660.0, 71.0),
		16
	)
	_append_cubic(
		tongue,
		Vector2(660.0, 71.0),
		Vector2(746.0, 74.0),
		Vector2(838.0, 84.0),
		Vector2(892.0, 106.0),
		18
	)
	_append_cubic(
		tongue,
		Vector2(892.0, 106.0),
		Vector2(840.0, 106.0),
		Vector2(760.0, 105.0),
		Vector2(536.0, 104.0),
		12
	)
	draw_colored_polygon(tongue, TONGUE_BASE)

	# Upper tongue surface highlight.
	var tongue_top := _catmull_closed([
		Vector2(566.0, 79.0),
		Vector2(658.0, 74.0),
		Vector2(760.0, 80.0),
		Vector2(658.0, 86.0),
	], 8)
	draw_colored_polygon(tongue_top, TONGUE_HIGHLIGHT)

	# Back & root tongue shadow tapering cleanly into the throat entrance.
	var tongue_back := PackedVector2Array()
	_append_cubic(
		tongue_back,
		Vector2(736.0, 88.0),
		Vector2(805.0, 92.0),
		Vector2(855.0, 98.0),
		Vector2(892.0, 106.0),
		12
	)
	_append_cubic(
		tongue_back,
		Vector2(892.0, 106.0),
		Vector2(840.0, 106.0),
		Vector2(760.0, 105.0),
		Vector2(536.0, 104.0),
		12
	)
	tongue_back.append(Vector2(536.0, 97.0))
	_append_cubic(
		tongue_back,
		Vector2(536.0, 97.0),
		Vector2(635.0, 99.0),
		Vector2(695.0, 95.0),
		Vector2(736.0, 88.0),
		10
	)
	draw_colored_polygon(tongue_back, TONGUE_SHADOW)

	# Central tongue groove.
	var crease := _catmull_open([
		Vector2(582.0, 86.0),
		Vector2(668.0, 83.0),
		Vector2(760.0, 91.0),
	], 10)
	draw_polyline(crease, TONGUE_SHADOW, 2.2, true)

	# Top tongue contour outline.
	var top_outline := PackedVector2Array()
	_append_cubic(
		top_outline,
		Vector2(536.0, 96.0),
		Vector2(538.0, 77.0),
		Vector2(588.0, 68.0),
		Vector2(660.0, 71.0),
		16
	)
	_append_cubic(
		top_outline,
		Vector2(660.0, 71.0),
		Vector2(746.0, 74.0),
		Vector2(838.0, 84.0),
		Vector2(892.0, 106.0),
		18
	)
	draw_polyline(top_outline, OUTLINE_INK, 2.5, true)


func _draw_lower_gums() -> void:
	# Smoothly scalloped lower gum arch tapering cleanly behind the last molar.
	var gums := PackedVector2Array([
		Vector2(492.0, 89.0),
	])
	_append_cubic(
		gums,
		Vector2(492.0, 89.0),
		Vector2(585.0, 92.0),
		Vector2(675.0, 96.0),
		Vector2(708.0, 102.0),
		14
	)
	_append_cubic(
		gums,
		Vector2(708.0, 102.0),
		Vector2(700.0, 107.0),
		Vector2(610.0, 107.0),
		Vector2(492.0, 104.0),
		14
	)
	draw_colored_polygon(gums, GUM_BASE)

	var gum_shadow := PackedVector2Array([
		Vector2(492.0, 97.0),
		Vector2(704.0, 102.0),
		Vector2(694.0, 107.0),
		Vector2(492.0, 104.0),
	])
	draw_colored_polygon(gum_shadow, GUM_SHADOW)

	var gum_top := _catmull_open([
		Vector2(494.0, 90.0),
		Vector2(530.5, 89.0),
		Vector2(558.5, 90.0),
		Vector2(595.5, 92.0),
		Vector2(638.5, 94.0),
		Vector2(684.0, 97.0),
		Vector2(706.0, 101.0),
	], 6)
	draw_polyline(gum_top, OUTLINE_INK, 2.2, true)


func _draw_lower_teeth() -> void:
	# Lower teeth aligned with UpperTeeth when Jaw closes.
	_draw_lower_tooth(502.0, 530.0, 74.0, 91.0, 6.0, 0.0)
	_draw_lower_tooth(531.0, 558.0, 73.0, 92.0, 7.0, 2.0)
	_draw_lower_tooth(559.0, 595.0, 77.0, 93.0, 7.0, 0.0)
	_draw_lower_tooth(596.0, 638.0, 79.0, 95.0, 8.0, -1.5)
	_draw_lower_tooth(639.0, 682.0, 81.0, 97.0, 8.0, -1.5)


func _draw_lower_tooth(
	x0: float,
	x1: float,
	top_y: float,
	bot_y: float,
	radius: float,
	center_cusp_offset: float
) -> void:
	var pts := _tooth_polygon(x0, x1, top_y, bot_y, radius, false, center_cusp_offset)
	var shade := PackedVector2Array([
		Vector2(x0 + 1.0, bot_y - 5.0),
		Vector2(x1 - 1.0, bot_y - 5.0),
		Vector2(x1 - 1.0, bot_y),
		Vector2(x0 + 1.0, bot_y),
	])
	draw_colored_polygon(pts, TOOTH_BASE)
	draw_colored_polygon(shade, TOOTH_SHADOW)
	_draw_closed_outline(pts, OUTLINE_INK, 2.2)


func _draw_lower_lip() -> void:
	# Integrated side-profile lower lip curving seamlessly into the mentolabial chin dip.
	var lip := PackedVector2Array([
		Vector2(502.0, 87.0),
	])
	_append_cubic(
		lip,
		Vector2(502.0, 87.0),
		Vector2(486.0, 77.0),
		Vector2(467.0, 79.0),
		Vector2(463.0, 91.0),
		12
	)
	_append_cubic(
		lip,
		Vector2(463.0, 91.0),
		Vector2(462.0, 100.0),
		Vector2(468.0, 106.0),
		Vector2(474.0, 108.0),
		12
	)
	lip.append(Vector2(502.0, 103.0))
	draw_colored_polygon(lip, LIP_BASE)

	var lip_light := _catmull_closed([
		Vector2(482.0, 82.0),
		Vector2(470.0, 87.0),
		Vector2(469.0, 93.0),
		Vector2(488.0, 89.0),
	], 6)
	draw_colored_polygon(lip_light, LIP_SOFT)

	var lip_shade := _catmull_closed([
		Vector2(467.0, 98.0),
		Vector2(476.0, 106.0),
		Vector2(499.0, 102.0),
		Vector2(494.0, 96.0),
	], 6)
	draw_colored_polygon(lip_shade, LIP_SHADOW)

	# Continuous outer lip contour flowing into the chin outline at (470, 108).
	var lip_outline := PackedVector2Array()
	_append_cubic(
		lip_outline,
		Vector2(502.0, 87.0),
		Vector2(486.0, 77.0),
		Vector2(467.0, 79.0),
		Vector2(463.0, 91.0),
		12
	)
	_append_cubic(
		lip_outline,
		Vector2(463.0, 91.0),
		Vector2(462.0, 99.0),
		Vector2(466.0, 105.0),
		Vector2(470.0, 108.0),
		12
	)
	draw_polyline(lip_outline, OUTLINE_INK, 3.0, true)


func _tooth_polygon(
	x0: float,
	x1: float,
	top_y: float,
	bot_y: float,
	radius: float,
	round_bottom: bool,
	center_cusp_offset: float
) -> PackedVector2Array:
	var r := minf(radius, minf((x1 - x0) * 0.45, (bot_y - top_y) * 0.7))
	var mid_x := (x0 + x1) * 0.5
	var pts := PackedVector2Array()
	if round_bottom:
		pts.append(Vector2(x0, top_y))
		pts.append(Vector2(x1, top_y))
		_append_arc(pts, Vector2(x1 - r, bot_y - r), r, 0.0, PI * 0.5, 5)
		if absf(center_cusp_offset) > 0.1:
			pts.append(Vector2(mid_x, bot_y + center_cusp_offset))
		_append_arc(pts, Vector2(x0 + r, bot_y - r), r, PI * 0.5, PI, 5)
	else:
		_append_arc(pts, Vector2(x0 + r, top_y + r), r, PI, PI * 1.5, 5)
		if absf(center_cusp_offset) > 0.1:
			pts.append(Vector2(mid_x, top_y - center_cusp_offset))
		_append_arc(pts, Vector2(x1 - r, top_y + r), r, PI * 1.5, TAU, 5)
		pts.append(Vector2(x1, bot_y))
		pts.append(Vector2(x0, bot_y))
	return pts


func _append_arc(
	pts: PackedVector2Array,
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float,
	steps: int
) -> void:
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var angle := lerpf(start_angle, end_angle, t)
		pts.append(center + Vector2(cos(angle), sin(angle)) * radius)


func _append_cubic(
	pts: PackedVector2Array,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	p3: Vector2,
	steps: int
) -> void:
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var u := 1.0 - t
		var point := (
			u * u * u * p0
			+ 3.0 * u * u * t * p1
			+ 3.0 * u * t * t * p2
			+ t * t * t * p3
		)
		pts.append(point)


func _catmull_closed(control_pts: Array[Vector2], steps_per_seg: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	var count := control_pts.size()
	if count < 3:
		return result
	for i in range(count):
		var p0 := control_pts[(i - 1 + count) % count]
		var p1 := control_pts[i]
		var p2 := control_pts[(i + 1) % count]
		var p3 := control_pts[(i + 2) % count]
		for s in range(steps_per_seg):
			var t := float(s) / float(steps_per_seg)
			result.append(_catmull_eval(p0, p1, p2, p3, t))
	return result


func _catmull_open(control_pts: Array[Vector2], steps_per_seg: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	var count := control_pts.size()
	if count < 2:
		return result
	for i in range(count - 1):
		var p0 := control_pts[maxi(i - 1, 0)]
		var p1 := control_pts[i]
		var p2 := control_pts[i + 1]
		var p3 := control_pts[mini(i + 2, count - 1)]
		for s in range(steps_per_seg):
			var t := float(s) / float(steps_per_seg)
			result.append(_catmull_eval(p0, p1, p2, p3, t))
	result.append(control_pts[count - 1])
	return result


func _catmull_eval(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		2.0 * p1
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func _draw_closed_outline(pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	var loop := PackedVector2Array(pts)
	loop.append(pts[0])
	loop.append(pts[1])
	draw_polyline(loop, color, width, true)
