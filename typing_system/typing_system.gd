class_name TypingSystem
extends Control

signal dialogue_started(index: int, text: String)
signal dialogue_succeeded(index: int)
signal dialogue_failed(index: int, reason: String)
signal mistake_made(count: int, max_mistakes: int)
signal time_changed(time_left: float, time_total: float)
signal idle_entered

enum State { IDLE, TYPING, RESULT }

const LETTERS := "abcdefghijklmnopqrstuvwxyz"

@export_group("Typing")
@export var seconds_per_char: float = 0.5
@export var buffer_seconds: float = 3.0
@export var max_mistakes: int = 3

@export_group("UI")
@export var ui_position: Vector2 = Vector2(256, 96):
	set(value):
		ui_position = value
		if is_node_ready():
			_dialogue_panel.position = value
@export var fade_seconds: float = 0.15
@export var result_display_seconds: float = 1.4

var _state: State = State.IDLE
var _index: int = -1
var _text: String = ""
var _typed_count: int = 0
var _mistakes: int = 0
var _time_total: float = 0.0
var _time_left: float = 0.0
var _result_left: float = 0.0
var _fade_tween: Tween
var _flash_tween: Tween
var _fill_style: StyleBoxFlat

@onready var _dialogue_panel: PanelContainer = %PlayerDialoguePanel
@onready var _title_label: Label = %Title
@onready var _time_bar: ProgressBar = %TimeBar
@onready var _time_label: Label = %TimeLabel
@onready var _sentence_label: RichTextLabel = %SentenceLabel
@onready var _mistake_label: Label = %MistakeLabel
@onready var _result_label: Label = %ResultLabel
@onready var _screen_flash: ColorRect = %ScreenFlash


func _ready() -> void:
	_dialogue_panel.position = ui_position
	_dialogue_panel.visible = false
	_dialogue_panel.modulate.a = 0.0
	_screen_flash.modulate.a = 0.0
	_result_label.text = ""
	_time_label.text = ""
	_mistake_label.text = ""
	set_process(false)

	var fill := _time_bar.get_theme_stylebox("fill")
	if fill is StyleBoxFlat:
		_fill_style = fill.duplicate()
		_time_bar.add_theme_stylebox_override("fill", _fill_style)


func start_dialogue(
	index: int,
	speaker: String,
	text: String,
	time_override: float = 0.0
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
	return _begin_dialogue(index, text, time_override)


func _begin_dialogue(index: int, text: String, time_override: float) -> bool:
	_kill_fade()
	_index = index
	_text = text
	_typed_count = 0
	_mistakes = 0
	var computed_time := text.length() * maxf(seconds_per_char, 0.0) + maxf(buffer_seconds, 0.0)
	_time_total = time_override if time_override > 0.0 else computed_time
	_time_total = maxf(_time_total, 0.1)
	_time_left = _time_total
	_result_left = 0.0
	_state = State.TYPING
	_sentence_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if randf() < 0.5 else HORIZONTAL_ALIGNMENT_RIGHT
	)

	_dialogue_panel.position = _random_panel_position()
	_dialogue_panel.visible = true
	_dialogue_panel.modulate.a = 0.0
	_result_label.text = ""
	_update_ui()
	_emit_time()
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


func get_time_left() -> float:
	return _time_left


func get_time_total() -> float:
	return _time_total


func get_mistakes() -> int:
	return _mistakes


func get_typed_count() -> int:
	return _typed_count


func _process(delta: float) -> void:
	if _state == State.TYPING:
		_time_left = maxf(_time_left - delta, 0.0)
		_update_time_ui()
		_emit_time()
		if _time_left <= 0.0:
			_finish(false, "timeout")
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

	var character := _character_from_physical(key_event.physical_keycode)
	if character == "":
		return

	get_viewport().set_input_as_handled()
	_handle_character(character)


func _character_from_physical(code: Key) -> String:
	if code == KEY_SPACE:
		return " "
	if code >= KEY_A and code <= KEY_Z:
		return LETTERS[code - KEY_A]
	return ""


func _handle_character(character: String) -> void:
	if _text.substr(_typed_count, 1) == character:
		_typed_count += 1
		_flash(Color("#34d399"), 0.06)
		_update_ui()
		if _typed_count >= _text.length():
			_finish(true, "")
	else:
		_mistakes += 1
		mistake_made.emit(_mistakes, max_mistakes)
		_flash(Color("#f87171"), 0.14)
		_update_ui()
		if _mistakes > max_mistakes:
			_finish(false, "too_many_mistakes")


func _finish(success: bool, reason: String) -> void:
	if _state != State.TYPING:
		return

	_state = State.RESULT
	_result_left = maxf(result_display_seconds, 0.0)
	_update_time_ui()

	if success:
		_result_label.text = "DIALOGUE SENT!"
		_result_label.add_theme_color_override("font_color", Color("#34d399"))
		_flash(Color("#34d399"), 0.12)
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
		"timeout":
			return "TIME OUT"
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
	idle_entered.emit()


func _update_ui() -> void:
	_sentence_label.text = _build_sentence_bbcode()
	_mistake_label.text = _build_mistake_text()
	_update_time_ui()


func _update_time_ui() -> void:
	_time_label.text = "%.1fs" % _time_left
	var ratio := _time_left / maxf(_time_total, 0.001)
	_time_bar.value = clampf(ratio, 0.0, 1.0)
	if _fill_style == null:
		return
	if ratio > 0.5:
		_fill_style.bg_color = Color("#34d399")
	elif ratio > 0.25:
		_fill_style.bg_color = Color("#fbbf24")
	else:
		_fill_style.bg_color = Color("#f87171")


func _build_sentence_bbcode() -> String:
	var typed := _display_chars(_text.substr(0, _typed_count))
	var next := ""
	if _typed_count < _text.length():
		next = _display_chars(_text.substr(_typed_count, 1))
	var rest := _display_chars(_text.substr(_typed_count + 1))

	var out := "[color=#34d399]" + typed + "[/color]"
	if next != "":
		out += "[bgcolor=#fbbf24][color=#0b1220]" + next + "[/color][/bgcolor]"
	out += "[color=#8fa6b3]" + rest + "[/color]"
	return out


func _display_chars(value: String) -> String:
	return value.replace(" ", "␣")


func _random_panel_position() -> Vector2:
	var max_position := get_viewport_rect().size - _dialogue_panel.size
	return Vector2(
		randf_range(0.0, maxf(max_position.x, 0.0)),
		randf_range(0.0, maxf(max_position.y, 0.0))
	)


func _build_mistake_text() -> String:
	var marks := ""
	for i in range(maxi(max_mistakes, 0)):
		marks += "✕" if i < _mistakes else "○"
	return "Mistakes %d/%d  %s" % [_mistakes, max_mistakes, marks]


func _emit_time() -> void:
	time_changed.emit(_time_left, _time_total)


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
