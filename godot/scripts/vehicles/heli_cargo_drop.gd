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
	var crate := _make_crate(pack)
	var host := craft.get_parent()
	if host == null:
		host = craft
	host.add_child(crate)
	crate.global_position = craft.global_position + Vector3.DOWN * 0.85
	drops.append(crate)
	if craft.hud:
		craft.hud.note("CARGO AWAY")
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
