extends RefCounted
## Where the modular fortification slots sit around every clan base, in the yard's own space.
##
## The old ramparts and wooden lengths stay where they are. These slots stand a little inside
## them, so an unbuilt yard is still the yard every other check walks, and a built wall is a
## second line that zombies meet after they break the outer fence.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")

## Inner wall slots: [id, centre x, centre z, yaw degrees, length].
const WALLS: Array[Dictionary] = [
	{"id": &"front_w", "at": Vector3(-5.5, 0.0, 10.35), "yaw": 0.0, "long": 4.8},
	{"id": &"front_e", "at": Vector3(5.5, 0.0, 10.35), "yaw": 0.0, "long": 4.8},
	{"id": &"back", "at": Vector3(0.0, 0.0, -10.35), "yaw": 0.0, "long": 9.6},
	{"id": &"west_n", "at": Vector3(-11.35, 0.0, 5.5), "yaw": 90.0, "long": 4.8},
	{"id": &"west_s", "at": Vector3(-11.35, 0.0, -5.5), "yaw": 90.0, "long": 4.8},
	{"id": &"east_n", "at": Vector3(11.35, 0.0, 5.5), "yaw": 90.0, "long": 4.8},
	{"id": &"east_s", "at": Vector3(11.35, 0.0, -5.5), "yaw": 90.0, "long": 4.8},
]

## Barbed wire sits outside the old walls, one strip for each wall slot.
const WIRES: Array[Dictionary] = [
	{"id": &"front_w", "at": Vector3(-5.5, 0.0, 12.15), "yaw": 0.0, "long": 4.6},
	{"id": &"front_e", "at": Vector3(5.5, 0.0, 12.15), "yaw": 0.0, "long": 4.6},
	{"id": &"back", "at": Vector3(0.0, 0.0, -12.15), "yaw": 0.0, "long": 9.2},
	{"id": &"west_n", "at": Vector3(-13.15, 0.0, 5.5), "yaw": 90.0, "long": 4.6},
	{"id": &"west_s", "at": Vector3(-13.15, 0.0, -5.5), "yaw": 90.0, "long": 4.6},
	{"id": &"east_n", "at": Vector3(13.15, 0.0, 5.5), "yaw": 90.0, "long": 4.6},
	{"id": &"east_s", "at": Vector3(13.15, 0.0, -5.5), "yaw": 90.0, "long": 4.6},
	{"id": &"gate", "at": Vector3(0.0, 0.0, 12.35), "yaw": 0.0, "long": 5.2},
]

const GATE := Vector3(0.0, 0.0, 10.55)
const GATE_WIDE := 5.2
const GATE_TALL := 2.55
## Back-left corner, clear of the house, the greenhouse, the banner and the stations.
const TOWER := Vector3(-10.25, 0.0, -8.75)
const TOWER_TALL := 5.4
const BAGS: Array[Vector3] = [Vector3(-7.35, 0.0, 8.85), Vector3(7.35, 0.0, 8.85)]
const BAG_YAW: Array[float] = [0.0, 0.0]


static func wall_ids() -> Array[StringName]:
	var found: Array[StringName] = []
	for row in WALLS:
		found.append(row["id"])
	return found


static func wire_ids() -> Array[StringName]:
	var found: Array[StringName] = []
	for row in WIRES:
		found.append(row["id"])
	return found
