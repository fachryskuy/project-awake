extends Button

const INK := Color("4a3b2c")

@onready var _content: VBoxContainer = %Content
@onready var _name_label: Label = %NameLabel
@onready var _rule: ColorRect = %Rule
@onready var _body_grid: GridContainer = %BodyGrid
@onready var _description_label: Label = %DescriptionLabel
@onready var _condition_one: Label = %ConditionOne
@onready var _condition_two: Label = %ConditionTwo
@onready var _condition_three: Label = %ConditionThree
@onready var _stamp: PanelContainer = %SelectedStamp

var difficulty_id := ""
var _stamp_shown := false
var _tone_tween: Tween
var _stamp_tween: Tween
var _hovered := false
var _focused := false


func _ready() -> void:
	_ignore_child_mouse(self)
	toggled.connect(_on_toggled)
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	focus_entered.connect(_set_focused.bind(true))
	focus_exited.connect(_set_focused.bind(false))
	refresh_selected_visual()


func setup(preset: Dictionary) -> void:
	difficulty_id = str(preset.get("id", ""))
	_name_label.text = str(preset.get("name", "DIFFICULTY"))
	_description_label.text = str(preset.get("description", ""))

	var name_size := 28
	var rule_alpha := 0.18
	var separation := 10
	match difficulty_id:
		"normal":
			name_size = 31
			rule_alpha = 0.28
			separation = 8
		"hard":
			name_size = 34
			rule_alpha = 0.42
			separation = 6
	_name_label.add_theme_font_size_override("font_size", name_size)
	_rule.color = Color(INK.r, INK.g, INK.b, rule_alpha)
	_content.add_theme_constant_override("separation", separation)

	var conditions: Array = preset.get("conditions", [])
	var labels := [_condition_one, _condition_two, _condition_three]
	for index in range(labels.size()):
		labels[index].text = ""
		if index < conditions.size():
			labels[index].text = "· " + str(conditions[index])

	refresh_selected_visual()


func set_layout_mode(three_columns: bool, horizontal_card: bool) -> void:
	_body_grid.columns = 2 if horizontal_card and not three_columns else 1
	var minimum_height := 250.0
	if three_columns:
		minimum_height = 300.0
	elif horizontal_card:
		minimum_height = 240.0
	custom_minimum_size = Vector2(custom_minimum_size.x, minimum_height)


func refresh_selected_visual() -> void:
	if not is_node_ready():
		return
	_update_stamp(button_pressed)


func _on_toggled(_pressed: bool) -> void:
	refresh_selected_visual()


func _update_stamp(selected: bool) -> void:
	if _stamp_shown == selected and (_stamp.visible or not selected):
		return
	_stamp_shown = selected
	if _stamp_tween != null and _stamp_tween.is_valid():
		_stamp_tween.kill()

	if selected:
		_stamp.visible = true
		_stamp.modulate.a = 0.0
		_stamp.rotation = -0.09
		_stamp_tween = create_tween().set_parallel()
		_stamp_tween.tween_property(_stamp, "modulate:a", 1.0, 0.14)
		_stamp_tween.tween_property(_stamp, "rotation", -0.035, 0.14)
	else:
		_stamp_tween = create_tween()
		_stamp_tween.tween_property(_stamp, "modulate:a", 0.0, 0.10)
		_stamp_tween.tween_callback(_hide_stamp)


func _hide_stamp() -> void:
	_stamp.visible = false


func _set_hovered(value: bool) -> void:
	_hovered = value
	_update_tone()


func _set_focused(value: bool) -> void:
	_focused = value
	_update_tone()


func _on_button_down() -> void:
	_tween_tone(0.975)


func _on_button_up() -> void:
	_update_tone()


func _update_tone() -> void:
	_tween_tone(1.035 if _hovered or _focused else 1.0)


func _tween_tone(tone: float) -> void:
	if _tone_tween != null and _tone_tween.is_valid():
		_tone_tween.kill()
	_tone_tween = create_tween()
	_tone_tween.tween_property(
		self,
		"self_modulate",
		Color(tone, tone, tone, 1.0),
		0.12
	)


func _ignore_child_mouse(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_child_mouse(child)
