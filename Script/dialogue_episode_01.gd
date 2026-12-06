extends LevelDefinition

const CHARACTER_ART: Texture2D = preload("res://assets/character/Dokter.png")
const ANNA_ART: Texture2D = preload("res://assets/character/Pacar MC.png")
const CHARACTER_PORTRAIT: Texture2D = preload("res://assets/character/Doctor_TextBox.png")
const ANNA_PORTRAIT: Texture2D = preload("res://assets/character/Anna_TextBox.png")

const LINES: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Johan, kamu dengar suara itu?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Dengar dokter"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [
			{"text": "Itu hujan. Kamu bisa melihatnya lewat jendela di samping kasurmu.", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Hujan"}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Airnya jatuh dari langit"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Betul sekali.", "speed": 12.0}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Permisi, aku basah kuyup. Di luar deras sekali.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Kamu Anna"}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Iya. Kamu ingat?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Dokter yang cerita"}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Dulu kita sering terjebak hujan sepulang kuliah.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Kita berteduh di mana"}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [
			{"text": "Di halte dekat kampus. Kamu selalu bilang hujan itu bikin ngantuk.", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Aku mau dengar suara hujan lagi"}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Aku di sini. Kita dengar sama-sama.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Terima kasih Anna"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Istirahat ya, Johan.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Selamat tidur dokter"}],
	},
]


func get_level_name() -> String:
	return "Day 1"


func get_character_art() -> Texture2D:
	return CHARACTER_ART


func get_additional_character_art() -> Texture2D:
	return ANNA_ART


func get_character_portrait() -> Texture2D:
	return CHARACTER_PORTRAIT


func get_dialogue_lines() -> Array[Dictionary]:
	return LINES
