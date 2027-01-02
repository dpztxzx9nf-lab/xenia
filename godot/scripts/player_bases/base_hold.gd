extends RefCounted
## How far a compound has come: Camp, Outpost, Compound, Stronghold, Fortress.
## Each step opens more snap slots, unlocks stations, and changes what the yard looks like.
## A new Base Core starts as a Camp. An older save with no hold is read from what already stands,
## so nobody loses a wall or a bay they paid for.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/flamethrower/propane_sites.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")

const CAMP := Tiers.CAMP
const OUTPOST := Tiers.OUTPOST
const COMPOUND := Tiers.COMPOUND
const STRONGHOLD := Tiers.STRONGHOLD
const FORTRESS := Tiers.FORTRESS
const MOST := Tiers.LAST

const NAMES: Array[String] = ["", "Camp", "Outpost", "Compound", "Stronghold", "Fortress"]
const BLURB: Array[String] = [
	"",
	"A tent, a campfire and a stash crate. Four pads to snap a first bay onto.",
	"Scrap walls, a generator and a workbench. The ring around the core is open.",
	"Concrete walls, a locking gate, turrets and a garage. The corner lots open.",
	"Watchtowers, an ammo bench, a radio mast and a greenhouse. Plots in the yard open.",
	"Reinforced walls, an underground vault and the full defense grid.",
]

## Stations that may stand, by the hold they first open at. Walls follow the hold as well.
const OPENS := {
	"gunsmith": CAMP, "garden": CAMP, "water": CAMP, "vault": CAMP,
	"generator": OUTPOST, "walls": OUTPOST, "home": OUTPOST,
	"turret": COMPOUND, "garage": COMPOUND, "bunkhouse": COMPOUND,
	"tower": STRONGHOLD, "armory": STRONGHOLD, "greenhouse": STRONGHOLD,
}

## Highest wall the hold will carry. Players may still raise walls up to that.
## Values come from the compound rank table.

## Where the camp kit stands, from the core.
const TENT := Vector3(-3.4, 0.0, 3.2)
const FIRE := Vector3(2.6, 0.0, 2.8)
const CRATE := Vector3(3.1, 0.0, -2.4)
const RADIO := Vector3(-2.8, 0.0, -3.6)
const HATCH := Vector3(0.0, 0.0, 4.6)
const DOCK := Vector3(0.0, 0.0, 16.4)
const PUMP := Vector3(12.6, 0.0, 8.2)
const SIGN := Vector3(-4.4, 0.0, 11.2)
const TROPHY := Vector3(4.6, 0.0, -4.8)
const BENCH := Vector3(-5.2, 0.0, 0.6)

## Camp stash, before a vault is built.
const CRATE_HARDWARE := 80
const CRATE_SCRAP := 400

## Generator tanks.
const FUEL_MOST := 100.0
const PROPANE_MOST := 8
const FUEL_CAN := 28.0  # One jerry can.
const BOTTLE := 1  # One spare flamethrower bottle.
const TANK := 4  # One twenty pound tank.
const BURN := 0.55  # Fuel a minute while the rig runs.
const SUN := 0.22  # Fuel a minute the desert sun puts back on a solar array.
const PUMP_FILL := 4.0  # Fuel a minute from a claimed filling station.
const WATER_NEAR := 42.0
const GAS_NEAR := 48.0
const DESERT := 0.38

## Specializations, chosen when a bay goes from tier 3 to 4.
const BRANCHES := {
	"gunsmith": {"press": "Ammo Press", "lab": "Attachment Lab"},
	"garage": {"shop": "Vehicle Shop", "depot": "Fuel Depot"},
	"generator": {"solar": "Solar Array", "fuel": "Fuel Generator"},
	"vault": {"safe": "Vault", "trade": "Trade Post"},
}
const BRANCH_BLURB := {
	"press": "Presses scrap into magazines at the gunsmith, cheaper than the ammo bench.",
	"lab": "Restores a gun with less hardware.",
	"shop": "Repairs and refuels a vehicle faster on the pad.",
	"depot": "Holds spare fuel for the garage and the generator.",
	"solar": "The desert sun feeds it. Quiet, and it still needs a little fuel after dark.",
	"fuel": "Burns fuel cans and propane. Loud, and it earns more while it runs.",
	"safe": "The biggest store, sunk under the yard at a Fortress.",
	"trade": "A counter that turns scrap into hardware. Clan mates can use the shelf.",
}

const TRAPS: Array[String] = ["spikes", "wire", "mine"]
const LIGHTS: Array[String] = ["lamp", "flood"]
const WALL_SHAPES: Array[String] = ["straight", "saw", "gatehouse"]
const PAINTS: Array[String] = ["canvas", "olive", "rust", "slate", "sand"]
const FURNITURE: Array[String] = ["bench", "table", "cot", "crate"]
const TROPHIES: Array[String] = ["infected", "pelt", "find"]

const WATER_STEP := 6.0
const DEPOT_MOST := 80.0
const TRADE_SCRAP := 20
const PRESS_SCRAP := 8
const PRESS_MAGS := 3
const LAB_SCALE := 0.7
const SHOP_SCALE := 1.3
const FUEL_PAY := 1.25


static func name_of(hold: int) -> String:
	return Tiers.name_of(hold)


static func clamp_hold(told: Variant) -> int:
	return Tiers.from_save(told, CAMP)


## What an older save already paid for, so the hold is never below the yard they have.
static func infer(data: Dictionary) -> int:
	if data.has("hold"):
		return clamp_hold(data["hold"])
	if data.has("rank"):
		return Tiers.from_save(data["rank"])
	var bays: Dictionary = data["bays"] if data.get("bays") is Dictionary else {}
	var walls := int(data.get("walls", 0))
	var hold := Tiers.inferred(bays, walls)
	var kinds := {}
	for row: Variant in bays.values():
		if row is Dictionary:
			kinds[String(row.get("kind", ""))] = true
	if kinds.has("generator") or kinds.has("home"):
		hold = maxi(hold, OUTPOST)
	if kinds.has("turret") or kinds.has("garage") or kinds.has("bunkhouse"):
		hold = maxi(hold, COMPOUND)
	if kinds.has("tower") or kinds.has("armory") or kinds.has("greenhouse"):
		hold = maxi(hold, STRONGHOLD)
	return hold


static func bay_open(hold: int, bay: int) -> bool:
	return Tiers.bay_open(hold, bay)


static func opens_at(kind: String) -> int:
	return int(OPENS.get(kind, CAMP))


static func allows(kind: String, hold: int) -> bool:
	if kind == "walls":
		return hold >= OUTPOST
	if Catalog.WORKS.has(kind):
		return hold >= COMPOUND
	return hold >= opens_at(kind)


static func wall_look(hold: int) -> int:
	return Tiers.walls_of(hold)


static func wall_cap(hold: int) -> int:
	if hold <= CAMP:
		return 0
	if hold == OUTPOST:
		return Tiers.walls_of(OUTPOST)
	return Catalog.max_tier("walls")


static func next_cost(hold: int) -> Vector2i:
	var nxt := Tiers.next_rank(hold)
	if nxt == 0:
		return Vector2i.ZERO
	return Vector2i(Tiers.cost_hardware(nxt), Tiers.cost_scrap(nxt))


static func has_branch(kind: String) -> bool:
	return BRANCHES.has(kind)


static func clean_spec(kind: String, spec: Variant) -> String:
	if spec is String and BRANCHES.has(kind) and (BRANCHES[kind] as Dictionary).has(spec):
		return spec
	return ""


static func land(at: Vector3) -> Dictionary:
	var field := Places.field()
	var weights: Vector4 = field.biome_weights(at.x, at.z)
	var water := _near_water(at)
	var desert := weights.z >= DESERT
	var gas := _near_gas(at)
	return {"water": water, "desert": desert, "gas": gas, "coast": weights.w}


static func perk_words(at: Vector3) -> String:
	var here := land(at)
	var bits := PackedStringArray()
	if here["water"]:
		bits.append("Water nearby: a fishing dock")
	if here["desert"]:
		bits.append("Desert: solar pays better")
	if here["gas"] != "":
		bits.append("Filling station: the pumps feed the base")
	return "  ·  ".join(bits) if not bits.is_empty() else "Open country. Bring what the base burns."


static func _near_water(at: Vector3) -> bool:
	if at.y < Catalog.SEA_CLEAR + 2.4:
		return true
	for step in 8:
		var yaw := TAU * step / 8.0
		for dist: float in [12.0, 24.0, WATER_NEAR]:
			var x := at.x + cos(yaw) * dist
			var z := at.z + sin(yaw) * dist
			if Places.height_at(x, z) < Catalog.SEA_CLEAR:
				return true
	return Places.field().biome_weights(at.x, at.z).w >= 0.45


static func _near_gas(at: Vector3) -> String:
	for pad: StringName in Sites.STATIONS:
		var poi: Dictionary = Places.field().poi(pad)
		if poi.is_empty():
			continue
		var spot := Vector2(float(poi.get("x", 0.0)), float(poi.get("z", 0.0)))
		if Vector2(at.x, at.z).distance_to(spot) <= GAS_NEAR:
			return String(pad)
	# The highway filling station of the rural map, which is not a named pad of its own.
	var road := Places.flat([&"main_street", -20.0, 43.0])
	if Vector2(at.x, at.z).distance_to(road) <= GAS_NEAR:
		return "gas_station"
	return ""


static func clean_traps(raw: Variant) -> Dictionary:
	var found := {}
	if raw is Dictionary:
		for key: Variant in raw:
			if Catalog.is_part(key) and String(key).begins_with("w") and raw[key] is String and raw[key] in TRAPS:
				found[key] = raw[key]
	return found


static func clean_lights(raw: Variant) -> Dictionary:
	var found := {}
	if raw is Dictionary:
		for key: Variant in raw:
			if Catalog.is_part(key) and String(key).begins_with("w") and raw[key] is String and raw[key] in LIGHTS:
				found[key] = raw[key]
	return found


static func clean_shape(told: Variant) -> String:
	return told if told is String and told in WALL_SHAPES else "straight"


static func clean_paint(told: Variant) -> String:
	return told if told is String and told in PAINTS else "canvas"


static func clean_sign(told: Variant) -> String:
	if told is not String:
		return ""
	var words := (told as String).strip_edges()
	return words.substr(0, 18)


static func clean_furniture(raw: Variant) -> Array:
	var found: Array = []
	if raw is Array:
		for each: Variant in raw:
			if each is String and each in FURNITURE and found.size() < 6:
				found.append(each)
	return found


static func clean_trophies(raw: Variant) -> Array:
	var found: Array = []
	if raw is Array:
		for row: Variant in raw:
			if row is Array and (row as Array).size() >= 2 and row[0] is String and row[0] in TROPHIES and row[1] is String:
				var name := (row[1] as String).strip_edges().substr(0, 22)
				if name != "":
					found.append([row[0], name])
			if found.size() >= 8:
				break
	return found
