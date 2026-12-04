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
	"oxygen_drain_multiplier": 0.72,
	"oxygen_refill_multiplier": 1.30,
	"request_interval_multiplier": 1.35,
	"recovery_multiplier": 1.30,
	"eye_dryness_accumulation_multiplier": 0.75,
	"eye_dryness_recovery_multiplier": 1.25,
	"hp_damage_multiplier": 0.75,
	"emergency_frequency_multiplier": 0.75,
	"emergency_difficulty_multiplier": 0.75,
}
const NORMAL_VALUES := {
	"oxygen_drain_multiplier": 1.00,
	"oxygen_refill_multiplier": 1.00,
	"request_interval_multiplier": 1.00,
	"recovery_multiplier": 1.00,
	"eye_dryness_accumulation_multiplier": 1.00,
	"eye_dryness_recovery_multiplier": 1.00,
	"hp_damage_multiplier": 1.00,
	"emergency_frequency_multiplier": 1.00,
	"emergency_difficulty_multiplier": 1.00,
}
const HARD_VALUES := {
	"oxygen_drain_multiplier": 1.30,
	"oxygen_refill_multiplier": 0.78,
	"request_interval_multiplier": 0.75,
	"recovery_multiplier": 0.75,
	"eye_dryness_accumulation_multiplier": 1.30,
	"eye_dryness_recovery_multiplier": 0.80,
	"hp_damage_multiplier": 1.35,
	"emergency_frequency_multiplier": 1.30,
	"emergency_difficulty_multiplier": 1.25,
}
const HARD_ADAPTIVE_SCALE := 1.20
const EASY_ADAPTIVE_SCALE := 0.65

var _checks := 0
var _failures: Array[String] = []
var _game_manager: Node
var _save_manager: Node


func _initialize() -> void:
	_game_manager = root.get_node("GameManager")
	_save_manager = root.get_node("SaveManager")
	_save_manager.set_storage_root_for_testing(
		"user://difficulty_director_test_%d" % Time.get_ticks_msec()
	)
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

	print("== Difficulty director: preset adaptive escalation & non-convergence ==")
	_test_adaptive_escalation_per_preset()
	_test_non_convergence()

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

	print("== Difficulty director: gameplay consumption across presets ==")
	await _test_main_gameplay_consumption()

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
	_check(
		is_equal_approx(director.get_effective_eye_dryness_accumulation_multiplier(), 1.0),
		"normal starts with the expected eye dryness accumulation"
	)
	_check(
		is_equal_approx(director.get_effective_eye_dryness_recovery_multiplier(), 1.0),
		"normal starts with the expected eye dryness recovery"
	)
	_check(
		is_equal_approx(director.get_effective_hp_damage_multiplier(), 1.0),
		"normal starts with the expected HP damage multiplier"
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
	var adaptive_eye_acc := director.get_adaptive_eye_dryness_accumulation_multiplier()
	var adaptive_eye_rec := director.get_adaptive_eye_dryness_recovery_multiplier()
	var adaptive_hp_dmg := director.get_adaptive_hp_damage_multiplier()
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
			director.get_effective_eye_dryness_accumulation_multiplier(),
			float(expected["eye_dryness_accumulation_multiplier"]) * adaptive_eye_acc
		),
		"%s effective eye dryness accumulation is base times adaptive" % display_name
	)
	_check(
		is_equal_approx(
			director.get_effective_eye_dryness_recovery_multiplier(),
			float(expected["eye_dryness_recovery_multiplier"]) * adaptive_eye_rec
		),
		"%s effective eye dryness recovery is base times adaptive" % display_name
	)
	_check(
		is_equal_approx(
			director.get_effective_hp_damage_multiplier(),
			float(expected["hp_damage_multiplier"]) * adaptive_hp_dmg
		),
		"%s effective HP damage is base times adaptive" % display_name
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
	var hard := _make_director("hard")
	_configure_short_run(hard)
	_advance(hard, 20.0)
	var hard_max_drain := 1.0 + (hard.max_oxygen_drain_multiplier - 1.0) * HARD_ADAPTIVE_SCALE
	var hard_min_refill := 1.0 - (1.0 - hard.min_oxygen_refill_multiplier) * HARD_ADAPTIVE_SCALE
	var hard_min_interval := 1.0 - (1.0 - hard.min_request_interval_multiplier) * HARD_ADAPTIVE_SCALE
	var hard_max_eye_acc := 1.0 + (hard.max_eye_dryness_accumulation_multiplier - 1.0) * HARD_ADAPTIVE_SCALE
	_check(is_equal_approx(hard.get_adaptive_level(), 1.0), "adaptive level reaches its ceiling")
	_check(
		is_equal_approx(hard.get_adaptive_oxygen_drain_multiplier(), hard_max_drain),
		"hard adaptive drain scales above baseline maximum"
	)
	_check(
		is_equal_approx(hard.get_adaptive_oxygen_refill_multiplier(), hard_min_refill),
		"hard adaptive refill scales below baseline minimum"
	)
	_check(
		is_equal_approx(
			hard.get_effective_oxygen_drain_multiplier(),
			HARD_VALUES["oxygen_drain_multiplier"] * hard_max_drain
		),
		"hard effective drain combines hard base and maximum adaptive pressure"
	)
	_check(
		is_equal_approx(
			hard.get_effective_oxygen_refill_multiplier(),
			HARD_VALUES["oxygen_refill_multiplier"] * hard_min_refill
		),
		"hard effective refill combines hard base and maximum adaptive pressure"
	)
	_check(
		is_equal_approx(
			hard.get_effective_request_interval_multiplier(),
			HARD_VALUES["request_interval_multiplier"] * hard_min_interval
		),
		"hard effective request interval combines hard base and maximum adaptive pressure"
	)
	_check(
		is_equal_approx(
			hard.get_effective_recovery_multiplier(),
			HARD_VALUES["recovery_multiplier"] * 1.0
		),
		"hard effective recovery preserves its base at maximum pressure"
	)
	_check(
		is_equal_approx(
			hard.get_effective_eye_dryness_accumulation_multiplier(),
			HARD_VALUES["eye_dryness_accumulation_multiplier"] * hard_max_eye_acc
		),
		"hard effective eye dryness accumulation combines hard base and max adaptive pressure"
	)
	_check(
		is_equal_approx(
			hard.get_effective_hp_damage_multiplier(),
			HARD_VALUES["hp_damage_multiplier"]
		),
		"hard effective HP damage stays controlled by base difficulty"
	)
	hard.free()

	var easy := _make_director("easy")
	_configure_short_run(easy)
	_advance(easy, 20.0)
	var easy_max_drain := 1.0 + (easy.max_oxygen_drain_multiplier - 1.0) * EASY_ADAPTIVE_SCALE
	var easy_min_refill := 1.0 - (1.0 - easy.min_oxygen_refill_multiplier) * EASY_ADAPTIVE_SCALE
	var easy_min_interval := 1.0 - (1.0 - easy.min_request_interval_multiplier) * EASY_ADAPTIVE_SCALE
	var easy_min_recovery := lerpf(easy.max_recovery_multiplier, 1.0, EASY_ADAPTIVE_SCALE)
	var easy_max_eye_acc := 1.0 + (easy.max_eye_dryness_accumulation_multiplier - 1.0) * EASY_ADAPTIVE_SCALE
	_check(
		is_equal_approx(
			easy.get_effective_oxygen_drain_multiplier(),
			EASY_VALUES["oxygen_drain_multiplier"] * easy_max_drain
		),
		"easy effective drain uses gentler adaptive scaling at max pressure"
	)
	_check(
		is_equal_approx(
			easy.get_effective_oxygen_refill_multiplier(),
			EASY_VALUES["oxygen_refill_multiplier"] * easy_min_refill
		),
		"easy effective refill uses gentler adaptive scaling at max pressure"
	)
	_check(
		is_equal_approx(
			easy.get_effective_request_interval_multiplier(),
			EASY_VALUES["request_interval_multiplier"] * easy_min_interval
		),
		"easy effective request interval uses gentler adaptive scaling at max pressure"
	)
	_check(
		is_equal_approx(
			easy.get_effective_recovery_multiplier(),
			EASY_VALUES["recovery_multiplier"] * easy_min_recovery
		),
		"easy effective recovery stays forgiving at max pressure"
	)
	_check(
		is_equal_approx(
			easy.get_effective_eye_dryness_accumulation_multiplier(),
			EASY_VALUES["eye_dryness_accumulation_multiplier"] * easy_max_eye_acc
		),
		"easy effective eye dryness accumulation uses gentler adaptive scaling at max pressure"
	)
	_check(
		is_equal_approx(
			easy.get_effective_hp_damage_multiplier(),
			EASY_VALUES["hp_damage_multiplier"]
		),
		"easy effective HP damage stays controlled by base difficulty"
	)
	easy.free()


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
		"presets stay meaningfully different in oxygen drain at maximum adaptive pressure"
	)
	_check(
		easy.get_effective_oxygen_refill_multiplier()
		> normal.get_effective_oxygen_refill_multiplier()
		and normal.get_effective_oxygen_refill_multiplier()
		> hard.get_effective_oxygen_refill_multiplier(),
		"presets stay meaningfully different in oxygen refill at maximum adaptive pressure"
	)
	_check(
		easy.get_effective_request_interval_multiplier()
		> normal.get_effective_request_interval_multiplier()
		and normal.get_effective_request_interval_multiplier()
		> hard.get_effective_request_interval_multiplier(),
		"presets stay meaningfully different in request interval at maximum adaptive pressure"
	)
	_check(
		easy.get_effective_recovery_multiplier()
		> normal.get_effective_recovery_multiplier()
		and normal.get_effective_recovery_multiplier()
		> hard.get_effective_recovery_multiplier(),
		"presets stay meaningfully different in recovery at maximum adaptive pressure"
	)

	easy.free()
	normal.free()
	hard.free()


func _test_adaptive_escalation_per_preset() -> void:
	var easy := _make_director("easy")
	var normal := _make_director("normal")
	var hard := _make_director("hard")
	var directors: Array[DifficultyDirector] = [easy, normal, hard]

	# 2 consecutive successes (after 1 failure to satisfy min_results_for_adjustment) escalate Hard only.
	for director: DifficultyDirector in directors:
		_configure_long_time(director)
		director.update_vitals(1.0, 1.0)
		director.record_request_result(false)
		director.record_request_result(true)
		director.record_request_result(true)
		_advance(director, 1.05)
	_check(hard.get_adaptive_offset() > 0.0, "hard escalates after 2 consecutive successes")
	_check(normal.get_adaptive_offset() == 0.0, "normal does not escalate on 2 consecutive successes")
	_check(easy.get_adaptive_offset() == 0.0, "easy does not escalate on 2 consecutive successes")

	# Repeated streaks of good performance escalate Hard > Normal > Easy.
	for director in [easy, normal, hard]:
		director.start()
		director.set_process(false)
		_configure_long_time(director)
		director.update_vitals(1.0, 1.0)
		for _cycle in range(8):
			for _index in range(4):
				director.record_request_result(true)
			_advance(director, 1.05)
	_check(
		hard.get_adaptive_offset() > normal.get_adaptive_offset()
		and normal.get_adaptive_offset() > easy.get_adaptive_offset(),
		"sustained good performance escalates hard more than normal, and normal more than easy"
	)

	# Relief mechanics work across all three presets and grant Easy deeper relief than Hard.
	for director: DifficultyDirector in directors:
		director.start()
		director.set_process(false)
		director.early_game_duration = 60.0
		director.mid_game_duration = 90.0
		director.late_game_ramp_duration = 150.0
		director.difficulty_change_rate_per_second = 100.0
		director.adjustment_cooldown_seconds = 1.0
		_advance(director, 150.0)
		var drain_before := director.get_effective_oxygen_drain_multiplier()
		var interval_before := director.get_effective_request_interval_multiplier()
		var recovery_before := director.get_effective_recovery_multiplier()
		for _index in range(3):
			director.record_request_result(false)
		_advance(director, 1.05)
		_check(
			director.get_relief_remaining() > 0.0,
			"%s opens a relief window after repeated failures" % director.get_base_difficulty()
		)
		_check(
			director.get_effective_oxygen_drain_multiplier() < drain_before,
			"%s relief lowers oxygen drain" % director.get_base_difficulty()
		)
		_check(
			director.get_effective_request_interval_multiplier() > interval_before,
			"%s relief lengthens request interval" % director.get_base_difficulty()
		)
		_check(
			director.get_effective_recovery_multiplier() > recovery_before,
			"%s relief strengthens recovery" % director.get_base_difficulty()
		)
	_check(
		easy.get_relief_remaining() > normal.get_relief_remaining()
		and normal.get_relief_remaining() > hard.get_relief_remaining(),
		"relief window duration scales forgivingly (easy > normal > hard)"
	)
	_check(
		easy.get_effective_recovery_multiplier() > normal.get_effective_recovery_multiplier()
		and normal.get_effective_recovery_multiplier() > hard.get_effective_recovery_multiplier(),
		"even during active relief, recovery stays ordered easy > normal > hard"
	)

	easy.free()
	normal.free()
	hard.free()


func _test_non_convergence() -> void:
	# Verify early, mid, and late ordering with standard progression.
	var stages := [
		{"name": "early", "time": 10.0},
		{"name": "mid", "time": 150.0},
		{"name": "late", "time": 320.0},
	]
	for stage in stages:
		var easy := _make_director("easy")
		var normal := _make_director("normal")
		var hard := _make_director("hard")
		for director in [easy, normal, hard]:
			director.adjustment_cooldown_seconds = 999.0
			director.difficulty_change_rate_per_second = 100.0
			_advance(director, float(stage["time"]))

		_check(
			hard.get_effective_oxygen_drain_multiplier() > normal.get_effective_oxygen_drain_multiplier()
			and normal.get_effective_oxygen_drain_multiplier() > easy.get_effective_oxygen_drain_multiplier(),
			"%s phase preserves oxygen drain ordering (hard > normal > easy)" % stage["name"]
		)
		_check(
			easy.get_effective_oxygen_refill_multiplier() > normal.get_effective_oxygen_refill_multiplier()
			and normal.get_effective_oxygen_refill_multiplier() > hard.get_effective_oxygen_refill_multiplier(),
			"%s phase preserves oxygen refill ordering (easy > normal > hard)" % stage["name"]
		)
		_check(
			easy.get_effective_request_interval_multiplier() > normal.get_effective_request_interval_multiplier()
			and normal.get_effective_request_interval_multiplier() > hard.get_effective_request_interval_multiplier(),
			"%s phase preserves request frequency ordering (hard > normal > easy)" % stage["name"]
		)
		_check(
			easy.get_effective_recovery_multiplier() > normal.get_effective_recovery_multiplier()
			and normal.get_effective_recovery_multiplier() > hard.get_effective_recovery_multiplier(),
			"%s phase preserves recovery ordering (easy > normal > hard)" % stage["name"]
		)
		_check(
			hard.get_effective_eye_dryness_accumulation_multiplier()
			> normal.get_effective_eye_dryness_accumulation_multiplier()
			and normal.get_effective_eye_dryness_accumulation_multiplier()
			> easy.get_effective_eye_dryness_accumulation_multiplier(),
			"%s phase preserves eye dryness accumulation ordering (hard > normal > easy)" % stage["name"]
		)
		_check(
			easy.get_effective_eye_dryness_recovery_multiplier()
			> normal.get_effective_eye_dryness_recovery_multiplier()
			and normal.get_effective_eye_dryness_recovery_multiplier()
			> hard.get_effective_eye_dryness_recovery_multiplier(),
			"%s phase preserves eye dryness recovery ordering (easy > normal > hard)" % stage["name"]
		)
		_check(
			hard.get_effective_hp_damage_multiplier() > normal.get_effective_hp_damage_multiplier()
			and normal.get_effective_hp_damage_multiplier() > easy.get_effective_hp_damage_multiplier(),
			"%s phase preserves HP damage ordering (hard > normal > easy)" % stage["name"]
		)
		easy.free()
		normal.free()
		hard.free()

	# Adversarial check: max-escalated Easy vs struggling/relieved Hard at mid-game (150s)
	var good_easy := _make_director("easy")
	var struggling_hard := _make_director("hard")
	for director in [good_easy, struggling_hard]:
		director.adjustment_cooldown_seconds = 1.0
		director.difficulty_change_rate_per_second = 100.0
	_advance(good_easy, 150.0)
	_advance(struggling_hard, 150.0)
	good_easy.update_vitals(1.0, 1.0)
	struggling_hard.update_vitals(0.2, 0.1)
	for _cycle in range(8):
		for _i in range(4):
			good_easy.record_request_result(true)
			struggling_hard.record_request_result(false)
		_advance(good_easy, 1.05)
		_advance(struggling_hard, 1.05)
	_check(
		struggling_hard.get_effective_oxygen_drain_multiplier() > good_easy.get_effective_oxygen_drain_multiplier(),
		"mid-game relieved hard still drains faster than max-escalated easy"
	)
	_check(
		good_easy.get_effective_oxygen_refill_multiplier() > struggling_hard.get_effective_oxygen_refill_multiplier(),
		"mid-game max-escalated easy still refills faster than relieved hard"
	)
	_check(
		good_easy.get_effective_request_interval_multiplier() > struggling_hard.get_effective_request_interval_multiplier(),
		"mid-game max-escalated easy still spaces requests wider than relieved hard"
	)
	_check(
		good_easy.get_effective_recovery_multiplier() > struggling_hard.get_effective_recovery_multiplier(),
		"mid-game max-escalated easy still has stronger recovery than relieved hard"
	)
	_check(
		struggling_hard.get_effective_eye_dryness_accumulation_multiplier()
		> good_easy.get_effective_eye_dryness_accumulation_multiplier(),
		"mid-game relieved hard still dries eyes faster than max-escalated easy"
	)
	_check(
		struggling_hard.get_effective_hp_damage_multiplier()
		> good_easy.get_effective_hp_damage_multiplier(),
		"mid-game hard HP damage remains higher than max-escalated easy"
	)
	good_easy.free()
	struggling_hard.free()

	# Late max-pressure Easy vs Early start Hard
	var late_easy := _make_director("easy")
	_configure_short_run(late_easy)
	_advance(late_easy, 20.0)
	var early_hard := _make_director("hard")
	_check(
		early_hard.get_effective_oxygen_drain_multiplier() > late_easy.get_effective_oxygen_drain_multiplier(),
		"late max easy never overtakes early hard in oxygen drain"
	)
	_check(
		late_easy.get_effective_oxygen_refill_multiplier() > early_hard.get_effective_oxygen_refill_multiplier(),
		"late max easy still refills faster than early hard"
	)
	_check(
		late_easy.get_effective_request_interval_multiplier() > early_hard.get_effective_request_interval_multiplier(),
		"late max easy still spaces requests wider than early hard"
	)
	_check(
		late_easy.get_effective_recovery_multiplier() > early_hard.get_effective_recovery_multiplier(),
		"late max easy still recovers better than early hard"
	)
	_check(
		early_hard.get_effective_eye_dryness_accumulation_multiplier()
		> late_easy.get_effective_eye_dryness_accumulation_multiplier(),
		"late max easy never overtakes early hard in eye dryness accumulation"
	)
	_check(
		early_hard.get_effective_hp_damage_multiplier()
		> late_easy.get_effective_hp_damage_multiplier(),
		"early hard still deals more HP damage than late max easy"
	)
	late_easy.free()
	early_hard.free()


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

	var hard_max_drain := 1.0 + (director.max_oxygen_drain_multiplier - 1.0) * HARD_ADAPTIVE_SCALE
	var hard_min_refill := 1.0 - (1.0 - director.min_oxygen_refill_multiplier) * HARD_ADAPTIVE_SCALE
	var hard_min_interval := 1.0 - (1.0 - director.min_request_interval_multiplier) * HARD_ADAPTIVE_SCALE
	var hard_max_eye_acc := 1.0 + (director.max_eye_dryness_accumulation_multiplier - 1.0) * HARD_ADAPTIVE_SCALE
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
			<= HARD_VALUES["oxygen_drain_multiplier"] * hard_max_drain
		)
		all_in_range = all_in_range and (
			director.get_effective_oxygen_refill_multiplier()
			>= HARD_VALUES["oxygen_refill_multiplier"] * hard_min_refill
		)
		all_in_range = all_in_range and (
			director.get_effective_oxygen_refill_multiplier() <= HARD_VALUES["oxygen_refill_multiplier"] * 1.0
		)
		all_in_range = all_in_range and (
			director.get_effective_request_interval_multiplier()
			>= HARD_VALUES["request_interval_multiplier"] * hard_min_interval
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
		all_in_range = all_in_range and (
			director.get_effective_eye_dryness_accumulation_multiplier()
			>= HARD_VALUES["eye_dryness_accumulation_multiplier"] * 1.0
		)
		all_in_range = all_in_range and (
			director.get_effective_eye_dryness_accumulation_multiplier()
			<= HARD_VALUES["eye_dryness_accumulation_multiplier"] * hard_max_eye_acc
		)
		all_in_range = all_in_range and is_equal_approx(
			director.get_effective_eye_dryness_recovery_multiplier(),
			HARD_VALUES["eye_dryness_recovery_multiplier"]
		)
		all_in_range = all_in_range and is_equal_approx(
			director.get_effective_hp_damage_multiplier(),
			HARD_VALUES["hp_damage_multiplier"]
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
		is_equal_approx(
			float(director.get_base_preset().get("oxygen_drain_multiplier", -1.0)),
			EASY_VALUES["oxygen_drain_multiplier"]
		),
		"adaptive progression leaves the base drain value unchanged"
	)
	_check(
		is_equal_approx(
			float(preset_before.get("oxygen_drain_multiplier", -1.0)),
			EASY_VALUES["oxygen_drain_multiplier"]
		),
		"the base preset snapshot is not mutated"
	)
	_check(
		is_equal_approx(
			float(director.get_base_preset().get("eye_dryness_accumulation_multiplier", -1.0)),
			EASY_VALUES["eye_dryness_accumulation_multiplier"]
		)
		and is_equal_approx(
			float(director.get_base_preset().get("eye_dryness_recovery_multiplier", -1.0)),
			EASY_VALUES["eye_dryness_recovery_multiplier"]
		)
		and is_equal_approx(
			float(director.get_base_preset().get("hp_damage_multiplier", -1.0)),
			EASY_VALUES["hp_damage_multiplier"]
		),
		"adaptive progression leaves the base eye dryness and HP damage values unchanged"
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
	_check(
		director.get_effective_eye_dryness_accumulation_multiplier()
		> float(director.get_base_preset().get("eye_dryness_accumulation_multiplier", 0.0)),
		"effective eye dryness accumulation still includes adaptive pressure after a base change"
	)
	_check(
		is_equal_approx(
			director.get_effective_hp_damage_multiplier(),
			HARD_VALUES["hp_damage_multiplier"]
		),
		"effective HP damage reflects the new base difficulty after a base change"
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
	scheduler.set_recovery_multiplier(0.75)
	_check(
		is_equal_approx(scheduler.get_recovery_multiplier(), 0.75),
		"recovery multiplier allows sub-1.0 values for hard difficulty"
	)
	scheduler._last_request_failed = true
	scheduler.set_interval_multiplier(0.5)
	scheduler._on_idle_entered()
	_check(
		is_equal_approx(scheduler.get_time_until_next(), 7.5),
		"sub-1.0 recovery multiplier reduces post-failure wait on hard"
	)
	scheduler.set_recovery_multiplier(0.1)
	_check(scheduler.get_recovery_multiplier() == 0.5, "recovery multiplier has a safe lower bound")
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


func _test_main_gameplay_consumption() -> void:
	const MAIN_PATH := "res://Scene/main.tscn"
	var drain_rates := {}
	var refill_rates := {}
	var first_delays := {}
	var late_recoveries := {}
	var eye_dryness_rates := {}
	var eye_recovery_multipliers := {}
	var oxygen_damage_rates := {}
	var eye_damage_rates := {}

	for difficulty in ["easy", "normal", "hard"]:
		_game_manager.set_selected_difficulty(difficulty)
		_game_manager.start_game()
		var err := change_scene_to_file(MAIN_PATH)
		_check(err == OK, "main scene loads for %s consumption test" % difficulty)
		await _wait_frames(3)
		var main := current_scene
		if main == null:
			continue

		var director: DifficultyDirector = main.get_node("DifficultyDirector")
		var breathing: BreathingSystem = main.get_node("BreathingHUD")
		var scheduler: RequestScheduler = main.get_node("RequestScheduler")
		var typing: TypingSystem = main.get_node("TypingSystem")
		var health: HealthSystem = main.get_node("HealthSystem")
		var left_eye: EyeMechanic = main.get_node("EyeSplit/LeftEye")
		var right_eye: EyeMechanic = main.get_node("EyeSplit/RightEye")
		await _wait_frames(2)

		main.set_process(false)
		breathing.set_process(false)
		health.set_process(false)
		left_eye.set_process(false)
		right_eye.set_process(false)
		typing.set_process(false)
		director.set_process(false)
		scheduler.set_process(false)

		first_delays[difficulty] = scheduler.get_time_until_next()
		var expected_first_delay := (
			scheduler.first_request_delay_seconds * director.get_effective_request_interval_multiplier()
		)
		_check(
			float(first_delays[difficulty]) <= expected_first_delay
			and absf(float(first_delays[difficulty]) - expected_first_delay) < 0.5,
			"%s first request delay consumes interval multiplier" % difficulty
		)
		_check(
			is_equal_approx(
				scheduler.get_interval_multiplier(),
				director.get_effective_request_interval_multiplier()
			),
			"%s scheduler stores effective interval multiplier" % difficulty
		)

		breathing.oxygen = 50.0
		breathing._process(1.0)
		var actual_drain := 50.0 - breathing.oxygen
		drain_rates[difficulty] = actual_drain
		_check(
			is_equal_approx(
				actual_drain,
				breathing.drain_per_second * director.get_effective_oxygen_drain_multiplier()
			),
			"%s breathing system consumes effective oxygen drain multiplier" % difficulty
		)

		breathing.oxygen = 50.0
		breathing._on_hold_started()
		breathing._process(1.0)
		var actual_refill := breathing.oxygen - 50.0
		breathing._on_hold_ended()
		refill_rates[difficulty] = actual_refill
		_check(
			is_equal_approx(
				actual_refill,
				breathing.refill_per_second * director.get_effective_oxygen_refill_multiplier()
			),
			"%s breathing system consumes effective oxygen refill multiplier" % difficulty
		)

		left_eye.opening = 1.0
		left_eye.dryness = 0.0
		left_eye._process(1.0)
		var actual_eye_dryness := left_eye.dryness
		eye_dryness_rates[difficulty] = actual_eye_dryness
		eye_recovery_multipliers[difficulty] = left_eye.get_recovery_multiplier()
		_check(
			is_equal_approx(
				actual_eye_dryness,
				EyeMechanic.DRYNESS_RATE * director.get_effective_eye_dryness_accumulation_multiplier()
			),
			"%s eye mechanic consumes effective dryness accumulation multiplier once" % difficulty
		)
		_check(
			is_equal_approx(
				left_eye.get_dryness_multiplier(),
				director.get_effective_eye_dryness_accumulation_multiplier()
			)
			and is_equal_approx(
				right_eye.get_dryness_multiplier(),
				director.get_effective_eye_dryness_accumulation_multiplier()
			),
			"%s both eyes receive the effective dryness accumulation multiplier" % difficulty
		)
		_check(
			is_equal_approx(
				left_eye.get_recovery_multiplier(),
				director.get_effective_eye_dryness_recovery_multiplier()
			)
			and is_equal_approx(
				right_eye.get_recovery_multiplier(),
				director.get_effective_eye_dryness_recovery_multiplier()
			),
			"%s both eyes receive the effective dryness recovery multiplier" % difficulty
		)

		health.health = health.max_health
		health.set_oxygen_depleted(true)
		health.set_eye_dryness(0.0)
		health._process(1.0)
		var actual_oxygen_dmg := health.max_health - health.health
		oxygen_damage_rates[difficulty] = actual_oxygen_dmg
		_check(
			is_equal_approx(
				actual_oxygen_dmg,
				health.oxygen_depletion_damage_per_second * director.get_effective_hp_damage_multiplier()
			),
			"%s health system consumes effective HP damage multiplier for oxygen depletion once" % difficulty
		)

		health.health = health.max_health
		health.set_oxygen_depleted(false)
		health.set_eye_dryness(health.eye_critical_threshold)
		health._process(1.0)
		var actual_eye_dmg := health.max_health - health.health
		eye_damage_rates[difficulty] = actual_eye_dmg
		_check(
			is_equal_approx(
				actual_eye_dmg,
				health.eye_critical_damage_per_second * director.get_effective_hp_damage_multiplier()
			),
			"%s health system consumes effective HP damage multiplier for critical eye dryness once" % difficulty
		)

		director.early_game_duration = 0.0
		director.mid_game_duration = 0.0
		director.late_game_ramp_duration = 0.1
		director.difficulty_change_rate_per_second = 100.0
		director.start()
		director.set_process(false)
		director._process(0.2)
		late_recoveries[difficulty] = scheduler.get_recovery_multiplier()
		_check(
			is_equal_approx(
				scheduler.get_recovery_multiplier(),
				director.get_effective_recovery_multiplier()
			),
			"%s scheduler consumes late-game effective recovery multiplier" % difficulty
		)

		main.queue_free()
		current_scene = null
		_save_manager.end_run_session()
		await _wait_frames(1)

	_remove_tree(ProjectSettings.globalize_path(_save_manager.storage_root))

	_check(
		float(drain_rates["hard"]) > float(drain_rates["normal"])
		and float(drain_rates["normal"]) > float(drain_rates["easy"]),
		"in-scene oxygen drain rate follows hard > normal > easy"
	)
	_check(
		float(refill_rates["easy"]) > float(refill_rates["normal"])
		and float(refill_rates["normal"]) > float(refill_rates["hard"]),
		"in-scene oxygen refill rate follows easy > normal > hard"
	)
	_check(
		float(first_delays["easy"]) > float(first_delays["normal"])
		and float(first_delays["normal"]) > float(first_delays["hard"]),
		"in-scene request pacing follows hard > normal > easy frequency"
	)
	_check(
		float(late_recoveries["easy"]) > float(late_recoveries["normal"])
		and float(late_recoveries["normal"]) > float(late_recoveries["hard"])
		and float(late_recoveries["hard"]) < 1.0,
		"in-scene late recovery follows easy > normal > hard with hard below 1.0"
	)
	_check(
		float(eye_dryness_rates["hard"]) > float(eye_dryness_rates["normal"])
		and float(eye_dryness_rates["normal"]) > float(eye_dryness_rates["easy"]),
		"in-scene eye dryness accumulation follows hard > normal > easy"
	)
	_check(
		float(eye_recovery_multipliers["easy"]) > float(eye_recovery_multipliers["normal"])
		and float(eye_recovery_multipliers["normal"]) > float(eye_recovery_multipliers["hard"]),
		"in-scene eye recovery multiplier follows easy > normal > hard"
	)
	_check(
		float(oxygen_damage_rates["hard"]) > float(oxygen_damage_rates["normal"])
		and float(oxygen_damage_rates["normal"]) > float(oxygen_damage_rates["easy"]),
		"in-scene oxygen depletion HP damage follows hard > normal > easy"
	)
	_check(
		float(eye_damage_rates["hard"]) > float(eye_damage_rates["normal"])
		and float(eye_damage_rates["normal"]) > float(eye_damage_rates["easy"]),
		"in-scene critical eye HP damage follows hard > normal > easy"
	)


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
	const DIFFICULTY_PATH := "res://Scene/difficulty_select.tscn"
	_check(ResourceLoader.exists(MENU_PATH), "main menu scene exists")
	if not ResourceLoader.exists(MENU_PATH):
		return
	var menu := (load(MENU_PATH) as PackedScene).instantiate()
	root.add_child(menu)
	await _wait_frames(1)
	_check(
		str(menu.get("difficulty_select_scene")) == DIFFICULTY_PATH,
		"main menu New Game routes to difficulty selection"
	)
	_check(menu.find_child("New_Game_Button", true, false) != null, "main menu has a New Game button")
	_check(menu.find_child("Continue_Button", true, false) != null, "main menu has a Continue button")
	_check(menu.find_child("Option_Button", true, false) != null, "main menu has an Options button")
	_check(menu.find_child("Quit_Button", true, false) != null, "main menu has a Quit button")
	_check(menu.find_child("Load_Button", true, false) == null, "main menu no longer has a Load button")
	_check(menu.find_child("Play_Button", true, false) == null, "main menu no longer has a Play button")
	menu.queue_free()
	await _wait_frames(1)


func _test_end_to_end_flow() -> void:
	const MENU_PATH := "res://Scene/main_menu.tscn"
	_game_manager.set_selected_difficulty("normal")
	_game_manager.start_game()

	var error := change_scene_to_file(MENU_PATH)
	_check(error == OK, "end-to-end flow loads the main menu")
	await _wait_frames(3)
	var menu := current_scene
	_check(menu != null and menu.name == "MainMenu", "end-to-end flow starts at the main menu")
	if menu == null:
		return

	var continue_button := menu.find_child("Continue_Button", true, false) as TextureButton
	_check(continue_button != null and continue_button.disabled, "Continue is disabled before any save exists")
	var new_game_button := menu.find_child("New_Game_Button", true, false) as TextureButton
	_check(new_game_button != null, "main menu has a New Game button")
	if new_game_button == null:
		return
	new_game_button.pressed.emit()
	await _wait_frames(3)
	var selection := current_scene
	_check(
		selection != null and selection.name == "DifficultySelect",
		"New Game without an existing save opens difficulty selection directly"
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
		var campaign_summary: Dictionary = _save_manager.get_campaign_summary()
		_check(str(campaign_summary["status"]) == "occupied", "New Game creates the campaign save")
		_check(str(campaign_summary["difficulty_name"]) == "HARD", "the campaign save keeps the chosen difficulty")
		_check(bool(campaign_summary["has_active_run"]), "the new campaign save contains an active run")
		main.queue_free()
		current_scene = null
		_save_manager.end_run_session()
		await _wait_frames(1)

	_remove_tree(ProjectSettings.globalize_path(_save_manager.storage_root))


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := path.path_join(entry)
			if dir.current_is_dir():
				_remove_tree(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)
