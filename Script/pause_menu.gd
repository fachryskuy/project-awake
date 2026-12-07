class_name PauseMenu
extends CanvasLayer

signal resume_requested
signal load_checkpoint_requested
signal main_menu_requested

const FADE_SECONDS := 0.14

@onready var _root: Control = $Root
@onready var _resume_button: TextureButton = %ResumeButton
@onready var _load_checkpoint_button: TextureButton = %LoadCheckpointButton
@onready var _main_menu_button: TextureButton = %MainMenuButton
@onready var _status_label: Label = %StatusLabel

var _is_open := false
var _fade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90
	visible = false
	_root.modulate.a = 0.0
	_status_label.visible = false

	_resume_button.pressed.connect(_on_resume_pressed)
	_load_checkpoint_button.pressed.connect(_on_load_checkpoint_pressed)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)


func is_open() -> bool:
	return _is_open


func open_menu(checkpoint_info: Dictionary) -> void:
	_is_open = true

	var has_checkpoint := bool(checkpoint_info.get("available", false))
	_load_checkpoint_button.disabled = not has_checkpoint
	_load_checkpoint_button.focus_mode = (
		Control.FOCUS_ALL if has_checkpoint else Control.FOCUS_NONE
	)
	_load_checkpoint_button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if has_checkpoint else Control.CURSOR_ARROW
	)

	_status_label.text = ""
	_status_label.visible = false
	_wire_focus_chain(has_checkpoint)

	visible = true
	_kill_fade()
	_root.modulate.a = 0.0
	_fade_tween = create_tween()
	_fade_tween.tween_property(_root, "modulate:a", 1.0, FADE_SECONDS) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)

	_resume_button.grab_focus()


func close_menu(immediate: bool = false) -> void:
	if not _is_open and not visible:
		return
	_is_open = false
	_kill_fade()
	if immediate:
		_root.modulate.a = 0.0
		visible = false
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_root, "modulate:a", 0.0, FADE_SECONDS) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN)
	_fade_tween.tween_callback(_hide_after_fade)


func show_error(message: String) -> void:
	_status_label.text = message if not message.is_empty() else "Could not load the last checkpoint."
	_status_label.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_on_resume_pressed()


func _wire_focus_chain(checkpoint_enabled: bool) -> void:
	var buttons: Array[BaseButton] = [_resume_button]
	if checkpoint_enabled:
		buttons.append(_load_checkpoint_button)
	buttons.append(_main_menu_button)

	for i in range(buttons.size()):
		var current := buttons[i]
		var prev := buttons[(i - 1 + buttons.size()) % buttons.size()]
		var next := buttons[(i + 1) % buttons.size()]
		current.focus_neighbor_top = current.get_path_to(prev)
		current.focus_neighbor_bottom = current.get_path_to(next)
		current.focus_previous = current.get_path_to(prev)
		current.focus_next = current.get_path_to(next)


func _play_click_sfx() -> void:
	var sfx := get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method("play_click"):
		sfx.play_click()


func _on_resume_pressed() -> void:
	if not _is_open:
		return
	_play_click_sfx()
	resume_requested.emit()


func _on_load_checkpoint_pressed() -> void:
	if not _is_open or _load_checkpoint_button.disabled:
		return
	_play_click_sfx()
	load_checkpoint_requested.emit()


func _on_main_menu_pressed() -> void:
	if not _is_open:
		return
	_play_click_sfx()
	main_menu_requested.emit()


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_running():
		_fade_tween.kill()
	_fade_tween = null


func _hide_after_fade() -> void:
	if not _is_open:
		visible = false
