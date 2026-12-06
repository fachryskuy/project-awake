class_name TutorialOverlay
extends CanvasLayer

## Tutorial pembuka Level 1: dokter berbicara, lalu pemain diminta membuka mata.
## main.gd mem-pause game, memanggil setup(), lalu menambahkan overlay ini.
## Selama tutorial hanya kedua mata dan kotak dialog yang tetap berjalan.

signal finished

enum Step { INTRO, OPEN_EYES }

const STEPS: Array[int] = [Step.INTRO, Step.OPEN_EYES]
const OPEN_TARGET := 0.5
const INTRO_LINES: Array[Dictionary] = [
	{
		"speaker": "Dokter",
		"segments": [{"text": "Kamu sudah sadar?", "speed": 14.0}],
	},
	{
		"speaker": "Dokter",
		"segments": [{"text": "Haloooo.", "speed": 14.0}],
	},
]
const OPEN_EYES_HINT := (
	"Klik lalu tarik kelopak mata ke atas untuk membuka mata\n"
	+ "(kelopak bawah juga bisa ditarik ke bawah)"
)

var _left_eye: EyeMechanic
var _right_eye: EyeMechanic
var _dialogue_reader: DialogueReader
var _doctor_portrait: Texture2D
var _step_index := -1
var _done := false

@onready var _eye_hint: Label = %EyeHint
@onready var _skip_button: Button = %CornerSkipButton


func setup(
	left_eye: EyeMechanic,
	right_eye: EyeMechanic,
	dialogue_reader: DialogueReader,
	doctor_portrait: Texture2D
) -> void:
	_left_eye = left_eye
	_right_eye = right_eye
	_dialogue_reader = dialogue_reader
	_doctor_portrait = doctor_portrait


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_eye_hint.visible = false
	_skip_button.pressed.connect(_finish)

	if _left_eye == null or _right_eye == null or _dialogue_reader == null:
		push_error("TutorialOverlay: setup() must be called before adding the overlay.")
		_finish.call_deferred()
		return

	_use_dialogue_font()
	_set_eyes_interactive(true)
	_dialogue_reader.dialogue_finished.connect(_on_intro_dialogue_finished)
	_next_step.call_deferred()


func _process(_delta: float) -> void:
	if _done or _current_step() != Step.OPEN_EYES:
		return

	var left_open := _left_eye.opening >= OPEN_TARGET
	var right_open := _right_eye.opening >= OPEN_TARGET
	if left_open and right_open:
		_next_step()
	elif left_open:
		_eye_hint.text = "Bagus! Sekarang buka juga mata kanan dengan cara yang sama"
	elif right_open:
		_eye_hint.text = "Bagus! Sekarang buka juga mata kiri dengan cara yang sama"
	else:
		_eye_hint.text = OPEN_EYES_HINT


## Teks petunjuk memakai Label Settings yang sama dengan teks dialog (episode 1),
## jadi kalau font dialog diganti di main.tscn, petunjuk ini ikut berubah.
func _use_dialogue_font() -> void:
	var dialogue_text := _dialogue_reader.get_node_or_null("DialogueText") as Label
	if dialogue_text != null and dialogue_text.label_settings != null:
		_eye_hint.label_settings = dialogue_text.label_settings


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

	_eye_hint.visible = false
	match STEPS[_step_index]:
		Step.INTRO:
			_dialogue_reader.process_mode = Node.PROCESS_MODE_ALWAYS
			if not _dialogue_reader.start_dialogue(INTRO_LINES, _doctor_portrait):
				_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
				_next_step.call_deferred()
		Step.OPEN_EYES:
			_eye_hint.text = OPEN_EYES_HINT
			_eye_hint.visible = true


func _on_intro_dialogue_finished() -> void:
	if _current_step() != Step.INTRO:
		return
	_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
	_next_step()


func _set_eyes_interactive(enabled: bool) -> void:
	var mode := Node.PROCESS_MODE_ALWAYS if enabled else Node.PROCESS_MODE_INHERIT
	for eye in [_left_eye, _right_eye]:
		if is_instance_valid(eye):
			eye.process_mode = mode


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(_dialogue_reader):
		if _current_step() == Step.INTRO:
			_dialogue_reader.cancel_dialogue()
		_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
	# Mata yang sempat kering selama tutorial dikembalikan normal.
	for eye in [_left_eye, _right_eye]:
		if is_instance_valid(eye):
			eye.dryness = 0.0
			eye.queue_redraw()
	_set_eyes_interactive(false)
	finished.emit()
	queue_free()
