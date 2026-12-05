class_name TypingSystem
extends Control

signal dialogue_started(index: int, text: String)
signal dialogue_succeeded(index: int)
signal dialogue_failed(index: int, reason: String)
signal mistake_made(count: int, max_mistakes: int)
signal idle_entered

enum State { IDLE, TYPING, RESULT }

const LETTERS := "abcdefghijklmnopqrstuvwxyz"

@export_group("Typing")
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
var _speaker: String = ""
var _text: String = ""
var _typed_count: int = 0
var _mistakes: int = 0
var _result_left: float = 0.0
var _last_wrong: bool = false
var _fade_tween: Tween
var _flash_tween: Tween

@onready var _panel: PanelContainer = %RequestPanel
@onready var _title_label: Label = $RequestPanel/Margin/VBox/Header/Title
@onready var _slip_number: Label = %SlipNumber
@onready var _sentence_label: RichTextLabel = %SentenceLabel
@onready var _hint_label: Label = %HintLabel
@onready var _result_label: Label = %ResultLabel
@onready var _mistake_label: Label = %MistakeLabel
@onready var _time_label: Label = %TimeLabel
@onready var _time_bar: ProgressBar = %TimeBar
@onready var _screen_flash: ColorRect = %ScreenFlash


func _ready() -> void:
	_panel.position = ui_position
	_panel.visible = false
	_panel.modulate.a = 0.0
	_hint_label.visible = true
	_hint_label.text = "Ketik untuk membalas  ·  spasi = ␣"
	_result_label.visible = false
	_result_label.text = ""
	_time_label.visible = false
	_time_bar.visible = false
	_mistake_label.text = ""
	_screen_flash.modulate.a = 0.0
	set_process(false)


func start_dialogue(index: int, speaker: String, text: String) -> bool:
	if get_tree().paused:
		return false
	if _state != State.IDLE:
		return false
	if index < 0:
		push_error("TypingSystem: invalid dialogue index %d" % index)
		return false
	if text.is_empty():
		push_error("TypingSystem: dialogue %d has empty text" % index)
		return false

	_speaker = speaker
	_title_label.text = speaker.to_upper() if not speaker.is_empty() else "DIALOG"
	return _begin_dialogue(index, text)


func _begin_dialogue(index: int, text: String) -> bool:
	_kill_fade()
	_index = index
	_text = text
	_typed_count = 0
	_mistakes = 0
	_result_left = 0.0
	_last_wrong = false
	_state = State.TYPING
	_sentence_label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if randf() < 0.5 else HORIZONTAL_ALIGNMENT_RIGHT
	)

	_panel.position = _random_panel_position()
	_panel.visible = true
	_panel.modulate.a = 0.0
	_hint_label.visible = true
	_result_label.visible = false
	_result_label.text = ""
	_slip_number.text = "No. %02d" % (index + 1)
	_update_ui()
	set_process(true)
	_fade_in()

	dialogue_started.emit(_index, _text)
	return true


func cancel_dialogue() -> void:
	if _state == State.IDLE:
		return
	_hide_and_idle()


func cancel_request() -> void:
	cancel_dialogue()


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


func get_save_state() -> Dictionary:
	return {
		"state": _state,
		"index": _index,
		"speaker": _speaker,
		"text": _text,
		"typed_count": _typed_count,
		"mistakes": _mistakes,
	}


func restore_save_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	var saved_state := int(state.get("state", State.IDLE))
	if saved_state != State.TYPING:
		cancel_dialogue()
		return
	var saved_index := int(state.get("index", -1))
	var saved_text := str(state.get("text", ""))
	if saved_index < 0 or saved_text.is_empty():
		cancel_dialogue()
		return
	_speaker = str(state.get("speaker", "Kamu"))
	_title_label.text = _speaker.to_upper()
	_begin_dialogue(saved_index, saved_text)
	_typed_count = clampi(int(state.get("typed_count", 0)), 0, _text.length())
	_mistakes = clampi(int(state.get("mistakes", 0)), 0, max_mistakes)
	_update_ui()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _state == State.RESULT:
		_result_left -= delta
		if _result_left <= 0.0:
			_hide_and_idle()


func _unhandled_key_input(event: InputEvent) -> void:
	if get_tree().paused or _state != State.TYPING:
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
	var audio := get_node_or_null("/root/AudioManager")
	if _text.substr(_typed_count, 1) == character:
		_typed_count += 1
		_last_wrong = false
		if audio != null:
			audio.call("play_sfx", "type_key")
		_update_ui()
		if _typed_count >= _text.length():
			_finish(true, "")
	else:
		_mistakes += 1
		_last_wrong = true
		if audio != null:
			audio.call("play_sfx", "type_mistake")
		mistake_made.emit(_mistakes, max_mistakes)
		_flash(Color("#b5654f"), 0.06)
		_update_ui()
		if max_mistakes <= 0 or _mistakes > max_mistakes:
			_finish(false, "too_many_mistakes")


func _finish(success: bool, reason: String) -> void:
	if _state != State.TYPING:
		return

	_state = State.RESULT
	_result_left = maxf(result_display_seconds, 0.0)
	_hint_label.visible = false
	_result_label.visible = true

	if success:
		_result_label.text = "Dialog terkirim."
		_result_label.add_theme_color_override("font_color", Color("#4d694d"))
		_flash(Color("#d9c8a6"), 0.05)
		dialogue_succeeded.emit(_index)
	else:
		_result_label.text = "Gagal: %s." % _reason_text(reason)
		_result_label.add_theme_color_override("font_color", Color("#9e4d40"))
		_flash(Color("#b5654f"), 0.08)
		dialogue_failed.emit(_index, reason)

	if _result_left <= 0.0:
		_hide_and_idle()


func _reason_text(reason: String) -> String:
	match reason:
		"too_many_mistakes":
			return "terlalu banyak kesalahan"
		_:
			return reason.replace("_", " ")


func _hide_and_idle() -> void:
	_state = State.IDLE
	set_process(false)
	_kill_fade()
	_index = -1
	_text = ""
	idle_entered.emit()

	if _state != State.IDLE or not _panel.visible:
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


func _random_panel_position() -> Vector2:
	var viewport_size := get_viewport_rect().size
	var panel_size := _panel.size
	var max_x := maxf(viewport_size.x - panel_size.x - 24.0, 24.0)
	var min_y := 84.0
	var max_y := maxf(viewport_size.y - panel_size.y - 24.0, min_y)
	return Vector2(
		randf_range(24.0, max_x),
		randf_range(min_y, max_y)
	)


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
