class_name BreathingSystem
extends PanelContainer

signal oxygen_changed(value: float)
signal oxygen_depleted

@export_group("Oxygen")
@export var max_oxygen: float = 100.0
@export var starting_oxygen: float = 100.0
@export var drain_per_second: float = 4.0
@export var refill_per_second: float = 25.0

@export_group("Input")
@export var breath_key: Key = KEY_SPACE
@export var auto_start: bool = true

var oxygen: float = 0.0
var drain_multiplier: float = 1.0
var refill_multiplier: float = 1.0
var running: bool = false
var requires_release: bool = false

var _holding := false
var _keyboard_locked := false
var _pointer_locked := false
var _empty_announced := false
var _was_refilling := false
var _was_oxygen_critical := false
var _fill_style: StyleBoxFlat

@onready var _oxygen_bar: ProgressBar = %OxygenBar
@onready var _oxygen_value: Label = %OxygenValue
@onready var _hold_button: Button = %BreathingButton
@onready var _hint_label: Label = %HintLabel
@onready var _hp_bar: ProgressBar = get_node_or_null("%HPBar") as ProgressBar
@onready var _hp_value: Label = get_node_or_null("%HPValue") as Label


func _ready() -> void:
	max_oxygen = maxf(max_oxygen, 1.0)
	starting_oxygen = clampf(starting_oxygen, 0.0, max_oxygen)
	oxygen = starting_oxygen
	_oxygen_bar.max_value = max_oxygen
	_oxygen_bar.value = oxygen

	var fill := _oxygen_bar.get_theme_stylebox("fill")
	if fill is StyleBoxFlat:
		_fill_style = fill.duplicate()
		_oxygen_bar.add_theme_stylebox_override("fill", _fill_style)

	_hold_button.focus_mode = Control.FOCUS_NONE
	_hold_button.button_down.connect(_on_hold_started)
	_hold_button.button_up.connect(_on_hold_ended)
	_update_oxygen_ui()
	set_process(false)
	if auto_start:
		start.call_deferred()


func start() -> void:
	if running:
		return

	running = true
	_empty_announced = oxygen <= 0.0
	_was_refilling = false
	_was_oxygen_critical = oxygen > 0.0 and oxygen <= max_oxygen * 0.25
	_keyboard_locked = Input.is_physical_key_pressed(breath_key)
	_pointer_locked = false
	_sync_requires_release()
	_hold_button.disabled = false
	_hold_button.set_pressed_no_signal(false)
	_update_oxygen_ui()
	set_process(true)


func stop() -> void:
	running = false
	_holding = false
	_keyboard_locked = true
	_pointer_locked = false
	_sync_requires_release()
	set_process(false)
	_hold_button.set_pressed_no_signal(false)
	_hold_button.disabled = true
	_hint_label.text = "Breathing stopped"


func reset() -> void:
	oxygen = clampf(starting_oxygen, 0.0, max_oxygen)
	drain_multiplier = 1.0
	refill_multiplier = 1.0
	_empty_announced = false
	stop()
	start()
	oxygen_changed.emit(oxygen)


func set_drain_multiplier(multiplier: float) -> void:
	drain_multiplier = maxf(multiplier, 0.0)


func set_refill_multiplier(multiplier: float) -> void:
	refill_multiplier = maxf(multiplier, 0.0)


func get_save_state() -> Dictionary:
	return {
		"oxygen": oxygen,
		"drain_multiplier": drain_multiplier,
		"refill_multiplier": refill_multiplier,
	}


func restore_save_state(state: Dictionary) -> void:
	oxygen = clampf(float(state.get("oxygen", starting_oxygen)), 0.0, max_oxygen)
	drain_multiplier = maxf(float(state.get("drain_multiplier", 1.0)), 0.0)
	refill_multiplier = maxf(float(state.get("refill_multiplier", 1.0)), 0.0)
	_holding = false
	_pointer_locked = false
	_keyboard_locked = Input.is_physical_key_pressed(breath_key)
	_empty_announced = oxygen <= 0.0
	_sync_requires_release()
	_hold_button.set_pressed_no_signal(false)
	_update_oxygen_ui()
	oxygen_changed.emit(oxygen)


func set_health_display(current: float, maximum: float) -> void:
	if _hp_bar == null:
		return
	_hp_bar.max_value = maxf(maximum, 1.0)
	_hp_bar.value = clampf(current, 0.0, _hp_bar.max_value)
	if _hp_value != null:
		_hp_value.text = str(roundi(current))


func _process(delta: float) -> void:
	if get_tree().paused or not running:
		return

	var key_pressed := Input.is_physical_key_pressed(breath_key)
	if not key_pressed:
		_keyboard_locked = false
	_sync_requires_release()
	var keyboard_holds := key_pressed and not _keyboard_locked
	var audio := get_node_or_null("/root/AudioManager")
	var refilling := not requires_release and (_holding or keyboard_holds)
	if refilling and not _was_refilling:
		var low_ox := oxygen <= max_oxygen * 0.25
		if audio != null:
			audio.call("play_sfx", "breath_heavy" if low_ox else "breath_inhale")
	elif not refilling and _was_refilling:
		if audio != null:
			audio.call("play_sfx", "breath_exhale")
	_was_refilling = refilling

	if refilling:
		oxygen = minf(max_oxygen, oxygen + refill_per_second * refill_multiplier * delta)
		if oxygen >= max_oxygen:
			_lock_until_release(keyboard_holds, _holding)
	else:
		oxygen = maxf(0.0, oxygen - drain_per_second * drain_multiplier * delta)

	var ox_ratio := clampf(oxygen / maxf(max_oxygen, 1.0), 0.0, 1.0)
	if oxygen > 0.0 and ox_ratio <= 0.25:
		if not _was_oxygen_critical:
			_was_oxygen_critical = true
			if audio != null:
				audio.call("play_sfx", "oxygen_critical")
	elif _was_oxygen_critical and ox_ratio >= 0.35:
		_was_oxygen_critical = false
		if audio != null:
			audio.call("play_sfx", "oxygen_recovery")

	_update_oxygen_ui()
	oxygen_changed.emit(oxygen)

	if oxygen <= 0.0:
		if not _empty_announced:
			_empty_announced = true
			if audio != null:
				audio.call("play_sfx", "oxygen_depleted")
			oxygen_depleted.emit()
	elif _empty_announced:
		_empty_announced = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_holding = false
		_pointer_locked = false
		_keyboard_locked = true
		_sync_requires_release()
		_hold_button.set_pressed_no_signal(false)


func _lock_until_release(keyboard_active: bool, pointer_active: bool) -> void:
	if keyboard_active:
		_keyboard_locked = true
	if pointer_active:
		_pointer_locked = true
	_holding = false
	_hold_button.set_pressed_no_signal(false)
	_sync_requires_release()


func _sync_requires_release() -> void:
	requires_release = _keyboard_locked or _pointer_locked


func _on_hold_started() -> void:
	if not running or get_tree().paused:
		return
	_pointer_locked = false
	_holding = true
	_sync_requires_release()
	_update_oxygen_ui()


func _on_hold_ended() -> void:
	_holding = false
	_pointer_locked = false
	_sync_requires_release()
	_update_oxygen_ui()


func _update_oxygen_ui() -> void:
	if not is_node_ready():
		return

	_oxygen_bar.max_value = max_oxygen
	_oxygen_bar.value = oxygen
	_oxygen_value.text = str(roundi(oxygen))

	if _fill_style != null:
		var ratio := clampf(oxygen / maxf(max_oxygen, 1.0), 0.0, 1.0)
		if ratio > 0.5:
			_fill_style.bg_color = Color("#34d399")
		elif ratio > 0.25:
			_fill_style.bg_color = Color("#fbbf24")
		else:
			_fill_style.bg_color = Color("#f87171")

	_hold_button.disabled = not running
	if not running:
		_hint_label.text = "Breathing stopped"
	elif requires_release:
		_hint_label.text = "Release to breathe again."
	elif _holding:
		_hint_label.text = "Breathing in..."
	elif oxygen <= 0.0:
		_hint_label.text = "No oxygen! Hold to breathe."
	else:
		_hint_label.text = "Hold the button or %s to refill oxygen." % OS.get_keycode_string(breath_key).to_upper()
