class_name TutorialOverlay
extends CanvasLayer

## Tutorial pembuka Level 1: pemain membuka mata, mendengar dokter, lalu berlatih napas.
## main.gd mem-pause game, memanggil setup(), lalu menambahkan overlay ini.
## Selama tutorial, hanya mekanik pada langkah aktif yang berjalan.

signal finished

enum Step { OPEN_EYES, INTRO, BREATHING }

const STEPS: Array[int] = [Step.OPEN_EYES, Step.INTRO, Step.BREATHING]
const OPEN_TARGET := 0.999
const INTRO_LINES: Array[Dictionary] = [
	{
		"speaker": "Johan",
		"portrait": null,
		"segments": [{"text": "….", "speed": 2.0}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Jangan bergerak dulu Johan!", "speed": 14.0}],
	},
	{
		"speaker": "Johan",
		"portrait": null,
		"segments": [{"text": "Johan? siapa itu", "speed": 14.0}],
	},
	{
		"speaker": "Dr. Tenma (Dalam Hati)",
		"segments": [{"text": "Diagnosis ku benar, dia mengalami amnesia.", "speed": 14.0}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [
			{"text": "Kamu, namamu Johan. Aku Dr. Tenma. Kita sekarang berada di rumah sakit.", "speed": 14.0}
		],
	},
	{
		"speaker": "Johan",
		"portrait": null,
		"segments": [{"text": "Jo-hann? rumah-sakit?", "speed": 14.0}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Johan bernapas.", "speed": 14.0}],
	},
	{
		"speaker": "Johan",
		"portrait": null,
		"segments": [{"text": "….", "speed": 2.0}],
	},
]
const OPEN_EYES_HINT := (
	"Klik dan tarik kelopak mata ke atas (atau kelopak bawah ke bawah)\n"
	+ "sampai kedua mata terbuka penuh. Tutup mata sesekali untuk mencegah mata kering."
)
const CLOSE_EYES_HINT := "Tutup mata sesekali untuk menjaga kelembapan dan mencegah mata kering."
const BREATHING_HINT := (
	"TUTORIAL NAPAS\n"
	+ "Tetap buka mata. Tunggu lingkaran napas muncul, lalu klik lingkarannya."
)

var _left_eye: EyeMechanic
var _right_eye: EyeMechanic
var _breathing: BreathTargetSystem
var _eat_button: Button
var _dialogue_reader: DialogueReader
var _doctor_portrait: Texture2D
var _original_miss_damage := 0.0
var _left_eye_dryness_multiplier := 1.0
var _right_eye_dryness_multiplier := 1.0
var _eat_button_was_visible := false
var _eat_button_visibility_saved := false
var _step_index := -1
var _done := false

@onready var _instruction_text: Label = %InstructionText
@onready var _skip_button: Button = %CornerSkipButton


func setup(
	left_eye: EyeMechanic,
	right_eye: EyeMechanic,
	breathing: BreathTargetSystem,
	eat_button: Button,
	dialogue_reader: DialogueReader,
	doctor_portrait: Texture2D
) -> void:
	_left_eye = left_eye
	_right_eye = right_eye
	_breathing = breathing
	_eat_button = eat_button
	_dialogue_reader = dialogue_reader
	_doctor_portrait = doctor_portrait


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_instruction_text.visible = false
	_skip_button.pressed.connect(_finish)

	if (
		_left_eye == null
		or _right_eye == null
		or _breathing == null
		or _eat_button == null
		or _dialogue_reader == null
	):
		push_error("TutorialOverlay: setup() must be called before adding the overlay.")
		_finish.call_deferred()
		return

	_original_miss_damage = _breathing.miss_damage
	_left_eye_dryness_multiplier = _left_eye.dryness_multiplier
	_right_eye_dryness_multiplier = _right_eye.dryness_multiplier
	_eat_button_was_visible = _eat_button.visible
	_eat_button_visibility_saved = true
	_eat_button.hide()
	_use_dialogue_font()
	_breathing.target_hit.connect(_on_breathing_target_hit)
	_dialogue_reader.dialogue_finished.connect(_on_intro_dialogue_finished)
	_next_step.call_deferred()


func _process(_delta: float) -> void:
	if _done:
		return
	if _current_step() == Step.OPEN_EYES:
		var left_open := _left_eye.opening >= OPEN_TARGET
		var right_open := _right_eye.opening >= OPEN_TARGET
		if left_open and right_open:
			_next_step()
		elif left_open:
			_instruction_text.text = (
				"Bagus! Sekarang buka juga mata kanan.\n" + CLOSE_EYES_HINT
			)
		elif right_open:
			_instruction_text.text = (
				"Bagus! Sekarang buka juga mata kiri.\n" + CLOSE_EYES_HINT
			)


## Teks petunjuk memakai Label Settings yang sama dengan teks dialog (episode 1),
## jadi kalau font dialog diganti di main.tscn, petunjuk ini ikut berubah.
func _use_dialogue_font() -> void:
	var dialogue_text := _dialogue_reader.get_node_or_null("DialogueText") as Label
	if dialogue_text != null and dialogue_text.label_settings != null:
		_instruction_text.label_settings = dialogue_text.label_settings


func _current_step() -> int:
	if _step_index < 0 or _step_index >= STEPS.size():
		return -1
	return STEPS[_step_index]


func _next_step() -> void:
	if _done:
		return
	_step_index += 1
	if _step_index >= STEPS.size():
		_finish()
		return

	_instruction_text.visible = false
	match STEPS[_step_index]:
		Step.OPEN_EYES:
			_set_breathing_interactive(false)
			_set_eyes_interactive(true)
			_instruction_text.text = OPEN_EYES_HINT
			_instruction_text.visible = true
		Step.INTRO:
			_set_eyes_interactive(false)
			_set_breathing_interactive(false)
			_dialogue_reader.process_mode = Node.PROCESS_MODE_ALWAYS
			if not _dialogue_reader.start_dialogue(INTRO_LINES, _doctor_portrait):
				_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
				_next_step.call_deferred()
		Step.BREATHING:
			_set_eyes_interactive(true)
			_set_eye_dryness(false)
			_set_breathing_interactive(true)
			_instruction_text.text = BREATHING_HINT
			_instruction_text.visible = true


func _on_intro_dialogue_finished() -> void:
	if _current_step() != Step.INTRO:
		return
	_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
	_next_step()


func _input(event: InputEvent) -> void:
	if _done or _current_step() != Step.BREATHING:
		return
	if not event is InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if (
		not _left_eye.is_point_open(mouse_event.position)
		and not _right_eye.is_point_open(mouse_event.position)
	):
		return
	if _breathing.try_hit_target(mouse_event.position):
		get_viewport().set_input_as_handled()


func _on_breathing_target_hit() -> void:
	if _current_step() == Step.BREATHING:
		_next_step()


func _set_eyes_interactive(enabled: bool) -> void:
	var mode := Node.PROCESS_MODE_ALWAYS if enabled else Node.PROCESS_MODE_INHERIT
	for eye in [_left_eye, _right_eye]:
		if is_instance_valid(eye):
			eye.process_mode = mode


func _set_eye_dryness(enabled: bool) -> void:
	var left_multiplier := _left_eye_dryness_multiplier if enabled else 0.0
	var right_multiplier := _right_eye_dryness_multiplier if enabled else 0.0
	if is_instance_valid(_left_eye):
		_left_eye.set_dryness_multiplier(left_multiplier)
	if is_instance_valid(_right_eye):
		_right_eye.set_dryness_multiplier(right_multiplier)


func _set_breathing_interactive(enabled: bool) -> void:
	if not is_instance_valid(_breathing):
		return
	if enabled:
		_breathing.miss_damage = 0.0
		_breathing.process_mode = Node.PROCESS_MODE_ALWAYS
		_breathing.show()
	else:
		_breathing.miss_damage = _original_miss_damage
		_breathing.process_mode = Node.PROCESS_MODE_DISABLED
		_breathing.hide()


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(_dialogue_reader):
		if _current_step() == Step.INTRO:
			_dialogue_reader.cancel_dialogue()
		_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
	_set_breathing_interactive(false)
	if is_instance_valid(_breathing):
		_breathing.process_mode = Node.PROCESS_MODE_INHERIT
		_breathing.show()
	if is_instance_valid(_eat_button) and _eat_button_visibility_saved:
		_eat_button.visible = _eat_button_was_visible
	# Mata yang sempat kering selama tutorial dikembalikan normal.
	_set_eye_dryness(true)
	for eye in [_left_eye, _right_eye]:
		if is_instance_valid(eye):
			eye.dryness = 0.0
			eye.queue_redraw()
	_set_eyes_interactive(false)
	finished.emit()
	queue_free()
