extends Node

## Owns all persisted campaign and profile data in a single-campaign autosave layout.
## Gameplay nodes serialise their state into Script/main.gd, which hands a snapshot to save_run().

const CURRENT_SAVE_VERSION := 2
const CURRENT_PROFILE_VERSION := 1
const DEFAULT_STORAGE_ROOT := "user://project_awake"
const PROFILE_FILE_NAME := "profile.json"
const CAMPAIGN_FILE_NAME := "campaign_save.json"

const RUN_ACTIVE := "active"
const RUN_GAME_OVER := "game_over"
const RUN_COMPLETED := "completed"

const STATUS_EMPTY := "empty"
const STATUS_OCCUPIED := "occupied"
const STATUS_INVALID := "invalid"
const STATUS_RECOVERED := "recovered"

var storage_root: String = DEFAULT_STORAGE_ROOT
var last_error: String = ""
var save_count: int = 0

var _profile: Dictionary = {}
var _active_campaign_data: Dictionary = {}
var _start_context: Dictionary = {}
var _run_session_active := false
var _game_manager: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_game_manager = get_node_or_null("/root/GameManager")
	_ensure_storage_root()
	_load_profile()
	# Only gameplay scenes with autosave_now() opt into saving on window close.
	get_tree().auto_accept_quit = false


func _process(delta: float) -> void:
	if not _run_session_active or _active_campaign_data.is_empty():
		return
	if get_tree().paused:
		return
	if _game_manager != null and not _game_manager.is_playing():
		return
	_profile["total_playtime_seconds"] = _as_float(
		_profile.get("total_playtime_seconds", 0.0), 0.0
	) + maxf(delta, 0.0)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	if (
		_run_session_active
		and not _active_campaign_data.is_empty()
		and (_game_manager == null or _game_manager.is_playing())
	):
		var gameplay := get_tree().get_first_node_in_group("gameplay")
		if gameplay != null and gameplay.has_method("autosave_now"):
			gameplay.autosave_now()
	get_tree().quit()


# --- Paths and test isolation -------------------------------------------------

func get_profile_path() -> String:
	return storage_root.path_join(PROFILE_FILE_NAME)


func get_campaign_path() -> String:
	return storage_root.path_join(CAMPAIGN_FILE_NAME)


func get_campaign_backup_path() -> String:
	return get_campaign_path() + ".bak"


func get_campaign_temp_path() -> String:
	return get_campaign_path() + ".tmp"


func set_storage_root_for_testing(root_path: String) -> void:
	storage_root = root_path
	last_error = ""
	save_count = 0
	_profile = _default_profile()
	_active_campaign_data = {}
	_start_context = {}
	_run_session_active = false
	_ensure_storage_root()
	_load_profile()


# --- Profile ------------------------------------------------------------------

func get_profile() -> Dictionary:
	return _profile.duplicate(true)


# --- Campaign inspection ------------------------------------------------------

func get_campaign_data() -> Dictionary:
	return _read_campaign_file()


func get_campaign_summary() -> Dictionary:
	var result := get_campaign_data()
	var file_exists := bool(result.get("file_exists", false))
	var summary := {
		"status": STATUS_EMPTY,
		"file_exists": file_exists,
		"has_existing_save": file_exists,
		"recovered": bool(result.get("recovered", false)),
		"can_continue": false,
		"error": str(result.get("error", "")),
		"run_status": "",
		"has_active_run": false,
		"base_difficulty": "",
		"difficulty_name": "",
		"last_saved_at": "",
		"created_at": "",
		"score": 0,
		"survival_time": 0.0,
		"story_summary": "Story: not started",
		"statistics": {},
	}
	if not bool(result.get("ok", false)):
		if not file_exists:
			summary["status"] = STATUS_EMPTY
			summary["error"] = ""
		else:
			summary["status"] = STATUS_INVALID
			summary["story_summary"] = "Save could not be read."
		return summary

	var data: Dictionary = result.get("data", {})
	var campaign: Dictionary = data.get("campaign", {})
	var run: Dictionary = data.get("run", {})
	var statistics: Dictionary = data.get("statistics", {})
	var base_difficulty := str(campaign.get("base_difficulty", ""))
	var preset := DifficultyDirector.get_preset(base_difficulty)

	summary["status"] = STATUS_RECOVERED if bool(result.get("recovered", false)) else STATUS_OCCUPIED
	summary["can_continue"] = true
	summary["run_status"] = str(run.get("status", ""))
	summary["has_active_run"] = _is_run_active(run)
	summary["base_difficulty"] = base_difficulty
	summary["difficulty_name"] = str(preset.get("name", base_difficulty.to_upper()))
	summary["last_saved_at"] = str(data.get("last_saved_at", ""))
	summary["created_at"] = str(data.get("created_at", ""))
	summary["score"] = _as_int(run.get("score", 0), 0)
	summary["survival_time"] = _as_float(run.get("survival_time", 0.0), 0.0)
	summary["story_summary"] = _story_summary(campaign)
	summary["statistics"] = statistics.duplicate(true)
	return summary


func can_continue() -> bool:
	return bool(get_campaign_summary().get("can_continue", false))


func has_existing_save() -> bool:
	return bool(get_campaign_summary().get("has_existing_save", false))


# --- Campaign lifecycle -------------------------------------------------------

func create_new_game(difficulty: String) -> Dictionary:
	if not DifficultyDirector.is_valid_base_difficulty(difficulty):
		return _fail("Unknown difficulty '%s'." % difficulty)
	if _run_session_active:
		return _fail("A run is already active.")

	var data := _default_campaign_save(difficulty)
	data["statistics"]["total_runs"] = 1
	if not _write_campaign(data):
		return _fail(last_error)

	_profile["total_runs"] = _as_int(_profile.get("total_runs", 0), 0) + 1
	_write_profile()

	_active_campaign_data = data.duplicate(true)
	_start_context = {
		"mode": "new_run",
		"data": _active_campaign_data.duplicate(true),
	}
	if _game_manager != null:
		_game_manager.set_selected_difficulty(difficulty)
	last_error = ""
	return {
		"ok": true,
		"error": "",
		"mode": "new_run",
		"data": _active_campaign_data.duplicate(true),
	}


func prepare_continue() -> Dictionary:
	if _run_session_active:
		return _fail("A run is already active.")

	var result := get_campaign_data()
	if not bool(result.get("ok", false)):
		var error := str(result.get("error", "Save could not be read."))
		return _fail(error)

	var data: Dictionary = result.get("data", {})
	_reset_run_for_new_run(data)
	data["last_saved_at"] = _now()
	# Rewriting on continue also heals a main file that was recovered from backup.
	if not _write_campaign(data):
		return _fail(last_error)
	_profile["total_runs"] = _as_int(_profile.get("total_runs", 0), 0) + 1
	_write_profile()

	var campaign: Dictionary = data.get("campaign", {})
	var difficulty := str(campaign.get("base_difficulty", DifficultyDirector.DEFAULT_BASE_DIFFICULTY))
	_active_campaign_data = data.duplicate(true)
	_start_context = {
		"mode": "restart_level",
		"data": _active_campaign_data.duplicate(true),
	}
	if _game_manager != null:
		_game_manager.set_selected_difficulty(difficulty)
	last_error = ""
	return {
		"ok": true,
		"error": "",
		"warning": str(result.get("error", "")),
		"mode": "restart_level",
		"data": _active_campaign_data.duplicate(true),
	}


func prepare_next_level() -> Dictionary:
	if _run_session_active:
		return _fail("A run is already active.")
	if _active_campaign_data.is_empty():
		return _fail("No completed level is ready to continue.")

	var campaign: Dictionary = _active_campaign_data.get("campaign", {})
	var difficulty := str(campaign.get("base_difficulty", DifficultyDirector.DEFAULT_BASE_DIFFICULTY))
	_start_context = {
		"mode": "next_level",
		"data": _active_campaign_data.duplicate(true),
	}
	if _game_manager != null:
		_game_manager.set_selected_difficulty(difficulty)
	last_error = ""
	return {
		"ok": true,
		"error": "",
		"mode": "next_level",
		"data": _active_campaign_data.duplicate(true),
	}


func prepare_retry() -> bool:
	if _active_campaign_data.is_empty():
		last_error = "No active campaign to retry."
		return false

	var data := _active_campaign_data.duplicate(true)
	_reset_run_for_new_run(data)
	data["last_saved_at"] = _now()
	if not _write_campaign(data):
		return false

	_active_campaign_data = data.duplicate(true)
	_start_context = {
		"mode": "new_run",
		"data": _active_campaign_data.duplicate(true),
	}
	_profile["total_runs"] = _as_int(_profile.get("total_runs", 0), 0) + 1
	_write_profile()
	last_error = ""
	return true


func get_last_checkpoint_info() -> Dictionary:
	var result := get_campaign_data()
	if bool(result.get("ok", false)):
		var data: Dictionary = result.get("data", {})
		var campaign: Dictionary = data.get("campaign", {})
		return {
			"available": true,
			"level": maxi(_as_int(campaign.get("current_level", 1), 1), 1),
			"error": "",
		}
	if not _active_campaign_data.is_empty():
		var active_campaign: Dictionary = _active_campaign_data.get("campaign", {})
		return {
			"available": true,
			"level": maxi(_as_int(active_campaign.get("current_level", 1), 1), 1),
			"error": "",
		}
	var error_message := str(result.get("error", ""))
	if error_message.is_empty():
		error_message = "No saved checkpoint available."
	return {
		"available": false,
		"level": 0,
		"error": error_message,
	}


func prepare_load_last_checkpoint() -> Dictionary:
	var was_session_active := _run_session_active
	end_run_session()

	var result := get_campaign_data()
	var data: Dictionary = {}
	var has_disk_save := bool(result.get("ok", false))
	if has_disk_save:
		data = (result.get("data", {}) as Dictionary).duplicate(true)
	elif not _active_campaign_data.is_empty():
		data = _active_campaign_data.duplicate(true)
	else:
		_run_session_active = was_session_active and not _active_campaign_data.is_empty()
		var error := str(result.get("error", ""))
		if error.is_empty():
			error = "No saved checkpoint available."
		return _fail(error)

	_reset_run_for_new_run(data)
	data["last_saved_at"] = _now()
	if not _write_campaign(data):
		_run_session_active = was_session_active and not _active_campaign_data.is_empty()
		return _fail(last_error)

	var campaign: Dictionary = data.get("campaign", {})
	var checkpoint_level := maxi(_as_int(campaign.get("current_level", 1), 1), 1)
	var difficulty := str(
		campaign.get("base_difficulty", DifficultyDirector.DEFAULT_BASE_DIFFICULTY)
	)
	_active_campaign_data = data.duplicate(true)
	_start_context = {
		"mode": "restart_level",
		"data": _active_campaign_data.duplicate(true),
	}
	if _game_manager != null:
		_game_manager.set_selected_difficulty(difficulty)
	_profile["total_runs"] = _as_int(_profile.get("total_runs", 0), 0) + 1
	_write_profile()
	last_error = ""
	return {
		"ok": true,
		"error": "",
		"level": checkpoint_level,
		"mode": "restart_level",
		"data": _active_campaign_data.duplicate(true),
	}


func consume_start_context() -> Dictionary:
	var context := _start_context.duplicate(true)
	_start_context = {}
	return context


func get_active_campaign_data() -> Dictionary:
	if _active_campaign_data.is_empty():
		var result := get_campaign_data()
		if bool(result.get("ok", false)):
			_active_campaign_data = (result.get("data", {}) as Dictionary).duplicate(true)
	return _active_campaign_data.duplicate(true)


func get_active_base_difficulty() -> String:
	var campaign: Dictionary = _active_campaign_data.get("campaign", {})
	return str(campaign.get("base_difficulty", ""))


func save_run(run_snapshot: Dictionary) -> bool:
	if _active_campaign_data.is_empty():
		last_error = "No active campaign to save."
		return false

	var merged_run: Dictionary = (_active_campaign_data.get("run", {}) as Dictionary).duplicate(true)
	merged_run.merge(run_snapshot.duplicate(true), true)
	_active_campaign_data["run"] = merged_run
	_active_campaign_data["campaign_status"] = str(merged_run.get("status", RUN_ACTIVE))
	_active_campaign_data["last_saved_at"] = _now()

	_update_campaign_bests(_active_campaign_data)
	_update_profile_bests(merged_run)
	if not _write_campaign(_active_campaign_data):
		return false

	_write_profile()
	save_count += 1
	last_error = ""
	return true


func save_campaign() -> bool:
	if _active_campaign_data.is_empty():
		last_error = "No active campaign to save."
		return false
	_active_campaign_data["last_saved_at"] = _now()
	if not _write_campaign(_active_campaign_data):
		return false
	save_count += 1
	last_error = ""
	return true


func finish_run(run_snapshot: Dictionary) -> bool:
	return _finalize_run(run_snapshot, RUN_GAME_OVER)


func complete_run(run_snapshot: Dictionary) -> bool:
	return _finalize_run(run_snapshot, RUN_COMPLETED)


func complete_level(
	run_snapshot: Dictionary,
	completed_level: int,
	next_level: int
) -> bool:
	if _active_campaign_data.is_empty():
		last_error = "No active campaign to save."
		end_run_session()
		return false
	if completed_level < 1 or next_level < 0:
		last_error = "Invalid level checkpoint."
		return false
	if next_level > 0 and next_level <= completed_level:
		last_error = "The next level must be higher than the completed level."
		return false

	var completed_run := run_snapshot.duplicate(true)
	completed_run["status"] = RUN_COMPLETED if next_level == 0 else RUN_ACTIVE
	_active_campaign_data["run"] = completed_run
	_update_campaign_bests(_active_campaign_data)
	_update_profile_bests(completed_run)

	var campaign: Dictionary = (
		_active_campaign_data.get("campaign", {}) as Dictionary
	).duplicate(true)
	campaign["highest_completed_level"] = maxi(
		_as_int(campaign.get("highest_completed_level", 0), 0),
		completed_level
	)
	campaign["current_level"] = next_level if next_level > 0 else 1
	_active_campaign_data["campaign"] = campaign

	if next_level > 0:
		var next_run := _default_run()
		var next_gameplay: Dictionary = next_run.get("gameplay_state", {})
		next_gameplay["current_level"] = next_level
		next_run["gameplay_state"] = next_gameplay
		_active_campaign_data["run"] = next_run
		_active_campaign_data["campaign_status"] = RUN_ACTIVE
	else:
		_active_campaign_data["campaign_status"] = RUN_COMPLETED

	_active_campaign_data["last_saved_at"] = _now()
	if not _write_campaign(_active_campaign_data):
		end_run_session()
		return false

	_write_profile()
	save_count += 1
	last_error = ""
	end_run_session()
	return true


func _finalize_run(run_snapshot: Dictionary, final_status: String) -> bool:
	if _active_campaign_data.is_empty():
		end_run_session()
		return false
	var snapshot := run_snapshot.duplicate(true)
	snapshot["status"] = final_status
	var saved := save_run(snapshot)
	end_run_session()
	return saved


func delete_campaign_save() -> bool:
	if _run_session_active:
		last_error = "Cannot delete the campaign save during an active run."
		return false
	_remove_file_if_exists(get_campaign_path())
	_remove_file_if_exists(get_campaign_backup_path())
	_remove_file_if_exists(get_campaign_temp_path())
	_active_campaign_data = {}
	_start_context = {}
	last_error = ""
	return true


func record_dialogue_outcome(success: bool, _dialogue_id: String = "") -> void:
	if _active_campaign_data.is_empty():
		return
	var statistics: Dictionary = _active_campaign_data.get("statistics", {})
	if success:
		statistics["successful_dialogues"] = _as_int(
			statistics.get("successful_dialogues", 0), 0
		) + 1
		_profile["total_successful_dialogues"] = _as_int(
			_profile.get("total_successful_dialogues", 0), 0
		) + 1
	else:
		statistics["failed_dialogues"] = _as_int(
			statistics.get("failed_dialogues", 0), 0
		) + 1
		_profile["total_failed_dialogues"] = _as_int(
			_profile.get("total_failed_dialogues", 0), 0
		) + 1
	_active_campaign_data["statistics"] = statistics


func begin_run_session() -> void:
	_run_session_active = not _active_campaign_data.is_empty()


func end_run_session() -> void:
	_run_session_active = false


func is_run_session_active() -> bool:
	return _run_session_active


# --- Story / campaign API -----------------------------------------------------

func get_campaign_state() -> Dictionary:
	var campaign: Dictionary = _active_campaign_data.get("campaign", {})
	return campaign.duplicate(true)


func set_story_flag(flag: String, value: Variant) -> bool:
	return _set_campaign_entry("story_flags", flag, value)


func get_story_flag(flag: String, default_value: Variant = null) -> Variant:
	return _get_campaign_entry("story_flags", flag, default_value)


func set_story_progress(chapter: String, value: Variant) -> bool:
	return _set_campaign_entry("story_progress", chapter, value)


func get_story_progress(chapter: String, default_value: Variant = null) -> Variant:
	return _get_campaign_entry("story_progress", chapter, default_value)


func set_dialogue_choice(key: String, value: Variant) -> bool:
	return _set_campaign_entry("dialogue_choices", key, value)


func get_dialogue_choice(key: String, default_value: Variant = null) -> Variant:
	return _get_campaign_entry("dialogue_choices", key, default_value)


func unlock_content(content_id: String) -> bool:
	var campaign := _get_active_campaign()
	if campaign.is_empty():
		return false
	var unlocked: Array = campaign.get("unlocked_content", [])
	if not unlocked.has(content_id):
		unlocked.append(content_id)
	campaign["unlocked_content"] = unlocked
	return true


func is_content_unlocked(content_id: String) -> bool:
	var campaign := _get_active_campaign()
	return (campaign.get("unlocked_content", []) as Array).has(content_id)


func complete_story_event(event_id: String) -> bool:
	var campaign := _get_active_campaign()
	if campaign.is_empty():
		return false
	var completed: Array = campaign.get("completed_events", [])
	if not completed.has(event_id):
		completed.append(event_id)
	campaign["completed_events"] = completed
	return true


func is_story_event_completed(event_id: String) -> bool:
	var campaign := _get_active_campaign()
	return (campaign.get("completed_events", []) as Array).has(event_id)


func set_current_checkpoint(checkpoint: Variant) -> bool:
	var campaign := _get_active_campaign()
	if campaign.is_empty():
		return false
	campaign["current_checkpoint"] = checkpoint
	return true


func get_current_checkpoint(default_value: Variant = null) -> Variant:
	var campaign := _get_active_campaign()
	return campaign.get("current_checkpoint", default_value)


func get_last_error() -> String:
	return last_error


# --- Defaults / validation ----------------------------------------------------

func _default_profile() -> Dictionary:
	var now := _now()
	return {
		"profile_version": CURRENT_PROFILE_VERSION,
		"created_at": now,
		"updated_at": now,
		"best_score": 0,
		"best_survival_time": 0.0,
		"total_runs": 0,
		"total_playtime_seconds": 0.0,
		"total_successful_dialogues": 0,
		"total_failed_dialogues": 0,
		"achievements": {},
	}


func _default_campaign_save(difficulty: String) -> Dictionary:
	var now := _now()
	return {
		"save_version": CURRENT_SAVE_VERSION,
		"campaign_status": RUN_ACTIVE,
		"created_at": now,
		"last_saved_at": now,
		"campaign": _default_campaign(difficulty),
		"run": _default_run(),
		"statistics": _default_statistics(),
	}


func _default_campaign(difficulty: String) -> Dictionary:
	return {
		"base_difficulty": difficulty,
		"current_level": 1,
		"highest_completed_level": 0,
		"story_progress": {},
		"story_flags": {},
		"dialogue_choices": {},
		"unlocked_content": [],
		"completed_events": [],
		"current_checkpoint": null,
	}


func _default_run() -> Dictionary:
	return {
		"status": RUN_ACTIVE,
		"hp": 100.0,
		"max_hp": 100.0,
		"oxygen": 100.0,
		"max_oxygen": 100.0,
		"score": 0,
		"survival_time": 0.0,
		"adaptive_difficulty_state": {},
		"gameplay_state": {
			"score_time_accumulator": 0.0,
			"eyes": [],
			"typing": {},
			"scheduler": {},
			"current_level": 1,
		},
	}


func _default_statistics() -> Dictionary:
	return {
		"total_runs": 0,
		"best_score": 0,
		"best_survival_time": 0.0,
		"successful_dialogues": 0,
		"failed_dialogues": 0,
	}


func _validate_campaign_data(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return _invalid("Save data must be a JSON object.")
	var data: Dictionary = value

	if not data.has("save_version") or not _is_number(data.get("save_version")):
		return _invalid("Missing or invalid save_version.")
	var version := int(data.get("save_version"))
	if version <= 0:
		return _invalid("Invalid save version %d." % version)
	if version > CURRENT_SAVE_VERSION:
		return _invalid("Unsupported save version %d (this build supports %d)." % [version, CURRENT_SAVE_VERSION])
	if version < CURRENT_SAVE_VERSION:
		var migration := _migrate_campaign_data(data, version)
		if not bool(migration.get("ok", false)):
			return migration
		data = migration.get("data", data)

	if not data.has("campaign") or typeof(data.get("campaign")) != TYPE_DICTIONARY:
		return _invalid("Missing campaign data.")
	if not data.has("run") or typeof(data.get("run")) != TYPE_DICTIONARY:
		return _invalid("Missing run data.")
	if data.has("statistics") and typeof(data.get("statistics")) != TYPE_DICTIONARY:
		return _invalid("Invalid statistics data.")

	var campaign: Dictionary = data.get("campaign")
	var base_difficulty := str(campaign.get("base_difficulty", ""))
	if not DifficultyDirector.is_valid_base_difficulty(base_difficulty):
		return _invalid("Unknown base difficulty '%s'." % base_difficulty)

	var run: Dictionary = data.get("run")
	var status := str(run.get("status", ""))
	if status != RUN_ACTIVE and status != RUN_GAME_OVER and status != RUN_COMPLETED:
		return _invalid("Unknown run status '%s'." % status)

	for key in ["hp", "max_hp", "oxygen", "max_oxygen", "score", "survival_time"]:
		if run.has(key) and not _is_number(run.get(key)):
			return _invalid("Run field '%s' must be a number." % key)
	for key in ["adaptive_difficulty_state", "gameplay_state"]:
		if run.has(key) and typeof(run.get(key)) != TYPE_DICTIONARY:
			return _invalid("Run field '%s' must be an object." % key)

	var merged := _deep_merge(_default_campaign_save(base_difficulty), data)
	merged["save_version"] = CURRENT_SAVE_VERSION
	merged["campaign_status"] = str(merged.get("campaign_status", status))
	merged["created_at"] = _safe_timestamp(merged.get("created_at", ""))
	merged["last_saved_at"] = _safe_timestamp(merged.get("last_saved_at", ""))
	if merged["created_at"].is_empty():
		merged["created_at"] = _now()
	if merged["last_saved_at"].is_empty():
		merged["last_saved_at"] = merged["created_at"]

	merged["campaign"] = _sanitize_campaign(merged.get("campaign", {}))
	merged["run"] = _sanitize_run(merged.get("run", {}))
	merged["statistics"] = _sanitize_statistics(merged.get("statistics", {}))
	return {"ok": true, "error": "", "data": merged}


func _sanitize_campaign(value: Dictionary) -> Dictionary:
	var campaign: Dictionary = value.duplicate(true)
	campaign["current_level"] = maxi(_as_int(campaign.get("current_level", 1), 1), 1)
	campaign["highest_completed_level"] = maxi(
		_as_int(campaign.get("highest_completed_level", 0), 0),
		0
	)
	for key in ["story_progress", "story_flags", "dialogue_choices"]:
		if typeof(campaign.get(key)) != TYPE_DICTIONARY:
			campaign[key] = {}
	for key in ["unlocked_content", "completed_events"]:
		if typeof(campaign.get(key)) != TYPE_ARRAY:
			campaign[key] = []
	if not campaign.has("current_checkpoint"):
		campaign["current_checkpoint"] = null
	return campaign


func _sanitize_run(value: Dictionary) -> Dictionary:
	var run: Dictionary = value.duplicate(true)
	var max_hp := maxf(_as_float(run.get("max_hp", 100.0), 100.0), 1.0)
	var max_oxygen := maxf(_as_float(run.get("max_oxygen", 100.0), 100.0), 1.0)
	run["max_hp"] = max_hp
	run["max_oxygen"] = max_oxygen
	run["hp"] = clampf(_as_float(run.get("hp", max_hp), max_hp), 0.0, max_hp)
	run["oxygen"] = clampf(_as_float(run.get("oxygen", max_oxygen), max_oxygen), 0.0, max_oxygen)
	run["score"] = maxi(_as_int(run.get("score", 0), 0), 0)
	run["survival_time"] = maxf(_as_float(run.get("survival_time", 0.0), 0.0), 0.0)
	if not run.has("adaptive_difficulty_state") or typeof(run.get("adaptive_difficulty_state")) != TYPE_DICTIONARY:
		run["adaptive_difficulty_state"] = {}
	if not run.has("gameplay_state") or typeof(run.get("gameplay_state")) != TYPE_DICTIONARY:
		run["gameplay_state"] = {}
	var gameplay: Dictionary = run.get("gameplay_state", {})
	if gameplay.has("current_level"):
		gameplay["current_level"] = maxi(_as_int(gameplay.get("current_level", 1), 1), 1)
	run["gameplay_state"] = gameplay
	if str(run.get("status", "")) == RUN_ACTIVE and float(run.get("hp", 0.0)) <= 0.0:
		run["status"] = RUN_GAME_OVER
	return run


func _sanitize_statistics(value: Dictionary) -> Dictionary:
	var statistics: Dictionary = _default_statistics()
	for key in ["total_runs", "best_score"]:
		statistics[key] = maxi(_as_int(value.get(key, statistics[key]), statistics[key]), 0)
	statistics["successful_dialogues"] = maxi(
		_as_int(value.get("successful_dialogues", value.get("successful_requests", 0)), 0),
		0
	)
	statistics["failed_dialogues"] = maxi(
		_as_int(value.get("failed_dialogues", value.get("failed_requests", 0)), 0),
		0
	)
	statistics["best_survival_time"] = maxf(
		_as_float(value.get("best_survival_time", 0.0), 0.0), 0.0
	)
	return statistics


func _validate_profile_data(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return _invalid("Profile data must be a JSON object.")
	var data: Dictionary = value
	if not data.has("profile_version") or not _is_number(data.get("profile_version")):
		return _invalid("Missing or invalid profile_version.")
	var version := int(data.get("profile_version"))
	if version <= 0:
		return _invalid("Invalid profile version %d." % version)
	if version > CURRENT_PROFILE_VERSION:
		return _invalid("Unsupported profile version %d." % version)
	if version < CURRENT_PROFILE_VERSION:
		var migration := _migrate_profile_data(data, version)
		if not bool(migration.get("ok", false)):
			return migration
		data = migration.get("data", data)

	var merged := _deep_merge(_default_profile(), data)
	merged["profile_version"] = CURRENT_PROFILE_VERSION
	merged["created_at"] = _safe_timestamp(merged.get("created_at", ""))
	merged["updated_at"] = _safe_timestamp(merged.get("updated_at", ""))
	if merged["created_at"].is_empty():
		merged["created_at"] = _now()
	if merged["updated_at"].is_empty():
		merged["updated_at"] = merged["created_at"]
	for key in ["best_score", "total_runs"]:
		merged[key] = maxi(_as_int(merged.get(key, 0), 0), 0)
	merged["total_successful_dialogues"] = maxi(
		_as_int(
			data.get("total_successful_dialogues", data.get("total_successful_requests", 0)),
			0
		),
		0
	)
	merged["total_failed_dialogues"] = maxi(
		_as_int(
			data.get("total_failed_dialogues", data.get("total_failed_requests", 0)),
			0
		),
		0
	)
	merged.erase("total_successful_requests")
	merged.erase("total_failed_requests")
	merged["best_survival_time"] = maxf(_as_float(merged.get("best_survival_time", 0.0), 0.0), 0.0)
	merged["total_playtime_seconds"] = maxf(
		_as_float(merged.get("total_playtime_seconds", 0.0), 0.0), 0.0
	)
	if typeof(merged.get("achievements")) != TYPE_DICTIONARY:
		merged["achievements"] = {}
	return {"ok": true, "error": "", "data": merged}


func _migrate_campaign_data(data: Dictionary, from_version: int) -> Dictionary:
	var migrated := data.duplicate(true)
	var version := from_version
	while version < CURRENT_SAVE_VERSION:
		match version:
			1:
				if typeof(migrated.get("campaign")) != TYPE_DICTIONARY:
					return _invalid("Missing campaign data.")
				var campaign: Dictionary = migrated.get("campaign", {})
				var old_run: Dictionary = {}
				if typeof(migrated.get("run")) == TYPE_DICTIONARY:
					old_run = migrated.get("run", {})
				var had_completed_level_one := (
					str(old_run.get("status", "")) == RUN_COMPLETED
				)
				var checkpoint_level := 2 if had_completed_level_one else 1
				campaign["current_level"] = checkpoint_level
				campaign["highest_completed_level"] = 1 if had_completed_level_one else 0
				migrated["campaign"] = campaign
				var checkpoint_run := _default_run()
				var gameplay: Dictionary = checkpoint_run.get("gameplay_state", {})
				gameplay["current_level"] = checkpoint_level
				checkpoint_run["gameplay_state"] = gameplay
				migrated["run"] = checkpoint_run
				migrated["campaign_status"] = RUN_ACTIVE
			_:
				return _invalid("No migration path from save version %d." % version)
		version += 1
	migrated["save_version"] = CURRENT_SAVE_VERSION
	return {"ok": true, "error": "", "data": migrated}


func _migrate_profile_data(data: Dictionary, from_version: int) -> Dictionary:
	var migrated := data.duplicate(true)
	var version := from_version
	while version < CURRENT_PROFILE_VERSION:
		match version:
			_:
				return _invalid("No migration path from profile version %d." % version)
		version += 1
	migrated["profile_version"] = CURRENT_PROFILE_VERSION
	return {"ok": true, "error": "", "data": migrated}


# --- Storage ------------------------------------------------------------------

func _ensure_storage_root() -> bool:
	var root_abs := ProjectSettings.globalize_path(storage_root)
	var error := DirAccess.make_dir_recursive_absolute(root_abs)
	if error != OK and error != ERR_ALREADY_EXISTS:
		last_error = "Could not create save directory: %s" % error_string(error)
		return false
	return true


func _load_profile() -> void:
	_profile = _default_profile()
	var path := get_profile_path()
	if not FileAccess.file_exists(path):
		return

	var read_result := _read_json_file(path)
	if not bool(read_result.get("ok", false)):
		_preserve_corrupt_file(path)
		push_warning("SaveManager: profile could not be read (%s)." % read_result.get("error", ""))
		return

	var validation := _validate_profile_data(read_result.get("data"))
	if not bool(validation.get("ok", false)):
		_preserve_corrupt_file(path)
		push_warning("SaveManager: profile invalid (%s)." % validation.get("error", ""))
		return
	_profile = validation.get("data", _default_profile())


func _read_campaign_file() -> Dictionary:
	var final_path := get_campaign_path()
	var backup_path := get_campaign_backup_path()
	var temp_path := get_campaign_temp_path()
	var any_file := (
		FileAccess.file_exists(final_path)
		or FileAccess.file_exists(backup_path)
		or FileAccess.file_exists(temp_path)
	)
	var final_result := _try_campaign_file(final_path)
	if bool(final_result.get("ok", false)):
		final_result["file_exists"] = true
		final_result["recovered"] = false
		return final_result

	var backup_result := _try_campaign_file(backup_path)
	if bool(backup_result.get("ok", false)):
		backup_result["file_exists"] = true
		backup_result["recovered"] = true
		backup_result["error"] = "Recovered from backup. Main save: %s" % final_result.get("error", "")
		return backup_result

	var temp_result := _try_campaign_file(temp_path)
	if bool(temp_result.get("ok", false)):
		temp_result["file_exists"] = true
		temp_result["recovered"] = true
		temp_result["error"] = "Recovered from temporary checkpoint. Main save: %s" % final_result.get("error", "")
		return temp_result

	var error := ""
	if bool(any_file):
		error = "Save is invalid: %s" % final_result.get("error", "unknown error")
		if FileAccess.file_exists(backup_path):
			error += " Backup is invalid: %s" % backup_result.get("error", "unknown error")
		if FileAccess.file_exists(temp_path):
			error += " Temporary checkpoint is invalid: %s" % temp_result.get("error", "unknown error")
	return {"ok": false, "file_exists": any_file, "recovered": false, "data": {}, "error": error}


func _try_campaign_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "File does not exist."}
	var raw := _read_json_file(path)
	if not bool(raw.get("ok", false)):
		return {"ok": false, "error": str(raw.get("error", "Could not read file."))}
	var validation := _validate_campaign_data(raw.get("data"))
	if not bool(validation.get("ok", false)):
		return {"ok": false, "error": str(validation.get("error", "Invalid save data."))}
	return {"ok": true, "error": "", "data": validation.get("data", {})}


func _read_json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "File does not exist.", "data": null}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Could not open file (error %s)." % FileAccess.get_open_error(), "data": null}
	var text := file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return {"ok": false, "error": "File is empty.", "data": null}
	var json := JSON.new()
	var parse_error := json.parse(text)
	if parse_error != OK:
		return {
			"ok": false,
			"error": "Malformed JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()],
			"data": null,
		}
	return {"ok": true, "error": "", "data": json.data}


func _write_campaign(data: Dictionary) -> bool:
	var validator := func(value: Variant) -> Dictionary:
		return _validate_campaign_data(value)
	return _write_json_file(get_campaign_path(), data, validator)


func _write_profile() -> bool:
	_profile["updated_at"] = _now()
	var validator := func(value: Variant) -> Dictionary:
		return _validate_profile_data(value)
	return _write_json_file(get_profile_path(), _profile, validator)


func _write_json_file(path: String, data: Dictionary, validator: Callable) -> bool:
	var validation: Dictionary = validator.call(data)
	if not bool(validation.get("ok", false)):
		last_error = "Refusing to write invalid save data: %s" % validation.get("error", "")
		return false
	var valid_data: Dictionary = validation.get("data", data)
	if not _ensure_storage_root():
		return false

	var temp_path := path + ".tmp"
	var backup_path := path + ".bak"
	_remove_file_if_exists(temp_path)

	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		last_error = "Could not write temporary save (error %s)." % FileAccess.get_open_error()
		return false
	file.store_string(JSON.stringify(valid_data, "\t"))
	file.flush()
	file.close()

	var temp_read := _read_json_file(temp_path)
	if not bool(temp_read.get("ok", false)):
		_remove_file_if_exists(temp_path)
		last_error = "Temporary save failed validation: %s" % temp_read.get("error", "")
		return false
	var temp_check: Dictionary = validator.call(temp_read.get("data"))
	if not bool(temp_check.get("ok", false)):
		_remove_file_if_exists(temp_path)
		last_error = "Temporary save failed validation: %s" % temp_check.get("error", "")
		return false

	if FileAccess.file_exists(path):
		var current_read := _read_json_file(path)
		var current_valid := false
		if bool(current_read.get("ok", false)):
			var current_check: Dictionary = validator.call(current_read.get("data"))
			current_valid = bool(current_check.get("ok", false))
		if current_valid:
			if not _copy_file(path, backup_path):
				_remove_file_if_exists(temp_path)
				last_error = "Could not refresh the backup; previous save preserved."
				return false
			var backup_read := _read_json_file(backup_path)
			var backup_valid := false
			if bool(backup_read.get("ok", false)):
				var backup_check: Dictionary = validator.call(backup_read.get("data"))
				backup_valid = bool(backup_check.get("ok", false))
			if not backup_valid:
				_remove_file_if_exists(temp_path)
				last_error = "Backup validation failed; previous save preserved."
				return false
		else:
			# Preserve an unreadable original instead of silently replacing it.
			if not _preserve_copy(path):
				_remove_file_if_exists(temp_path)
				last_error = "Could not preserve corrupt save before replacing it."
				return false

	var rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temp_path),
		ProjectSettings.globalize_path(path)
	)
	if rename_error != OK:
		_remove_file_if_exists(temp_path)
		last_error = "Could not replace save file (error %s)." % error_string(rename_error)
		return false

	var final_read := _read_json_file(path)
	if not bool(final_read.get("ok", false)):
		_restore_backup(path, backup_path, validator)
		last_error = "Saved file failed verification: %s" % final_read.get("error", "")
		return false
	var final_check: Dictionary = validator.call(final_read.get("data"))
	if not bool(final_check.get("ok", false)):
		_restore_backup(path, backup_path, validator)
		last_error = "Saved file failed verification: %s" % final_check.get("error", "")
		return false
	return true


func _restore_backup(path: String, backup_path: String, validator: Callable) -> void:
	if not FileAccess.file_exists(backup_path):
		return
	var backup_read := _read_json_file(backup_path)
	if not bool(backup_read.get("ok", false)):
		return
	var backup_check: Dictionary = validator.call(backup_read.get("data"))
	if bool(backup_check.get("ok", false)):
		_copy_file(backup_path, path)


func _copy_file(from_path: String, to_path: String) -> bool:
	var source := FileAccess.open(from_path, FileAccess.READ)
	if source == null:
		return false
	var bytes := source.get_buffer(source.get_length())
	source.close()
	var destination := FileAccess.open(to_path, FileAccess.WRITE)
	if destination == null:
		return false
	destination.store_buffer(bytes)
	destination.flush()
	destination.close()
	return true


func _preserve_copy(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return _copy_file(path, "%s.corrupt-%d" % [path, Time.get_ticks_msec()])


func _preserve_corrupt_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	var target := "%s.corrupt-%d" % [path, Time.get_ticks_msec()]
	var error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(path),
		ProjectSettings.globalize_path(target)
	)
	return error == OK


func _remove_file_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# --- Small helpers ------------------------------------------------------------

func _fail(message: String) -> Dictionary:
	last_error = message
	return {"ok": false, "error": message, "data": {}}


func _invalid(message: String) -> Dictionary:
	return {"ok": false, "error": message, "data": {}}


func _is_run_active(run: Dictionary) -> bool:
	return str(run.get("status", "")) == RUN_ACTIVE and _as_float(run.get("hp", 0.0), 0.0) > 0.0


func _reset_run_for_new_run(data: Dictionary) -> void:
	var campaign: Dictionary = data.get("campaign", {})
	var current_level := maxi(_as_int(campaign.get("current_level", 1), 1), 1)
	var run := _default_run()
	var gameplay: Dictionary = run.get("gameplay_state", {})
	gameplay["current_level"] = current_level
	run["gameplay_state"] = gameplay
	data["run"] = run
	var statistics: Dictionary = data.get("statistics", _default_statistics())
	statistics["total_runs"] = _as_int(statistics.get("total_runs", 0), 0) + 1
	data["statistics"] = statistics
	data["campaign_status"] = RUN_ACTIVE


func _update_campaign_bests(data: Dictionary) -> void:
	var run: Dictionary = data.get("run", {})
	var statistics: Dictionary = data.get("statistics", _default_statistics())
	statistics["best_score"] = maxi(
		_as_int(statistics.get("best_score", 0), 0),
		_as_int(run.get("score", 0), 0)
	)
	statistics["best_survival_time"] = maxf(
		_as_float(statistics.get("best_survival_time", 0.0), 0.0),
		_as_float(run.get("survival_time", 0.0), 0.0)
	)
	data["statistics"] = statistics


func _update_profile_bests(run: Dictionary) -> void:
	_profile["best_score"] = maxi(
		_as_int(_profile.get("best_score", 0), 0),
		_as_int(run.get("score", 0), 0)
	)
	_profile["best_survival_time"] = maxf(
		_as_float(_profile.get("best_survival_time", 0.0), 0.0),
		_as_float(run.get("survival_time", 0.0), 0.0)
	)


func _get_active_campaign() -> Dictionary:
	if _active_campaign_data.is_empty():
		return {}
	var campaign: Dictionary = _active_campaign_data.get("campaign", {})
	return campaign


func _set_campaign_entry(section: String, key: String, value: Variant) -> bool:
	var campaign := _get_active_campaign()
	if campaign.is_empty():
		return false
	var entries: Dictionary = campaign.get(section, {})
	entries[key] = value
	campaign[section] = entries
	return true


func _get_campaign_entry(section: String, key: String, default_value: Variant) -> Variant:
	var campaign := _get_active_campaign()
	var entries: Dictionary = campaign.get(section, {})
	return entries.get(key, default_value)


func _story_summary(campaign: Dictionary) -> String:
	var progress: Dictionary = campaign.get("story_progress", {})
	if progress.is_empty():
		return "Story: not started"
	var keys := progress.keys()
	keys.sort()
	var parts: Array[String] = []
	for index in range(mini(2, keys.size())):
		var key := str(keys[index])
		parts.append("%s: %s" % [key, str(progress[keys[index]])])
	return "Story: " + ", ".join(parts)


func _safe_timestamp(value: Variant) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	return str(value)


func _now() -> String:
	return Time.get_datetime_string_from_system(false, true)


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func _as_int(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		return int(value)
	return fallback


func _as_float(value: Variant, fallback: float) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value)
	return fallback


func _deep_merge(base: Dictionary, override: Dictionary) -> Dictionary:
	for key in override.keys():
		var override_value: Variant = override[key]
		if (
			base.has(key)
			and typeof(base[key]) == TYPE_DICTIONARY
			and typeof(override_value) == TYPE_DICTIONARY
		):
			base[key] = _deep_merge(base[key], override_value)
		else:
			base[key] = _copy_variant(override_value)
	return base


func _copy_variant(value: Variant) -> Variant:
	if typeof(value) == TYPE_DICTIONARY or typeof(value) == TYPE_ARRAY:
		return value.duplicate(true)
	return value
