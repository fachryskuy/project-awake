extends Node

const CLICK_STREAM: AudioStream = preload("res://assets/audio/SFX/click.mp3")
const CRUNCH_STREAM: AudioStream = preload("res://assets/audio/SFX/crunch.mp3")
const HEARTBEAT_STREAM: AudioStream = preload("res://assets/audio/SFX/detak_jantung.mp3")
const INHALE_STREAM: AudioStream = preload("res://assets/audio/SFX/nafas.mp3")
const EXHALE_STREAM: AudioStream = preload("res://assets/audio/SFX/nafas_keluar.mp3")

const ONE_SHOT_POOL_SIZE := 6
const DEFAULT_CLICK_DB := -4.0
const DEFAULT_CRUNCH_DB := -2.0
const DEFAULT_BREATH_DB := -3.0
const EXHALE_DELAY_SECONDS := 0.12
const MIN_HEARTBEAT_INTERVAL := 0.80
const MAX_HEARTBEAT_INTERVAL := 1.40
const MIN_HEARTBEAT_DB := -12.0
const MAX_HEARTBEAT_DB := -2.0

var _one_shot_pool: Array[AudioStreamPlayer] = []
var _one_shot_index := 0
var _breath_player: AudioStreamPlayer
var _heartbeat_player: AudioStreamPlayer
var _breath_cycle_token := 0
var _exhale_pending := false
var _heartbeat_intensity := 0.0
var _heartbeat_cooldown := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_disable_mp3_loop(CLICK_STREAM)
	_disable_mp3_loop(CRUNCH_STREAM)
	_disable_mp3_loop(HEARTBEAT_STREAM)
	_disable_mp3_loop(INHALE_STREAM)
	_disable_mp3_loop(EXHALE_STREAM)

	for i in range(ONE_SHOT_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "OneShotPlayer%d" % i
		add_child(player)
		_one_shot_pool.append(player)

	_breath_player = AudioStreamPlayer.new()
	_breath_player.name = "BreathPlayer"
	_breath_player.finished.connect(_on_breath_player_finished)
	add_child(_breath_player)

	_heartbeat_player = AudioStreamPlayer.new()
	_heartbeat_player.name = "HeartbeatPlayer"
	add_child(_heartbeat_player)


func _process(delta: float) -> void:
	if _heartbeat_intensity <= 0.0 or get_tree().paused:
		return
	if _heartbeat_cooldown > 0.0:
		_heartbeat_cooldown = maxf(_heartbeat_cooldown - delta, 0.0)
	if _heartbeat_cooldown <= 0.0 and not _heartbeat_player.playing:
		var volume_db := lerpf(MIN_HEARTBEAT_DB, MAX_HEARTBEAT_DB, _heartbeat_intensity)
		_play_heartbeat_stream(volume_db)
		_heartbeat_cooldown = lerpf(
			MAX_HEARTBEAT_INTERVAL,
			MIN_HEARTBEAT_INTERVAL,
			_heartbeat_intensity
		)


func play_click(volume_db: float = DEFAULT_CLICK_DB, pitch_scale: float = 1.0) -> void:
	_play_one_shot(CLICK_STREAM, volume_db, pitch_scale)


func play_crunch(volume_db: float = DEFAULT_CRUNCH_DB) -> void:
	_play_one_shot(CRUNCH_STREAM, volume_db, randf_range(0.94, 1.06))


func play_inhale(volume_db: float = DEFAULT_BREATH_DB) -> void:
	_breath_cycle_token += 1
	_exhale_pending = false
	_breath_player.stop()
	_breath_player.stream = INHALE_STREAM
	_breath_player.volume_db = volume_db
	_breath_player.pitch_scale = randf_range(0.97, 1.03)
	_breath_player.play()


func play_exhale(volume_db: float = DEFAULT_BREATH_DB) -> void:
	_breath_cycle_token += 1
	_exhale_pending = false
	_breath_player.stop()
	_breath_player.stream = EXHALE_STREAM
	_breath_player.volume_db = volume_db
	_breath_player.pitch_scale = randf_range(0.97, 1.03)
	_breath_player.play()


func play_breath_cycle(volume_db: float = DEFAULT_BREATH_DB) -> void:
	_breath_cycle_token += 1
	_exhale_pending = true
	_breath_player.stop()
	_breath_player.stream = INHALE_STREAM
	_breath_player.volume_db = volume_db
	_breath_player.pitch_scale = randf_range(0.97, 1.03)
	_breath_player.play()


func stop_breathing() -> void:
	_breath_cycle_token += 1
	_exhale_pending = false
	if is_instance_valid(_breath_player):
		_breath_player.stop()


func play_heartbeat_once(volume_db: float = -6.0) -> void:
	if not is_instance_valid(_heartbeat_player) or _heartbeat_player.playing:
		return
	_play_heartbeat_stream(volume_db)


func set_heartbeat_intensity(intensity: float) -> void:
	var clamped := clampf(intensity, 0.0, 1.0)
	if clamped <= 0.0:
		stop_heartbeat()
		return
	var was_inactive := _heartbeat_intensity <= 0.0
	_heartbeat_intensity = clamped
	if was_inactive:
		_heartbeat_cooldown = 0.0


func stop_heartbeat() -> void:
	_heartbeat_intensity = 0.0
	_heartbeat_cooldown = 0.0
	if is_instance_valid(_heartbeat_player):
		_heartbeat_player.stop()


func stop_gameplay_sfx() -> void:
	stop_breathing()
	stop_heartbeat()


func _on_breath_player_finished() -> void:
	if not _exhale_pending or _breath_player.stream != INHALE_STREAM:
		return
	_exhale_pending = false
	var token := _breath_cycle_token
	var volume_db := _breath_player.volume_db
	await get_tree().create_timer(EXHALE_DELAY_SECONDS, true).timeout
	if token != _breath_cycle_token or not is_instance_valid(_breath_player):
		return
	_breath_player.stream = EXHALE_STREAM
	_breath_player.volume_db = volume_db
	_breath_player.pitch_scale = randf_range(0.97, 1.03)
	_breath_player.play()


func _play_heartbeat_stream(volume_db: float) -> void:
	_heartbeat_player.stream = HEARTBEAT_STREAM
	_heartbeat_player.volume_db = volume_db
	_heartbeat_player.pitch_scale = 1.0
	_heartbeat_player.play()


func _play_one_shot(stream: AudioStream, volume_db: float, pitch_scale: float) -> void:
	if _one_shot_pool.is_empty():
		return
	var player: AudioStreamPlayer = null
	for candidate in _one_shot_pool:
		if not candidate.playing:
			player = candidate
			break
	if player == null:
		player = _one_shot_pool[_one_shot_index]
		_one_shot_index = (_one_shot_index + 1) % _one_shot_pool.size()
	player.stop()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.play()


func _disable_mp3_loop(stream: AudioStream) -> void:
	var mp3 := stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = false
