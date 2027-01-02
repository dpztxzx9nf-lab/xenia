extends RefCounted
## What grows at a base, and its water. It is plain data that is saved with the base and told to the
## others with it: "12" -> {"at": when this was so, "beds": [[crop, grown, wet], ...]} for a garden
## or a greenhouse, and {"at", "water", "food"} for the barrels and the dog bowls beside them. Beds
## also have "nip", how much the frost has taken of each, and "cover", when a cloth went over them.
##
## A crop grows for as long as its soil is wet and the air suits it, whether anybody is there or not.
## It waits out what is too cold or too hot. Frost takes up to half of what a tender one gives, in
## the open and with no cloth over it. The season does all of that: `sky` says where the base is,
## as {"land", "tall", "warm"}, see Climate.day_mean(). Without it the weather is always right.
## Everybody works out from `at` how things stand now, so nothing has to be told while it grows.
## The game of the base's owner decides about all that is done to it: see act().

const Food := preload("res://scripts/survival/food_catalog.gd")

## In the order saves name them by. Add at the end.
const CROPS: Array[String] = ["potato", "corn", "tomato", "fresh_berries", "greenhouse_greens"]
const NAMES := {"potato": "Potatoes", "corn": "Corn", "tomato": "Tomatoes", "fresh_berries": "Berries", "greenhouse_greens": "Greens"}
## Minutes that each needs in an open bed, and how many it gives.
const GROWS := {"potato": 18.0, "corn": 24.0, "tomato": 20.0, "fresh_berries": 20.0, "greenhouse_greens": 12.0}
const GIVES := {"potato": 4, "corn": 4, "tomato": 4, "fresh_berries": 5, "greenhouse_greens": 5}
## Degrees Celsius, as the mean of a day: it stops growing at the first, does best from the second to
## the third, and stops again at the fourth.
const LIKES := {
	"greenhouse_greens": [0.0, 6.0, 19.0, 29.0],
	"potato": [3.0, 10.0, 24.0, 32.0],
	"fresh_berries": [3.0, 11.0, 25.0, 33.0],
	"corn": [8.0, 17.0, 33.0, 40.0],
	"tomato": [9.0, 17.0, 30.0, 37.0],
}
const BEST := 1.25  # As many times as fast as the minutes above.
const HARDY: Array[String] = ["greenhouse_greens"]  # Frost does nothing to these,
const IN_GROUND: Array[String] = ["potato"]  # nor to these once they are ripe, down in the soil.
const FROST := -1.0
const FROST_FULL := -4.0
const NIPS := 1200.0  # Seconds of hard frost that take all it can take.
const NIP_TAKES := 0.5
const CLOTH := 6.0  # Degrees that a cloth over the beds keeps out, of cold and of sun.
const CLOTH_COLD := 12.0  # It is spread under the first and over the second.
const CLOTH_HOT := 28.0
const CLOTH_SCRAP := 8
const CLOTH_LASTS := 17280.0 * 2.0  # Two seasons, then the wind has it.
const GLASS := 8.0  # What a greenhouse adds without any heat. It is opened before it gets hot in there.
const GLASS_TO := 24.0
const HEATED := 18.0  # With the generator of the base running.
const DRY_FROM := 22.0  # Over this the soil dries faster,
const DRY_FULL := 36.0
const DRIES := 2.2  # up to so many times.
const YEAR := 17280.0 * 4.0
const LOOKS_AHEAD := 2400.0  # Seconds for which frost is foretold.

const KINDS: Array[String] = ["garden", "greenhouse", "water"]
const BEDS: Array[int] = [2, 4, 4, 4, 4]
const WET := {"garden": 20.0, "greenhouse": 45.0}  # Minutes that one watering lasts.
const PACE := {"garden": 1.0, "greenhouse": 1.6}


static func pace_of(kind: String, tier: int) -> float:
	var pace := float(PACE.get(kind, 1.0))
	if tier >= 4:
		pace *= 1.12
	if tier >= 5:
		pace *= 1.12
	return pace
const HOLDS: Array[float] = [12.0, 24.0, 40.0, 56.0, 72.0]  # Drinks in the barrels.
const PUMPS := 150.0  # Seconds in which the pump of the last tier fills them.
const RAIN_FILLS := 240.0  # And a good rain.
const WEATHER_FILLS := 10800.0  # And whatever weather there was while nobody looked.
const BOWL := 200.0  # What the food bowl holds, as dogs count it.
const MOST_AT := 4102444800  # The year 2100.
const HALF := 1.4  # Of the ground a plot has, each way.


static func now() -> int:
	return int(Time.get_unix_time_from_system())


static func beds_of(kind: String, tier: int) -> int:
	return BEDS[clampi(tier, 1, BEDS.size()) - 1] if kind in ["garden", "greenhouse"] else 0


static func holds(tier: int) -> float:
	return HOLDS[clampi(tier, 1, HOLDS.size()) - 1]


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
			if held.get("nip") is Array:  # A base from before the seasons has none, see stand().
				row["nip"] = _nips(held["nip"], beds.size())
				row["cover"] = clampi(int(_number(held.get("cover"))), 0, MOST_AT)
		found[key] = row
	return found


static func _nips(told: Array, many: int) -> Array:
	var made: Array = []
	for i in many:
		made.append(snappedf(clampf(_number(told[i]) if i < told.size() else 0.0, 0.0, 1.0), 0.001))
	return made


static func _number(told: Variant, otherwise := 0.0) -> float:
	return float(told) if ClanPass.number(told) else otherwise


## How one of them stands at a moment, as a row of its own. `held` is {kind, tier}.
static func stand(row: Dictionary, held: Dictionary, clock: int, sky := {}) -> Dictionary:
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
		beds.append(told[i].duplicate() if i < told.size() else [-1, 0.0, 0.0])
	var cover := int(row.get("cover", 0))
	var nip := _nips(row.get("nip", []), beds.size())
	# What was planted before there were seasons had good weather until now.
	var fair: bool = sky.is_empty() or row.has("beds") and not row.has("nip")
	var left := since
	while left > 0.0 and not _settled(beds, nip, fair):
		if left > YEAR and beds.all(func(bed: Array) -> bool: return bed[2] <= 0.0):
			left = YEAR  # Dry soil, so only the frost counts, and that is the same every year.
		var step := left if fair else minf(left, Climate.steady_for(-left))
		if not fair and covers(cover, clock - left):
			step = minf(step, maxf(cover + CLOTH_LASTS - (clock - left), 1.0))
		var air := NAN if fair else air_over(kind, Climate.day_mean(sky["land"], sky["tall"], -left), covers(cover, clock - left), sky["warm"])
		var dries := drying(air)
		for i in beds.size():
			var bed: Array = beds[i]
			if bed[0] >= 0:
				if bed[1] < 1.0:
					bed[1] = minf(bed[1] + minf(step, bed[2] / dries) * suits(bed[0], air) / seconds_of(kind, bed[0], tier), 1.0)
				if tender(bed):
					nip[i] = minf(nip[i] + step * _bites(air) / NIPS, 1.0)
			bed[2] = maxf(bed[2] - step * dries, 0.0)
		left -= step
	return {"at": clock, "beds": beds, "nip": nip, "cover": cover if covers(cover, clock) else 0}


## Nothing about it can change any more, however long it goes on.
static func _settled(beds: Array, nip: Array, fair: bool) -> bool:
	for i in beds.size():
		if beds[i][2] > 0.0 or not fair and nip[i] < 1.0 and beds[i][0] >= 0 and tender(beds[i]):
			return false
	return true


# The season

static func covers(cover: int, clock: float) -> bool:
	return cover > 0 and clock >= cover - 5.0 and clock < cover + CLOTH_LASTS


## How warm it is over the beds when the day outside is `air` in the mean.
static func air_over(kind: String, air: float, covered: bool, warm: bool) -> float:
	if kind == "greenhouse":
		var under := maxf(air, minf(air + GLASS, GLASS_TO))
		return maxf(under, HEATED) if warm else under
	if covered and air < CLOTH_COLD:
		return minf(air + CLOTH, CLOTH_COLD)
	if covered and air > CLOTH_HOT:
		return maxf(air - CLOTH, CLOTH_HOT)
	return air


## The same for a bay of a base, so many seconds from now. NAN without a sky.
static func air_in(kind: String, row: Dictionary, sky: Dictionary, ahead := 0.0, cloth := false) -> float:
	if sky.is_empty():
		return NAN
	return air_over(kind, Climate.day_mean(sky["land"], sky["tall"], ahead), cloth or covers(int(row.get("cover", 0)), int(row["at"]) + ahead), sky["warm"])


## How many times as fast as usual something grows in such air. 0 is not at all.
static func suits(crop: int, air: float) -> float:
	if is_nan(air):
		return 1.0
	var likes: Array = LIKES[CROPS[crop]]
	return BEST * clampf(minf(inverse_lerp(likes[0], likes[1], air), inverse_lerp(likes[3], likes[2], air)), 0.0, 1.0)


static func drying(air: float) -> float:
	return 1.0 if is_nan(air) else lerpf(1.0, DRIES, clampf(inverse_lerp(DRY_FROM, DRY_FULL, air), 0.0, 1.0))


static func _bites(air: float) -> float:
	return 0.0 if is_nan(air) else clampf(inverse_lerp(FROST, FROST_FULL, air), 0.0, 1.0)


## Whether frost can hurt what is in this bed.
static func tender(bed: Array) -> bool:
	return bed[0] >= 0 and CROPS[bed[0]] not in HARDY and not (bed[1] >= 1.0 and CROPS[bed[0]] in IN_GROUND)


## How many come out of a bed.
static func gives(bed: Array, nip: float) -> int:
	return maxi(1, roundi(int(GIVES[CROPS[bed[0]]]) * (1.0 - NIP_TAKES * nip)))


## Seconds until frost gets at the beds of a bay as they stand, 0 if it does now, and INF if none is near.
static func frost_in(kind: String, row: Dictionary, sky: Dictionary) -> float:
	var ahead := 0.0
	while not sky.is_empty() and ahead <= LOOKS_AHEAD:
		if air_in(kind, row, sky, ahead) < FROST:
			return ahead
		ahead += 120.0
	return INF


## Whether a cloth over a garden would do any good now: against frost that is near, or because
## something in it would grow a good deal better.
static func wants_cloth(row: Dictionary, sky: Dictionary) -> bool:
	if sky.is_empty() or covers(int(row.get("cover", 0)), int(row["at"])):
		return false
	var air := air_in("garden", row, sky)
	var under := air_in("garden", row, sky, 0.0, true)
	var frost := frost_in("garden", row, sky) < INF
	for bed: Array in row["beds"]:
		if bed[0] >= 0 and (frost and tender(bed) or bed[1] < 1.0 and suits(bed[0], under) > suits(bed[0], air) + 0.2):
			return true
	return false


## Seconds from seed to harvest in wet soil.
static func seconds_of(kind: String, crop: int, tier := 1) -> float:
	return float(GROWS[CROPS[crop]]) * 60.0 / pace_of(kind, tier)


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
static func act(farm: Dictionary, bays: Dictionary, deed: Dictionary, clock: int, sky := {}) -> Dictionary:
	var no := {"ok": false, "why": "", "got": 0, "crop": -1}
	var key := str(int(_number(deed.get("bay"), -1.0)))
	var held: Dictionary = bays.get(key, {})
	if held.is_empty() or held["kind"] not in KINDS:
		return no
	var row := stand(farm.get(key, {}), held, clock, sky)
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
	if deed.get("do") == "cover":
		if held["kind"] != "garden" or covers(row["cover"], clock):
			return no.merged({"why": "It is covered already"}, true)
		row["cover"] = clock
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
			row["nip"][i] = 0.0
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
			done["got"] = gives(bed, row["nip"][i])
			done["crop"] = bed[0]
			bed[0] = -1
			bed[1] = 0.0
			row["nip"][i] = 0.0
		_:
			return no
	farm[key] = row
	return done


## The last tier waters itself for as long as the barrels hold.
static func drip(farm: Dictionary, bays: Dictionary, clock: int, sky := {}) -> bool:
	var did := false
	for key: String in bays:
		var held: Dictionary = bays[key]
		if held["kind"] not in ["garden", "greenhouse"] or int(held["tier"]) < 3:
			continue
		var row := stand(farm.get(key, {}), held, clock, sky)
		var air := air_in(held["kind"], row, sky)
		for bed: Array in row["beds"]:
			if bed[0] >= 0 and bed[1] < 1.0 and bed[2] < 60.0 and suits(bed[0], air) > 0.0 and _spend(farm, bays, 1.0, clock):
				bed[2] = float(WET[held["kind"]]) * 60.0
				farm[key] = row
				did = true
	return did


## 0 for bare soil, then a sprout, half grown, and ripe.
static func stage(bed: Array) -> int:
	return 0 if bed[0] < 0 else 3 if bed[1] >= 1.0 else 2 if bed[1] >= 0.45 else 1


## How much of the frost one sees: 0, 1 or 2.
static func nipped(nip: float) -> int:
	return 2 if nip >= 0.6 else 1 if nip >= 0.08 else 0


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
