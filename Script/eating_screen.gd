extends Control

signal return_to_game

const TRANSITION_SECONDS := 0.18

var _is_closing := false
var _transition_tween: Tween


func _ready() -> void:
	modulate.a = 0.0
	_transition_tween = create_tween()
	_transition_tween.tween_property(self, "modulate:a", 1.0, TRANSITION_SECONDS) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)


func _input(event: InputEvent) -> void:
	if _is_closing:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_screen()
		get_viewport().set_input_as_handled()


func _on_return_button_pressed() -> void:
	_close_screen()


func _close_screen() -> void:
	if _is_closing:
		return
	_is_closing = true
	if _transition_tween != null and _transition_tween.is_running():
		_transition_tween.kill()
	_transition_tween = create_tween()
	_transition_tween.tween_property(self, "modulate:a", 0.0, TRANSITION_SECONDS) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN)
	_transition_tween.finished.connect(_on_close_finished)


func _on_close_finished() -> void:
	return_to_game.emit()
