extends Control

const MAX_LOG_LINES := 5

@onready var typing: TypingSystem = $TypingSystem
@onready var scheduler: RequestScheduler = $RequestScheduler
@onready var _request_grid: GridContainer = %RequestGrid
@onready var _state_label: Label = %StateLabel
@onready var _signal_log: Label = %SignalLog
@onready var _pause_button: Button = %PauseSchedulerButton
@onready var _eye_drag_area: Control = %EyeDragArea

var _log_lines: Array[String] = []
var _scheduler_paused := false
var _last_unhandled_key := ""
var _drag_press_count := 0
var _drag_motion_count := 0
var _last_time_left := 0.0
var _last_time_total := 0.0
var _last_logged_second := -1


func _ready() -> void:
	_build_request_buttons()

	typing.request_started.connect(_on_request_started)
	typing.request_succeeded.connect(_on_request_succeeded)
	typing.request_failed.connect(_on_request_failed)
	typing.mistake_made.connect(_on_mistake_made)
	typing.time_changed.connect(_on_time_changed)
	typing.idle_entered.connect(_on_idle_entered)

	scheduler.next_request_scheduled.connect(_on_next_request_scheduled)
	scheduler.all_requests_done.connect(_on_all_requests_done)

	%StartSchedulerButton.pressed.connect(_on_start_scheduler_pressed)
	%StopSchedulerButton.pressed.connect(_on_stop_scheduler_pressed)
	_pause_button.pressed.connect(_on_pause_scheduler_pressed)
	%CancelButton.pressed.connect(_on_cancel_pressed)
	_eye_drag_area.gui_input.connect(_on_eye_drag_area_gui_input)

	_log("Scene ready: typing idle, scheduler stopped.")
	_update_state_label()


func _process(_delta: float) -> void:
	_update_state_label()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_last_unhandled_key = OS.get_keycode_string(event.physical_keycode)
		if event.keycode == KEY_ESCAPE:
			_log("Escape reached _unhandled_input")


func _build_request_buttons() -> void:
	for index in range(FoodRequests.REQUESTS.size()):
		var entry: Dictionary = FoodRequests.REQUESTS[index]
		var button := Button.new()
		button.text = "%d  %s" % [index, str(entry.get("text", ""))]
		button.tooltip_text = str(entry.get("text", ""))
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(128, 28)
		button.clip_text = true
		button.pressed.connect(_on_request_button_pressed.bind(index))
		_request_grid.add_child(button)


func _update_state_label() -> void:
	var scheduler_text := "stopped"
	if scheduler.is_done():
		scheduler_text = "done"
	elif scheduler.is_running():
		if scheduler.is_paused():
			scheduler_text = "paused"
		elif typing.is_active():
			scheduler_text = "waiting for idle"
		else:
			scheduler_text = "next in %.1fs (index %d)" % [
				scheduler.get_time_until_next(),
				scheduler.get_next_index(),
			]

	var time_text := "-"
	if typing.is_active():
		time_text = "%.1f / %.1fs" % [_last_time_left, _last_time_total]

	_state_label.text = "Typing: %s   Time: %s\nScheduler: %s   Success: %d/%d\nLast unhandled key: %s   Eye drags: %d press / %d motion" % [
		typing.get_state_name(),
		time_text,
		scheduler_text,
		scheduler.get_success_count(),
		scheduler.total_requests,
		_last_unhandled_key if _last_unhandled_key != "" else "-",
		_drag_press_count,
		_drag_motion_count,
	]


func _on_request_button_pressed(index: int) -> void:
	if not typing.start_request(index):
		_log("start_request(%d) rejected (already active)" % index)


func _on_cancel_pressed() -> void:
	if typing.is_active():
		typing.cancel_request()
		_log("cancel_request()")
	else:
		_log("cancel_request() ignored (already idle)")


func _on_start_scheduler_pressed() -> void:
	scheduler.start()
	_log("scheduler.start()")


func _on_stop_scheduler_pressed() -> void:
	scheduler.stop()
	_log("scheduler.stop()")


func _on_pause_scheduler_pressed() -> void:
	_scheduler_paused = not _scheduler_paused
	scheduler.set_paused(_scheduler_paused)
	_pause_button.text = "Resume Scheduler" if _scheduler_paused else "Pause Scheduler"
	_log("scheduler.set_paused(%s)" % str(_scheduler_paused))


func _on_request_started(index: int, text: String) -> void:
	_last_logged_second = -1
	_log("request_started(%d, \"%s\")" % [index, text])


func _on_request_succeeded(index: int) -> void:
	_log("request_succeeded(%d)" % index)


func _on_request_failed(index: int, reason: String) -> void:
	_log("request_failed(%d, \"%s\")" % [index, reason])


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


func _on_next_request_scheduled(seconds: float, index: int) -> void:
	_log("next_request_scheduled(%.1fs, %d)" % [seconds, index])


func _on_all_requests_done() -> void:
	_log("all_requests_done")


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
