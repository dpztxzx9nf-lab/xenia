extends Node3D
## Hand weapons left lying about the places: a crowbar by the pumps, a bat outside the diner,
## a fire axe where there would be one. They are ordinary weapon pickups of
## world_loot_crates.gd. One that was taken is gone for everybody until somebody leaves another
## there, see stock/stock_keeper.gd.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const LAID_WITHIN := 70.0
const LOOK_EVERY := 0.5

## [pad, x, z, weapon]
const SPOTS: Array[Array] = [
	[&"main_street", -8.6, 24.0, "crowbar"],
	[&"main_street", 24.0, 46.0, "baseball_bat"],
	[&"main_street", -8.6, -38.0, "fire_axe"],
	[&"camp", 10.0, 3.0, "fire_axe"],
	[&"timber_lodge", 6.0, -24.0, "fire_axe"],
	[&"fire_lookout", 5.0, 5.0, "fire_axe"],
	[&"desert_rose_motel", 6.0, 8.0, "baseball_bat"],
	[&"airfield", -64.0, -84.0, "crowbar"],
	[&"airfield", 40.0, -56.0, "fire_axe"],
	[&"kelp_bay_port", 12.0, -6.0, "crowbar"],
	[&"kelp_bay_port", 30.0, 66.0, "baseball_bat"],
	[&"lighthouse", 12.0, 24.0, "crowbar"],
	[&"kelp_bay_city", 26.0, 30.0, "crowbar"],
	[&"kelp_bay_city", 54.0, 99.6, "fire_axe"],
	[&"kelp_bay_city", -32.0, 41.0, "baseball_bat"],
	[&"maple_heights", 74.0, 30.0, "baseball_bat"],
	[&"maple_heights", 112.1, 83.6, "machete"],
	[&"maple_heights", -88.9, 47.3, "baseball_bat"],
	[&"millbrook", 80.0, 137.0, "machete"],
	[&"millbrook", -71.0, 32.0, "crowbar"],
	[&"millbrook", 124.0, -92.0, "fire_axe"],
	[&"cinder_ridge", -124.0, -68.6, "crowbar"],
	[&"cinder_ridge", -20.0, 24.0, "fire_axe"],
	[&"cinder_ridge", 88.0, -20.0, "machete"],
	[&"silver_gulch", 76.0, -90.0, "crowbar"],
	[&"silver_gulch", -78.0, 7.0, "fire_axe"],
	[&"silver_gulch", -112.0, -16.6, "machete"],
	[&"gull_cove", 72.0, 24.0, "fire_axe"],
	[&"gull_cove", -41.6, 88.0, "machete"],
	[&"gull_cove", 34.0, 104.0, "crowbar"],
	[&"cinder_ridge", -122.4, -68.6, "sledgehammer"],
	[&"kelp_bay_port", 30.0, 64.2, "sledgehammer"],
	[&"millbrook", -69.2, 32.0, "sledgehammer"],
	[&"gull_cove", 36.0, 104.0, "spear"],
	[&"timber_lodge", 7.8, -24.0, "spear"],
	[&"camp", 11.8, 3.0, "shovel"],
	[&"millbrook", 80.0, 135.2, "shovel"],
	[&"silver_gulch", -76.2, 7.0, "shovel"],
	[&"maple_heights", 74.0, 28.2, "shovel"],
	[&"kelp_bay_city", 47.0, -98.6, "riot_shield"],
	[&"airfield", -62.2, -84.0, "riot_shield"],
]

## One for each spot: {"spot", "weapon", "pickup", "laid", "taken", "of"}.
var finds: Array[Dictionary] = []

var _zone: Node3D
var _player: CharacterBody3D
var _loot: Node3D
var _wait := 0.0


func setup(zone: Node3D, player: CharacterBody3D, loot: Node3D) -> void:
	name = "MeleeFinds"
	_zone = zone
	_player = player
	_loot = loot
	for spot in SPOTS:
		finds.append({"spot": Places.stand(spot), "weapon": spot[3], "pickup": null, "laid": false, "taken": false, "of": self})


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	var here: Vector3 = _loot.to_local(_player.global_position)
	for find in finds:
		if find["laid"]:
			# Gone once taken, by whichever way.
			if not is_instance_valid(find["pickup"]) or find["pickup"] not in _loot.loose:
				find["pickup"] = null
				find["laid"] = false
				find["taken"] = true
				get_parent().stock.open(find, _loot.to_global(find["spot"]), [], "Loot", -INF, false, Callable() if find.get("had", true) else _player.drop_weapon.bind(find["weapon"]))
			else:
				find["had"] = find["weapon"] in _player.owned_weapons
			continue
		var at: Vector3 = find["spot"]
		if find["taken"] or here.distance_to(at) > LAID_WITHIN or not _zone.is_solid(at.x, at.z):
			continue
		var ground: Dictionary = _loot._floor_under(at, 1.4, 6.0)
		if not ground.is_empty():
			find["pickup"] = _loot.drop_weapon(_loot.to_local(ground["position"]), find["weapon"], Rarity.Tier.COMMON)
			find["laid"] = true


## Somebody else has it.
func show_open(find: Dictionary) -> void:
	find["taken"] = true
	find["laid"] = false
	if is_instance_valid(find["pickup"]):
		_loot.loose.erase(find["pickup"])
		find["pickup"].leave()
	find["pickup"] = null


func refill(find: Dictionary) -> void:
	find["taken"] = false
