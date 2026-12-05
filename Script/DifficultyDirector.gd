class_name DifficultyDirector
extends Node

signal difficulty_changed(score: float, phase: int)
signal phase_changed(phase: int)

enum Phase { EARLY, MID, LATE }

const DEFAULT_BASE_DIFFICULTY := "normal"
const BASE_DIFFICULTY_ORDER := ["easy", "normal", "hard"]
const BASE_PRESETS := {
	"easy": {
		"id": "easy",
		"name": "EASY",
		"description": "Take your time. Learn to survive.",
		"conditions": [
			"Oxygen lasts longer.",
			"Requests arrive less frequently.",
			"Recovery is more forgiving.",
		],
		"oxygen_drain_multiplier": 0.72,
		"oxygen_refill_multiplier": 1.30,
		"request_interval_multiplier": 1.35,
		"recovery_multiplier": 1.30,
		"eye_dryness_accumulation_multiplier": 0.75,
		"eye_dryness_recovery_multiplier": 1.25,
		"hp_damage_multiplier": 0.75,
		"emergency_frequency_multiplier": 0.75,
		"emergency_difficulty_multiplier": 0.75,
		"adaptive_scale": 0.65,
		"adaptive_increase_step_scale": 0.60,
		"adaptive_decrease_step_scale": 1.25,
		"adaptive_positive_offset_scale": 0.55,
		"adaptive_negative_offset_scale": 1.25,
		"consecutive_successes_offset": 1,
		"relief_duration_scale": 1.25,
	},
	"normal": {
		"id": "normal",
		"name": "NORMAL",
		"description": "Stay focused. Every second matters.",
		"conditions": [
			"Balanced oxygen management.",
			"Standard request frequency.",
			"Balanced recovery.",
		],
		"oxygen_drain_multiplier": 1.00,
		"oxygen_refill_multiplier": 1.00,
		"request_interval_multiplier": 1.00,
		"recovery_multiplier": 1.00,
		"eye_dryness_accumulation_multiplier": 1.00,
		"eye_dryness_recovery_multiplier": 1.00,
		"hp_damage_multiplier": 1.00,
		"emergency_frequency_multiplier": 1.00,
		"emergency_difficulty_multiplier": 1.00,
		"adaptive_scale": 1.00,
		"adaptive_increase_step_scale": 1.00,
		"adaptive_decrease_step_scale": 1.00,
		"adaptive_positive_offset_scale": 1.00,
		"adaptive_negative_offset_scale": 1.00,
		"consecutive_successes_offset": 0,
		"relief_duration_scale": 1.00,
	},
	"hard": {
		"id": "hard",
		"name": "HARD",
		"description": "No room for mistakes. Stay awake.",
		"conditions": [
			"Oxygen drains faster.",
			"Requests arrive more frequently.",
			"Recovery is less forgiving.",
		],
		"oxygen_drain_multiplier": 1.30,
		"oxygen_refill_multiplier": 0.78,
		"request_interval_multiplier": 0.75,
		"recovery_multiplier": 0.75,
		"eye_dryness_accumulation_multiplier": 1.30,
		"eye_dryness_recovery_multiplier": 0.80,
		"hp_damage_multiplier": 1.35,
		"emergency_frequency_multiplier": 1.30,
		"emergency_difficulty_multiplier": 1.25,
		"adaptive_scale": 1.20,
		"adaptive_increase_step_scale": 1.35,
		"adaptive_decrease_step_scale": 0.75,
		"adaptive_positive_offset_scale": 1.35,
		"adaptive_negative_offset_scale": 0.65,
		"consecutive_successes_offset": -1,
		"relief_duration_scale": 0.85,
	},
}

@export_group("Survival Time")
## Time spent in the early phase before pressure starts to climb.
@export var early_game_duration: float = 60.0
## Additional time spent in the mid phase before the late phase begins.
@export var mid_game_duration: float = 90.0
## Time the late phase takes to reach maximum difficulty.
@export var late_game_ramp_duration: float = 150.0
@export_range(0.0, 1.0, 0.01) var min_difficulty: float = 0.0
@export_range(0.0, 1.0, 0.01) var max_difficulty: float = 1.0

@export_group("Adaptive Performance")
## Number of recent food requests used to judge performance.
@export var performance_window_size: int = 8
## Request outcomes needed before performance can move difficulty.
@export var min_results_for_adjustment: int = 3
## Consecutive wins required before difficulty is allowed to rise.
@export var min_consecutive_successes_for_increase: int = 3
## Consecutive failures that trigger a relief window.
@export var failures_for_relief: int = 2
## Seconds between difficulty evaluations.
@export var adjustment_cooldown_seconds: float = 6.0
@export_range(0.0, 1.0, 0.01) var adaptive_increase_step: float = 0.04
@export_range(0.0, 1.0, 0.01) var adaptive_decrease_step: float = 0.06
@export_range(0.0, 1.0, 0.01) var max_adaptive_offset: float = 0.18
@export_range(0.0, 1.0, 0.01) var good_performance_threshold: float = 0.70
@export_range(0.0, 1.0, 0.01) var struggling_performance_threshold: float = 0.45
@export var difficulty_change_rate_per_second: float = 0.04

@export_group("Fairness")
@export_range(0.0, 1.0, 0.01) var critical_hp_threshold: float = 0.30
@export_range(0.0, 1.0, 0.01) var oxygen_depleted_threshold: float = 0.01
@export_range(0.01, 1.0, 0.01) var oxygen_safe_ratio: float = 0.50
@export var critical_event_window_seconds: float = 30.0
@export var relief_duration_seconds: float = 12.0

@export_group("Scaling Limits")
@export var max_oxygen_drain_multiplier: float = 1.35
@export var min_oxygen_refill_multiplier: float = 0.80
@export var min_request_interval_multiplier: float = 0.65
@export var max_recovery_multiplier: float = 1.40
@export var relief_recovery_bonus: float = 0.15
@export var max_eye_dryness_accumulation_multiplier: float = 1.20
@export var max_emergency_frequency_multiplier: float = 1.50
@export var max_emergency_difficulty_multiplier: float = 1.60

@export_group("Debug")
@export var debug_logging: bool = false

var _game_manager: Node
var _base_difficulty: String = DEFAULT_BASE_DIFFICULTY
var _active := false
var _challenge_active := false
var _phase: Phase = Phase.EARLY
var _difficulty := 0.0
var _survival_time := 0.0
var _adaptive_offset := 0.0
var _relief_timer := 0.0
var _evaluation_timer := 0.0
var _adjustment_count := 0

var _results: Array[bool] = []
var _results_since_adjustment := 0
var _consecutive_successes := 0
var _consecutive_failures := 0
var _total_successes := 0
var _total_failures := 0

var _hp_ratio := 1.0
var _oxygen_ratio := 1.0
var _hp_critical := false
var _oxygen_depleted := false
var _critical_events: Array[float] = []


static func is_valid_base_difficulty(difficulty: String) -> bool:
	return BASE_PRESETS.has(difficulty)


static func get_preset(difficulty: String) -> Dictionary:
	return BASE_PRESETS.get(difficulty, {})


static func get_base_difficulty_order() -> Array:
	return BASE_DIFFICULTY_ORDER.duplicate()


func _ready() -> void:
	_game_manager = get_node_or_null("/root/GameManager")
	add_to_group("difficulty_director")
	_validate_config()
	set_process(false)
	reset()


func set_base_difficulty(difficulty: String) -> bool:
	var candidate := difficulty.to_lower()
	if not BASE_PRESETS.has(candidate):
		push_warning("DifficultyDirector: unknown base difficulty '%s'." % difficulty)
		return false
	if _base_difficulty == candidate:
		return true

	_base_difficulty = candidate
	_adaptive_offset = clampf(
		_adaptive_offset,
		-_max_negative_adaptive_offset(),
		_max_positive_adaptive_offset()
	)
	difficulty_changed.emit(_difficulty, _phase)
	return true


func get_base_difficulty() -> String:
	return _base_difficulty


func get_base_difficulty_name() -> String:
	return str(get_base_preset().get("name", _base_difficulty.to_upper()))


func get_base_preset() -> Dictionary:
	return BASE_PRESETS.get(_base_difficulty, {})


func start() -> void:
	_validate_config()
	reset()
	_active = true
	_challenge_active = false
	set_process(true)


func stop() -> void:
	_active = false
	set_process(false)


func reset() -> void:
	_survival_time = 0.0
	_adaptive_offset = 0.0
	_relief_timer = 0.0
	_evaluation_timer = 0.0
	_adjustment_count = 0
	_results.clear()
	_results_since_adjustment = 0
	_consecutive_successes = 0
	_consecutive_failures = 0
	_total_successes = 0
	_total_failures = 0
	_critical_events.clear()
	_hp_ratio = 1.0
	_oxygen_ratio = 1.0
	_hp_critical = false
	_oxygen_depleted = false
	_challenge_active = false
	_phase = Phase.EARLY
	_difficulty = min_difficulty
	difficulty_changed.emit(_difficulty, _phase)


func is_active() -> bool:
	return _active


func set_challenge_active(value: bool) -> void:
	_challenge_active = value


func get_survival_time() -> float:
	return _survival_time


## Adaptive progress from 0.0 to 1.0, independent of the selected base preset.
func get_adaptive_level() -> float:
	return _difficulty_ratio()


func get_adaptive_difficulty_score() -> float:
	return _difficulty


## Backwards-compatible alias for get_adaptive_difficulty_score().
func get_difficulty_score() -> float:
	return _difficulty


func get_phase() -> int:
	return _phase


func get_phase_name() -> String:
	match _phase:
		Phase.MID:
			return "mid"
		Phase.LATE:
			return "late"
		_:
			return "early"


func get_adaptive_offset() -> float:
	return _adaptive_offset


func get_relief_remaining() -> float:
	return _relief_timer


func get_adjustment_count() -> int:
	return _adjustment_count


func get_recent_success_rate() -> float:
	if _results.is_empty():
		return -1.0
	var victories := 0
	for success in _results:
		if success:
			victories += 1
	return float(victories) / float(_results.size())


func get_performance_score() -> float:
	return _calculate_performance_score()


func get_adaptive_oxygen_drain_multiplier() -> float:
	var max_drain := 1.0 + (max_oxygen_drain_multiplier - 1.0) * _adaptive_scale()
	return lerpf(1.0, max_drain, _difficulty_ratio())


func get_adaptive_oxygen_refill_multiplier() -> float:
	var min_refill := clampf(1.0 - (1.0 - min_oxygen_refill_multiplier) * _adaptive_scale(), 0.25, 1.0)
	return lerpf(1.0, min_refill, _difficulty_ratio())


func get_adaptive_request_interval_multiplier() -> float:
	var min_interval := clampf(
		1.0 - (1.0 - min_request_interval_multiplier) * _adaptive_scale(),
		0.25,
		1.0
	)
	var multiplier := lerpf(1.0, min_interval, _difficulty_ratio())
	if _relief_timer > 0.0:
		multiplier += relief_recovery_bonus
	return clampf(multiplier, min_interval, 1.0)


func get_adaptive_recovery_multiplier() -> float:
	var recovery_progress := minf(_difficulty_ratio() * _adaptive_scale(), 1.0)
	var multiplier := lerpf(max_recovery_multiplier, 1.0, recovery_progress)
	if _relief_timer > 0.0:
		multiplier += relief_recovery_bonus
	return clampf(multiplier, 1.0, max_recovery_multiplier)


func get_adaptive_eye_dryness_accumulation_multiplier() -> float:
	var max_acc := 1.0 + (max_eye_dryness_accumulation_multiplier - 1.0) * _adaptive_scale()
	return lerpf(1.0, max_acc, _difficulty_ratio())


func get_adaptive_eye_dryness_recovery_multiplier() -> float:
	return 1.0


func get_adaptive_hp_damage_multiplier() -> float:
	return 1.0


func get_adaptive_emergency_frequency_multiplier() -> float:
	var max_freq := 1.0 + (max_emergency_frequency_multiplier - 1.0) * _adaptive_scale()
	return lerpf(1.0, max_freq, _difficulty_ratio())


func get_adaptive_emergency_difficulty_multiplier() -> float:
	var max_diff := 1.0 + (max_emergency_difficulty_multiplier - 1.0) * _adaptive_scale()
	return lerpf(1.0, max_diff, _difficulty_ratio())


func get_effective_oxygen_drain_multiplier() -> float:
	return _base_multiplier("oxygen_drain_multiplier") * get_adaptive_oxygen_drain_multiplier()


func get_effective_oxygen_refill_multiplier() -> float:
	return _base_multiplier("oxygen_refill_multiplier") * get_adaptive_oxygen_refill_multiplier()


func get_effective_request_interval_multiplier() -> float:
	return _base_multiplier("request_interval_multiplier") * get_adaptive_request_interval_multiplier()


func get_effective_recovery_multiplier() -> float:
	return _base_multiplier("recovery_multiplier") * get_adaptive_recovery_multiplier()


func get_effective_eye_dryness_accumulation_multiplier() -> float:
	return (
		_base_multiplier("eye_dryness_accumulation_multiplier")
		* get_adaptive_eye_dryness_accumulation_multiplier()
	)


func get_effective_eye_dryness_recovery_multiplier() -> float:
	return (
		_base_multiplier("eye_dryness_recovery_multiplier")
		* get_adaptive_eye_dryness_recovery_multiplier()
	)


func get_effective_hp_damage_multiplier() -> float:
	return _base_multiplier("hp_damage_multiplier") * get_adaptive_hp_damage_multiplier()


func get_effective_emergency_frequency_multiplier() -> float:
	return _base_multiplier("emergency_frequency_multiplier") * get_adaptive_emergency_frequency_multiplier()


func get_effective_emergency_difficulty_multiplier() -> float:
	return _base_multiplier("emergency_difficulty_multiplier") * get_adaptive_emergency_difficulty_multiplier()


## Reserved for the future Emergency Event System.
func get_emergency_scaling() -> Dictionary:
	return {
		"frequency_multiplier": get_effective_emergency_frequency_multiplier(),
		"difficulty_multiplier": get_effective_emergency_difficulty_multiplier(),
		"difficulty_score": get_adaptive_level(),
	}


func get_debug_snapshot() -> Dictionary:
	return {
		"base_difficulty": _base_difficulty,
		"base_difficulty_name": get_base_difficulty_name(),
		"adaptive_level": get_adaptive_level(),
		"adaptive_difficulty_score": _difficulty,
		"survival_time": _survival_time,
		"difficulty_score": _difficulty,
		"phase": get_phase_name(),
		"performance_score": get_performance_score(),
		"recent_success_rate": get_recent_success_rate(),
		"recent_results": _results.duplicate(),
		"results_since_adjustment": _results_since_adjustment,
		"total_successes": _total_successes,
		"total_failures": _total_failures,
		"challenge_active": _challenge_active,
		"adaptive_offset": _adaptive_offset,
		"relief_remaining": _relief_timer,
		"adjustment_count": _adjustment_count,
		"base_multipliers": _get_base_multipliers(),
		"adaptive_multipliers": {
			"oxygen_drain": get_adaptive_oxygen_drain_multiplier(),
			"oxygen_refill": get_adaptive_oxygen_refill_multiplier(),
			"request_interval": get_adaptive_request_interval_multiplier(),
			"recovery": get_adaptive_recovery_multiplier(),
			"eye_dryness_accumulation": get_adaptive_eye_dryness_accumulation_multiplier(),
			"eye_dryness_recovery": get_adaptive_eye_dryness_recovery_multiplier(),
			"hp_damage": get_adaptive_hp_damage_multiplier(),
			"emergency_frequency": get_adaptive_emergency_frequency_multiplier(),
			"emergency_difficulty": get_adaptive_emergency_difficulty_multiplier(),
		},
		"effective_multipliers": {
			"oxygen_drain": get_effective_oxygen_drain_multiplier(),
			"oxygen_refill": get_effective_oxygen_refill_multiplier(),
			"request_interval": get_effective_request_interval_multiplier(),
			"recovery": get_effective_recovery_multiplier(),
			"eye_dryness_accumulation": get_effective_eye_dryness_accumulation_multiplier(),
			"eye_dryness_recovery": get_effective_eye_dryness_recovery_multiplier(),
			"hp_damage": get_effective_hp_damage_multiplier(),
			"emergency_frequency": get_effective_emergency_frequency_multiplier(),
			"emergency_difficulty": get_effective_emergency_difficulty_multiplier(),
		},
	}


func get_save_state() -> Dictionary:
	return {
		"difficulty": _difficulty,
		"survival_time": _survival_time,
		"adaptive_offset": _adaptive_offset,
		"relief_timer": _relief_timer,
		"evaluation_timer": _evaluation_timer,
		"adjustment_count": _adjustment_count,
		"phase": int(_phase),
		"challenge_active": _challenge_active,
		"results": _results.duplicate(),
		"results_since_adjustment": _results_since_adjustment,
		"consecutive_successes": _consecutive_successes,
		"consecutive_failures": _consecutive_failures,
		"total_successes": _total_successes,
		"total_failures": _total_failures,
		"hp_ratio": _hp_ratio,
		"oxygen_ratio": _oxygen_ratio,
		"hp_critical": _hp_critical,
		"oxygen_depleted": _oxygen_depleted,
		"critical_events": _critical_events.duplicate(),
	}


func restore_save_state(state: Dictionary) -> void:
	if state.is_empty():
		return

	_difficulty = clampf(
		float(state.get("difficulty", min_difficulty)), min_difficulty, max_difficulty
	)
	_survival_time = maxf(float(state.get("survival_time", 0.0)), 0.0)
	_adaptive_offset = clampf(
		float(state.get("adaptive_offset", 0.0)),
		-_max_negative_adaptive_offset(),
		_max_positive_adaptive_offset()
	)
	_relief_timer = maxf(float(state.get("relief_timer", 0.0)), 0.0)
	_evaluation_timer = maxf(float(state.get("evaluation_timer", 0.0)), 0.0)
	_adjustment_count = maxi(int(state.get("adjustment_count", 0)), 0)
	_challenge_active = bool(state.get("challenge_active", false))

	match int(state.get("phase", 0)):
		1:
			_phase = Phase.MID
		2:
			_phase = Phase.LATE
		_:
			_phase = Phase.EARLY

	_results.clear()
	for value in state.get("results", []):
		if _results.size() >= performance_window_size:
			break
		_results.append(bool(value))
	_results_since_adjustment = maxi(int(state.get("results_since_adjustment", 0)), 0)
	_consecutive_successes = maxi(int(state.get("consecutive_successes", 0)), 0)
	_consecutive_failures = maxi(int(state.get("consecutive_failures", 0)), 0)
	_total_successes = maxi(int(state.get("total_successes", 0)), 0)
	_total_failures = maxi(int(state.get("total_failures", 0)), 0)

	_hp_ratio = clampf(float(state.get("hp_ratio", 1.0)), 0.0, 1.0)
	_oxygen_ratio = clampf(float(state.get("oxygen_ratio", 1.0)), 0.0, 1.0)
	_hp_critical = bool(state.get("hp_critical", false))
	_oxygen_depleted = bool(state.get("oxygen_depleted", false))

	_critical_events.clear()
	for value in state.get("critical_events", []):
		_critical_events.append(maxf(float(value), 0.0))


func _base_multiplier(key: String) -> float:
	return float(get_base_preset().get(key, 1.0))


func _adaptive_scale() -> float:
	return maxf(float(get_base_preset().get("adaptive_scale", 1.0)), 0.0)


func _max_positive_adaptive_offset() -> float:
	return clampf(
		max_adaptive_offset * maxf(float(get_base_preset().get("adaptive_positive_offset_scale", 1.0)), 0.0),
		0.0,
		1.0
	)


func _max_negative_adaptive_offset() -> float:
	return clampf(
		max_adaptive_offset * maxf(float(get_base_preset().get("adaptive_negative_offset_scale", 1.0)), 0.0),
		0.0,
		1.0
	)


func _effective_increase_step() -> float:
	return adaptive_increase_step * maxf(
		float(get_base_preset().get("adaptive_increase_step_scale", 1.0)),
		0.0
	)


func _effective_decrease_step() -> float:
	return adaptive_decrease_step * maxf(
		float(get_base_preset().get("adaptive_decrease_step_scale", 1.0)),
		0.0
	)


func _effective_consecutive_successes_for_increase() -> int:
	var offset := int(get_base_preset().get("consecutive_successes_offset", 0))
	return maxi(min_consecutive_successes_for_increase + offset, 1)


func _effective_relief_duration() -> float:
	return relief_duration_seconds * maxf(
		float(get_base_preset().get("relief_duration_scale", 1.0)),
		0.0
	)


func _get_base_multipliers() -> Dictionary:
	return {
		"oxygen_drain": _base_multiplier("oxygen_drain_multiplier"),
		"oxygen_refill": _base_multiplier("oxygen_refill_multiplier"),
		"request_interval": _base_multiplier("request_interval_multiplier"),
		"recovery": _base_multiplier("recovery_multiplier"),
		"eye_dryness_accumulation": _base_multiplier("eye_dryness_accumulation_multiplier"),
		"eye_dryness_recovery": _base_multiplier("eye_dryness_recovery_multiplier"),
		"hp_damage": _base_multiplier("hp_damage_multiplier"),
		"emergency_frequency": _base_multiplier("emergency_frequency_multiplier"),
		"emergency_difficulty": _base_multiplier("emergency_difficulty_multiplier"),
	}


func update_vitals(hp_ratio: float, oxygen_ratio: float) -> void:
	_hp_ratio = clampf(hp_ratio, 0.0, 1.0)
	_oxygen_ratio = clampf(oxygen_ratio, 0.0, 1.0)

	var hp_is_critical := _hp_ratio <= critical_hp_threshold
	if hp_is_critical and not _hp_critical:
		_record_critical_event()
	_hp_critical = hp_is_critical

	var oxygen_is_depleted := _oxygen_ratio <= oxygen_depleted_threshold
	if oxygen_is_depleted and not _oxygen_depleted:
		_record_critical_event()
	_oxygen_depleted = oxygen_is_depleted


func record_dialogue_result(success: bool) -> void:
	record_request_result(success)


func record_request_result(success: bool) -> void:
	if not _active:
		return

	_results.append(success)
	_results_since_adjustment += 1
	while _results.size() > performance_window_size:
		_results.pop_front()

	if success:
		_total_successes += 1
		_consecutive_successes += 1
		_consecutive_failures = 0
	else:
		_total_failures += 1
		_consecutive_failures += 1
		_consecutive_successes = 0


func _process(delta: float) -> void:
	if not _active or get_tree().paused or not _is_game_playing():
		return

	var step := maxf(delta, 0.0)
	_survival_time += step
	_update_phase()

	if _relief_timer > 0.0:
		_relief_timer = maxf(_relief_timer - step, 0.0)

	_evaluation_timer += step
	if _evaluation_timer >= adjustment_cooldown_seconds:
		_evaluation_timer -= adjustment_cooldown_seconds
		_evaluate_performance()

	_recalculate_difficulty(step)


func _update_phase() -> void:
	var next_phase: Phase
	if _survival_time < early_game_duration:
		next_phase = Phase.EARLY
	elif _survival_time < early_game_duration + mid_game_duration:
		next_phase = Phase.MID
	else:
		next_phase = Phase.LATE

	if next_phase == _phase:
		return
	_phase = next_phase
	phase_changed.emit(_phase)


func _evaluate_performance() -> void:
	var performance := _calculate_performance_score()
	var critical_events := _get_critical_event_count()
	var hp_critical := _hp_ratio <= critical_hp_threshold
	var oxygen_depleted := _oxygen_ratio <= oxygen_depleted_threshold
	var enough_history := _results.size() >= min_results_for_adjustment
	var has_new_results := _results_since_adjustment > 0

	var relief_duration := _effective_relief_duration()
	var should_relieve := false
	if hp_critical or oxygen_depleted:
		should_relieve = has_new_results or _relief_timer <= 0.0
		if not should_relieve:
			_relief_timer = maxf(_relief_timer, relief_duration)
	elif enough_history and has_new_results:
		should_relieve = _consecutive_failures >= failures_for_relief
		should_relieve = should_relieve or performance < struggling_performance_threshold

	if should_relieve:
		_adjust_adaptive_offset(-_effective_decrease_step())
		_relief_timer = maxf(_relief_timer, relief_duration)
	elif (
		enough_history
		and has_new_results
		and not _challenge_active
		and _consecutive_successes >= _effective_consecutive_successes_for_increase()
		and performance >= good_performance_threshold
		and critical_events == 0
	):
		_adjust_adaptive_offset(_effective_increase_step())

	if debug_logging:
		_print_debug()


func _adjust_adaptive_offset(amount: float) -> void:
	var previous := _adaptive_offset
	_adaptive_offset = clampf(
		_adaptive_offset + amount,
		-_max_negative_adaptive_offset(),
		_max_positive_adaptive_offset()
	)
	_results_since_adjustment = 0
	if not is_equal_approx(previous, _adaptive_offset):
		_adjustment_count += 1


func _calculate_performance_score() -> float:
	var success_rate := get_recent_success_rate()
	if success_rate < 0.0:
		success_rate = 0.5

	var hp_score := clampf(
		(_hp_ratio - critical_hp_threshold) / maxf(1.0 - critical_hp_threshold, 0.001),
		0.0,
		1.0
	)
	var oxygen_score := clampf(_oxygen_ratio / maxf(oxygen_safe_ratio, 0.001), 0.0, 1.0)
	var critical_penalty := minf(float(_get_critical_event_count()) * 0.15, 0.45)
	return clampf(
		0.60 * success_rate + 0.25 * hp_score + 0.15 * oxygen_score - critical_penalty,
		0.0,
		1.0
	)


func _record_critical_event() -> void:
	_critical_events.append(_survival_time)


func _get_critical_event_count() -> int:
	var cutoff := _survival_time - critical_event_window_seconds
	while not _critical_events.is_empty() and _critical_events[0] < cutoff:
		_critical_events.pop_front()
	return _critical_events.size()


func _recalculate_difficulty(step: float) -> void:
	var previous := _difficulty
	var total_duration := early_game_duration + mid_game_duration + late_game_ramp_duration
	var time_difficulty := min_difficulty
	if total_duration > 0.0:
		var progress := clampf(_survival_time / total_duration, 0.0, 1.0)
		time_difficulty = lerpf(min_difficulty, max_difficulty, smoothstep(0.0, 1.0, progress))

	var target := clampf(
		time_difficulty + _adaptive_offset * (max_difficulty - min_difficulty),
		min_difficulty,
		max_difficulty
	)
	if _relief_timer > 0.0:
		target = minf(target, _difficulty)

	if difficulty_change_rate_per_second <= 0.0:
		_difficulty = target
	else:
		_difficulty = move_toward(
			_difficulty,
			target,
			difficulty_change_rate_per_second * step
		)
	_difficulty = clampf(_difficulty, min_difficulty, max_difficulty)

	if not is_equal_approx(previous, _difficulty):
		difficulty_changed.emit(_difficulty, _phase)


func _difficulty_ratio() -> float:
	var span := max_difficulty - min_difficulty
	if span <= 0.0:
		return 0.0
	return clampf((_difficulty - min_difficulty) / span, 0.0, 1.0)


func _is_game_playing() -> bool:
	if _game_manager == null:
		return true
	return _game_manager.is_playing()


func _validate_config() -> void:
	if not BASE_PRESETS.has(_base_difficulty):
		_base_difficulty = DEFAULT_BASE_DIFFICULTY
	min_difficulty = clampf(min_difficulty, 0.0, 1.0)
	max_difficulty = clampf(max_difficulty, min_difficulty, 1.0)
	early_game_duration = maxf(early_game_duration, 0.0)
	mid_game_duration = maxf(mid_game_duration, 0.0)
	late_game_ramp_duration = maxf(late_game_ramp_duration, 0.0)
	if early_game_duration + mid_game_duration + late_game_ramp_duration <= 0.0:
		late_game_ramp_duration = 1.0

	performance_window_size = maxi(performance_window_size, 1)
	min_results_for_adjustment = maxi(min_results_for_adjustment, 1)
	min_consecutive_successes_for_increase = maxi(
		min_consecutive_successes_for_increase,
		1
	)
	failures_for_relief = maxi(failures_for_relief, 1)
	adjustment_cooldown_seconds = maxf(adjustment_cooldown_seconds, 0.01)
	adaptive_increase_step = maxf(adaptive_increase_step, 0.0)
	adaptive_decrease_step = maxf(adaptive_decrease_step, 0.0)
	max_adaptive_offset = clampf(max_adaptive_offset, 0.0, 1.0)
	good_performance_threshold = clampf(good_performance_threshold, 0.0, 1.0)
	struggling_performance_threshold = clampf(
		struggling_performance_threshold,
		0.0,
		good_performance_threshold
	)
	difficulty_change_rate_per_second = maxf(difficulty_change_rate_per_second, 0.0)

	critical_hp_threshold = clampf(critical_hp_threshold, 0.0, 1.0)
	oxygen_depleted_threshold = clampf(oxygen_depleted_threshold, 0.0, 1.0)
	oxygen_safe_ratio = clampf(oxygen_safe_ratio, 0.01, 1.0)
	critical_event_window_seconds = maxf(critical_event_window_seconds, 0.0)
	relief_duration_seconds = maxf(relief_duration_seconds, 0.0)

	max_oxygen_drain_multiplier = maxf(max_oxygen_drain_multiplier, 1.0)
	min_oxygen_refill_multiplier = clampf(min_oxygen_refill_multiplier, 0.1, 1.0)
	min_request_interval_multiplier = clampf(min_request_interval_multiplier, 0.25, 1.0)
	max_recovery_multiplier = maxf(max_recovery_multiplier, 1.0)
	relief_recovery_bonus = maxf(relief_recovery_bonus, 0.0)
	max_eye_dryness_accumulation_multiplier = maxf(max_eye_dryness_accumulation_multiplier, 1.0)
	max_emergency_frequency_multiplier = maxf(max_emergency_frequency_multiplier, 1.0)
	max_emergency_difficulty_multiplier = maxf(max_emergency_difficulty_multiplier, 1.0)


func _print_debug() -> void:
	var snapshot := get_debug_snapshot()
	print(
		"[DifficultyDirector] base=%s t=%.1fs adaptive=%.2f phase=%s performance=%.2f "
		+ "success=%.2f offset=%.2f relief=%.1fs drain=%.2fx refill=%.2fx interval=%.2fx"
		% [
			snapshot["base_difficulty"],
			snapshot["survival_time"],
			snapshot["adaptive_level"],
			snapshot["phase"],
			snapshot["performance_score"],
			snapshot["recent_success_rate"],
			snapshot["adaptive_offset"],
			snapshot["relief_remaining"],
			snapshot["effective_multipliers"]["oxygen_drain"],
			snapshot["effective_multipliers"]["oxygen_refill"],
			snapshot["effective_multipliers"]["request_interval"],
		]
	)
