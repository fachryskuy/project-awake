extends Control

@export_file("*.tscn") var difficulty_scene: String = "res://Scene/difficulty_select.tscn"
@export_file("*.tscn") var options_scene: String


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_play_button_pressed() -> void:
	if difficulty_scene != "":
		get_tree().change_scene_to_file(difficulty_scene)
	else:
		print("Play scene is not assigned in the Inspector.")


func _on_options_button_pressed() -> void:
	if options_scene != "":
		get_tree().change_scene_to_file(options_scene)
	else:
		print("Tombol OPTIONS diklik! (Scene Options belum diisi di Inspector)")


func _on_quit_button_pressed() -> void:
	get_tree().quit()


func _on_option_button_pressed() -> void:
	pass # Replace with function body.
