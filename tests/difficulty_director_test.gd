extends SceneTree

# Run with: godot --headless --path . --script res://tests/difficulty_director_test.gd
const DIRECTOR_SCRIPT := preload("res://Script/DifficultyDirector.gd")
const BREATHING_SCENE := preload("res://breathing_system/CompactBreathingHUD.tscn")
const TYPING_SCENE := preload("res://typing_system/TypingSystem.tscn")
const SCHEDULER_SCENE := preload("res://typing_system/RequestScheduler.tscn")

const PHASE_EARLY := 0
const PHASE_MID := 1
const PHASE_LATE := 2

const EASY_VALUES := {
	"oxygen_drain_multiplier": 0.85,
	"oxygen_refill_multiplier": 1.15,
	"request_interval_multiplier": 1.20,
	"recovery_multiplier": 1.20,
	"emergency_frequency_multiplier": 0.80,
	"emergency_difficulty_multiplier": 0.85,
}
const NORMAL_VALUES := {
	"oxygen_drain_multiplier": 1.00,
	"oxygen_refill_multiplier": 1.00,
	"request_interval_multiplier": 1.00,
	"recovery_multiplier": 1.00,
	"emergency_frequency_multiplier": 1.00,
	"emergency_difficulty_multiplier": 1.00,
}
const HARD_VALUES := {
	"oxygen_drain_multiplier": 1.20,
	"oxygen_refill_multiplier": 0.90,
	"request_interval_multiplier": 0.85,
	"recovery_multiplier": 0.90,
	"emergency_frequency_multiplier": 1.20,
	"emergency_difficulty_multiplier": 1.15,
}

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

	print("== Difficulty director: base presets ==")
	_test_base_presets()

	print("== Difficulty director: effective multipliers ==")
	_test_effective_multipliers()

	print("== Difficulty director: time progression ==")
	_test_time_progression()

	print("== Difficulty director: preset differences and ceilings ==")
	_test_preset_differences()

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

	print("== Difficulty director: retry and new run ==")
	_test_retry_and_new_run()

	print("== Difficulty director: base difficulty immutability ==")
	_test_base_immutability()

	print("== Difficulty director: debug snapshot ==")
	_test_debug_snapshot()

	print("== Difficulty director: scheduler scaling ==")
	_test_scheduler_scaling()

	print("== Difficulty director: breathing refill scaling ==")
	await _test_breathing_refill_scaling()

	print("== Difficulty selection: UI flow ==")
	await _test_difficulty_selection_ui()

	print("== Difficulty selection: end-to-end flow ==")
	await _test_end_to_end_flow()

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


func _make_director(base: String = "normal") -> DifficultyDirector:
	_game_manager.start_game()
	var director: DifficultyDirector = DIRECTOR_SCRIPT.new()
	director.debug_logging = false
	root.add_child(director)
	director.set_base_difficulty(base)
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


func _configure_short_run(director: DifficultyDirector) -> void:
	director.early_game_duration = 3.0
	director.mid_game_duration = 3.0
	director.late_game_ramp_duration = 3.0
	director.difficulty_change_rate_per_second = 100.0
	director.adjustment_cooldown_seconds = 999.0
	director.start()
	director.set_process(false)


func _test_initial_state() -> void:
	var director := _make_director()
	_check(director.get_base_difficulty() == "normal", "difficulty starts on the normal preset")
	_check(director.get_adaptive_level() == 0.0, "adaptive level starts at zero")
	_check(director.get_phase() == PHASE_EARLY, "difficulty starts in the early phase")
	_check(
		is_equal_approx(director.get_effective_oxygen_drain_multiplier(), 1.0),
		"normal starts with the expected oxygen drain"
	)
	_check(
		is_equal_approx(director.get_effective_oxygen_refill_multiplier(), 1.0),
		"normal starts with the expected oxygen refill"
	)
	_check(
		is_equal_approx(director.get_effective_request_interval_multiplier(), 1.0),
		"normal starts with the expected request interval"
	)
	_check(
		is_equal_approx(
			director.get_effective_recovery_multiplier(),
			director.max_recovery_multiplier
		),
		"early recovery remains generous"
	)
	_check(
		is_equal_approx(director.get_effective_emergency_frequency_multiplier(), 1.0),
		"normal emergency frequency starts neutral"
	)
	_check(
		is_equal_approx(director.get_effective_emergency_difficulty_multiplier(), 1.0),
		"normal emergency difficulty starts neutral"
	)
	_check(director.get_recent_success_rate() < 0.0, "no request history exists at start")
	_check(director.get_adjustment_count() == 0, "no adaptive adjustments happen at start")
	director.free()


func _test_base_presets() -> void:
	_check_preset("easy", EASY_VALUES, "Easy")
	_check_preset("normal", NORMAL_VALUES, "Normal")
	_check_preset("hard", HARD_VALUES, "Hard")

	var normal := _make_director("normal")
	_check(normal.get_base_difficulty_name() == "NORMAL", "normal exposes its display name")
	_check(normal.get_base_preset().get("id", "") == "normal", "normal exposes its preset id")
	normal.free()

	var invalid := _make_director("hard")
	_check(not invalid.set_base_difficulty("impossible"), "invalid presets are rejected")
	_check(invalid.get_base_difficulty() == "hard", "an invalid preset keeps the previous base")
	invalid.free()


func _check_preset(id: String, expected: Dictionary, display_name: String) -> void:
	var director := _make_director(id)
	var preset := director.get_base_preset()
	_check(preset.get("id", "") == id, "%s preset has the correct id" % display_name)
	_check(preset.get("name", "") == display_name.to_upper(), "%s preset has a display name" % display_name)
	for key in expected:
		_check(
			is_equal_approx(float(preset.get(key, -1.0)), float(expected[key])),
			"%s preset has the configured %s" % [display_name, key]
		)

	var adaptive_drain := director.get_adaptive_oxygen_drain_multiplier()
	var adaptive_refill := director.get_adaptive_oxygen_refill_multiplier()
	var adaptive_interval := director.get_adaptive_request_interval_multiplier()
	var adaptive_recovery := director.get_adaptive_recovery_multiplier()
	var adaptive_emergency := director.get_adaptive_emergency_frequency_multiplier()
	var adaptive_emergency_difficulty := director.get_adaptive_emergency_difficulty_multiplier()

	_check(
		is_equal_approx(
			director.get_effective_oxygen_drain_multiplier(),
			float(expected["oxygen_drain_multiplier"]) * adaptive_drain
		),
		"%s effective drain is base times adaptive" % display_name
	)
	_check(
		is_equal_approx(
			director.get_effective_oxygen_refill_multiplier(),
			float(expected["oxygen_refill_multiplier"]) * adaptive_refill
		),
		"%s effective refill is base times adaptive" % display_name
	)
	_check(
		is_equal_approx(
			director.get_effective_request_interval_multiplier(),
			float(expected["request_interval_multiplier"]) * adaptive_interval
		),
		"%s effective request interval is base times adaptive" % display_name
	)
	_check(
		is_equal_approx(
			director.get_effective_recovery_multiplier(),
			float(expected["recovery_multiplier"]) * adaptive_recovery
		),
		"%s effective recovery is base times adaptive" % display_name
	)
	_check(
		is_equal_approx(
			director.get_effective_emergency_frequency_multiplier(),
			float(expected["emergency_frequency_multiplier"]) * adaptive_emergency
		),
		"%s effective emergency frequency is base times adaptive" % display_name
	)
	_check(
		is_equal_approx(
			director.get_effective_emergency_difficulty_multiplier(),
			float(expected["emergency_difficulty_multiplier"]) * adaptive_emergency_difficulty
		),
		"%s effective emergency difficulty is base times adaptive" % display_name
	)
	director.free()


func _test_effective_multipliers() -> void:
	var director := _make_director("hard")
	_configure_short_run(director)
	_advance(director, 20.0)
	_check(is_equal_approx(director.get_adaptive_level(), 1.0), "adaptive level reaches its ceiling")
	_check(
		is_equal_approx(
			director.get_adaptive_oxygen_drain_multiplier(),
			director.max_oxygen_drain_multiplier
		),
		"adaptive drain reaches its configured maximum"
	)
	_check(
		is_equal_approx(
			director.get_adaptive_oxygen_refill_multiplier(),
			director.min_oxygen_refill_multiplier
		),
		"adaptive refill reaches its configured minimum"
	)
	_check(
		is_equal_approx(
			director.get_effective_oxygen_drain_multiplier(),
			HARD_VALUES["oxygen_drain_multiplier"] * director.max_oxygen_drain_multiplier
		),
		"hard effective drain combines hard base and maximum adaptive pressure"
	)
	_check(
		is_equal_approx(
			director.get_effective_oxygen_refill_multiplier(),
			HARD_VALUES["oxygen_refill_multiplier"] * director.min_oxygen_refill_multiplier
		),
		"hard effective refill combines hard base and maximum adaptive pressure"
	)
	_check(
		is_equal_approx(
			director.get_effective_request_interval_multiplier(),
			HARD_VALUES["request_interval_multiplier"] * director.min_request_interval_multiplier
		),
		"hard effective request interval combines hard base and maximum adaptive pressure"
	)
	_check(
		is_equal_approx(
			director.get_effective_recovery_multiplier(),
			HARD_VALUES["recovery_multiplier"] * 1.0
		),
		"hard effective recovery preserves its base at maximum pressure"
	)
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

	var initial := director.get_adaptive_level()
	_advance(director, 9.8)
	var before_transition := director.get_adaptive_level()
	_check(director.get_phase() == PHASE_EARLY, "time below the first threshold stays early")
	_check(before_transition > initial, "adaptive pressure rises with survival time")

	_advance(director, 0.4)
	_check(director.get_phase() == PHASE_MID, "the first survival threshold enters the mid phase")
	_check(director.get_adaptive_level() >= before_transition, "difficulty never drops at a phase boundary")
	_check(
		director.get_adaptive_level() - before_transition < 0.05,
		"phase transitions do not create a difficulty jump"
	)
	var mid_score := director.get_adaptive_level()

	_advance(director, 9.9)
	_check(director.get_phase() == PHASE_LATE, "the second survival threshold enters the late phase")
	_check(director.get_adaptive_level() > mid_score, "difficulty keeps rising through the mid phase")

	_advance(director, 10.0)
	_check(director.get_adaptive_level() >= 0.99, "difficulty reaches its maximum after the late-game ramp")
	_check(director.get_adaptive_level() <= 1.0, "difficulty never exceeds the maximum")
	_check(
		is_equal_approx(
			director.get_effective_oxygen_drain_multiplier(),
			director.max_oxygen_drain_multiplier
		),
		"normal effective oxygen drain uses its adaptive maximum"
	)
	_check(
		is_equal_approx(
			director.get_effective_oxygen_refill_multiplier(),
			director.min_oxygen_refill_multiplier
		),
		"normal effective oxygen refill uses its adaptive minimum"
	)
	_check(
		is_equal_approx(
			director.get_effective_request_interval_multiplier(),
			director.min_request_interval_multiplier
		),
		"normal effective request interval uses its adaptive minimum"
	)
	_check(
		is_equal_approx(
			director.get_effective_emergency_frequency_multiplier(),
			director.max_emergency_frequency_multiplier
		),
		"normal effective emergency frequency uses its adaptive maximum"
	)
	_check(
		is_equal_approx(
			director.get_effective_emergency_difficulty_multiplier(),
			director.max_emergency_difficulty_multiplier
		),
		"normal effective emergency difficulty uses its adaptive maximum"
	)
	_check(director.get_effective_recovery_multiplier() == 1.0, "recovery is not eliminated at maximum difficulty")
	director.free()


func _test_preset_differences() -> void:
	var easy := _make_director("easy")
	var normal := _make_director("normal")
	var hard := _make_director("hard")
	for director in [easy, normal, hard]:
		_configure_short_run(director)
		_advance(director, 4.0)

	_check(
		hard.get_effective_oxygen_drain_multiplier()
		> normal.get_effective_oxygen_drain_multiplier()
		and normal.get_effective_oxygen_drain_multiplier()
		> easy.get_effective_oxygen_drain_multiplier(),
		"hard drains faster than normal, which drains faster than easy"
	)
	_check(
		easy.get_effective_oxygen_refill_multiplier()
		> normal.get_effective_oxygen_refill_multiplier()
		and normal.get_effective_oxygen_refill_multiplier()
		> hard.get_effective_oxygen_refill_multiplier(),
		"easy refills faster than normal, which refills faster than hard"
	)
	_check(
		easy.get_effective_request_interval_multiplier()
		> normal.get_effective_request_interval_multiplier()
		and normal.get_effective_request_interval_multiplier()
		> hard.get_effective_request_interval_multiplier(),
		"easy requests arrive slower than normal, which is slower than hard"
	)
	_check(
		easy.get_effective_recovery_multiplier()
		> normal.get_effective_recovery_multiplier()
		and normal.get_effective_recovery_multiplier()
		> hard.get_effective_recovery_multiplier(),
		"easy recovery stays stronger than normal, which stays stronger than hard"
	)
	_check(
		hard.get_effective_emergency_frequency_multiplier()
		> normal.get_effective_emergency_frequency_multiplier()
		and normal.get_effective_emergency_frequency_multiplier()
		> easy.get_effective_emergency_frequency_multiplier(),
		"hard emergency frequency is higher than normal, which is higher than easy"
	)

	for director in [easy, normal, hard]:
		_advance(director, 20.0)
		_check(
			is_equal_approx(director.get_adaptive_level(), 1.0),
			"%s reaches maximum adaptive pressure" % director.get_base_difficulty()
		)
	_check(
		hard.get_effective_oxygen_drain_multiplier()
		> normal.get_effective_oxygen_drain_multiplier()
		and normal.get_effective_oxygen_drain_multiplier()
		> easy.get_effective_oxygen_drain_multiplier(),
		"presets stay meaningfully different at maximum adaptive pressure"
	)

	easy.free()
	normal.free()
	hard.free()


func _test_good_performance() -> void:
	var director := _make_director()
	_configure_long_time(director)
	director.update_vitals(1.0, 1.0)

	var baseline := director.get_adaptive_level()
	for _index in range(3):
		director.record_request_result(true)
	_advance(director, 1.05)
	var first_offset := director.get_adaptive_offset()
	_check(first_offset > 0.0, "three consecutive successes increase adaptive pressure")
	_check(director.get_adaptive_level() > baseline, "good performance raises difficulty above the time baseline")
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

	var struggling := _make_director()
	_configure_long_time(struggling)
	struggling.update_vitals(1.0, 1.0)
	for _index in range(3):
		struggling.record_request_result(false)
	_advance(struggling, 1.05)
	_check(
		struggling.get_adaptive_offset() < 0.0,
		"a struggling player receives relief instead of escalation"
	)
	_check(
		director.get_adaptive_offset() > struggling.get_adaptive_offset(),
		"good performance escalates faster than poor performance over the same time"
	)
	director.free()
	struggling.free()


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
	var level_before := director.get_adaptive_level()
	director.record_request_result(false)
	_advance(director, 1.05)
	_check(
		is_equal_approx(director.get_adaptive_offset(), offset_before),
		"one isolated failure does not reduce difficulty"
	)
	_check(
		director.get_adaptive_level() - level_before < 0.01,
		"one mistake does not cause an excessive difficulty spike"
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
	var interval_before := director.get_effective_request_interval_multiplier()
	_check(offset_before > 0.0, "a positive adaptive offset exists before the failure streak")

	for _index in range(3):
		director.record_request_result(false)
	_advance(director, 1.05)
	_check(director.get_adaptive_offset() < offset_before, "repeated failures reduce adaptive pressure")
	_check(director.get_relief_remaining() > 0.0, "repeated failures open a relief window")
	_check(
		director.get_effective_request_interval_multiplier() > interval_before,
		"repeated failures lengthen request intervals"
	)
	_check(director.get_adaptive_level() >= 0.0, "relief never undershoots the minimum")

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
	var director := _make_director("hard")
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
		is_equal_approx(director.get_adaptive_difficulty_score(), director.min_difficulty),
		"custom minimum difficulty is respected at start"
	)
	_check(director.get_adaptive_level() == 0.0, "adaptive level is normalized against custom limits")

	var all_in_range := true
	for index in range(60):
		director.update_vitals(0.05 if index % 3 == 0 else 1.0, 0.0 if index % 5 == 0 else 1.0)
		director.record_request_result(index % 2 == 0)
		_advance(director, 0.2)
		all_in_range = all_in_range and director.get_adaptive_level() >= 0.0
		all_in_range = all_in_range and director.get_adaptive_level() <= 1.0
		all_in_range = all_in_range and (
			director.get_effective_oxygen_drain_multiplier() >= HARD_VALUES["oxygen_drain_multiplier"] * 1.0
		)
		all_in_range = all_in_range and (
			director.get_effective_oxygen_drain_multiplier()
			<= HARD_VALUES["oxygen_drain_multiplier"] * director.max_oxygen_drain_multiplier
		)
		all_in_range = all_in_range and (
			director.get_effective_oxygen_refill_multiplier()
			>= HARD_VALUES["oxygen_refill_multiplier"] * director.min_oxygen_refill_multiplier
		)
		all_in_range = all_in_range and (
			director.get_effective_oxygen_refill_multiplier() <= HARD_VALUES["oxygen_refill_multiplier"] * 1.0
		)
		all_in_range = all_in_range and (
			director.get_effective_request_interval_multiplier()
			>= HARD_VALUES["request_interval_multiplier"] * director.min_request_interval_multiplier
		)
		all_in_range = all_in_range and (
			director.get_effective_request_interval_multiplier()
			<= HARD_VALUES["request_interval_multiplier"] * 1.0
		)
		all_in_range = all_in_range and (
			director.get_effective_recovery_multiplier() >= HARD_VALUES["recovery_multiplier"] * 1.0
		)
		all_in_range = all_in_range and (
			director.get_effective_recovery_multiplier()
			<= HARD_VALUES["recovery_multiplier"] * director.max_recovery_multiplier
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
	var score_before := director.get_adaptive_level()
	var adjustments_before := director.get_adjustment_count()

	_game_manager.pause_game()
	director._process(5.0)
	_check(
		is_equal_approx(director.get_survival_time(), time_before),
		"pausing stops survival time"
	)
	_check(
		is_equal_approx(director.get_adaptive_level(), score_before),
		"pausing stops difficulty progression"
	)
	_check(director.get_adjustment_count() == adjustments_before, "pausing stops difficulty adjustments")

	_game_manager.resume_game()
	_advance(director, 1.0)
	_check(director.get_survival_time() > time_before, "resuming continues survival time")

	_game_manager.game_over()
	var time_at_game_over := director.get_survival_time()
	var score_at_game_over := director.get_adaptive_level()
	director._process(5.0)
	_check(
		is_equal_approx(director.get_survival_time(), time_at_game_over),
		"game over stops survival time"
	)
	_check(
		is_equal_approx(director.get_adaptive_level(), score_at_game_over),
		"game over stops difficulty progression"
	)
	director.stop()
	_check(not director.is_active(), "director can be stopped by the gameplay controller")
	_game_manager.start_game()
	director.free()


func _test_retry_and_new_run() -> void:
	var director := _make_director("hard")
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
	_check(director.get_survival_time() > 0.0, "retry test first makes progress")
	_check(director.get_adaptive_level() > 0.0, "retry test first raises difficulty")

	director.start()
	director.set_process(false)
	_check(director.get_base_difficulty() == "hard", "retry preserves the selected base difficulty")
	_check(is_equal_approx(director.get_survival_time(), 0.0), "retry resets survival time")
	_check(director.get_adaptive_level() == 0.0, "retry resets adaptive progression")
	_check(director.get_phase() == PHASE_EARLY, "retry resets the phase to early")
	_check(director.get_recent_success_rate() < 0.0, "retry clears request history")
	_check(director.get_adaptive_offset() == 0.0, "retry clears adaptive offset")
	_check(director.get_adjustment_count() == 0, "retry clears the adjustment count")
	_check(
		is_equal_approx(
			director.get_effective_oxygen_drain_multiplier(),
			HARD_VALUES["oxygen_drain_multiplier"]
		),
		"retry returns to the hard starting multipliers"
	)

	director.set_base_difficulty("easy")
	director.start()
	director.set_process(false)
	_check(director.get_base_difficulty() == "easy", "a new run can select a different base")
	_check(director.get_adaptive_level() == 0.0, "a new run starts with fresh adaptive progression")
	_check(
		is_equal_approx(
			director.get_effective_oxygen_drain_multiplier(),
			EASY_VALUES["oxygen_drain_multiplier"]
		),
		"a new run applies the new base multipliers"
	)
	director.free()


func _test_base_immutability() -> void:
	var director := _make_director("easy")
	var preset_before := director.get_base_preset().duplicate()
	_configure_short_run(director)
	director.update_vitals(0.2, 0.1)
	for _index in range(4):
		director.record_request_result(true)
	_advance(director, 30.0)
	_check(director.get_base_difficulty() == "easy", "adaptive progression leaves the base id unchanged")
	_check(
		is_equal_approx(float(director.get_base_preset().get("oxygen_drain_multiplier", -1.0)), 0.85),
		"adaptive progression leaves the base drain value unchanged"
	)
	_check(
		is_equal_approx(float(preset_before.get("oxygen_drain_multiplier", -1.0)), 0.85),
		"the base preset snapshot is not mutated"
	)

	var midpoint := director.get_adaptive_level()
	director.set_base_difficulty("hard")
	_check(director.get_base_difficulty() == "hard", "the base difficulty can change between runs")
	_check(
		is_equal_approx(director.get_adaptive_level(), midpoint),
		"changing the base does not reset adaptive progression by itself"
	)
	_check(
		director.get_effective_oxygen_drain_multiplier()
		> float(director.get_base_preset().get("oxygen_drain_multiplier", 0.0)),
		"effective drain still includes adaptive pressure after a base change"
	)
	director.free()


func _test_debug_snapshot() -> void:
	var director := _make_director("easy")
	_configure_long_time(director)
	director.update_vitals(0.8, 0.7)
	director.record_request_result(true)
	var snapshot := director.get_debug_snapshot()
	_check(snapshot.has("base_difficulty"), "debug snapshot includes the base difficulty")
	_check(snapshot.has("adaptive_level"), "debug snapshot includes the adaptive level")
	_check(snapshot.has("survival_time"), "debug snapshot includes survival time")
	_check(snapshot.has("phase"), "debug snapshot includes the phase")
	_check(snapshot.has("performance_score"), "debug snapshot includes recent performance")
	_check(snapshot.has("recent_success_rate"), "debug snapshot includes the recent success rate")
	_check(snapshot.has("base_multipliers"), "debug snapshot includes base multipliers")
	_check(snapshot.has("adaptive_multipliers"), "debug snapshot includes adaptive multipliers")
	_check(snapshot.has("effective_multipliers"), "debug snapshot includes effective multipliers")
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


func _test_difficulty_selection_ui() -> void:
	const UI_PATH := "res://Scene/difficulty_select.tscn"
	_check(ResourceLoader.exists(UI_PATH), "difficulty selection scene exists")
	if not ResourceLoader.exists(UI_PATH):
		return

	var screen := (load(UI_PATH) as PackedScene).instantiate()
	root.add_child(screen)
	await _wait_frames(1)

	var previous_selection: String = _game_manager.selected_difficulty
	_check(screen.has_method("select_difficulty"), "selection screen exposes a selection API")
	_check(screen.has_method("confirm_selection"), "selection screen exposes a confirmation API")
	var start_button := screen.find_child("StartButton", true, false) as Button
	_check(start_button != null, "selection screen has a start button")
	if start_button != null:
		_check(start_button.disabled, "start is disabled before a valid selection")

	var card_grid := screen.find_child("CardGrid", true, false) as GridContainer
	_check(card_grid != null and card_grid.get_child_count() == 3, "selection screen presents three cards")

	if screen.has_method("confirm_selection"):
		_check(not bool(screen.call("confirm_selection")), "confirmation fails without a selection")
	screen.call("_on_start_button_pressed")
	_check(
		_game_manager.selected_difficulty == previous_selection,
		"confirmation without a selection does not change the stored difficulty"
	)

	if screen.has_method("select_difficulty"):
		_check(bool(screen.call("select_difficulty", "hard")), "hard can be selected")
		if start_button != null:
			_check(not start_button.disabled, "start becomes available after selecting a difficulty")
		if screen.has_method("get_selected_difficulty"):
			_check(
				str(screen.call("get_selected_difficulty")) == "hard",
				"selection screen remembers the chosen difficulty"
			)
		_check(bool(screen.call("confirm_selection")), "confirmation succeeds with a selection")
		_check(
			_game_manager.selected_difficulty == "hard",
			"the chosen preset is transferred to the game manager"
		)

		screen.call("select_difficulty", "invalid")
		if start_button != null:
			_check(start_button.disabled, "an invalid selection disables start again")

	screen.queue_free()
	await _wait_frames(1)
	_game_manager.selected_difficulty = previous_selection

	const MENU_PATH := "res://Scene/main_menu.tscn"
	_check(ResourceLoader.exists(MENU_PATH), "main menu scene exists")
	if not ResourceLoader.exists(MENU_PATH):
		return
	var menu := (load(MENU_PATH) as PackedScene).instantiate()
	root.add_child(menu)
	await _wait_frames(1)
	_check(
		str(menu.get("difficulty_scene")) == UI_PATH,
		"main menu Play routes to difficulty selection"
	)
	menu.queue_free()
	await _wait_frames(1)


func _test_end_to_end_flow() -> void:
	const MENU_PATH := "res://Scene/main_menu.tscn"
	const MAIN_PATH := "res://Scene/main.tscn"
	_game_manager.set_selected_difficulty("normal")
	_game_manager.start_game()

	var error := change_scene_to_file(MENU_PATH)
	_check(error == OK, "end-to-end flow loads the main menu")
	await _wait_frames(3)
	var menu := current_scene
	_check(menu != null and menu.name == "MainMenu", "end-to-end flow starts at the main menu")
	if menu == null:
		return

	var play_button := menu.find_child("Play_Button", true, false) as TextureButton
	_check(play_button != null, "main menu has a play button")
	if play_button == null:
		return
	play_button.pressed.emit()
	await _wait_frames(3)
	var selection := current_scene
	_check(
		selection != null and selection.name == "DifficultySelect",
		"Play opens difficulty selection instead of gameplay"
	)
	if selection == null:
		return

	_check(
		selection.call("select_difficulty", "hard"),
		"end-to-end flow selects hard"
	)
	selection.call("_on_start_button_pressed")
	await _wait_frames(30)
	var main := current_scene
	_check(main != null and main.name == "MAIN", "Start Game enters gameplay")
	if main != null:
		var director: DifficultyDirector = main.get_node_or_null("DifficultyDirector")
		_check(director != null, "gameplay receives a difficulty director")
		if director != null:
			_check(
				director.get_base_difficulty() == "hard",
				"gameplay initializes with the confirmed base difficulty"
			)
			_check(
				is_equal_approx(director.get_adaptive_level(), 0.0),
				"a run started from the menu begins with fresh adaptive progression"
			)
		_check(
			_game_manager.selected_difficulty == "hard",
			"the session stores the confirmed difficulty"
		)
		main.queue_free()
		current_scene = null
		await _wait_frames(1)
