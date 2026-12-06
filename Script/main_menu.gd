extends Control

const PIXEL_FONT := preload("res://assets/fonts/PressStart2P-Regular.ttf")
const NEW_GAME_CUTSCENE_SCENE := "res://Scene/new_game_cutscene.tscn"

@export_file("*.tscn") var gameplay_scene: String = "res://Scene/main.tscn"

@onready var _new_game_button: TextureButton = %New_Game_Button
@onready var _continue_button: TextureButton = %Continue_Button
@onready var _status_label: Label = %StatusLabel
@onready var _confirm_overlay: Control = %ConfirmOverlay
@onready var _confirm_label: Label = %ConfirmLabel
@onready var _cancel_confirm_button: Button = %CancelConfirmButton
@onready var _confirm_overwrite_button: Button = %ConfirmOverwriteButton
@onready var _intro_fade: ColorRect = $IntroFade


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_confirm_overlay.visible = false
	_style_confirm_button(_cancel_confirm_button)
	_style_confirm_button(_confirm_overwrite_button)
	refresh_save_state()
	var tween := create_tween()
	tween.tween_property(_intro_fade, "color:a", 0.0, 0.8)
	tween.tween_callback(_finish_intro_fade)


func _finish_intro_fade() -> void:
	_intro_fade.hide()
	_intro_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


func refresh_save_state() -> void:
	var summary := SaveManager.get_campaign_summary()
	var can_continue := bool(summary.get("can_continue", false))
	_continue_button.disabled = not can_continue
	_continue_button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if can_continue else Control.CURSOR_ARROW
	)

	var status := str(summary.get("status", SaveManager.STATUS_EMPTY))
	if status == SaveManager.STATUS_INVALID:
		_status_label.text = "Saved campaign could not be loaded (%s)." % str(
			summary.get("error", "corrupted or unsupported")
		)
		_status_label.visible = true
	elif bool(summary.get("recovered", false)):
		_status_label.text = "Autosave recovered from backup."
		_status_label.visible = true
	else:
		_status_label.text = ""
		_status_label.visible = false


func _on_new_game_button_pressed() -> void:
	SfxManager.play_click()
	var summary := SaveManager.get_campaign_summary()
	if bool(summary.get("has_existing_save", false)):
		_show_overwrite_confirmation(summary)
		return
	_start_new_game()


func _on_continue_button_pressed() -> void:
	SfxManager.play_click()
	if not SaveManager.can_continue():
		refresh_save_state()
		return
	var result := SaveManager.prepare_continue()
	if not bool(result.get("ok", false)):
		_status_label.text = "Saved campaign could not be loaded (%s)." % str(
			result.get("error", "unknown error")
		)
		_status_label.visible = true
		refresh_save_state()
		return
	if gameplay_scene == "":
		push_error("MainMenu: gameplay_scene is not assigned.")
		return
	get_tree().change_scene_to_file(gameplay_scene)


func _show_overwrite_confirmation(summary: Dictionary) -> void:
	if str(summary.get("status", "")) == SaveManager.STATUS_INVALID:
		_confirm_label.text = (
			"An unreadable or unsupported save file was found.\n"
			+ "Starting a new game will replace it.\n"
			+ "The existing file is kept until you start."
		)
	else:
		_confirm_label.text = (
			"Starting a new game will overwrite your existing save.\n"
			+ "Your current progress is kept until you start."
		)
	_confirm_overlay.visible = true
	_cancel_confirm_button.grab_focus()


func _on_overwrite_confirmed() -> void:
	SfxManager.play_click()
	_confirm_overlay.visible = false
	_start_new_game()


func _on_overwrite_cancelled() -> void:
	SfxManager.play_click()
	_confirm_overlay.visible = false
	_new_game_button.grab_focus()


func _start_new_game() -> void:
	if gameplay_scene == "":
		push_error("MainMenu: gameplay_scene is not assigned.")
		return

	var creation := SaveManager.create_new_game(GameManager.DEFAULT_DIFFICULTY)
	if not bool(creation.get("ok", false)):
		_status_label.text = str(creation.get("error", "Could not create the save."))
		_status_label.visible = true
		return

	var error := get_tree().change_scene_to_file(NEW_GAME_CUTSCENE_SCENE)
	if error != OK:
		_status_label.text = "Could not open the opening scenes."
		_status_label.visible = true
		push_error("MainMenu: could not load the new-game cutscene.")


func _on_quit_button_pressed() -> void:
	SfxManager.play_click()
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if not _confirm_overlay.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_overwrite_cancelled()


func _style_confirm_button(button: Button) -> void:
	button.add_theme_font_override("font", PIXEL_FONT)
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", Color(0.905, 0.858, 0.776, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.968, 0.909, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.968, 0.909, 1.0))
	button.add_theme_stylebox_override(
		"normal", _make_style(Color(0, 0, 0, 0), Color(0.796, 0.725, 0.627, 0.5))
	)
	button.add_theme_stylebox_override(
		"hover", _make_style(Color(0.949, 0.917, 0.847, 0.1), Color(0.949, 0.917, 0.847, 0.9))
	)
	button.add_theme_stylebox_override(
		"pressed", _make_style(Color(0.949, 0.917, 0.847, 0.18), Color(0.949, 0.917, 0.847, 1.0))
	)
	button.add_theme_stylebox_override("focus", _make_focus_style())


func _make_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


func _make_focus_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = Color(0.949, 0.917, 0.847, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	style.draw_center = false
	style.expand_margin_left = 3.0
	style.expand_margin_top = 3.0
	style.expand_margin_right = 3.0
	style.expand_margin_bottom = 3.0
	return style
