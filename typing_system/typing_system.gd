class_name TypingSystem
extends Control

signal request_started(index: int, text: String)
signal request_succeeded(index: int)
signal request_failed(index: int, reason: String)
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
@export var ui_position: Vector2 = Vector2(40, 184):
	set(value):
		ui_position = value
		if is_node_ready():
			_panel.position = value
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
var _last_wrong: bool = false
var _fade_tween: Tween
var _flash_tween: Tween
var _fill_style: StyleBoxFlat

@onready var _panel: PanelContainer = %RequestPanel
@onready var _time_bar: ProgressBar = %TimeBar
@onready var _time_label: Label = %TimeLabel
@onready var _sentence_label: RichTextLabel = %SentenceLabel
@onready var _hint_label: Label = %HintLabel
@onready var _mistake_label: Label = %MistakeLabel
@onready var _result_label: Label = %ResultLabel
@onready var _slip_number: Label = %SlipNumber
@onready var _screen_flash: ColorRect = %ScreenFlash


func _ready() -> void:
	_panel.position = ui_position
	_panel.visible = false
	_panel.modulate.a = 0.0
	_hint_label.visible = true
	_result_label.visible = false
	_result_label.text = ""
	_time_label.text = ""
	_mistake_label.text = ""
	_screen_flash.modulate.a = 0.0
	set_process(false)

	var fill := _time_bar.get_theme_stylebox("fill")
	if fill is StyleBoxFlat:
		_fill_style = fill.duplicate()
		_time_bar.add_theme_stylebox_override("fill", _fill_style)


func start_request(index: int) -> bool:
	if get_tree().paused:
		return false
	if _state != State.IDLE:
		return false
	if index < 0 or index >= FoodRequests.REQUESTS.size():
		push_error("TypingSystem: invalid request index %d" % index)
		return false

	var entry: Dictionary = FoodRequests.REQUESTS[index]
	var text := str(entry.get("text", ""))
	if text.is_empty():
		push_error("TypingSystem: request %d has empty text" % index)
		return false

	return _begin_request(index, text, float(entry.get("time_override", 0.0)))


func _begin_request(index: int, text: String, time_override: float) -> bool:
	_kill_fade()
	_index = index
	_text = text
	_typed_count = 0
	_mistakes = 0
	_last_wrong = false
	var computed_time := text.length() * maxf(seconds_per_char, 0.0) + maxf(buffer_seconds, 0.0)
	_time_total = time_override if time_override > 0.0 else computed_time
	_time_total = maxf(_time_total, 0.1)
	_time_left = _time_total
	_result_left = 0.0
	_state = State.TYPING

	_panel.position = ui_position
	_panel.visible = true
	_panel.modulate.a = 0.0
	_hint_label.visible = true
	_result_label.visible = false
	_result_label.text = ""
	_slip_number.text = "No. %02d" % (index + 1)
	_update_ui()
	_emit_time()
	set_process(true)
	_fade_in()

	request_started.emit(_index, _text)
	return true


func cancel_request() -> void:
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


func get_save_state() -> Dictionary:
	return {
		"state": get_state_name(),
		"index": _index,
		"text": _text,
		"typed_count": _typed_count,
		"mistakes": _mistakes,
		"time_total": _time_total,
		"time_left": _time_left,
		"result_left": _result_left,
		"last_wrong": _last_wrong,
		"result_text": _result_label.text if is_node_ready() else "",
		"result_color": _result_label.get_theme_color("font_color").to_html() if is_node_ready() else "",
	}


func restore_save_state(state: Dictionary) -> void:
	if state.is_empty():
		return

	_kill_fade()
	_index = int(state.get("index", -1))
	_text = str(state.get("text", ""))
	_typed_count = clampi(int(state.get("typed_count", 0)), 0, _text.length())
	_mistakes = maxi(int(state.get("mistakes", 0)), 0)
	_time_total = maxf(float(state.get("time_total", 0.0)), 0.1)
	_time_left = clampf(float(state.get("time_left", _time_total)), 0.0, _time_total)
	_result_left = maxf(float(state.get("result_left", 0.0)), 0.0)
	_last_wrong = bool(state.get("last_wrong", false))

	match str(state.get("state", "idle")):
		"typing":
			_state = State.TYPING
		"result":
			_state = State.RESULT
		_:
			_state = State.IDLE

	if _state == State.IDLE:
		_index = -1
		_text = ""
		_typed_count = 0
		_mistakes = 0
		_panel.visible = false
		_panel.modulate.a = 0.0
		_result_label.visible = false
		_hint_label.visible = true
		_time_label.text = ""
		_mistake_label.text = ""
		set_process(false)
		return

	_panel.position = ui_position
	_panel.visible = true
	_panel.modulate.a = 1.0
	_slip_number.text = "No. %02d" % (_index + 1)
	var is_result := _state == State.RESULT
	_hint_label.visible = not is_result
	_result_label.visible = is_result
	if is_result:
		_result_label.text = str(state.get("result_text", "Result."))
		var color_html := str(state.get("result_color", ""))
		if not color_html.is_empty():
			_result_label.add_theme_color_override("font_color", Color.from_string(color_html, Color("#4d694d")))
	_update_ui()
	_emit_time()
	set_process(true)


func _process(delta: float) -> void:
	if get_tree().paused:
		return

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
	if _state != State.TYPING or get_tree().paused:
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
		_last_wrong = false
		_update_ui()
		if _typed_count >= _text.length():
			_finish(true, "")
	else:
		_mistakes += 1
		_last_wrong = true
		mistake_made.emit(_mistakes, max_mistakes)
		_flash(Color("#b5654f"), 0.06)
		_update_ui()
		if max_mistakes <= 0 or _mistakes >= max_mistakes:
			_finish(false, "too_many_mistakes")


func _finish(success: bool, reason: String) -> void:
	if _state != State.TYPING:
		return

	_state = State.RESULT
	_result_left = maxf(result_display_seconds, 0.0)
	_update_time_ui()
	_hint_label.visible = false
	_result_label.visible = true

	if success:
		_result_label.text = "Permintaan terkirim."
		_result_label.add_theme_color_override("font_color", Color("#4d694d"))
		_flash(Color("#d9c8a6"), 0.05)
		request_succeeded.emit(_index)
	else:
		_result_label.text = "Gagal: %s." % _reason_text(reason)
		_result_label.add_theme_color_override("font_color", Color("#9e4d40"))
		_flash(Color("#b5654f"), 0.08)
		request_failed.emit(_index, reason)

	if _result_left <= 0.0:
		_hide_and_idle()


func _reason_text(reason: String) -> String:
	match reason:
		"too_many_mistakes":
			return "terlalu banyak kesalahan"
		"timeout":
			return "waktu habis"
		_:
			return reason.replace("_", " ")


func _hide_and_idle() -> void:
	_state = State.IDLE
	set_process(false)
	_kill_fade()
	_index = -1
	_text = ""
	idle_entered.emit()

	if not _panel.visible:
		return
	if fade_seconds <= 0.0:
		_panel.visible = false
		_panel.modulate.a = 0.0
		return

	_fade_tween = create_tween()
	_fade_tween.tween_property(_panel, "modulate:a", 0.0, fade_seconds)
	_fade_tween.tween_callback(_panel.hide)


func _update_ui() -> void:
	_sentence_label.text = _build_sentence_bbcode()
	_mistake_label.text = _build_mistake_text()
	_mistake_label.add_theme_color_override(
		"font_color",
		Color("#9c4f42") if _mistakes > 0 else Color("#6b5d4a")
	)
	_update_time_ui()


func _update_time_ui() -> void:
	_time_label.text = "sisa %d dtk" % ceili(_time_left)
	var ratio := _time_left / maxf(_time_total, 0.001)
	_time_bar.value = clampf(ratio, 0.0, 1.0)
	if _fill_style == null:
		return

	var bar_color: Color
	var text_color: Color
	if ratio > 0.5:
		bar_color = Color("#6f6657")
		text_color = Color("#6b5d4a")
	elif ratio > 0.25:
		bar_color = Color("#7e5a2a")
		text_color = Color("#7e5a2a")
	else:
		bar_color = Color("#8e4034")
		text_color = Color("#9e4a3d")
	_fill_style.bg_color = bar_color
	_time_label.add_theme_color_override("font_color", text_color)


func _build_sentence_bbcode() -> String:
	var typed := _display_chars(_text.substr(0, _typed_count))
	var next := ""
	if _typed_count < _text.length():
		next = _display_chars(_text.substr(_typed_count, 1))
	var rest := _display_chars(_text.substr(_typed_count + 1))

	var highlighted_bg := "#c28c78" if _last_wrong else "#d6c299"
	var out := "[color=#495842]" + typed + "[/color]"
	if next != "":
		out += "[bgcolor=%s][color=#3b3329]%s[/color][/bgcolor]" % [highlighted_bg, next]
	out += "[color=#8c7d66]" + rest + "[/color]"
	return out


func _display_chars(value: String) -> String:
	return value.replace(" ", "␣")


func _build_mistake_text() -> String:
	if max_mistakes <= 0:
		return "salah %d" % _mistakes
	var marks := ""
	for i in range(max_mistakes):
		marks += "✕" if i < _mistakes else "○"
	var count_text := "%d/%d" % [_mistakes, max_mistakes]
	if _mistakes > max_mistakes:
		count_text = str(_mistakes)
	return "salah %s   %s" % [count_text, marks]


func _emit_time() -> void:
	time_changed.emit(_time_left, _time_total)


func _fade_in() -> void:
	if fade_seconds <= 0.0:
		_panel.modulate.a = 1.0
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_panel, "modulate:a", 1.0, fade_seconds)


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
