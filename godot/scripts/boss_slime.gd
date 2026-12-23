class_name BossSlime
extends Slime
## Giant slime: leaps every few seconds and shrinks each time it is struck.

signal defeated

@export var leap_force := 10.0
@export var leap_interval := 10.0
## Unity transform scale. One unit of scale is lost per strike.
@export var size := 48.0

## Slime sprite size in Unity units at scale 1.
const BODY := Vector2(0.36, 0.28)

var _leap_in := 0.0
var _last_hp: int

@onready var _body_shape: CollisionShape2D = $Body
@onready var _hurt_shape: CollisionShape2D = $Hurtbox/Shape


func _ready() -> void:
	super()
	_last_hp = hp
	_apply_size()


func _physics_process(delta: float) -> void:
	_leap_in -= delta
	if _leap_in <= 0.0:
		_leap_in = leap_interval
		velocity.y = -leap_force * Units.PX
	if hp < _last_hp:
		_last_hp = hp
		size -= 1.0
		_apply_size()
	super(delta)


## The fight ends at 1 HP. Unlike normal slimes the boss never splits.
func take_damage() -> void:
	if _dead:
		return
	hp -= 1
	_flash_hit()
	if hp <= 1:
		_dead = true
		defeated.emit()


func _apply_size() -> void:
	(_body_shape.shape as RectangleShape2D).size = BODY * size * Units.PX
	(_hurt_shape.shape as RectangleShape2D).size = BODY * size * Units.PX
	sprite.scale = Vector2.ONE * size * Units.PX / 100.0
