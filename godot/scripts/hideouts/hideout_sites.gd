extends RefCounted
## The hideouts: one safe place to sleep at each of the bigger places. The game and the world server
## both read where they are from here. Never change the order, because the numbers are sent and saved
## under their ids. A frame is in world metres: the floor of the room, turned as the building is.

const Places := preload("res://scripts/world_gen/live_places.gd")

const SITES: Array[Dictionary] = [
	{
		"id": "fire_lookout", "name": "Lookout Cab", "place": "Fire Lookout", "kind": &"lookout",
		"pad": &"fire_lookout", "at": Vector3(5, 13.0, -15), "yaw": 90.0,
		# What of the room has to be free of infected, in its own space.
		"room": AABB(Vector3(-2.4, -0.4, -2.4), Vector3(4.8, 3.0, 4.8)),
		"door": Vector3(-0.95, 0, 2.32), "wake": Vector3(0.55, 0.05, 0.95),
	},
]


static func count() -> int:
	return SITES.size()


static func frame_of(i: int) -> Transform3D:
	var row := SITES[i]
	var pad: Dictionary = Places.field().poi(row["pad"])
	return Transform3D(Basis(Vector3.UP, deg_to_rad(row["yaw"])), Vector3(pad["x"], pad["height"], pad["z"]) + (row["at"] as Vector3))


## Where somebody gets up who sleeps there, in world metres.
static func wake_of(i: int, slot := 0) -> Vector3:
	return frame_of(i) * ((SITES[i]["wake"] as Vector3) + Vector3((posmod(slot, 3) - 1) * 0.25, 0, 0))
