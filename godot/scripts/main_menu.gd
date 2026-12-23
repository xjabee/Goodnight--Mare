extends Control


func _ready() -> void:
	$NewGame.pressed.connect(Game.new_game)
	$Exit.pressed.connect(get_tree().quit)
	# Continue and Options had no action in the Unity version either.
	for button: Button in [$NewGame, $Continue, $Options, $Exit]:
		button.mouse_entered.connect(button.grab_focus)
	$NewGame.grab_focus()
