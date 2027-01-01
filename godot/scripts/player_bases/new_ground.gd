extends RefCounted
## Bases stood in the world before some of its places did. A base that is saved where a place or a
## road has come since is moved, whole, to the nearest open ground the next time it is loaded, and
## one that is only near it is set on the ground as it lies now. Nobody ever loads in under a
## building.
##
## Whoever adds a place or a road to the map makes NOW one more and adds it here with that number.
## Bases are saved with the number too, so each is only held against what came after it: what a
## player builds beside a place that already stands there stays where they put it. Only what the WorldField knows is asked,
## so the answer is there before anything of the world stands.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Stations := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")

const NOW := 11

## What came since bases can be saved, and as which number: how far each place is built up from its
## middle, and the roads.
const PLACES: Dictionary[StringName, float] = {&"kelp_bay_city": 178.0, &"maple_heights": 205.0, &"millbrook": 205.0, &"cinder_ridge": 205.0, &"silver_gulch": 178.0, &"gull_cove": 170.0}
const ROADS: Array[StringName] = [&"city_road", &"city_coast_road", &"maple_avenue", &"maple_road", &"millbrook_road", &"cinder_road", &"gulch_road", &"cove_road", &"cove_link"]
const SINCE: Dictionary[StringName, int] = {&"kelp_bay_city": 1, &"city_road": 1, &"city_coast_road": 1, &"maple_heights": 2, &"maple_avenue": 2, &"maple_road": 2, &"millbrook": 3, &"millbrook_road": 3, &"cinder_ridge": 4, &"cinder_road": 4, &"silver_gulch": 5, &"gulch_road": 5, &"gull_cove": 6, &"cove_road": 6, &"cove_link": 6}

const WAYS_SINCE := 7  # The lids, cellar doors, mine mouths and outlets of the undergrounds.
const STORY_SINCE: Array[int] = [8, 9, 10, 11]  # What stands in the open for a mission, as in STORY_GROUND.
const CORNER := 20.0  # From a core to the corners of its walls.
const ROAD_CLEAR := 1.5
const VERGE := 15.0  # Beside a new road stand poles, field fences and signs, so a base keeps off that too.
const ROAD_SEEN := 60.0
const MOST_RISE := 6.5
const STOP_CLEAR := 6.0
const STATION_CLEAR := 30.0
const RINGS := 60
const RING := 12.0


## Where a base saved at this place stands now: {"at", "moved"}. `known` is the number it was saved
## with. Ground that has not changed since gives back what it was given.
static func fit(at: Vector3, yaw: float, known := 0) -> Dictionary:
	if not is_near(at, known):
		return {"at": at, "moved": false}
	if stands(at, yaw, known):
		return {"at": Vector3(at.x, Places.height_at(at.x, at.z), at.z), "moved": false}
	for ring in range(1, RINGS):
		var turns := ring * 6
		for k in turns:
			var out := Vector2.from_angle(TAU * k / turns) * ring * RING
			var spot := Vector3(at.x + out.x, 0.0, at.z + out.y)
			if stands(spot, yaw):
				spot.y = Places.height_at(spot.x, spot.z)
				return {"at": spot, "moved": true}
	return {"at": at, "moved": false}


## Whether anything new reaches as far as this, its earthworks included.
static func is_near(at: Vector3, known := 0) -> bool:
	if known < WAYS_SINCE and Drains.way_near(at, CORNER) >= 0:
		return true
	if _by_story(at, known):
		return true
	var field := Places.field()
	for id in PLACES:
		if SINCE[id] <= known:
			continue
		var pad := field.poi(id)
		if Vector2(at.x - pad["x"], at.z - pad["z"]).length() < float(pad["outer"]) + CORNER:
			return true
	for id in ROADS:
		if SINCE[id] <= known:
			continue
		var line := field.roads.line(id)
		for i in range(line["first"], line["first"] + line["count"], 4):
			if Vector2(at.x - field.roads.px[i], at.z - field.roads.pz[i]).length() < ROAD_SEEN:
				return true
	return false


## Whether the walls of a base fit here, clear of every road, stop and station, and of what came
## after `known`.
static func stands(at: Vector3, yaw: float, known := 0) -> bool:
	var field := Places.field()
	for id in PLACES:
		if SINCE[id] <= known:
			continue
		var pad := field.poi(id)
		if Vector2(at.x - pad["x"], at.z - pad["z"]).length() < PLACES[id] + CORNER:
			return false
	if Places.Density.clears(field, at.x, at.z, STOP_CLEAR) or Stations.stairs_near(at, STATION_CLEAR) >= 0:
		return false
	if known < WAYS_SINCE and Drains.way_near(at, CORNER) >= 0 or _by_story(at, known):
		return false
	var low := INF
	var high := -INF
	for i in 7:
		for j in 7:
			var out := Vector3(lerpf(-1.0, 1.0, i / 6.0), 0, lerpf(-1.0, 1.0, j / 6.0)) * Catalog.COMPOUND
			var spot := at + out.rotated(Vector3.UP, yaw)
			if field.roads.gap_at(spot.x, spot.z) < ROAD_CLEAR:
				return false
			var h := field.height_at(spot.x, spot.z)
			low = minf(low, h)
			high = maxf(high, h)
	return low >= Catalog.SEA_CLEAR and high - low <= MOST_RISE and not _by_new_road(at, known)


static func _by_story(at: Vector3, known: int) -> bool:
	for i in STORY_SINCE.size():
		var spot := Places.Density.STORY_GROUND[i]
		if known < STORY_SINCE[i] and Vector2(at.x - spot.x, at.z - spot.y).length() < spot.z + CORNER:
			return true
	return false


static func _by_new_road(at: Vector3, known: int) -> bool:
	var roads := Places.field().roads
	for id in ROADS:
		if SINCE[id] <= known:
			continue
		var line := roads.line(id)
		for i in range(line["first"], line["first"] + line["count"]):
			if Vector2(at.x - roads.px[i], at.z - roads.pz[i]).length() < roads.half[i] + VERGE + CORNER:
				return true
	return false
