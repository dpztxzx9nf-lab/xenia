extends Node3D
## Parachute supply crates dropped from the helicopter belly. On landing a glowing
## smoke-and-flare marker lights so a squad can find the gear.

const FALL := 4.2
const CHUTE_OPEN := 0.45
const FLARE_LIFE := 28.0
const SMOKE := Color("CFCBC2")

var craft: Node3D
var drops: Array[Node3D] = []


func setup(heli: Node3D) -> void:
	craft = heli
	name = "CargoDrop"


func can_drop() -> bool:
	return craft != null and not craft.grounded and float(craft.altitude) > 3.0


## What lies in the cargo bay, and nothing else.
func drop() -> Node3D:
	if craft == null:
		return null
	if not can_drop():
		if craft.hud:
			craft.hud.note("CLIMB A LITTLE TO DROP CARGO")
		return null
	var pack: Array[Dictionary] = _take_load()
	if pack.is_empty():
		if craft.hud:
			craft.hud.note("THE CARGO BAY IS EMPTY")
		return null
	var crate := _let_go(pack, craft.global_position + Vector3.DOWN * 0.85)
	if craft.sync.shared:
		craft.sync.crate_dropped(crate)
	if craft.hud:
		craft.hud.note("CARGO AWAY")
	return crate


## One that fell out in another game.
func show_drop(at: Vector3) -> Node3D:
	var crate := _let_go([] as Array[Dictionary], at)
	crate.own = false
	return crate


func _let_go(pack: Array[Dictionary], at: Vector3) -> Node3D:
	var crate := _make_crate(pack)
	craft.get_parent().add_child(crate)
	crate.global_position = at
	drops.append(crate)
	return crate


func last_drop() -> Node3D:
	return drops.back() if drops.size() > 0 else null


func _take_load() -> Array[Dictionary]:
	var pack: Array[Dictionary] = []
	if craft.trunk != null and craft.trunk.used() > 0:
		while craft.trunk.used() > 0:
			var row: Dictionary = craft.trunk.take(0, 99)
			if row.is_empty():
				break
			pack.append(row)
	return pack


func _make_crate(pack: Array[Dictionary]) -> Node3D:
	var crate := Node3D.new()
	crate.name = "HeliCargoCrate"
	crate.set_script(preload("res://scripts/vehicles/heli_cargo_crate.gd"))
	crate.call("setup", craft, pack)
	return crate
