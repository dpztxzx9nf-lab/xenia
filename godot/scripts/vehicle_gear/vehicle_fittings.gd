extends Node
## What a garage welds onto a vehicle for good: armor, a bigger tank and more room for cargo. It is
## bought at the garage pad of a player's base, see player_bases_manager.gd, and each player's own game
## keeps it, by vehicle.

const Look := preload("res://scripts/vehicle_gear/vehicle_fittings_mesh.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")

const PATH := "user://xenia_vehicle_fittings.json"
## In the order in which they are offered: [name, price in Scrap, what it is called].
const PARTS: Array[Array] = [["armor", 35, "Armor and a Bullbar"], ["fuel", 30, "a Bigger Fuel Tank"], ["trunk", 28, "a Cargo Rack"]]
const TRUNK_EXTRA := 4
const FUEL_GAIN := 1.4
const ARMOR_SCALE := 0.62
const RAM_GAIN := 1.35

static var path := PATH

var _world: Node
var _who := ""
var _fits: Dictionary = {}  # Vehicle id -> {armor, fuel, trunk}.


func setup(world: Node, who: String) -> void:
	name = "VehicleFittings"
	_world = world
	_who = who
	take_in(_all().get(_who, {}), false)


func fittings(id: String) -> Dictionary:
	return _fits.get(id, {"armor": false, "fuel": false, "trunk": false})


## The next part that this vehicle can get, as a row of PARTS, or [].
func next_for(craft: Node3D) -> Array:
	var id := vehicle_id(craft)
	if id != "":
		for part in PARTS:
			if not fittings(id)[part[0]]:
				return part
	return []


func price_of(part: Array) -> int:
	return SkillTrees.scaled_cost(part[1])


## Weld the next part on. False if there is none, or not enough Scrap for it.
func fit_next(craft: Node3D) -> bool:
	var part := next_for(craft)
	var trade: Variant = _world.get("trading")
	if part.is_empty() or not is_instance_valid(trade) or not trade.spend_scrap(price_of(part)):
		return false
	var id := vehicle_id(craft)
	var fit := fittings(id).duplicate()
	fit[part[0]] = true
	_fits[id] = fit
	apply_to(craft, id)
	_save()
	WorldSfx.play_3d("weld", craft.global_position + Vector3.UP * 0.6, -4.0, 40.0, 8.0)
	return true


## Rows from a file. Whatever is fitted already stays.
func take_in(rows: Variant, keep := true) -> void:
	if rows is not Dictionary or (rows as Dictionary).is_empty():
		return
	for id: Variant in rows:
		var row: Variant = rows[id]
		if row is Dictionary:
			var had := fittings(str(id))
			var fit := {}
			for part in PARTS:
				fit[part[0]] = had[part[0]] or row.get(part[0]) == true
			_fits[str(id)] = fit
	if keep:
		_save()


func apply_all() -> void:
	var all := _vehicles()
	for id: String in all:
		apply_to(all[id], id)


func apply_to(craft: Node3D, id: String) -> void:
	if not is_instance_valid(craft):
		return
	var fit := fittings(id)
	craft.set_meta(&"garage_fit", fit)
	craft.set("fuel_max", 100.0 * FUEL_GAIN if fit["fuel"] else 100.0)
	craft.set("health_max", 100.0)
	craft.set("damage_scale", ARMOR_SCALE if fit["armor"] else 1.0)
	craft.set("ram_power", RAM_GAIN if fit["armor"] else 1.0)
	craft.trunk.capacity = _trunk_of(craft) + (TRUNK_EXTRA if fit["trunk"] else 0)
	craft.fuel = minf(craft.fuel, craft.get("fuel_max") if craft.get("fuel_max") != null else 100.0)
	craft.health = minf(craft.health, craft.get("health_max") if craft.get("health_max") != null else 100.0)
	Look.fit_kit(craft, fit["armor"], fit["trunk"])


func vehicle_id(craft: Node3D) -> String:
	var id: Variant = _vehicles().find_key(craft)
	return id if id is String else ""


func _vehicles() -> Dictionary:
	var all := {}
	if _world.get("buggies") is Dictionary:
		all.merge(_world.buggies)
	var air: Variant = _world.get("aircraft")
	if is_instance_valid(air):
		for id: String in air.helicopters:
			all["air_" + id] = air.helicopters[id]
	return all


static func _trunk_of(craft: Node3D) -> int:
	if craft.is_in_group("aircraft"):
		return int(craft.PLAN["trunk"]) if craft.get("PLAN") is Dictionary else 10
	var profile: Variant = craft.get("profile")
	return int(profile["trunk"]) if profile is Dictionary else craft.trunk.capacity


static func _all() -> Dictionary:
	if path == PATH and DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path):
		return {}  # Without a screen it is a test or a server, never a player.
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _save() -> void:
	if path == PATH and DisplayServer.get_name() == "headless":
		return
	var all := _all()
	all[_who] = _fits
	if not QuietSave.put(path, JSON.stringify(all, "\t")):
		push_warning("Could not save the vehicle fittings")
