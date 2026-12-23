extends Camera2D
## Cinemachine-style follow: a dead zone, damping, and a hard outer limit.

@export var dead_zone := Vector2(0.171, 0.154)
@export var soft_zone := Vector2(0.8, 0.8)
@export var damping := 1.0

## World rectangle the view must stay inside. Set by the level.
var bounds := Rect2()

@onready var _target: Node2D = get_parent()


func _ready() -> void:
	top_level = true


func snap() -> void:
	global_position = _confine(_target.global_position)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var view := _view_size()
	var dead := view * dead_zone * 0.5
	var soft := view * soft_zone * 0.5
	var pos := global_position
	var offset_to_target := _target.global_position - pos
	pos += (offset_to_target - offset_to_target.clamp(-dead, dead)) * (1.0 - exp(-4.605 * delta / damping))
	offset_to_target = _target.global_position - pos
	pos += offset_to_target - offset_to_target.clamp(-soft, soft)
	global_position = _confine(pos)


func _view_size() -> Vector2:
	return get_viewport_rect().size / zoom


func _confine(pos: Vector2) -> Vector2:
	if not bounds.has_area():
		return pos
	var half := _view_size() * 0.5
	return pos.clamp(bounds.position + half, bounds.end - half)
