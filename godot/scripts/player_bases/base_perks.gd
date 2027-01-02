extends RefCounted
## What the land gives a compound, from where its core was planted. Everybody works this out from
## the same ground, so nothing of it has to be saved: water near enough for a fishing dock, desert
## sun for panels, woods for a woodpile, and a filling station whose pumps can feed the generator.
##
## Places are world metres, as in live_places.gd.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Waters := preload("res://scripts/fishing/fish_waters.gd")
const Spots := preload("res://scripts/world_gen/no_fake_props/spots.gd")
const Density := preload("res://scripts/world_gen/density/density_plan.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")

const WATER_NEAR := 50.0  # Metres from the core to water that a dock can reach.
const WATER_STEP := 4.0
const DESERT := 0.42  # Share of desert in the land under the core.
const FOREST := 0.28  # How thick the trees have to stand round it.
const STATION_NEAR := 118.0  # Metres from the core to a filling station that it can claim.
const DOCK_MOST := 28.0  # How far a dock may run out from the walls, so a cast still reaches the water.
const TOWN_GAS: Array[StringName] = [&"gas_station", &"rose_gas", &"city_gas"]
const TOWN_GAS_NAME := {&"gas_station": "Xenia Gas", &"rose_gas": "Desert Rose Gas", &"city_gas": "Kelp Bay Gas"}

static var _kept: Dictionary = {}  # snapped core -> survey
static var _stations: Array[Dictionary] = []


## What this place gives: water, desert, forest, station, and where each of those is.
static func survey(at: Vector3) -> Dictionary:
	var key := Vector2(snappedf(at.x, 0.5), snappedf(at.z, 0.5))
	if _kept.has(key):
		return _kept[key]
	var field := Places.field()
	var water := _water_near(field, at)
	var desert := field.biome_weights(at.x, at.z).z >= DESERT
	var forest := _trees(field, at) >= FOREST
	var station := _station_near(field, at)
	var found := {
		"water": not water.is_empty(),
		"water_at": water.get("at", Vector3.INF),
		"water_gap": float(water.get("gap", INF)),
		"desert": desert,
		"forest": forest,
		"station": String(station.get("id", "")),
		"station_at": station.get("at", Vector3.INF),
		"station_name": String(station.get("name", "")),
	}
	if _kept.size() > 64:
		_kept.clear()
	_kept[key] = found
	return found


## Words for the placing prompt and the status panel.
static func words(row: Dictionary) -> PackedStringArray:
	var said := PackedStringArray()
	if row.get("water") == true:
		said.append("Fishing dock")
	if row.get("desert") == true:
		said.append("Solar power")
	if row.get("forest") == true:
		said.append("Wood from the trees")
	if String(row.get("station", "")) != "":
		said.append("%s pumps" % String(row.get("station_name", "Filling station")))
	return said


static func line(row: Dictionary) -> String:
	var said := words(row)
	return "No perk from this ground" if said.is_empty() else ", ".join(said)


## Where a dock would leave the walls, and how far it runs, or empty if there is no water.
static func dock_of(at: Vector3, yaw: float, row: Dictionary) -> Dictionary:
	if row.get("water") != true:
		return {}
	var water: Vector3 = row["water_at"]
	if not water.is_finite():
		return {}
	var local := (water - at).rotated(Vector3.DOWN, yaw)
	var flat := Vector2(local.x, local.z)
	if flat.length() < 1.0:
		return {}
	var way := flat.normalized()
	var start := Vector3(way.x, 0.0, way.y) * (Catalog.COMPOUND + 0.4)
	var far := clampf(flat.length() - Catalog.COMPOUND - 1.2, 6.0, DOCK_MOST)
	return {"at": start, "yaw": atan2(way.x, way.y), "long": far, "water": water}


static func _water_near(field: WorldField, at: Vector3) -> Dictionary:
	var best := {}
	var gap := WATER_NEAR
	for ring in range(1, int(WATER_NEAR / WATER_STEP) + 1):
		var reach := ring * WATER_STEP
		var n := maxi(8, ring * 6)
		for i in n:
			var ang := TAU * float(i) / float(n)
			var x := at.x + cos(ang) * reach
			var z := at.z + sin(ang) * reach
			if Waters.water_of(field, x, z).is_empty():
				continue
			if reach < gap:
				gap = reach
				best = {"at": Vector3(x, field.height_at(x, z), z), "gap": reach}
		if not best.is_empty() and reach > gap + WATER_STEP:
			break
	return best


## How thick the trees stand round a place, 0 to 1, from the same land the woods grow on.
static func _trees(field: WorldField, at: Vector3) -> float:
	var sum := 0.0
	var n := 0
	for i in 12:
		var ang := TAU * float(i) / 12.0
		for reach: float in [18.0, 32.0, 48.0]:
			var x := at.x + cos(ang) * reach
			var z := at.z + sin(ang) * reach
			var weights := field.biome_weights(x, z)
			var damp := field.moisture_from(x, z, weights)
			var h := field.height_at(x, z)
			match weights.max_axis_index():
				WorldField.Biome.ALPINE:
					sum += 0.7 if h < WorldField.TREELINE else 0.1
				WorldField.Biome.DESERT:
					sum += 0.02
				WorldField.Biome.COAST:
					sum += damp * 0.34 if h > 9.0 else 0.05
				_:
					sum += smoothstep(0.56, 0.78, damp + 0.1)
			n += 1
	return sum / float(n) if n > 0 else 0.0


static func _station_near(field: WorldField, at: Vector3) -> Dictionary:
	var best := {}
	var gap := STATION_NEAR
	for row: Dictionary in _all_stations(field):
		var there: Vector3 = row["at"]
		var far := Vector2(there.x - at.x, there.z - at.z).length()
		if far < gap:
			gap = far
			best = row
	return best


static func _all_stations(field: WorldField) -> Array[Dictionary]:
	if not _stations.is_empty():
		return _stations
	for id: StringName in TOWN_GAS:
		if not Spots.BUILDINGS.has(id):
			continue
		var pad: Array = Spots.BUILDINGS[id]
		var at := Places.stand([pad[0], pad[1], pad[2]])
		_stations.append({"id": String(id), "name": String(TOWN_GAS_NAME.get(id, "Filling station")), "at": at})
	if field.roads:
		for stop: Dictionary in Density.of(field).stops:
			if int(stop.get("kind", -1)) != Density.Stop.GAS:
				continue
			var frame: Transform3D = stop["frame"]
			var at := frame.origin
			at.y = field.height_at(at.x, at.z)
			_stations.append({"id": String(stop.get("id", "gas")), "name": String(stop.get("title", "Filling station")), "at": at})
	return _stations
