@tool
extends Area2D
## Portal to the next level.

@export var light_color := Color(0, 0.353, 1):
	set(value):
		light_color = value
		_apply()
## Light radius in Unity units.
@export var light_radius := 10.2:
	set(value):
		light_radius = value
		_apply()

## Mirror the portal and its glow.
@export var faces_right := false:
	set(value):
		faces_right = value
		_apply()


func _ready() -> void:
	_apply()
	if not Engine.is_editor_hint():
		$Portal.play("default")
		body_entered.connect(func(body: Node2D) -> void:
			if body is Player:
				Game.next_level())


func _apply() -> void:
	if not is_node_ready():
		return
	var light: PointLight2D = $Light
	light.color = light_color
	light.position.x = absf(light.position.x) * (-1.0 if faces_right else 1.0)
	light.rotation = PI if faces_right else 0.0
	$Portal.flip_h = faces_right
	light.texture_scale = light_radius * Units.PX * 2.0 / light.texture.get_width()
