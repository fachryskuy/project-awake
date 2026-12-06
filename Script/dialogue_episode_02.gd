extends LevelDefinition

const CHARACTER_ART: Texture2D = preload("res://assets/character/Pacar MC.png")
const DOCTOR_ART: Texture2D = preload("res://assets/character/Dokter.png")
const CHARACTER_PORTRAIT: Texture2D = preload("res://assets/character/Anna_TextBox.png")
const DOCTOR_PORTRAIT: Texture2D = preload("res://assets/character/Doctor_TextBox.png")

const LINES: Array[Dictionary] = [
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [{"text": "Selamat sore, Johan. Hari ini ada kejutan untukmu.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Kejutan apa, Dokter?"}],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [
			{"text": "Anna membawa sesuatu. Anna, silakan duduk di kursi samping kasur.", "speed": 12.0}
		],
	},
	{
		"speaker": "Anna",
		"segments": [
			{"text": "Halo, Johan. Aku bawa foto-foto kita dari dulu. Boleh kuceritakan satu per satu?", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Boleh, tapi pelan-pelan ya"}],
	},
	{
		"speaker": "Anna",
		"segments": [
			{"text": "Foto pertama waktu kita SMA. Kamu pakai seragam putih abu-abu dan rambutmu berantakan.", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Aku terlihat seperti apa waktu itu?"}],
	},
	{
		"speaker": "Anna",
		"segments": [
			{"text": "Seperti orang yang selalu telat tapi tetap tersenyum.", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Sepertinya aku orang yang menyenangkan"}],
	},
	{
		"speaker": "Anna",
		"segments": [
			{
				"text": "Menyebalkan juga kadang. Foto kedua, kamu berdiri bersama seorang laki-laki dan perempuan. Itu ayah dan ibumu.",
				"speed": 12.0
			}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Ayah dan ibuku"}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Mereka sekarang di mana?"}],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [
			{"text": "Kami sudah menghubungi mereka. Akhir pekan ini mereka datang.", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Aku takut tidak mengenali mereka"}],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [{"text": "Itu wajar. Yang penting kamu mau mencoba.", "speed": 12.0}],
	},
	{
		"speaker": "Anna",
		"segments": [
			{
				"text": "Foto ketiga, kamu bilang mau mengalahkan Isaac Newton waktu belajar Fisdas buat UAS.",
				"speed": 12.0
			}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Isaac Newton itu siapa?"}],
	},
	{
		"speaker": "Anna",
		"segments": [{"text": "Ilmuwan fisika. Kamu panik soal itu tiap semester.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Fisdas. Kata itu terasa tidak asing"}],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [{"text": "Tubuhmu mengenalinya, meski kepalamu belum.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Dokter, boleh aku minta buku catatan?"}],
	},
	{
		"speaker": "Dr. Tenma",
		"portrait": DOCTOR_PORTRAIT,
		"segments": [{"text": "Ada di laci meja samping kasur. Untuk apa?", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Aku mau menulis nama semua orang di foto ini"}],
	},
	{
		"speaker": "Anna",
		"segments": [{"text": "Tulis namaku dulu, ya.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Sudah kutulis paling atas, Anna"}],
	},
	{
		"speaker": "Anna",
		"segments": [
			{"text": "Besok aku datang lagi dan menceritakan foto yang lain.", "speed": 12.0}
		],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [
			{"text": "Kalau besok aku lupa lagi, catatan ini yang akan mengingatkanku"}
		],
	},
	{
		"speaker": "Anna",
		"segments": [{"text": "Dan aku juga.", "speed": 12.0}],
	},
	{
		"speaker": "Johan",
		"player_input": true,
		"segments": [{"text": "Terima kasih, Anna"}],
	},
]


func get_level_name() -> String:
	return "Day 2"


func get_character_art() -> Texture2D:
	return CHARACTER_ART


func get_additional_character_art() -> Texture2D:
	return DOCTOR_ART


func get_character_portrait() -> Texture2D:
	return CHARACTER_PORTRAIT


func get_dialogue_lines() -> Array[Dictionary]:
	return LINES
