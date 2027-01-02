extends RefCounted
## What a compound makes while nobody is looking: fuel in the generator, wood on the pile, parts
## on the bench, and the food and water the farm already keeps. Plain data, saved with the base
## and told with it. Everybody works out from `at` how things stand now.
##
## The generator burns fuel, or propane, unless desert sun or a claimed filling station is feeding
## it. When the tank is empty it stalls, and so do the turrets, the lights and the rig.

const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const Perks := preload("res://scripts/player_bases/base_perks.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")

const MOST_AT := 4102444800  # The year 2100.
const MOST_AWAY := 604800  # Seconds. A week away is as far as production looks back.
const HOLDS: Array[float] = [24.0, 36.0, 48.0, 60.0, 72.0]  # Fuel the generator tank takes, by tier.
const BURNS: Array[float] = [1.0, 1.35, 1.7, 2.05, 2.4]  # Fuel a minute while it runs.
const CAN := 8.0  # A fuel can.
const BOTTLE := 3.0  # A propane bottle.
const TANK := 16.0  # A 20 lb tank.
const WOOD_BURN := 2.0  # Wood that stands in for one fuel.
const STARTER := 12.0  # What a new generator has in it.
const PUMPS := 1.85  # Fuel a minute from claimed pumps, enough for any generator tier.
const SOLAR := 1.15  # Fuel a minute that desert sun puts back, by day.
const WOOD_HOLDS := 40.0
const WOOD_MIN := 0.55  # Wood a minute in the forest.
const PARTS_HOLDS := 30.0
const PARTS_MIN := 0.4  # Hardware a minute on the bench.
const PARTS_SCRAP := 3.0  # Scrap for one hardware.
const BENCH_SCRAP := 90.0  # Scrap the bench can hold.
const DAY_FROM := 6.5
const DAY_TO := 18.5
const LOW := 0.22  # Share of a tank or a pile from which it is running low.


static func now() -> int:
	return int(Time.get_unix_time_from_system())


static func holds(tier: int) -> float:
	return HOLDS[clampi(tier, 1, HOLDS.size()) - 1]


static func burns(tier: int) -> float:
	return BURNS[clampi(tier, 1, BURNS.size()) - 1]


## A generator that has just been built, with a little fuel in it.
static func fresh(clock := 0) -> Dictionary:
	return {"at": clock if clock > 0 else now(), "fuel": STARTER, "wood": 0.0, "parts": 0.0, "scrap": 0.0}


## Nothing told or saved is believed before it has been through here.
static func clean(raw: Variant, bays: Dictionary) -> Dictionary:
	var row := fresh()
	if raw is not Dictionary:
		return row if _has_gen(bays) else {"at": now(), "fuel": 0.0, "wood": 0.0, "parts": 0.0, "scrap": 0.0}
	row["at"] = clampi(int(_number(raw.get("at"))), 0, MOST_AT)
	row["fuel"] = snappedf(clampf(_number(raw.get("fuel")), 0.0, holds(_tier(bays, "generator"))), 0.01)
	row["wood"] = snappedf(clampf(_number(raw.get("wood")), 0.0, WOOD_HOLDS), 0.01)
	row["parts"] = snappedf(clampf(_number(raw.get("parts")), 0.0, PARTS_HOLDS), 0.01)
	row["scrap"] = snappedf(clampf(_number(raw.get("scrap")), 0.0, BENCH_SCRAP), 0.01)
	if not _has_gen(bays):
		row["fuel"] = 0.0
	return row


## How it stands at a moment. `sky` is {hour, desert, forest, station, running, gen, bench}.
static func stand(row: Dictionary, clock: int, sky: Dictionary) -> Dictionary:
	var held := clean(row, sky.get("bays", {}))
	var since := minf(maxf(clock - int(held["at"]), 0.0), float(MOST_AWAY))
	var gen := int(sky.get("gen", 0))
	var wanted: bool = sky.get("running") == true and gen > 0
	var hour := float(sky.get("hour", 12.0))
	var desert: bool = sky.get("desert") == true
	var forest: bool = sky.get("forest") == true
	var station: bool = sky.get("station") == true
	var fuel := float(held["fuel"])
	var wood := float(held["wood"])
	var parts := float(held["parts"])
	var scrap := float(held["scrap"])
	var left := since
	while left > 0.0:
		var step := minf(left, 30.0)
		var minutes := step / 60.0
		if forest:
			wood = minf(wood + WOOD_MIN * minutes, WOOD_HOLDS)
		if station:
			fuel = minf(fuel + PUMPS * minutes, holds(maxi(gen, 1)))
		if desert and _day(hour):
			fuel = minf(fuel + SOLAR * minutes, holds(maxi(gen, 1)))
		var running := wanted and (station or desert and _day(hour) or fuel > 0.05 or wood >= WOOD_BURN)
		if running:
			var need := burns(gen) * minutes
			if sky.get("fuel_spec") == true:
				need *= 1.25
			if desert and _day(hour):
				need = maxf(need - SOLAR * minutes, 0.0)
			if station:
				need = maxf(need - PUMPS * minutes, 0.0)
			if fuel >= need:
				fuel -= need
			elif wood >= need * WOOD_BURN:
				wood -= need * WOOD_BURN
				fuel = 0.0
			elif station or desert and _day(hour):
				fuel = 0.0
			else:
				fuel = 0.0
		if int(sky.get("bench", 0)) > 0 and scrap >= PARTS_SCRAP and parts < PARTS_HOLDS:
			var made := minf(PARTS_MIN * minutes * float(sky.get("bench", 1)), (PARTS_HOLDS - parts))
			made = minf(made, scrap / PARTS_SCRAP)
			parts += made
			scrap -= made * PARTS_SCRAP
		left -= step
		hour = fmod(hour + step / 120.0, 24.0)  # A game day is 48 real minutes, as the sky counts it.
	return {
		"at": clock, "fuel": snappedf(fuel, 0.01), "wood": snappedf(wood, 0.01),
		"parts": snappedf(parts, 0.01), "scrap": snappedf(scrap, 0.01),
	}


## Whether the generator can run from this tank, this wood, and the land.
static func can_run(row: Dictionary, sky: Dictionary) -> bool:
	if int(sky.get("gen", 0)) <= 0:
		return false
	if sky.get("desert") == true and _day(float(sky.get("hour", 12.0))):
		return true
	if sky.get("station") == true:
		return true
	return float(row.get("fuel", 0.0)) > 0.05 or float(row.get("wood", 0.0)) >= WOOD_BURN


static func pour(row: Dictionary, amount: float, tier: int) -> float:
	var had := float(row.get("fuel", 0.0))
	row["fuel"] = minf(had + maxf(amount, 0.0), holds(tier))
	row["at"] = now()
	return float(row["fuel"]) - had


static func take_wood(row: Dictionary) -> int:
	var n := floori(float(row.get("wood", 0.0)))
	row["wood"] = float(row.get("wood", 0.0)) - float(n)
	row["at"] = now()
	return n


static func take_parts(row: Dictionary) -> int:
	var n := floori(float(row.get("parts", 0.0)))
	row["parts"] = float(row.get("parts", 0.0)) - float(n)
	row["at"] = now()
	return n


static func feed_scrap(row: Dictionary, amount: float) -> float:
	var room := BENCH_SCRAP - float(row.get("scrap", 0.0))
	var put := clampf(amount, 0.0, room)
	row["scrap"] = float(row.get("scrap", 0.0)) + put
	row["at"] = now()
	return put


## Rates a minute, for the status panel. Negative burn is what the generator uses.
static func rates(row: Dictionary, sky: Dictionary) -> Dictionary:
	var gen := int(sky.get("gen", 0))
	var hour := float(sky.get("hour", 12.0))
	var burn := burns(gen) if sky.get("running") == true and gen > 0 else 0.0
	var solar := SOLAR if sky.get("desert") == true and _day(hour) else 0.0
	var pumps := PUMPS if sky.get("station") == true else 0.0
	var wood := WOOD_MIN if sky.get("forest") == true else 0.0
	var parts := PARTS_MIN * float(maxi(int(sky.get("bench", 0)), 0))
	if float(row.get("scrap", 0.0)) < PARTS_SCRAP:
		parts = 0.0
	return {"burn": burn, "solar": solar, "pumps": pumps, "wood": wood, "parts": parts, "fuel": solar + pumps - burn}


static func low(row: Dictionary, sky: Dictionary) -> PackedStringArray:
	var said := PackedStringArray()
	var gen := int(sky.get("gen", 0))
	if gen > 0 and float(row.get("fuel", 0.0)) < holds(gen) * LOW and not can_run(row, sky):
		said.append("Generator fuel")
	elif gen > 0 and float(row.get("fuel", 0.0)) < holds(gen) * LOW and sky.get("station") != true:
		said.append("Generator fuel")
	if sky.get("forest") == true and float(row.get("wood", 0.0)) < 2.0:
		said.append("Wood")
	if int(sky.get("bench", 0)) > 0 and float(row.get("scrap", 0.0)) < PARTS_SCRAP:
		said.append("Bench scrap")
	if float(sky.get("water", 1.0)) < 2.0:
		said.append("Water")
	if int(sky.get("ready", 0)) > 0:
		said.append("Crops ready")
	return said


static func sky_of(base: Node, hour: float) -> Dictionary:
	var perks: Dictionary = base.perks() if base.has_method("perks") else Perks.survey(base.core_at())
	var gen: int = base.tier_of("generator") if base.works("generator") else 0
	var bench: int = base.tier_of("gunsmith")
	if bench <= 0 and base.tier_of("home") > 0:
		bench = 1
	var farm_water := 0.0
	if base.has_method("water_left"):
		farm_water = float(base.water_left())
	var ready := 0
	if base.get("_farm") is Dictionary:
		var farm: Dictionary = base._farm
		var bays: Dictionary = base._bays
		for key: String in bays:
			if String(bays[key].get("kind", "")) in ["garden", "greenhouse"]:
				var stood: Dictionary = Farm.stand(farm.get(key, {}), bays[key], Farm.now(), {})
				for bed: Array in stood.get("beds", []):
					if bed[0] >= 0 and float(bed[1]) >= 1.0:
						ready += 1
	var branch := ""
	if base.has_method("branch_of"):
		branch = String(base.branch_of("generator"))
	return {
		"hour": hour, "desert": perks.get("desert") == true or branch == "solar", "forest": perks.get("forest") == true,
		"station": String(perks.get("station", "")) != "", "running": not bool(base.shut_down) and gen > 0,
		"gen": gen, "bench": bench, "bays": base._bays, "water": farm_water, "ready": ready,
		"perks": perks, "fuel_spec": branch == "fuel",
	}


static func _day(hour: float) -> bool:
	var h := fposmod(hour, 24.0)
	return h >= DAY_FROM and h < DAY_TO


static func _has_gen(bays: Dictionary) -> bool:
	return _tier(bays, "generator") > 0


static func _tier(bays: Dictionary, kind: String) -> int:
	var best := 0
	for key: Variant in bays:
		var held: Variant = bays[key]
		if held is Dictionary and String(held.get("kind", "")) == kind:
			best = maxi(best, int(held.get("tier", 0)))
	return best


static func _number(told: Variant, otherwise := 0.0) -> float:
	return float(told) if ClanPass.number(told) else otherwise
