extends Area2D

signal swallowed(amount: float)

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("crumb"):
		body.queue_free()
		swallowed.emit(1.0)
