extends RefCounted
## The buildings that a crowd may fill. Each is one of the furnished insides of room_plans.gd or one
## of the town houses, with its doors, and with places to stand that packed_rooms.gd has of it.
## Every game and the server make the same list, so a crowd in the middle of one is in that one.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Room := preload("res://scripts/world_gen/poi_interiors/poi_room.gd")
const Sites := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")
const Rooms := preload("res://scripts/world_gen/hordes/packed_rooms.gd")

const LEAST := 120.0  # Square metres, over all floors.
const LARGEST := 720.0  # In a larger one even a full crowd is lost.
const EACH := 4.2  # Square metres for one of them.
const IN_IT := 1.5  # A crowd whose middle is this near to that of a building is in it.
## What people call them, for those that have no name of their own on the wall.
const NAMES := {
	"gas_station": "the gas station", "diner": "the diner", "warehouse": "the warehouse", "clinic": "the clinic", "station": "the station",
	"city_bank": "the bank", "city_offices": "the offices", "city_flats": "the apartments", "city_hotel": "the hotel", "city_fire": "the fire station",
	"city_pharmacy": "the pharmacy", "city_hardware": "the hardware store", "city_grocer": "the grocery store", "city_guns": "the gun store",
	"mill_barn": "the barn", "mill_church": "the church", "gulch_church": "the church", "mill_elevator": "the grain elevator",
	"mine_shop": "the mine workshop", "mine_office": "the mine office", "mine_change": "the changing house", "mine_engine": "the engine house",
	"gulch_saloon": "the saloon", "gulch_hotel": "the hotel", "gulch_goods": "the general store", "gulch_bank": "the bank", "gulch_jail": "the jail", "gulch_smithy": "the smithy",
	"cove_pub": "the pub", "cove_market": "the fish market", "cove_chandler": "the chandlery", "cove_cannery": "the cannery", "cove_yard": "the boat yard",
}


class House:
	extends RefCounted
	var id := -1
	var pad := &""
	var what := &""
	var title := ""
	var stand := Transform3D.IDENTITY  # In world metres, as all of it here.
	var middle := Vector3.ZERO
	var half := Vector2.ZERO  # Of its walls, across and along.
	var doors: Array[Vector3] = []
	var spots: Array[Vector3] = []
	var bag := Vector3.ZERO
	var holds := 0

	## Within its walls, or so many metres from them.
	func has(spot: Vector3, more := 0.0) -> bool:
		var here := stand.affine_inverse() * spot
		var off := here - stand.affine_inverse() * middle
		return absf(off.x) < half.x + more and absf(off.z) < half.y + more


	## Out through a door of it.
	func way_out(door: Vector3) -> Vector3:
		var off := stand.affine_inverse() * door - stand.affine_inverse() * middle
		return stand.basis * (Vector3(signf(off.x), 0, 0) if absf(off.x) / half.x > absf(off.z) / half.y else Vector3(0, 0, signf(off.z)))


static var _all: Array[House] = []


static func all() -> Array[House]:
	if _all.is_empty():
		for row in every_building():
			var known: Dictionary = Rooms.ROOMS.get(row["what"], {})
			if known.is_empty():
				continue
			var house := House.new()
			house.id = _all.size()
			house.pad = row["pad"]
			house.what = row["what"]
			house.title = row["title"]
			house.stand = row["stand"]
			var walls: AABB = row["zones"][0]
			for zone: AABB in row["zones"]:
				walls = walls.merge(zone)
			house.half = Vector2(walls.size.x, walls.size.z) * 0.5
			var at := house.stand * walls.get_center()
			house.middle = Vector3(at.x, house.stand.origin.y, at.z)
			for spot: Vector3 in known["spots"]:
				house.spots.append(house.stand * spot)
			for door: Vector3 in known["doors"]:
				house.doors.append(house.stand * door)
			house.bag = house.stand * (known["bag"] as Vector3)
			house.holds = mini(floori(row["area"] / EACH), house.spots.size())
			_all.append(house)
	return _all


## The one that a crowd with its middle here is in, or null.
static func at(spot: Vector2) -> House:
	for house in all():
		if absf(house.middle.x - spot.x) < IN_IT and absf(house.middle.z - spot.y) < IN_IT:
			return house
	return null


## {pad, what, title, stand, zones, area} of each that is neither too small nor too large.
static func every_building() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for row in Sites.BUILDINGS:
		_add(found, row[0], row[7], Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), Places.stand([row[0], row[1], row[2]])), String(row[4]).capitalize())
	for row: Array in Room.Plans.shells():
		if not String(row[5]).begins_with("mine_drifts"):
			_add(found, row[0], row[5], Room.stand_of(row), "")
	return found


static func _add(found: Array[Dictionary], pad: StringName, what: StringName, stand: Transform3D, title: String) -> void:
	var zones: Array = Room.Plans.plan_of(what)["circuits"].map(func(circuit: Dictionary) -> AABB: return circuit["zone"])
	var area: float = zones.reduce(func(sum: float, zone: AABB) -> float: return sum + zone.size.x * zone.size.z, 0.0)
	if area < LEAST or area > LARGEST:
		return
	var kind := String(what).get_slice(":", 0)
	found.append({"pad": pad, "what": what, "title": title if title != "" else NAMES.get(kind, "a house"), "stand": stand, "zones": zones, "area": area})
