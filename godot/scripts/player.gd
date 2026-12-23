class_name Player
extends CharacterBody2D
## Movement, combat, health and courage for Mare.
## Speeds and distances are in Unity units (see Units).

signal stats_changed(hp: int, courage: int)

@export_group("Movement")
@export var speed := 12.0
@export var jump_power := 16.0
@export var gravity_scale := 4.0
## You can still jump for this long after leaving the ground.
@export var coyote_time := 0.15
@export var wall_slide_speed := 2.0
## You can still wall-jump for this long after leaving a wall.
@export var wall_jump_time := 0.2

@export_group("Dash")
@export var dash_speed := 40.0
@export var dash_time := 0.2
@export var dash_cooldown := 1.0

@export_group("Combat")
@export var attack_cooldown := 0.4
@export var attack_range := 2.0
@export var attack_offset := Vector2(2.344, -0.176)
@export var knockback_force := 12.0
@export var knockback_time := 0.2

@export_group("Stats")
@export var max_hp := 5
@export var starting_courage := 3

## Seconds into the attack animation at which the hit lands.
const STRIKE_DELAY := 0.1
const ATTACK_LOCK := 0.36
const HURT_LOCK := 0.32
const PROBE := 0.1
const ENEMY_LAYERS := 0b1100

var hp: int
var courage: int
var facing := 1

var _coyote := 0.0
var _wall_timer := 0.0
var _dash_left := 0.0
var _dash_wait := 0.0
var _attack_wait := 0.0
var _strike_in := 0.0
var _knockback_left := 0.0
var _knockback_dir := 1
var _anim_lock := 0.0
var _damageable := true

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var trail: Line2D = $Trail
## Casts shadows in some stages. $ShadowFill adds the other 25% of the light
## without shadows, so shadowed areas stay faintly visible.
@onready var light: PointLight2D = $Light
@onready var camera: Camera2D = $Camera


func _ready() -> void:
	hp = max_hp
	courage = starting_courage
	stats_changed.emit(hp, courage)


func _physics_process(delta: float) -> void:
	_dash_wait -= delta
	_attack_wait -= delta

	var direction := signf(Input.get_axis("move_left", "move_right"))
	_apply_walls_and_jump(direction, delta)

	if Input.is_action_just_pressed("dash") and _dash_left <= 0.0 and _dash_wait <= 0.0:
		_dash_left = dash_time
		_dash_wait = dash_time + dash_cooldown
		velocity = Vector2(facing * dash_speed, 0.0) * Units.PX

	if Input.is_action_just_pressed("attack") and _attack_wait <= 0.0:
		_attack_wait = attack_cooldown
		_strike_in = STRIKE_DELAY
		_play_locked("attack", ATTACK_LOCK)

	if Input.is_action_just_pressed("heal"):
		heal()

	if _dash_left > 0.0:
		_dash_left -= delta
	else:
		velocity.y += Units.GRAVITY * gravity_scale * Units.PX * delta
		if _knockback_left > 0.0:
			_knockback_left -= delta
			velocity = Vector2(_knockback_dir, -1) * knockback_force * Units.PX
		else:
			velocity.x = direction * speed * Units.PX
		if direction != 0.0:
			facing = int(direction)

	move_and_slide()
	_update_strike(delta)
	_update_animation(direction, delta)
	trail.emitting = _dash_left > 0.0 or _knockback_left > 0.0


func _apply_walls_and_jump(direction: float, delta: float) -> void:
	var probe := PROBE * Units.PX
	var grounded := test_move(global_transform, Vector2(0, probe))
	var wall_right := test_move(global_transform, Vector2(probe, 0))
	var wall_left := test_move(global_transform, Vector2(-probe, 0))

	if Input.is_action_just_pressed("jump") and (_coyote > 0.0 or _wall_timer > 0.0):
		velocity.y = -jump_power * Units.PX
		_wall_timer = 0.0

	# As in Unity: left walls always grab, right walls only while pushing in mid-air.
	if wall_left or (wall_right and not grounded and direction != 0.0):
		velocity.y = minf(velocity.y, wall_slide_speed * Units.PX)
		_wall_timer = wall_jump_time
	else:
		_wall_timer -= delta

	if grounded:
		_coyote = coyote_time
	else:
		_coyote -= delta


func _update_strike(delta: float) -> void:
	if _strike_in <= 0.0:
		return
	_strike_in -= delta
	if _strike_in <= 0.0:
		_strike()


func _strike() -> void:
	var circle := CircleShape2D.new()
	circle.radius = attack_range * Units.PX
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position + Vector2(attack_offset.x * facing, attack_offset.y) * Units.PX)
	query.collision_mask = ENEMY_LAYERS
	query.collide_with_areas = true
	# Enemies have a body and a hurtbox. Reaching both counts as two hits, which
	# is how the Unity version behaved and what enemy HP values are tuned for.
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 64):
		var enemy := (hit.collider as Node).owner as Slime
		if enemy == null:
			enemy = hit.collider as Slime
		if enemy:
			enemy.take_damage()


func _update_animation(direction: float, delta: float) -> void:
	sprite.flip_h = facing < 0
	_anim_lock -= delta
	if _anim_lock <= 0.0:
		sprite.play("run" if direction != 0.0 else "idle")


func _play_locked(animation: StringName, duration: float) -> void:
	_anim_lock = duration
	sprite.stop()
	sprite.play(animation)


## Called by enemies when they touch the player.
func take_hit(from_x: float) -> void:
	if not _damageable:
		return
	_damageable = false
	_strike_in = 0.0
	_knockback_left = knockback_time
	_knockback_dir = -1 if from_x >= global_position.x else 1
	_play_locked("hurt", HURT_LOCK)

	if hp <= 0:
		Game.restart_level()
	else:
		hp -= 1
		stats_changed.emit(hp, courage)

	# Brief slow motion on impact.
	Engine.time_scale = 0.2
	await get_tree().create_timer(0.05, false).timeout
	Engine.time_scale = 1.0
	await get_tree().create_timer(knockback_time, false).timeout
	_damageable = true


func add_courage(amount: int) -> void:
	courage += amount
	stats_changed.emit(hp, courage)


## Spend one courage to restore one HP.
func heal() -> void:
	if courage >= 1 and hp < max_hp:
		courage -= 1
		hp += 1
		stats_changed.emit(hp, courage)
