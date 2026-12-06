extends Control

const MENU_SCENE := "res://Scene/main_menu.tscn"
const DOCTOR_PORTRAIT: Texture2D = preload("res://assets/character/Doctor_TextBox.png")
const BG_BERHADAPAN: Texture2D = preload(
	"res://assets/Ending/Ending Game_berhadapan.jpg"
)
const BG_JABAT_TANGAN: Texture2D = preload(
	"res://assets/Ending/Ending Game_jabat tangan.jpg"
)
const BG_PERGI: Texture2D = preload(
	"res://assets/Ending/Ending Game_pergi.jpg"
)
const BG_MENGHILANG: Texture2D = preload(
	"res://assets/Ending/Ending Game_menghilang.png"
)

const DIALOGUE_SPEED := 36.0
const FADE_OUT_SECONDS := 0.45
const FADE_IN_SECONDS := 0.45
const IMAGE_SWITCH_PAUSE_SECONDS := 0.15
const PERGI_HOLD_SECONDS := 2.2
const MENGHILANG_HOLD_SECONDS := 2.5

const DIALOGUE_BERHADAPAN: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [{"text": "Johan kamu sudah boleh pulang", "speed": DIALOGUE_SPEED}],
	},
	{
		"speaker": "Johan",
		"segments": [{"text": "Sungguh ?", "speed": DIALOGUE_SPEED}],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [
			{
				"text": "Iya, sungguh. Kamu sudah mengingat semua ‘Basic’ manusia.",
				"speed": DIALOGUE_SPEED,
			}
		],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [
			{
				"text": "Mungkin seluruh ingatanmu akan kembali perlahan",
				"speed": DIALOGUE_SPEED,
			}
		],
	},
	{
		"speaker": "Johan",
		"segments": [{"text": "Aku harap begitu dokter", "speed": DIALOGUE_SPEED}],
	},
	{
		"speaker": "Johan",
		"segments": [
			{
				"text": "Aku tidak sabar untuk kembali menjalani kehidupan biasa",
				"speed": DIALOGUE_SPEED,
			}
		],
	},
	{
		"speaker": "Johan",
		"segments": [
			{
				"text": "Anna menceritakan banyak tentang masa laluku",
				"speed": DIALOGUE_SPEED,
			}
		],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [
			{
				"text": "Terdengar seru. Baiklah, mungkin ini perpisahan kita berdua.",
				"speed": DIALOGUE_SPEED,
			}
		],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [
			{
				"text": "Johan, semoga kamu segera mengingat siapa kamu sebenarnya",
				"speed": DIALOGUE_SPEED,
			}
		],
	},
	{
		"speaker": "Johan",
		"segments": [{"text": "Aku harap juga begitu dokter tenma.", "speed": DIALOGUE_SPEED}],
	},
	{
		"speaker": "Johan",
		"segments": [{"text": "Terimakasih sudah merawatku dokter", "speed": DIALOGUE_SPEED}],
	},
]

const DIALOGUE_JABAT_TANGAN: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [
			{
				"text": "Sudah kewajibanku, sebagai dokter. Jadi, sampai jumpa Johan. Semoga kita bertemu lagi di lain waktu",
				"speed": DIALOGUE_SPEED,
			}
		],
	},
	{
		"speaker": "Johan",
		"segments": [{"text": "Sampai jumpa lagi dokter tenma", "speed": DIALOGUE_SPEED}],
	},
]

@onready var _music: AudioStreamPlayer = $InGameMusic
@onready var _background: TextureRect = %Background
@onready var _dialogue_reader: DialogueReader = %DialogueBox
@onready var _fade_overlay: ColorRect = %FadeOverlay
@onready var _ending_overlay: Control = %EndingOverlay
@onready var _menu_button: Button = %MenuButton

var _section := 0
var _transitioning := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_start_music()
	_background.texture = BG_BERHADAPAN
	_fade_overlay.modulate.a = 1.0
	_ending_overlay.visible = false
	_ending_overlay.modulate.a = 0.0
	_dialogue_reader.dialogue_finished.connect(_on_dialogue_finished)
	_menu_button.pressed.connect(_on_menu_button_pressed)
	_begin_cutscene()


func _begin_cutscene() -> void:
	_transitioning = true
	await _fade_from_black(0.6)
	_start_dialogue(DIALOGUE_BERHADAPAN)
	_transitioning = false


func _start_music() -> void:
	var stream := _music.stream as AudioStreamMP3
	if stream != null:
		stream.loop = true
	_music.play()


func _on_dialogue_finished() -> void:
	if _transitioning:
		return

	_transitioning = true
	match _section:
		0:
			_section = 1
			await _transition_background(BG_JABAT_TANGAN)
			_start_dialogue(DIALOGUE_JABAT_TANGAN)
		1:
			_section = 2
			await _play_departure_sequence()
	_transitioning = false


func _play_departure_sequence() -> void:
	await _transition_background(BG_PERGI)
	await get_tree().create_timer(PERGI_HOLD_SECONDS).timeout
	await _transition_background(BG_MENGHILANG)
	await get_tree().create_timer(MENGHILANG_HOLD_SECONDS).timeout
	await _fade_to_black(0.9)
	await _show_ending_overlay()


func _show_ending_overlay() -> void:
	_ending_overlay.visible = true
	_ending_overlay.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_ending_overlay, "modulate:a", 1.0, 0.8) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)
	await tween.finished
	_menu_button.grab_focus()


func _start_dialogue(lines: Array[Dictionary]) -> void:
	if not _dialogue_reader.start_dialogue(lines):
		push_error("EndingCutscene: could not start dialogue section %d." % _section)


func _transition_background(next_background: Texture2D) -> void:
	await _fade_to_black(FADE_OUT_SECONDS)
	_background.texture = next_background
	await get_tree().create_timer(IMAGE_SWITCH_PAUSE_SECONDS).timeout
	await _fade_from_black(FADE_IN_SECONDS)


func _fade_to_black(duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade_overlay, "modulate:a", 1.0, duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
	await tween.finished


func _fade_from_black(duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade_overlay, "modulate:a", 0.0, duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
	await tween.finished


func _on_menu_button_pressed() -> void:
	_menu_button.disabled = true
	SfxManager.play_click()
	_music.stop()
	GameManager.return_to_menu()
	var error := get_tree().change_scene_to_file(MENU_SCENE)
	if error != OK:
		push_error("EndingCutscene: could not load main menu scene.")
