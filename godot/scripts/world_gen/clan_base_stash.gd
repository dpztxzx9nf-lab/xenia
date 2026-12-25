extends "res://scripts/world_gen/poi_stash_locker.gd"
## The Clan Stash: the lockers of poi_stash_locker.gd, one in each clan base, all opening onto the
## same store. It is kept in the clan bases' own file and only opens under full power.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")

## The clan bases this belongs to.
var clan: Node3D


func _init() -> void:
	title = "Clan Stash"


func _ready() -> void:
	name = "ClanStash"
	hud = LootHud.new()
	hud.name = "ClanStashHud"
	add_child(hud)
	_latch = _make_latch()
	if not WorldSfx.silent:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = WorldSfx.effects_bus()
		voice.max_distance = 28.0
		voice.unit_size = 6.0
		add_child(voice)
		_voices.append(voice)
	_build_ui()
	load_stash()
	for i in clan.bases.size():
		lockers.append(_raise(i, []))


func _raise(index: int, _row: Array) -> Dictionary:
	var base: Dictionary = clan.bases[index]
	var spot: Vector3 = base["frame"] * Sites.STASH
	var site: Dictionary = Sites.SITES[index]
	var pad: Dictionary = _zone.field.poi(site["pad"])
	var locker := super(index, [site["pad"], spot.x - pad["x"], spot.z - pad["z"], site["yaw"]])
	# On the floor of the house instead of on the ground.
	(locker["node"] as Node3D).position = spot
	locker["spot"] = spot
	for part in (locker["node"] as Node3D).get_children():
		if part is Label3D:
			part.text = "CLAN STASH"
	return locker


func _slot_key() -> String:
	return "stash:" + super()


func _powered(locker: Dictionary) -> bool:
	return not locker.is_empty() and clan.powered(int(locker["id"]))
