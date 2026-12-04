extends SceneTree

# Run with: godot --headless --path . --script res://tests/gameplay_smoke_test.gd
# GameManager is looked up dynamically because --script files compile before autoload globals exist.
const TYPING_SCENE := preload("res://typing_system/TypingSystem.tscn")
const SCHEDULER_SCENE := preload("res://typing_system/RequestScheduler.tscn")
const BREATHING_SCENE := preload("res://breathing_system/CompactBreathingHUD.tscn")
const HEALTH_SCRIPT := preload("res://Script/HealthSystem.gd")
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

	print("== Health ==")
	_test_health()

	print("== Breathing ==")
	await _test_breathing()

	print("== Typing ==")
	await _test_typing()

	print("== Request scheduler ==")
	await _test_scheduler()

	print("== Main scene integration ==")
	await _test_main_integration()

	print("== Eating ==")
	await _test_eating()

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


func _set_key_pressed(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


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

	eye.dryness = 0.0
	eye.set_dryness_multiplier(0.75)
	eye._process(1.0)
	_check(is_equal_approx(eye.dryness, 3.75), "easy dryness multiplier slows dryness accumulation")

	eye.dryness = 0.0
	eye.set_dryness_multiplier(1.30)
	eye._process(1.0)
	_check(is_equal_approx(eye.dryness, 6.50), "hard dryness multiplier accelerates dryness accumulation")

	eye.dryness = 0.0
	for _step in range(60):
		eye._process(1.0 / 60.0)
	_check(
		absf(eye.dryness - 6.50) < 0.001,
		"eye dryness accumulation remains frame-rate independent"
	)

	eye.dryness = EyeMechanic.MAX_DRYNESS - 1.0
	eye._process(10.0)
	_check(is_equal_approx(eye.dryness, EyeMechanic.MAX_DRYNESS), "eye dryness never exceeds MAX_DRYNESS")
	_check(is_equal_approx(eye.get_dryness_ratio(), 1.0), "eye dryness ratio clamps at 1.0")
	eye.set_dryness_multiplier(1.0)
	eye.dryness = 0.0

	eye._set_opening(0.0)
	_check(eye.dryness == 0.0, "closing an eye instantly resets dryness to zero")

	eye._set_opening(1.0)
	eye.dryness = 60.0
	eye._set_opening(0.0)
	_check(eye.dryness == 0.0, "closing an eye clears accumulated dryness")

	eye._dragging = true
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	eye._input(release)
	_check(not eye._dragging, "mouse release outside the eye stops dragging")

	eye._dragging = true
	eye.dryness = 30.0
	_game_manager.pause_game()
	_check(not eye._dragging, "pausing cancels an eye drag")
	var paused_dryness := eye.dryness
	eye.opening = 1.0
	eye._process(1.0)
	_check(eye.dryness == paused_dryness, "paused eye does not accumulate dryness")
	_game_manager.resume_game()

	eye.free()


func _test_health() -> void:
	_game_manager.start_game()
	var health: HealthSystem = HEALTH_SCRIPT.new()
	health.set_process(false)
	root.add_child(health)

	var depleted_count := [0]
	health.health_depleted.connect(func() -> void: depleted_count[0] += 1)
	health.start()
	health.set_process(false)
	_check(health.health == health.starting_health, "health starts at the configured value")

	health.set_oxygen_depleted(true)
	var health_before := health.health
	health._process(1.0)
	_check(
		is_equal_approx(health.health, health_before - health.oxygen_depletion_damage_per_second),
		"oxygen depletion damages HP over time"
	)

	health.set_oxygen_depleted(false)
	health_before = health.health
	health._process(1.0)
	_check(health.health == health_before, "restoring oxygen stops HP damage")

	var threshold := health.eye_critical_threshold
	health.set_eye_dryness(threshold - 0.01)
	health_before = health.health
	health._process(1.0)
	_check(health.health == health_before, "eye dryness below the threshold does not damage HP")

	health.set_eye_dryness(threshold)
	health_before = health.health
	health._process(1.0)
	_check(
		is_equal_approx(health.health, health_before - health.eye_critical_damage_per_second),
		"critical eye dryness damages HP over time"
	)

	health.set_eye_dryness(0.0)
	health_before = health.health
	health._process(1.0)
	_check(health.health == health_before, "recovering eye condition stops HP damage")

	health.set_oxygen_depleted(true)
	health.set_eye_dryness(1.0)
	health_before = health.health
	health._process(1.0)
	var expected_damage := (
		health.oxygen_depletion_damage_per_second + health.eye_critical_damage_per_second
	)
	_check(
		is_equal_approx(health_before - health.health, expected_damage),
		"oxygen and eye damage stack"
	)

	health.set_damage_multiplier(0.75)
	health.set_oxygen_depleted(true)
	health.set_eye_dryness(0.0)
	health_before = health.health
	health._process(1.0)
	_check(
		is_equal_approx(health_before - health.health, health.oxygen_depletion_damage_per_second * 0.75),
		"damage multiplier scales oxygen depletion HP damage"
	)

	health.set_damage_multiplier(1.35)
	health.set_oxygen_depleted(false)
	health.set_eye_dryness(threshold)
	health_before = health.health
	health._process(1.0)
	_check(
		is_equal_approx(health_before - health.health, health.eye_critical_damage_per_second * 1.35),
		"damage multiplier scales critical eye dryness HP damage"
	)

	health.set_eye_dryness(threshold - 0.01)
	health_before = health.health
	health._process(1.0)
	_check(
		health.health == health_before,
		"damage multiplier does not change the eye critical threshold"
	)

	var frame_health := health.health
	health.set_oxygen_depleted(true)
	for _step in range(60):
		health._process(1.0 / 60.0)
	_check(
		absf((frame_health - health.health) - health.oxygen_depletion_damage_per_second * 1.35) < 0.001,
		"HP damage scaling remains frame-rate independent"
	)

	health.set_damage_multiplier(1.0)
	health.set_oxygen_depleted(false)
	health.set_eye_dryness(0.0)

	_game_manager.pause_game()
	health_before = health.health
	health._process(1.0)
	_check(health.health == health_before, "paused health does not take damage")
	_game_manager.resume_game()

	health.stop()
	health_before = health.health
	health._process(1.0)
	_check(health.health == health_before, "stopped health does not take damage")
	health.start()
	health.set_process(false)

	health.set_oxygen_depleted(true)
	health.apply_damage(health.health + 10.0)
	_check(health.health == 0.0, "HP clamps at zero")
	_check(depleted_count[0] == 1, "health_depleted emits exactly once")
	health.apply_damage(10.0)
	health._process(1.0)
	_check(depleted_count[0] == 1, "depleted health does not emit again")
	_check(health.health == 0.0, "HP never becomes negative")

	health.free()


func _test_breathing() -> void:
	_game_manager.start_game()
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
	breathing.drain_per_second = 10.0
	breathing.refill_per_second = 25.0
	host.add_child(breathing)
	await _wait_frames(2)
	breathing.start()
	breathing.set_process(false)

	_check(breathing.running, "breathing starts")
	_check(is_equal_approx(breathing.oxygen, 50.0), "breathing starts at the configured oxygen")
	_check(breathing.find_child("BreathingButton", true, false) != null, "hold-to-breathe button exists")
	_check(breathing.find_child("RhythmCircle", true, false) == null, "old rhythm circle is gone")
	_check(not breathing.has_signal("breath_result"), "old rhythm result signal is gone")

	var button: Button = breathing.get_node("%BreathingButton")
	_check(button != null and not button.disabled, "breathing button is interactable")

	var click_position := button.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = click_position
	press.global_position = click_position
	viewport.push_input(press)
	_check(breathing._holding, "mouse press on the button starts refill")
	var release_click := InputEventMouseButton.new()
	release_click.button_index = MOUSE_BUTTON_LEFT
	release_click.pressed = false
	release_click.position = click_position
	release_click.global_position = click_position
	viewport.push_input(release_click)
	_check(not breathing._holding, "mouse release stops refill")

	var touch_press := InputEventScreenTouch.new()
	touch_press.index = 0
	touch_press.pressed = true
	touch_press.position = click_position
	viewport.push_input(touch_press)
	_check(breathing._holding, "touch press on the button starts refill")
	var touch_release := InputEventScreenTouch.new()
	touch_release.index = 0
	touch_release.pressed = false
	touch_release.position = click_position
	viewport.push_input(touch_release)
	_check(not breathing._holding, "touch release stops refill")

	button.button_down.emit()
	button.button_down.emit()
	_check(breathing._holding, "repeated hold events keep refill active")
	breathing._process(1.0)
	_check(is_equal_approx(breathing.oxygen, 75.0), "holding refills oxygen")
	button.button_up.emit()
	breathing._process(1.0)
	_check(is_equal_approx(breathing.oxygen, 65.0), "releasing stops refill and oxygen drains")

	breathing.oxygen = 95.0
	breathing._on_hold_started()
	breathing._process(1.0)
	_check(breathing.oxygen == 100.0, "oxygen refill clamps at maximum")
	_check(not breathing._holding, "reaching maximum oxygen stops the hold")
	_check(breathing.requires_release, "reaching maximum oxygen requires an input release")
	_check(
		breathing._hint_label.text == "Release to breathe again.",
		"the HUD asks for a release after maximum oxygen"
	)
	var held_oxygen := breathing.oxygen
	breathing._process(1.0)
	_check(breathing.oxygen < held_oxygen, "oxygen drains while the held button stays down")
	_check(breathing.requires_release, "continuing to hold the button does not re-arm breathing")
	breathing._process(1.0)
	_check(breathing.oxygen < held_oxygen, "oxygen falls below maximum while the button stays down")
	_check(breathing.requires_release, "falling below maximum does not resume breathing")
	breathing._on_hold_ended()
	_check(not breathing.requires_release, "releasing the button re-arms breathing")
	var below_max := breathing.oxygen
	breathing._on_hold_started()
	breathing._process(1.0)
	_check(breathing.oxygen > below_max, "a new button press after release refills oxygen")
	breathing._on_hold_ended()

	breathing.breath_key = KEY_SHIFT
	breathing.oxygen = 50.0
	_set_key_pressed(KEY_SHIFT, true)
	breathing._process(1.0)
	_check(breathing.oxygen > 50.0, "holding Shift refills oxygen")
	breathing.oxygen = 95.0
	breathing._process(1.0)
	_check(breathing.oxygen == 100.0, "holding Shift reaches maximum oxygen")
	_check(breathing.requires_release, "keyboard maximum requires an input release")
	var keyboard_held_oxygen := breathing.oxygen
	breathing._process(1.0)
	_check(breathing.oxygen < keyboard_held_oxygen, "oxygen drains while Shift stays held")
	_check(breathing.requires_release, "held Shift does not re-arm breathing after maximum")
	breathing._process(1.0)
	_check(breathing.oxygen < keyboard_held_oxygen, "oxygen falls below maximum while Shift stays held")
	_check(breathing.requires_release, "falling below maximum does not resume held Shift breathing")
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)
	_check(not breathing.requires_release, "releasing Shift re-arms breathing")
	var keyboard_before_press := breathing.oxygen
	_set_key_pressed(KEY_SHIFT, true)
	breathing._process(1.0)
	_check(breathing.oxygen > keyboard_before_press, "pressing Shift again refills oxygen")
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)

	var depleted_count := [0]
	breathing.oxygen_depleted.connect(func() -> void: depleted_count[0] += 1)
	breathing.oxygen = 5.0
	breathing._process(1.0)
	_check(breathing.oxygen == 0.0, "oxygen drains to zero")
	_check(depleted_count[0] == 1, "oxygen_depleted emits once at zero")
	_check(breathing.running, "oxygen zero does not stop breathing")
	breathing._process(1.0)
	_check(depleted_count[0] == 1, "oxygen_depleted is not repeated at zero")
	breathing._on_hold_started()
	breathing._process(1.0)
	_check(breathing.oxygen > 0.0, "holding refills after oxygen reaches zero")
	breathing._on_hold_ended()

	breathing.oxygen = 40.0
	breathing._on_hold_started()
	_check(breathing._holding, "hold is active before pause")
	_game_manager.pause_game()
	_check(not breathing._holding, "pause releases the hold")
	breathing._on_hold_started()
	_check(not breathing._holding, "holding is ignored while paused")
	breathing._process(1.0)
	_check(breathing.oxygen == 40.0, "paused breathing does not refill or drain")
	_game_manager.resume_game()
	breathing.stop()
	_check(breathing._hold_button.disabled, "stopping disables the breathing button")
	breathing.start()
	breathing.set_process(false)
	breathing.oxygen = 40.0
	breathing._on_hold_started()
	breathing._process(1.0)
	_check(breathing.oxygen > 40.0, "breathing refills after resume")
	breathing._on_hold_ended()

	breathing.oxygen = 40.0
	_set_key_pressed(KEY_SHIFT, true)
	breathing._process(1.0)
	_check(breathing.oxygen > 40.0, "Shift refills before pause")
	_game_manager.pause_game()
	_check(breathing._keyboard_locked, "pause locks the held Shift input")
	var paused_keyboard_oxygen := breathing.oxygen
	breathing._process(1.0)
	_check(breathing.oxygen == paused_keyboard_oxygen, "pause freezes oxygen while Shift is held")
	_game_manager.resume_game()
	breathing._process(1.0)
	_check(breathing.oxygen < paused_keyboard_oxygen, "still-held Shift does not refill after resume")
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)
	_set_key_pressed(KEY_SHIFT, true)
	breathing._process(1.0)
	_check(breathing.oxygen > paused_keyboard_oxygen, "a fresh Shift press refills after resume")
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)

	breathing.reset()
	_check(is_equal_approx(breathing.oxygen, 50.0), "reset restores starting oxygen")
	_check(breathing.running, "reset restarts breathing")
	_check(breathing.drain_multiplier == 1.0, "reset restores the drain multiplier")

	_set_key_pressed(KEY_SHIFT, true)
	breathing._process(1.0)
	breathing.reset()
	_check(breathing.requires_release, "reset while Shift is held requires a release")
	breathing._process(1.0)
	_check(breathing.oxygen <= breathing.starting_oxygen, "reset while Shift is held does not resume refill")
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)
	_set_key_pressed(KEY_SHIFT, true)
	breathing._process(1.0)
	_check(
		breathing.oxygen > breathing.starting_oxygen,
		"breathing resumes after release and repress following reset"
	)
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)

	breathing.free()
	host.free()
	viewport.free()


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
	_game_manager.set_selected_difficulty("hard")
	_game_manager.start_game()
	var change_error := change_scene_to_file(MAIN_SCENE)
	_check(change_error == OK, "main scene change request succeeds")
	await _wait_frames(3)
	var main := current_scene
	_check(main != null and main.name == "MAIN", "main scene loads")

	var breathing: BreathingSystem = main.get_node("BreathingHUD")
	var health: HealthSystem = main.get_node("HealthSystem")
	var typing: TypingSystem = main.get_node("TypingSystem")
	var scheduler: RequestScheduler = main.get_node("RequestScheduler")
	var director: DifficultyDirector = main.get_node_or_null("DifficultyDirector")
	var overlay: Control = main.get_node("GameOverOverlay")
	var left_eye: EyeMechanic = main.get_node("EyeSplit/LeftEye")
	var right_eye: EyeMechanic = main.get_node("EyeSplit/RightEye")
	await _wait_frames(2)

	_check(_game_manager.is_playing(), "main scene starts in PLAYING")
	_check(not paused, "main scene is unpaused")
	_check(scheduler.is_running(), "main scene starts the scheduler")
	_check(breathing.running, "main scene starts breathing")
	_check(not overlay.visible, "game over overlay starts hidden")
	_check(
		breathing.oxygen > breathing.starting_oxygen - 1.0,
		"main scene starts with near-full oxygen"
	)
	_check(health.health == health.starting_health, "main scene starts with full HP")
	_check((breathing.get_node("%HPBar") as ProgressBar).value == health.starting_health, "HP bar shows the starting HP")
	_check(breathing.find_child("BreathingButton", true, false) != null, "main HUD has a breathing button")
	_check(breathing.find_child("RhythmCircle", true, false) == null, "main HUD has no rhythm circle")
	_check(director != null, "main scene has a difficulty director")
	if director != null:
		_check(director.is_active(), "difficulty director starts active")
		_check(director.get_base_difficulty() == "hard", "main scene loads the selected hard preset")
		_check(director.get_survival_time() < 1.0, "difficulty survival time starts near zero")
		_check(
			is_equal_approx(director.get_adaptive_level(), 0.0),
			"main scene starts at zero adaptive level"
		)
		_check(director.get_phase_name() == "early", "main scene starts in the early phase")
		_check(
			is_equal_approx(breathing.drain_multiplier, 1.30),
			"main breathing applies the hard drain base exactly once"
		)
		_check(
			is_equal_approx(breathing.refill_multiplier, 0.78),
			"main breathing applies the hard refill base exactly once"
		)
		_check(
			is_equal_approx(scheduler.get_interval_multiplier(), 0.75),
			"main scheduler applies the hard request interval base exactly once"
		)
		_check(
			is_equal_approx(breathing.drain_multiplier, director.get_effective_oxygen_drain_multiplier()),
			"breathing drain matches the single effective difficulty value"
		)
		_check(
			is_equal_approx(scheduler.get_recovery_multiplier(), director.get_effective_recovery_multiplier()),
			"scheduler recovery matches the single effective difficulty value"
		)
		_check(
			is_equal_approx(left_eye.get_dryness_multiplier(), 1.30)
			and is_equal_approx(right_eye.get_dryness_multiplier(), 1.30),
			"main eyes apply the hard dryness accumulation base exactly once"
		)
		_check(
			is_equal_approx(left_eye.get_recovery_multiplier(), 0.80)
			and is_equal_approx(right_eye.get_recovery_multiplier(), 0.80),
			"main eyes apply the hard dryness recovery base exactly once"
		)
		_check(
			is_equal_approx(health.get_damage_multiplier(), 1.35),
			"main health applies the hard HP damage base exactly once"
		)

		var typing_started := typing.start_request(0)
		_check(typing_started, "typing can start for the drain integration check")
		if typing_started:
			_check(
				is_equal_approx(
					breathing.drain_multiplier,
					1.30 * main.typing_drain_multiplier
				),
				"typing drain applies once on top of the effective base"
			)
			typing.cancel_request()
			_check(
				is_equal_approx(breathing.drain_multiplier, 1.30),
				"typing drain is removed cleanly after the request"
			)

		director.early_game_duration = 0.0
		director.mid_game_duration = 0.0
		director.late_game_ramp_duration = 0.1
		director.difficulty_change_rate_per_second = 100.0
		director.start()
		director._process(0.2)
		_check(
			is_equal_approx(
				breathing.drain_multiplier,
				director.get_effective_oxygen_drain_multiplier()
			),
			"difficulty changes reach the oxygen drain rate"
		)
		_check(
			is_equal_approx(
				breathing.refill_multiplier,
				director.get_effective_oxygen_refill_multiplier()
			),
			"difficulty changes reach the oxygen refill rate"
		)
		_check(
			is_equal_approx(
				scheduler.get_interval_multiplier(),
				director.get_effective_request_interval_multiplier()
			),
			"difficulty changes reach the request interval"
		)
		_check(
			is_equal_approx(
				scheduler.get_recovery_multiplier(),
				director.get_effective_recovery_multiplier()
			)
			and scheduler.get_recovery_multiplier() < 1.0,
			"hard late-game recovery below 1.0 reaches the request scheduler without being clamped"
		)
		director.early_game_duration = 60.0
		director.mid_game_duration = 90.0
		director.late_game_ramp_duration = 150.0
		director.difficulty_change_rate_per_second = 0.04
		director.start()

	main.set_process(false)
	breathing.set_process(false)
	health.set_process(false)
	left_eye.set_process(false)
	right_eye.set_process(false)
	typing.set_process(false)
	scheduler.stop()

	var oxygen_before := breathing.oxygen
	breathing._on_hold_started()
	breathing._process(1.0)
	_check(breathing.oxygen > oxygen_before, "main breathing button refills oxygen")
	breathing._on_hold_ended()

	scheduler.first_request_delay_seconds = 0.0
	scheduler.start()
	await _wait_frames(5)
	_check(typing.is_active(), "main scheduler starts a request through normal processing")
	typing.cancel_request()

	if director != null:
		var failure_started := typing.start_request(0)
		_check(failure_started, "typing can start for the director failure check")
		if failure_started:
			for _index in range(typing.max_mistakes):
				typing._handle_character("z")
			_check(
				director.get_recent_success_rate() == 0.0,
				"failed food requests reach the difficulty director"
			)
			typing._hide_and_idle()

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

	breathing.oxygen = 0.0
	main._process(0.1)
	var hp_before := health.health
	health._process(1.0)
	_check(health.health < hp_before, "depleted oxygen damages HP gradually")
	_check(
		health.health > 0.0 and _game_manager.is_playing(),
		"oxygen zero does not trigger game over immediately"
	)

	breathing.oxygen = breathing.max_oxygen
	main._process(0.1)
	hp_before = health.health
	health._process(1.0)
	_check(health.health == hp_before, "restoring oxygen stops HP damage")

	left_eye.dryness = 50.0
	right_eye.dryness = 50.0
	main._process(0.1)
	hp_before = health.health
	health._process(1.0)
	_check(health.health == hp_before, "eye condition below the threshold does not damage HP")

	left_eye.dryness = 100.0
	right_eye.dryness = 100.0
	main._process(0.1)
	hp_before = health.health
	health._process(1.0)
	_check(health.health < hp_before, "critical eye condition damages HP gradually")

	left_eye.dryness = 0.0
	right_eye.dryness = 0.0
	main._process(0.1)
	hp_before = health.health
	health._process(1.0)
	_check(health.health == hp_before, "recovering eye condition stops HP damage")

	breathing.oxygen = 0.0
	left_eye.dryness = 100.0
	right_eye.dryness = 100.0
	main._process(0.1)
	hp_before = health.health
	health._process(1.0)
	var expected_damage := (
		(health.oxygen_depletion_damage_per_second + health.eye_critical_damage_per_second)
		* health.get_damage_multiplier()
	)
	_check(
		is_equal_approx(hp_before - health.health, expected_damage),
		"oxygen and eye damage stack with difficulty scaling in the main scene"
	)

	_game_manager.pause_game()
	var paused_oxygen := breathing.oxygen
	var paused_hp := health.health
	var paused_survival := 0.0
	if director != null:
		paused_survival = director.get_survival_time()
		director._process(1.0)
	breathing._process(1.0)
	health._process(1.0)
	_check(breathing.oxygen == paused_oxygen, "pause stops oxygen changes")
	_check(health.health == paused_hp, "pause stops HP damage")
	if director != null:
		_check(
			is_equal_approx(director.get_survival_time(), paused_survival),
			"pause freezes difficulty survival time"
		)
	_game_manager.resume_game()
	if director != null:
		director._process(1.0)
		_check(
			director.get_survival_time() > paused_survival,
			"resume continues difficulty survival time"
		)

	breathing._on_hold_started()
	_check(breathing._holding, "breathing hold is active before game over")
	var depleted_count := [0]
	health.health_depleted.connect(func() -> void: depleted_count[0] += 1)
	health.apply_damage(health.health + 1.0)
	_check(health.health == 0.0, "HP reaches zero")
	_check(depleted_count[0] == 1, "health depletion emits exactly once")
	_check(_game_manager.is_game_over(), "HP zero enters GAME_OVER")
	_check(paused, "game over pauses the tree")
	_check(not scheduler.is_running(), "game over stops the scheduler")
	_check(not typing.is_active(), "game over stops typing")
	_check(not breathing.running, "game over stops breathing")
	_check(not breathing._holding, "game over clears the active breathing hold")
	_check(not health._active, "game over stops health damage")
	if director != null:
		_check(not director.is_active(), "game over stops the difficulty director")
		var game_over_survival := director.get_survival_time()
		director._process(1.0)
		_check(
			is_equal_approx(director.get_survival_time(), game_over_survival),
			"game over freezes difficulty progression"
		)
	_check(breathing.drain_multiplier == 1.0, "game over resets the difficulty drain multiplier")
	_check(breathing.refill_multiplier == 1.0, "game over resets the difficulty refill multiplier")
	_check(
		is_equal_approx(left_eye.get_dryness_multiplier(), 1.0)
		and is_equal_approx(right_eye.get_dryness_multiplier(), 1.0),
		"game over resets eye dryness multipliers"
	)
	_check(
		is_equal_approx(left_eye.get_recovery_multiplier(), 1.0)
		and is_equal_approx(right_eye.get_recovery_multiplier(), 1.0),
		"game over resets eye recovery multipliers"
	)
	_check(
		is_equal_approx(health.get_damage_multiplier(), 1.0),
		"game over resets the HP damage multiplier"
	)
	_check(overlay.visible, "game over overlay becomes visible")
	_check(not breathing.visible, "breathing HUD hides on game over")
	_check(breathing._hold_button.disabled, "game over disables the breathing button")
	var frozen_oxygen := breathing.oxygen
	breathing._process(1.0)
	_check(breathing.oxygen == frozen_oxygen, "game over stops oxygen changes")
	health.apply_damage(10.0)
	_check(depleted_count[0] == 1, "game over is not triggered twice")

	var old_main := main
	_set_key_pressed(KEY_SHIFT, true)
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
	health = main.get_node("HealthSystem")
	typing = main.get_node("TypingSystem")
	scheduler = main.get_node("RequestScheduler")
	director = main.get_node_or_null("DifficultyDirector")
	overlay = main.get_node("GameOverOverlay")
	left_eye = main.get_node("EyeSplit/LeftEye")
	right_eye = main.get_node("EyeSplit/RightEye")
	var score_label: Label = main.get_node("ScoreLabel")
	await _wait_frames(2)
	_check(score_label.text == "SCORE 0", "retry resets the score")
	_check(health.health == health.starting_health, "retry restores HP")
	_check(
		breathing.oxygen > breathing.starting_oxygen - 1.0,
		"retry restores oxygen"
	)
	_check(left_eye.dryness == 0.0 and right_eye.dryness == 0.0, "retry resets eye condition")
	_check((breathing.get_node("%HPBar") as ProgressBar).value == health.starting_health, "retry refreshes the HP bar")
	_check(scheduler.is_running(), "retry restarts the scheduler")
	_check(breathing.running, "retry restarts breathing")
	_check(breathing.requires_release, "retry while Shift is held waits for a release")
	var retry_oxygen := breathing.oxygen
	breathing._process(1.0)
	_check(breathing.oxygen < retry_oxygen, "retry while Shift is held does not refill")
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)
	_check(not breathing.requires_release, "releasing Shift after retry re-arms breathing")
	var retry_before_press := breathing.oxygen
	_set_key_pressed(KEY_SHIFT, true)
	breathing._process(1.0)
	_check(breathing.oxygen > retry_before_press, "a fresh Shift press after retry refills oxygen")
	_set_key_pressed(KEY_SHIFT, false)
	breathing._process(0.0)
	_check(not overlay.visible, "retry hides the game over overlay")
	if director != null:
		_check(director.is_active(), "retry restarts the difficulty director")
		_check(director.get_base_difficulty() == "hard", "retry preserves the selected hard preset")
		_check(director.get_survival_time() < 1.0, "retry resets difficulty survival time")
		_check(
			is_equal_approx(director.get_adaptive_level(), 0.0),
			"retry resets adaptive progression"
		)
		_check(director.get_phase_name() == "early", "retry resets the difficulty phase")
		_check(
			is_equal_approx(breathing.drain_multiplier, 1.30),
			"retry restores the hard drain base without adaptive values"
		)
		_check(
			is_equal_approx(breathing.refill_multiplier, 0.78),
			"retry restores the hard refill base without adaptive values"
		)
		_check(
			is_equal_approx(scheduler.get_interval_multiplier(), 0.75),
			"retry restores the hard request interval without adaptive values"
		)
		_check(
			is_equal_approx(left_eye.get_dryness_multiplier(), 1.30)
			and is_equal_approx(right_eye.get_dryness_multiplier(), 1.30),
			"retry restores the hard eye dryness accumulation without adaptive values"
		)
		_check(
			is_equal_approx(left_eye.get_recovery_multiplier(), 0.80)
			and is_equal_approx(right_eye.get_recovery_multiplier(), 0.80),
			"retry restores the hard eye recovery multiplier"
		)
		_check(
			is_equal_approx(health.get_damage_multiplier(), 1.35),
			"retry restores the hard HP damage multiplier"
		)

	breathing._on_hold_started()
	main._on_menu_pressed()
	_check(_game_manager.is_transitioning(), "menu enters TRANSITION")
	_check(not paused, "menu unpauses before changing scene")
	for _index in range(120):
		await process_frame
		if current_scene != null and current_scene.name == "MainMenu":
			break
	main = current_scene
	_check(main != null and main.name == "MainMenu", "menu returns to the main menu")
	_check(main.find_children("*", "TypingSystem", true, false).is_empty(), "menu leaves no typing system")
	_check(main.find_children("*", "BreathingSystem", true, false).is_empty(), "menu leaves no breathing system")
	_check(main.find_children("*", "HealthSystem", true, false).is_empty(), "menu leaves no health system")
	_check(main.find_children("*", "DifficultyDirector", true, false).is_empty(), "menu leaves no difficulty director")
	_check(main.find_children("*", "RequestScheduler", true, false).is_empty(), "menu leaves no scheduler")
	_check(not paused, "menu leaves the tree unpaused")


func _test_eating() -> void:
	_game_manager.start_game()
	var change_error := change_scene_to_file(MAIN_SCENE)
	_check(change_error == OK, "eating test reloads the main scene")
	await _wait_frames(3)
	var main := current_scene
	_check(main != null and main.name == "MAIN", "eating test main scene loads")
	if main == null:
		return

	main.set_process(false)
	_check(main.get_node_or_null("EatButton") is Button, "main scene has an eat button")

	main._open_eating_screen()
	await _wait_frames(2)
	var screen := main.get_node_or_null("EatingScreen")
	_check(screen != null, "eating screen opens")
	_check(screen != null and screen.get_node_or_null("EatingWorld") != null, "eating world loads")
	var food_nodes := get_nodes_in_group("food")
	_check(not food_nodes.is_empty(), "eating screen spawns food")
	_check(not paused, "eating keeps the tree running for physics")
	_check(_game_manager.is_playing(), "eating keeps the game in PLAYING")
	_check(not main.get_node("BreathingHUD").is_processing(), "eating suspends breathing")
	_check(not main.get_node("HealthSystem").is_processing(), "eating suspends health")
	_check(not main.get_node("DifficultyDirector").is_processing(), "eating suspends difficulty")
	_check(main.get_node("RequestScheduler").is_paused(), "eating pauses the scheduler")

	if screen != null and not food_nodes.is_empty():
		var world := screen.get_node("EatingWorld")
		var jaw := world.get_node("Rahmat/Jaw") as EatingJaw
		var food := food_nodes[0] as EatingFood
		var chew_shape := world.get_node("Rahmat/ChewZone/CollisionShape2D") as CollisionShape2D
		var throat_shape := world.get_node("Rahmat/ThroatArea/CollisionShape2D") as CollisionShape2D

		var fall_start_y := food.global_position.y
		await _wait_frames(20)
		_check(food.global_position.y > fall_start_y, "food falls while eating")

		var grab_position := food.global_position
		var grab := InputEventMouseButton.new()
		grab.button_index = MOUSE_BUTTON_LEFT
		grab.pressed = true
		grab.position = grab_position
		grab.global_position = grab_position
		root.push_input(grab)
		await _wait_frames(1)
		_check(world._dragging_food == food, "mouse press grabs food")
		var drop := InputEventMouseButton.new()
		drop.button_index = MOUSE_BUTTON_LEFT
		drop.pressed = false
		drop.position = grab_position
		drop.global_position = grab_position
		root.push_input(drop)
		await _wait_frames(1)
		_check(world._dragging_food == null, "mouse release drops food")

		var breathing := main.get_node("BreathingHUD") as BreathingSystem
		var breath_button := breathing.get_node("%BreathingButton") as Button
		var breath_click := breath_button.get_global_rect().get_center()
		var leak_press := InputEventMouseButton.new()
		leak_press.button_index = MOUSE_BUTTON_LEFT
		leak_press.pressed = true
		leak_press.position = breath_click
		leak_press.global_position = breath_click
		root.push_input(leak_press)
		await _wait_frames(1)
		_check(not breathing._holding, "clicks do not reach the gameplay HUD")
		var leak_release := InputEventMouseButton.new()
		leak_release.button_index = MOUSE_BUTTON_LEFT
		leak_release.pressed = false
		leak_release.position = breath_click
		leak_release.global_position = breath_click
		root.push_input(leak_release)
		await _wait_frames(1)

		var jaw_start_y := jaw.position.y
		var jaw_grab := jaw.to_global(Vector2(693, 112))
		var jaw_press := InputEventMouseButton.new()
		jaw_press.button_index = MOUSE_BUTTON_LEFT
		jaw_press.pressed = true
		jaw_press.position = jaw_grab
		jaw_press.global_position = jaw_grab
		root.push_input(jaw_press)
		await _wait_frames(1)
		_check(world._dragging_jaw, "mouse press grabs the jaw")
		var jaw_motion := InputEventMouseMotion.new()
		jaw_motion.position = jaw_grab - Vector2(0, 80)
		jaw_motion.global_position = jaw_grab - Vector2(0, 80)
		jaw_motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(jaw_motion)
		await _wait_frames(5)
		_check(jaw.position.y < jaw_start_y, "jaw follows the drag upward")
		var jaw_release := InputEventMouseButton.new()
		jaw_release.button_index = MOUSE_BUTTON_LEFT
		jaw_release.pressed = false
		jaw_release.position = jaw_grab
		jaw_release.global_position = jaw_grab
		root.push_input(jaw_release)
		await _wait_frames(1)
		_check(not world._dragging_jaw, "mouse release drops the jaw")

		food.start_drag()
		food.global_position = chew_shape.global_position
		food.stop_drag()
		_check(jaw._chew_food_in_mouth(), "jaw chews food in the chew zone")
		_check(food.hp == 2, "chewing reduces food HP")
		var crumbs := get_nodes_in_group("crumb")
		_check(not crumbs.is_empty(), "chewing spawns crumbs")
		if not crumbs.is_empty():
			(crumbs[0] as EatingCrumb).global_position = throat_shape.global_position
			world._process(0.0)
			var hungry_bar := world.get_node("HungryBar") as ProgressBar
			_check(hungry_bar.value > 0.0, "swallowing fills the hunger bar")

	var pause_key := InputEventKey.new()
	pause_key.physical_keycode = KEY_P
	pause_key.keycode = KEY_P
	pause_key.pressed = true
	Input.parse_input_event(pause_key)
	Input.flush_buffered_events()
	await _wait_frames(1)
	_check(not paused and _game_manager.is_playing(), "P cannot pause behind the eating screen")
	pause_key.pressed = false
	Input.parse_input_event(pause_key)
	Input.flush_buffered_events()

	if screen != null:
		(screen.get_node("ReturnButton") as Button).pressed.emit()
	else:
		main._on_eating_screen_returned()
	await _wait_frames(2)
	_check(not paused, "closing eating screen keeps the tree running")
	_check(_game_manager.is_playing(), "closing eating screen keeps PLAYING")
	_check(main.get_node("BreathingHUD").is_processing(), "closing resumes breathing")
	_check(not main.get_node("RequestScheduler").is_paused(), "closing resumes the scheduler")
	_check(main.get_node_or_null("EatingScreen") == null, "eating screen is freed")
	_check(get_nodes_in_group("food").is_empty(), "eating screen frees its food")

	main._on_menu_pressed()
	for _index in range(120):
		await process_frame
		if current_scene != null and current_scene.name == "MainMenu":
			break
	_check(current_scene != null and current_scene.name == "MainMenu", "eating test returns to the menu")
