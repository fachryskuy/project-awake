class_name RequestScheduler
extends Node

signal next_request_scheduled(seconds: float, index: int)

@export var typing_system: TypingSystem

@export_group("Timing")
@export var auto_start: bool = false
@export var first_request_delay_seconds: float = 10.0
@export var min_interval_seconds: float = 20.0
@export var max_interval_seconds: float = 35.0

@export_group("Progress")
@export var repeat_food_on_fail: bool = true

var _running := false
var _paused := false
var _wait_left := 0.0
var _next_request_index := -1
var _successes := 0


func _ready() -> void:
	if typing_system == null:
		var found := get_tree().get_first_node_in_group("typing_system")
		if found is TypingSystem:
			typing_system = found

	if typing_system == null:
		push_error("RequestScheduler: assign typing_system or add a TypingSystem to group 'typing_system'.")
		return

	_connect_typing_system()
	set_process(false)
	if auto_start:
		start.call_deferred()


func _connect_typing_system() -> void:
	if not typing_system.request_succeeded.is_connected(_on_request_succeeded):
		typing_system.request_succeeded.connect(_on_request_succeeded)
	if not typing_system.request_failed.is_connected(_on_request_failed):
		typing_system.request_failed.connect(_on_request_failed)
	if not typing_system.idle_entered.is_connected(_on_idle_entered):
		typing_system.idle_entered.connect(_on_idle_entered)


func start() -> void:
	if _running or typing_system == null:
		return
	if not _choose_next_request_if_missing():
		return

	_running = true
	_paused = false
	if typing_system.is_active():
		_wait_left = 0.0
	else:
		_wait_left = maxf(first_request_delay_seconds, 0.0)
		next_request_scheduled.emit(_wait_left, get_next_index())
	set_process(true)


func stop() -> void:
	_running = false
	_wait_left = 0.0
	set_process(false)


func reset() -> void:
	_running = false
	_paused = false
	_wait_left = 0.0
	_next_request_index = -1
	_successes = 0
	set_process(false)
	if typing_system != null and typing_system.is_active():
		typing_system.cancel_request()


func set_paused(value: bool) -> void:
	_paused = value


func is_running() -> bool:
	return _running


func is_paused() -> bool:
	return _paused


func get_success_count() -> int:
	return _successes


func get_next_index() -> int:
	return _next_request_index


func get_time_until_next() -> float:
	return _wait_left


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if not _running or _paused or typing_system == null:
		return
	if typing_system.is_active():
		return

	if _wait_left > 0.0:
		_wait_left = maxf(_wait_left - delta, 0.0)
		if _wait_left > 0.0:
			return

	_try_start()


func _try_start() -> void:
	if not _choose_next_request_if_missing():
		stop()
		return
	var started := typing_system.start_request(_next_request_index)
	if started:
		_wait_left = 0.0
	else:
		_wait_left = maxf(min_interval_seconds, 1.0)
		next_request_scheduled.emit(_wait_left, get_next_index())
		push_warning("RequestScheduler: random food request start was rejected; retrying.")


func _on_request_succeeded(_index: int) -> void:
	_successes += 1
	if not _choose_next_request():
		stop()


func _on_request_failed(_index: int, _reason: String) -> void:
	if not repeat_food_on_fail:
		if not _choose_next_request():
			stop()


func _on_idle_entered() -> void:
	if not _running:
		return
	if not _choose_next_request_if_missing():
		stop()
		return

	var low := maxf(min_interval_seconds, 0.0)
	var high := maxf(max_interval_seconds, low)
	_wait_left = randf_range(low, high)
	next_request_scheduled.emit(_wait_left, get_next_index())


func _choose_next_request_if_missing() -> bool:
	if _next_request_index >= 0 and _next_request_index < FoodRequests.REQUESTS.size():
		return true
	return _choose_next_request()


func _choose_next_request() -> bool:
	var count := FoodRequests.REQUESTS.size()
	if count == 0:
		push_error("RequestScheduler: request list is empty.")
		return false

	if count == 1 or _next_request_index < 0 or _next_request_index >= count:
		_next_request_index = randi_range(0, count - 1)
		return true

	var candidate := randi_range(0, count - 2)
	if candidate >= _next_request_index:
		candidate += 1
	_next_request_index = candidate
	return true
