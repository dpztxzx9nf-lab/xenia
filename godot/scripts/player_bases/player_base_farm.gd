extends RefCounted
## What grows at a base, and its water. It is plain data that is saved with the base and told to the
## others with it: "12" -> {"at": when this was so, "beds": [[crop, grown, wet], ...]} for a garden
## or a greenhouse, and {"at", "water", "food"} for the barrels and the dog bowls beside them.
##
## A crop grows for as long as its soil is wet, whether anybody is there or not, and never spoils.
## Everybody works out from `at` how things stand now, so nothing has to be told while it grows.
## The game of the base's owner decides about all that is done to it: see act().

const Food := preload("res://scripts/survival/food_catalog.gd")

## In the order saves name them by. Add at the end.
const CROPS: Array[String] = ["potato", "corn", "tomato", "fresh_berries", "greenhouse_greens"]
const NAMES := {"potato": "Potatoes", "corn": "Corn", "tomato": "Tomatoes", "fresh_berries": "Berries", "greenhouse_greens": "Greens"}
## Minutes that each needs in an open bed, and how many it gives.
const GROWS := {"potato": 18.0, "corn": 24.0, "tomato": 20.0, "fresh_berries": 20.0, "greenhouse_greens": 12.0}
const GIVES := {"potato": 4, "corn": 4, "tomato": 4, "fresh_berries": 5, "greenhouse_greens": 5}
const KINDS: Array[String] = ["garden", "greenhouse", "water"]
const BEDS: Array[int] = [2, 4, 4]
const WET := {"garden": 20.0, "greenhouse": 45.0}  # Minutes that one watering lasts.
const PACE := {"garden": 1.0, "greenhouse": 1.6}
const HOLDS: Array[float] = [12.0, 24.0, 40.0]  # Drinks in the barrels.
const PUMPS := 150.0  # Seconds in which the pump of the last tier fills them.
const RAIN_FILLS := 240.0  # And a good rain.
const WEATHER_FILLS := 10800.0  # And whatever weather there was while nobody looked.
const BOWL := 200.0  # What the food bowl holds, as dogs count it.
const MOST_AT := 4102444800  # The year 2100.
const HALF := 1.4  # Of the ground a plot has, each way.


static func now() -> int:
	return int(Time.get_unix_time_from_system())


static func beds_of(kind: String, tier: int) -> int:
	return BEDS[clampi(tier, 1, 3) - 1] if kind in ["garden", "greenhouse"] else 0


static func holds(tier: int) -> float:
	return HOLDS[clampi(tier, 1, 3) - 1]


## Nothing told or saved is believed before it has been through here.
static func clean(raw: Variant, bays: Dictionary) -> Dictionary:
	var found := {}
	if raw is not Dictionary:
		return found
	for key: String in bays:
		var kind := String(bays[key]["kind"])
		var held: Variant = raw.get(key)
		if kind not in KINDS or held is not Dictionary:
			continue
		var tier := int(bays[key]["tier"])
		var row := {"at": clampi(int(_number(held.get("at"))), 0, MOST_AT)}
		if kind == "water":
			row["water"] = snappedf(clampf(_number(held.get("water")), 0.0, holds(tier)), 0.01)
			row["food"] = snappedf(clampf(_number(held.get("food")), 0.0, BOWL), 0.1)
		else:
			var beds: Array = []
			var told: Array = held["beds"] if held.get("beds") is Array else []
			for i in beds_of(kind, tier):
				var bed: Variant = told[i] if i < told.size() else null
				if bed is not Array or (bed as Array).size() != 3:
					beds.append([-1, 0.0, 0.0])
					continue
				beds.append([clampi(int(_number(bed[0], -1.0)), -1, CROPS.size() - 1), snappedf(clampf(_number(bed[1]), 0.0, 1.0), 0.0001), snappedf(clampf(_number(bed[2]), 0.0, float(WET[kind]) * 60.0), 0.1)])
			row["beds"] = beds
		found[key] = row
	return found


static func _number(told: Variant, otherwise := 0.0) -> float:
	return float(told) if ClanPass.number(told) else otherwise


## How one of them stands at a moment, as a row of its own. `held` is {kind, tier}.
static func stand(row: Dictionary, held: Dictionary, clock: int) -> Dictionary:
	var kind := String(held["kind"])
	var tier := int(held["tier"])
	var since := maxf(clock - int(row.get("at", clock)), 0.0)
	if kind == "water":
		var water := float(row.get("water", 0.0))
		if tier > 2:
			water = minf(water + since * holds(tier) / PUMPS, holds(tier))
		return {"at": clock, "water": water, "food": float(row.get("food", 0.0))}
	var beds: Array = []
	var told: Array = row.get("beds", [])
	for i in beds_of(kind, tier):
		var bed: Array = told[i].duplicate() if i < told.size() else [-1, 0.0, 0.0]
		if bed[0] >= 0:
			bed[1] = minf(bed[1] + minf(since, bed[2]) / seconds_of(kind, bed[0]), 1.0)
		bed[2] = maxf(bed[2] - since, 0.0)
		beds.append(bed)
	return {"at": clock, "beds": beds}


## Seconds from seed to harvest in wet soil.
static func seconds_of(kind: String, crop: int) -> float:
	return float(GROWS[CROPS[crop]]) * 60.0 / float(PACE[kind])


## Rain on all of it for so many seconds.
static func rain(row: Dictionary, held: Dictionary, seconds: float) -> void:
	if held["kind"] == "garden":
		for bed: Array in row["beds"]:
			bed[2] = float(WET["garden"]) * 60.0
	elif held["kind"] == "water":
		row["water"] = minf(row["water"] + seconds * holds(int(held["tier"])) / RAIN_FILLS, holds(int(held["tier"])))


## All the drinks there are in a base.
static func water_in(farm: Dictionary, bays: Dictionary, clock: int) -> float:
	var sum := 0.0
	for key: String in bays:
		if bays[key]["kind"] == "water":
			sum += float(stand(farm.get(key, {}), bays[key], clock)["water"])
	return sum


static func _spend(farm: Dictionary, bays: Dictionary, drinks: float, clock: int) -> bool:
	for key: String in bays:
		if bays[key]["kind"] == "water":
			var row := stand(farm.get(key, {}), bays[key], clock)
			if row["water"] >= drinks:
				row["water"] -= drinks
				farm[key] = row
				return true
	return false


## Somebody does something here. `deed` has been told by whoever did it, so all of it is checked.
## `farm` is changed if it works. Answers {"ok", "why", "got", "crop"}.
static func act(farm: Dictionary, bays: Dictionary, deed: Dictionary, clock: int) -> Dictionary:
	var no := {"ok": false, "why": "", "got": 0, "crop": -1}
	var key := str(int(_number(deed.get("bay"), -1.0)))
	var held: Dictionary = bays.get(key, {})
	if held.is_empty() or held["kind"] not in KINDS:
		return no
	var row := stand(farm.get(key, {}), held, clock)
	var done := {"ok": true, "why": "", "got": 0, "crop": -1}
	if held["kind"] == "water":
		match deed.get("do"):
			"draw":
				done["got"] = clampi(int(_number(deed.get("n"))), 0, floori(row["water"] + 0.001))
				if done["got"] == 0:
					return no.merged({"why": "The barrels are empty"}, true)
				row["water"] = maxf(row["water"] - done["got"], 0.0)
			"feed":
				if row["food"] >= BOWL - 1.0:
					return no.merged({"why": "The bowl is full"}, true)
				row["food"] = minf(row["food"] + clampf(_number(deed.get("n")), 0.0, 100.0), BOWL)
			_:
				return no
		farm[key] = row
		return done
	var i := int(_number(deed.get("bed"), -1.0))
	if i < 0 or i >= (row["beds"] as Array).size():
		return no
	var bed: Array = row["beds"][i]
	var soaked := float(WET[held["kind"]]) * 60.0
	match deed.get("do"):
		"plant":
			var crop := int(_number(deed.get("crop"), -1.0))
			if bed[0] >= 0 or crop < 0 or crop >= CROPS.size():
				return no.merged({"why": "Something grows here already"}, true)
			bed[0] = crop
			bed[1] = 0.0
			if bed[2] < soaked * 0.5 and _spend(farm, bays, 1.0, clock):
				bed[2] = soaked
		"water":
			if bed[2] >= soaked * 0.5:
				return no.merged({"why": "The soil is still wet"}, true)
			if deed.get("own") != true and not _spend(farm, bays, 1.0, clock):
				return no.merged({"why": "The barrels are empty"}, true)
			bed[2] = soaked
		"pick":
			if bed[0] < 0 or bed[1] < 1.0:
				return no.merged({"why": "Somebody was quicker" if bed[0] < 0 else "It is not ripe yet"}, true)
			done["got"] = int(GIVES[CROPS[bed[0]]])
			done["crop"] = bed[0]
			bed[0] = -1
			bed[1] = 0.0
		_:
			return no
	farm[key] = row
	return done


## The last tier waters itself for as long as the barrels hold.
static func drip(farm: Dictionary, bays: Dictionary, clock: int) -> bool:
	var did := false
	for key: String in bays:
		var held: Dictionary = bays[key]
		if held["kind"] not in ["garden", "greenhouse"] or int(held["tier"]) < 3:
			continue
		var row := stand(farm.get(key, {}), held, clock)
		for bed: Array in row["beds"]:
			if bed[0] >= 0 and bed[1] < 1.0 and bed[2] < 60.0 and _spend(farm, bays, 1.0, clock):
				bed[2] = float(WET[held["kind"]]) * 60.0
				farm[key] = row
				did = true
	return did


## 0 for bare soil, then a sprout, half grown, and ripe.
static func stage(bed: Array) -> int:
	return 0 if bed[0] < 0 else 3 if bed[1] >= 1.0 else 2 if bed[1] >= 0.45 else 1


## The middle of a bed on its plot, and its size.
static func bed_box(kind: String, i: int) -> AABB:
	var size := Vector3(1.16, 0.36, 1.16) if kind == "garden" else Vector3(0.8, 0.5, 1.12)
	var mid := Vector3((-1.0 if i % 2 == 0 else 1.0) * (0.72 if kind == "garden" else 0.86), 0.0, (1.0 if i < 2 else -1.0) * (0.72 if kind == "garden" else 0.62))
	return AABB(mid - Vector3(size.x, 0.0, size.z) * 0.5, size)


## What can be used, as what it is -> the box to aim at.
static func uses(kind: String, tier: int) -> Dictionary:
	if kind == "water":
		var there := {"barrel": AABB(Vector3(-1.2, 0.0, -1.2), Vector3(2.4, 1.25, 1.1)), "bowl": AABB(Vector3(0.1, 0.0, 0.62), Vector3(0.9, 0.3, 0.5))}
		if tier > 2:
			there["pump"] = AABB(Vector3(-1.25, 0.0, -0.05), Vector3(0.46, 1.3, 0.85))
		return there
	var found := {}
	for i in beds_of(kind, tier):
		var box := bed_box(kind, i)
		box.size.y += 0.35  # And what grows on it.
		found[str(i)] = box
	return found
