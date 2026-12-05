extends Control

signal return_to_game
signal stomach_progress_changed(value: float)

@onready var _eating_world: Node2D = get_node_or_null("EatingWorld")


func _ready() -> void:
	if _eating_world != null and _eating_world.has_signal("stomach_progress_changed"):
		_eating_world.connect("stomach_progress_changed", _on_stomach_progress_changed)


func set_stomach_progress(value: float) -> void:
	if _eating_world != null and _eating_world.has_method("set_stomach_progress"):
		_eating_world.call("set_stomach_progress", value)


func close_screen() -> void:
	return_to_game.emit()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "ui_cancel")
		return_to_game.emit()
	# Eat screen owns the keyboard while open; don't let P toggle pause behind it.
	get_viewport().set_input_as_handled()


func _on_return_button_pressed() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "ui_cancel")
	return_to_game.emit()


func _on_stomach_progress_changed(value: float) -> void:
	stomach_progress_changed.emit(value)
