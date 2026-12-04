extends SceneTree

# Run with: godot --headless --path . --script res://tests/save_system_test.gd
const MENU_SCENE := "res://Scene/main_menu.tscn"
const MAIN_SCENE := "res://Scene/main.tscn"
const DIRECTOR_SCRIPT := preload("res://Script/DifficultyDirector.gd")
const HEALTH_SCRIPT := preload("res://Script/HealthSystem.gd")
const TYPING_SCENE := preload("res://typing_system/TypingSystem.tscn")
const SCHEDULER_SCENE := preload("res://typing_system/RequestScheduler.tscn")

var _checks := 0
var _failures: Array[String] = []
var _manager: Node
var _game_manager: Node
var _roots: Array[String] = []


func _initialize() -> void:
	_manager = root.get_node("SaveManager")
	_game_manager = root.get_node("GameManager")
	_run_tests()


func _run_tests() -> void:
	await process_frame

	print("== Single save: paths and empty state ==")
	_test_empty_state()

	print("== Single save: creation and difficulty storage ==")
	_test_creation_and_difficulties()

	print("== Single save: snapshot persistence ==")
	_test_snapshot_persistence()

	print("== Single save: overwrite keeps profile ==")
	_test_overwrite_preserves_profile()

	print("== Single save: delete keeps profile ==")
	_test_delete_preserves_profile()

	print("== Single save: backup recovery ==")
	_test_backup_recovery()

	print("== Single save: invalid saves and temp recovery ==")
	_test_invalid_saves_and_temp_recovery()

	print("== Single save: game-over lifecycle ==")
	_test_game_over_lifecycle()

	print("== Single save: story API ==")
	_test_story_api()

	print("== Single save: main menu & overwrite UI flow ==")
	await _test_main_menu_and_overwrite_ui()

	print("== Single save: system serialization ==")
	_test_system_serialization()

	print("== Single save: Continue and main-scene continuity ==")
	await _test_continue_and_main_continuity()

	print("RESULT: %d checks, %d failures" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL CHECKS PASSED")
	else:
		for failure in _failures:
			printerr("FAILED: " + failure)
	_cleanup_roots()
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


func _fresh_root(name: String) -> String:
	var path := "user://save_tests/%s_%d_%d" % [name, Time.get_ticks_msec(), randi()]
	_roots.append(path)
	_manager.set_storage_root_for_testing(path)
	_game_manager.start_game()
	return path


func _read_campaign() -> Dictionary:
	return _manager.get_campaign_data()


func _write_json(path: String, data: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _sample_snapshot(score: int = 120, hp: float = 55.0, oxygen: float = 42.0) -> Dictionary:
	var text := str(FoodRequests.REQUESTS[0].get("text", ""))
	var typing_state := {
		"state": "typing",
		"index": 0,
		"text": text,
		"typed_count": mini(2, text.length()),
		"mistakes": 1,
		"time_total": 20.0,
		"time_left": 15.0,
		"result_left": 0.0,
		"last_wrong": false,
	}
	return {
		"status": "active",
		"hp": hp,
		"max_hp": 100.0,
		"oxygen": oxygen,
		"max_oxygen": 100.0,
		"score": score,
		"survival_time": 75.0,
		"adaptive_difficulty_state": {
			"difficulty": 0.35,
			"survival_time": 75.0,
			"adaptive_offset": 0.1,
			"phase": 1,
			"results": [true, true],
			"total_successes": 2,
			"hp_ratio": hp / 100.0,
			"oxygen_ratio": oxygen / 100.0,
		},
		"gameplay_state": {
			"score_time_accumulator": 0.4,
			"typing_drain_active": true,
			"health": {
				"health": hp,
				"oxygen_depleted": false,
				"eye_dryness": 0.25,
				"depleted": false,
			},
			"breathing": {
				"oxygen": oxygen,
				"drain_multiplier": 1.0,
				"refill_multiplier": 1.0,
			},
			"eyes": [
				{"opening": 1.0, "dryness": 25.0},
				{"opening": 0.7, "dryness": 10.0},
			],
			"typing": typing_state,
			"scheduler": {
				"running": true,
				"paused": false,
				"wait_left": 0.0,
				"next_request_index": 1,
				"successes": 1,
				"interval_multiplier": 1.0,
				"recovery_multiplier": 1.0,
				"last_request_failed": false,
			},
		},
	}


func _test_empty_state() -> void:
	_fresh_root("empty")
	var summary: Dictionary = _manager.get_campaign_summary()
	_check(str(summary["status"]) == "empty", "campaign save starts empty")
	_check(not bool(summary["can_continue"]), "empty campaign cannot be continued")
	_check(not bool(summary["has_existing_save"]), "empty campaign reports no existing save")
	_check(not _manager.can_continue(), "can_continue() returns false without a save")
	_check(not bool(_manager.prepare_continue()["ok"]), "prepare_continue fails without a save")
	_check(not bool(_manager.create_new_game("impossible")["ok"]), "new game rejects unknown difficulty")
	_check(_manager.get_profile()["total_runs"] == 0, "fresh profile has no runs")


func _test_creation_and_difficulties() -> void:
	for difficulty in ["easy", "normal", "hard"]:
		_fresh_root("create_" + difficulty)
		var created: Dictionary = _manager.create_new_game(difficulty)
		_check(bool(created["ok"]), "new game creates campaign for %s" % difficulty)
		_check(str(created["mode"]) == "new_run", "new game starts a fresh run (%s)" % difficulty)
		_check(FileAccess.file_exists(_manager.get_campaign_path()), "campaign_save.json exists (%s)" % difficulty)
		var summary: Dictionary = _manager.get_campaign_summary()
		_check(str(summary["base_difficulty"]) == difficulty, "campaign stores %s difficulty" % difficulty)
		_check(str(summary["difficulty_name"]) == difficulty.to_upper(), "summary exposes %s name" % difficulty)
		_check(_manager.can_continue(), "campaign can be continued after creation (%s)" % difficulty)

		var loaded: Dictionary = _manager.prepare_continue()
		_check(bool(loaded["ok"]), "Continue loads %s campaign" % difficulty)
		_check(
			str(loaded["data"]["campaign"]["base_difficulty"]) == difficulty,
			"Continue restores %s base difficulty" % difficulty
		)


func _test_snapshot_persistence() -> void:
	_fresh_root("snapshot")
	_manager.create_new_game("normal")
	_manager.begin_run_session()
	_check(_manager.save_run(_sample_snapshot(321, 66.0, 51.0)), "active snapshot saves")
	_check(_manager.save_count == 1, "save count increments once")
	_check(not FileAccess.file_exists(_manager.get_campaign_temp_path()), "atomic save leaves no temp file")

	var data: Dictionary = _read_campaign()["data"]
	_check(int(data["run"]["score"]) == 321, "score round-trips")
	_check(is_equal_approx(float(data["run"]["hp"]), 66.0), "HP round-trips")
	_check(is_equal_approx(float(data["run"]["oxygen"]), 51.0), "oxygen round-trips")
	_check(
		int(data["run"]["gameplay_state"]["typing"]["typed_count"]) == 2,
		"typing progress round-trips"
	)
	_check(
		is_equal_approx(float(data["run"]["adaptive_difficulty_state"]["difficulty"]), 0.35),
		"adaptive difficulty round-trips"
	)
	var summary: Dictionary = _manager.get_campaign_summary()
	_check(int(summary["score"]) == 321, "campaign summary exposes the saved score")
	_check(bool(summary["has_active_run"]), "saved run is marked active")
	_check(int(_manager.get_profile()["best_score"]) >= 321, "profile best score updates")
	_manager.end_run_session()
	_check(_manager.delete_campaign_save(), "campaign save can be deleted after session ends")
	_check(_manager.delete_campaign_save(), "deleting an empty campaign save is harmless")


func _test_overwrite_preserves_profile() -> void:
	_fresh_root("overwrite")
	_manager.create_new_game("normal")
	_manager.begin_run_session()
	_manager.save_run(_sample_snapshot(500, 80.0, 80.0))
	_manager.end_run_session()
	var profile_before: Dictionary = _manager.get_profile()
	_check(int(profile_before["best_score"]) == 500, "profile stores the best score before overwrite")

	var overwrite: Dictionary = _manager.create_new_game("hard")
	_check(bool(overwrite["ok"]), "campaign can be overwritten by a confirmed new game")
	_check(str(_manager.get_campaign_summary()["difficulty_name"]) == "HARD", "overwrite uses the new difficulty")
	_check(int(_manager.get_campaign_summary()["score"]) == 0, "overwrite starts a fresh run")
	var profile_after: Dictionary = _manager.get_profile()
	_check(int(profile_after["best_score"]) == 500, "overwriting keeps the global best score")
	_check(int(profile_after["total_runs"]) == 2, "overwriting counts a new run")


func _test_delete_preserves_profile() -> void:
	_fresh_root("delete")
	_manager.create_new_game("normal")
	_manager.begin_run_session()
	_manager.save_run(_sample_snapshot(444, 70.0, 70.0))
	_manager.end_run_session()
	_check(_manager.delete_campaign_save(), "campaign delete succeeds")
	_check(str(_manager.get_campaign_summary()["status"]) == "empty", "deleted campaign reads empty")
	_check(int(_manager.get_profile()["best_score"]) == 444, "deleting campaign keeps the global best score")


func _test_backup_recovery() -> void:
	_fresh_root("backup")
	_manager.create_new_game("normal")
	_manager.begin_run_session()
	_manager.save_run(_sample_snapshot(111, 90.0, 90.0))
	_manager.save_run(_sample_snapshot(222, 80.0, 80.0))
	_manager.end_run_session()
	_check(FileAccess.file_exists(_manager.get_campaign_backup_path()), "the previous save is kept as campaign_save.bak")

	_write_text(_manager.get_campaign_path(), "{ not valid json")
	var summary: Dictionary = _manager.get_campaign_summary()
	_check(str(summary["status"]) == "recovered", "a corrupt main file is recovered from backup")
	_check(bool(summary["can_continue"]), "recovered save can be continued")
	_check(int(summary["score"]) == 111, "recovery uses the last known good backup")
	var loaded: Dictionary = _manager.prepare_continue()
	_check(bool(loaded["ok"]), "recovered campaign continues")
	_check(str(loaded["mode"]) == "resume", "recovered active run resumes")
	_check(int(_manager.get_campaign_summary()["score"]) == 111, "recovered save is written back healthy")
	_check(not FileAccess.file_exists(_manager.get_campaign_temp_path()), "recovery leaves no temp file")
	var corrupt_files := _find_files(_manager.storage_root, "campaign_save.json.corrupt-")
	_check(not corrupt_files.is_empty(), "the unreadable original is preserved")


func _test_invalid_saves_and_temp_recovery() -> void:
	var root_path := _fresh_root("invalid")
	_manager.create_new_game("normal")
	var valid: Dictionary = _read_campaign()["data"]

	_write_text(_manager.get_campaign_path(), "{ broken")
	var invalid: Dictionary = _manager.get_campaign_summary()
	_check(str(invalid["status"]) == "invalid", "unreadable save is reported invalid")
	_check(not bool(invalid["can_continue"]), "invalid save cannot be continued")
	_check(bool(invalid["has_existing_save"]), "invalid save is still detected as an existing file")
	_check(not str(invalid["error"]).is_empty(), "invalid save reports a descriptive error")
	_check(not bool(_manager.prepare_continue()["ok"]), "continuing an invalid save fails safely")
	_check(FileAccess.file_exists(_manager.get_campaign_path()), "failed Continue does not delete or overwrite corrupt save")

	# A valid temp file from an interrupted atomic write is recoverable.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_manager.get_campaign_path()))
	_write_json(_manager.get_campaign_temp_path(), valid)
	var temp_summary: Dictionary = _manager.get_campaign_summary()
	_check(str(temp_summary["status"]) == "recovered", "a valid temp file is recovered")
	_check(str(temp_summary["error"]).contains("temporary"), "temp recovery explains its source")

	var future := valid.duplicate(true)
	future["save_version"] = 99
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_manager.get_campaign_temp_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_manager.get_campaign_backup_path()))
	_write_json(_manager.get_campaign_path(), future)
	_check(str(_manager.get_campaign_summary()["status"]) == "invalid", "unsupported save version is rejected")

	var future_field := valid.duplicate(true)
	future_field["future_field"] = {"value": 7}
	_write_json(_manager.get_campaign_path(), future_field)
	var preserved: Dictionary = _read_campaign()["data"]
	_check(
		preserved.has("future_field") and int(preserved["future_field"]["value"]) == 7,
		"unknown save fields are preserved"
	)
	_check(not str(root_path).is_empty(), "invalid-save test uses isolated storage")


func _test_game_over_lifecycle() -> void:
	_fresh_root("lifecycle")
	_manager.create_new_game("hard")
	_manager.set_story_flag("met_doctor", true)
	_manager.save_campaign()
	_manager.begin_run_session()
	var snapshot := _sample_snapshot(120, 0.0, 35.0)
	_check(_manager.finish_run(snapshot), "game over snapshot is saved")
	_check(not _manager.is_run_session_active(), "game over ends the run session")
	var summary: Dictionary = _manager.get_campaign_summary()
	_check(str(summary["run_status"]) == "game_over", "campaign records game over")
	_check(not bool(summary["has_active_run"]), "game over is not an active run")
	_check(bool(summary["can_continue"]), "campaign remains continuable after game over")
	var data: Dictionary = _read_campaign()["data"]
	_check(data["campaign"]["story_flags"]["met_doctor"] == true, "game over preserves the campaign story")
	_check(int(data["statistics"]["total_runs"]) == 1, "game over does not add another run")

	var loaded: Dictionary = _manager.prepare_continue()
	_check(bool(loaded["ok"]), "Continue succeeds after game over")
	_check(str(loaded["mode"]) == "new_run", "Continue after game over starts a fresh run instead of resuming a dead run")
	var reloaded: Dictionary = _read_campaign()["data"]
	_check(str(reloaded["run"]["status"]) == "active", "continued campaign has a fresh active run")
	_check(is_equal_approx(float(reloaded["run"]["hp"]), 100.0), "continued run restores full HP")
	_check(reloaded["campaign"]["base_difficulty"] == "hard", "Continue preserves campaign difficulty")
	_check(reloaded["campaign"]["story_flags"]["met_doctor"] == true, "new run preserves campaign story")
	_check(int(reloaded["statistics"]["total_runs"]) == 2, "continuing after a dead run counts a new run")


func _test_story_api() -> void:
	_fresh_root("story")
	_manager.create_new_game("hard")
	_check(_manager.set_story_flag("found_key", true), "story flags can be set")
	_check(_manager.set_story_progress("chapter_1", "started"), "story progress can be set")
	_check(_manager.set_dialogue_choice("doctor", "trust"), "dialogue choices can be set")
	_check(_manager.unlock_content("gallery_01"), "content can be unlocked")
	_check(_manager.complete_story_event("event_intro"), "story events can be completed")
	_check(_manager.set_current_checkpoint({"chapter": 1, "node": "clinic"}), "checkpoint can be set")
	_check(_manager.get_story_flag("found_key") == true, "story flags read back")
	_check(_manager.get_story_progress("chapter_1") == "started", "story progress reads back")
	_check(_manager.get_dialogue_choice("doctor") == "trust", "dialogue choice reads back")
	_check(_manager.is_content_unlocked("gallery_01"), "unlocked content reads back")
	_check(_manager.is_story_event_completed("event_intro"), "completed event reads back")
	_check(_manager.get_current_checkpoint({"chapter": 0})["node"] == "clinic", "checkpoint reads back")
	_check(_manager.save_campaign(), "campaign changes can be saved")

	var campaign: Dictionary = _read_campaign()["data"]["campaign"]
	_check(campaign["story_flags"]["found_key"] == true, "saved story flag persists")
	_check(campaign["dialogue_choices"]["doctor"] == "trust", "saved dialogue choice persists")
	_check((campaign["unlocked_content"] as Array).has("gallery_01"), "saved unlock persists")
	_check(str(_manager.get_campaign_summary()["story_summary"]).contains("chapter_1"), "summary shows story progress")
	var profile: Dictionary = _manager.get_profile()
	_check(
		not profile.has("story_flags") and not profile.has("campaign"),
		"story data never leaks into the global profile"
	)


func _test_main_menu_and_overwrite_ui() -> void:
	# Test A: First-time player without an existing save
	_fresh_root("menu_empty")
	var error := change_scene_to_file(MENU_SCENE)
	_check(error == OK, "first-time player loads main menu")
	await _wait_frames(3)
	var menu := current_scene
	var vbox := menu.find_child("VBoxContainer", true, false) as VBoxContainer
	var button_count := 0
	if vbox != null:
		for child in vbox.get_children():
			if child is BaseButton:
				button_count += 1
	_check(button_count == 4, "main menu contains exactly 4 buttons")
	var new_btn := menu.find_child("New_Game_Button", true, false) as TextureButton
	var cont_btn := menu.find_child("Continue_Button", true, false) as TextureButton
	var opt_btn := menu.find_child("Option_Button", true, false) as TextureButton
	var quit_btn := menu.find_child("Quit_Button", true, false) as TextureButton
	_check(new_btn != null and cont_btn != null and opt_btn != null and quit_btn != null, "all 4 expected menu buttons exist")
	_check(cont_btn != null and cont_btn.disabled, "Continue is disabled when no save exists")

	# Test C: Existing campaign overwrite flow + Cancel + Back from difficulty
	_manager.create_new_game("normal")
	_manager.begin_run_session()
	_manager.save_run(_sample_snapshot(777, 88.0, 88.0))
	_manager.end_run_session()
	menu.call("refresh_save_state")
	await _wait_frames(1)
	_check(not cont_btn.disabled, "Continue is enabled when a valid save exists")

	var overlay := menu.find_child("ConfirmOverlay", true, false) as Control
	_check(overlay != null and not overlay.visible, "overwrite confirmation starts hidden")
	new_btn.pressed.emit()
	await _wait_frames(1)
	_check(overlay != null and overlay.visible, "New Game shows overwrite confirmation when a save exists")
	_check(int(_manager.get_campaign_summary()["score"]) == 777, "showing overwrite confirmation leaves save untouched")

	var cancel_btn := menu.find_child("CancelConfirmButton", true, false) as Button
	cancel_btn.pressed.emit()
	await _wait_frames(1)
	_check(not overlay.visible, "Cancel closes overwrite confirmation")
	_check(int(_manager.get_campaign_summary()["score"]) == 777, "Cancel keeps the previous save untouched")

	# Confirm overwrite -> proceeds to difficulty select WITHOUT overwriting yet
	new_btn.pressed.emit()
	await _wait_frames(1)
	var confirm_btn := menu.find_child("ConfirmOverwriteButton", true, false) as Button
	confirm_btn.pressed.emit()
	await _wait_frames(3)
	var diff_select := current_scene
	_check(diff_select != null and diff_select.name == "DifficultySelect", "Confirming overwrite opens difficulty selection")
	_check(int(_manager.get_campaign_summary()["score"]) == 777, "confirming overwrite does not destroy save before campaign starts")
	_check(str(_manager.get_campaign_summary()["base_difficulty"]) == "normal", "old difficulty remains intact during difficulty selection")

	# Back out of difficulty selection -> previous save must remain intact
	diff_select.call("_on_back_button_pressed")
	await _wait_frames(3)
	_check(current_scene != null and current_scene.name == "MainMenu", "backing out of difficulty selection returns to main menu")
	_check(int(_manager.get_campaign_summary()["score"]) == 777, "backing out of difficulty selection preserves old save")
	_check(str(_manager.get_campaign_summary()["base_difficulty"]) == "normal", "backing out preserves old difficulty")

	# Now go through Confirm -> select Easy -> Start -> old save replaced only when campaign starts
	menu = current_scene
	new_btn = menu.find_child("New_Game_Button", true, false) as TextureButton
	new_btn.pressed.emit()
	await _wait_frames(1)
	confirm_btn = menu.find_child("ConfirmOverwriteButton", true, false) as Button
	confirm_btn.pressed.emit()
	await _wait_frames(3)
	diff_select = current_scene
	diff_select.call("select_difficulty", "easy")
	diff_select.call("_on_start_button_pressed")
	await _wait_frames(30)
	var main := current_scene
	_check(main != null and main.name == "MAIN", "selecting Easy and pressing Start enters gameplay")
	if main != null:
		var director: DifficultyDirector = main.get_node("DifficultyDirector")
		_check(director.get_base_difficulty() == "easy", "new campaign applies new difficulty Easy")
		_check(is_equal_approx(director.get_adaptive_level(), 0.0), "new campaign resets adaptive difficulty")
		_check(int(_manager.get_campaign_summary()["score"]) == 0, "new campaign replaces old score")
		_check(str(_manager.get_campaign_summary()["base_difficulty"]) == "easy", "saved campaign now stores Easy")
		main.queue_free()
		current_scene = null
		_manager.end_run_session()
		await _wait_frames(1)

	# Corrupted save notice & disabled Continue on MainMenu
	_fresh_root("menu_corrupt")
	_write_text(_manager.get_campaign_path(), "{ corrupted json")
	change_scene_to_file(MENU_SCENE)
	await _wait_frames(3)
	menu = current_scene
	cont_btn = menu.find_child("Continue_Button", true, false) as TextureButton
	var status_label := menu.find_child("StatusLabel", true, false) as Label
	_check(cont_btn != null and cont_btn.disabled, "corrupted save disables Continue")
	_check(status_label != null and status_label.visible and status_label.text.contains("could not be loaded"), "corrupted save informs the player on main menu")
	_check(FileAccess.file_exists(_manager.get_campaign_path()), "corrupted save is not silently overwritten on menu load")
	menu.queue_free()
	current_scene = null
	await _wait_frames(1)


func _test_system_serialization() -> void:
	_game_manager.start_game()
	var director: DifficultyDirector = DIRECTOR_SCRIPT.new()
	director.early_game_duration = 10.0
	director.mid_game_duration = 10.0
	director.late_game_ramp_duration = 10.0
	director.difficulty_change_rate_per_second = 100.0
	director.adjustment_cooldown_seconds = 1.0
	root.add_child(director)
	director.set_base_difficulty("hard")
	director.start()
	director.set_process(false)
	director._process(12.0)
	director.update_vitals(0.4, 0.7)
	director.record_request_result(true)
	director.record_request_result(false)
	director.record_request_result(true)
	director._process(2.0)
	var director_state: Dictionary = director.get_save_state()

	var director_copy: DifficultyDirector = DIRECTOR_SCRIPT.new()
	root.add_child(director_copy)
	director_copy.set_base_difficulty("easy")
	director_copy.start()
	director_copy.set_process(false)
	director_copy.restore_save_state(director_state)
	_check(
		is_equal_approx(director_copy.get_adaptive_difficulty_score(), director.get_adaptive_difficulty_score()),
		"difficulty adaptive score restores"
	)
	_check(
		is_equal_approx(director_copy.get_survival_time(), director.get_survival_time()),
		"difficulty survival time restores"
	)
	_check(director_copy.get_phase() == director.get_phase(), "difficulty phase restores")
	_check(
		is_equal_approx(director_copy.get_adaptive_offset(), director.get_adaptive_offset()),
		"adaptive offset restores"
	)
	var original_state := director.get_save_state()
	var copy_state := director_copy.get_save_state()
	_check(
		int(copy_state["total_successes"]) == int(original_state["total_successes"]),
		"success history restores"
	)
	_check(
		int(copy_state["total_failures"]) == int(original_state["total_failures"]),
		"failure history restores"
	)
	_check(
		(copy_state["results"] as Array).size() == (original_state["results"] as Array).size(),
		"recent result window restores"
	)

	var eye := EyeMechanic.new()
	root.add_child(eye)
	eye._set_opening(0.8)
	eye.dryness = 37.0
	eye.set_dryness_multiplier(1.30)
	eye.set_recovery_multiplier(0.80)
	var eye_state := eye.get_save_state()
	var eye_copy := EyeMechanic.new()
	root.add_child(eye_copy)
	eye_copy.restore_save_state(eye_state)
	_check(is_equal_approx(eye_copy.opening, 0.8), "eye opening restores")
	_check(is_equal_approx(eye_copy.dryness, 37.0), "eye dryness restores")
	_check(is_equal_approx(eye_copy.get_dryness_multiplier(), 1.30), "eye dryness multiplier restores")
	_check(is_equal_approx(eye_copy.get_recovery_multiplier(), 0.80), "eye recovery multiplier restores")

	var health: HealthSystem = HEALTH_SCRIPT.new()
	root.add_child(health)
	health.start()
	health.set_process(false)
	health.health = 42.0
	health.oxygen_depleted = false
	health.eye_dryness = 0.9
	health.set_damage_multiplier(1.35)
	var health_state := health.get_save_state()
	var health_copy: HealthSystem = HEALTH_SCRIPT.new()
	root.add_child(health_copy)
	health_copy.start()
	health_copy.set_process(false)
	health_copy.restore_save_state(health_state)
	_check(is_equal_approx(health_copy.health, 42.0), "HP restores")
	_check(is_equal_approx(health_copy.eye_dryness, 0.9), "health eye dryness restores")
	_check(is_equal_approx(health_copy.get_damage_multiplier(), 1.35), "health damage multiplier restores")

	var typing: TypingSystem = TYPING_SCENE.instantiate()
	root.add_child(typing)
	typing.set_process(false)
	typing.start_request(0)
	var text := str(FoodRequests.REQUESTS[0].get("text", ""))
	typing._handle_character(text.substr(0, 1))
	var typing_state := typing.get_save_state()
	var typing_copy: TypingSystem = TYPING_SCENE.instantiate()
	root.add_child(typing_copy)
	typing_copy.set_process(false)
	typing_copy.restore_save_state(typing_state)
	_check(typing_copy.get_state_name() == "typing", "typing state restores")
	_check(typing_copy.get_typed_count() == 1, "typed progress restores")
	_check(typing_copy.get_time_left() > 0.0, "typing timer restores")

	var scheduler: RequestScheduler = SCHEDULER_SCENE.instantiate()
	scheduler.typing_system = typing_copy
	root.add_child(scheduler)
	scheduler.set_process(false)
	scheduler._running = true
	scheduler._wait_left = 7.5
	scheduler._next_request_index = 2
	scheduler._successes = 3
	scheduler.set_interval_multiplier(0.8)
	scheduler.set_recovery_multiplier(1.2)
	scheduler._last_request_failed = true
	var scheduler_state := scheduler.get_save_state()
	var scheduler_copy: RequestScheduler = SCHEDULER_SCENE.instantiate()
	scheduler_copy.typing_system = typing_copy
	root.add_child(scheduler_copy)
	scheduler_copy.set_process(false)
	_check(scheduler_copy.restore_save_state(scheduler_state), "scheduler state restores")
	_check(is_equal_approx(scheduler_copy.get_time_until_next(), 7.5), "scheduler countdown restores")
	_check(scheduler_copy.get_next_index() == 2, "scheduler next request restores")
	_check(scheduler_copy.get_success_count() == 3, "scheduler success count restores")
	_check(is_equal_approx(scheduler_copy.get_interval_multiplier(), 0.8), "scheduler interval restores")

	director.free()
	director_copy.free()
	eye.free()
	eye_copy.free()
	health.free()
	health_copy.free()
	typing.free()
	typing_copy.free()
	scheduler.free()
	scheduler_copy.free()


func _test_continue_and_main_continuity() -> void:
	_fresh_root("continuity")
	_manager.create_new_game("hard")
	_manager.set_story_flag("met_doctor", true)
	_manager.save_campaign()
	_manager.begin_run_session()
	_manager.save_run(_sample_snapshot())
	_manager.end_run_session()

	# Test B: Relaunch to Main Menu and click Continue directly without difficulty selection
	var menu_err := change_scene_to_file(MENU_SCENE)
	_check(menu_err == OK, "Continue test opens Main Menu")
	await _wait_frames(3)
	var menu := current_scene
	var cont_btn := menu.find_child("Continue_Button", true, false) as TextureButton
	_check(cont_btn != null and not cont_btn.disabled, "Continue button is enabled for saved campaign")
	cont_btn.pressed.emit()
	await _wait_frames(6)

	var main := current_scene
	_check(main != null and main.name == "MAIN", "Continue enters gameplay directly without difficulty selection")
	if main == null:
		return

	var health: HealthSystem = main.get_node("HealthSystem")
	var breathing: BreathingSystem = main.get_node("BreathingHUD")
	var typing: TypingSystem = main.get_node("TypingSystem")
	var scheduler: RequestScheduler = main.get_node("RequestScheduler")
	var director: DifficultyDirector = main.get_node("DifficultyDirector")
	var left_eye: EyeMechanic = main.get_node("EyeSplit/LeftEye")
	var right_eye: EyeMechanic = main.get_node("EyeSplit/RightEye")
	var score_label: Label = main.get_node("ScoreLabel")
	var overlay: Control = main.get_node("GameOverOverlay")

	_check(score_label.text == "SCORE 120", "score label restores the saved score")
	_check(is_equal_approx(health.health, 55.0), "main scene restores saved HP")
	_check(breathing.oxygen > 40.0 and breathing.oxygen <= 42.0, "main scene restores saved oxygen")
	_check(absf(left_eye.dryness - 25.0) < 1.0, "left eye dryness restores")
	_check(absf(right_eye.dryness - 10.0) < 1.0, "right eye dryness restores")
	_check(typing.is_active(), "typing request resumes after Continue")
	_check(typing.get_typed_count() == 2, "typing typed count resumes")
	_check(scheduler.is_running(), "request scheduler resumes after Continue")
	_check(scheduler.get_next_index() == 1, "scheduler keeps its queued request")
	_check(director.get_base_difficulty() == "hard", "Continue restores the campaign base difficulty (hard)")
	_check(director.get_phase() == 1, "adaptive phase resumes")
	_check(absf(director.get_adaptive_level() - 0.35) < 0.05, "adaptive difficulty resumes")
	_check(
		is_equal_approx(
			left_eye.get_dryness_multiplier(),
			director.get_effective_eye_dryness_accumulation_multiplier()
		)
		and is_equal_approx(
			right_eye.get_dryness_multiplier(),
			director.get_effective_eye_dryness_accumulation_multiplier()
		),
		"Continue restores effective eye dryness accumulation multiplier"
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
		"Continue restores effective eye dryness recovery multiplier"
	)
	_check(
		is_equal_approx(
			health.get_damage_multiplier(),
			director.get_effective_hp_damage_multiplier()
		),
		"Continue restores effective HP damage multiplier"
	)
	_check(not overlay.visible, "continued game starts with the game-over overlay hidden")
	_check(not breathing._holding, "Continue does not hold the breathing input")
	_check(not left_eye._dragging and not right_eye._dragging, "Continue clears eye dragging")

	var autosaved: Dictionary = _read_campaign()["data"]
	_check(int(autosaved["run"]["score"]) >= 120, "continued run autosaves immediately")
	_check(
		autosaved["campaign"]["story_flags"]["met_doctor"] == true,
		"autosave keeps campaign story flags"
	)

	health.apply_damage(health.max_health + 10.0)
	await _wait_frames(3)
	var game_over_summary: Dictionary = _manager.get_campaign_summary()
	_check(str(game_over_summary["run_status"]) == "game_over", "main scene records game over in campaign save")
	_check(not bool(game_over_summary["has_active_run"]), "death is not saved as an active run")
	var game_over_data: Dictionary = _read_campaign()["data"]
	_check(
		game_over_data["campaign"]["story_flags"]["met_doctor"] == true,
		"game over keeps campaign story flags"
	)

	var old_main := main
	main._on_retry_pressed()
	for _index in range(120):
		await process_frame
		if current_scene != null and current_scene != old_main and current_scene.name == "MAIN":
			break
	main = current_scene
	_check(main != null and main != old_main, "retry reloads gameplay")
	_check(_game_manager.is_playing(), "retry returns to playing")
	if main == null:
		return

	health = main.get_node("HealthSystem")
	typing = main.get_node("TypingSystem")
	director = main.get_node("DifficultyDirector")
	score_label = main.get_node("ScoreLabel")
	await _wait_frames(3)
	_check(score_label.text == "SCORE 0", "retry resets the score")
	_check(is_equal_approx(health.health, health.starting_health), "retry restores HP")
	_check(not typing.is_active(), "retry starts without a resumed request")
	_check(director.get_base_difficulty() == "hard", "retry keeps the campaign difficulty")
	var retry_data: Dictionary = _read_campaign()["data"]
	_check(str(retry_data["run"]["status"]) == "active", "retry starts a new active run")
	_check(retry_data["campaign"]["story_flags"]["met_doctor"] == true, "retry keeps campaign story")
	_check(int(retry_data["statistics"]["total_runs"]) == 2, "retry counts a new run")

	main._on_menu_pressed()
	for _index in range(120):
		await process_frame
		if current_scene != null and current_scene.name == "MainMenu":
			break
	_check(current_scene != null and current_scene.name == "MainMenu", "continuity test returns to the menu")
	_check(not _manager.is_run_session_active(), "returning to the menu ends the save session")
	var menu_cont := current_scene.find_child("Continue_Button", true, false) as TextureButton
	_check(menu_cont != null and not menu_cont.disabled, "Continue remains enabled after returning to menu")


func _find_files(directory: String, prefix: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return found
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var path := directory.path_join(entry)
		if dir.current_is_dir():
			found.append_array(_find_files(path, prefix))
		elif entry.begins_with(prefix):
			found.append(path)
		entry = dir.get_next()
	dir.list_dir_end()
	return found


func _cleanup_roots() -> void:
	for path in _roots:
		_remove_tree(ProjectSettings.globalize_path(path))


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
