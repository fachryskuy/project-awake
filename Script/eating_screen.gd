class_name EatingScreen
extends Control

signal return_to_game
signal stomach_progress_changed(value: float)
signal apple_consumed

const TRANSITION_SECONDS := 0.18

@onready var _eating_world: EatingWorld = $EatingWorld
@onready var _return_button: Button = $ReturnButton
var _is_closing := false
var _transition_tween: Tween
var _return_allowed := true


func _ready() -> void:
	_eating_world.stomach_progress_changed.connect(_on_stomach_progress_changed)
	_eating_world.apple_consumed.connect(_on_apple_consumed)
	modulate.a = 0.0
	_transition_tween = create_tween()
	_transition_tween.tween_property(self, "modulate:a", 1.0, TRANSITION_SECONDS) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)


func set_stomach_progress(value: float) -> void:
	_eating_world.set_stomach_progress(value)


func set_return_allowed(allowed: bool) -> void:
	_return_allowed = allowed
	_return_button.visible = allowed


func close_screen() -> void:
	_close_screen()


func _input(event: InputEvent) -> void:
	if _is_closing or not _return_allowed:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_screen()
		get_viewport().set_input_as_handled()


func _on_return_button_pressed() -> void:
	if _return_allowed:
		SfxManager.play_click()
		_close_screen()


func _close_screen() -> void:
	if _is_closing:
		return
	_is_closing = true
	_eating_world.set_process_input(false)
	if _transition_tween != null and _transition_tween.is_running():
		_transition_tween.kill()
	_transition_tween = create_tween()
	_transition_tween.tween_property(self, "modulate:a", 0.0, TRANSITION_SECONDS) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN)
	_transition_tween.finished.connect(_on_close_finished)


func _on_close_finished() -> void:
	return_to_game.emit()


func _on_stomach_progress_changed(value: float) -> void:
	stomach_progress_changed.emit(value)


func _on_apple_consumed() -> void:
	apple_consumed.emit()
