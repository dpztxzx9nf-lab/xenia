extends "res://scripts/world_gen/world_weapon_bench.gd"
## The weapon bench beside every Clan Stash. The same bench as at the eight places, but its power
## comes from the clan base's own breaker.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")

## The clan bases this belongs to.
var clan: Node3D


func _ready() -> void:
	name = "ClanBenches"
	hud = LootHud.new()
	hud.name = "ClanBenchHud"
	add_child(hud)
	overlay = Overlay.new()
	add_child(overlay)
	_raise_mod_bench()
	for i in clan.bases.size():
		benches.append(_raise(i, []))


func _raise(index: int, _row: Array) -> Dictionary:
	var spot: Vector3 = clan.bases[index]["frame"] * Sites.BENCH
	var site: Dictionary = Sites.SITES[index]
	var pad: Dictionary = _zone.field.poi(site["pad"])
	var bench := super(index, [site["pad"], spot.x - pad["x"], spot.z - pad["z"], site["yaw"], true])
	(bench["node"] as Node3D).position = spot
	bench["spot"] = spot
	return bench


## Only the ones that change, as this is asked for once a breaker is thrown.
func _process(_delta: float) -> void:
	pass


func relight() -> void:
	super._process(0.0)


func _powered(bench: Dictionary) -> bool:
	return not bench.is_empty() and clan.powered(int(bench["id"]))
