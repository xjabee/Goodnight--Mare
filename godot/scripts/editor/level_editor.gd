class_name LevelEditor
extends Node2D
## In-game level editor. F2 switches between editing and playing.
## In the project it edits the same level scenes Godot does. A standalone build
## saves its own copies in the player's user folder instead (Game.save_dir).

enum Tool { SELECT, WALLS, TILES, DEATH_ZONE, OBJECT }

const CELL := Units.PX
const MAX_BRUSH := 9
const PAN_SPEED := 1400.0
const ZOOM_STEP := 1.2
const PANEL_WIDTH := 430.0
const TOOLS_WIDTH := 215.0
const EMPTY := Vector4i(-1, -1, -1, 0)
const MIRRORED := TileSetAtlasSource.TRANSFORM_FLIP_H
const DEATH_COLOR := Color(1, 0.3, 0.3)

## What can be placed. "rect" is the clickable outline around the object's origin.
const OBJECTS := {
	"Slime": {
		scene = "res://scenes/slime.tscn", parent = "Slimes",
		rect = Rect2(-40, -36, 80, 74), color = Color(0.5, 1, 0.4)},
	"Baby slime": {
		scene = "res://scenes/baby_slime.tscn", parent = "Slimes",
		rect = Rect2(-14, -14, 28, 28), color = Color(0.7, 1, 0.5)},
	"Falling platform": {
		scene = "res://scenes/falling_platform.tscn", parent = "Platforms",
		rect = Rect2(-97, -12, 194, 48), color = Color(1, 0.75, 0.3)},
	"Boss slime": {
		scene = "res://scenes/boss_slime.tscn", parent = "",
		rect = Rect2(-276, -215, 552, 430), color = Color(1, 0.5, 0.2)},
	"Portal": {
		scene = "res://scenes/end_zone.tscn", parent = "",
		rect = Rect2(-32, -64, 64, 128), color = Color(0.4, 0.7, 1)},
}
const PLAYER_RECT := Rect2(-20, -36, 40, 70)

const LAYERS := {
	"Walls (solid)": "Walls",
	"Decoration behind walls": "DecorationBack",
	"Decoration in front": "DecorationFront",
}

const HINTS := {
	Tool.SELECT: "Click to select, drag to move (Ctrl snaps to the grid), Delete or right-click removes, F mirrors a portal",
	Tool.WALLS: "Drag to build walls, right-drag to dig. Shift+drag fills a box. [ and ] change brush size",
	Tool.TILES: "Pick tiles on the right (drag for a block). Right-drag erases, Shift+drag fills a box, Alt+click copies a tile, M mirrors",
	Tool.DEATH_ZONE: "Drag a box. The player restarts and slimes die inside it. Right-click removes one",
	Tool.OBJECT: "Click to place, drag to move (Ctrl snaps to the grid), right-click removes",
}

## Set before the editor enters the tree.
var start_index := 0
var start_at := Vector2.INF

var level: Level
## Top-left corner of the level in the world, and its size in tiles.
var origin := Vector2.ZERO
var area := Rect2i()
var selected: Node2D
var show_grid := true
var camera := Camera2D.new()

var _path := ""
var _tool := Tool.SELECT
var _object_type := "Slime"
var _brush := 1
var _mirror := false
var _lighting := false
var _undo := UndoRedo.new()
var _saved_version := 1
## View-only property changes, undone while the level is being packed.
var _overrides: Array[Array] = []

var _mouse := Vector2.ZERO
var _over_canvas := false
var _panning := false
## Mouse button currently painting, or 0.
var _painting := 0
var _boxing := false
var _drag_from := Vector2i.ZERO
var _last_cell := Vector2i.ZERO
## Cell -> contents before the stroke.
var _stroke := {}
var _stroke_layer: TileMapLayer
var _moving := false
var _move_offset := Vector2.ZERO
var _move_from := Vector2.ZERO
var _message_left := 0.0

var _holder := Node2D.new()
var _ui := CanvasLayer.new()
var _level_menu := OptionButton.new()
var _save_button: Button
var _undo_button: Button
var _redo_button: Button
var _light_button: Button
var _tool_buttons := ButtonGroup.new()
var _tile_panel: Control
var _layer_menu := OptionButton.new()
var _mirror_button: Button
var _palette := TilePalette.new()
var _brush_label := Label.new()
var _status := Label.new()
var _coords := Label.new()
var _unsaved_dialog := ConfirmationDialog.new()
var _unsaved_then := Callable()
var _new_dialog := ConfirmationDialog.new()
var _new_name := LineEdit.new()
var _new_width := SpinBox.new()
var _new_height := SpinBox.new()
var _remove_dialog := ConfirmationDialog.new()
var _share_dialog := FileDialog.new()
var _open_dialog := FileDialog.new()
var _import_dialog := ConfirmationDialog.new()
var _import_replace_button: Button
## The level read from a shared file, waiting for the player's choice.
var _imported := {}
var _restore_button: Button
var _restore_dialog := ConfirmationDialog.new()

var dirty: bool:
	get:
		return _undo.get_version() != _saved_version


func _ready() -> void:
	_holder.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_holder)
	add_child(camera)
	var overlay_layer := CanvasLayer.new()
	overlay_layer.follow_viewport_enabled = true
	overlay_layer.layer = 2
	add_child(overlay_layer)
	var overlay := EditorOverlay.new()
	overlay.editor = self
	overlay_layer.add_child(overlay)
	_ui.layer = 3
	add_child(_ui)
	_build_ui()
	open_level(Game.levels.paths[start_index], start_at)


func _enter_tree() -> void:
	# On the way back from a test the camera enters the tree after this node does.
	if level:
		camera.make_current.call_deferred()


func _exit_tree() -> void:
	_panning = false
	_finish_drag()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_undo.clear_history()
		_undo.free()


#region Level loading, saving and testing

func open_level(path: String, look_at_point := Vector2.INF) -> void:
	# The edit state lets Godot save only what differs from each object's own scene.
	var scene: PackedScene = load(path)
	_show_level(scene.instantiate(_edit_state(PackedScene.GEN_EDIT_STATE_MAIN)), path, look_at_point)


func _show_level(new_level: Level, path: String, look_at_point := Vector2.INF) -> void:
	selected = null
	_overrides.clear()
	_undo.clear_history()
	_saved_version = _undo.get_version()
	if level:
		_holder.remove_child(level)
		level.free()
	_path = path
	level = new_level
	_holder.add_child(level)
	level.player.camera.enabled = false
	var background: ColorRect = level.get_node("Background")
	origin = background.position
	area = Rect2i(Vector2i.ZERO, Vector2i((background.size / CELL).round()))
	_refresh_view()
	_refresh_level_menu()
	_show_layer()
	camera.make_current()
	camera.zoom = Vector2.ONE * 0.8
	camera.position = level.player.position if look_at_point == Vector2.INF else look_at_point
	_say("Opened %s" % path.get_file())


## Edit states only exist in Godot itself. Standalone builds save a few extra
## default values without them, which changes nothing in play.
func _edit_state(state: PackedScene.GenEditState) -> PackedScene.GenEditState:
	return state if Game.in_project() else PackedScene.GEN_EDIT_STATE_DISABLED


func save() -> bool:
	_finish_drag()
	var packed := _pack()
	var path := Game.save_dir() + _path.get_file()
	DirAccess.make_dir_recursive_absolute(Game.save_dir())
	var error := ResourceSaver.save(packed, path) if packed else FAILED
	if error != OK:
		_say("Could not save %s: %s" % [_path.get_file(), error_string(error)])
		return false
	# Make the game use the new version without a restart.
	packed.take_over_path(path)
	_saved_version = _undo.get_version()
	if path != _path:
		# First save of a built-in level in a standalone build: play the copy from now on.
		Game.levels.paths[_level_index()] = path
		_path = path
		if not _save_list():
			return false
	var warning := ""
	if level.find_children("*", "BossSlime").is_empty() \
			and not objects().any(func(n: Node2D) -> bool: return type_of(n) == "Portal"):
		warning = ". It has no portal or boss, so it can't be finished"
	_say("Saved %s%s" % [_path.get_file(), warning])
	return true


## Plays the level as it is now, saved or not. Optionally starts at a given point.
func play(from := Vector2.INF) -> void:
	_finish_drag()
	var start := level.player.position
	if from != Vector2.INF:
		level.player.position = from
	var packed := _pack()
	level.player.position = start
	if packed:
		Game.playtest(packed)


func confirm_unsaved(then: Callable) -> void:
	_finish_drag()
	if not dirty:
		then.call()
		return
	_unsaved_then = then
	_unsaved_dialog.dialog_text = "%s has unsaved changes." % _path.get_file()
	_unsaved_dialog.popup_centered()


func _pack() -> PackedScene:
	_restore_overrides()
	var packed := PackedScene.new()
	var error := packed.pack(level)
	_refresh_view()
	if error != OK:
		_say("Could not build the level: %s" % error_string(error))
		return null
	return packed


## Hides what gets in the way of editing. Never ends up in the saved level.
func _refresh_view() -> void:
	_restore_overrides()
	_override(level.hud, "visible", false)
	_override(level.hud, "process_mode", Node.PROCESS_MODE_DISABLED)
	if not _lighting:
		for node in level.find_children("*", "CanvasModulate", true, false):
			_override(node, "visible", false)
		for node in level.find_children("*", "PointLight2D", true, false):
			_override(node, "visible", false)


func _override(node: Node, property: StringName, value: Variant) -> void:
	_overrides.append([node, property, node.get(property)])
	node.set(property, value)


func _restore_overrides() -> void:
	for entry in _overrides:
		if is_instance_valid(entry[0]):
			entry[0].set(entry[1], entry[2])
	_overrides.clear()


func _create_level(file_name: String, size: Vector2i) -> void:
	var data := LevelFile.blank(file_name, size)
	var pixels := Vector2(size) * CELL
	var floor_y := (size.y - 4) * CELL
	data.player = Vector2(CELL * 5.0, floor_y - 34.0)
	data.objects = [{type = "Portal", position = Vector2(pixels.x - CELL * 3.0, floor_y - 64.0), properties = {}}]
	data.death_zones = [Rect2(-pixels.x * 0.5, pixels.y + CELL * 7.0, pixels.x * 2.0, CELL * 2.0)]
	var root := LevelFile.build(data, _edit_state(PackedScene.GEN_EDIT_STATE_INSTANCE))
	# An empty room: walls and ceiling 2 thick, floor 4 thick.
	var walls: TileMapLayer = root.get_node("Walls")
	var room := Rect2i(2, 2, size.x - 4, size.y - 6)
	for y in size.y:
		for x in size.x:
			if not room.has_point(Vector2i(x, y)):
				walls.set_cell(Vector2i(x, y), WallTiles.SOURCE, Vector2i.ONE)
	for cell in walls.get_used_cells():
		walls.set_cell(cell, WallTiles.SOURCE, WallTiles.pick(walls, cell, Rect2i(Vector2i.ZERO, size)))
	if _add_level(root, file_name):
		_say("Created %s. It plays after the level you had open" % _path.get_file())


## Saves a newly built level, puts it after the current one and opens it.
func _add_level(root: Node2D, file_name: String) -> bool:
	DirAccess.make_dir_recursive_absolute(Game.save_dir())
	var path := Game.save_dir() + file_name + ".tscn"
	var packed := PackedScene.new()
	var error := packed.pack(root)
	root.free()
	if error == OK:
		error = ResourceSaver.save(packed, path)
	if error != OK:
		_say("Could not create %s: %s" % [path.get_file(), error_string(error)])
		return false
	packed.take_over_path(path)
	Game.levels.paths.insert(_level_index() + 1, path)
	if not _save_list():
		return false
	open_level(path)
	return true


func _ask_share() -> void:
	_finish_drag()
	_share_dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	_share_dialog.current_file = _path.get_file().get_basename() + "." + LevelFile.EXTENSION
	_share_dialog.popup_centered(Vector2i(1200, 800))


## Writes the level as it is now, saved or not, to a file that can be sent.
func share(path: String) -> bool:
	if path.get_extension() != LevelFile.EXTENSION:
		path += "." + LevelFile.EXTENSION
	var data := LevelFile.describe(level, _path.get_file().get_basename(), area.size, objects())
	var error := LevelFile.write(path, data)
	if error != OK:
		_say("Could not write %s: %s" % [path.get_file(), error_string(error)])
		return false
	_say("Saved %s. Send that file, and open it with Import" % path)
	return true


func ask_import(path: String) -> void:
	_imported = LevelFile.read(path)
	if _imported.has("error"):
		_say("Could not import %s: %s" % [path.get_file(), _imported.error])
		return
	if not _imported.name.is_valid_ascii_identifier():
		_imported.name = "shared_level"
	_imported.name = _imported.name.to_lower()
	var existing := _listed_level(_imported.name)
	_import_dialog.dialog_text = "Import %s?" % _imported.name
	_import_replace_button.visible = existing != ""
	_import_replace_button.text = "Replace %s" % _imported.name
	confirm_unsaved(_import_dialog.popup_centered)


## Path of the level with this name in the game, or "".
func _listed_level(level_name: String) -> String:
	for path in Game.levels.paths:
		if path.get_file().get_basename() == level_name:
			return path
	return ""


func _import_as_new() -> void:
	var file_name: String = _imported.name
	var number := 2
	while _level_exists(file_name):
		file_name = "%s_%d" % [_imported.name, number]
		number += 1
	_imported.name = file_name
	if _add_level(LevelFile.build(_imported, _edit_state(PackedScene.GEN_EDIT_STATE_INSTANCE)), file_name):
		_say("Imported as %s. It plays after the level you had open" % file_name)


## Shows the imported level in place of the old one. Nothing is overwritten until Save.
func _import_over_existing() -> void:
	var path := _listed_level(_imported.name)
	_show_level(LevelFile.build(_imported, _edit_state(PackedScene.GEN_EDIT_STATE_INSTANCE)), path)
	_saved_version = -1
	_say("Imported over %s. Look it over, then Save to keep it" % path.get_file())


func _level_index() -> int:
	return Game.levels.paths.find(_path)


func _move_level(by: int) -> void:
	var paths := Game.levels.paths
	var from := _level_index()
	var to := from + by
	if to < 0 or to >= paths.size():
		return
	paths[from] = paths[to]
	paths[to] = _path
	if _save_list():
		_say("%s is now level %d of %d" % [_path.get_file(), to + 1, paths.size()])


func _remove_level() -> void:
	var paths := Game.levels.paths
	var index := _level_index()
	var removed := _path.get_file()
	paths.remove_at(index)
	if _save_list():
		open_level(paths[mini(index, paths.size() - 1)])
		_say("Took %s out of the game. The level menu can put it back" % removed)


func _put_back(path: String) -> void:
	Game.levels.paths.insert(_level_index() + 1, path)
	if _save_list():
		open_level(path)
		_say("Put %s back in the game" % path.get_file())


## Level files that are not part of the game right now.
func _unused_levels() -> Array[String]:
	var used := Game.levels.paths.map(func(path: String) -> String: return path.get_file())
	var unused: Array[String] = []
	# The save folder comes first so an edited copy wins over the built-in level.
	for dir: String in [Game.save_dir(), Game.LEVEL_DIR]:
		if not dir.begins_with("res://") and not DirAccess.dir_exists_absolute(dir):
			continue
		for file in ResourceLoader.list_directory(dir):
			if file.ends_with(".tscn") and file not in used:
				used.append(file)
				unused.append(dir + file)
	return unused


## The built-in version of an edited level in a standalone build, or "".
func _original() -> String:
	var original := Game.LEVEL_DIR + _path.get_file()
	return original if original != _path and ResourceLoader.exists(original) else ""


func _restore_original() -> void:
	var original := _original()
	var error := DirAccess.rename_absolute(_path, _path + ".bak")
	if error != OK:
		_say("Could not restore %s: %s" % [_path.get_file(), error_string(error)])
		return
	Game.levels.paths[_level_index()] = original
	_path = original
	if _save_list():
		open_level(original)
		_say("Restored the original. Your version was kept as %s.bak" % original.get_file())


func _save_list() -> bool:
	var error := Game.save_level_list()
	if error != OK:
		_say("Could not save the level order: %s" % error_string(error))
	_refresh_level_menu()
	return error == OK

#endregion
#region Input

func _process(delta: float) -> void:
	_message_left -= delta
	if _message_left <= 0.0:
		_status.text = HINTS[_tool]
	_save_button.text = "Save *" if dirty else "Save"
	_undo_button.disabled = not _undo.has_undo()
	_redo_button.disabled = not _undo.has_redo()
	var cell := _cell_at(_mouse)
	_coords.text = "%d, %d" % [cell.x, cell.y]
	if _typing() or Input.is_key_pressed(KEY_CTRL):
		return
	var pan := Input.get_vector("move_left", "move_right", "ui_up", "ui_down")
	if Input.is_physical_key_pressed(KEY_W):
		pan.y = -1.0
	elif Input.is_physical_key_pressed(KEY_S):
		pan.y = 1.0
	camera.position += pan * PAN_SPEED * delta / camera.zoom.x


func _typing() -> bool:
	return _unsaved_dialog.visible or _new_dialog.visible or _remove_dialog.visible \
			or _restore_dialog.visible or _share_dialog.visible or _open_dialog.visible or _import_dialog.visible


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or _typing():
		return
	get_viewport().set_input_as_handled()
	if key.ctrl_pressed:
		match key.keycode:
			KEY_S: save()
			KEY_Y: _redo()
			KEY_Z:
				if key.shift_pressed:
					_redo()
				else:
					_undo_last()
		return
	match key.keycode:
		KEY_F2:
			if not key.echo:
				play(_to_world(_mouse) if key.shift_pressed else Vector2.INF)
		KEY_1: _pick_tool(Tool.SELECT)
		KEY_2: _pick_tool(Tool.WALLS)
		KEY_3: _pick_tool(Tool.TILES)
		KEY_4: _pick_tool(Tool.DEATH_ZONE)
		KEY_DELETE, KEY_BACKSPACE: _delete(selected)
		KEY_F: _flip_selected()
		KEY_M: _mirror_button.button_pressed = not _mirror_button.button_pressed
		KEY_G: show_grid = not show_grid
		KEY_L: _light_button.button_pressed = not _light_button.button_pressed
		KEY_HOME: _show_all()
		KEY_BRACKETLEFT: _set_brush(_brush - 1)
		KEY_BRACKETRIGHT: _set_brush(_brush + 1)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		if _panning:
			camera.position -= event.relative / camera.zoom
		elif _moving:
			_drag_selected(event.ctrl_pressed)
		elif _painting and not _boxing:
			_paint_to(_cell_at(_mouse))
	elif event is InputEventMouseButton:
		_mouse = event.position
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _zoom(ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.0 / ZOOM_STEP)
			MOUSE_BUTTON_MIDDLE: _panning = event.pressed
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				if event.pressed:
					if not _painting and not _moving:
						_press(event)
				elif event.button_index == _painting or _moving:
					_finish_drag()


func _press(event: InputEventMouseButton) -> void:
	var erase := event.button_index == MOUSE_BUTTON_RIGHT
	var point := _to_world(_mouse)
	match _tool:
		Tool.WALLS, Tool.TILES:
			if event.alt_pressed and _tool == Tool.TILES:
				_copy_tile(_cell_at(_mouse))
				return
			_painting = event.button_index
			_boxing = event.shift_pressed
			_drag_from = _cell_at(_mouse)
			_last_cell = _drag_from
			_stroke.clear()
			_stroke_layer = level.walls if _tool == Tool.WALLS else _active_layer()
			if not _boxing:
				_paint_to(_drag_from)
		Tool.DEATH_ZONE:
			if erase:
				_delete(_object_at(point))
			else:
				_painting = MOUSE_BUTTON_LEFT
				_boxing = true
				_drag_from = _cell_at(_mouse)
		Tool.SELECT, Tool.OBJECT:
			var hit := _object_at(point)
			if erase:
				_delete(hit)
				return
			if hit == null and _tool == Tool.OBJECT:
				if not Rect2(origin, Vector2(area.size) * CELL).has_point(point):
					_say("That is outside the level")
					return
				if event.ctrl_pressed:
					point = _snap(point)
				hit = _place(_object_type, point)
			selected = hit
			if hit:
				_moving = true
				_move_from = hit.position
				_move_offset = hit.global_position - _to_world(_mouse)


func _finish_drag() -> void:
	if _moving:
		_moving = false
		if selected.position != _move_from:
			_undo.create_action("Move")
			_undo.add_do_property(selected, "position", selected.position)
			_undo.add_undo_property(selected, "position", _move_from)
			_undo.commit_action(false)
	elif _painting:
		if _boxing:
			_finish_box()
		_commit_stroke()
		_painting = 0
		_boxing = false


func _zoom(factor: float) -> void:
	var before := _to_world(_mouse)
	camera.zoom = Vector2.ONE * clampf(camera.zoom.x * factor, 0.1, 6.0)
	camera.position += before - _to_world(_mouse)


func _show_all() -> void:
	var pixels := Vector2(area.size) * CELL
	var room := get_viewport_rect().size - Vector2(TOOLS_WIDTH + 60, 260)
	camera.zoom = Vector2.ONE * minf(room.x / pixels.x, room.y / pixels.y)
	camera.position = origin + pixels * 0.5 - Vector2(TOOLS_WIDTH * 0.5 / camera.zoom.x, 0)


func _to_world(point: Vector2) -> Vector2:
	return camera.position + (point - get_viewport_rect().size * 0.5) / camera.zoom


func view_rect() -> Rect2:
	var size := get_viewport_rect().size / camera.zoom
	return Rect2(camera.position - size * 0.5, size)


func _cell_at(point: Vector2) -> Vector2i:
	return Vector2i(((_to_world(point) - origin) / CELL).floor())


func _cells_to_world(cells: Rect2i) -> Rect2:
	return Rect2(origin + Vector2(cells.position) * CELL, Vector2(cells.size) * CELL)


func _snap(point: Vector2) -> Vector2:
	return origin + ((point - origin) / CELL * 2.0).round() * CELL * 0.5

#endregion
#region Tiles

func _paint_to(cell: Vector2i) -> void:
	var cells: Array[Vector2i] = []
	var size := _brush_size()
	for step in Geometry2D.bresenham_line(_last_cell, cell):
		var corner := _brush_corner(step)
		for y in size.y:
			for x in size.x:
				cells.append(corner + Vector2i(x, y))
	_last_cell = cell
	_paint(cells)


func _brush_size() -> Vector2i:
	return _palette.selection.size if _tool == Tool.TILES else Vector2i.ONE * _brush


## Top-left cell of the brush. Blocks of tiles line up with where the drag began.
func _brush_corner(cell: Vector2i) -> Vector2i:
	if _tool == Tool.WALLS:
		return cell - Vector2i.ONE * (_brush / 2)
	if not _painting:
		return cell
	var size := _brush_size()
	return _drag_from + Vector2i((Vector2(cell - _drag_from) / Vector2(size)).floor()) * size


func _paint(cells: Array[Vector2i]) -> void:
	var erase := _painting == MOUSE_BUTTON_RIGHT
	var changed := {}
	for cell in cells:
		if not area.has_point(cell):
			continue
		if erase:
			_set_cell(cell, EMPTY)
		elif _tool == Tool.WALLS:
			if _stroke_layer.get_cell_source_id(cell) == -1:
				_set_cell(cell, Vector4i(WallTiles.SOURCE, 1, 1, 0))
		else:
			_set_cell(cell, _stamp_tile(cell))
		changed[cell] = true
		if _tool == Tool.WALLS:
			for step in WallTiles.NEIGHBOURS:
				changed[cell + step] = true
	if _tool == Tool.WALLS:
		for cell: Vector2i in changed:
			if _stroke_layer.get_cell_source_id(cell) != -1:
				var tile := WallTiles.pick(_stroke_layer, cell, area)
				_set_cell(cell, Vector4i(WallTiles.SOURCE, tile.x, tile.y, 0))


## The picked tile that belongs on a cell, repeating the picked block.
func _stamp_tile(cell: Vector2i) -> Vector4i:
	var picked := _palette.selection
	var at := Vector2i(posmod(cell.x - _drag_from.x, picked.size.x), posmod(cell.y - _drag_from.y, picked.size.y))
	if _mirror:
		at.x = picked.size.x - 1 - at.x
	var tile := picked.position + at
	if not _palette.atlas.has_tile(tile):
		return EMPTY
	return Vector4i(_active_source(), tile.x, tile.y, MIRRORED if _mirror else 0)


func _set_cell(cell: Vector2i, tile: Vector4i) -> void:
	if not _stroke.has(cell):
		_stroke[cell] = _get_cell(_stroke_layer, cell)
	_stroke_layer.set_cell(cell, tile.x, Vector2i(tile.y, tile.z), tile.w)


func _get_cell(layer: TileMapLayer, cell: Vector2i) -> Vector4i:
	var source := layer.get_cell_source_id(cell)
	if source == -1:
		return EMPTY
	var tile := layer.get_cell_atlas_coords(cell)
	return Vector4i(source, tile.x, tile.y, layer.get_cell_alternative_tile(cell))


func _finish_box() -> void:
	var box := _drag_box()
	if _tool == Tool.DEATH_ZONE:
		_place_death_zone(_cells_to_world(box))
		return
	box = box.intersection(area)
	var cells: Array[Vector2i] = []
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			cells.append(Vector2i(x, y))
	_paint(cells)


func _drag_box() -> Rect2i:
	var to := _cell_at(_mouse)
	var from := _drag_from.min(to)
	return Rect2i(from, _drag_from.max(to) - from + Vector2i.ONE)


func _commit_stroke() -> void:
	var before := {}
	var after := {}
	for cell: Vector2i in _stroke:
		var now := _get_cell(_stroke_layer, cell)
		if now != _stroke[cell]:
			before[cell] = _stroke[cell]
			after[cell] = now
	_stroke.clear()
	if after.is_empty():
		return
	_undo.create_action("Paint")
	_undo.add_do_method(_apply_cells.bind(_stroke_layer, after))
	_undo.add_undo_method(_apply_cells.bind(_stroke_layer, before))
	_undo.commit_action(false)


func _apply_cells(layer: TileMapLayer, cells: Dictionary) -> void:
	for cell: Vector2i in cells:
		var tile: Vector4i = cells[cell]
		layer.set_cell(cell, tile.x, Vector2i(tile.y, tile.z), tile.w)


func _copy_tile(cell: Vector2i) -> void:
	var tile := _get_cell(_active_layer(), cell)
	if tile.x != _active_source():
		_say("No tile there on this layer")
		return
	_palette.select(Vector2i(tile.y, tile.z))
	_mirror_button.button_pressed = tile.w & MIRRORED != 0


func _active_layer() -> TileMapLayer:
	return level.get_node(LAYERS.values()[_layer_menu.selected])


func _active_source() -> int:
	return 0 if _active_layer() == level.walls else 1


func _show_layer() -> void:
	_palette.show_atlas(level.walls.tile_set.get_source(_active_source()))


func preview_rect() -> Rect2:
	if _boxing:
		return _cells_to_world(_drag_box())
	if not _over_canvas or _panning:
		return Rect2()
	match _tool:
		Tool.WALLS, Tool.TILES:
			return _cells_to_world(Rect2i(_brush_corner(_cell_at(_mouse)), _brush_size()))
		Tool.OBJECT:
			var point := _to_world(_mouse)
			if not _moving and _object_at(point) == null:
				var rect: Rect2 = OBJECTS[_object_type].rect
				return Rect2(rect.position + point, rect.size)
	return Rect2()


## Texture and region to show under the cursor, or an empty dictionary.
func preview_texture() -> Dictionary:
	if _tool != Tool.TILES or _boxing or _painting:
		return {}
	var tile := Vector2(_palette.atlas.texture_region_size)
	var region := Rect2(Vector2(_palette.selection.position) * tile, Vector2(_palette.selection.size) * tile)
	return {texture = _palette.atlas.texture, region = region, mirrored = _mirror}

#endregion
#region Objects

func objects() -> Array[Node2D]:
	var found: Array[Node2D] = []
	for child in level.get_children():
		if type_of(child):
			found.append(child)
		elif child is Node2D:
			for inner in child.get_children():
				if type_of(inner):
					found.append(inner)
	return found


## Name of the object type, or "" if the node is not an editable object.
static func type_of(node: Node) -> String:
	if node is CollisionShape2D:
		return "Death zone" if node.shape is RectangleShape2D and node.get_parent().name == "DeathZone" else ""
	if node.scene_file_path == LevelFile.PLAYER_SCENE:
		return "Player start"
	for type: String in OBJECTS:
		if OBJECTS[type].scene == node.scene_file_path:
			return type
	return ""


func object_label(node: Node2D) -> String:
	return type_of(node)


func object_color(node: Node2D) -> Color:
	if node is CollisionShape2D:
		return DEATH_COLOR
	var type := type_of(node)
	return OBJECTS[type].color if OBJECTS.has(type) else Color.WHITE


func object_rect(node: Node2D) -> Rect2:
	var rect := PLAYER_RECT
	if node is CollisionShape2D:
		rect = (node.shape as RectangleShape2D).get_rect()
	elif OBJECTS.has(type_of(node)):
		rect = OBJECTS[type_of(node)].rect
	return Rect2(rect.position + node.global_position, rect.size)


## The smallest object under a point, so big zones never block small things.
func _object_at(point: Vector2) -> Node2D:
	var best: Node2D
	for node in objects():
		var rect := object_rect(node)
		if rect.has_point(point) and (best == null or rect.get_area() < object_rect(best).get_area()):
			best = node
	return best


func _place(type: String, at: Vector2) -> Node2D:
	var info: Dictionary = OBJECTS[type]
	var node: Node2D = (load(info.scene) as PackedScene).instantiate(_edit_state(PackedScene.GEN_EDIT_STATE_INSTANCE))
	var parent: Node = level if info.parent == "" else _container(info.parent)
	if type != "Portal":
		node.name = str(node.name) + "1"
	node.position = at
	_add_with_undo("Place " + type, node, parent)
	return node


func _place_death_zone(rect: Rect2) -> void:
	var shape := LevelFile.new_death_shape(rect.size)
	var zone := _container("DeathZone")
	shape.position = rect.get_center() - zone.position
	_add_with_undo("Place death zone", shape, zone)
	selected = shape


## Finds or adds the node that groups objects of one kind.
func _container(container_name: String) -> Node2D:
	var node: Node2D = level.get_node_or_null(container_name)
	if node == null:
		node = LevelFile.new_death_zone_area() if container_name == "DeathZone" else Node2D.new()
		node.name = container_name
		_insert(node, level, level.player.get_index())
	return node


func _delete(node: Node2D) -> void:
	if node == null:
		return
	if node == level.player:
		_say("Every level needs a player start. Drag it somewhere else instead")
		return
	_finish_drag()
	_undo.create_action("Delete")
	_undo.add_do_method(_take_out.bind(node))
	_undo.add_undo_method(_insert.bind(node, node.get_parent(), node.get_index()))
	_undo.add_undo_reference(node)
	_undo.commit_action()


func _add_with_undo(action: String, node: Node2D, parent: Node) -> void:
	# Directly in the level, objects go below the player so the player draws on top.
	var index := level.player.get_index() if parent == level else parent.get_child_count()
	_undo.create_action(action)
	_undo.add_do_method(_insert.bind(node, parent, index))
	_undo.add_undo_method(_take_out.bind(node))
	_undo.add_do_reference(node)
	_undo.commit_action()


func _insert(node: Node, parent: Node, index: int) -> void:
	parent.add_child(node, true)
	parent.move_child(node, index)
	node.owner = level
	_refresh_view()


func _take_out(node: Node) -> void:
	if selected == node:
		selected = null
	_restore_overrides()
	node.owner = null
	node.get_parent().remove_child(node)
	_refresh_view()


func _drag_selected(snap: bool) -> void:
	var to := _to_world(_mouse) + _move_offset
	selected.global_position = _snap(to) if snap else to


func _flip_selected() -> void:
	if selected == null or type_of(selected) != "Portal":
		_say("Select a portal to mirror it")
		return
	_undo.create_action("Mirror portal")
	_undo.add_do_property(selected, "faces_right", not selected.faces_right)
	_undo.add_undo_property(selected, "faces_right", selected.faces_right)
	_undo.commit_action()

#endregion
#region Interface

func _undo_last() -> void:
	_finish_drag()
	_undo.undo()


func _redo() -> void:
	_finish_drag()
	_undo.redo()


func _say(text: String) -> void:
	_status.text = text
	_message_left = 5.0


func _pick_tool(tool: Tool) -> void:
	for button in _tool_buttons.get_buttons():
		if button.get_meta("tool") == tool:
			button.button_pressed = true
			return


func _on_tool_pressed(tool: Tool, object_type: String) -> void:
	_finish_drag()
	_tool = tool
	_object_type = object_type
	_message_left = 0.0
	if tool != Tool.SELECT:
		selected = null
	_tile_panel.visible = tool == Tool.TILES


func _set_brush(size: int) -> void:
	_brush = clampi(size, 1, MAX_BRUSH)
	_brush_label.text = "Brush %d" % _brush


func _refresh_level_menu() -> void:
	_level_menu.clear()
	var paths := Game.levels.paths
	for i in paths.size():
		_level_menu.add_item("%d. %s" % [i + 1, paths[i].get_file().get_basename()])
		_level_menu.set_item_metadata(i, paths[i])
	for path in _unused_levels():
		_level_menu.add_item("Put back " + path.get_file().get_basename())
		_level_menu.set_item_metadata(-1, path)
	_level_menu.select(_level_index())
	_restore_button.disabled = _original() == ""


func _on_level_chosen(index: int) -> void:
	var path: String = _level_menu.get_item_metadata(index)
	_level_menu.select(_level_index())
	if path not in Game.levels.paths:
		confirm_unsaved(_put_back.bind(path))
	elif path != _path:
		confirm_unsaved(open_level.bind(path))


func _ask_new_level() -> void:
	var number := Game.levels.paths.size() + 1
	while _level_exists("stage_%d" % number):
		number += 1
	_new_name.text = "stage_%d" % number
	_check_new_name(_new_name.text)
	_new_dialog.popup_centered()


func _level_exists(file_name: String) -> bool:
	return ResourceLoader.exists(Game.LEVEL_DIR + file_name + ".tscn") \
			or ResourceLoader.exists(Game.save_dir() + file_name + ".tscn")


func _check_new_name(text: String) -> void:
	var problem := ""
	if not text.is_valid_ascii_identifier() or text != text.to_lower():
		problem = "Use small letters, numbers and _ only"
	elif _level_exists(text):
		problem = "There is already a level called that"
	_new_dialog.get_ok_button().disabled = problem != ""
	_new_name.tooltip_text = problem


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Theme.new()
	root.theme.default_font_size = 24
	root.theme.set_stylebox("normal", "Button", _button_style(Color(0.2, 0.2, 0.25)))
	root.theme.set_stylebox("hover", "Button", _button_style(Color(0.28, 0.28, 0.35)))
	root.theme.set_stylebox("pressed", "Button", _button_style(Color(0.2, 0.4, 0.75)))
	root.theme.set_stylebox("hover_pressed", "Button", _button_style(Color(0.25, 0.45, 0.8)))
	root.theme.set_stylebox("disabled", "Button", _button_style(Color(0.14, 0.14, 0.17)))
	_ui.add_child(root)

	var canvas := Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.gui_input.connect(_on_canvas_input)
	canvas.mouse_entered.connect(func() -> void: _over_canvas = true)
	canvas.mouse_exited.connect(func() -> void: _over_canvas = false)
	root.add_child(canvas)

	var top := _panel(root, Control.PRESET_TOP_WIDE)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	top.add_child(bar)
	_level_menu.focus_mode = Control.FOCUS_NONE
	_level_menu.custom_minimum_size.x = 220
	_level_menu.item_selected.connect(_on_level_chosen)
	bar.add_child(_level_menu)
	_button(bar, "New...", "Make a new level that plays after this one", func() -> void: confirm_unsaved(_ask_new_level))
	_button(bar, "Earlier", "Play this level earlier in the game", _move_level.bind(-1))
	_button(bar, "Later", "Play this level later in the game", _move_level.bind(1))
	_button(bar, "Remove", "Take this level out of the game (keeps the file)", func() -> void:
		if Game.levels.paths.size() < 2:
			_say("The game needs at least one level")
			return
		_remove_dialog.dialog_text = "Take %s out of the game?\nIts file is kept, but unsaved changes are lost." % _path.get_file()
		_remove_dialog.popup_centered())
	_restore_button = _button(bar, "Restore", "Go back to the level that came with the game", func() -> void:
		_restore_dialog.dialog_text = "Go back to the original %s?\nYour version is kept as a .bak file." % _path.get_file()
		_restore_dialog.popup_centered())
	_restore_button.visible = not Game.in_project()
	bar.add_child(VSeparator.new())
	_save_button = _button(bar, "Save", "Ctrl+S", save)
	_save_button.custom_minimum_size.x = 100
	_button(bar, "Share...", "Save this level to a file you can send to someone", _ask_share)
	_button(bar, "Import...", "Open a level file someone sent you. You can also drop it on the window", func() -> void:
		_open_dialog.popup_centered(Vector2i(1200, 800)))
	_undo_button = _button(bar, "Undo", "Ctrl+Z", _undo_last)
	_redo_button = _button(bar, "Redo", "Ctrl+Y", _redo)
	bar.add_child(VSeparator.new())
	_light_button = _button(bar, "Lighting", "Show the level as dark as in the game (L)", Callable())
	_light_button.toggle_mode = true
	_light_button.toggled.connect(func(on: bool) -> void:
		_lighting = on
		_refresh_view())
	_button(bar, "Show all", "Home", _show_all)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(gap)
	_button(bar, "Play (F2)", "Test the level. F2 comes back here. Shift+F2 starts at the mouse", play)
	_button(bar, "Main menu", "Close the editor", func() -> void: confirm_unsaved(Game.close_editor))

	var side := _panel(root, Control.PRESET_CENTER_LEFT)
	side.grow_vertical = Control.GROW_DIRECTION_BOTH
	var tools := VBoxContainer.new()
	side.add_child(tools)
	_tool_button(tools, "Select (1)", Tool.SELECT)
	_tool_button(tools, "Walls (2)", Tool.WALLS)
	_tool_button(tools, "Tiles (3)", Tool.TILES)
	_tool_button(tools, "Death zone (4)", Tool.DEATH_ZONE)
	tools.add_child(HSeparator.new())
	for type: String in OBJECTS:
		_tool_button(tools, type, Tool.OBJECT, type)
	tools.add_child(HSeparator.new())
	var brush_row := HBoxContainer.new()
	tools.add_child(brush_row)
	_button(brush_row, " - ", "Smaller wall brush ([)", func() -> void: _set_brush(_brush - 1))
	_brush_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brush_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brush_row.add_child(_brush_label)
	_button(brush_row, " + ", "Bigger wall brush (])", func() -> void: _set_brush(_brush + 1))
	_set_brush(1)

	_tile_panel = _panel(root, Control.PRESET_RIGHT_WIDE)
	_tile_panel.offset_left = -PANEL_WIDTH
	_tile_panel.offset_top = 80
	_tile_panel.offset_bottom = -70
	_tile_panel.hide()
	var tile_box := VBoxContainer.new()
	_tile_panel.add_child(tile_box)
	for label: String in LAYERS:
		_layer_menu.add_item(label)
	_layer_menu.focus_mode = Control.FOCUS_NONE
	_layer_menu.item_selected.connect(func(_index: int) -> void: _show_layer())
	tile_box.add_child(_layer_menu)
	_mirror_button = _button(tile_box, "Mirror (M)", "Flip the picked tiles left to right", Callable())
	_mirror_button.toggle_mode = true
	_mirror_button.toggled.connect(func(on: bool) -> void: _mirror = on)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tile_box.add_child(scroll)
	scroll.add_child(_palette)

	var bottom := _panel(root, Control.PRESET_BOTTOM_WIDE)
	var status_row := HBoxContainer.new()
	bottom.add_child(status_row)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	status_row.add_child(_status)
	status_row.add_child(_coords)

	_build_dialogs(root)
	_pick_tool(Tool.SELECT)


func _build_dialogs(root: Control) -> void:
	_unsaved_dialog.title = "Unsaved changes"
	_unsaved_dialog.ok_button_text = "Save"
	_unsaved_dialog.add_button("Don't save", true, "discard")
	_unsaved_dialog.confirmed.connect(func() -> void:
		if save():
			_unsaved_then.call())
	_unsaved_dialog.custom_action.connect(func(_action: StringName) -> void:
		_unsaved_dialog.hide()
		_unsaved_then.call())
	root.add_child(_unsaved_dialog)

	_remove_dialog.title = "Remove level"
	_remove_dialog.ok_button_text = "Remove"
	_remove_dialog.confirmed.connect(_remove_level)
	root.add_child(_remove_dialog)

	_restore_dialog.title = "Restore level"
	_restore_dialog.ok_button_text = "Restore"
	_restore_dialog.confirmed.connect(_restore_original)
	root.add_child(_restore_dialog)

	for dialog: FileDialog in [_share_dialog, _open_dialog]:
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.use_native_dialog = true
		dialog.add_filter("*." + LevelFile.EXTENSION, "GoodNight, Mare level")
		root.add_child(dialog)
	_share_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_share_dialog.file_selected.connect(func(path: String) -> void:
		if share(path):
			OS.shell_show_in_file_manager(path))
	_open_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.file_selected.connect(ask_import)
	get_window().files_dropped.connect(func(files: PackedStringArray) -> void:
		if is_inside_tree() and not _typing():
			ask_import(files[0]))
	_import_dialog.title = "Import level"
	_import_dialog.ok_button_text = "Add as new level"
	_import_replace_button = _import_dialog.add_button("Replace", true, "replace")
	_import_dialog.confirmed.connect(_import_as_new)
	_import_dialog.custom_action.connect(func(_action: StringName) -> void:
		_import_dialog.hide()
		_import_over_existing())
	root.add_child(_import_dialog)

	_new_dialog.title = "New level"
	_new_dialog.ok_button_text = "Create"
	var form := GridContainer.new()
	form.columns = 2
	_new_dialog.add_child(form)
	_new_name.custom_minimum_size.x = 300
	_new_name.text_changed.connect(_check_new_name)
	_new_width.min_value = LevelFile.MIN_SIZE.x
	_new_width.max_value = LevelFile.MAX_SIZE.x
	_new_width.value = 120
	_new_height.min_value = LevelFile.MIN_SIZE.y
	_new_height.max_value = LevelFile.MAX_SIZE.y
	_new_height.value = 48
	for row: Array in [["File name", _new_name], ["Width in tiles", _new_width], ["Height in tiles", _new_height]]:
		var label := Label.new()
		label.text = row[0]
		form.add_child(label)
		form.add_child(row[1])
	_new_dialog.confirmed.connect(func() -> void:
		_create_level(_new_name.text, Vector2i(int(_new_width.value), int(_new_height.value))))
	root.add_child(_new_dialog)


func _panel(parent: Control, preset: Control.LayoutPreset) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.13, 0.95)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	if preset == Control.PRESET_BOTTOM_WIDE:
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return panel


func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _button(parent: Control, text: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	# Without focus, Space and the arrow keys never press a button by accident.
	button.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button


func _tool_button(parent: Control, text: String, tool: Tool, object_type := "Slime") -> Button:
	var button := _button(parent, text, HINTS[tool], Callable())
	button.toggle_mode = true
	button.button_group = _tool_buttons
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.set_meta("tool", tool)
	button.toggled.connect(func(on: bool) -> void:
		if on:
			_on_tool_pressed(tool, object_type))
	return button

#endregion
