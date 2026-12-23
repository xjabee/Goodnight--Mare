extends Line2D
## Fading streak behind the player while dashing or being knocked back.

@export var lifetime := 0.5

var emitting := false
var _ages: Array[float] = []


func _ready() -> void:
	top_level = true
	clear_points()


func _physics_process(delta: float) -> void:
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] > lifetime:
		_ages.pop_front()
		remove_point(0)
	if emitting:
		add_point((get_parent() as Node2D).global_position)
		_ages.append(0.0)
