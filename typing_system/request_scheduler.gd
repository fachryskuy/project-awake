class_name RequestScheduler
extends Node

signal next_request_scheduled(seconds: float, index: int)
signal all_requests_done

@export var typing_system: TypingSystem

@export_group("Timing")
@export var auto_start: bool = false
@export var first_request_delay_seconds: float = 10.0
@export var min_interval_seconds: float = 20.0
@export var max_interval_seconds: float = 35.0

@export_group("Progress")
@export var total_requests: int = 10
@export var repeat_food_on_fail: bool = true

var _running := false
var _paused := false
var _wait_left := 0.0
var _next_index := 0
var _successes := 0


func _ready() -> void:
	if typing_system == null:
		var found := get_tree().get_first_node_in_group("typing_system")
		if found is TypingSystem:
			typing_system = found

	if typing_system == null:
		push_error("RequestScheduler: assign typing_system or add a TypingSystem to group 'typing_system'.")
		return

	typing_system.request_succeeded.connect(_on_request_succeeded)
	typing_system.request_failed.connect(_on_request_failed)
	typing_system.idle_entered.connect(_on_idle_entered)
	set_process(false)

	if auto_start:
		start.call_deferred()


func start() -> void:
	if _running or typing_system == null:
		return
	if _successes >= total_requests:
		return

	_running = true
	_paused = false
	if typing_system.is_active():
		_wait_left = 0.0
	else:
		_wait_left = maxf(first_request_delay_seconds, 0.0)
		next_request_scheduled.emit(_wait_left, _next_index % FoodRequests.REQUESTS.size())
	set_process(true)


func stop() -> void:
	_running = false
	_wait_left = 0.0
	set_process(false)


func reset() -> void:
	_running = false
	_paused = false
	_wait_left = 0.0
	_next_index = 0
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


func is_done() -> bool:
	return _successes >= total_requests


func get_success_count() -> int:
	return _successes


func get_next_index() -> int:
	return _next_index


func get_time_until_next() -> float:
	return _wait_left


func _process(delta: float) -> void:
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
	var count := FoodRequests.REQUESTS.size()
	if count <= 0:
		push_error("RequestScheduler: request list is empty.")
		stop()
		return

	var index := _next_index % count
	if typing_system.start_request(index):
		_wait_left = 0.0
	else:
		_wait_left = maxf(min_interval_seconds, 1.0)
		push_warning("RequestScheduler: start_request(%d) was rejected; retrying." % index)


func _on_request_succeeded(_index: int) -> void:
	_successes += 1
	_advance_index()
	if _successes >= total_requests:
		_running = false
		_wait_left = 0.0
		set_process(false)
		all_requests_done.emit()


func _on_request_failed(_index: int, _reason: String) -> void:
	if not repeat_food_on_fail:
		_advance_index()


func _on_idle_entered() -> void:
	if not _running or _successes >= total_requests:
		return
	var count := FoodRequests.REQUESTS.size()
	if count <= 0:
		return

	var low := maxf(min_interval_seconds, 0.0)
	var high := maxf(max_interval_seconds, low)
	_wait_left = randf_range(low, high)
	next_request_scheduled.emit(_wait_left, _next_index % count)


func _advance_index() -> void:
	var count := FoodRequests.REQUESTS.size()
	if count > 0:
		_next_index = (_next_index + 1) % count
