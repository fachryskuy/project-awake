extends Control

const NEW_GAME_CUTSCENE_SCENE := "res://Scene/new_game_cutscene.tscn"

@export_file("*.tscn") var gameplay_scene: String = "res://Scene/main.tscn"

@onready var _new_game_button: TextureButton = %New_Game_Button
@onready var _continue_button: TextureButton = %Continue_Button
@onready var _status_label: Label = %StatusLabel
@onready var _confirm_overlay: Control = %ConfirmOverlay
@onready var _confirm_label: Label = %ConfirmLabel
@onready var _confirm_desc_image: TextureRect = %ConfirmDescImage
@onready var _intro_fade: ColorRect = $IntroFade


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_confirm_overlay.visible = false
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
	var is_invalid := str(summary.get("status", "")) == SaveManager.STATUS_INVALID
	# Save normal: pakai gambar deskripsi. Save rusak: pakai teks khusus.
	_confirm_desc_image.visible = not is_invalid
	_confirm_label.visible = is_invalid
	if is_invalid:
		_confirm_label.text = (
			"File save tidak bisa dibaca. Memulai game baru akan menggantinya."
		)
	_confirm_overlay.visible = true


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
