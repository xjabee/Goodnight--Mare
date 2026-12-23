extends CanvasLayer
## Autoload "Game": scene changes and the circle wipe between them.
## Replaces Unity's SceneHandler + LevelLoader. Also opens the level editor (F2).

const MENU := "res://scenes/main_menu.tscn"
const EDITOR := "res://scenes/level_editor.tscn"
const LEVEL_DIR := "res://scenes/levels/"
const LEVEL_LIST := "level_list.tres"
## Where a standalone build keeps levels edited or made on that computer.
const USER_LEVEL_DIR := "user://levels/"
const WIPE_TIME := 1.0

var levels := _load_level_list()
var level_index := 0
var changing := false

## Kept out of the tree, with its undo history, while a level is being tested.
var _editor: Node
## The edited level being tested, or null in normal play.
var _playtest: PackedScene

@onready var circle: TextureRect = $Circle


func _ready() -> void:
	circle.scale = Vector2.ONE
	_wipe(0.0)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("level_editor") and not changing \
			and (_editor == null or not _editor.is_inside_tree()):
		get_viewport().set_input_as_handled()
		open_editor()


func _notification(what: int) -> void:
	# Closing the window with unsaved edits asks first, even during a test.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _editor:
		open_editor()
		_editor.confirm_unsaved.call_deferred(get_tree().quit)


func new_game() -> void:
	load_level(0)


func restart_level() -> void:
	if _playtest:
		_change_scene(_playtest)
	else:
		load_level(level_index)


func next_level() -> void:
	if changing:
		return
	if _playtest:
		open_editor()
	elif level_index + 1 < levels.paths.size():
		load_level(level_index + 1)
	else:
		go_to_menu()


func load_level(index: int) -> void:
	if changing:
		return
	level_index = index
	_change_scene(load(levels.paths[index]))


func go_to_menu() -> void:
	if _playtest:
		open_editor()
	else:
		_change_scene(load(MENU))


## True when run from the project folder, false in a standalone build.
func in_project() -> bool:
	return OS.has_feature("editor")


## Where the editor saves. A standalone build can't change its own files.
func save_dir() -> String:
	return LEVEL_DIR if in_project() else USER_LEVEL_DIR


func save_level_list() -> Error:
	DirAccess.make_dir_recursive_absolute(save_dir())
	return ResourceSaver.save(levels, save_dir() + LEVEL_LIST)


func _load_level_list() -> LevelList:
	var built_in: LevelList = load(LEVEL_DIR + LEVEL_LIST)
	if in_project():
		return built_in
	var list := LevelList.new()
	if ResourceLoader.exists(USER_LEVEL_DIR + LEVEL_LIST):
		var saved := load(USER_LEVEL_DIR + LEVEL_LIST) as LevelList
		if saved:
			# Skip levels whose file was deleted by hand.
			list.paths.assign(saved.paths.filter(ResourceLoader.exists))
	if list.paths.is_empty():
		list.paths.assign(built_in.paths)
	return list


## Opens the editor on the current level, or returns to it after a test.
func open_editor() -> void:
	if _editor == null:
		get_tree().auto_accept_quit = false
		_editor = (load(EDITOR) as PackedScene).instantiate()
		var level := get_tree().current_scene as Level
		if level:
			level_index = maxi(levels.paths.find(level.scene_file_path), 0)
			_editor.start_at = level.player.global_position
		_editor.start_index = level_index
	_playtest = null
	_swap.call_deferred(_editor)


## Plays a level straight from the editor without saving it.
func playtest(level: PackedScene) -> void:
	_playtest = level
	_swap.call_deferred(level.instantiate())


func close_editor() -> void:
	get_tree().auto_accept_quit = true
	_editor = null
	go_to_menu()


## Instant scene switch, without the wipe.
func _swap(scene: Node) -> void:
	var old := get_tree().current_scene
	if old == scene:
		return
	get_tree().root.remove_child(old)
	if old != _editor:
		old.queue_free()
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene


func _change_scene(scene: PackedScene) -> void:
	if changing:
		return
	changing = true
	var from := get_tree().current_scene.get_instance_id()
	await _wipe(1.0).finished
	if get_tree().current_scene.get_instance_id() != from:
		# The editor was opened during the wipe. Stay there.
		changing = false
		_wipe(0.0)
		return
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_packed(scene)
	await get_tree().scene_changed
	changing = false
	_wipe(0.0)


func _wipe(to: float) -> Tween:
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(circle, "scale", Vector2.ONE * to, WIPE_TIME).set_trans(Tween.TRANS_SINE)
	return tween
