extends "res://scripts/world_gen/no_fake_props/glass_pane.gd"
## One pane of a greenhouse. It breaks like any window, under a shot, a swing or a zombie, but
## nobody comes by to replace it: that takes Scrap.

## Its number in the greenhouse, and whether it lies in the roof.
var slot := 0
var overhead := false


## Already broken when the game was left, so without the noise.
func knock_out() -> void:
	broken = true
	collision_layer = 0
	remove_from_group(&"breakable")
	remove_from_group(&"glass_panes")
	_shown.mesh = _teeth
