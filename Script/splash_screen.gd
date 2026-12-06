extends Control

const MAIN_MENU_SCENE := "res://Scene/main_menu.tscn"
const FADE_IN_SECONDS := 0.8
const HOLD_SECONDS := 1.5
const FADE_OUT_SECONDS := 0.8

@onready var _fade_overlay: ColorRect = $FadeOverlay


func _ready() -> void:
	var tween := create_tween()
	tween.tween_property(_fade_overlay, "color:a", 0.0, FADE_IN_SECONDS)
	tween.tween_interval(HOLD_SECONDS)
	tween.tween_property(_fade_overlay, "color:a", 1.0, FADE_OUT_SECONDS)
	tween.tween_callback(_open_main_menu)


func _open_main_menu() -> void:
	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if error != OK:
		push_error("SplashScreen: could not open the main menu.")
