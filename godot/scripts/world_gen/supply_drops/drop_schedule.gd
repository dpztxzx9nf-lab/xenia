extends RefCounted
## Where each supply drop, convoy and distress flare comes down, and when. Every game and the
## dedicated server work it out from the number of the slot alone, so nobody has to say where.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

enum Kind { DROP, CONVOY, FLARE }

const FIRST: Array[float] = [80.0, 120.0, 55.0]
const EVERY: Array[float] = [220.0, 280.0, 150.0]
## Seconds from the first sign of it until it is down.
const FLY := 7.5
const FALL := 12.0
const DOWN: Array[float] = [FLY + FALL, 0.0, 0.0]
## Seconds that it lies there for somebody to come.
const LIFE: Array[float] = [170.0, 210.0, 70.0]
const DROP_SITES: Array[StringName] = [
	&"main_street", &"camp", &"timber_lodge", &"desert_rose_motel", &"airfield", &"kelp_bay_port", &"kelp_bay_city", &"maple_heights", &"millbrook", &"cinder_ridge", &"silver_gulch", &"gull_cove",
]
const HIGHWAYS: Array[StringName] = [
	&"valley_highway", &"scrubland_highway", &"bay_highway", &"coast_highway", &"red_mesa_highway",
]
const FLARE_SITES: Array[StringName] = [
	&"camp", &"timber_lodge", &"fire_lookout", &"desert_rose_motel", &"airfield", &"lighthouse",
]


static func pace(kind: Kind) -> float:
	return EVERY[kind] * Weekly.event_wait_scale()


static func slot(kind: Kind, clock: float) -> int:
	return floori((clock - FIRST[kind]) / pace(kind))


## Seconds since the one of this slot came.
static func age(kind: Kind, clock: float) -> float:
	return fposmod(clock - FIRST[kind], pace(kind))


static func until_next(kind: Kind, clock: float) -> float:
	return pace(kind) - age(kind, clock)


static func site(kind: Kind, which: int) -> Vector3:
	match kind:
		Kind.DROP: return drop_site(which)
		Kind.CONVOY: return convoy_site(which)
	return flare_site(which)


## Every other flare marks infected instead of a stash.
static func is_cluster(which: int) -> bool:
	return posmod(which, 2) == 1


static func drop_site(which: int) -> Vector3:
	var id: StringName = DROP_SITES[posmod(which, DROP_SITES.size())]
	var at := Places.field_site(id)
	at.x += 8.0 if which % 2 == 0 else -6.0
	at.z += -5.0 if which % 3 == 0 else 7.0
	at.y = Places.height_at(at.x, at.z)
	return at


static func flare_site(which: int) -> Vector3:
	if which % 2 == 0:
		return convoy_site(which)
	var id: StringName = FLARE_SITES[posmod(which, FLARE_SITES.size())]
	var at := Places.field_site(id)
	at.x += 14.0 if which % 3 == 0 else -11.0
	at.z += 9.0 if which % 2 == 0 else -13.0
	at.y = Places.height_at(at.x, at.z)
	return at


static func convoy_site(which: int) -> Vector3:
	var field := Places.field()
	if field == null or field.roads == null:
		return Places.field_site(&"main_street")
	var id: StringName = HIGHWAYS[posmod(which, HIGHWAYS.size())]
	var line: Dictionary = field.roads.line(id)
	if line.is_empty():
		return Places.field_site(&"main_street")
	var first := int(line["first"])
	var count := int(line["count"])
	var i := first + clampi(int(count * (0.38 + 0.08 * float(which % 3))), 2, maxi(count - 3, 2))
	var way: Vector3 = field.roads.side(i)
	var x: float = field.roads.px[i] + way.x * 8.8
	var z: float = field.roads.pz[i] + way.z * 8.8
	return Vector3(x, Places.height_at(x, z), z)


static func convoy_yaw(which: int) -> float:
	var field := Places.field()
	if field == null or field.roads == null:
		return 0.0
	var id: StringName = HIGHWAYS[posmod(which, HIGHWAYS.size())]
	var line: Dictionary = field.roads.line(id)
	if line.is_empty():
		return 0.0
	var i := int(line["first"]) + int(int(line["count"]) * 0.4)
	var way: Vector3 = field.roads.side(i)
	return atan2(way.z, way.x)
