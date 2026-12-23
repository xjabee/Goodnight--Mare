class_name TilePalette
extends Control
## Clickable tile sheet. Drag to pick a block of tiles.

signal picked

const SCALE := 4.0

var atlas: TileSetAtlasSource
var selection := Rect2i(0, 0, 1, 1)

var _anchor := Vector2i.ZERO


func show_atlas(source: TileSetAtlasSource) -> void:
	if atlas == source:
		return
	atlas = source
	selection = Rect2i(0, 0, 1, 1)
	custom_minimum_size = atlas.texture.get_size() * SCALE
	queue_redraw()


func select(tile: Vector2i) -> void:
	selection = Rect2i(tile, Vector2i.ONE)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_anchor = _tile_at(event.position)
		_select_to(_anchor)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_select_to(_tile_at(event.position))


func _select_to(tile: Vector2i) -> void:
	var from := _anchor.min(tile)
	selection = Rect2i(from, _anchor.max(tile) - from + Vector2i.ONE)
	queue_redraw()
	picked.emit()


func _tile_at(point: Vector2) -> Vector2i:
	var tile := Vector2i(point / (Vector2(atlas.texture_region_size) * SCALE))
	return tile.clamp(Vector2i.ZERO, atlas.get_atlas_grid_size() - Vector2i.ONE)


func _draw() -> void:
	if atlas == null:
		return
	var tile := Vector2(atlas.texture_region_size) * SCALE
	draw_rect(Rect2(Vector2.ZERO, custom_minimum_size), Color(0.25, 0.25, 0.3))
	draw_texture_rect(atlas.texture, Rect2(Vector2.ZERO, custom_minimum_size), false)
	draw_rect(Rect2(Vector2(selection.position) * tile, Vector2(selection.size) * tile), Color.YELLOW, false, 3.0)
