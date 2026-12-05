extends SceneTree

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame

	var audio_mgr := root.get_node_or_null("AudioManager")
	_check(audio_mgr != null, "AudioManager autoload is registered")
	if audio_mgr == null:
		_finish()
		return

	# 1. Verify Audio Buses
	_check(AudioServer.get_bus_index(&"Master") != -1, "Master bus exists")
	_check(AudioServer.get_bus_index(&"Music") != -1, "Music bus exists")
	_check(AudioServer.get_bus_index(&"SFX") != -1, "SFX bus exists")
	_check(AudioServer.get_bus_index(&"UI") != -1, "UI bus exists")

	# 2. Verify all 28 SFX event keys loaded valid AudioStreams
	var expected_events := [
		"breath_inhale", "breath_exhale", "breath_heavy", "breath_hit_confirm", "breath_miss_gasp",
		"oxygen_critical", "oxygen_depleted", "oxygen_recovery",
		"damage_hit", "critical_hp", "game_over",
		"type_key", "type_mistake", "type_request_appear", "type_request_success", "type_request_fail",
		"eye_blink", "eye_dryness_critical",
		"food_pickup", "food_chew", "food_crumb_break", "food_swallow",
		"ui_hover", "ui_click", "ui_confirm", "ui_cancel", "ui_new_game", "ui_continue",
	]
	for key in expected_events:
		_check(audio_mgr.has_sfx(key), "SFX event loaded: %s" % key)
		var played: bool = audio_mgr.play_sfx(key)
		_check(played, "SFX event playable: %s" % key)

	# 3. Verify cooldown throttling prevents rapid spam
	var spam_swallow: bool = audio_mgr.play_sfx("food_swallow")
	_check(not spam_swallow, "food_swallow cooldown blocks immediate repeat")
	var spam_dmg: bool = audio_mgr.play_sfx("damage_hit")
	_check(not spam_dmg, "damage_hit cooldown blocks immediate repeat")
	var spam_gameover: bool = audio_mgr.play_sfx("game_over")
	_check(not spam_gameover, "game_over cooldown blocks duplicate trigger")

	# 4. Verify stop_gameplay_sfx runs cleanly
	audio_mgr.stop_gameplay_sfx()

	# 5. Verify Music bus routing on MainMenu and Main scenes
	var menu_scene := load("res://Scene/main_menu.tscn") as PackedScene
	_check(menu_scene != null, "MainMenu scene loads cleanly")
	if menu_scene != null:
		var menu := menu_scene.instantiate()
		root.add_child(menu)
		await process_frame
		var menu_music := menu.get_node_or_null("MenuMusic") as AudioStreamPlayer
		_check(menu_music != null and menu_music.bus == &"Music", "MenuMusic routed to Music bus")
		menu.queue_free()
		await process_frame

	var main_scene := load("res://Scene/main.tscn") as PackedScene
	_check(main_scene != null, "Main scene loads cleanly")
	if main_scene != null:
		var main_node := main_scene.instantiate()
		root.add_child(main_node)
		await process_frame
		var game_music := main_node.get_node_or_null("InGameMusic") as AudioStreamPlayer
		_check(game_music != null and game_music.bus == &"Music", "InGameMusic routed to Music bus")
		main_node.queue_free()
		await process_frame

	_finish()


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)
		push_error("FAIL: %s" % label)


func _finish() -> void:
	if _failures.is_empty():
		print("AUDIO SFX TEST PASSED (all checks OK)")
		quit(0)
	else:
		print("AUDIO SFX TEST FAILED (%d failures)" % _failures.size())
		quit(1)
