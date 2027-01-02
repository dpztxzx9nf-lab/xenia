extends Node
## What each player has bolted onto their vehicles, and the spare parts on the shelf of their garage.
## Each player's own game keeps it, by vehicle. car_parts.gd says what there is and what it does; the
## work itself is done at the garage pad of a base, see garage_screen.gd.

const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Look := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")

signal changed

const PATH := "user://xenia_vehicle_fittings.json"
## Kept beside the vehicles in the same file. No vehicle can have these names.
const SHELF := "_shelf"
const HELD := "_held"
const REACH := 6.0  # How near this player has to be for the others to be told what is on it.

static var path := PATH
## True while the file on disk could not be read and could not be moved aside.
static var unread := false

var shelf: Array[String] = []
var held := ""  # The part that was in their hands when they left.

var _world: Node
var _who := ""
var _builds: Dictionary[String, int] = {}  # Vehicle id -> build.
var _tell_left := 2.0


func setup(world: Node, who: String) -> void:
	name = "VehicleFittings"
	_world = world
	_who = who
	take_in(_all().get(_who, {}), false)


func build_of(id: String) -> int:
	return _builds.get(id, 0)


static func kind_of(id: String) -> String:
	return Parts.HELI if id.begins_with("air_") else Highway.class_of(id)


## Rows from a file. An old one says {armor, fuel, trunk}, and becomes the parts that do the same or
## more. Whatever is fitted already stays.
func take_in(rows: Variant, keep := true) -> void:
	if rows is not Dictionary or (rows as Dictionary).is_empty():
		return
	for id: Variant in rows:
		var row: Variant = rows[id]
		if str(id) == SHELF:
			if row is Array:
				for part: Variant in row:
					if part is String and Parts.known(part):
						shelf.append(part)
		elif str(id) == HELD:
			held = row if row is String and Parts.known(row) else ""
		elif row is Dictionary:
			var build := Parts.from_old(row, kind_of(str(id)))
			if row.get("build") is float or row.get("build") is int:
				build = Parts.over(Parts.checked(int(row["build"]), kind_of(str(id))), build)
			_builds[str(id)] = Parts.over(build_of(str(id)), build)
	if keep:
		save()


func apply_all() -> void:
	var all := _vehicles()
	for id: String in all:
		apply_to(all[id], id)


func apply_to(craft: Node3D, id: String) -> void:
	if not is_instance_valid(craft):
		return
	var build := build_of(id)
	if craft.has_method("fit_own"):
		craft.fit_own(build)
		return
	# A helicopter.
	craft.fuel_max = 100.0 * Parts.scale(build, "fuel")
	craft.damage_scale = Parts.scale(build, "hurt")
	craft.trunk.capacity = int(craft.PLAN["trunk"]) + Parts.more_slots(build)
	craft.fuel = minf(craft.fuel, craft.fuel_max)
	Look.wear(craft, build)


func vehicle_id(craft: Node3D) -> String:
	var id: Variant = _vehicles().find_key(craft)
	return id if id is String else ""


# Work on a vehicle

## Bolts a part on. What was in its place goes on the shelf.
func bolt_on(craft: Node3D, part: String) -> bool:
	var id := vehicle_id(craft)
	if id == "" or why_not(craft, part) != "":
		return false
	var build := build_of(id)
	var old := Parts.at(build, Parts.slot_of(part))
	if old != "":
		shelf.append(old)
	_refit(craft, id, Parts.with(build, part), Parts.with(_worn(craft, build), part))
	return true


## Takes the part in this place off and lays it on the shelf.
func take_off(craft: Node3D, slot: String) -> bool:
	var id := vehicle_id(craft)
	var part := Parts.at(build_of(id), slot)
	if part == "" or why_keep(craft, slot) != "":
		return false
	shelf.append(part)
	_refit(craft, id, Parts.without(build_of(id), slot), Parts.without(_worn(craft, build_of(id)), slot))
	return true


## Why a part cannot go on this one, in words for the screen, or "". A part that comes out of its own
## trunk leaves room there.
func why_not(craft: Node3D, part: String, from_trunk := false) -> String:
	var id := vehicle_id(craft)
	if id == "" or not Parts.fits(part, kind_of(id)):
		return "Does not fit this vehicle"
	if Parts.at(build_of(id), Parts.slot_of(part)) == part:
		return "Already on it"
	return _too_full(craft, Parts.with(build_of(id), part), int(Parts.PARTS[part]["size"]) if from_trunk else 0)


func why_keep(craft: Node3D, slot: String) -> String:
	return _too_full(craft, Parts.without(build_of(vehicle_id(craft)), slot))


func _too_full(craft: Node3D, next: int, leaves := 0) -> String:
	var room: int = craft.trunk.capacity + Parts.more_slots(next) - Parts.more_slots(build_of(vehicle_id(craft)))
	return "Empty the trunk first" if craft.trunk.used() - leaves > room else ""


func _worn(craft: Node3D, otherwise: int) -> int:
	return craft.parts if craft.get("parts") != null else otherwise


func _refit(craft: Node3D, id: String, mine: int, all: int) -> void:
	_builds[id] = mine
	apply_to(craft, id)
	if craft.has_method("fit_own"):
		craft.wear(all)
		craft.sync.ask("parts%d" % all)
	WorldSfx.play_3d("weld", craft.global_position + Vector3.UP * 0.6, -4.0, 40.0, 8.0)
	save()
	changed.emit()


# The shelf

func put_up(part: String) -> void:
	shelf.append(part)
	save()
	changed.emit()


func take_down(part: String) -> bool:
	if part not in shelf:
		return false
	shelf.erase(part)
	save()
	changed.emit()
	return true


func hold(part: String) -> void:
	if held != part:
		held = part
		save()


# Every now and then

## A parked vehicle that starts afresh online knows nothing of what this player bolted on, so beside it
## their game says so again.
func _process(delta: float) -> void:
	_tell_left -= delta
	if _tell_left > 0.0:
		return
	_tell_left = 2.0
	var me: Variant = _world.get("player")
	if not is_instance_valid(me) or _world.get("buggies") is not Dictionary:
		return
	for id: String in _builds:
		var craft: Variant = _world.buggies.get(id)
		if is_instance_valid(craft) and craft.following and craft.occupant(0) == null and craft.sync.told_parts != craft.parts and craft.global_position.distance_to(me.global_position) < REACH - 0.5:
			craft.sync.ask("parts%d" % craft.parts)


func _vehicles() -> Dictionary:
	var all := {}
	if _world.get("buggies") is Dictionary:
		all.merge(_world.buggies)
	var air: Variant = _world.get("aircraft")
	if is_instance_valid(air):
		for id: String in air.helicopters:
			all["air_" + id] = air.helicopters[id]
	return all


static func _all() -> Dictionary:
	if path == PATH and DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path):
		unread = false
		return {}  # Without a screen it is a test or a server, never a player.
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		unread = false
		return parsed
	# Never write over something that could not be read.
	push_error("The vehicle-fittings save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK
	return {}


func save() -> void:
	if path == PATH and DisplayServer.get_name() == "headless":
		return
	var rows := {}
	for id in _builds:
		rows[id] = {"build": _builds[id]}
	if not shelf.is_empty():
		rows[SHELF] = shelf
	if held != "":
		rows[HELD] = held
	var all := _all()
	if unread:
		push_error("The vehicle-fittings save could not be read. It is kept as it was.")
		return
	all[_who] = rows
	if not QuietSave.put(path, JSON.stringify(all, "\t")):
		push_warning("Could not save the vehicle fittings")
