class_name DifficultySelect
extends Control

const CARD_SCENE := preload("res://Scene/difficulty_card.tscn")
const CARD_SCRIPT := preload("res://Script/difficulty_card.gd")
const GAMEPLAY_SCENE := "res://Scene/main.tscn"
const MENU_SCENE := "res://Scene/main_menu.tscn"
const FADE_SECONDS := 0.18

@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _card_grid: GridContainer = %CardGrid
@onready var _outer_margin: MarginContainer = %OuterMargin
@onready var _start_button: Button = %StartButton
@onready var _back_button: Button = %BackButton
@onready var _status_label: Label = %StatusLabel
@onready var _fade_overlay: ColorRect = %FadeOverlay

var _selected_difficulty := ""
var _cards: Array = []
var _starting := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_cards()
	_setup_ui_audio()
	select_difficulty("")
	_apply_responsive_layout()
	resized.connect(_apply_responsive_layout)
	if not _cards.is_empty():
		_cards[0].grab_focus()


func select_difficulty(difficulty: String) -> bool:
	var valid := DifficultyDirector.is_valid_base_difficulty(difficulty)
	_selected_difficulty = difficulty if valid else ""

	for card in _cards:
		card.set_pressed_no_signal(card.difficulty_id == _selected_difficulty)
		card.refresh_selected_visual()

	_update_selection_ui()
	return valid


func get_selected_difficulty() -> String:
	return _selected_difficulty


func confirm_selection() -> bool:
	if not DifficultyDirector.is_valid_base_difficulty(_selected_difficulty):
		return false
	GameManager.set_selected_difficulty(_selected_difficulty)
	return true


func _build_cards() -> void:
	var group := ButtonGroup.new()
	group.allow_unpress = false

	for difficulty_value in DifficultyDirector.get_base_difficulty_order():
		var difficulty := str(difficulty_value)
		var preset: Dictionary = DifficultyDirector.get_preset(difficulty)
		if preset.is_empty():
			continue
		var card: CARD_SCRIPT = CARD_SCENE.instantiate()
		_card_grid.add_child(card)
		card.button_group = group
		card.setup(preset)
		card.toggled.connect(_on_card_toggled.bind(card))
		_cards.append(card)


func _on_card_toggled(pressed: bool, card: CARD_SCRIPT) -> void:
	if _starting or not pressed:
		return
	AudioManager.play_sfx("ui_click")
	_selected_difficulty = card.difficulty_id
	_update_selection_ui()


func _update_selection_ui() -> void:
	var has_selection := DifficultyDirector.is_valid_base_difficulty(_selected_difficulty)
	_start_button.disabled = not has_selection

	if has_selection:
		var preset := DifficultyDirector.get_preset(_selected_difficulty)
		var display_name := str(preset.get("name", "")).capitalize()
		_status_label.text = "%s selected. Your new campaign begins when you start." % display_name
	else:
		_status_label.text = "Select a difficulty to begin."


func _on_start_button_pressed() -> void:
	if _starting or not DifficultyDirector.is_valid_base_difficulty(_selected_difficulty):
		return
	var creation := SaveManager.create_new_game(_selected_difficulty)
	if not bool(creation.get("ok", false)):
		_status_label.text = str(creation.get("error", "Could not create the save."))
		return
	confirm_selection()
	AudioManager.play_sfx("ui_new_game")

	_starting = true
	_start_button.disabled = true
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	var tween := create_tween()
	tween.tween_property(_fade_overlay, "modulate:a", 1.0, FADE_SECONDS)
	tween.tween_callback(_open_gameplay)


func _open_gameplay() -> void:
	var error := get_tree().change_scene_to_file(GAMEPLAY_SCENE)
	if error == OK:
		return

	_starting = false
	_start_button.disabled = false
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_selection_ui()
	create_tween().tween_property(_fade_overlay, "modulate:a", 0.0, FADE_SECONDS)
	push_error("DifficultySelect: could not load the gameplay scene.")


func _on_back_button_pressed() -> void:
	if _starting:
		return
	AudioManager.play_sfx("ui_cancel")
	get_tree().change_scene_to_file(MENU_SCENE)


func _setup_ui_audio() -> void:
	AudioManager.attach_ui_button_sounds(_start_button, "")
	AudioManager.attach_ui_button_sounds(_back_button, "")
	for card in _cards:
		AudioManager.attach_ui_button_sounds(card, "")


func _unhandled_input(event: InputEvent) -> void:
	if _starting:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_back_button_pressed()


func _apply_responsive_layout() -> void:
	var width := size.x
	var three_columns := width >= 820.0
	var horizontal_card := width >= 600.0

	_card_grid.columns = 3 if three_columns else 1
	_card_grid.add_theme_constant_override("h_separation", 20 if three_columns else 12)
	_card_grid.add_theme_constant_override("v_separation", 14)
	for card in _cards:
		card.set_layout_mode(three_columns, horizontal_card)

	_title_label.add_theme_font_size_override(
		"font_size",
		clampi(int(width / 32.0), 20, 36)
	)
	_subtitle_label.add_theme_font_size_override(
		"font_size",
		16 if width >= 720.0 else 14
	)
	_status_label.add_theme_font_size_override(
		"font_size",
		13 if width >= 600.0 else 12
	)

	var horizontal_margin := 18
	if width >= 900.0:
		horizontal_margin = 36
	elif width >= 600.0:
		horizontal_margin = 28
	var vertical_margin := 18 if width < 600.0 else 24
	_outer_margin.add_theme_constant_override("margin_left", horizontal_margin)
	_outer_margin.add_theme_constant_override("margin_right", horizontal_margin)
	_outer_margin.add_theme_constant_override("margin_top", vertical_margin)
	_outer_margin.add_theme_constant_override("margin_bottom", vertical_margin)

	_back_button.custom_minimum_size.x = 132.0 if width >= 600.0 else 104.0
	_start_button.custom_minimum_size.x = 210.0 if width >= 600.0 else 156.0
