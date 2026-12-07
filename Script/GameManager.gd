extends Node

enum State { PLAYING, PAUSED, GAME_OVER, TRANSITION }

signal state_changed(new_state: State, previous_state: State)

const DEFAULT_DIFFICULTY := "normal"

var current_state: State = State.PLAYING
var previous_state: State = State.PLAYING
var selected_difficulty: String = DEFAULT_DIFFICULTY


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_unhandled_key_input(true)


func is_playing() -> bool:
	return current_state == State.PLAYING


func is_paused() -> bool:
	return current_state == State.PAUSED


func is_game_over() -> bool:
	return current_state == State.GAME_OVER


func is_transitioning() -> bool:
	return current_state == State.TRANSITION


func set_selected_difficulty(difficulty: String) -> void:
	selected_difficulty = difficulty


func get_selected_difficulty() -> String:
	return selected_difficulty


func start_game() -> void:
	get_tree().paused = false
	previous_state = State.PLAYING
	_set_state(State.PLAYING)


func pause_game() -> bool:
	if current_state != State.PLAYING:
		return false
	previous_state = current_state
	_set_state(State.PAUSED)
	get_tree().paused = true
	return true


func resume_game() -> bool:
	if current_state != State.PAUSED:
		return false
	var restored := previous_state
	if restored != State.PLAYING:
		restored = State.PLAYING
	get_tree().paused = false
	_set_state(restored)
	return true


func toggle_pause() -> bool:
	if current_state == State.PAUSED:
		return resume_game()
	return pause_game()


func game_over() -> void:
	if current_state == State.GAME_OVER or current_state == State.TRANSITION:
		return
	previous_state = current_state
	_set_state(State.GAME_OVER)
	get_tree().paused = true


func begin_transition() -> void:
	get_tree().paused = false
	if current_state == State.TRANSITION:
		return
	previous_state = current_state
	_set_state(State.TRANSITION)


func restart_game() -> void:
	begin_transition()


func return_to_menu() -> void:
	begin_transition()


func _set_state(new_state: State) -> void:
	if new_state == current_state:
		return
	var old_state := current_state
	current_state = new_state
	state_changed.emit(current_state, old_state)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode != KEY_P:
		return

	var current_scene := get_tree().current_scene
	var in_gameplay := current_scene != null and current_scene.is_in_group("gameplay")
	if current_state != State.PAUSED and not in_gameplay:
		return
	if current_scene != null and current_scene.has_method("can_toggle_pause"):
		if not current_scene.can_toggle_pause():
			return

	# P is left typeable while a request is active; pause with Escape or the pause button instead.
	if current_state != State.PAUSED:
		var typing := get_tree().get_first_node_in_group("typing_system")
		if typing != null and typing.has_method("is_active") and typing.is_active():
			return

	if toggle_pause():
		get_viewport().set_input_as_handled()
