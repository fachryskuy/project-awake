extends LevelDefinition

const CHARACTER_ART: Texture2D = preload("res://assets/character/Dokter.png")
const CHARACTER_PORTRAIT: Texture2D = preload("res://assets/character/Doctor_TextBox.png")

const LINES: Array[Dictionary] = [
	{
		"speaker": "Dokter",
		"segments": [{"text": "WOY BANGUN WOY!!!!", "speed": 18.0}],
	},
	{
		"speaker": "Dokter",
		"segments": [
			{"text": "jangan lupa", "speed": 8.0},
			{"pause": 0.8},
			{"text": " nafas boy", "speed": 5.0},
		],
	},
	{
		"speaker": "Kamu",
		"player_input": true,
		"segments": [{"text": "ok sure"}],
	},
	{
		"speaker": "Dokter",
		"segments": [{"text": "Nah begitu, terus bertahan ya.", "speed": 8.0}],
	},
	{
		"speaker": "Dokter",
		"segments": [{"text": "Jangan lupa makan juga ya!", "speed": 8.0}],
	},
]


func get_level_name() -> String:
	return "Level 1"


func get_character_art() -> Texture2D:
	return CHARACTER_ART


func get_character_portrait() -> Texture2D:
	return CHARACTER_PORTRAIT


func get_dialogue_lines() -> Array[Dictionary]:
	return LINES
