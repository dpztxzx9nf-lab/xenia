extends RefCounted
## The five jobs in a compound: where each is done, how long one round of it takes, and what it
## really changes. A round takes and gives the same things that the player would by hand: seeds and
## beds, Raw Salvage and the foundry line, fuel and engine health, the Clan Stash and Cash.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")
const GlassLook := preload("res://scripts/world_gen/tycoon/base_greenhouse_mesh.gd")
const Market := preload("res://scripts/world_gen/base_market_dock.gd")

enum Role { NONE, BOTANIST, MACHINIST, MECHANIC, QUARTERMASTER, GUARD }

const JOBS := {
	Role.NONE: {"key": "none", "title": "Unassigned", "place": "the bunks", "cycle": 5.0, "tint": Color("7F8FA3"), "hat": Color("5D7288"), "clip": "Idle_Talking_Loop", "cue": ""},
	Role.BOTANIST: {"key": "botanist", "title": "Greenhouse Botanist", "place": "the greenhouse", "cycle": 10.0, "tint": Color("4F9E57"), "hat": Color("E3BE62"), "clip": "Fixing_Kneeling", "cue": "water"},
	Role.MACHINIST: {"key": "machinist", "title": "Foundry Machinist", "place": "the foundry", "cycle": 14.0, "tint": Color("D9722E"), "hat": Color("4A5563"), "clip": "Interact", "cue": "hammer"},
	Role.MECHANIC: {"key": "mechanic", "title": "Garage Mechanic", "place": "the garage lift", "cycle": 10.0, "tint": Color("2F78B7"), "hat": Color("C23A2E"), "clip": "Fixing_Kneeling", "cue": "ratchet"},
	Role.QUARTERMASTER: {"key": "quartermaster", "title": "Market Dock Quartermaster", "place": "the market dock", "cycle": 24.0, "tint": Color("B98A2E"), "hat": Color("7A4FA0"), "clip": "Interact", "cue": "coins"},
	Role.GUARD: {"key": "guard", "title": "Watchtower Guard", "place": "the watchtower", "cycle": 5.0, "tint": Color("5E6E46"), "hat": Color("39452F"), "clip": "", "cue": ""},
}
const ORDER: Array[int] = [Role.BOTANIST, Role.MACHINIST, Role.MECHANIC, Role.QUARTERMASTER, Role.GUARD]

const DRY := 0.35  # A bed with less water than this gets some.
const WILTING := 0.12
const EDIBLE: Array[String] = ["med_herb", "stamina_root"]
const FORAGE_AFTER := 4  # Rounds with an empty bed and no seed before the botanist finds one.
const SCRAP_KEPT := 30  # The machinist leaves the player this much Scrap.
const SCRAP_FED := 4
const SALVAGE_MADE := 3
const STEEL_WANTED := 3
const BOOST := 12.0  # Seconds of fire that one round at the foundry is worth.
const FUEL_EACH := 9.0
const HEALTH_EACH := 9.0
const SERVICE_SCRAP := 1
const KEEP := {"ammo": 4, "armor": 2, "meds": 3}  # What the quartermaster never sells.
const KEEP_RATIONS := 12
const MOST_SOLD := 5

## Where a job is done, in the yard's own space: [stand here, look there].
const FOUNDRY_POST: Array[Vector3] = [Vector3(8.15, 0.0, 1.45), Vector3(9.7, 1.0, 1.3)]
const LIFT_POSTS: Array[Array] = [
	[Vector3(-3.15, 0.0, 2.2), Vector3(0, 0.6, 2.4)], [Vector3(3.15, 0.0, 3.6), Vector3(0, 0.6, 2.8)], [Vector3(-3.15, 0.0, 3.8), Vector3(0, 0.6, 3.0)],
]
const DOCK_POST: Array[Vector3] = [Vector3(-5.3, 0.0, 4.75), Vector3(-5.2, 1.0, 3.2)]
## Guards who do not have the tower walk these.
const WATCH: Array[Vector3] = [Vector3(3.2, 0.0, 9.2), Vector3(-3.2, 0.0, 9.2), Vector3(9.4, 0.0, 7.6), Vector3(-9.6, 0.0, 8.4)]

var town: Node3D  # The settlement manager.
var clan: Node3D
var _searched: Dictionary[int, int] = {}  # Base -> rounds with nothing to plant.
var _made: Dictionary[int, int] = {}


func _init(manager: Node3D) -> void:
	town = manager
	clan = manager.clan


static func job(role: int) -> Dictionary:
	return JOBS.get(role, JOBS[Role.NONE])


static func title(role: int) -> String:
	return job(role)["title"]


## [Where to stand, what to look at], in the yard's own space. `turn` counts rounds done.
func post(base: int, role: int, slot: int, turn: int) -> Array[Vector3]:
	match role:
		Role.BOTANIST:
			var bed := next_bed(base)
			if bed < 0:
				bed = turn % clan.greenhouses.units[base].bed_count()
			var spot: Vector2 = GlassLook.BEDS[bed]
			var unit: Node3D = clan.greenhouses.units[base]
			var stand := Vector3(spot.x * 0.42, 0.0, spot.y)
			return [_yard(base, unit.global_transform * stand), _yard(base, unit.global_transform * Vector3(spot.x, 0.5, spot.y))]
		Role.MACHINIST:
			return [FOUNDRY_POST[0] - Vector3(0, 0, 2.6 * (slot % 2)), FOUNDRY_POST[1] - Vector3(0, 0, 2.6 * (slot % 2))]
		Role.MECHANIC:
			var place: Array = LIFT_POSTS[(turn / 3 + slot) % LIFT_POSTS.size()]
			return [place[0], place[1]]
		Role.QUARTERMASTER:
			return [DOCK_POST[0] + Vector3(1.1 * (slot % 2), 0, 0), DOCK_POST[1]]
		Role.GUARD:
			var watch := WATCH[(slot - 1 + turn / 6) % WATCH.size()] if slot > 0 else WATCH[0]
			return [watch, watch * 2.0 + Vector3.UP]
	var bench := Vector3(-5.6 + 1.3 * slot, 0.0, -9.75)
	return [bench, bench + Vector3(0.4, 1.0, 3.0)]


func _yard(base: int, at: Vector3) -> Vector3:
	return (clan.bases[base]["frame"] as Transform3D).affine_inverse() * clan.to_local(at)


## Why there is no work to do just now, or "".
func hindrance(base: int, role: int) -> String:
	if not clan.is_mine(base):
		return "The base is not ours"
	match role:
		Role.MECHANIC:
			if not clan.powered(base):
				return "The lift needs power"
			var craft: Node3D = clan.garage.vehicle_on_bay(base)
			if craft == null:
				return "No vehicle on the lift"
			if _full(craft):
				return "Vehicle is in top shape"
			if town.world.trading == null or town.world.trading.scrap < SERVICE_SCRAP:
				return "Out of Scrap"
		Role.QUARTERMASTER:
			if not clan.powered(base):
				return "The dock needs power"
			if surplus(base).is_empty():
				return "No surplus to sell"
		Role.MACHINIST:
			if clan.foundry.rows[base]["banked"]:
				return "The fire is banked"
			if clan.foundry.jammed(base):
				return "The tray is full"
			if (clan.foundry.rows[base]["line"] as Array).is_empty() and _next_job(base) == "" and not _can_feed(base):
				return "Out of Scrap and salvage"
	return ""


## One round of work. Says what came of it, or "" for nothing.
func work(base: int, role: int, who: Node3D) -> String:
	if role in [Role.NONE, Role.GUARD] or hindrance(base, role) != "":
		return ""
	match role:
		Role.BOTANIST:
			return _garden(base)
		Role.MACHINIST:
			return _smith(base)
		Role.MECHANIC:
			return _service(base)
		Role.QUARTERMASTER:
			return _sell(base, who)
	return ""


# The greenhouse

## The bed that needs a hand most: ripe, then wilting, then empty with a seed at hand, then dry,
## then empty. -1 when all is well.
func next_bed(base: int) -> int:
	var unit: Node3D = clan.greenhouses.units[base]
	var sown: bool = not clan.greenhouses.satchel.varieties().is_empty()
	var best := -1
	var rank := 5
	for i: int in unit.bed_count():
		var water := float(unit.beds[i]["water"])
		var here := 5
		if unit.stage(i) == Crops.Stage.MATURE:
			here = 0
		elif unit.beds[i]["crop"] == "":
			here = 2 if sown else 4
		elif water < DRY:
			here = 1 if water < WILTING else 3
		if here < rank:
			rank = here
			best = i
	return best


func _garden(base: int) -> String:
	var house: Node3D = clan.greenhouses
	var unit: Node3D = house.units[base]
	var bed := next_bed(base)
	if bed < 0:
		return ""
	var said := ""
	if unit.stage(bed) == Crops.Stage.MATURE:
		var crop: String = unit.harvest(bed)
		var plan: Dictionary = Crops.CROPS[crop]
		var many: int = town.dice.randi_range(plan["yield"].x, plan["yield"].y)
		town.store_crop(base, crop, many)
		# A bed that is kept going feeds itself: the best of it is sown again.
		if town.dice.randf() < float(plan["keep"]):
			unit.plant(bed, crop)
		said = "+%d %s in the larder" % [many, Crops.label(crop)]
	elif unit.beds[bed]["crop"] != "":
		if unit.waterings() < 1:
			unit.pump()
			said = "Pumped the barrel full"
		elif unit.water_bed(bed):
			said = "Watered the %s" % Crops.label(unit.beds[bed]["crop"])
	else:
		var have: Array[String] = house.satchel.varieties()
		if not have.is_empty():
			var seed_id: String = house.satchel.chosen if house.satchel.chosen in have else have[0]
			if house.satchel.take_seed(seed_id) and unit.plant(bed, seed_id):
				said = "Planted %s" % Crops.label(seed_id)
		else:
			_searched[base] = int(_searched.get(base, 0)) + 1
			if _searched[base] >= FORAGE_AFTER:
				_searched[base] = 0
				unit.plant(bed, Crops.IDS[town.dice.randi_range(0, 1)])
				said = "Planted a wild cutting"
	if said != "":
		house.save()
	return said


# The foundry

func _can_feed(base: int) -> bool:
	return town.world.trading != null and town.world.trading.scrap >= SCRAP_KEPT + SCRAP_FED and clan.foundry.rows[base]["salvage"] < clan.foundry.plan(base)["hopper"]


## What to put in the line next, going by this foundry's own steel and never the player's pack.
func _next_job(base: int) -> String:
	var row: Dictionary = clan.foundry.rows[base]
	if (row["line"] as Array).size() >= clan.foundry.plan(base)["line"]:
		return ""
	var steel: int = row["tray"].count("steel")
	var wanted: Array[String] = ["steel"]
	if row["tier"] >= 2:
		wanted = ["ammo", "steel"]
		if int(_made.get(base, 0)) % 3 == 2:
			wanted.push_front("armor")
	for id in wanted:
		var what: Dictionary = clan.foundry.recipe(id)
		if row["salvage"] >= what["salvage"] and steel >= what["steel"] and (id != "steel" or steel < STEEL_WANTED or row["tier"] < 2):
			return id
	return ""


func _smith(base: int) -> String:
	var foundry: Node3D = clan.foundry
	var row: Dictionary = foundry.rows[base]
	var said := _bank_goods(base)
	if row["salvage"] < 4 and _can_feed(base) and town.world.trading.spend_scrap(SCRAP_FED):
		row["salvage"] = mini(row["salvage"] + SALVAGE_MADE, foundry.plan(base)["hopper"])
		said = "Broke %d Scrap down for the hopper" % SCRAP_FED if said == "" else said
	var id := _next_job(base)
	if id != "":
		var what: Dictionary = foundry.recipe(id)
		row["salvage"] -= what["salvage"]
		for k in int(what["steel"]):
			row["tray"].spend("steel")
		var fresh := {"id": id, "left": float(what["seconds"])}
		if id == "ammo":
			fresh["weapon"] = foundry._gun()
		(row["line"] as Array).append(fresh)
		_made[base] = int(_made.get(base, 0)) + 1
		said = "%s in line" % what["label"] if said == "" else said
	if not (row["line"] as Array).is_empty() and foundry.advance(base, BOOST) > 0:
		var goods := _bank_goods(base)
		said = goods if goods != "" else "Finished a job at the foundry"
	foundry._changed()
	return said


## Ammo and armor go from the tray to the Clan Stash.
func _bank_goods(base: int) -> String:
	var tray: Variant = clan.foundry.rows[base]["tray"]
	var said := PackedStringArray()
	for kind: Array in [["ammo", "Ammo Pack"], ["armor", "Armor Plate"]]:
		var moved := 0
		while tray.find(kind[0]) >= 0:
			# A stack of rounds is one pack, however many are in it. Plates are counted.
			var out: Dictionary = tray.take(tray.find(kind[0]), 9999)
			moved += 1 if kind[0] == "ammo" else int(out["n"])
		if moved > 0:
			clan.stash.supplies[kind[0]] = int(clan.stash.supplies.get(kind[0], 0)) + moved
			said.append("+%d %s in the Clan Stash" % [moved, kind[1]])
	if not said.is_empty():
		clan.stash.save_stash()
	return "   ".join(said)


# The garage

func _full(craft: Node3D) -> bool:
	return float(craft.fuel) >= clan.garage._fuel_cap(craft) - 0.5 and float(craft.health) >= clan.garage._health_cap(craft) - 0.5


func _service(base: int) -> String:
	var craft: Node3D = clan.garage.vehicle_on_bay(base)
	if craft == null or not craft.has_method("add_fuel") or not craft.has_method("repair_vehicle") or not town.world.trading.spend_scrap(SERVICE_SCRAP):
		return ""
	var fuel: float = craft.add_fuel(FUEL_EACH)
	var mended: float = craft.repair_vehicle(HEALTH_EACH)
	return "Serviced the lift: +%d fuel, +%d engine" % [roundi(fuel), roundi(mended)]


# The market dock

## What there is more of than the compound needs: [store, id, how many, price].
func surplus(base: int) -> Array[Array]:
	var found: Array[Array] = []
	for kind: String in Market.STASH_PAY:
		var over := int(clan.stash.supplies.get(kind, 0)) - int(KEEP[kind])
		if over > 0:
			found.append(["stash", kind, over, int(Market.STASH_PAY[kind])])
	var larder: Dictionary = town.larder(base)
	var spare: int = town.rations(base) - KEEP_RATIONS
	for crop in Crops.IDS:
		var have := int(larder["crops"].get(crop, 0))
		if crop in EDIBLE:
			have = clampi(spare, 0, have)
			spare -= have
		if have > 0:
			found.append(["larder", crop, have, int(Crops.CROPS[crop]["price"])])
	return found


func _sell(base: int, who: Node3D) -> String:
	var paid := 0
	var left := MOST_SOLD
	var sold := PackedStringArray()
	for row in surplus(base):
		var many := mini(row[2], left)
		if many < 1:
			break
		left -= many
		paid += many * int(row[3])
		if row[0] == "stash":
			clan.stash.supplies[row[1]] = int(clan.stash.supplies[row[1]]) - many
			sold.append("%d %s" % [many, row[1]])
		else:
			var crops: Dictionary = town.larder(base)["crops"]
			crops[row[1]] = int(crops[row[1]]) - many
			sold.append("%d %s" % [many, Crops.label(row[1])])
	if paid < 1 or town.world.trading == null:
		return ""
	clan.stash.save_stash()
	town.world.trading.add_cash(paid, "%s at the dock" % who.full_name)
	town.earned += paid
	return "Sold %s for $%d" % [", ".join(sold), paid]
