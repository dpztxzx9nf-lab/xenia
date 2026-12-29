extends RefCounted
## What stands where inside each kind of place, and which places are furnished so.
##
## A plan is written in its building's own frame, front to +z and floor at y = 0, in metres and
## degrees. The shells are drawn elsewhere: poi_kit_town.gd and poi_kit_harbor.gd draw the gas
## stations, the diner and the warehouses, and multi_story_building.gd the two-storey houses.
## Nothing here may stand in a doorway, over a window or on what those have put inside, nor against
## the thin walls between x = 2.8 and 4.4: that is where a breaching charge makes its way through.
## tools/qa_poi_rooms.gd walks through all of it and says if that changes.
##
##   boxes      [style, spot, yaw] or with a paint of its own, see poi_container.gd
##   barriers   [style, spot, yaw, size, paint], see wood_barrier.gd
##   furniture  [what, spot, yaw, size, paint], see room_furniture.gd
##   circuits   see light_circuit.gd

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const City := preload("res://scripts/world_gen/poi_interiors/city_rooms.gd")
const Suburb := preload("res://scripts/world_gen/poi_interiors/suburb_rooms.gd")
const Farm := preload("res://scripts/world_gen/poi_interiors/farm_rooms.gd")
const Mine := preload("res://scripts/world_gen/poi_interiors/mine_rooms.gd")
const Ghost := preload("res://scripts/world_gen/poi_interiors/ghost_rooms.gd")
const Cove := preload("res://scripts/world_gen/poi_interiors/cove_rooms.gd")
const Shapes := preload("res://scripts/world_gen/poi_interiors/interior_meshes.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

## The open shells of the building kits: [pad, x, z, yaw, floor over the pad, plan]. A NAN floor
## stands on the quay, which is measured from the sea.
const SHELLS: Array[Array] = [
	[&"main_street", -20.0, 43.0, 90.0, 0.1, &"gas_station"],
	[&"desert_rose_motel", -22.0, 27.0, 180.0, 0.1, &"gas_station"],
	[&"main_street", 30.0, 28.0, -90.0, 0.1, &"diner"],
	[&"kelp_bay_port", -38.0, 52.0, 0.0, 1.08, &"warehouse"],
	[&"kelp_bay_port", 34.0, 282.0, 0.0, NAN, &"warehouse"],
]

const UP := 3.36  # The upper floor of a two-storey house.
const LOW := 0.16  # And its ground floor.
const NONE := Vector3.ZERO
const OAK := Color("b07a45")
const WALNUT := Color("7a5233")


## Every shell there is, those of later places last.
static func shells() -> Array[Array]:
	return SHELLS + City.SHELLS + Suburb.shells() + Farm.shells() + Mine.shells() + Ghost.shells() + Cove.shells()


static func plan_of(what: StringName) -> Dictionary:
	var city := City.plan_of(what)
	if not city.is_empty():
		return city
	var suburb := Suburb.plan_of(what)
	if not suburb.is_empty():
		return suburb
	var farm := Farm.plan_of(what)
	if not farm.is_empty():
		return farm
	var mine := Mine.plan_of(what)
	if not mine.is_empty():
		return mine
	var ghost := Ghost.plan_of(what)
	if not ghost.is_empty():
		return ghost
	var cove := Cove.plan_of(what)
	if not cove.is_empty():
		return cove
	match what:
		&"gas_station": return _gas_station()
		&"diner": return _diner()
		&"warehouse": return _warehouse()
		&"clinic": return _house(_clinic(), Fixture.COLD)
		&"station": return _house(_station(), Fixture.COLD)
	return _house(_lodging(), Fixture.WARM)


# The food mart is 15 by 8 and stands behind the pumps, with its door at z = -6.5.
static func _gas_station() -> Dictionary:
	return {
		"boxes": [
			# The back office, behind the counter with the till.
			[&"tool_chest", Vector3(6.92, 0, -10.6), -90.0],
			# Stock along the back wall, and oil and spares between the two boarded doors.
			[&"parts_crate", Vector3(2.9, 0, -13.85), 0.0],
			[&"parts_crate", Vector3(-6.85, 0, -10.9), 90.0, P.RUST],
			[&"cooler", Vector3(-6.4, 0, -7.18), 180.0],
		],
		"barriers": [[&"rack", Vector3(-2.9, 0, -8.45), 0.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"furniture": [],
		"circuits": [{
			"zone": AABB(Vector3(-7.8, -0.5, -14.9), Vector3(15.6, 4.5, 8.8)),
			"lights": [Vector3(-3.4, 4.0, -10.0), Vector3(3.4, 4.0, -10.0)],
			"switches": [[Vector3(1.32, 1.25, -6.8), 180.0]],
			"reach": 7.5, "energy": 1.6, "tint": Fixture.COLD,
		}],
	}


# A car 17 by 8 with its counter at z = -1.2 and the kitchen behind that.
static func _diner() -> Dictionary:
	return {
		"boxes": [
			[&"pantry", Vector3(-2.4, 0, -3.44), 0.0],
			[&"cooler", Vector3(-0.4, 0, -3.36), 0.0],
			[&"pantry", Vector3(1.6, 0, -3.44), 0.0, P.STEEL],
			[&"supply_crate", Vector3(3.6, 0, -3.29), 0.0],
		],
		"barriers": [
			# The kitchen's west end is boarded off. The east end is open.
			[&"boards", Vector3(-6.87, 0, -1.2), 0.0, Vector3(2.6, 1.7, 0.14), P.TIMBER],
		],
		"furniture": [],
		"circuits": [{
			"zone": AABB(Vector3(-8.8, -0.5, -4.4), Vector3(17.6, 4.4, 8.8)),
			"lights": [Vector3(-4.6, 3.8, 0.4), Vector3(4.6, 3.8, 0.4), Vector3(0.0, 3.8, -2.4)],
			"switches": [[Vector3(1.3, 1.25, 3.7), 180.0]],
			"reach": 7.0, "energy": 1.15,
		}],
	}


# A store 30 by 17, three bays in front and one behind. Crates line both ends.
static func _warehouse() -> Dictionary:
	var fence := P.TIMBER_LIGHT
	return {
		"boxes": [
			[&"supply_crate", Vector3(-8.6, 0, -7.75), 0.0],
			[&"supply_crate", Vector3(-6.9, 0, -7.75), 0.0, P.TEAL],
			[&"tool_chest", Vector3(-4.9, 0, -7.92), 0.0],
			[&"parts_crate", Vector3(14.35, 0, 3.4), -90.0],
			[&"gear_locker", Vector3(-14.42, 0, 2.2), 90.0, P.STEEL_DARK],
			[&"gear_locker", Vector3(-14.42, 0, 3.0), 90.0, P.STEEL_DARK],
			# In the boarded store.
			[&"supply_crate", Vector3(7.5, 0, -7.75), 0.0, P.ORANGE],
			[&"armory_case", Vector3(9.3, 0, -7.93), 0.0],
		],
		"barriers": [
			[&"boards", Vector3(7.5, 0, -4.7), 0.0, Vector3(2.6, 2.1, 0.14), fence],
			[&"boards", Vector3(10.12, 0, -4.7), 0.0, Vector3(2.6, 2.1, 0.14), fence],
			[&"boards", Vector3(6.12, 0, -7.32), 90.0, Vector3(1.72, 2.1, 0.14), fence],
			[&"boards", Vector3(6.12, 0, -5.6), 90.0, Vector3(1.72, 2.1, 0.14), fence],
			[&"boards", Vector3(13.88, 0, -4.7), 0.0, Vector3(1.56, 2.1, 0.14), fence],
		],
		"furniture": [
			[&"beam", Vector3(-7.5, 5.9, 0), 0.0, Vector3(0, 0, 16.4), NONE],
			[&"beam", Vector3(0, 5.9, 0), 0.0, Vector3(0, 0, 16.4), NONE],
			[&"beam", Vector3(7.5, 5.9, 0), 0.0, Vector3(0, 0, 16.4), NONE],
		],
		"circuits": [{
			"zone": AABB(Vector3(-15.3, -0.5, -8.8), Vector3(30.6, 7.0, 17.6)),
			"lights": [Vector3(-7.5, 5.86, -0.6), Vector3(0, 5.86, -0.6), Vector3(7.5, 5.86, -0.6)],
			"switches": [[Vector3(3.5, 1.25, 8.2), 180.0], [Vector3(3.5, 1.25, -8.2), 0.0]],
			"gaps": [Vector3(-10, 1.6, 8.5), Vector3(0, 1.6, 8.5), Vector3(10, 1.6, 8.5), Vector3(0, 1.6, -8.5)],
			"style": &"bay", "rod": 0.55, "reach": 11.0, "energy": 2.2,
		}],
	}


# The two-storey houses are 10.4 by 8.8. On each floor a thin wall at z = 0.15 parts the front
# room from the back one, with a doorway at x = 1.15; the stairs go up along the west wall. The
# back room downstairs is shut in by plaster until somebody breaks through.

static func _house(rooms: Dictionary, tint: Color) -> Dictionary:
	var plan := {"boxes": [], "barriers": [], "furniture": [], "circuits": []}
	plan.merge(rooms, true)
	plan["circuits"] = [
		{
			"zone": AABB(Vector3(-5.6, -0.4, -4.8), Vector3(11.2, 3.5, 9.6)),
			"lights": [Vector3(0.6, 3.2, 2.2), Vector3(1.2, 3.2, -2.2)],
			"switches": [[Vector3(1.15, LOW + 1.25, 4.28), 180.0], [Vector3(2.05, LOW + 1.25, 0.09), 180.0]],
			"reach": 7.0, "energy": 1.4, "tint": tint, "on": true,
		},
		{
			"zone": AABB(Vector3(-5.6, 3.2, -4.8), Vector3(11.2, 3.3, 9.6)),
			"lights": [Vector3(0.6, 6.4, 2.2), Vector3(1.2, 6.4, -2.2)],
			"switches": [[Vector3(-2.55, UP + 1.25, -2.7), 90.0], [Vector3(2.05, UP + 1.25, 0.21), 0.0]],
			"reach": 7.0, "energy": 1.4, "tint": tint, "on": true,
		},
	]
	return plan


static func _clinic() -> Dictionary:
	return {
		"boxes": [
			[&"med_cabinet", Vector3(2.4, LOW + 1.05, 0.33), 0.0],
			[&"med_cart", Vector3(4.8, LOW, 3.75), -90.0],
			[&"gear_locker", Vector3(-2.1, LOW, 0.48), 0.0, P.TEAL],
			# The dispensary, behind the plaster.
			[&"med_cabinet", Vector3(0.05, LOW + 1.05, -0.03), 180.0],
			[&"med_cart", Vector3(1.25, LOW, -3.98), 0.0],
			# The ward.
			[&"med_cabinet", Vector3(-0.9, UP + 1.05, 0.33), 0.0],
			[&"med_cart", Vector3(4.8, UP, 1.3), -90.0],
			[&"med_cabinet", Vector3(4.97, UP + 1.05, -2.6), -90.0],
			[&"supply_crate", Vector3(0.1, UP, -3.86), 0.0, P.TEAL],
		],
		"furniture": [
			[&"desk", Vector3(3.3, LOW, 2.7), 0.0, Vector3(2.0, 1.02, 0.6), P.TEAL],
			[&"bed", Vector3(-4.55, LOW, 3.1), 180.0, NONE, P.SKY],
			[&"plaque", Vector3(-1.4, LOW + 1.75, 4.27), 180.0, NONE, Shapes.CROSS],
			[&"bed", Vector3(-4.55, UP, 3.1), 180.0, NONE, P.SKY],
			[&"bed", Vector3(-1.0, UP, 3.1), 180.0, NONE, P.TEAL],
			# People wait by the door and are seen to behind the screen.
			[&"seats", Vector3(-2.6, LOW, 3.98), 180.0, Vector3(1.62, 0, 0), P.TEAL],
			[&"screen", Vector3(-3.72, LOW, 2.75), 90.0, Vector3(1.8, 0, 0), Color("cfe3dc")],
			[&"drip", Vector3(-4.8, LOW, 1.75), 0.0, NONE, NONE],
			[&"eye_chart", Vector3(-5.07, LOW + 1.6, 1.35), 90.0, NONE, NONE],
			[&"notices", Vector3(5.07, LOW + 1.55, 2.1), -90.0, Vector3(1.1, 0.8, 0), NONE],
			[&"pot_plant", Vector3(1.75, LOW, 3.95), 0.0, NONE, P.BRICK],
			# The dispensary has a bed of its own.
			[&"bed", Vector3(-1.95, LOW, -3.0), 0.0, NONE, P.TEAL],
			[&"stool", Vector3(-1.05, LOW, -2.5), 0.0, NONE, P.STEEL_DARK],
			# The ward.
			[&"screen", Vector3(-2.75, UP, 3.2), 90.0, Vector3(1.8, 0, 0), Color("cfe3dc")],
			[&"drip", Vector3(-0.2, UP, 3.95), 0.0, NONE, NONE],
			[&"chair", Vector3(-3.6, UP, 3.7), 180.0, NONE, P.STEEL_DARK],
			[&"bed", Vector3(2.3, UP, 3.1), 180.0, NONE, P.SKY],
			[&"curtains", Vector3(-2.825, 4.15, 4.27), 180.0, Vector3(1.45, 1.35, 0), Color("9fc9d8")],
			[&"curtains", Vector3(2.825, 4.15, 4.27), 180.0, Vector3(1.45, 1.35, 0), Color("9fc9d8")],
			[&"sofa", Vector3(4.45, UP, -3.72), -45.0, Vector3(1.0, 0, 0), P.TEAL],
			[&"picture", Vector3(5.07, UP + 1.55, 2.6), -90.0, Vector3(0.9, 0.62, 0), P.SKY],
		],
		"barriers": [[&"rack", Vector3(1.9, UP, -1.9), 90.0, Vector3(1.5, 1.25, 0.5), P.TIMBER_LIGHT]],
	}


static func _station() -> Dictionary:
	return {
		"boxes": [
			[&"gear_locker", Vector3(-2.15, LOW, 0.48), 0.0],
			[&"gear_locker", Vector3(-1.38, LOW, 0.48), 0.0],
			[&"tool_chest", Vector3(4.8, LOW, 3.75), -90.0],
			# The armory, behind the plaster.
			[&"armory_case", Vector3(-0.4, LOW, -0.18), 180.0],
			[&"armory_case", Vector3(1.28, LOW, -4.0), 0.0],
			# The bunk room, and the kit room at the back.
			[&"gear_locker", Vector3(-1.9, UP, 0.48), 0.0, P.RED],
			[&"gear_locker", Vector3(-1.13, UP, 0.48), 0.0, P.RED],
			[&"med_cabinet", Vector3(4.97, UP + 1.05, -2.6), -90.0],
			[&"tool_chest", Vector3(0.1, UP, -4.02), 0.0],
		],
		"furniture": [
			[&"desk", Vector3(3.3, LOW, 2.7), 0.0, Vector3(2.0, 1.02, 0.6), P.NAVY],
			[&"plaque", Vector3(-1.4, LOW + 1.75, 4.27), 180.0, NONE, P.MUSTARD],
			[&"bunk", Vector3(-4.55, UP, 3.1), 180.0, NONE, P.NAVY],
			[&"bunk", Vector3(4.55, UP, 2.15), 180.0, NONE, P.RED],
			[&"seats", Vector3(-4.7, LOW, 2.6), 90.0, Vector3(2.16, 0, 0), P.NAVY],
			[&"notices", Vector3(-5.07, LOW + 1.6, 2.6), 90.0, Vector3(1.7, 1.0, 0), NONE],
			[&"pot_plant", Vector3(-4.72, LOW, 3.95), 0.0, NONE, P.NAVY],
			[&"coats", Vector3(5.07, LOW + 1.75, 1.75), -90.0, NONE, P.RED],
			# Where the armory's paperwork was done.
			[&"table", Vector3(-1.75, LOW, -2.9), 0.0, Vector3(1.1, 0.76, 0.7), OAK],
			[&"chair", Vector3(-1.75, LOW, -2.2), 180.0, NONE, OAK],
			# Cards between two calls.
			[&"round_table", Vector3(0.2, UP, 2.7), 0.0, NONE, OAK],
			[&"chair", Vector3(-0.62, UP, 2.8), 100.0, NONE, OAK],
			[&"chair", Vector3(1.0, UP, 3.0), -70.0, NONE, OAK],
			[&"coats", Vector3(-5.07, UP + 1.75, 1.35), 90.0, NONE, P.RED],
			[&"sofa", Vector3(4.45, UP, -3.72), -45.0, Vector3(1.0, 0, 0), P.NAVY],
			[&"notices", Vector3(5.07, UP + 1.6, -1.3), -90.0, Vector3(0.9, 0.7, 0), NONE],
		],
		"barriers": [[&"rack", Vector3(1.9, UP, -1.9), 90.0, Vector3(1.5, 1.25, 0.5), P.TIMBER]],
	}


static func _lodging() -> Dictionary:
	return {
		"boxes": [
			[&"pantry", Vector3(-2.0, LOW, 0.48), 0.0],
			[&"tool_chest", Vector3(4.8, LOW, 3.75), -90.0],
			[&"supply_crate", Vector3(1.3, LOW, -3.86), 0.0],
			[&"gear_locker", Vector3(-1.9, UP, 0.48), 0.0, P.TIMBER],
			[&"med_cabinet", Vector3(4.97, UP + 1.05, -2.6), -90.0],
		],
		"furniture": [
			[&"desk", Vector3(3.3, LOW, 2.7), 0.0, Vector3(2.0, 0.9, 0.6), P.TIMBER],
			[&"bunk", Vector3(-4.55, UP, 3.1), 180.0, NONE, P.TEAL],
			[&"bunk", Vector3(4.55, UP, 2.15), 180.0, NONE, P.BRICK],
			# Somewhere to sit by the window, with the key of a room.
			[&"rug", Vector3(-3.0, LOW, 2.4), 90.0, Vector3(2.6, 0, 1.9), P.BRICK],
			[&"sofa", Vector3(-4.58, LOW, 2.5), 90.0, Vector3(1.7, 0, 0), P.GREEN],
			[&"sofa", Vector3(-2.75, LOW, 3.72), 180.0, Vector3(1.0, 0, 0), P.BRICK],
			[&"low_table", Vector3(-3.3, LOW, 2.4), 90.0, Vector3(1.0, 0.42, 0.55), OAK],
			[&"picture", Vector3(-5.07, LOW + 1.65, 2.5), 90.0, Vector3(1.2, 0.8, 0), P.NAVY],
			[&"picture", Vector3(5.07, LOW + 1.6, 1.7), -90.0, Vector3(0.7, 0.55, 0), P.BRICK],
			[&"pot_plant", Vector3(-4.75, LOW, 3.98), 0.0, NONE, P.SKY],
			[&"curtains", Vector3(-2.825, 0.9, 4.27), 180.0, Vector3(1.45, 1.35, 0), P.BRICK],
			[&"curtains", Vector3(2.825, 0.9, 4.27), 180.0, Vector3(1.45, 1.35, 0), P.BRICK],
			# The back kitchen.
			[&"round_table", Vector3(-1.4, LOW, -2.6), 0.0, NONE, OAK],
			[&"chair", Vector3(-1.4, LOW, -3.4), 0.0, NONE, OAK],
			[&"chair", Vector3(-1.3, LOW, -1.75), 190.0, NONE, OAK],
			# Upstairs, a letter left half written.
			[&"desk", Vector3(0.0, UP, 3.92), 180.0, Vector3(1.2, 0.74, 0.6), OAK],
			[&"chair", Vector3(0.1, UP, 3.2), 10.0, NONE, OAK],
			[&"rug", Vector3(0.3, UP, 1.9), 0.0, Vector3(2.8, 0, 1.6), P.NAVY],
			[&"stool", Vector3(-3.75, UP, 3.9), 0.0, NONE, OAK],
			[&"curtains", Vector3(-2.825, 4.15, 4.27), 180.0, Vector3(1.45, 1.35, 0), P.MUSTARD],
			[&"curtains", Vector3(2.825, 4.15, 4.27), 180.0, Vector3(1.45, 1.35, 0), P.MUSTARD],
			[&"bookcase", Vector3(0.45, UP, -4.12), 0.0, Vector3(1.3, 1.9, 0.28), WALNUT],
			[&"sofa", Vector3(4.4, UP, -3.68), -45.0, Vector3(1.0, 0, 0), P.GREEN],
			[&"rug", Vector3(3.6, UP, -2.7), 45.0, Vector3(1.7, 0, 1.2), P.BRICK],
			[&"picture", Vector3(5.07, UP + 1.55, -1.45), -90.0, Vector3(0.7, 0.55, 0), P.GREEN],
		],
		"barriers": [[&"rack", Vector3(1.9, UP, -1.9), 90.0, Vector3(1.5, 1.25, 0.5), P.TIMBER_LIGHT]],
	}
