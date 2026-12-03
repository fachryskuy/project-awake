extends Control

signal return_to_game


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		return_to_game.emit()
		get_viewport().set_input_as_handled()


func _on_return_button_pressed() -> void:
	return_to_game.emit()
