extends LevelDefinition

const CHARACTER_ART: Texture2D = preload("res://assets/character/Pacar MC.png")
const CHARACTER_PORTRAIT: Texture2D = preload("res://assets/character/Anna_TextBox.png")

const LINES: Array[Dictionary] = [
	{
		"speaker": "Anna",
		"segments": [{"text": "Kamu akhirnya bangun. Aku khawatir sekali.", "speed": 8.0}],
	},
	{
		"speaker": "Anna",
		"segments": [
			{"text": "Dokter bilang kamu harus tetap makan dan bertahan.", "speed": 7.0},
		],
	},
	{
		"speaker": "Kamu",
		"player_input": true,
		"segments": [{"text": "aku akan berusaha"}],
	},
	{
		"speaker": "Anna",
		"segments": [{"text": "Aku akan tetap di sini menemanimu.", "speed": 8.0}],
	},
]


func get_level_name() -> String:
	return "Level 2"


func get_character_art() -> Texture2D:
	return CHARACTER_ART


func get_character_portrait() -> Texture2D:
	return CHARACTER_PORTRAIT


func get_dialogue_lines() -> Array[Dictionary]:
	return LINES
