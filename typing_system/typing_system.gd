class_name TypingSystem
extends Control

signal dialogue_started(index: int, text: String)
signal dialogue_succeeded(index: int)
signal dialogue_failed(index: int, reason: String)
signal mistake_made(count: int)
signal idle_entered

enum State { IDLE, TYPING, RESULT }

const LETTERS := "abcdefghijklmnopqrstuvwxyz"
const MISTAKE_LOCKOUT_SECONDS := 1.0

@export_group("UI")
## Tidak dipakai lagi: kotak ketik sekarang selalu di posisi yang sama dengan kotak dialog karakter.
@export var ui_position: Vector2 = Vector2(256, 96)
@export var fade_seconds: float = 0.15
@export var result_display_seconds: float = 1.4

var _state: State = State.IDLE
var _index: int = -1
var _text: String = ""
var _typed_count: int = 0
var _mistakes: int = 0
var _mistake_lockout_left := 0.0
var _result_left: float = 0.0
var _fade_tween: Tween
var _flash_tween: Tween

@onready var _dialogue_panel: Control = %PlayerDialoguePanel
@onready var _title_label: Label = %Title
@onready var _sentence_label: RichTextLabel = %SentenceLabel
@onready var _result_label: Label = %ResultLabel
@onready var _screen_flash: ColorRect = %ScreenFlash


func _ready() -> void:
	_dialogue_panel.visible = false
	_dialogue_panel.modulate.a = 0.0
	_screen_flash.modulate.a = 0.0
	_result_label.text = ""
	set_process(false)


func start_dialogue(
	index: int,
	speaker: String,
	text: String
) -> bool:
	if _state != State.IDLE:
		return false
	if index < 0:
		push_error("TypingSystem: invalid dialogue index %d" % index)
		return false
	if text.is_empty():
		push_error("TypingSystem: dialogue %d has empty text" % index)
		return false

	_title_label.text = speaker
	return _begin_dialogue(index, text)


func _begin_dialogue(index: int, text: String) -> bool:
	_kill_fade()
	_index = index
	_text = text
	_typed_count = 0
	_mistakes = 0
	_mistake_lockout_left = 0.0
	_result_left = 0.0
	_state = State.TYPING
	_sentence_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if randf() < 0.5 else HORIZONTAL_ALIGNMENT_RIGHT
	)

	_dialogue_panel.visible = true
	_dialogue_panel.modulate.a = 0.0
	_result_label.text = ""
	_update_ui()
	set_process(true)
	_fade_in()

	dialogue_started.emit(_index, _text)
	return true


func cancel_dialogue() -> void:
	if _state == State.IDLE:
		return
	_hide_and_idle()


func is_active() -> bool:
	return _state != State.IDLE


func get_state_name() -> String:
	match _state:
		State.TYPING:
			return "typing"
		State.RESULT:
			return "result"
		_:
			return "idle"


func get_mistakes() -> int:
	return _mistakes


func get_typed_count() -> int:
	return _typed_count


func _process(delta: float) -> void:
	if _state == State.TYPING and _mistake_lockout_left > 0.0:
		_mistake_lockout_left = maxf(_mistake_lockout_left - delta, 0.0)
		if _mistake_lockout_left == 0.0:
			_update_ui()
	elif _state == State.RESULT:
		_result_left -= delta
		if _result_left <= 0.0:
			_hide_and_idle()


func _unhandled_key_input(event: InputEvent) -> void:
	if _state != State.TYPING:
		return

	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return

	var character := _character_from_physical(
		key_event.physical_keycode,
		key_event.shift_pressed
	)
	if character == "":
		return

	get_viewport().set_input_as_handled()
	if _mistake_lockout_left > 0.0:
		return
	_handle_character(character)


func _character_from_physical(code: Key, shift_pressed: bool) -> String:
	if code == KEY_SPACE:
		return " "
	if code >= KEY_A and code <= KEY_Z:
		return LETTERS[code - KEY_A]
	if code == KEY_COMMA:
		return "<" if shift_pressed else ","
	if code == KEY_PERIOD:
		return ">" if shift_pressed else "."
	if code == KEY_MINUS:
		return "_" if shift_pressed else "-"
	if code == KEY_1 and shift_pressed:
		return "!"
	if code == KEY_SLASH and shift_pressed:
		return "?"
	return ""


func _handle_character(character: String) -> void:
	if _text.substr(_typed_count, 1).to_lower() == character.to_lower():
		_typed_count += 1
		_flash(Color("#34d399"), 0.06)
		_update_ui()
		if _typed_count >= _text.length():
			_finish(true, "")
	else:
		_mistakes += 1
		SfxManager.play_mistype()
		mistake_made.emit(_mistakes)
		_mistake_lockout_left = MISTAKE_LOCKOUT_SECONDS
		_flash(Color("#f87171"), 0.14)
		_update_ui()


func _finish(success: bool, reason: String) -> void:
	if _state != State.TYPING:
		return

	_state = State.RESULT
	_result_left = maxf(result_display_seconds, 0.0)

	if success:
		_result_label.text = "DIALOGUE SENT!"
		_result_label.add_theme_color_override("font_color", Color("#34d399"))
		_flash(Color("#34d399"), 0.12)
		SfxManager.play_approve_2()
		dialogue_succeeded.emit(_index)
	else:
		_result_label.text = "FAILED: " + _reason_text(reason)
		_result_label.add_theme_color_override("font_color", Color("#f87171"))
		_flash(Color("#f87171"), 0.16)
		dialogue_failed.emit(_index, reason)

	if _result_left <= 0.0:
		_hide_and_idle()


func _reason_text(reason: String) -> String:
	match reason:
		"too_many_mistakes":
			return "TOO MANY MISTAKES"
		_:
			return reason.to_upper()


func _hide_and_idle() -> void:
	_state = State.IDLE
	set_process(false)
	_kill_fade()
	_dialogue_panel.visible = false
	_dialogue_panel.modulate.a = 0.0
	_result_label.text = ""
	_index = -1
	_text = ""
	_mistake_lockout_left = 0.0
	idle_entered.emit()


func _update_ui() -> void:
	_sentence_label.text = _build_sentence_bbcode()


func _build_sentence_bbcode() -> String:
	if _mistake_lockout_left > 0.0:
		return "[color=#f87171]" + _text + "[/color]"

	var typed := _text.substr(0, _typed_count)
	var next := ""
	if _typed_count < _text.length():
		next = _text.substr(_typed_count, 1)
	var rest := _text.substr(_typed_count + 1)

	var out := "[color=#34d399]" + typed + "[/color]"
	if next != "":
		out += "[bgcolor=#fbbf24][color=#0b1220]" + next + "[/color][/bgcolor]"
	out += "[color=#8fa6b3]" + rest + "[/color]"
	return out


func _fade_in() -> void:
	if fade_seconds <= 0.0:
		_dialogue_panel.modulate.a = 1.0
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_dialogue_panel, "modulate:a", 1.0, fade_seconds)


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()


func _flash(color: Color, alpha: float) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_screen_flash.color = color
	_screen_flash.modulate.a = alpha
	_flash_tween = create_tween()
	_flash_tween.tween_property(_screen_flash, "modulate:a", 0.0, 0.18)
