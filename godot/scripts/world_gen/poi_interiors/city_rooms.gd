extends RefCounted
## What stands inside the buildings of Kelp Bay City, in the same terms as room_plans.gd and in the
## frames that poi_kit_city.gd draws them in: front to +z, floor at y = 0.
##
## Each kind of building holds what it would: medicine in the hospital, guns behind the police's
## two walls, food at the hotel. That is the reason to pick one over another.

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const NONE := Vector3.ZERO
const OAK := Color("b07a45")
const WALNUT := Color("7a5233")
const SHEER := Color("cfe3dc")

## As room_plans.gd's SHELLS: [pad, x, z, yaw, floor over the pad, plan].
const SHELLS: Array[Array] = [
	[&"kelp_bay_city", -43.0, -61.0, 0.0, City.KERB, &"city_hospital"],
	[&"kelp_bay_city", 55.0, -55.0, 0.0, City.KERB, &"city_bank"],
	[&"kelp_bay_city", 26.0, -58.0, -90.0, City.KERB, &"city_offices"],
	[&"kelp_bay_city", 114.0, -43.0, -90.0, City.KERB, &"city_department"],
	[&"kelp_bay_city", 43.0, -113.0, 0.0, City.KERB, &"city_police"],
	[&"kelp_bay_city", -26.0, -112.0, 0.0, City.KERB, &"city_flats"],
	[&"kelp_bay_city", -59.0, -112.0, 0.0, City.KERB, &"city_flats"],
	[&"kelp_bay_city", -108.0, 27.0, 90.0, City.KERB, &"city_flats"],
	[&"kelp_bay_city", -27.0, 112.0, 180.0, City.KERB, &"city_hotel"],
	[&"kelp_bay_city", 60.0, 112.0, 180.0, City.KERB, &"city_fire"],
	[&"kelp_bay_city", 106.0, 18.5, -90.0, City.KERB, &"city_pharmacy"],
	[&"kelp_bay_city", 106.0, 34.0, -90.0, City.KERB, &"city_hardware"],
	[&"kelp_bay_city", 106.0, 65.0, -90.0, City.KERB, &"city_grocer"],
	[&"kelp_bay_city", -107.0, 52.0, 90.0, City.KERB, &"city_guns"],
	[&"kelp_bay_city", -107.0, 67.5, 90.0, City.KERB, &"city_grocer"],
	[&"kelp_bay_city", -60.0, 106.0, 180.0, City.KERB, &"diner"],
	[&"kelp_bay_city", 29.0, 109.0, 180.0, City.KERB, &"gas_station"],
]


## An empty plan for a name that is not one of the city's.
static func plan_of(what: StringName) -> Dictionary:
	match what:
		&"city_hospital": return _hospital()
		&"city_bank": return _bank()
		&"city_offices": return _offices()
		&"city_department": return _department()
		&"city_police": return _police()
		&"city_flats": return _flats()
		&"city_hotel": return _hotel()
		&"city_fire": return _fire()
		&"city_pharmacy": return _store([[&"med_cabinet", Vector3(-5.6, 1.05, -7.57), 0.0], [&"med_cart", Vector3(-3.6, 0, -7.4), 0.0], [&"med_cabinet", Vector3(-1.6, 1.05, -7.57), 0.0], [&"supply_crate", Vector3(0.6, 0, -7.25), 0.0, P.TEAL]])
		&"city_hardware": return _store([[&"tool_chest", Vector3(-5.6, 0, -7.4), 0.0], [&"parts_crate", Vector3(-3.6, 0, -7.35), 0.0], [&"tool_chest", Vector3(-1.6, 0, -7.4), 0.0], [&"supply_crate", Vector3(0.6, 0, -7.25), 0.0]])
		&"city_grocer": return _store([[&"pantry", Vector3(-5.8, 0, -7.4), 0.0], [&"cooler", Vector3(-4.0, 0, -7.33), 0.0], [&"pantry", Vector3(-2.2, 0, -7.4), 0.0], [&"cooler", Vector3(-0.4, 0, -7.33), 0.0]])
		&"city_guns": return _store([[&"armory_case", Vector3(-5.6, 0, -7.4), 0.0], [&"gear_locker", Vector3(-3.8, 0, -7.4), 0.0], [&"armory_case", Vector3(-1.9, 0, -7.4), 0.0], [&"tool_chest", Vector3(0.3, 0, -7.4), 0.0]])
	return {}


static func _circuit(zone: AABB, lights: Array, switches: Array, tint := Fixture.COLD, reach := 9.0, energy := 1.3) -> Dictionary:
	return {"zone": zone, "lights": lights, "switches": switches, "reach": reach, "energy": energy, "tint": tint}


# 54 by 18, five rooms along the back of both floors.
static func _hospital() -> Dictionary:
	var boxes: Array[Array] = []
	var furniture: Array[Array] = []
	for y: float in [0.0, City.WARD]:
		boxes.append_array([[&"med_cabinet", Vector3(-24.9, y + 1.05, -8.57), 0.0], [&"med_cabinet", Vector3(-13.4, y + 1.05, -8.57), 0.0],
			[&"med_cart", Vector3(-10.6, y, -8.4), 0.0], [&"med_cabinet", Vector3(2.2, y + 1.05, -8.57), 0.0], [&"med_cart", Vector3(7.6, y, -8.4), 0.0],
			[&"med_cabinet", Vector3(13.5, y + 1.05, -8.57), 0.0], [&"gear_locker", Vector3(25.4, y, -8.4), 0.0, P.TEAL]])
		for x: float in [-19.2, -15.9, 4.8, 11.2, 16.0, 21.6]:
			furniture.append([&"bed", Vector3(x, y, -7.6), 0.0, NONE, P.TEAL if int(x) % 2 else P.SKY])
	boxes.append([&"supply_crate", Vector3(23.4, 0, 8.25), 180.0, P.TEAL])
	boxes.append([&"supply_crate", Vector3(20.4, City.WARD, -8.25), 0.0, P.TEAL])
	for x: float in [-21.2, -8.0, -2.0, 6.5]:
		furniture.append([&"bed", Vector3(x, City.WARD, 7.6), 180.0, NONE, P.SKY])
	furniture.append([&"desk", Vector3(-14.0, 0, 3.6), 0.0, Vector3(4.6, 1.02, 0.7), P.TEAL])
	furniture.append([&"desk", Vector3(8.0, City.WARD, 1.0), 0.0, Vector3(3.6, 1.02, 0.7), P.TEAL])
	for y: float in [0.0, City.WARD]:
		furniture.append_array([[&"drip", Vector3(-18.4, y, -8.3), 0.0, NONE, NONE], [&"drip", Vector3(5.6, y, -8.3), 0.0, NONE, NONE], [&"drip", Vector3(16.8, y, -8.3), 0.0, NONE, NONE],
			[&"screen", Vector3(6.1, y, -6.9), 90.0, Vector3(1.8, 0, 0), SHEER], [&"screen", Vector3(14.9, y, -6.9), 90.0, Vector3(1.8, 0, 0), SHEER],
			[&"eye_chart", Vector3(-17.47, y + 1.6, -4.0), 90.0, NONE, NONE], [&"picture", Vector3(8.0, y + 1.65, -1.27), 0.0, Vector3(1.2, 0.8, 0), P.TEAL]])
	furniture.append_array([[&"drip", Vector3(-7.2, City.WARD, 8.3), 0.0, NONE, NONE], [&"drip", Vector3(7.3, City.WARD, 8.3), 0.0, NONE, NONE], [&"screen", Vector3(-5.0, City.WARD, 7.4), 90.0, Vector3(1.8, 0, 0), SHEER],
		# The front hall: seats under the windows, and somebody's chair behind the desk.
		[&"seats", Vector3(-21.2, 0, 8.3), 180.0, Vector3(2.7, 0, 0), P.TEAL], [&"seats", Vector3(-6.8, 0, 8.3), 180.0, Vector3(2.7, 0, 0), P.TEAL], [&"seats", Vector3(2.0, 0, 8.3), 180.0, Vector3(3.24, 0, 0), P.TEAL],
		[&"chair", Vector3(-14.0, 0, 2.5), 0.0, NONE, OAK], [&"notices", Vector3(-17.4, 1.6, -1.27), 0.0, Vector3(1.7, 1.0, 0), NONE], [&"picture", Vector3(18.0, 1.65, -1.27), 0.0, Vector3(1.2, 0.8, 0), P.NAVY],
		[&"pot_plant", Vector3(-25.9, 0, 8.1), 0.0, NONE, P.NAVY], [&"pot_plant", Vector3(-11.6, 0, 8.2), 0.0, NONE, P.NAVY], [&"pot_plant", Vector3(5.2, 0, 8.2), 0.0, NONE, P.NAVY],
		# The emergency wing: two beds behind a screen, and the waiting room.
		[&"bed", Vector3(3.4, 0, 10.6), 0.0, NONE, P.SKY], [&"bed", Vector3(6.4, 0, 10.6), 0.0, NONE, P.SKY], [&"screen", Vector3(4.9, 0, 10.8), 90.0, Vector3(1.8, 0, 0), SHEER], [&"drip", Vector3(4.2, 0, 9.8), 0.0, NONE, NONE],
		[&"seats", Vector3(20.0, 0, 20.6), 0.0, Vector3(2.7, 0, 0), P.NAVY], [&"seats", Vector3(20.0, 0, 20.0), 180.0, Vector3(2.7, 0, 0), P.NAVY], [&"seats", Vector3(24.35, 0, 13.0), -90.0, Vector3(2.7, 0, 0), P.NAVY],
		[&"pot_plant", Vector3(24.2, 0, 25.3), 0.0, NONE, P.NAVY], [&"pot_plant", Vector3(1.8, 0, 25.3), 0.0, NONE, P.NAVY]])
	var low := City.WARD - City.DECK - 0.04
	var high := City.WARD * 2.0 - 0.04
	return {"boxes": boxes, "furniture": furniture, "barriers": [
			[&"rack", Vector3(-22.0, 0, 1.6), 20.0, Vector3(1.8, 1.25, 0.5), P.STEEL], [&"rack", Vector3(16.0, City.WARD, 0.6), 80.0, Vector3(1.8, 1.25, 0.5), P.STEEL]],
		"circuits": [
			_circuit(AABB(Vector3(-27, -0.4, -9), Vector3(54, 4.5, 18)), [Vector3(-20, low, 2), Vector3(-6, low, 2), Vector3(8, low, 2), Vector3(-13, low, -5), Vector3(5, low, -5), Vector3(22, low, -5)], [[Vector3(-20.4, 1.25, -1.28), 0.0]], Fixture.COLD, 10.0),
			_circuit(AABB(Vector3(-27, 4.15, -9), Vector3(54, 4.7, 18)), [Vector3(-20, high, 1), Vector3(-6, high, 1), Vector3(10, high, 1), Vector3(-13, high, -5), Vector3(5, high, -5), Vector3(22, high, -5)], [[Vector3(-20.4, City.WARD + 1.25, -1.28), 0.0]], Fixture.COLD, 10.0)]}


# 26 square. The vault is behind the counters.
static func _bank() -> Dictionary:
	return {"boxes": [[&"armory_case", Vector3(-2.2, 0, -12.4), 0.0], [&"supply_crate", Vector3(0.0, 0, -12.25), 0.0, P.STEEL_DARK], [&"armory_case", Vector3(2.2, 0, -12.4), 0.0],
			[&"gear_locker", Vector3(-9.0, 0, -12.4), 0.0], [&"tool_chest", Vector3(9.0, 0, -12.4), 0.0, P.NAVY]],
		"furniture": [[&"desk", Vector3(-9.6, 0, 3.6), 90.0, Vector3(2.2, 0.9, 0.9), P.TIMBER], [&"desk", Vector3(9.6, 0, 3.6), -90.0, Vector3(2.2, 0.9, 0.9), P.TIMBER],
			[&"chair", Vector3(-10.7, 0, 3.6), 90.0, NONE, WALNUT], [&"chair", Vector3(-8.5, 0, 3.6), -90.0, NONE, WALNUT], [&"chair", Vector3(10.7, 0, 3.6), -90.0, NONE, WALNUT], [&"chair", Vector3(8.5, 0, 3.6), 90.0, NONE, WALNUT],
			[&"sofa", Vector3(-7.7, 0, 12.1), 180.0, Vector3(1.8, 0, 0), P.NAVY], [&"sofa", Vector3(7.7, 0, 12.1), 180.0, Vector3(1.8, 0, 0), P.NAVY], [&"low_table", Vector3(-7.7, 0, 10.9), 0.0, Vector3(1.1, 0.42, 0.6), WALNUT], [&"low_table", Vector3(7.7, 0, 10.9), 0.0, Vector3(1.1, 0.42, 0.6), WALNUT],
			[&"pot_plant", Vector3(-12.1, 0, 12.1), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(12.1, 0, 12.1), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(-3.7, 0, 12.2), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(3.7, 0, 12.2), 0.0, NONE, P.BRICK]],
		"barriers": [[&"rack", Vector3(3.4, 0, 1.0), 15.0, Vector3(1.8, 1.25, 0.5), P.TIMBER]],
		"circuits": [_circuit(AABB(Vector3(-13, -0.4, -13), Vector3(26, 8, 26)), [Vector3(-6, 7.16, 2), Vector3(6, 7.16, 2), Vector3(0, 3.76, -9.8)], [[Vector3(-3.4, 1.25, -6.65), 0.0]], Fixture.WARM, 13.0, 1.6)]}


# 22 by 20, two rooms behind the hall.
static func _offices() -> Dictionary:
	return {"boxes": [[&"gear_locker", Vector3(-9.4, 0, -9.4), 0.0], [&"supply_crate", Vector3(-6.4, 0, -9.25), 0.0], [&"tool_chest", Vector3(2.4, 0, -9.4), 0.0, P.NAVY], [&"pantry", Vector3(9.4, 0, -9.4), 0.0]],
		"furniture": [[&"desk", Vector3(-4.6, 0, -6.2), 0.0, Vector3(2.0, 0.86, 0.9), P.TIMBER], [&"desk", Vector3(4.4, 0, -6.2), 0.0, Vector3(2.0, 0.86, 0.9), P.TIMBER],
			[&"chair", Vector3(-4.6, 0, -7.2), 0.0, NONE, OAK], [&"chair", Vector3(4.4, 0, -7.2), 0.0, NONE, OAK], [&"chair", Vector3(-4.0, 0, -0.7), 0.0, NONE, OAK],
			[&"rug", Vector3(8.4, 0, 4.2), 90.0, Vector3(3.2, 0, 2.6), P.TEAL], [&"sofa", Vector3(10.1, 0, 4.2), -90.0, Vector3(1.8, 0, 0), P.NAVY], [&"sofa", Vector3(8.4, 0, 6.8), 180.0, Vector3(1.8, 0, 0), P.NAVY], [&"low_table", Vector3(8.6, 0, 4.4), 90.0, Vector3(1.1, 0.42, 0.6), OAK],
			[&"pot_plant", Vector3(10.2, 0, 9.1), 0.0, NONE, P.SKY], [&"pot_plant", Vector3(-10.2, 0, 9.1), 0.0, NONE, P.SKY], [&"picture", Vector3(8.7, 1.65, -2.87), 0.0, Vector3(1.2, 0.8, 0), P.NAVY], [&"picture", Vector3(-8.6, 1.65, -2.87), 0.0, Vector3(1.2, 0.8, 0), P.BRICK]],
		"barriers": [[&"rack", Vector3(4.6, 0, 3.0), 60.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"circuits": [_circuit(AABB(Vector3(-11, -0.4, -10), Vector3(22, 5, 20)), [Vector3(-5, 4.44, 3), Vector3(5, 4.44, 3), Vector3(-5, 4.44, -6), Vector3(5, 4.44, -6)], [[Vector3(-1.6, 1.25, -2.88), 0.0]])]}


# 58 by 32 on two floors, stockrooms along the back of the lower one.
static func _department() -> Dictionary:
	var up := City.GALLERY
	return {"boxes": [[&"supply_crate", Vector3(-26.4, 0, -15.25), 0.0], [&"parts_crate", Vector3(-23.0, 0, -15.35), 0.0], [&"tool_chest", Vector3(-9.0, 0, -15.4), 0.0], [&"supply_crate", Vector3(-3.0, 0, -15.25), 0.0],
			[&"pantry", Vector3(3.0, 0, -15.4), 0.0], [&"cooler", Vector3(6.0, 0, -15.33), 0.0], [&"supply_crate", Vector3(26.4, 0, -15.25), 0.0, P.ORANGE],
			[&"gear_locker", Vector3(-22.0, up, -15.4), 0.0], [&"gear_locker", Vector3(-21.2, up, -15.4), 0.0], [&"supply_crate", Vector3(-12.0, up, -15.25), 0.0], [&"parts_crate", Vector3(12.0, up, -15.35), 0.0], [&"armory_case", Vector3(22.0, up, -15.4), 0.0]],
		"furniture": [[&"desk", Vector3(-6.0, up, 9.0), 0.0, Vector3(3.6, 1.0, 0.7), P.BRICK_DARK], [&"desk", Vector3(6.0, up, 9.0), 0.0, Vector3(3.6, 1.0, 0.7), P.BRICK_DARK]],
		"barriers": [[&"rack", Vector3(-10.0, 0, 7.6), 30.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT], [&"rack", Vector3(18.0, up, 7.0), -20.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"circuits": [
			_circuit(AABB(Vector3(-29, -0.4, -16), Vector3(58, 4.9, 32)), [Vector3(-20, 4.46, 3), Vector3(20, 4.46, 3), Vector3(-14, 4.46, -13.6), Vector3(14, 4.46, -13.6), Vector3(0, 4.46, 9)], [[Vector3(-17.0, 1.25, -11.48), 0.0]], Fixture.WARM, 12.0),
			_circuit(AABB(Vector3(-29, 4.55, -16), Vector3(58, 5.1, 32)), [Vector3(-20, 9.44, 0), Vector3(20, 9.44, 0), Vector3(0, 9.44, 9), Vector3(0, 9.44, -11)], [[Vector3(0.0, up + 1.25, 15.68), 180.0]], Fixture.WARM, 12.0)]}


# 40 by 24. The armory is at the back on the right, past the lockers.
static func _police() -> Dictionary:
	return {"boxes": [[&"armory_case", Vector3(7.4, 0, -11.4), 0.0], [&"armory_case", Vector3(9.4, 0, -11.4), 0.0], [&"armory_case", Vector3(11.4, 0, -11.4), 0.0],
			[&"gear_locker", Vector3(14.0, 0, -11.4), 0.0], [&"gear_locker", Vector3(14.8, 0, -11.4), 0.0], [&"supply_crate", Vector3(18.0, 0, -11.25), 0.0, P.NAVY],
			[&"gear_locker", Vector3(19.4, 0, -3.4), -90.0], [&"gear_locker", Vector3(19.4, 0, -2.6), -90.0], [&"tool_chest", Vector3(19.4, 0, -1.2), -90.0, P.NAVY],
			[&"med_cabinet", Vector3(-19.57, 1.05, -2.6), 90.0], [&"supply_crate", Vector3(-19.2, 0, 4.0), 90.0]],
		"furniture": [[&"desk", Vector3(-12.0, 0, 6.0), 0.0, Vector3(2.0, 0.86, 0.9), P.NAVY], [&"desk", Vector3(12.0, 0, 6.0), 0.0, Vector3(2.0, 0.86, 0.9), P.NAVY], [&"plaque", Vector3(-2.0, 2.9, -11.68), 0.0, NONE, P.MUSTARD],
			[&"chair", Vector3(-12.0, 0, 5.0), 0.0, NONE, OAK], [&"chair", Vector3(-12.0, 0, 7.1), 180.0, NONE, OAK], [&"chair", Vector3(12.0, 0, 5.0), 0.0, NONE, OAK], [&"chair", Vector3(12.0, 0, 7.1), 180.0, NONE, OAK],
			[&"seats", Vector3(-7.7, 0, 11.3), 180.0, Vector3(2.16, 0, 0), P.NAVY], [&"seats", Vector3(7.7, 0, 11.3), 180.0, Vector3(2.16, 0, 0), P.NAVY], [&"pot_plant", Vector3(-2.7, 0, 11.2), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(18.9, 0, 11.0), 0.0, NONE, P.BRICK],
			[&"notices", Vector3(-13.6, 1.6, 1.13), 0.0, Vector3(1.7, 1.0, 0), NONE], [&"notices", Vector3(14.0, 1.6, 1.13), 0.0, Vector3(1.7, 1.0, 0), NONE], [&"bookcase", Vector3(-17.6, 0, 1.28), 0.0, Vector3(1.2, 1.9, 0.28), WALNUT]],
		"barriers": [[&"rack", Vector3(3.6, 0, -3.4), 75.0, Vector3(1.8, 1.25, 0.5), P.STEEL_DARK]],
		"circuits": [_circuit(AABB(Vector3(-20, -0.4, -12), Vector3(40, 4.8, 24)), [Vector3(-12, 4.24, 5), Vector3(0, 4.24, 5), Vector3(12, 4.24, 5), Vector3(-12, 4.24, -3), Vector3(12, 4.24, -8.4), Vector3(0, 4.24, -5)], [[Vector3(6.6, 1.25, 1.12), 0.0]], Fixture.COLD, 10.0)]}


# 27 by 17.
static func _flats() -> Dictionary:
	return {"boxes": [[&"pantry", Vector3(-11.6, 0, -7.9), 0.0], [&"cooler", Vector3(-9.2, 0, -7.83), 0.0], [&"gear_locker", Vector3(-3.4, 0, -7.9), 0.0], [&"tool_chest", Vector3(4.4, 0, -7.9), 0.0], [&"parts_crate", Vector3(12.2, 0, -7.85), 0.0]],
		"furniture": [[&"bunk", Vector3(-6.2, 0, -7.0), 0.0, NONE, P.NAVY], [&"desk", Vector3(-4.0, 0, 2.4), 0.0, Vector3(2.4, 1.0, 0.7), P.TIMBER],
			[&"sofa", Vector3(12.6, 0, 3.6), -90.0, Vector3(1.8, 0, 0), P.GREEN], [&"low_table", Vector3(11.2, 0, 3.6), 90.0, Vector3(1.1, 0.42, 0.6), OAK], [&"pot_plant", Vector3(12.7, 0, 7.9), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(-12.7, 0, 7.9), 0.0, NONE, P.BRICK]],
		"barriers": [[&"rack", Vector3(4.6, 0, 2.6), 25.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"circuits": [_circuit(AABB(Vector3(-13.5, -0.4, -8.5), Vector3(27, 4.6, 17)), [Vector3(-7, 4.04, 3.4), Vector3(7, 4.04, 3.4), Vector3(-6, 4.04, -4.4), Vector3(7, 4.04, -4.4)], [[Vector3(0.0, 1.25, -0.48), 0.0]], Fixture.WARM)]}


# 30 by 20, the kitchen and the office behind the desk.
static func _hotel() -> Dictionary:
	return {"boxes": [[&"pantry", Vector3(-13.6, 0, -9.4), 0.0], [&"cooler", Vector3(-11.6, 0, -9.33), 0.0], [&"pantry", Vector3(-6.0, 0, -9.4), 0.0], [&"cooler", Vector3(-3.6, 0, -9.33), 0.0], [&"supply_crate", Vector3(4.0, 0, -9.25), 0.0], [&"tool_chest", Vector3(13.6, 0, -9.4), 0.0]],
		"furniture": [[&"desk", Vector3(-7.0, 0, -6.4), 0.0, Vector3(3.4, 0.92, 0.9), P.STEEL],
			[&"rug", Vector3(0, 0, 5.4), 0.0, Vector3(3.2, 0, 6.4), P.NAVY], [&"sofa", Vector3(-14.1, 0, 6.2), 90.0, Vector3(1.8, 0, 0), P.GREEN], [&"sofa", Vector3(-11.6, 0, 8.6), 180.0, Vector3(1.8, 0, 0), P.GREEN], [&"low_table", Vector3(-12.0, 0, 6.2), 90.0, Vector3(1.1, 0.42, 0.6), WALNUT],
			[&"bookcase", Vector3(-14.5, 0, 2.4), 90.0, Vector3(1.3, 1.9, 0.28), WALNUT], [&"round_table", Vector3(10.6, 0, 6.6), 0.0, NONE, WALNUT], [&"chair", Vector3(9.7, 0, 6.6), 80.0, NONE, WALNUT], [&"chair", Vector3(11.5, 0, 6.5), -100.0, NONE, WALNUT], [&"chair", Vector3(-5.0, 0, -2.2), 0.0, NONE, WALNUT],
			[&"picture", Vector3(11.4, 1.7, -3.47), 0.0, Vector3(1.2, 0.8, 0), P.BRICK], [&"picture", Vector3(-12.6, 1.7, -3.47), 0.0, Vector3(1.2, 0.8, 0), P.NAVY], [&"pot_plant", Vector3(-2.4, 0, 9.1), 0.0, NONE, P.MUSTARD], [&"pot_plant", Vector3(2.4, 0, 9.1), 0.0, NONE, P.MUSTARD], [&"pot_plant", Vector3(14.1, 0, 9.1), 0.0, NONE, P.MUSTARD]],
		"barriers": [[&"rack", Vector3(2.6, 0, 1.0), 40.0, Vector3(1.8, 1.25, 0.5), P.TIMBER]],
		"circuits": [_circuit(AABB(Vector3(-15, -0.4, -10), Vector3(30, 5.4, 20)), [Vector3(-9, 4.84, 3), Vector3(9, 4.84, 3), Vector3(-7, 4.84, -6.6), Vector3(8, 4.84, -6.6)], [[Vector3(-2.0, 1.25, -3.48), 0.0]], Fixture.WARM, 10.0, 1.5)]}


# 26 by 20: the engine bays, and rooms down the right side.
static func _fire() -> Dictionary:
	return {"boxes": [[&"tool_chest", Vector3(-12.0, 0, -9.4), 0.0], [&"tool_chest", Vector3(-4.6, 0, -9.4), 0.0], [&"parts_crate", Vector3(-1.6, 0, -9.35), 0.0, P.RED],
			[&"gear_locker", Vector3(4.2, 0, -9.4), 0.0, P.RED], [&"gear_locker", Vector3(5.0, 0, -9.4), 0.0, P.RED], [&"gear_locker", Vector3(5.8, 0, -9.4), 0.0, P.RED], [&"med_cabinet", Vector3(8.0, 1.05, -9.57), 0.0], [&"supply_crate", Vector3(11.4, 0, -9.25), 0.0, P.RED]],
		"furniture": [[&"bunk", Vector3(12.0, 0, -5.0), 0.0, NONE, P.RED], [&"desk", Vector3(9.6, 0, 2.6), 0.0, Vector3(2.2, 0.86, 0.9), P.TIMBER]],
		"barriers": [],
		"circuits": [_circuit(AABB(Vector3(-13, -0.4, -10), Vector3(26, 5.8, 20)), [Vector3(-8, 5.24, 3), Vector3(-1.4, 5.24, 3), Vector3(-5, 5.24, -6), Vector3(8, 5.24, 4), Vector3(8, 5.24, -6)], [[Vector3(2.88, 1.25, -2.6), -90.0]], Fixture.COLD, 10.0, 1.5)]}


# 14.8 by 16: a stockroom behind the counter. Its back door is at x = 4.4.
static func _store(boxes: Array) -> Dictionary:
	return {"boxes": boxes, "furniture": [], "barriers": [[&"rack", Vector3(3.4, 0, 4.4), 15.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"circuits": [_circuit(AABB(Vector3(-7.4, -0.4, -8), Vector3(14.8, 4.7, 16)), [Vector3(-3.4, 4.14, 2.6), Vector3(3.4, 4.14, 2.6), Vector3(0, 4.14, -5.6)], [[Vector3(1.6, 1.25, -3.48), 0.0]])]}
