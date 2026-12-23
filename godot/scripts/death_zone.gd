extends Area2D
## Restarts the level if the player falls in, and removes enemies that do.


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		Game.restart_level()
	elif body is Slime:
		body.queue_free()
