extends Node
## Sees when a player reaches one of the milestones of milestone_cosmetics.gd, and puts the badge on
## them that they chose in the lobby.

const Cosmetics := preload("res://scripts/milestone_cosmetics.gd")
const Pin := preload("res://scripts/milestone_pin.gd")
const Phase := preload("res://scripts/world_gen/bunker_vaults/bunker_rules.gd").Phase
const EVERY := 0.5

var _world: Node
var _player: CharacterBody3D
var _wait := 0.0


func setup(world: Node, player: CharacterBody3D) -> void:
	name = "MilestoneWatch"
	_world = world
	_player = player
	Cosmetics.load_saved()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	for id in reached():
		Cosmetics.unlock(id)
	if is_instance_valid(_player) and _player.humanoid:
		var trim := Cosmetics.equipped()
		Pin.wear_pin(_player.humanoid, trim, Cosmetics.tint_of(trim))


## Those that are reached now and were not before.
func reached() -> Array[String]:
	var found: Array[String] = []
	for row in Cosmetics.MILESTONES:
		if not Cosmetics.is_unlocked(row["id"]) and _is_reached(row["id"]):
			found.append(row["id"])
	return found


func _is_reached(id: String) -> bool:
	match id:
		"night_siege":
			return Career.dawns_held >= 1
		"zombies_50":
			return Career.zombie_kills >= 50
		"supply_drop":
			var drops := _world.get_node_or_null(^"SupplyDrops")
			var crate: Variant = drops.get("drop") if drops else null
			return int(_world.get("_drops_claimed")) >= 1 or crate != null and crate.get("opened") == true
		"bunker_breach":
			var bunkers: Variant = _world.get("bunkers")
			return bunkers != null and bunkers.get("rules") != null and bunkers.rules.rows.any(func(row: Dictionary) -> bool: return int(row.get("phase", 0)) in [Phase.OPEN, Phase.COOLDOWN])
		"coop_raid":
			var raids := _world.get_node_or_null(^"CoopRaids")
			return raids != null and (int(raids.get("completed")) >= 1 or raids.get("claimed") is Dictionary and true in raids.claimed.values())
	return false
