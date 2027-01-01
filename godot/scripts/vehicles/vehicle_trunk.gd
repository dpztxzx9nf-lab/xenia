extends RefCounted
## A box with a fixed number of slots: the trunk of a vehicle, or a player's own field pack.
##
## A slot is a dictionary with "id" and "n". Weapons also keep their kind, rarity and rounds, and
## ammo keeps the gun it is for, and a parcel when it was sent. Everything read from a save goes through load_rows(), which leaves
## out whatever does not make sense.

const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")

## The name on the screen, and how many go in one slot. Ammo goes by the gun; see stack_of().
const GRENADES := 12  # 40 mm rounds in one slot.
const GOODS := {
	"fuel_can": {"label": "Fuel Can", "stack": 1},
	"repair_kit": {"label": "Repair Kit", "stack": 1},
	"medkit": {"label": "Medkit", "stack": 2},
	"armor": {"label": "Armor Plate", "stack": 10},
	"barricade": {"label": "Wood Barricade", "stack": 2},
	"roadblock": {"label": "Metal Roadblock", "stack": 2},
	"lockpick": {"label": "Lock Pick", "stack": 10},
	"road_flare": {"label": "Road Flare", "stack": 6},
	# The gadgets, see field_gear/field_gear.gd.
	"grapple": {"label": "Grapple", "stack": 1},
	"drone": {"label": "Recon Drone", "stack": 1},
	"drone_wreck": {"label": "Broken Drone", "stack": 1},
	"handset": {"label": "Handheld Radio", "stack": 1},
	"fishing_rod": {"label": "Fishing Rod", "stack": 1},
	"parachute": {"label": "Parachute", "stack": 1},
	"siege_kit": {"label": "Siege Kit", "stack": 1},
	"noisemaker": {"label": "Noisemaker", "stack": 3},
	"salvage": {"label": "Raw Salvage", "stack": 12},
	"steel": {"label": "Refined Steel", "stack": 6},
	"ingot": {"label": "Trade Ingot", "stack": 4},
	"bundle": {"label": "Supply Bundle", "stack": 3},
	"marine_part": {"label": "Marine Parts", "stack": 4},
	"parcel": {"label": "Sealed Parcel", "stack": 1},
	"medicine": {"label": "Medicine Case", "stack": 1},
	"keepsake": {"label": "Henry's Tin", "stack": 1},
	"envelopes": {"label": "Box of Envelopes", "stack": 1},
	"book_guns": {"label": "The Gunsmith's Handbook", "stack": 1},
	"book_cars": {"label": "Roadside Repairs", "stack": 1},
	"book_locks": {"label": "A Locksmith's Notebook", "stack": 1},
	# What goes on a gun, see gun_parts.gd. There is one row for every part of the Gunsmith.
	"part_reflex": {"label": "Reflex", "stack": 3},
	"part_red_dot": {"label": "Red Dot", "stack": 3},
	"part_holo": {"label": "Holographic", "stack": 3},
	"part_holo2": {"label": "2X Tactical Holo", "stack": 3},
	"part_magnifier": {"label": "Holo + Magnifier", "stack": 3},
	"part_scope": {"label": "Tactical Scope", "stack": 3},
	"part_marksman": {"label": "Marksman Scope", "stack": 3},
	"part_micro": {"label": "Micro Dot", "stack": 3},
	"part_green_dot": {"label": "Green Dot", "stack": 3},
	"part_prism": {"label": "2.5X Prism", "stack": 3},
	"part_lpvo": {"label": "3X Low Power Scope", "stack": 3},
	"part_long_range": {"label": "8X Long Range Scope", "stack": 3},
	"part_suppressor": {"label": "Suppressor", "stack": 3},
	"part_compensator": {"label": "Compensator", "stack": 3},
	"part_short_can": {"label": "Short Suppressor", "stack": 3},
	"part_heavy_can": {"label": "Heavy Suppressor", "stack": 3},
	"part_bottle": {"label": "Bottle Silencer", "stack": 3},
	"part_brake": {"label": "Muzzle Brake", "stack": 3},
	"part_flash_cone": {"label": "Flash Cone", "stack": 3},
	"part_linear": {"label": "Blast Can", "stack": 3},
	"part_choke": {"label": "Choke Tube", "stack": 3},
	"part_breacher": {"label": "Breacher", "stack": 3},
	"part_angled": {"label": "Angled Grip", "stack": 3},
	"part_vertical": {"label": "Vertical Grip", "stack": 3},
	"part_bipod": {"label": "Folding Bipod", "stack": 3},
	"part_stubby": {"label": "Stubby Grip", "stack": 3},
	"part_handstop": {"label": "Hand Stop", "stack": 3},
	"part_skeleton_grip": {"label": "Skeleton Grip", "stack": 3},
	"part_grip_pod": {"label": "Grip Pod", "stack": 3},
	"part_laser": {"label": "Laser Module", "stack": 3},
	"part_light": {"label": "Flashlight", "stack": 3},
	"part_red_laser": {"label": "Red Laser", "stack": 3},
	"part_mini_light": {"label": "Mini Light", "stack": 3},
	"part_search_light": {"label": "Searchlight", "stack": 3},
	"part_window": {"label": "Window Mag", "stack": 3},
	"part_extended": {"label": "Extended Mag", "stack": 3},
	"part_quick": {"label": "Quick Pull Mag", "stack": 3},
	"part_short_mag": {"label": "Short Mag", "stack": 3},
	"part_coupled": {"label": "Coupled Mags", "stack": 3},
	"part_drum": {"label": "Drum Mag", "stack": 3},
	"part_tactical": {"label": "Tactical", "stack": 3},
	"part_light_stock": {"label": "Light Stock", "stack": 3},
	"part_marksman_stock": {"label": "Marksman Stock", "stack": 3},
	"part_wire_stock": {"label": "Wire Stock", "stack": 3},
	"part_end_cap": {"label": "No Stock", "stack": 3},
	"painkillers": {"label": "Painkillers", "stack": 3},
	"adrenaline": {"label": "Adrenaline Shot", "stack": 2},
	"duct_tape": {"label": "Duct Tape", "stack": 3},
	"nails": {"label": "Box of Nails", "stack": 3},
	"pipe": {"label": "Steel Pipe", "stack": 3},
	"soda_bottle": {"label": "Empty Soda Bottle", "stack": 4},
	"banknotes": {"label": "Old Banknotes", "stack": 20},
	"poncho": {"label": "Rain Poncho", "stack": 1},
	"horn_reed": {"label": "Horn Reed", "stack": 1},
	"marble": {"label": "Envelope 41", "stack": 1},
	"dog_tags": {"label": "Tom's Tags", "stack": 1},
	"vet_kit": {"label": "Vet's Bag", "stack": 1},
	"headset": {"label": "Henry's Headset", "stack": 1},
	"town_corn": {"label": "Sack of Corn", "stack": 1},
	"town_fish": {"label": "Box of Fish", "stack": 1},
	"town_water": {"label": "Can of Water", "stack": 1},
	"ammo": {"label": "Ammo", "stack": 0},
	"weapon": {"label": "Weapon", "stack": 1},
}
const AMMO_MAGS := 6  # Magazines of one gun's ammo in a slot.
## The same, and every part for a vehicle. Those are big: each takes "size" slots, and no pack holds one.
static var ITEMS: Dictionary = _all_items()

var capacity := 6
var slots: Array[Dictionary] = []
var on_a_back := false  # A pack, which has no room for anything big.
## How many more plates whoever wears this can lift. A trunk on wheels has none.
var plates_fit: Callable


func _init(room := 6) -> void:
	capacity = room


static func _all_items() -> Dictionary:
	var all := GOODS.duplicate()
	for id: String in CarParts.PARTS:
		all[CarParts.ITEM + id] = {"label": CarParts.label_of(id), "stack": 1, "size": CarParts.PARTS[id]["size"]}
	all.merge(AmmoTypes.goods())
	return all


static func size_of(slot: Dictionary) -> int:
	return int(ITEMS[slot["id"]].get("size", 1))


func used() -> int:
	return slots.reduce(func(sum: int, slot: Dictionary) -> int: return sum + size_of(slot), 0)


func count(id: String) -> int:
	var sum := 0
	for slot in slots:
		if slot["id"] == id:
			sum += int(slot["n"])
	return sum


## The first slot with one of these in it, or -1.
func find(id: String) -> int:
	for i in slots.size():
		if slots[i]["id"] == id:
			return i
	return -1


static func stack_of(slot: Dictionary) -> int:
	if slot["id"] == "ammo":
		if Weapons.spec(slot["weapon"]).has("pack"):
			return GRENADES
		return maxi(1, int(Weapons.spec(slot["weapon"])["mag"])) * AMMO_MAGS
	return ITEMS[slot["id"]]["stack"]


static func _alike(a: Dictionary, b: Dictionary) -> bool:
	return a["id"] == b["id"] and a["id"] != "weapon" and a.get("weapon", "") == b.get("weapon", "")


## How many of these would still fit.
func room_for(item: Dictionary) -> int:
	var size := size_of(item)
	if on_a_back and size > 1:
		return 0
	var stack := stack_of(item)
	@warning_ignore("integer_division")
	var room := maxi(0, capacity - used()) / size * stack
	for slot in slots:
		if _alike(slot, item):
			room += maxi(0, stack - int(slot["n"]))
	return mini(room, plates_fit.call()) if item["id"] == "armor" and plates_fit.is_valid() else room


## Puts in as many as fit, and says how many that was.
func put(item: Dictionary) -> int:
	var left := mini(int(item["n"]), room_for(item))
	var done := left
	var stack := stack_of(item)
	for slot in slots:
		if left > 0 and _alike(slot, item):
			var part := mini(left, stack - int(slot["n"]))
			if part > 0:
				slot["n"] = int(slot["n"]) + part
				left -= part
	while left > 0:
		var fresh := item.duplicate()
		fresh["n"] = mini(left, stack)
		slots.append(fresh)
		left -= int(fresh["n"])
	return done


func add(id: String, n := 1) -> int:
	return put({"id": id, "n": n})


## Takes some out of one slot. Returns what came out, or {} when there is no such slot.
func take(index: int, n := 1) -> Dictionary:
	if index < 0 or index >= slots.size() or n <= 0:
		return {}
	var out := slots[index].duplicate()
	out["n"] = mini(n, int(slots[index]["n"]))
	slots[index]["n"] = int(slots[index]["n"]) - int(out["n"])
	if int(slots[index]["n"]) <= 0:
		slots.remove_at(index)
	return out


## Uses up one of a kind, wherever it is.
func spend(id: String) -> bool:
	return not take(find(id)).is_empty()


static func label_of(slot: Dictionary) -> String:
	match slot["id"]:
		"weapon":
			return "%s [%s]" % [Weapons.spec(slot["weapon"]).get("label", slot["weapon"]), Rarity.tier_name(int(slot["rarity"]))]
		"ammo":
			return "%s Ammo  ×%d" % [Weapons.spec(slot["weapon"]).get("label", slot["weapon"]), int(slot["n"])]
	var name: String = ITEMS[slot["id"]]["label"]
	return name if int(slot["n"]) == 1 else "%s  ×%d" % [name, int(slot["n"])]


# Saving

func pack_rows() -> Array:
	return slots.duplicate(true)


func load_rows(rows: Variant) -> void:
	slots.clear()
	if rows is not Array:
		return
	for row: Variant in rows:
		var clean := checked(row)
		if not clean.is_empty() and used() + size_of(clean) <= capacity and not (on_a_back and size_of(clean) > 1):
			slots.append(clean)


## The slot with proper types, or {} when it is nothing this game knows.
static func checked(row: Variant) -> Dictionary:
	if row is not Dictionary or row.get("id") is not String or not ITEMS.has(row["id"]) or not _is_number(row.get("n")):
		return {}
	var clean := {"id": String(row["id"]), "n": int(row["n"])}
	if clean["id"] in ["weapon", "ammo"]:
		if row.get("weapon") is not String:
			return {}
		var kind := Weapons.resolve(row["weapon"])
		if kind == "" or Weapons.spec(kind).is_empty() or Weapons.is_melee(kind):
			return {}
		clean["weapon"] = kind
	if clean["id"] == "weapon":
		clean["rarity"] = Rarity.clamp_tier(int(row["rarity"]) if _is_number(row.get("rarity")) else 0)
		clean["parts"] = GunParts.in_row(clean["weapon"], row)
		for part: String in ["mag", "reserve"]:
			clean[part] = clampi(int(row[part]) if _is_number(row.get(part)) else 0, 0, 9999)
		if _is_number(row.get("dirt")):
			clean["dirt"] = clampf(row["dirt"], 0.0, 1.0)
	if clean["id"].begins_with("town_") and (row.get("since") is int or row.get("since") is float) and is_finite(row["since"]):
		clean["since"] = clampf(row["since"], 0.0, Time.get_unix_time_from_system())  # When it was sent, see settlements/parcels.gd.
	if clean["n"] < 1:
		return {}
	clean["n"] = mini(clean["n"], stack_of(clean))
	return clean


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) < 1e6
