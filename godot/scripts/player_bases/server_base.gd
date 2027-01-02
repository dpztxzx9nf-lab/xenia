extends "res://scripts/player_bases/player_base_compound.gd"
## A compound on the dedicated server: the same solids in the same places as in everybody's own
## game, and nothing to look at. scripts/coop/base_walls.gd puts it up and takes it down.

var row: Dictionary = {}
var _built := []


func _init() -> void:
	solids_only = true


## `told` has been through SharedBaseRules.clean. Paint, crew and stash change nothing solid.
func follow(told: Dictionary) -> void:
	if is_same(row, told):
		return
	row = told
	read_row(told)
	_planted = true
	var build := [_at, _yaw, _bays, walls_tier, rank, gate_locked, fitted, Talents.PATHS.map(talent), gate_side, wall_shape, yard, frame]
	if build != _built:
		_built = build
		_raise()
	else:
		_show_wear()
