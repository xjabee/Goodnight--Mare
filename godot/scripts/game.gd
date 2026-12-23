extends CanvasLayer
## Autoload "Game": scene changes and the circle wipe between them.
## Replaces Unity's SceneHandler + LevelLoader.

const MENU := "res://scenes/main_menu.tscn"
const LEVELS: Array[String] = [
	"res://scenes/levels/stage_1.tscn",
	"res://scenes/levels/stage_2.tscn",
	"res://scenes/levels/stage_3.tscn",
	"res://scenes/levels/boss_stage.tscn",
]
const WIPE_TIME := 1.0

var level_index := 0
var changing := false

@onready var circle: TextureRect = $Circle


func _ready() -> void:
	circle.scale = Vector2.ONE
	_wipe(0.0)


func new_game() -> void:
	load_level(0)


func restart_level() -> void:
	load_level(level_index)


func next_level() -> void:
	if level_index + 1 < LEVELS.size():
		load_level(level_index + 1)
	else:
		go_to_menu()


func load_level(index: int) -> void:
	if changing:
		return
	level_index = index
	_change_scene(LEVELS[index])


func go_to_menu() -> void:
	_change_scene(MENU)


func _change_scene(path: String) -> void:
	if changing:
		return
	changing = true
	await _wipe(1.0).finished
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	await get_tree().scene_changed
	changing = false
	_wipe(0.0)


func _wipe(to: float) -> Tween:
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(circle, "scale", Vector2.ONE * to, WIPE_TIME).set_trans(Tween.TRANS_SINE)
	return tween
