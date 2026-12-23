extends Area2D
## Dropped by enemies. Drifts to the player and gives one courage.

@export var speed := 5.0

@onready var _player: Player = get_tree().get_first_node_in_group("player")


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _player:
		global_position = global_position.move_toward(_player.global_position, speed * Units.PX * delta)


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		body.add_courage(1)
		queue_free()
