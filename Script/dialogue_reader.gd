class_name DialogueReader
extends Control

signal dialogue_finished

const DEFAULT_CHARACTERS_PER_SECOND := 2.0
## Auto next: jeda setelah satu kalimat tampil penuh sebelum lanjut sendiri.
const AUTO_BASE_SECONDS := 1.5
const AUTO_SECONDS_PER_CHARACTER := 0.03
const AUTO_MAX_SECONDS := 4.0
const AUTO_ON_COLOR := Color(0.984, 0.749, 0.141, 1.0)
const AUTO_OFF_COLOR := Color(0.65, 0.65, 0.65, 1.0)

## Disimpan statis supaya pilihan Auto tetap terbawa ke level berikutnya selama game terbuka.
static var _auto_enabled := false

@onready var _speaker_label: Label = $Name
@onready var _text_label: Label = $DialogueText
@onready var _character_portrait: TextureRect = $CharacterPortrait
@onready var _continue_arrow: Label = $ContinueArrow
@onready var _auto_button: Button = $AutoButton
@onready var _player_typing: TypingSystem = $"../TypingSystem"

var _lines: Array[Dictionary] = []
var _portrait_texture: Texture2D
var _line_index := -1
var _segments: Array[Dictionary] = []
var _segment_index := 0
var _segment_character_index := 0
var _character_time := 0.0
var _pause_remaining := -1.0
var _is_active := false
var _is_typing := false
var _is_closing := false
var _player_input_pending := false
var _player_input_succeeded := false
var _tween: Tween
var _continue_arrow_tween: Tween
var _continue_arrow_top: float
var _continue_arrow_bottom: float
var _auto_wait := -1.0


func _ready() -> void:
	get_viewport().size_changed.connect(_update_pivot)
	_auto_button.button_pressed = _auto_enabled
	_auto_button.toggled.connect(_on_auto_toggled)
	_update_auto_button()
	_player_typing.dialogue_succeeded.connect(_on_player_dialogue_succeeded)
	_player_typing.idle_entered.connect(_on_player_dialogue_idle)
	_continue_arrow_top = _continue_arrow.offset_top
	_continue_arrow_bottom = _continue_arrow.offset_bottom
	_update_pivot()


func _process(delta: float) -> void:
	_process_typing(delta)
	_process_auto_advance(delta)


func _process_auto_advance(delta: float) -> void:
	if not _auto_enabled or _auto_wait < 0.0:
		return
	if not _is_active or _is_typing or _is_closing or _player_input_pending:
		return
	_auto_wait -= delta
	if _auto_wait <= 0.0:
		_auto_wait = -1.0
		_advance()


func _get_auto_delay() -> float:
	var length := _text_label.text.length()
	return minf(AUTO_BASE_SECONDS + length * AUTO_SECONDS_PER_CHARACTER, AUTO_MAX_SECONDS)


func _on_auto_toggled(enabled: bool) -> void:
	_auto_enabled = enabled
	SfxManager.play_click(-8.0)
	_update_auto_button()
	# Kalau kalimat sudah tampil penuh saat Auto dinyalakan, lanjut tidak lama kemudian.
	if enabled and _is_active and not _is_typing and _continue_arrow.visible:
		_auto_wait = minf(_get_auto_delay(), 1.0)


func _update_auto_button() -> void:
	_auto_button.text = "Auto ●" if _auto_enabled else "Auto ○"
	var color := AUTO_ON_COLOR if _auto_enabled else AUTO_OFF_COLOR
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_auto_button.add_theme_color_override(state, color)
	_auto_button.tooltip_text = "Auto next: %s" % ("ON" if _auto_enabled else "OFF")


func _unhandled_input(event: InputEvent) -> void:
	if not _is_active or not event.is_action_pressed("ui_accept"):
		return
	if _player_input_pending:
		get_viewport().set_input_as_handled()
		return
	if _is_closing:
		get_viewport().set_input_as_handled()
		return
	if _is_typing:
		# Fast forward: tampilkan sisa teks kalimat ini sekaligus.
		_finish_typing()
		get_viewport().set_input_as_handled()
		return

	_advance()
	get_viewport().set_input_as_handled()


func start_dialogue(lines: Array[Dictionary], portrait: Texture2D = null) -> bool:
	if _is_active:
		return false
	if lines.is_empty():
		push_error("DialogueReader: cannot start an empty dialogue.")
		return false
	if not _validate_lines(lines):
		return false

	_lines.clear()
	for line in lines:
		_lines.append(line.duplicate(true))
	_portrait_texture = portrait
	_line_index = 0
	_is_closing = false
	_is_active = true
	_show_current_line()
	return true


func is_active() -> bool:
	return _is_active


## Menutup dialog seketika tanpa mengirim sinyal dialogue_finished (dipakai saat tutorial dilewati).
func cancel_dialogue() -> void:
	if not _is_active:
		return
	if _tween != null and _tween.is_running():
		_tween.kill()
	if _player_input_pending:
		_player_typing.cancel_dialogue()
	_hide_continue_arrow()
	hide()
	_is_active = false
	_is_closing = false
	_is_typing = false
	_player_input_pending = false
	_lines.clear()
	_segments.clear()


func _validate_lines(lines: Array[Dictionary]) -> bool:
	for line in lines:
		if not line.has("speaker") or not (line.get("segments") is Array):
			push_error("DialogueReader: each line needs a speaker and segments array.")
			return false
		for segment in line["segments"]:
			if not segment is Dictionary:
				push_error("DialogueReader: dialogue segments must be dictionaries.")
				return false
			if not segment.has("text") and not segment.has("pause"):
				push_error("DialogueReader: a segment needs text or pause.")
				return false
	return true


func _show_current_line() -> void:
	var line: Dictionary = _lines[_line_index]
	if bool(line.get("player_input", false)):
		_start_player_input(line)
		return

	var segments: Array[Dictionary] = []
	for raw_segment in line["segments"]:
		var segment: Dictionary = raw_segment
		segments.append(segment)
	var portrait := _portrait_texture
	if line.has("portrait"):
		portrait = line["portrait"] as Texture2D
	_show_segments(segments, String(line["speaker"]), portrait)


func _start_player_input(line: Dictionary) -> void:
	_hide_continue_arrow()
	var text := ""
	for segment in line["segments"]:
		if segment is Dictionary:
			text += str(segment.get("text", ""))
	if text.is_empty():
		push_error("DialogueReader: player input line %d has empty text." % _line_index)
		return

	hide()
	_is_typing = false
	_player_input_pending = true
	_player_input_succeeded = false
	var started := _player_typing.start_dialogue(
		_line_index,
		str(line["speaker"]),
		text
	)
	if not started:
		_player_input_pending = false
		push_error("DialogueReader: could not start player input for line %d." % _line_index)


func _on_player_dialogue_succeeded(_index: int) -> void:
	if _player_input_pending:
		_player_input_succeeded = true


func _on_player_dialogue_idle() -> void:
	if not _player_input_pending:
		return
	if not _player_input_succeeded:
		_start_player_input(_lines[_line_index])
		return

	_player_input_pending = false
	_line_index += 1
	if _line_index < _lines.size():
		_show_current_line()
	else:
		_close_dialogue()


func _show_segments(
	segments: Array[Dictionary],
	speaker: String,
	portrait: Texture2D
) -> void:
	_segments.clear()
	var full_text := ""
	for segment in segments:
		_segments.append(segment.duplicate(true))
		full_text += String(segment.get("text", ""))

	_text_label.text = full_text
	_text_label.visible_characters = 0
	_speaker_label.text = speaker
	_character_portrait.texture = portrait
	_character_portrait.visible = portrait != null
	_segment_index = 0
	_segment_character_index = 0
	_character_time = 0.0
	_pause_remaining = -1.0
	_is_typing = not _segments.is_empty()
	if _is_typing:
		_hide_continue_arrow()
	else:
		_show_continue_arrow()

	_show_box()


func _show_box() -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	if not visible:
		modulate.a = 0.0
		scale = Vector2.ONE * 0.96
		show()

	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.22)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.28) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


func _process_typing(delta: float) -> void:
	if not _is_typing:
		return

	var time_available := delta + _character_time
	_character_time = 0.0
	while _segment_index < _segments.size():
		var segment: Dictionary = _segments[_segment_index]
		if segment.has("pause"):
			if _pause_remaining < 0.0:
				_pause_remaining = maxf(float(segment["pause"]), 0.0)
			var pause_elapsed := minf(time_available, _pause_remaining)
			_pause_remaining -= pause_elapsed
			time_available -= pause_elapsed
			if _pause_remaining > 0.0:
				return
			_pause_remaining = -1.0
			_segment_index += 1
			_segment_character_index = 0
			continue

		var text := String(segment.get("text", ""))
		if _segment_character_index >= text.length():
			_segment_index += 1
			_segment_character_index = 0
			continue

		var speed := maxf(
			float(segment.get("speed", DEFAULT_CHARACTERS_PER_SECOND)),
			0.1
		)
		var character_duration := 1.0 / speed
		var time_needed := character_duration - _character_time
		if time_available < time_needed:
			_character_time = time_available
			return

		time_available -= time_needed
		_character_time = 0.0
		_segment_character_index += 1
		_text_label.visible_characters += 1
		if time_available <= 0.0:
			return

	_is_typing = false
	_show_continue_arrow()


func _finish_typing() -> void:
	if not _is_typing:
		return
	_text_label.visible_characters = -1
	_segment_index = _segments.size()
	_segment_character_index = 0
	_character_time = 0.0
	_pause_remaining = -1.0
	_is_typing = false
	_show_continue_arrow()


func _advance() -> void:
	if _is_typing:
		return

	SfxManager.play_click(-8.0)
	_hide_continue_arrow()
	_line_index += 1
	if _line_index < _lines.size():
		_show_current_line()
		return

	_close_dialogue()


func _close_dialogue() -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	_hide_continue_arrow()
	_is_closing = true
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, 0.16)
	_tween.tween_property(self, "scale", Vector2.ONE * 0.97, 0.16)
	_tween.finished.connect(_on_close_finished)


func _show_continue_arrow() -> void:
	# Panah muncul = kalimat sudah tampil penuh, jadi mulai hitung mundur Auto.
	_auto_wait = _get_auto_delay()
	if _continue_arrow_tween != null and _continue_arrow_tween.is_running():
		_continue_arrow_tween.kill()
	_continue_arrow.offset_top = _continue_arrow_top
	_continue_arrow.offset_bottom = _continue_arrow_bottom
	_continue_arrow.show()

	_continue_arrow_tween = create_tween().set_loops()
	_continue_arrow_tween.tween_property(
		_continue_arrow,
		"offset_top",
		_continue_arrow_top - 6.0,
		0.4
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_continue_arrow_tween.parallel().tween_property(
		_continue_arrow,
		"offset_bottom",
		_continue_arrow_bottom - 6.0,
		0.4
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_continue_arrow_tween.tween_property(
		_continue_arrow,
		"offset_top",
		_continue_arrow_top,
		0.4
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_continue_arrow_tween.parallel().tween_property(
		_continue_arrow,
		"offset_bottom",
		_continue_arrow_bottom,
		0.4
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _hide_continue_arrow() -> void:
	_auto_wait = -1.0
	if _continue_arrow_tween != null and _continue_arrow_tween.is_running():
		_continue_arrow_tween.kill()
	_continue_arrow.offset_top = _continue_arrow_top
	_continue_arrow.offset_bottom = _continue_arrow_bottom
	_continue_arrow.hide()


func _on_close_finished() -> void:
	hide()
	_is_active = false
	_is_closing = false
	_player_input_pending = false
	_lines.clear()
	_segments.clear()
	dialogue_finished.emit()


func _update_pivot() -> void:
	pivot_offset = size * 0.5
