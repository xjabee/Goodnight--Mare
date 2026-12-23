class_name EditorOverlay
extends Node2D
## Draws the grid, object outlines and brush preview over the level.

var editor: LevelEditor


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if editor.level == null:
		return
	var px := 1.0 / editor.camera.zoom.x
	var bounds := Rect2(editor.origin, Vector2(editor.area.size) * LevelEditor.CELL)
	if editor.show_grid and editor.camera.zoom.x > 0.35:
		_draw_grid(bounds.intersection(editor.view_rect()))
	draw_rect(bounds, Color(1, 1, 1, 0.6), false, 2.0 * px)

	var font := ThemeDB.fallback_font
	for node in editor.objects():
		var rect := editor.object_rect(node)
		var color := editor.object_color(node)
		if node is CollisionShape2D:
			draw_rect(rect, Color(color, 0.2))
		var selected := node == editor.selected
		draw_rect(rect, Color.YELLOW if selected else Color(color, 0.7), false, (4.0 if selected else 2.0) * px)
		# Text is drawn scaled so it stays readable at every zoom.
		draw_set_transform(rect.position - Vector2(0, 6) * px, 0.0, Vector2.ONE * px)
		draw_string(font, Vector2.ZERO, editor.object_label(node), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
		draw_set_transform(Vector2.ZERO)

	var preview := editor.preview_rect()
	if preview.has_area():
		var ghost := editor.preview_texture()
		if ghost:
			# A negative width mirrors the texture in place.
			var shape := Vector2(-1 if ghost.mirrored else 1, 1) * preview.size
			draw_texture_rect_region(ghost.texture, Rect2(preview.position, shape), ghost.region, Color(1, 1, 1, 0.6))
		draw_rect(preview, Color.YELLOW, false, 2.0 * px)


func _draw_grid(visible_area: Rect2) -> void:
	if not visible_area.has_area():
		return
	var lines := PackedVector2Array()
	var from := ((visible_area.position - editor.origin) / LevelEditor.CELL).floor()
	var to := ((visible_area.end - editor.origin) / LevelEditor.CELL).ceil()
	for x in range(int(from.x), int(to.x) + 1):
		var at := editor.origin.x + x * LevelEditor.CELL
		lines.append_array([Vector2(at, visible_area.position.y), Vector2(at, visible_area.end.y)])
	for y in range(int(from.y), int(to.y) + 1):
		var at := editor.origin.y + y * LevelEditor.CELL
		lines.append_array([Vector2(visible_area.position.x, at), Vector2(visible_area.end.x, at)])
	# The default width stays one screen pixel wide at every zoom.
	draw_multiline(lines, Color(1, 1, 1, 0.12))
