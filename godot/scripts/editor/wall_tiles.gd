class_name WallTiles
## Picks the right wall tile (edge, corner, fill...) from which neighbours are solid.
## The table was derived from the original LDtk levels and reproduces every wall in them.

const SOURCE := 0

## Bit i of the table index is set when neighbour i is solid.
const NEIGHBOURS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
const COLUMNS := 12

## Tile index in cave.png, counted left to right, top to bottom.
const TABLE: PackedByteArray = [
	15, 15, 40, 40, 15, 15, 40, 40, 5, 5, 51, 26, 5, 5, 51, 26,
	3, 3, 50, 50, 3, 3, 24, 24, 4, 4, 44, 19, 4, 4, 18, 25,
	15, 15, 40, 40, 15, 15, 40, 40, 5, 5, 51, 26, 5, 5, 51, 26,
	3, 3, 50, 50, 3, 3, 24, 24, 4, 4, 44, 19, 4, 4, 18, 25,
	16, 16, 28, 28, 16, 16, 28, 28, 39, 39, 43, 43, 39, 39, 45, 43,
	38, 38, 32, 30, 0, 0, 42, 42, 33, 33, 22, 23, 33, 33, 22, 20,
	16, 16, 28, 28, 16, 16, 28, 28, 2, 2, 31, 14, 2, 2, 31, 14,
	38, 38, 32, 32, 38, 38, 42, 12, 7, 7, 11, 9, 7, 7, 34, 49,
	15, 15, 40, 40, 15, 15, 40, 40, 5, 5, 51, 26, 5, 5, 51, 26,
	3, 3, 50, 50, 3, 3, 24, 24, 4, 4, 44, 19, 4, 4, 25, 25,
	15, 15, 40, 40, 15, 15, 40, 40, 5, 5, 51, 26, 5, 5, 51, 26,
	3, 3, 50, 50, 3, 3, 24, 24, 4, 4, 44, 19, 4, 4, 18, 25,
	16, 16, 28, 28, 16, 16, 28, 28, 39, 39, 45, 43, 39, 39, 45, 43,
	0, 0, 30, 30, 0, 0, 12, 12, 6, 6, 10, 46, 6, 6, 48, 48,
	16, 16, 28, 28, 16, 16, 28, 28, 2, 2, 14, 14, 2, 2, 31, 14,
	0, 0, 30, 30, 0, 0, 12, 12, 1, 1, 21, 37, 1, 1, 36, 13,
]


static func pick(layer: TileMapLayer, cell: Vector2i, area: Rect2i) -> Vector2i:
	var mask := 0
	for i in NEIGHBOURS.size():
		var c := cell + NEIGHBOURS[i]
		if not area.has_point(c) or layer.get_cell_source_id(c) != -1:
			mask |= 1 << i
	return Vector2i(TABLE[mask] % COLUMNS, TABLE[mask] / COLUMNS)
