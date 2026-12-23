class_name Level
extends Node2D
## Root of every stage. Owns the wall grid used for enemy path finding.

## Rectangle the camera stays inside.
@export var camera_bounds := Rect2()
## Whether walls cast shadows from the player's light.
@export var wall_shadows := false

var _grid := AStarGrid2D.new()

@onready var walls: TileMapLayer = $Walls
@onready var player: Player = $Player
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	Engine.time_scale = 1.0
	_build_grid()
	player.light.shadow_enabled = wall_shadows
	player.camera.bounds = camera_bounds
	player.camera.snap()
	hud.bind(player)
	for boss in find_children("*", "BossSlime"):
		(boss as BossSlime).defeated.connect(hud.show_ending)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_skip_level"):
		Game.next_level()


func _build_grid() -> void:
	_grid.region = walls.get_used_rect()
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_AT_LEAST_ONE_WALKABLE
	_grid.update()
	for cell in walls.get_used_cells():
		_grid.set_point_solid(cell)


func is_solid(point: Vector2) -> bool:
	return walls.get_cell_source_id(_cell(point)) != -1


## Tile-by-tile route between two world positions. Empty if there is none.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := _nearest_open(_cell(from))
	var end := _nearest_open(_cell(to))
	var path := PackedVector2Array()
	for cell in _grid.get_id_path(start, end):
		path.append(walls.to_global(walls.map_to_local(cell)))
	return path


func _cell(point: Vector2) -> Vector2i:
	return walls.local_to_map(walls.to_local(point))


func _nearest_open(cell: Vector2i) -> Vector2i:
	var last := _grid.region.end - Vector2i.ONE
	cell = cell.clamp(_grid.region.position, last)
	for radius in 4:
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var c := (cell + Vector2i(x, y)).clamp(_grid.region.position, last)
				if not _grid.is_point_solid(c):
					return c
	return cell
