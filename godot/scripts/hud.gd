extends CanvasLayer
## Courage vial, hearts, heal prompt, pause panel and the ending card.

const FULL_VIAL := 3

@onready var vial: AnimatedSprite2D = $Vial
@onready var hearts: AnimatedSprite2D = $Hearts
@onready var heal_prompt: Label = $HealPrompt
@onready var pause_panel: Control = $Pause
@onready var ending: Control = $Ending

var _ending_ready := false


func _ready() -> void:
	$Pause/Resume.pressed.connect(_set_paused.bind(false))


func bind(player: Player) -> void:
	player.stats_changed.connect(_on_stats_changed)
	_on_stats_changed(player.hp, player.courage)


func _on_stats_changed(hp: int, courage: int) -> void:
	vial.play(str(clampi(courage, 0, FULL_VIAL)))
	hearts.play(str(clampi(hp, 0, 5)))
	heal_prompt.visible = courage >= FULL_VIAL


func show_ending() -> void:
	ending.show()
	# Short grace period so the winning click doesn't dismiss the card.
	await get_tree().create_timer(1.0).timeout
	_ending_ready = true


func _input(event: InputEvent) -> void:
	if ending.visible:
		if _ending_ready and event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
			Game.go_to_menu()
	elif event.is_action_pressed("pause") and not Game.changing:
		_set_paused(not get_tree().paused)


func _set_paused(paused: bool) -> void:
	get_tree().paused = paused
	pause_panel.visible = paused
	if paused:
		$Pause/Resume.grab_focus()
