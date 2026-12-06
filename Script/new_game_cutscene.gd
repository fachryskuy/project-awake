extends Control

const GAMEPLAY_SCENE := "res://Scene/main.tscn"
const ANNA_PORTRAIT: Texture2D = preload("res://assets/character/Anna_TextBox.png")
const STUDY_BACKGROUND: Texture2D = preload(
	"res://assets/Cutscenes/Study Date/Study Date Backstory_20261206012833.jpg"
)
const CROSSING_BACKGROUND: Texture2D = preload(
	"res://assets/Cutscenes/Perpisahan Penyebrangan/Background Scene Cross Street Backstory_20261205205347.jpg"
)
const COLLISION_BACKGROUND: Texture2D = preload(
	"res://assets/Cutscenes/Johan Ketabrak/Backstory Ketabrak First Person_20261206035141.jpg"
)
const ANNA_WALKING_SPRITE: Texture2D = preload(
	"res://assets/Cutscenes/Perpisahan Penyebrangan/Pacar MC.png"
)
const JOHAN_WALKING_FRAMES: Array[Texture2D] = [
	preload("res://assets/Cutscenes/Perpisahan Penyebrangan/Movement 1 Johan.png"),
	preload("res://assets/Cutscenes/Perpisahan Penyebrangan/Movement 2 Johan.png"),
	preload("res://assets/Cutscenes/Perpisahan Penyebrangan/Movement 3 Johan.png"),
]

const STUDY_OPENING: Array[Dictionary] = [
	{"speaker": "Johan", "segments": [{"text": "Banyak banget ya materi UASnya", "speed": 36.0}]},
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Hmmm… Iya sih", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Belajar apa dulu ya?", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Fisdas, Matdas, atau kimdas dulu?", "speed": 36.0}]},
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Fisdas lumayan susah sih", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Hmmm.", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Iya juga, gw butuh nilai 80 di UAS biar dapet A.", "speed": 36.0}]},
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Ya kataku belajar Fisdas aja dulu.", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Okelah, OTW mengalahkan Isaac Newton.", "speed": 36.0}]},
]

const STUDY_REFLECTION: Array[Dictionary] = [
	{"speaker": "Johan (Dalam Hati)", "segments": [{"text": "Akhirnya kelar, susah amat ini mekanika, dinamika.", "speed": 36.0}]},
	{"speaker": "Johan (Dalam Hati)", "segments": [{"text": "Anna fokus sekali ya.", "speed": 36.0}]},
	{"speaker": "Johan (Dalam Hati)", "segments": [{"text": "Anna, matanya, rambutnya, parasnya. Sepertinya, Tuhan menciptakanmu dengan sepenuh hati. Tak ada satupun dari dirimu yang kurang", "speed": 36.0}]},
	{"speaker": "Johan (Dalam Hati)", "segments": [{"text": "Bahkan kepribadianmu yang riang, anggun, dan ramahmu itu sangat meneduhkan hatiku Anna. Bagiku, kaulah alasan hidupku", "speed": 36.0}]},
	{"speaker": "Johan (Dalam Hati)", "segments": [{"text": "Anna aku menyukaimu.", "speed": 36.0}]},
	{"speaker": "Johan (Dalam Hati)", "segments": [{"text": "Akankah semua ini kekal di ingatanku?", "speed": 36.0}]},
	{
		"speaker": "Johan (Dalam Hati)",
		"segments": [
			{"text": "Kalau suatu hari semuanya dicabut dariku, biarkan aku menyimpan sedikit saja. Namaku, supaya aku tahu siapa yang baru terbangun.", "speed": 36.0}
		],
	},
	{
		"speaker": "Johan (Dalam Hati)",
		"segments": [
			{"text": "Wajah ayah dan ibuku, supaya aku tahu dari mana aku datang. Teman-temanku, supaya aku tahu aku tak pernah sendirian.", "speed": 36.0}
		],
	},
	{
		"speaker": "Johan (Dalam Hati)",
		"segments": [
			{"text": "Dan Anna, supaya aku tahu untuk apa aku ingin pulang. Jangan ambil cara kakiku melangkah, cara dadaku menarik napas, cara mataku menutup lalu terbuka lagi.", "speed": 36.0}
		],
	},
	{
		"speaker": "Johan (Dalam Hati)",
		"segments": [
			{"text": "Tanpa semua itu, aku bahkan tak tahu bahwa aku pernah hidup.", "speed": 36.0}
		],
	},
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Kenapa?", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Gapapa", "speed": 36.0}]},
]

const CROSSING_BEFORE_FAREWELL: Array[Dictionary] = [
	{"speaker": "Johan", "segments": [{"text": "Akhirnya selesai belajar.", "speed": 36.0}]},
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Iya, akhirnya selesai juga. Aku rasa seru belajar bersamamu", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Hah?", "speed": 36.0}]},
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Bukan apa-apa.", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Besok bisa ga ya.", "speed": 36.0}]},
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Aku percaya kamu bisa johan.", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Semoga ya…", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "Yasudah, goodbye Anna!", "speed": 36.0}]},
]

const CROSSING_FAREWELL: Array[Dictionary] = [
	{"speaker": "Anna", "portrait": ANNA_PORTRAIT, "segments": [{"text": "Iya, sampai jumpa besok Johan!", "speed": 36.0}]},
]

const COLLISION_LINES: Array[Dictionary] = [
	{"speaker": "Johan", "segments": [{"text": "Akankah ini akhir ku?", "speed": 36.0}]},
	{"speaker": "Johan", "segments": [{"text": "……**", "speed": 36.0}]},
]

@onready var _background: TextureRect = %Background
@onready var _johan_sprite: TextureRect = %JohanSprite
@onready var _anna_sprite: TextureRect = %AnnaSprite
@onready var _dialogue_reader: DialogueReader = $DialogueBox
@onready var _blink_overlay: ColorRect = %BlinkOverlay

var _section := 0
var _transitioning := false


func _ready() -> void:
	_background.texture = STUDY_BACKGROUND
	_blink_overlay.modulate.a = 0.0
	_dialogue_reader.dialogue_finished.connect(_on_dialogue_finished)
	_start_dialogue(STUDY_OPENING)


func _on_dialogue_finished() -> void:
	if _transitioning:
		return

	_transitioning = true
	match _section:
		0:
			_section = 1
			await _blink()
			_start_dialogue(STUDY_REFLECTION)
		1:
			_section = 2
			await _blink(CROSSING_BACKGROUND)
			_start_dialogue(CROSSING_BEFORE_FAREWELL)
		2:
			_section = 3
			_show_walking_characters()
			_start_dialogue(CROSSING_FAREWELL)
		3:
			_section = 4
			await _play_walking_slides()
			await _blink(COLLISION_BACKGROUND)
			_johan_sprite.hide()
			_anna_sprite.hide()
			_start_dialogue(COLLISION_LINES)
		4:
			await _fade_to_black()
			var error := get_tree().change_scene_to_file(GAMEPLAY_SCENE)
			if error != OK:
				push_error("NewGameCutscene: could not load the gameplay scene.")
	_transitioning = false


func _start_dialogue(lines: Array[Dictionary]) -> void:
	if not _dialogue_reader.start_dialogue(lines):
		push_error("NewGameCutscene: could not start the next dialogue section.")


func _show_walking_characters() -> void:
	_johan_sprite.texture = JOHAN_WALKING_FRAMES[0]
	_anna_sprite.texture = ANNA_WALKING_SPRITE
	_johan_sprite.show()
	_anna_sprite.show()


func _play_walking_slides() -> void:
	for frame_index in range(1, JOHAN_WALKING_FRAMES.size()):
		_johan_sprite.texture = JOHAN_WALKING_FRAMES[frame_index]
		await get_tree().create_timer(0.55).timeout


func _blink(next_background: Texture2D = null) -> void:
	var close_tween := create_tween()
	close_tween.tween_property(_blink_overlay, "modulate:a", 1.0, 0.12)
	await close_tween.finished

	if next_background != null:
		_background.texture = next_background

	await get_tree().create_timer(0.08).timeout
	var open_tween := create_tween()
	open_tween.tween_property(_blink_overlay, "modulate:a", 0.0, 0.18)
	await open_tween.finished


func _fade_to_black() -> void:
	var tween := create_tween()
	tween.tween_property(_blink_overlay, "modulate:a", 1.0, 0.25)
	await tween.finished
