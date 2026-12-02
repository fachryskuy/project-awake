extends SceneTree

# Run with: godot --headless --path . --script res://tests/difficulty_director_test.gd
const DIRECTOR_SCRIPT := preload("res://Script/DifficultyDirector.gd")
const BREATHING_SCENE := preload("res://breathing_system/CompactBreathingHUD.tscn")
const TYPING_SCENE := preload("res://typing_system/TypingSystem.tscn")
const SCHEDULER_SCENE := preload("res://typing_system/RequestScheduler.tscn")

const PHASE_EARLY := 0
const PHASE_MID := 1
const PHASE_LATE := 2

var _checks := 0
var _failures: Array[String] = []
var _game_manager: Node


func _initialize() -> void:
	_game_manager = root.get_node("GameManager")
	_run_tests()


func _run_tests() -> void:
	await process_frame

	print("== Difficulty director: initial state ==")
	_test_initial_state()

	print("== Difficulty director: time progression ==")
	_test_time_progression()

	print("== Difficulty director: good performance ==")
	_test_good_performance()

	print("== Difficulty director: isolated outcomes ==")
	_test_isolated_outcomes()

	print("== Difficulty director: active challenge guard ==")
	_test_active_challenge_guard()

	print("== Difficulty director: repeated failures ==")
	_test_repeated_failures()

	print("== Difficulty director: critical condition safeguards ==")
	_test_critical_safeguards()

	print("== Difficulty director: cooldown and stability ==")
	_test_cooldown_and_stability()

	print("== Difficulty director: parameter limits ==")
	_test_parameter_limits()

	print("== Difficulty director: pause and game over ==")
	_test_pause_and_game_over()

	print("== Difficulty director: restart reset ==")
	_test_restart_reset()

	print("== Difficulty director: debug snapshot ==")
	_test_debug_snapshot()

	print("== Difficulty director: scheduler scaling ==")
	_test_scheduler_scaling()

	print("== Difficulty director: breathing refill scaling ==")
	await _test_breathing_refill_scaling()

	print("RESULT: %d checks, %d failures" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL CHECKS PASSED")
	else:
		for failure in _failures:
			printerr("FAILED: " + failure)
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: " + message)
	else:
		_failures.append(message)
		printerr("FAIL: " + message)


func _wait_frames(count: int) -> void:
	for _index in range(count):
		await process_frame


func _make_director() -> DifficultyDirector:
	_game_manager.start_game()
	var director: DifficultyDirector = DIRECTOR_SCRIPT.new()
	director.debug_logging = false
	root.add_child(director)
	director.start()
	director.set_process(false)
	return director


func _advance(director: DifficultyDirector, seconds: float, step: float = 0.1) -> void:
	var remaining := seconds
	while remaining > 0.0:
		var slice := minf(step, remaining)
		director._process(slice)
		remaining -= slice


func _configure_long_time(director: DifficultyDirector) -> void:
	director.early_game_duration = 1000.0
	director.mid_game_duration = 1000.0
	director.late_game_ramp_duration = 1000.0
	director.difficulty_change_rate_per_second = 100.0
	director.adjustment_cooldown_seconds = 1.0
	director.start()
	director.set_process(false)


func _test_initial_state() -> void:
	var director := _make_director()
	_check(is_equal_approx(director.get_survival_time(), 0.0), "difficulty starts at zero survival time")
	_check(
		is_equal_approx(director.get_difficulty_score(), director.min_difficulty),
		"difficulty starts at the configured minimum"
	)
	_check(director.get_phase() == PHASE_EARLY, "difficulty starts in the early phase")
	_check(director.get_oxygen_drain_multiplier() == 1.0, "drain multiplier starts neutral")
	_check(director.get_oxygen_refill_multiplier() == 1.0, "refill multiplier starts neutral")
	_check(director.get_request_interval_multiplier() == 1.0, "request interval multiplier starts neutral")
	_check(director.get_emergency_frequency_multiplier() == 1.0, "emergency frequency starts neutral")
	_check(director.get_emergency_difficulty_multiplier() == 1.0, "emergency difficulty starts neutral")
	_check(director.get_recovery_multiplier() == director.max_recovery_multiplier, "early recovery is generous")
	_check(director.get_recent_success_rate() < 0.0, "no request history exists at start")
	_check(director.get_adjustment_count() == 0, "no adaptive adjustments happen at start")
	director.free()


func _test_time_progression() -> void:
	var director := _make_director()
	director.early_game_duration = 10.0
	director.mid_game_duration = 10.0
	director.late_game_ramp_duration = 10.0
	director.adjustment_cooldown_seconds = 999.0
	director.difficulty_change_rate_per_second = 1.0
	director.start()
	director.set_process(false)

	var initial := director.get_difficulty_score()
	_advance(director, 9.8)
	var before_transition := director.get_difficulty_score()
	_check(director.get_phase() == PHASE_EARLY, "time below the first threshold stays early")
	_check(before_transition > initial, "difficulty rises with survival time")

	_advance(director, 0.4)
	_check(director.get_phase() == PHASE_MID, "the first survival threshold enters the mid phase")
	_check(director.get_difficulty_score() >= before_transition, "difficulty never drops at a phase boundary")
	_check(
		director.get_difficulty_score() - before_transition < 0.05,
		"phase transitions do not create a difficulty jump"
	)
	var mid_score := director.get_difficulty_score()

	_advance(director, 9.9)
	_check(director.get_phase() == PHASE_LATE, "the second survival threshold enters the late phase")
	_check(director.get_difficulty_score() > mid_score, "difficulty keeps rising through the mid phase")

	_advance(director, 10.0)
	_check(
		director.get_difficulty_score() >= 0.99,
		"difficulty reaches its maximum after the late-game ramp"
	)
	_check(
		director.get_difficulty_score() <= director.max_difficulty,
		"difficulty never exceeds the maximum"
	)
	_check(
		is_equal_approx(director.get_oxygen_drain_multiplier(), director.max_oxygen_drain_multiplier),
		"oxygen drain uses the configured maximum at maximum difficulty"
	)
	_check(
		is_equal_approx(director.get_oxygen_refill_multiplier(), director.min_oxygen_refill_multiplier),
		"oxygen refill uses the configured minimum at maximum difficulty"
	)
	_check(
		is_equal_approx(director.get_request_interval_multiplier(), director.min_request_interval_multiplier),
		"request interval uses the configured minimum at maximum difficulty"
	)
	_check(
		is_equal_approx(
			director.get_emergency_frequency_multiplier(),
			director.max_emergency_frequency_multiplier
		),
		"emergency frequency uses the configured maximum at maximum difficulty"
	)
	_check(
		is_equal_approx(
			director.get_emergency_difficulty_multiplier(),
			director.max_emergency_difficulty_multiplier
		),
		"emergency difficulty uses the configured maximum at maximum difficulty"
	)
	_check(director.get_recovery_multiplier() == 1.0, "recovery is not eliminated at maximum difficulty")
	director.free()


func _test_good_performance() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.update_vitals(1.0, 1.0)

	var baseline := director.get_difficulty_score()
	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	var first_offset := director.get_adaptive_offset()
	_check(first_offset > 0.0, "three consecutive successes increase adaptive pressure")
	_check(director.get_difficulty_score() > baseline, "good performance raises difficulty above the time baseline")
	_check(director.get_adjustment_count() >= 1, "good performance records a difficulty adjustment")

	_advance(director, 6.0)
	_check(
		is_equal_approx(director.get_adaptive_offset(), first_offset),
		"difficulty does not keep rising without new request results"
	)

	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	_check(director.get_adaptive_offset() > first_offset, "sustained good performance keeps increasing gradually")
	_check(director.get_adjustment_count() >= 2, "sustained good performance records further adjustments")
	director.free()


func _test_isolated_outcomes() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.update_vitals(1.0, 1.0)

	director.record_request_result(true)
	_advance(director, 1.05)
	_check(director.get_adaptive_offset() == 0.0, "one success does not change difficulty")

	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	var offset_before := director.get_adaptive_offset()
	director.record_request_result(false)
	_advance(director, 1.05)
	_check(
		is_equal_approx(director.get_adaptive_offset(), offset_before),
		"one isolated failure does not reduce difficulty"
	)
	director.free()


func _test_active_challenge_guard() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.update_vitals(1.0, 1.0)
	for _index in range(3):
		director.record_request_result(true)

	director.set_challenge_active(true)
	var offset_before := director.get_adaptive_offset()
	_advance(director, 1.05)
	_check(
		is_equal_approx(director.get_adaptive_offset(), offset_before),
		"an active challenge blocks difficulty increases"
	)

	director.set_challenge_active(false)
	_advance(director, 1.05)
	_check(
		director.get_adaptive_offset() > offset_before,
		"difficulty can rise after the challenge ends"
	)
	director.free()


func _test_repeated_failures() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.update_vitals(1.0, 1.0)

	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	var offset_before := director.get_adaptive_offset()
	var interval_before := director.get_request_interval_multiplier()
	_check(offset_before > 0.0, "a positive adaptive offset exists before the failure streak")

	for _index in range(3):
		director.record_request_result(false)
	_advance(director, 1.05)
	_check(director.get_adaptive_offset() < offset_before, "repeated failures reduce adaptive pressure")
	_check(director.get_relief_remaining() > 0.0, "repeated failures open a relief window")
	_check(
		director.get_request_interval_multiplier() > interval_before,
		"repeated failures lengthen request intervals"
	)
	_check(director.get_difficulty_score() >= director.min_difficulty, "relief never undershoots the minimum")

	var relieved_offset := director.get_adaptive_offset()
	_advance(director, 6.0)
	_check(
		is_equal_approx(director.get_adaptive_offset(), relieved_offset),
		"relief does not keep escalating without new request results"
	)
	director.free()


func _test_critical_safeguards() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.update_vitals(1.0, 1.0)

	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	var offset_before := director.get_adaptive_offset()
	_check(offset_before > 0.0, "a positive adaptive offset exists before the HP check")

	director.update_vitals(0.1, 1.0)
	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	_check(director.get_adaptive_offset() < offset_before, "critical HP reduces adaptive pressure")
	_check(director.get_relief_remaining() > 0.0, "critical HP opens a relief window")

	var relieved_offset := director.get_adaptive_offset()
	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	_check(director.get_adaptive_offset() <= relieved_offset, "critical HP blocks difficulty increases")

	director.update_vitals(1.0, 0.0)
	director.record_request_result(true)
	director.record_request_result(true)
	director.record_request_result(true)
	_advance(director, 1.05)
	_check(director.get_adaptive_offset() < relieved_offset, "zero oxygen reduces adaptive pressure")
	director.free()


func _test_cooldown_and_stability() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.adjustment_cooldown_seconds = 5.0
	director.update_vitals(1.0, 1.0)
	for _index in range(3):
		director.record_request_result(true)

	_advance(director, 4.9)
	_check(director.get_adjustment_count() == 0, "difficulty does not adjust before the cooldown")
	_advance(director, 0.2)
	_check(director.get_adjustment_count() == 1, "difficulty adjusts when the cooldown expires")
	_advance(director, 2.0)
	_check(director.get_adjustment_count() == 1, "difficulty does not adjust again inside the cooldown")
	director.free()

	var oscillation := _make_director()
	_configure_long_time(oscillation)
	oscillation.adjustment_cooldown_seconds = 1.0
	oscillation.update_vitals(1.0, 1.0)
	_advance(oscillation, 1.05)

	var max_delta := 0.0
	for _cycle in range(4):
		for _index in range(3):
			oscillation.record_request_result(true)
		var before := oscillation.get_adaptive_offset()
		_advance(oscillation, 1.05)
		max_delta = maxf(max_delta, absf(oscillation.get_adaptive_offset() - before))
		for _index in range(3):
			oscillation.record_request_result(false)
		before = oscillation.get_adaptive_offset()
		_advance(oscillation, 1.05)
		max_delta = maxf(max_delta, absf(oscillation.get_adaptive_offset() - before))

	var allowed_step := maxf(
		oscillation.adaptive_increase_step,
		oscillation.adaptive_decrease_step
	)
	_check(max_delta <= allowed_step + 0.0001, "adaptive difficulty changes stay bounded per adjustment")
	_check(
		oscillation.get_adaptive_offset() >= -oscillation.max_adaptive_offset
		and oscillation.get_adaptive_offset() <= oscillation.max_adaptive_offset,
		"adaptive offset stays inside its configured range"
	)
	oscillation.free()


func _test_parameter_limits() -> void:
	var director := _make_director()
	director.min_difficulty = 0.2
	director.max_difficulty = 0.8
	director.early_game_duration = 1.0
	director.mid_game_duration = 1.0
	director.late_game_ramp_duration = 1.0
	director.adjustment_cooldown_seconds = 0.5
	director.difficulty_change_rate_per_second = 100.0
	director.start()
	director.set_process(false)
	_check(
		is_equal_approx(director.get_difficulty_score(), director.min_difficulty),
		"custom minimum difficulty is respected at start"
	)

	var all_in_range := true
	for index in range(60):
		director.update_vitals(0.05 if index % 3 == 0 else 1.0, 0.0 if index % 5 == 0 else 1.0)
		director.record_request_result(index % 2 == 0)
		_advance(director, 0.2)
		all_in_range = all_in_range and director.get_difficulty_score() >= director.min_difficulty
		all_in_range = all_in_range and director.get_difficulty_score() <= director.max_difficulty
		all_in_range = all_in_range and director.get_oxygen_drain_multiplier() >= 1.0
		all_in_range = all_in_range and (
			director.get_oxygen_drain_multiplier() <= director.max_oxygen_drain_multiplier
		)
		all_in_range = all_in_range and (
			director.get_oxygen_refill_multiplier() >= director.min_oxygen_refill_multiplier
		)
		all_in_range = all_in_range and director.get_oxygen_refill_multiplier() <= 1.0
		all_in_range = all_in_range and (
			director.get_request_interval_multiplier() >= director.min_request_interval_multiplier
		)
		all_in_range = all_in_range and director.get_request_interval_multiplier() <= 1.0
		all_in_range = all_in_range and director.get_recovery_multiplier() >= 1.0
		all_in_range = all_in_range and (
			director.get_recovery_multiplier() <= director.max_recovery_multiplier
		)
		all_in_range = all_in_range and director.get_emergency_frequency_multiplier() >= 1.0
		all_in_range = all_in_range and (
			director.get_emergency_frequency_multiplier() <= director.max_emergency_frequency_multiplier
		)
		all_in_range = all_in_range and director.get_emergency_difficulty_multiplier() >= 1.0
		all_in_range = all_in_range and (
			director.get_emergency_difficulty_multiplier() <= director.max_emergency_difficulty_multiplier
		)
		all_in_range = all_in_range and director.get_performance_score() >= 0.0
		all_in_range = all_in_range and director.get_performance_score() <= 1.0
	_check(all_in_range, "every controlled parameter stays inside its configured limits")
	director.free()


func _test_pause_and_game_over() -> void:
	var director := _make_director()
	director.difficulty_change_rate_per_second = 100.0
	director.start()
	director.set_process(false)
	_advance(director, 2.0)
	var time_before := director.get_survival_time()
	var score_before := director.get_difficulty_score()
	var adjustments_before := director.get_adjustment_count()

	_game_manager.pause_game()
	director._process(5.0)
	_check(
		is_equal_approx(director.get_survival_time(), time_before),
		"pausing stops survival time"
	)
	_check(
		is_equal_approx(director.get_difficulty_score(), score_before),
		"pausing stops difficulty progression"
	)
	_check(director.get_adjustment_count() == adjustments_before, "pausing stops difficulty adjustments")

	_game_manager.resume_game()
	_advance(director, 1.0)
	_check(director.get_survival_time() > time_before, "resuming continues survival time")

	_game_manager.game_over()
	var time_at_game_over := director.get_survival_time()
	var score_at_game_over := director.get_difficulty_score()
	director._process(5.0)
	_check(
		is_equal_approx(director.get_survival_time(), time_at_game_over),
		"game over stops survival time"
	)
	_check(
		is_equal_approx(director.get_difficulty_score(), score_at_game_over),
		"game over stops difficulty progression"
	)
	director.stop()
	_check(not director.is_active(), "director can be stopped by the gameplay controller")
	_game_manager.start_game()
	director.free()


func _test_restart_reset() -> void:
	var director := _make_director()
	director.early_game_duration = 5.0
	director.mid_game_duration = 5.0
	director.late_game_ramp_duration = 5.0
	director.difficulty_change_rate_per_second = 100.0
	director.adjustment_cooldown_seconds = 1.0
	director.start()
	director.set_process(false)
	_advance(director, 6.0)
	for _index in range(3):
		director.record_request_result(true)
	director.update_vitals(0.5, 0.5)
	_advance(director, 1.05)
	_check(director.get_survival_time() > 0.0, "restart test first makes progress")
	_check(director.get_difficulty_score() > director.min_difficulty, "restart test first raises difficulty")

	director.start()
	director.set_process(false)
	_check(is_equal_approx(director.get_survival_time(), 0.0), "restart resets survival time")
	_check(
		is_equal_approx(director.get_difficulty_score(), director.min_difficulty),
		"restart resets difficulty to the minimum"
	)
	_check(director.get_phase() == PHASE_EARLY, "restart resets the phase to early")
	_check(director.get_recent_success_rate() < 0.0, "restart clears request history")
	_check(director.get_adaptive_offset() == 0.0, "restart clears adaptive offset")
	_check(director.get_adjustment_count() == 0, "restart clears the adjustment count")
	director.free()


func _test_debug_snapshot() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.update_vitals(0.8, 0.7)
	director.record_request_result(true)
	var snapshot := director.get_debug_snapshot()
	_check(snapshot.has("survival_time"), "debug snapshot includes survival time")
	_check(snapshot.has("difficulty_score"), "debug snapshot includes difficulty score")
	_check(snapshot.has("phase"), "debug snapshot includes the phase")
	_check(snapshot.has("performance_score"), "debug snapshot includes recent performance")
	_check(snapshot.has("recent_success_rate"), "debug snapshot includes the recent success rate")
	_check(snapshot.has("multipliers"), "debug snapshot includes the current multipliers")
	director.free()


func _test_scheduler_scaling() -> void:
	var typing: TypingSystem = TYPING_SCENE.instantiate()
	root.add_child(typing)
	typing.set_process(false)

	var scheduler: RequestScheduler = SCHEDULER_SCENE.instantiate()
	scheduler.typing_system = typing
	root.add_child(scheduler)
	scheduler.set_process(false)
	scheduler._running = true
	scheduler.min_interval_seconds = 20.0
	scheduler.max_interval_seconds = 20.0

	scheduler.set_interval_multiplier(0.5)
	scheduler.set_recovery_multiplier(1.5)
	scheduler._last_request_failed = true
	scheduler._on_idle_entered()
	_check(
		is_equal_approx(scheduler.get_time_until_next(), 15.0),
		"failed requests receive the interval and recovery scaling"
	)

	scheduler._last_request_failed = false
	scheduler._on_idle_entered()
	_check(
		is_equal_approx(scheduler.get_time_until_next(), 10.0),
		"normal requests receive only the interval scaling"
	)

	scheduler.set_interval_multiplier(0.01)
	_check(scheduler.get_interval_multiplier() == 0.25, "interval multiplier has a safe lower bound")
	scheduler.set_interval_multiplier(99.0)
	_check(scheduler.get_interval_multiplier() == 2.0, "interval multiplier has a safe upper bound")
	scheduler.set_recovery_multiplier(0.1)
	_check(scheduler.get_recovery_multiplier() == 1.0, "recovery multiplier never cuts recovery")
	scheduler.set_recovery_multiplier(99.0)
	_check(scheduler.get_recovery_multiplier() == 2.0, "recovery multiplier has a safe upper bound")

	scheduler.free()
	typing.free()


func _test_breathing_refill_scaling() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1152, 648)
	root.add_child(viewport)
	var host := Control.new()
	host.size = Vector2(1152, 648)
	viewport.add_child(host)
	var breathing: BreathingSystem = BREATHING_SCENE.instantiate()
	breathing.auto_start = false
	breathing.starting_oxygen = 50.0
	breathing.max_oxygen = 100.0
	breathing.refill_per_second = 25.0
	host.add_child(breathing)
	await _wait_frames(2)
	breathing.start()
	breathing.set_process(false)

	breathing.set_refill_multiplier(0.5)
	breathing._on_hold_started()
	breathing._process(1.0)
	_check(
		is_equal_approx(breathing.oxygen, 62.5),
		"refill multiplier scales oxygen recovery"
	)
	breathing._on_hold_ended()

	breathing.reset()
	_check(is_equal_approx(breathing.refill_multiplier, 1.0), "breathing reset restores the refill multiplier")

	breathing.free()
	host.free()
	viewport.free()
