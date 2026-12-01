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
var running: bool = false

var _holding := false
var _keyboard_locked := false
var _empty_announced := false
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
	_keyboard_locked = Input.is_physical_key_pressed(breath_key)
	_hold_button.disabled = false
	_hold_button.set_pressed_no_signal(false)
	_update_oxygen_ui()
	set_process(true)


func stop() -> void:
	running = false
	_holding = false
	_keyboard_locked = true
	set_process(false)
	_hold_button.set_pressed_no_signal(false)
	_hold_button.disabled = true
	_hint_label.text = "Breathing stopped"


func reset() -> void:
	oxygen = clampf(starting_oxygen, 0.0, max_oxygen)
	drain_multiplier = 1.0
	_empty_announced = false
	stop()
	start()
	oxygen_changed.emit(oxygen)


func set_drain_multiplier(multiplier: float) -> void:
	drain_multiplier = maxf(multiplier, 0.0)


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
	var keyboard_holds := key_pressed and not _keyboard_locked
	var refilling := _holding or keyboard_holds

	if refilling:
		oxygen = minf(max_oxygen, oxygen + refill_per_second * delta)
	else:
		oxygen = maxf(0.0, oxygen - drain_per_second * drain_multiplier * delta)

	_update_oxygen_ui()
	oxygen_changed.emit(oxygen)

	if oxygen <= 0.0:
		if not _empty_announced:
			_empty_announced = true
			oxygen_depleted.emit()
	elif _empty_announced:
		_empty_announced = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_holding = false
		_keyboard_locked = true
		_hold_button.set_pressed_no_signal(false)


func _on_hold_started() -> void:
	if not running or get_tree().paused:
		return
	_holding = true
	_update_oxygen_ui()


func _on_hold_ended() -> void:
	_holding = false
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
	elif _holding:
		_hint_label.text = "Breathing in..."
	elif oxygen <= 0.0:
		_hint_label.text = "No oxygen! Hold to breathe."
	else:
		_hint_label.text = "Hold the button or %s to refill oxygen." % OS.get_keycode_string(breath_key).to_upper()
