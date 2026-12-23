class_name LevelFile
## A level as plain data in one file, for sending to someone else.
## Unlike a scene file it can't contain code, so it is safe to open from anyone.

const EXTENSION := "marelevel"
const FORMAT := "GoodNight, Mare level"
const VERSION := 1
const MIN_SIZE := Vector2i(46, 26)
const MAX_SIZE := Vector2i(500, 200)
const MAX_OBJECTS := 5000
const LAYERS: Array[String] = ["DecorationBack", "DecorationFront", "Walls"]
const PLAYER_SCENE := "res://scenes/player.tscn"

## Every field of a level and its type.
const FIELDS := {
	"name": TYPE_STRING, "size": TYPE_VECTOR2I, "origin": TYPE_VECTOR2,
	"camera_bounds": TYPE_RECT2, "wall_shadows": TYPE_BOOL, "player": TYPE_VECTOR2,
	"layers": TYPE_DICTIONARY, "objects": TYPE_ARRAY, "death_zones": TYPE_ARRAY,
}


static func blank(level_name: String, size: Vector2i) -> Dictionary:
	return {
		name = level_name, size = size, origin = Vector2.ZERO,
		camera_bounds = Rect2(Vector2.ZERO, Vector2(size) * Units.PX), wall_shadows = false,
		player = Vector2.ZERO, layers = {}, objects = [], death_zones = [],
	}


static func describe(level: Level, level_name: String, size: Vector2i, nodes: Array[Node2D]) -> Dictionary:
	var data := blank(level_name, size)
	data.origin = (level.get_node("Background") as Control).position
	data.camera_bounds = level.camera_bounds
	data.wall_shadows = level.wall_shadows
	data.player = level.player.position
	for layer in LAYERS:
		data.layers[layer] = (level.get_node(layer) as TileMapLayer).tile_map_data
	for node in nodes:
		if node is CollisionShape2D:
			var zone_size: Vector2 = node.shape.size
			data.death_zones.append(Rect2(node.global_position - zone_size * 0.5, zone_size))
		elif node != level.player:
			data.objects.append({
				type = LevelEditor.type_of(node), name = str(node.name), position = node.global_position,
				properties = _changed_properties(node),
			})
	return data


static func write(path: String, data: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({format = FORMAT, version = VERSION, level = JSON.from_native(data)}))
	return file.get_error()


## The level in a file, or {"error": reason}.
static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {error = error_string(FileAccess.get_open_error())}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary or json.data.get("format") != FORMAT:
		return {error = "it is not a GoodNight, Mare level"}
	if json.data.get("version") != VERSION:
		return {error = "it was made with a different version of the game"}
	# Objects, and with them scripts, are never allowed in.
	var data: Variant = JSON.to_native(json.data.get("level"), false)
	return data if data is Dictionary and _is_valid(data) else {error = "the file is damaged"}


static func _is_valid(data: Dictionary) -> bool:
	for field: String in FIELDS:
		if typeof(data.get(field)) != FIELDS[field]:
			return false
	var size: Vector2i = data.size
	if size != size.clamp(MIN_SIZE, MAX_SIZE):
		return false
	if not data.origin.is_finite() or not data.player.is_finite() or not data.camera_bounds.is_finite():
		return false
	if data.objects.size() > MAX_OBJECTS or data.death_zones.size() > MAX_OBJECTS:
		return false
	for layer: Variant in data.layers:
		# 2 bytes of header, then 12 for each tile.
		var bytes: Variant = data.layers[layer]
		if layer not in LAYERS or not bytes is PackedByteArray or bytes.size() > 2 + 12 * size.x * size.y \
				or (not bytes.is_empty() and bytes.size() % 12 != 2):
			return false
	for zone: Variant in data.death_zones:
		if not zone is Rect2 or not zone.is_finite() or not zone.has_area():
			return false
	for object: Variant in data.objects:
		if not object is Dictionary or not LevelEditor.OBJECTS.has(object.get("type")) \
				or not object.get("position") is Vector2 or not object.position.is_finite() \
				or not object.get("properties") is Dictionary:
			return false
	return true


## Builds the level scene. The caller owns the returned node.
static func build(data: Dictionary, state := PackedScene.GEN_EDIT_STATE_DISABLED) -> Node2D:
	var root := Node2D.new()
	root.name = data.name.to_pascal_case()
	root.add_to_group("level", true)
	root.set_script(load("res://scripts/level.gd"))
	root.camera_bounds = data.camera_bounds
	root.wall_shadows = data.wall_shadows

	var darkness := CanvasModulate.new()
	darkness.color = Color(0.001, 0.001, 0.001)
	_add(root, root, darkness, "Darkness")
	var background := ColorRect.new()
	background.position = data.origin
	background.size = Vector2(data.size) * Units.PX
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.color = Color(0.0627451, 0.0627451, 0.050980393)
	_add(root, root, background, "Background")

	var area := Rect2i(Vector2i.ZERO, data.size)
	for layer_name in LAYERS:
		var layer := TileMapLayer.new()
		layer.position = data.origin
		layer.tile_set = load("res://resources/tileset.tres")
		layer.scale = Vector2.ONE * Units.PX / layer.tile_set.tile_size.x
		if data.layers.has(layer_name):
			layer.tile_map_data = data.layers[layer_name]
			for cell in layer.get_used_cells():
				if not area.has_point(cell):
					layer.erase_cell(cell)
		_add(root, root, layer, layer_name)

	if not data.death_zones.is_empty():
		var zone := new_death_zone_area()
		_add(root, root, zone, "DeathZone")
		for rect: Rect2 in data.death_zones:
			var shape := new_death_shape(rect.size)
			shape.position = rect.get_center()
			_add(root, zone, shape, "Shape1")
	for object: Dictionary in data.objects:
		var info: Dictionary = LevelEditor.OBJECTS[object.type]
		var node: Node2D = (load(info.scene) as PackedScene).instantiate(state)
		node.position = object.position
		_apply_properties(node, object.properties)
		var parent: Node = root
		# Only grouped objects keep their names. The rest could clash with the level's own nodes.
		var node_name := str(node.name)
		if info.parent != "":
			node_name = str(object.get("name", "")).validate_node_name()
			if node_name == "":
				node_name = str(node.name) + "1"
			parent = root.get_node_or_null(info.parent)
			if parent == null:
				parent = Node2D.new()
				_add(root, root, parent, info.parent)
		_add(root, parent, node, node_name)
	var player: Node2D = (load(PLAYER_SCENE) as PackedScene).instantiate(state)
	player.position = data.player
	_add(root, root, player, "Player")
	_add(root, root, (load("res://scenes/hud.tscn") as PackedScene).instantiate(state), "HUD")
	return root


static func _add(root: Node, parent: Node, node: Node, node_name: String) -> void:
	node.name = node_name
	parent.add_child(node, true)
	node.owner = root


## Settings of an object that differ from its own scene, such as a portal's light.
static func _changed_properties(node: Node) -> Dictionary:
	var changed := {}
	var plain := (load(node.scene_file_path) as PackedScene).instantiate()
	for property in _shareable_properties(plain):
		if node.get(property) != plain.get(property):
			changed[property] = node.get(property)
	plain.free()
	return changed


static func _apply_properties(node: Node, properties: Dictionary) -> void:
	for property in _shareable_properties(node):
		if properties.has(property) and typeof(properties[property]) == typeof(node.get(property)):
			node.set(property, properties[property])


## Exported numbers, switches and colors. Never scenes or other resources.
static func _shareable_properties(node: Node) -> Array[StringName]:
	var found: Array[StringName] = []
	for property in node.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_STORAGE \
				and property.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_VECTOR2, TYPE_COLOR]:
			found.append(property.name)
	return found


static func new_death_zone_area() -> Area2D:
	var zone := Area2D.new()
	zone.name = "DeathZone"
	zone.collision_layer = 0
	zone.collision_mask = 6
	zone.set_script(load("res://scripts/death_zone.gd"))
	return zone


static func new_death_shape(size: Vector2) -> CollisionShape2D:
	var shape := CollisionShape2D.new()
	shape.name = "Shape1"
	shape.shape = RectangleShape2D.new()
	shape.shape.size = size
	return shape
