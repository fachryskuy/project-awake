class_name TutorialOverlay
extends CanvasLayer

## Tutorial pembuka Level 1: pemain membuka mata, mendengar dokter, berlatih napas, lalu makan.
## main.gd mem-pause game, memanggil setup(), lalu menambahkan overlay ini.
## Selama tutorial, hanya mekanik pada langkah aktif yang berjalan.

signal finished
signal eating_requested

enum Step {
	OPEN_EYES,
	INTRO,
	PLAYER_TYPING,
	CONTINUE_INTRO,
	BREATHING,
	EAT_PROMPT,
	EATING,
	REST_DIALOGUE,
}

const STEPS: Array[int] = [
	Step.OPEN_EYES,
	Step.INTRO,
	Step.PLAYER_TYPING,
	Step.CONTINUE_INTRO,
	Step.BREATHING,
	Step.EAT_PROMPT,
	Step.EATING,
	Step.REST_DIALOGUE,
]
const OPEN_TARGET := 0.999
const PLAYER_TYPING_DIALOGUE_INDEX := 0
const PLAYER_TYPING_TEXT := "Johan siapa itu?"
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
]
const CONTINUE_INTRO_LINES: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "(Diagnosis ku benar, dia mengalami amnesia.)", "speed": 14.0}],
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
const PLAYER_TYPING_HINT := (
	"TUTORIAL MENGETIK\n"
	+ "Ketik dialog Johan yang muncul dengan huruf, spasi, dan tanda baca. "
	+ "Jika salah, tunggu sebentar lalu lanjutkan."
)
const EAT_PROMPT_LINES: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Sekarang coba makan Johan.", "speed": 14.0}],
	},
]
const REST_DIALOGUE_LINES: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Oke baik Johan, istirahat saja dulu.", "speed": 14.0}],
	},
]
const EATING_HINT := (
	"TUTORIAL MAKAN\n"
	+ "Klik tombol makan. Seret makanan ke mulut, lalu tarik rahang ke bawah dan ke atas untuk mengunyah.\n"
	+ "Makan satu apel untuk menyelesaikan tutorial."
)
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
var _typing: TypingSystem
var _dialogue_reader: DialogueReader
var _doctor_portrait: Texture2D
var _original_miss_damage := 0.0
var _left_eye_dryness_multiplier := 1.0
var _right_eye_dryness_multiplier := 1.0
var _eat_button_was_visible := false
var _eat_button_visibility_saved := false
var _eating_screen_open := false
var _player_typing_succeeded := false
var _step_index := -1
var _done := false

@onready var _instruction_text: Label = %InstructionText
@onready var _eat_arrow: Label = %EatArrow


func setup(
	left_eye: EyeMechanic,
	right_eye: EyeMechanic,
	breathing: BreathTargetSystem,
	eat_button: Button,
	typing: TypingSystem,
	dialogue_reader: DialogueReader,
	doctor_portrait: Texture2D
) -> void:
	_left_eye = left_eye
	_right_eye = right_eye
	_breathing = breathing
	_eat_button = eat_button
	_typing = typing
	_dialogue_reader = dialogue_reader
	_doctor_portrait = doctor_portrait


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_instruction_text.visible = false

	if (
		_left_eye == null
		or _right_eye == null
		or _breathing == null
		or _eat_button == null
		or _typing == null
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
	_eat_arrow.size = Vector2(64.0, 64.0)
	get_viewport().size_changed.connect(_position_eat_arrow)
	_use_dialogue_font()
	_breathing.target_hit.connect(_on_breathing_target_hit)
	_dialogue_reader.dialogue_finished.connect(_on_tutorial_dialogue_finished)
	_typing.dialogue_succeeded.connect(_on_tutorial_typing_succeeded)
	_typing.idle_entered.connect(_on_tutorial_typing_idle)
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
		Step.PLAYER_TYPING:
			_set_eyes_interactive(false)
			_set_breathing_interactive(false)
			_instruction_text.text = PLAYER_TYPING_HINT
			_instruction_text.show()
			_typing.process_mode = Node.PROCESS_MODE_ALWAYS
			_typing.set_process_unhandled_key_input(true)
			_player_typing_succeeded = false
			if not _typing.start_dialogue(
				PLAYER_TYPING_DIALOGUE_INDEX, "Johan", PLAYER_TYPING_TEXT
			):
				push_error("TutorialOverlay: could not start Johan's typing tutorial.")
				_typing.process_mode = Node.PROCESS_MODE_INHERIT
				_finish.call_deferred()
		Step.CONTINUE_INTRO:
			_set_eyes_interactive(false)
			_set_breathing_interactive(false)
			_dialogue_reader.process_mode = Node.PROCESS_MODE_ALWAYS
			if not _dialogue_reader.start_dialogue(CONTINUE_INTRO_LINES, _doctor_portrait):
				_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
				_next_step.call_deferred()
		Step.EAT_PROMPT:
			_set_eyes_interactive(false)
			_set_breathing_interactive(false)
			_dialogue_reader.process_mode = Node.PROCESS_MODE_ALWAYS
			if not _dialogue_reader.start_dialogue(EAT_PROMPT_LINES, _doctor_portrait):
				_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
				_next_step.call_deferred()
		Step.REST_DIALOGUE:
			_set_eyes_interactive(false)
			_set_breathing_interactive(false)
			_dialogue_reader.process_mode = Node.PROCESS_MODE_ALWAYS
			if not _dialogue_reader.start_dialogue(REST_DIALOGUE_LINES, _doctor_portrait):
				_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
				_next_step.call_deferred()
		Step.BREATHING:
			_set_eyes_interactive(false)
			_set_eye_dryness(false)
			_set_breathing_interactive(true)
			_instruction_text.text = BREATHING_HINT
			_instruction_text.visible = true
		Step.EATING:
			_set_eyes_interactive(false)
			_set_breathing_interactive(false)
			_show_eat_button_prompt()


func _on_tutorial_dialogue_finished() -> void:
	if (
		_current_step() != Step.INTRO
		and _current_step() != Step.CONTINUE_INTRO
		and _current_step() != Step.EAT_PROMPT
		and _current_step() != Step.REST_DIALOGUE
	):
		return
	_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
	_next_step()


func _on_tutorial_typing_succeeded(index: int) -> void:
	if (
		_done
		or _current_step() != Step.PLAYER_TYPING
		or index != PLAYER_TYPING_DIALOGUE_INDEX
	):
		return
	_player_typing_succeeded = true


func _on_tutorial_typing_idle() -> void:
	if _done or _current_step() != Step.PLAYER_TYPING or not _player_typing_succeeded:
		return
	_player_typing_succeeded = false
	_typing.process_mode = Node.PROCESS_MODE_INHERIT
	_next_step()


func on_eating_screen_returned() -> void:
	if _current_step() != Step.EATING:
		return
	_eating_screen_open = false
	_instruction_text.hide()
	_eat_button.hide()
	_eat_arrow.hide()
	_next_step()


func on_eating_screen_opened() -> void:
	if _current_step() != Step.EATING or not _eating_screen_open:
		return
	_instruction_text.text = EATING_HINT
	_instruction_text.show()


func _show_eat_button_prompt() -> void:
	_eat_button.show()
	_position_eat_arrow()
	_eat_arrow.show()


func _position_eat_arrow() -> void:
	if not is_instance_valid(_eat_button):
		return
	var button_rect := _eat_button.get_global_rect()
	_eat_arrow.position = Vector2(
		button_rect.position.x + button_rect.size.x + 4.0,
		button_rect.position.y + (button_rect.size.y - _eat_arrow.size.y) * 0.5
	)


func _input(event: InputEvent) -> void:
	if _done:
		return
	if _current_step() == Step.EATING:
		if _eating_screen_open:
			return
		if not event is InputEventMouseButton:
			return
		var eat_click := event as InputEventMouseButton
		if not eat_click.pressed or eat_click.button_index != MOUSE_BUTTON_LEFT:
			return
		if not _eat_button.get_global_rect().has_point(eat_click.position):
			return
		_eat_arrow.hide()
		_eating_screen_open = true
		eating_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if _current_step() != Step.BREATHING:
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
			eye.set_interaction_enabled(enabled)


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
		if _dialogue_reader.is_active():
			_dialogue_reader.cancel_dialogue()
		_dialogue_reader.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(_typing):
		if _current_step() == Step.PLAYER_TYPING and _typing.is_active():
			_typing.cancel_dialogue()
		_typing.process_mode = Node.PROCESS_MODE_INHERIT
	_set_breathing_interactive(false)
	if is_instance_valid(_breathing):
		_breathing.process_mode = Node.PROCESS_MODE_INHERIT
		_breathing.show()
	if is_instance_valid(_eat_button) and _eat_button_visibility_saved:
		_eat_button.visible = _eat_button_was_visible
	# Mata yang sempat kering selama tutorial dikembalikan normal.
	_set_eyes_interactive(false)
	_set_eye_dryness(true)
	for eye in [_left_eye, _right_eye]:
		if is_instance_valid(eye):
			eye.set_interaction_enabled(true)
			eye.dryness = 0.0
			eye.queue_redraw()
	finished.emit()
	queue_free()
