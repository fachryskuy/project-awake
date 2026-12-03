extends Node2D

@export var food_scene: PackedScene   # isi dengan apple.tscn

@onready var hungry_bar: ProgressBar = $HungryBar
@onready var spawn_point: Marker2D = $SpawnPoint

func _ready() -> void:
	$Rahmat/ThroatArea.swallowed.connect(_on_swallowed)
	_spawn_food()

func _spawn_food() -> void:
	var food = food_scene.instantiate()
	add_child(food)
	food.global_position = spawn_point.global_position
	food.tree_exited.connect(_on_food_gone)

func _on_food_gone() -> void:
	await get_tree().create_timer(1.0).timeout
	_spawn_food()

func _on_swallowed(amount: float) -> void:
	hungry_bar.value += amount
