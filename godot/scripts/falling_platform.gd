extends Node2D
## Drops after being stood on for a while, then rises back from below.

@export var time_to_fall := 2.0
@export var fall_distance := 27.82
@export var fall_time := 2.0
@export var rise_from := 72.56
@export var rise_time := 12.0

var _stood_on := 0.0
var _moving := false

@onready var platform: AnimatableBody2D = $Platform
@onready var sensor: Area2D = $Sensor
@onready var _rest: Vector2 = $Platform.position


func _physics_process(delta: float) -> void:
	if _moving:
		return
	_stood_on += delta * sensor.get_overlapping_bodies().size()
	if _stood_on >= time_to_fall:
		_fall()


func _fall() -> void:
	_moving = true
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE)
	tween.tween_property(platform, "position", _rest + Vector2(0, fall_distance * Units.PX), fall_time).set_ease(Tween.EASE_IN)
	tween.tween_property(platform, "position", _rest + Vector2(0, rise_from * Units.PX), 0.0)
	tween.tween_property(platform, "position", _rest, rise_time).set_ease(Tween.EASE_OUT)
	await tween.finished
	_stood_on = 0.0
	_moving = false
