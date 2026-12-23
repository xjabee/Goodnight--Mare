class_name Slime
extends CharacterBody2D
## Chases the player along the level's path grid and splits into babies on death.
## Replaces Unity's EnemyAI + EnemyCombat + SlimeBehavior.

@export var hp := 3
@export var speed := 3.0
@export var jump_force := 5.0
@export var activate_distance := 5.0
## How steeply the path must climb (0-1) before the slime jumps.
@export var jump_slope := 0.8
@export var courage_scene: PackedScene
@export var baby_scene: PackedScene
@export var babies_per_split := 3

const REPATH_TIME := 0.5
const JUMP_COOLDOWN := 1.0
const WAYPOINT_REACH := 3.0
const FRICTION := 0.4

var level: Level
var player: Player

var _path := PackedVector2Array()
var _waypoint := 0
var _repath_in := 0.0
var _jump_wait := 0.0
var _dead := false
var _flash: Tween

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var hurtbox: Area2D = $Hurtbox


func _ready() -> void:
	level = get_tree().get_first_node_in_group("level")
	player = get_tree().get_first_node_in_group("player")
	_repath_in = randf() * REPATH_TIME
	hurtbox.body_entered.connect(func(body: Node2D) -> void:
		if body is Player:
			body.take_hit(global_position.x))


func _physics_process(delta: float) -> void:
	velocity.y += Units.GRAVITY * Units.PX * delta
	_jump_wait -= delta
	var steering := false
	if player and global_position.distance_to(player.global_position) < activate_distance * Units.PX:
		_repath_in -= delta
		if _repath_in <= 0.0:
			_repath_in = REPATH_TIME
			_path = level.find_path(global_position, player.global_position)
			_waypoint = 0
		steering = _follow_path()
	if not steering and is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * Units.GRAVITY * Units.PX * delta)
	move_and_slide()


func _follow_path() -> bool:
	if _waypoint >= _path.size():
		return false
	var direction := global_position.direction_to(_path[_waypoint])
	if is_on_floor() and _jump_wait <= 0.0 and -direction.y > jump_slope:
		velocity.y = -jump_force * Units.PX
		_jump_wait = JUMP_COOLDOWN
	velocity.x = direction.x * speed * Units.PX
	if global_position.distance_to(_path[_waypoint]) < WAYPOINT_REACH * Units.PX:
		_waypoint += 1
	if absf(velocity.x) > 1.6:
		sprite.flip_h = velocity.x > 0.0
	return true


func take_damage() -> void:
	# A slime that splits can be hit twice by the killing blow and then splits
	# twice. That matches the Unity version, where a slime left six babies.
	if _dead and baby_scene == null:
		return
	hp -= 1
	_flash_hit()
	if hp <= 0:
		_die()


func _die() -> void:
	_dead = true
	_spawn(courage_scene, global_position)
	if baby_scene:
		for i in babies_per_split:
			var spot := global_position + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * Units.PX
			_spawn(baby_scene, global_position if level.is_solid(spot) else spot)
	queue_free()


func _spawn(scene: PackedScene, at: Vector2) -> void:
	var node: Node2D = scene.instantiate()
	node.position = at
	level.add_child.call_deferred(node)


func _flash_hit() -> void:
	if _flash:
		_flash.kill()
	_flash = create_tween()
	for color: Color in [Color.RED, Color.GREEN, Color.RED, Color.GREEN]:
		_flash.tween_callback(sprite.set_modulate.bind(color))
		_flash.tween_interval(0.1)
