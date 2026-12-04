extends Control

signal return_to_game


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		return_to_game.emit()
	# Eat screen owns the keyboard while open; don't let P toggle pause behind it.
	get_viewport().set_input_as_handled()


func _on_return_button_pressed() -> void:
	return_to_game.emit()
