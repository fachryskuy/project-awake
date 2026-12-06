extends LevelDefinition

const CHARACTER_ART: Texture2D = preload("res://assets/character/Pacar MC.png")
const DOCTOR_ART: Texture2D = preload("res://assets/character/Dokter.png")
const CHARACTER_PORTRAIT: Texture2D = preload("res://assets/character/Doctor_TextBox.png")
const ANNA_PORTRAIT: Texture2D = preload("res://assets/character/Anna_TextBox.png")

const LINES: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Pagi Johan", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Pagi Dr. Tenma"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Bagaimana kabarmu?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Kabarku?"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Apakah kamu sudah terbiasa membuka matamu?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Sudah Dokter"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Bagaimana dengan nafasmu?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Aku sudah mulai terbiasa dokter"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Hari ini ada yang ingin menemuimu", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Sungguh? Siapa itu?"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Anna! Apakah kamu ingat?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Anna?... Tidak."}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Dokter bagaimana keadaan Johan", "speed": 12.0}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [
			{
				"text": "Cukup baik, keadaan dia sudah lebih baik daripada saat kecelakaan. Tetapi, dia mengalami amnesia",
				"speed": 12.0
			}
		],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Amnesia!?", "speed": 12.0}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Johan apakah kamu mengingatku", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Tidak."}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "….", "speed": 2.0}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [
			{"text": "Namaku Anna, aku teman mu dari kecil. Kita kuliah di IPB!", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Anna."}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Namaku Jo-"}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"pause": 2.0}, {"text": "Johan", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Namaku Johan, salam kenal Anna."}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "IPB itu apa? Anna?"}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Institut Pertanian Bogor!", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Institut Pertanian Bogor?"}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Apakah diriku petani?"}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Tentu tidak, kamu lucu sekali.", "speed": 12.0}],
	},
	{
		"speaker": "Anna",
		"portrait": ANNA_PORTRAIT,
		"segments": [{"text": "Kalau begitu, sampai jumpa besok!", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [
			{"text": "Dokter Tenma. Anna. Aku merasa aneh dengan dia. Dia sangat..."}
		],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Cantik?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Apa itu?"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [
			{"text": "Itu saat kamu melihat seseorang, dan matamu enggan berpaling.", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Enggan berpaling."}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Dadamu terasa hangat, padahal ruangan ini dingin.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Iya. Hangat. Padahal aku tidak ingat dia."}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Kepalamu lupa, Johan. Tubuhmu belum tentu.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Jadi dulu aku mengenalnya dengan baik?"}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [
			{
				"text": "Itu bukan pertanyaan yang bisa kujawab. Kamu sendiri yang harus menemukan jawabannya.",
				"speed": 12.0
			}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Cantik."}],
	},
	{
		"speaker": "Dr. Tenma",
		"segments": [{"text": "Istirahatlah dulu. Besok Anna datang lagi.", "speed": 12.0}],
	},
]


func get_level_name() -> String:
	return "Day 3"


func get_character_art() -> Texture2D:
	return CHARACTER_ART


func get_additional_character_art() -> Texture2D:
	return DOCTOR_ART


func get_character_portrait() -> Texture2D:
	return CHARACTER_PORTRAIT


func get_dialogue_lines() -> Array[Dictionary]:
	return LINES
