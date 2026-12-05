extends Node

const BUS_MASTER := &"Master"
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
const BUS_UI := &"UI"

const POOL_SIZE := 16

const SFX_PATHS := {
	# A. Breathing
	"breath_inhale": [
		"res://assets/audio/sfx/breathing/breath_inhale_01.wav",
		"res://assets/audio/sfx/breathing/breath_inhale_02.wav",
		"res://assets/audio/sfx/breathing/breath_inhale_03.wav",
	],
	"breath_exhale": [
		"res://assets/audio/sfx/breathing/breath_exhale_01.wav",
		"res://assets/audio/sfx/breathing/breath_exhale_02.wav",
	],
	"breath_heavy": [
		"res://assets/audio/sfx/breathing/breath_heavy_01.wav",
		"res://assets/audio/sfx/breathing/breath_heavy_02.wav",
	],
	"breath_hit_confirm": [
		"res://assets/audio/sfx/breathing/breath_hit_confirm.ogg",
	],
	"breath_miss_gasp": [
		"res://assets/audio/sfx/breathing/breath_miss_gasp.wav",
	],

	# B. Oxygen
	"oxygen_critical": [
		"res://assets/audio/sfx/oxygen/oxygen_critical_pulse.wav",
	],
	"oxygen_depleted": [
		"res://assets/audio/sfx/oxygen/oxygen_depleted.wav",
	],
	"oxygen_recovery": [
		"res://assets/audio/sfx/oxygen/oxygen_recovery.wav",
	],

	# C. Health
	"damage_hit": [
		"res://assets/audio/sfx/health/damage_hit.wav",
	],
	"critical_hp": [
		"res://assets/audio/sfx/health/critical_hp_pulse.wav",
	],
	"game_over": [
		"res://assets/audio/sfx/health/game_over_stinger.wav",
	],

	# D. Typing
	"type_key": [
		"res://assets/audio/sfx/typing/type_key_01.wav",
		"res://assets/audio/sfx/typing/type_key_02.wav",
	],
	"type_mistake": [
		"res://assets/audio/sfx/typing/type_mistake.ogg",
	],
	"type_request_appear": [
		"res://assets/audio/sfx/typing/type_request_appear.wav",
	],
	"type_request_success": [
		"res://assets/audio/sfx/typing/type_request_success.wav",
	],
	"type_request_fail": [
		"res://assets/audio/sfx/typing/type_request_fail.wav",
	],

	# E. Eyes
	"eye_blink": [
		"res://assets/audio/sfx/eyes/eye_blink_swish.wav",
	],
	"eye_dryness_critical": [
		"res://assets/audio/sfx/eyes/eye_dryness_critical.wav",
	],

	# F. Eating
	"food_pickup": [
		"res://assets/audio/sfx/eating/food_pickup.wav",
	],
	"food_chew": [
		"res://assets/audio/sfx/eating/food_chew_01.wav",
		"res://assets/audio/sfx/eating/food_chew_02.wav",
	],
	"food_crumb_break": [
		"res://assets/audio/sfx/eating/food_crumb_break.wav",
	],
	"food_swallow": [
		"res://assets/audio/sfx/eating/food_swallow.wav",
	],

	# G. UI & Game State
	"ui_hover": [
		"res://assets/audio/sfx/ui/ui_hover.ogg",
	],
	"ui_click": [
		"res://assets/audio/sfx/ui/ui_click.ogg",
	],
	"ui_confirm": [
		"res://assets/audio/sfx/ui/ui_confirm.ogg",
	],
	"ui_cancel": [
		"res://assets/audio/sfx/ui/ui_cancel.wav",
	],
	"ui_new_game": [
		"res://assets/audio/sfx/ui/ui_new_game.wav",
	],
	"ui_continue": [
		"res://assets/audio/sfx/ui/ui_continue.wav",
	],
}

# Audio mixing hierarchy:
# 1. Critical warnings & damage (-2 to -4 dB)
# 2. Important gameplay interactions (-5 to -7 dB)
# 3. Normal gameplay feedback (-8 to -11 dB)
# 4. UI feedback (-4 to -8 dB on UI bus; hover -14 dB)
# 5. Subtle physiological cues (-10 to -12 dB)
const SFX_CONFIG := {
	"breath_inhale":        {"bus": BUS_SFX, "db": -6.0,  "pitch_min": 0.95, "pitch_max": 1.05, "db_var": 1.0, "cooldown_ms": 220, "channel": "breath"},
	"breath_exhale":        {"bus": BUS_SFX, "db": -7.0,  "pitch_min": 0.95, "pitch_max": 1.05, "db_var": 1.0, "cooldown_ms": 250, "channel": "breath"},
	"breath_heavy":         {"bus": BUS_SFX, "db": -5.5,  "pitch_min": 0.96, "pitch_max": 1.04, "db_var": 0.8, "cooldown_ms": 650, "channel": "breath"},
	"breath_hit_confirm":   {"bus": BUS_SFX, "db": -9.0,  "pitch_min": 0.98, "pitch_max": 1.04, "db_var": 0.5, "cooldown_ms": 180},
	"breath_miss_gasp":     {"bus": BUS_SFX, "db": -3.5,  "pitch_min": 0.98, "pitch_max": 1.02, "db_var": 0.0, "cooldown_ms": 300, "channel": "breath"},

	"oxygen_critical":      {"bus": BUS_SFX, "db": -3.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 2200, "channel": "warning_oxygen"},
	"oxygen_depleted":      {"bus": BUS_SFX, "db": -2.5,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 1500, "channel": "warning_oxygen"},
	"oxygen_recovery":      {"bus": BUS_SFX, "db": -8.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 1500},

	"damage_hit":           {"bus": BUS_SFX, "db": -3.0,  "pitch_min": 0.94, "pitch_max": 1.04, "db_var": 0.6, "cooldown_ms": 280},
	"critical_hp":          {"bus": BUS_SFX, "db": -3.5,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 3500, "channel": "warning_hp"},
	"game_over":            {"bus": BUS_SFX, "db": -3.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 1500, "channel": "game_over"},

	"type_key":             {"bus": BUS_SFX, "db": -10.5, "pitch_min": 0.94, "pitch_max": 1.07, "db_var": 1.2, "cooldown_ms": 35},
	"type_mistake":         {"bus": BUS_SFX, "db": -8.0,  "pitch_min": 0.97, "pitch_max": 1.03, "db_var": 0.5, "cooldown_ms": 80},
	"type_request_appear":  {"bus": BUS_SFX, "db": -9.0,  "pitch_min": 0.96, "pitch_max": 1.04, "db_var": 0.5, "cooldown_ms": 250},
	"type_request_success": {"bus": BUS_SFX, "db": -6.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 300},
	"type_request_fail":    {"bus": BUS_SFX, "db": -6.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 300},

	"eye_blink":            {"bus": BUS_SFX, "db": -12.0, "pitch_min": 0.98, "pitch_max": 1.02, "db_var": 0.5, "cooldown_ms": 150},
	"eye_dryness_critical": {"bus": BUS_SFX, "db": -10.0, "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 2800, "channel": "warning_eye"},

	"food_pickup":          {"bus": BUS_SFX, "db": -8.5,  "pitch_min": 0.95, "pitch_max": 1.06, "db_var": 0.6, "cooldown_ms": 100},
	"food_chew":            {"bus": BUS_SFX, "db": -7.0,  "pitch_min": 0.91, "pitch_max": 1.11, "db_var": 1.0, "cooldown_ms": 150},
	"food_crumb_break":     {"bus": BUS_SFX, "db": -6.0,  "pitch_min": 0.95, "pitch_max": 1.05, "db_var": 0.6, "cooldown_ms": 200},
	"food_swallow":         {"bus": BUS_SFX, "db": -7.5,  "pitch_min": 0.94, "pitch_max": 1.06, "db_var": 0.8, "cooldown_ms": 350},

	"ui_hover":             {"bus": BUS_UI,  "db": -14.0, "pitch_min": 0.99, "pitch_max": 1.02, "db_var": 0.0, "cooldown_ms": 70},
	"ui_click":             {"bus": BUS_UI,  "db": -6.0,  "pitch_min": 0.98, "pitch_max": 1.02, "db_var": 0.0, "cooldown_ms": 50},
	"ui_confirm":           {"bus": BUS_UI,  "db": -5.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 120},
	"ui_cancel":            {"bus": BUS_UI,  "db": -6.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 120},
	"ui_new_game":          {"bus": BUS_UI,  "db": -4.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 400},
	"ui_continue":          {"bus": BUS_UI,  "db": -5.0,  "pitch_min": 1.0,  "pitch_max": 1.0,  "db_var": 0.0, "cooldown_ms": 400},
}

var _streams: Dictionary = {}
var _last_index: Dictionary = {}
var _last_played_ms: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _channels: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_load_streams()
	_build_players()


func _load_streams() -> void:
	for event_key in SFX_PATHS.keys():
		var loaded: Array[AudioStream] = []
		for path in SFX_PATHS[event_key]:
			if not ResourceLoader.exists(path):
				push_warning("AudioManager: missing SFX resource '%s' for event '%s'." % [path, event_key])
				continue
			var stream := load(path) as AudioStream
			if stream == null:
				push_warning("AudioManager: failed to load SFX resource '%s'." % path)
				continue
			loaded.append(stream)
		_streams[event_key] = loaded


func _build_players() -> void:
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPool_%02d" % i
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_pool.append(player)

	for channel_name in ["breath", "warning_oxygen", "warning_hp", "warning_eye", "game_over"]:
		var ch_player := AudioStreamPlayer.new()
		ch_player.name = "Channel_%s" % channel_name
		ch_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(ch_player)
		_channels[channel_name] = ch_player


func has_sfx(event_key: String) -> bool:
	var list: Array = _streams.get(event_key, [])
	return not list.is_empty()


func play_sfx(event_key: String, pitch_multiplier: float = 1.0, volume_offset_db: float = 0.0) -> bool:
	var cfg: Dictionary = SFX_CONFIG.get(event_key, {})
	if cfg.is_empty():
		push_warning("AudioManager: unknown SFX event '%s'." % event_key)
		return false

	var streams: Array = _streams.get(event_key, [])
	if streams.is_empty():
		return false

	var now_ms := Time.get_ticks_msec()
	var cooldown_ms := int(cfg.get("cooldown_ms", 0))
	var last_ms := int(_last_played_ms.get(event_key, -100000))
	if cooldown_ms > 0 and (now_ms - last_ms) < cooldown_ms:
		return false

	var stream := _pick_stream(event_key, streams)
	if stream == null:
		return false

	var player := _acquire_player(str(cfg.get("channel", "")))
	if player == null:
		return false

	var bus_name: StringName = cfg.get("bus", BUS_SFX)
	player.bus = _resolve_bus(bus_name)
	player.stream = stream

	var p_min := float(cfg.get("pitch_min", 1.0))
	var p_max := float(cfg.get("pitch_max", 1.0))
	var base_pitch := _rng.randf_range(p_min, p_max) if p_max > p_min else p_min
	player.pitch_scale = clampf(base_pitch * pitch_multiplier, 0.5, 2.0)

	var base_db := float(cfg.get("db", 0.0))
	var db_var := float(cfg.get("db_var", 0.0))
	var jitter_db := _rng.randf_range(-db_var, db_var) if db_var > 0.0 else 0.0
	player.volume_db = base_db + jitter_db + volume_offset_db

	player.play()
	_last_played_ms[event_key] = now_ms
	return true


func play_breath_hit(heavy: bool = false) -> void:
	if heavy:
		play_sfx("breath_heavy")
	else:
		play_sfx("breath_inhale")
	play_sfx("breath_hit_confirm")


func play_eye_blink(is_open: bool) -> void:
	play_sfx("eye_blink", 1.06 if is_open else 0.92)


func stop_gameplay_sfx() -> void:
	for player in _pool:
		if player.bus == BUS_SFX and player.playing:
			player.stop()
	for ch_name in ["breath", "warning_oxygen", "warning_hp", "warning_eye"]:
		var ch_player: AudioStreamPlayer = _channels.get(ch_name)
		if ch_player != null and ch_player.playing:
			ch_player.stop()


func reset_cooldowns() -> void:
	_last_played_ms.clear()


func set_bus_volume_linear(bus_name: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampf(linear, 0.0, 1.5)
	AudioServer.set_bus_mute(idx, clamped <= 0.0001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))


func get_bus_volume_linear(bus_name: StringName) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1 or AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


func attach_ui_button_sounds(button: BaseButton, click_event: String = "ui_click") -> void:
	if button == null:
		return
	var hover_cb := _on_ui_button_hover.bind(button)
	if not button.mouse_entered.is_connected(hover_cb):
		button.mouse_entered.connect(hover_cb)
	if not click_event.is_empty():
		var click_cb := _on_ui_button_pressed.bind(button, click_event)
		if not button.pressed.is_connected(click_cb):
			button.pressed.connect(click_cb)


func _on_ui_button_hover(button: BaseButton) -> void:
	if is_instance_valid(button) and not button.disabled:
		play_sfx("ui_hover")


func _on_ui_button_pressed(button: BaseButton, click_event: String) -> void:
	if is_instance_valid(button) and not button.disabled:
		play_sfx(click_event)


func _pick_stream(event_key: String, streams: Array) -> AudioStream:
	if streams.size() == 1:
		return streams[0] as AudioStream
	var prev := int(_last_index.get(event_key, -1))
	var idx := _rng.randi_range(0, streams.size() - 1)
	if idx == prev:
		idx = (idx + 1) % streams.size()
	_last_index[event_key] = idx
	return streams[idx] as AudioStream


func _acquire_player(channel_name: String) -> AudioStreamPlayer:
	if not channel_name.is_empty() and _channels.has(channel_name):
		return _channels[channel_name] as AudioStreamPlayer
	for player in _pool:
		if not player.playing:
			return player
	return _pool[0] if not _pool.is_empty() else null


func _resolve_bus(bus_name: StringName) -> StringName:
	if AudioServer.get_bus_index(bus_name) != -1:
		return bus_name
	return BUS_MASTER
