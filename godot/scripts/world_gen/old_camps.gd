extends RefCounted
## The five camps that could be claimed are gone. What a player had in them is carried over once: guns
## and supplies go into their stash lockers, the vehicle fittings stay on the vehicles, and whatever was
## built or lay in a machine comes back as Scrap. The old file is kept beside the new ones as it was.

const Fittings := preload("res://scripts/vehicle_gear/vehicle_fittings.gd")
const WalletSave := preload("res://scripts/world_gen/wallet_save.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const CAMPS := "clan_bases.json"
const FOUNDRY := "xenia_base_foundry.json"
const WALLS := "xenia_base_fortifications.json"
const KEPT := ".before-hideouts"

## What each step of something cost in Scrap, first to last.
const SMELTER: Array[int] = [0, 120, 300]
const WALL: Array[int] = [18, 36, 70]  # The last took two bars of steel as well.
const WIRE := 10
const BAY: Array[int] = [0, 45, 90]
const POWER := {"solar": [28, 46, 72], "wind": [32, 52, 80], "battery": [24, 42, 68]}
const RACK := {"wood_wall": 12, "steel_floor": 24, "steel_wall": 36}
## What lay in a foundry, in Scrap.
const WORTH := {"salvage": 1, "steel": 8, "ingot": 45, "barricade": 12}
const JOBS := {"steel": 3, "barricade": 4, "ammo": 10, "armor": 17, "ingot": 26}  # What went into a job.

## Where the files are. A check keeps its own somewhere else.
static var folder := "user://"
static var can_write := _can_write  # For a test to say no.


## {guns: [stash rows], supplies: {ammo, armor, meds}, vehicles: {id: {armor, fuel, trunk}}, scrap} of one
## player, or {} if there is nothing.
static func found(who: String) -> Dictionary:
	var camps := _read(CAMPS)
	var stash := _of(camps, "stash:" + who)
	var dress := _of(camps, "dress:" + who)
	var power := _of(camps, "power:" + who)
	var garage := _of(camps, "garage:stash:" + who)
	var smelters := _of(_of(_read(FOUNDRY), "owners"), who)
	var walls := _of(_of(_read(WALLS), "owners"), who)
	if [stash, dress, power, garage, smelters, walls, _of(camps, "bases:" + who)].all(func(part: Dictionary) -> bool: return part.is_empty()):
		return {}
	var got := {"guns": [], "supplies": {"ammo": 0, "armor": 0, "meds": 0}, "vehicles": {}, "scrap": 0}
	for row: Variant in _list(stash.get("weapons")):
		if row is Dictionary:
			_gun(got, str(row.get("weapon", "")), _whole(row.get("rarity")), _whole(row.get("mag")), _whole(row.get("reserve")))
	for kind: String in got["supplies"]:
		got["supplies"][kind] = _whole(_of(stash, "supplies").get(kind))
	for id: Variant in dress:
		var rack := _of(dress, id)
		got["scrap"] += int(RACK.get(rack.get("kind"), 0))
		for kind: Variant in _list(rack.get("slots")):
			var name_of := str(kind)
			if name_of != "":
				_gun(got, name_of, 0, int(Weapons.spec(Weapons.resolve(name_of)).get("mag", 0)), 0)
	for id: Variant in power:
		for part: String in POWER:
			got["scrap"] += _sum(POWER[part], _whole(_of(power, id).get(part)))
	for id: Variant in _of(garage, "bays"):
		got["scrap"] += _sum(BAY, _whole(_of(_of(garage, "bays"), id).get("level")))
	got["vehicles"] = _of(garage, "vehicles").duplicate(true)
	for id: Variant in walls:
		for part: Variant in _of(_of(walls, id), "walls"):
			got["scrap"] += _sum(WALL, _whole(_of(_of(_of(walls, id), "walls"), part).get("tier")))
		got["scrap"] += WIRE * _of(_of(walls, id), "wires").values().count(true)
	for id: Variant in smelters:
		_empty(got, _of(smelters, id))
	return got


# A foundry: its tier, its hopper, the jobs in line and what lay in the tray.
static func _empty(got: Dictionary, row: Dictionary) -> void:
	got["scrap"] += _sum(SMELTER, _whole(row.get("tier"))) + _whole(row.get("salvage")) * WORTH["salvage"]
	for job: Variant in _list(row.get("line")):
		if job is Dictionary:
			got["scrap"] += int(JOBS.get(job.get("id"), 0))
	for raw: Variant in _list(row.get("tray")):
		var item := Trunk.checked(raw)
		if item.is_empty():
			continue
		match String(item["id"]):
			"ammo":
				got["supplies"]["ammo"] += maxi(1, ceili(float(item["n"]) / maxi(1, int(Weapons.spec(item["weapon"]).get("pack", Weapons.spec(item["weapon"]).get("mag", 1))))))
			"armor":
				got["supplies"]["armor"] += int(item["n"])
			_:
				got["scrap"] += int(item["n"]) * int(WORTH.get(item["id"], 0))


## Give a player what they had, and forget it. `stash` is poi_stash_locker.gd, `fittings`
## vehicle_fittings.gd. Returns what it was, as `found`.
static func carry_over(who: String, stash: Node, fittings: Node, wallet: Node) -> Dictionary:
	if folder == "user://" and DisplayServer.get_name() == "headless":
		return {}  # A test or a server, never a player.
	var got := found(who)
	if got.is_empty():
		return {}
	# Nothing is moved unless all of it can be written down, so that nothing gets lost or comes twice.
	var written: Array[String] = [stash.stash_path, Fittings.path, WalletSave.PATH]
	for file: String in [CAMPS, FOUNDRY, WALLS]:
		if FileAccess.file_exists(folder + file):
			written.append(folder + file)
			if not FileAccess.file_exists(folder + file + KEPT) and DirAccess.copy_absolute(ProjectSettings.globalize_path(folder + file), ProjectSettings.globalize_path(folder + file + KEPT)) != OK:
				return {}
	if not written.all(can_write) or not _has_room(got):
		push_warning("What was in the old camps stays there until the saves can be written")
		return {}
	stash.take_in(got["guns"], got["supplies"])
	fittings.take_in(got["vehicles"])
	if got["scrap"] > 0:
		wallet.add_scrap(got["scrap"], "Old camps", true)
	_forget(who)
	return got


## What to tell them, or "".
static func words(got: Dictionary) -> String:
	if got.is_empty():
		return ""
	var parts := PackedStringArray()
	var many: int = got["guns"].size()
	if many > 0:
		parts.append("%d gun%s in your stash lockers" % [many, "" if many == 1 else "s"])
	elif got["supplies"].values().any(func(n: int) -> bool: return n > 0):
		parts.append("supplies in your stash lockers")
	if got["scrap"] > 0:
		parts.append("%d scrap back for what you built" % got["scrap"])
	return "You have " + " and ".join(parts) if not parts.is_empty() else "Your own base is the place to build now"


static func _can_write(path: String) -> bool:
	return not FileAccess.file_exists(path) or FileAccess.open(path, FileAccess.READ_WRITE) != null


# Room on the disk for as much again as is about to be saved.
static func _has_room(got: Dictionary) -> bool:
	var path := folder + "old_camps_room.tmp"
	var words_of := JSON.stringify(got).repeat(4)
	var fits := QuietSave.put(path, words_of) and FileAccess.get_file_as_string(path).length() == words_of.length()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return fits


static func _forget(who: String) -> void:
	var camps := _read(CAMPS)
	for part: String in ["bases:", "stash:", "dress:", "power:", "garage:stash:"]:
		camps.erase(part + who)
	_write(CAMPS, camps)
	for file: String in [FOUNDRY, WALLS]:
		var all := _read(file)
		if all.get("owners") is Dictionary:
			(all["owners"] as Dictionary).erase(who)
			_write(file, all)


static func _write(file: String, all: Dictionary) -> void:
	if FileAccess.file_exists(folder + file) and not QuietSave.put(folder + file, JSON.stringify(all, "\t")):
		push_warning("Could not save %s" % file)


static func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(folder + file):
		return {}
	var parser := JSON.new()
	return parser.data if parser.parse(FileAccess.get_file_as_string(folder + file)) == OK and parser.data is Dictionary else {}


static func _gun(got: Dictionary, kind: String, tier: int, mag: int, reserve: int) -> void:
	kind = Weapons.resolve(kind)
	if kind != "" and not Weapons.spec(kind).is_empty() and not Weapons.is_melee(kind):
		got["guns"].append({"weapon": kind, "rarity": Rarity.clamp_tier(tier), "mag": mag, "reserve": reserve})


static func _sum(steps: Array, many: int) -> int:
	return steps.slice(0, clampi(many, 0, steps.size())).reduce(func(sum: int, step: int) -> int: return sum + step, 0)


static func _of(all: Dictionary, key: Variant) -> Dictionary:
	return all[key] if all.get(key) is Dictionary else {}


static func _list(raw: Variant) -> Array:
	return raw if raw is Array else []


static func _whole(raw: Variant) -> int:
	return clampi(int(raw), 0, 100000) if (raw is int or raw is float) and is_finite(raw) else 0
