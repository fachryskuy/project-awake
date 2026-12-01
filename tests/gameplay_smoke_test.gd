extends SceneTree

# Run with: godot --headless --path . --script res://tests/gameplay_smoke_test.gd
# GameManager is looked up dynamically because --script files compile before autoload globals exist.
const TYPING_SCENE := preload("res://typing_system/TypingSystem.tscn")
const SCHEDULER_SCENE := preload("res://typing_system/RequestScheduler.tscn")
const BREATHING_SCENE := preload("res://breathing_system/BreathingSystem.tscn")
const MAIN_SCENE := "res://Scene/main.tscn"

var _checks := 0
var _failures: Array[String] = []
var _game_manager: Node


func _initialize() -> void:
	_game_manager = root.get_node("GameManager")
	_run_tests()


func _run_tests() -> void:
	await process_frame
	print("== Game state ==")
	_test_game_state()

	print("== Eye mechanic ==")
	_test_eye()

	print("== Breathing ==")
	await _test_breathing()

	print("== Typing ==")
	await _test_typing()

	print("== Request scheduler ==")
	await _test_scheduler()

	print("== Main scene integration ==")
	await _test_main_integration()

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


func _test_game_state() -> void:
	_game_manager.start_game()
	_check(_game_manager.is_playing(), "start_game enters PLAYING")
	_check(not paused, "start_game unpauses the tree")

	_check(_game_manager.pause_game(), "pause_game succeeds from PLAYING")
	_check(_game_manager.is_paused(), "pause_game enters PAUSED")
	_check(paused, "pause_game pauses the tree")
	_check(not _game_manager.pause_game(), "pause_game is ignored while paused")
	_check(_game_manager.resume_game(), "resume_game succeeds from PAUSED")
	_check(_game_manager.is_playing(), "resume_game restores PLAYING")
	_check(not paused, "resume_game unpauses the tree")

	_game_manager.game_over()
	_check(_game_manager.is_game_over(), "game_over enters GAME_OVER")
	_check(paused, "game_over pauses the tree")
	_check(not _game_manager.resume_game(), "resume_game is ignored during GAME_OVER")

	_game_manager.restart_game()
	_check(_game_manager.is_transitioning(), "restart_game enters TRANSITION")
	_check(not paused, "restart_game unpauses the tree")

	_game_manager.start_game()
	_check(_game_manager.is_playing(), "start_game recovers from TRANSITION")
	_check(not paused, "state reset leaves the tree running")


func _test_eye() -> void:
	var eye := EyeMechanic.new()
	eye.set_process(false)
	root.add_child(eye)

	eye.opening = 1.0
	eye.dryness = 0.0
	eye._process(1.0)
	_check(is_equal_approx(eye.dryness, 5.0), "open eye builds dryness over time")

	eye._set_opening(0.0)
	_check(eye.dryness == 0.0, "closing an eye resets dryness to zero")

	eye._dragging = true
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	eye._input(release)
	_check(not eye._dragging, "mouse release outside the eye stops dragging")

	eye._dragging = true
	_game_manager.pause_game()
	_check(not eye._dragging, "pausing cancels an eye drag")
	var paused_dryness := eye.dryness
	eye.opening = 1.0
	eye._process(1.0)
	_check(eye.dryness == paused_dryness, "paused eye does not accumulate dryness")
	_game_manager.resume_game()

	eye.free()


func _test_breathing() -> void:
	var breathing: BreathingSystem = BREATHING_SCENE.instantiate()
	root.add_child(breathing)
	await _wait_frames(2)

	_check(breathing.running, "breathing auto-starts")
	var oxygen_before := breathing.oxygen
	breathing.apply_damage(10.0)
	_check(breathing.oxygen < oxygen_before, "breathing damage lowers oxygen")

	breathing.choke_enabled = false
	breathing.trigger_choke()
	_check(breathing._choke_active, "trigger_choke starts a choke")
	breathing._finish_choke(true)
	_check(not breathing._choke_active, "choke resolves")

	breathing.reset()
	_check(breathing.oxygen == breathing.starting_oxygen, "reset restores starting oxygen")
	_check(breathing.running, "reset restarts breathing")

	_game_manager.pause_game()
	var paused_oxygen := breathing.oxygen
	await _wait_frames(10)
	_check(breathing.oxygen == paused_oxygen, "breathing timer stops while paused")
	_game_manager.resume_game()
	await _wait_frames(30)
	_check(breathing.oxygen < paused_oxygen, "breathing timer resumes after pause")

	breathing.free()


func _test_typing() -> void:
	var typing: TypingSystem = TYPING_SCENE.instantiate()
	root.add_child(typing)
	typing.set_process(false)

	var result := {"success": 0, "reason": ""}
	typing.request_succeeded.connect(
		func(_index: int) -> void: result["success"] = int(result["success"]) + 1
	)
	typing.request_failed.connect(
		func(_index: int, reason: String) -> void: result["reason"] = reason
	)

	var text := str(FoodRequests.REQUESTS[0].get("text", ""))
	typing.max_mistakes = 3
	_check(typing.start_request(0), "typing starts a valid request")
	for index in range(text.length()):
		typing._handle_character(text[index])
	_check(int(result["success"]) == 1, "typing emits success after the full text")
	_check(typing.get_state_name() == "result", "typing enters RESULT after success")
	typing._hide_and_idle()

	result["success"] = 0
	result["reason"] = ""
	var wrong := "z" if text[0] != "z" else "y"
	_check(typing.start_request(1), "typing starts a second request")
	typing._handle_character(wrong)
	typing._handle_character(wrong)
	_check(typing.get_state_name() == "typing", "typing stays active below the mistake limit")
	typing._handle_character(wrong)
	_check(str(result["reason"]) == "too_many_mistakes", "typing fails exactly at max_mistakes")
	_check(typing.get_mistakes() == 3, "typing records exactly max_mistakes")
	typing._hide_and_idle()

	typing.max_mistakes = 0
	result["reason"] = ""
	typing.start_request(2)
	typing._handle_character(wrong)
	_check(str(result["reason"]) == "too_many_mistakes", "max_mistakes 0 fails on the first mistake")
	typing._hide_and_idle()

	typing.max_mistakes = 3
	result["reason"] = ""
	typing.start_request(3)
	typing._process(typing.get_time_total() + 0.1)
	_check(str(result["reason"]) == "timeout", "typing fails on timeout")
	typing._hide_and_idle()

	_game_manager.pause_game()
	var paused_time := typing.get_time_left()
	typing._process(1.0)
	_check(typing.get_time_left() == paused_time, "typing timer stops while paused")
	_check(not typing.start_request(4), "typing rejects a request while paused")
	_game_manager.resume_game()

	typing.free()


func _test_scheduler() -> void:
	var typing: TypingSystem = TYPING_SCENE.instantiate()
	root.add_child(typing)
	typing.set_process(false)

	var scheduler: RequestScheduler = SCHEDULER_SCENE.instantiate()
	scheduler.typing_system = typing
	root.add_child(scheduler)

	var previous_index := -1
	var consecutive_repeats := 0
	for index in range(500):
		scheduler._choose_next_request()
		var chosen := scheduler.get_next_index()
		if previous_index >= 0 and chosen == previous_index:
			consecutive_repeats += 1
		previous_index = chosen
	_check(consecutive_repeats == 0, "scheduler avoids consecutive duplicate requests")

	scheduler.repeat_food_on_fail = true
	scheduler._next_request_index = 2
	scheduler._on_request_failed(2, "timeout")
	_check(scheduler.get_next_index() == 2, "failed request repeats when repeat_food_on_fail is true")

	scheduler.repeat_food_on_fail = false
	scheduler._on_request_failed(2, "timeout")
	_check(scheduler.get_next_index() != 2, "failed request changes when repeat_food_on_fail is false")

	scheduler._next_request_index = 3
	scheduler._on_request_succeeded(3)
	_check(scheduler.get_next_index() != 3, "successful request is not selected again immediately")

	scheduler.first_request_delay_seconds = 0.0
	scheduler.min_interval_seconds = 0.1
	scheduler.max_interval_seconds = 0.2
	scheduler.start()
	_check(scheduler.is_running(), "scheduler starts")
	_check(scheduler.get_next_index() >= 0, "scheduler picks a valid request")
	scheduler._process(0.01)
	_check(typing.is_active(), "scheduler starts a request when the interval elapses")

	typing._hide_and_idle()
	var wait := scheduler.get_time_until_next()
	_check(wait >= 0.1 and wait <= 0.2, "scheduler uses configured interval range")

	scheduler.set_paused(true)
	var paused_wait := scheduler.get_time_until_next()
	scheduler._process(1.0)
	_check(scheduler.get_time_until_next() == paused_wait, "scheduler pause freezes its countdown")
	scheduler.set_paused(false)
	scheduler._process(1.0)
	_check(typing.is_active(), "scheduler resumes its countdown after unpause")

	typing.cancel_request()
	var tree_paused_wait := scheduler.get_time_until_next()
	_game_manager.pause_game()
	scheduler._process(1.0)
	_check(scheduler.get_time_until_next() == tree_paused_wait, "game pause freezes scheduler")
	_game_manager.resume_game()
	scheduler._process(1.0)
	_check(typing.is_active(), "game resume allows scheduler to continue")

	scheduler.stop()
	typing.cancel_request()
	scheduler.free()
	typing.free()


func _test_main_integration() -> void:
	_game_manager.start_game()
	var change_error := change_scene_to_file(MAIN_SCENE)
	_check(change_error == OK, "main scene change request succeeds")
	await _wait_frames(3)
	var main := current_scene
	_check(main != null and main.name == "MAIN", "main scene loads")

	var breathing: BreathingSystem = main.get_node("BreathingHUD")
	var typing: TypingSystem = main.get_node("TypingSystem")
	var scheduler: RequestScheduler = main.get_node("RequestScheduler")
	var overlay: Control = main.get_node("GameOverOverlay")
	await _wait_frames(2)

	_check(_game_manager.is_playing(), "main scene starts in PLAYING")
	_check(not paused, "main scene is unpaused")
	_check(scheduler.is_running(), "main scene starts the scheduler")
	_check(breathing.running, "main scene starts breathing")
	_check(not overlay.visible, "game over overlay starts hidden")

	scheduler.stop()
	scheduler.first_request_delay_seconds = 0.0
	scheduler.start()
	await _wait_frames(5)
	_check(typing.is_active(), "main scheduler starts a request through normal processing")
	typing.cancel_request()

	var pause_key := InputEventKey.new()
	pause_key.physical_keycode = KEY_P
	pause_key.pressed = true
	_check(typing.start_request(0), "typing can start for the pause-key check")
	_game_manager._unhandled_key_input(pause_key)
	_check(_game_manager.is_playing(), "P stays typeable while a request is active")
	typing.cancel_request()
	_game_manager._unhandled_key_input(pause_key)
	_check(_game_manager.is_paused() and paused, "P pauses gameplay")
	_game_manager._unhandled_key_input(pause_key)
	_check(_game_manager.is_playing() and not paused, "P resumes gameplay")

	breathing.apply_damage(9999.0)
	_check(_game_manager.is_game_over(), "oxygen depletion enters GAME_OVER")
	_check(paused, "game over pauses the tree")
	_check(not scheduler.is_running(), "game over stops the scheduler")
	_check(not typing.is_active(), "game over stops typing")
	_check(not breathing.running, "game over stops breathing")
	_check(overlay.visible, "game over overlay becomes visible")
	_check(not breathing.visible, "breathing HUD hides on game over")

	var old_main := main
	main._on_retry_pressed()
	_check(_game_manager.is_transitioning(), "retry enters TRANSITION")
	_check(not paused, "retry unpauses before reloading")
	for _index in range(120):
		await process_frame
		if current_scene != null and current_scene != old_main and current_scene.name == "MAIN":
			break
	main = current_scene
	_check(main != null and main != old_main, "retry reloads the main scene")
	_check(_game_manager.is_playing(), "retry returns to PLAYING")
	_check(not paused, "retry leaves the tree unpaused")

	breathing = main.get_node("BreathingHUD")
	typing = main.get_node("TypingSystem")
	scheduler = main.get_node("RequestScheduler")
	overlay = main.get_node("GameOverOverlay")
	var score_label: Label = main.get_node("ScoreLabel")
	await _wait_frames(2)
	_check(score_label.text == "SCORE 0", "retry resets the score")
	_check(scheduler.is_running(), "retry restarts the scheduler")
	_check(breathing.running, "retry restarts breathing")
	_check(not overlay.visible, "retry hides the game over overlay")

	breathing.apply_damage(9999.0)
	main._on_menu_pressed()
	_check(_game_manager.is_transitioning(), "menu enters TRANSITION")
	_check(not paused, "menu unpauses before changing scene")
	for _index in range(120):
		await process_frame
		if current_scene != null and current_scene.name == "MainMenu":
			break
	main = current_scene
	_check(main != null and main.name == "MainMenu", "menu returns to the main menu")
	_check(get_first_node_in_group("typing_system") == null, "menu leaves no typing system")
	_check(main.find_children("*", "BreathingSystem", true, false).is_empty(), "menu leaves no breathing system")
	_check(main.find_children("*", "RequestScheduler", true, false).is_empty(), "menu leaves no scheduler")
	_check(not paused, "menu leaves the tree unpaused")
