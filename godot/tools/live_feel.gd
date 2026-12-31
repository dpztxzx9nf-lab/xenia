extends Node
## Prints every number of the motion gym as the game has it now, for scripts/make-preset-live.py.

const Feel := preload("res://scripts/gym/feel_values.gd")


func _ready() -> void:
	print("LIVE FEEL " + JSON.stringify(Feel.everything(), "", true, true))
	get_tree().quit()
