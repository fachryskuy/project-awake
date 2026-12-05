extends Control

const MAX_LOG_LINES := 5
const DIALOGUE_EPISODE_ONE := preload("res://Script/dialogue_episode_01.gd")

@onready var typing: TypingSystem = $TypingSystem
@onready var _dialogue_grid: GridContainer = %DialogueGrid
@onready var _state_label: Label = %StateLabel
@onready var _signal_log: Label = %SignalLog
@onready var _eye_drag_area: Control = %EyeDragArea

var _log_lines: Array[String] = []
var _last_unhandled_key := ""
var _drag_press_count := 0
var _drag_motion_count := 0
var _last_time_left := 0.0
var _last_time_total := 0.0
var _last_logged_second := -1


func _ready() -> void:
	_build_dialogue_buttons()

	typing.dialogue_started.connect(_on_dialogue_started)
	typing.dialogue_succeeded.connect(_on_dialogue_succeeded)
	typing.dialogue_failed.connect(_on_dialogue_failed)
	typing.mistake_made.connect(_on_mistake_made)
	typing.time_changed.connect(_on_time_changed)
	typing.idle_entered.connect(_on_idle_entered)

	%CancelButton.pressed.connect(_on_cancel_pressed)
	_eye_drag_area.gui_input.connect(_on_eye_drag_area_gui_input)

	_log("Scene ready: typing idle.")
	_update_state_label()


func _process(_delta: float) -> void:
	_update_state_label()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_last_unhandled_key = OS.get_keycode_string(event.physical_keycode)
		if event.keycode == KEY_ESCAPE:
			_log("Escape reached _unhandled_input")


func _build_dialogue_buttons() -> void:
	for index in range(DIALOGUE_EPISODE_ONE.LINES.size()):
		var entry: Dictionary = DIALOGUE_EPISODE_ONE.LINES[index]
		if not bool(entry.get("player_input", false)):
			continue
		var button := Button.new()
		var text := _dialogue_text(entry)
		button.text = "%d  %s" % [index, text]
		button.tooltip_text = text
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(128, 28)
		button.clip_text = true
		button.pressed.connect(_on_dialogue_button_pressed.bind(index))
		_dialogue_grid.add_child(button)


func _dialogue_text(entry: Dictionary) -> String:
	var text := ""
	for segment in entry.get("segments", []):
		if segment is Dictionary:
			text += str(segment.get("text", ""))
	return text


func _update_state_label() -> void:
	var time_text := "-"
	if typing.is_active():
		time_text = "%.1f / %.1fs" % [_last_time_left, _last_time_total]

	_state_label.text = "Typing: %s   Time: %s\nScript lines: %d\nLast unhandled key: %s   Eye drags: %d press / %d motion" % [
		typing.get_state_name(),
		time_text,
		DIALOGUE_EPISODE_ONE.LINES.size(),
		_last_unhandled_key if _last_unhandled_key != "" else "-",
		_drag_press_count,
		_drag_motion_count,
	]


func _on_dialogue_button_pressed(index: int) -> void:
	var line: Dictionary = DIALOGUE_EPISODE_ONE.LINES[index]
	if not typing.start_dialogue(index, str(line["speaker"]), _dialogue_text(line)):
		_log("start_dialogue(%d) rejected (already active)" % index)


func _on_cancel_pressed() -> void:
	if typing.is_active():
		typing.cancel_dialogue()
		_log("cancel_dialogue()")
	else:
		_log("cancel_dialogue() ignored (already idle)")


func _on_dialogue_started(index: int, text: String) -> void:
	_last_logged_second = -1
	_log("dialogue_started(%d, \"%s\")" % [index, text])


func _on_dialogue_succeeded(index: int) -> void:
	_log("dialogue_succeeded(%d)" % index)


func _on_dialogue_failed(index: int, reason: String) -> void:
	_log("dialogue_failed(%d, \"%s\")" % [index, reason])


func _on_mistake_made(count: int, max_mistakes: int) -> void:
	_log("mistake_made(%d, %d)" % [count, max_mistakes])


func _on_time_changed(time_left: float, time_total: float) -> void:
	_last_time_left = time_left
	_last_time_total = time_total
	var second := int(ceil(time_left))
	if second != _last_logged_second:
		_last_logged_second = second
		_log("time_changed(%.1f / %.1f)" % [time_left, time_total])


func _on_idle_entered() -> void:
	_log("idle_entered")


func _on_eye_drag_area_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_press_count += 1
			_log("eye drag press at %s" % str(event.position))
		else:
			_log("eye drag release at %s" % str(event.position))
	elif event is InputEventMouseMotion:
		_drag_motion_count += 1
		if _drag_motion_count % 10 == 0:
			print("eye drag motion relative=", event.relative)


func _log(message: String) -> void:
	var stamp := Time.get_ticks_msec() / 1000.0
	_log_lines.append("[%6.2f] %s" % [stamp, message])
	while _log_lines.size() > MAX_LOG_LINES:
		_log_lines.pop_front()
	_signal_log.text = "\n".join(_log_lines)
	print(message)
