extends RefCounted
## The hideouts: one safe place to sleep at each of the bigger places. The game and the world server
## both read where they are from here. Never change the order, because the numbers are sent and saved
## under their ids. A frame is in world metres: the floor of the room, turned as the building is.

const Places := preload("res://scripts/world_gen/live_places.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const Mesa := preload("res://scripts/world_gen/poi/poi_kit_mesa.gd")
const Harbor := preload("res://scripts/world_gen/poi/poi_kit_harbor.gd")

const SITES: Array[Dictionary] = [
	{
		"id": "fire_lookout", "name": "Lookout Cab", "place": "Fire Lookout", "kind": &"lookout",
		"pad": &"fire_lookout", "at": Vector3(5, 13.0, -15), "yaw": 90.0,
		# What of the room has to be free of infected, in its own space.
		"room": AABB(Vector3(-2.4, -0.4, -2.4), Vector3(4.8, 3.0, 4.8)),
		"door": Vector3(-0.95, 0, 2.32), "wake": Vector3(0.55, 0.05, 0.95),
		"reach": 8.0,  # From the frame to all there is to do.
	},
	{
		"id": "bank_vault", "name": "Bank Vault", "place": "Kelp Bay City", "kind": &"vault",
		"pad": &"kelp_bay_city", "at": Vector3(55, City.KERB, -55), "yaw": 0.0,
		"room": AABB(Vector3(-5.8, -0.4, -12.8), Vector3(11.6, 4.2, 6.0)),
		"door": Vector3(0, 0, -6.8), "wake": Vector3(-2.9, 0.05, -9.4),
		"reach": 17.0,
	},
	{
		"id": "control_tower", "name": "Control Tower", "place": "Red Mesa Airfield", "kind": &"tower",
		"pad": &"airfield", "at": Vector3(Mesa.ATC.x, Mesa.ATC_DECK, Mesa.ATC.y), "yaw": 0.0,
		"room": AABB(Vector3(-3.2, -0.4, -3.2), Vector3(6.4, 3.6, 6.35)),
		"door": Vector3(0, 0, 3.17), "wake": Vector3(-0.7, 0.05, 0.9),
		"reach": 130.0,  # The tins are in the hangars.
	},
	{
		"id": "lighthouse", "name": "Lighthouse", "place": "Kelp Bay Lighthouse", "kind": &"light",
		"pad": &"lighthouse", "at": Vector3(Harbor.HEADLIGHT.x, Harbor.HEADLIGHT_TOP, Harbor.HEADLIGHT.y), "yaw": Harbor.HEADLIGHT_YAW,
		"room": AABB(Vector3(-3.5, -0.4, -3.5), Vector3(7.0, 4.6, 8.3)),
		"door": Vector3(0, 0.06, 4.9), "wake": Vector3(-0.9, 0.1, 1.5),
		"reach": 90.0,  # The card of the flags is in the keeper's cottage.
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
