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
			# An examining room, with somewhere to wash and the films of whoever was last.
			[&"office_desk", Vector3(-25.2, y, -2.7), 0.0, Vector3(1.4, 0.75, 0.7), P.CREAM], [&"task_chair", Vector3(-25.2, y, -3.6), 0.0, NONE, P.TEAL], [&"basin", Vector3(-18.6, y + 0.85, -1.5), 180.0, NONE, NONE], [&"xray", Vector3(-17.7, y + 1.6, -3.2), -90.0, NONE, NONE], [&"chair", Vector3(-23.4, y, -8.2), 0.0, NONE, OAK],
			# What stood round the beds.
			[&"vitals", Vector3(-20.3, y, -8.3), 0.0, NONE, NONE], [&"vitals", Vector3(-14.8, y, -8.3), 0.0, NONE, NONE], [&"vitals", Vector3(3.7, y, -8.3), 0.0, NONE, NONE], [&"vitals", Vector3(10.1, y, -8.3), 0.0, NONE, NONE], [&"vitals", Vector3(22.8, y, -8.3), 0.0, NONE, NONE], [&"overbed", Vector3(-14.7, y, -6.7), 90.0, NONE, NONE], [&"overbed", Vector3(3.6, y, -6.6), 90.0, NONE, NONE], [&"overbed", Vector3(12.4, y, -6.7), 90.0, NONE, NONE], [&"chair", Vector3(-20.6, y, -6.6), -30.0, NONE, P.TEAL], [&"chair", Vector3(17.3, y, -6.6), -30.0, NONE, P.TEAL], [&"basin", Vector3(-10.0, y + 0.85, -1.5), 180.0, NONE, NONE], [&"basin", Vector3(7.8, y + 0.85, -1.5), 180.0, NONE, NONE], [&"basin", Vector3(16.4, y + 0.85, -1.5), 180.0, NONE, NONE],
			[&"eye_chart", Vector3(-17.47, y + 1.6, -4.0), 90.0, NONE, NONE], [&"picture", Vector3(8.0, y + 1.65, -1.27), 0.0, Vector3(1.2, 0.8, 0), P.TEAL]])
	furniture.append_array([[&"drip", Vector3(-7.2, City.WARD, 8.3), 0.0, NONE, NONE], [&"drip", Vector3(7.3, City.WARD, 8.3), 0.0, NONE, NONE], [&"screen", Vector3(-5.0, City.WARD, 7.4), 90.0, Vector3(1.8, 0, 0), SHEER],
		# The front hall: seats under the windows, and somebody's chair behind the desk.
		[&"seats", Vector3(-21.2, 0, 8.3), 180.0, Vector3(2.7, 0, 0), P.TEAL], [&"seats", Vector3(-6.8, 0, 8.3), 180.0, Vector3(2.7, 0, 0), P.TEAL], [&"seats", Vector3(2.0, 0, 8.3), 180.0, Vector3(3.24, 0, 0), P.TEAL],
		[&"chair", Vector3(-14.0, 0, 2.5), 0.0, NONE, OAK], [&"notices", Vector3(-17.4, 1.6, -1.27), 0.0, Vector3(1.7, 1.0, 0), NONE], [&"picture", Vector3(18.0, 1.65, -1.27), 0.0, Vector3(1.2, 0.8, 0), P.NAVY],
		[&"pot_plant", Vector3(-25.9, 0, 8.1), 0.0, NONE, P.NAVY], [&"pot_plant", Vector3(-11.6, 0, 8.2), 0.0, NONE, P.NAVY], [&"pot_plant", Vector3(5.2, 0, 8.2), 0.0, NONE, P.NAVY],
		# Left in the hall when it got too much: beds on wheels, and more people waiting than seats.
		[&"bed", Vector3(9.4, 0, 2.6), 78.0, NONE, P.SKY], [&"drip", Vector3(8.2, 0, 3.5), 0.0, NONE, NONE], [&"bed", Vector3(17.3, 0, 0.6), 95.0, NONE, P.TEAL], [&"wheelchair", Vector3(-9.6, 0, 0.6), 140.0, NONE, P.NAVY], [&"wheelchair", Vector3(6.3, 0, 6.6), -70.0, NONE, P.NAVY], [&"seats", Vector3(-3.4, 0, 4.5), 0.0, Vector3(2.7, 0, 0), P.TEAL], [&"seats", Vector3(-3.4, 0, 3.85), 180.0, Vector3(2.7, 0, 0), P.TEAL], [&"seats", Vector3(2.4, 0, 4.5), 0.0, Vector3(2.7, 0, 0), P.TEAL], [&"seats", Vector3(2.4, 0, 3.85), 180.0, Vector3(2.7, 0, 0), P.TEAL], [&"office_desk", Vector3(-24.4, 0, 3.6), 90.0, Vector3(1.5, 0.75, 0.75), P.CREAM], [&"task_chair", Vector3(-25.4, 0, 3.6), 90.0, NONE, P.TEAL],
		# Upstairs the ward took in more than it had room for, and the nurses had a corner of their own.
		[&"bed", Vector3(-24.6, City.WARD, 7.6), 180.0, NONE, P.TEAL], [&"bed", Vector3(-13.0, City.WARD, 7.6), 180.0, NONE, P.SKY], [&"bed", Vector3(10.6, City.WARD, 7.6), 180.0, NONE, P.TEAL], [&"vitals", Vector3(-22.4, City.WARD, 8.2), 180.0, NONE, NONE], [&"vitals", Vector3(-11.7, City.WARD, 8.2), 180.0, NONE, NONE], [&"vitals", Vector3(9.3, City.WARD, 8.2), 180.0, NONE, NONE], [&"screen", Vector3(-10.4, City.WARD, 7.4), 90.0, Vector3(1.8, 0, 0), SHEER], [&"overbed", Vector3(-6.6, City.WARD, 6.6), 90.0, NONE, NONE], [&"wheelchair", Vector3(-15.8, City.WARD, 1.2), 60.0, NONE, P.NAVY], [&"task_chair", Vector3(8.0, City.WARD, -0.1), 0.0, NONE, P.TEAL], [&"round_table", Vector3(23.2, City.WARD, 5.4), 0.0, NONE, OAK], [&"chair", Vector3(22.2, City.WARD, 5.4), 85.0, NONE, OAK], [&"chair", Vector3(23.4, City.WARD, 6.4), 175.0, NONE, OAK], [&"sofa", Vector3(25.9, City.WARD, 4.6), -90.0, Vector3(1.8, 0, 0), P.TEAL],
		# And by the emergency doors.
		[&"vitals", Vector3(2.2, 0, 9.9), 0.0, NONE, NONE], [&"vitals", Vector3(7.5, 0, 9.9), 0.0, NONE, NONE], [&"bed", Vector3(15.4, 0, 21.0), 65.0, NONE, P.SKY], [&"wheelchair", Vector3(9.6, 0, 20.6), 20.0, NONE, P.NAVY], [&"wheelchair", Vector3(22.4, 0, 10.4), -120.0, NONE, P.NAVY], [&"task_chair", Vector3(6.4, 0, 15.4), 0.0, NONE, P.TEAL], [&"overbed", Vector3(2.3, 0, 12.4), 90.0, NONE, NONE],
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
		"furniture": [# Ropes to queue between, somewhere to fill in a slip, and the clerks' own chairs.
		[&"queue", Vector3(-3.0, 0, -1.2), 0.0, Vector3(4.5, 0, 0), P.BRICK], [&"queue", Vector3(-3.0, 0, 0.3), 0.0, Vector3(4.5, 0, 0), P.BRICK], [&"table", Vector3(0, 0, 5.6), 0.0, Vector3(1.8, 1.02, 0.6), WALNUT], [&"rug", Vector3(0, 0, 9.6), 0.0, Vector3(4.4, 0, 3.2), P.NAVY], [&"task_chair", Vector3(-7.6, 0, -5.0), 10.0, NONE, P.NAVY], [&"task_chair", Vector3(-3.4, 0, -5.1), -25.0, NONE, P.NAVY], [&"task_chair", Vector3(4.6, 0, -5.0), 0.0, NONE, P.NAVY], [&"task_chair", Vector3(6.4, 0, -5.1), 30.0, NONE, P.NAVY],
		# The two back offices, one on each side of the vault.
		[&"office_desk", Vector3(-9.6, 0, -8.6), 0.0, Vector3(1.7, 0.75, 0.8), WALNUT], [&"task_chair", Vector3(-9.6, 0, -9.6), 0.0, NONE, P.NAVY], [&"chair", Vector3(-9.4, 0, -7.4), 180.0, NONE, WALNUT], [&"bookcase", Vector3(-12.55, 0, -9.4), 90.0, Vector3(1.6, 1.9, 0.28), WALNUT], [&"bookcase", Vector3(-12.55, 0, -6.6), 90.0, Vector3(1.6, 1.9, 0.28), WALNUT], [&"office_desk", Vector3(9.6, 0, -8.2), 0.0, Vector3(1.7, 0.75, 0.8), WALNUT], [&"task_chair", Vector3(9.6, 0, -9.2), 0.0, NONE, P.NAVY], [&"chair", Vector3(9.8, 0, -7.0), 180.0, NONE, WALNUT], [&"bookcase", Vector3(12.55, 0, -9.0), -90.0, Vector3(1.6, 1.9, 0.28), WALNUT], [&"whiteboard", Vector3(12.7, 1.6, -6.0), -90.0, Vector3(1.6, 1.0, 0), NONE],
		# Where a loan was talked over.
		[&"desk", Vector3(-9.6, 0, 3.6), 90.0, Vector3(2.2, 0.9, 0.9), P.TIMBER], [&"desk", Vector3(9.6, 0, 3.6), -90.0, Vector3(2.2, 0.9, 0.9), P.TIMBER],
			[&"chair", Vector3(-10.7, 0, 3.6), 90.0, NONE, WALNUT], [&"chair", Vector3(-8.5, 0, 3.6), -90.0, NONE, WALNUT], [&"chair", Vector3(10.7, 0, 3.6), -90.0, NONE, WALNUT], [&"chair", Vector3(8.5, 0, 3.6), 90.0, NONE, WALNUT],
			[&"sofa", Vector3(-7.7, 0, 12.1), 180.0, Vector3(1.8, 0, 0), P.NAVY], [&"sofa", Vector3(7.7, 0, 12.1), 180.0, Vector3(1.8, 0, 0), P.NAVY], [&"low_table", Vector3(-7.7, 0, 10.9), 0.0, Vector3(1.1, 0.42, 0.6), WALNUT], [&"low_table", Vector3(7.7, 0, 10.9), 0.0, Vector3(1.1, 0.42, 0.6), WALNUT],
			[&"pot_plant", Vector3(-12.1, 0, 12.1), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(12.1, 0, 12.1), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(-3.7, 0, 12.2), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(3.7, 0, 12.2), 0.0, NONE, P.BRICK]],
		"barriers": [[&"rack", Vector3(3.4, 0, 1.0), 15.0, Vector3(1.8, 1.25, 0.5), P.TIMBER]],
		"circuits": [_circuit(AABB(Vector3(-13, -0.4, -13), Vector3(26, 8, 26)), [Vector3(-6, 7.16, 2), Vector3(6, 7.16, 2), Vector3(0, 3.76, -9.8)], [[Vector3(-3.4, 1.25, -6.65), 0.0]], Fixture.WARM, 13.0, 1.6)]}


# 22 by 20, two rooms behind the hall.
static func _offices() -> Dictionary:
	return {"boxes": [[&"gear_locker", Vector3(-9.4, 0, -9.4), 0.0], [&"supply_crate", Vector3(-6.4, 0, -9.25), 0.0], [&"tool_chest", Vector3(2.4, 0, -9.4), 0.0, P.NAVY], [&"pantry", Vector3(9.4, 0, -9.4), 0.0]],
		"furniture": [# Four who worked back to back.
			[&"office_desk", Vector3(-8.4, 0, -6.6), 0.0, Vector3(1.6, 0.75, 0.75), P.CREAM], [&"task_chair", Vector3(-8.4, 0, -7.5), 8.0, NONE, P.TEAL], [&"office_desk", Vector3(-3.2, 0, -6.6), 0.0, Vector3(1.6, 0.75, 0.75), P.CREAM], [&"task_chair", Vector3(-3.1, 0, -7.5), -20.0, NONE, P.TEAL], [&"office_desk", Vector3(-8.4, 0, -5.7), 180.0, Vector3(1.6, 0.75, 0.75), P.CREAM], [&"task_chair", Vector3(-8.3, 0, -4.8), 180.0, NONE, P.TEAL], [&"office_desk", Vector3(-3.2, 0, -5.7), 180.0, Vector3(1.6, 0.75, 0.75), P.CREAM], [&"task_chair", Vector3(-3.5, 0, -4.8), 215.0, NONE, P.TEAL], [&"divider", Vector3(-8.4, 0, -6.15), 0.0, Vector3(1.7, 1.25, 0), P.TEAL], [&"divider", Vector3(-3.2, 0, -6.15), 0.0, Vector3(1.7, 1.25, 0), P.TEAL], [&"bookcase", Vector3(-0.3, 0, -7.0), -90.0, Vector3(1.8, 1.9, 0.28), P.STEEL],
			# And the room where they met about it.
			[&"table", Vector3(4.4, 0, -6.0), 0.0, Vector3(3.2, 0.76, 1.2), OAK], [&"task_chair", Vector3(3.4, 0, -7.0), 0.0, NONE, P.NAVY], [&"task_chair", Vector3(5.3, 0, -7.0), -15.0, NONE, P.NAVY], [&"task_chair", Vector3(3.3, 0, -5.0), 190.0, NONE, P.NAVY], [&"task_chair", Vector3(4.4, 0, -5.0), 180.0, NONE, P.NAVY], [&"task_chair", Vector3(5.5, 0, -5.0), 172.0, NONE, P.NAVY], [&"whiteboard", Vector3(0.1, 1.65, -6.2), 90.0, Vector3(2.2, 1.2, 0), NONE], [&"bookcase", Vector3(10.5, 0, -6.4), -90.0, Vector3(1.8, 1.9, 0.28), P.STEEL],
			# The front hall.
			[&"sofa", Vector3(-10.1, 0, 4.0), 90.0, Vector3(1.8, 0, 0), P.NAVY], [&"low_table", Vector3(-8.7, 0, 4.0), 90.0, Vector3(1.1, 0.42, 0.6), OAK], [&"rug", Vector3(-8.6, 0, 4.0), 90.0, Vector3(3.2, 0, 2.6), P.TEAL], [&"seats", Vector3(2.8, 0, -2.4), 0.0, Vector3(2.16, 0, 0), P.NAVY],
			 [&"chair", Vector3(-4.0, 0, -0.7), 0.0, NONE, OAK],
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
		"furniture": [# In the windows: last autumn's coats.
		[&"form", Vector3(-24.8, 0, 14.7), 8.0, NONE, P.NAVY], [&"form", Vector3(-23.3, 0, 14.5), -14.0, NONE, P.SAGE], [&"form", Vector3(-14.0, 0, 14.7), 8.0, NONE, P.BRICK], [&"form", Vector3(-12.5, 0, 14.5), -14.0, NONE, P.SAGE], [&"form", Vector3(12.399999999999999, 0, 14.7), 8.0, NONE, P.TEAL], [&"form", Vector3(13.899999999999999, 0, 14.5), -14.0, NONE, P.SAGE], [&"form", Vector3(23.2, 0, 14.7), 8.0, NONE, P.CHARCOAL], [&"form", Vector3(24.7, 0, 14.5), -14.0, NONE, P.SAGE], [&"form", Vector3(-19.400000000000002, 0, 14.7), 8.0, NONE, P.MUSTARD], [&"form", Vector3(-17.900000000000002, 0, 14.5), -14.0, NONE, P.SAGE], [&"form", Vector3(17.8, 0, 14.7), 8.0, NONE, P.CREAM], [&"form", Vector3(19.3, 0, 14.5), -14.0, NONE, P.NAVY], [&"form", Vector3(-8.6, 0, 14.7), 8.0, NONE, P.CHARCOAL], [&"form", Vector3(-7.1, 0, 14.5), -14.0, NONE, P.SAGE], [&"form", Vector3(7.0, 0, 14.7), 8.0, NONE, P.BRICK_DARK], [&"form", Vector3(8.5, 0, 14.5), -14.0, NONE, P.SAGE],
		# Downstairs between the shelves, and in the light of the well.
		[&"clothes_rail", Vector3(-21.5, 0, 12.4), 0.0, Vector3(2.4, 0, 0), P.NAVY], [&"clothes_rail", Vector3(-16.5, 0, 12.4), 0.0, Vector3(2.4, 0, 0), P.BRICK], [&"clothes_rail", Vector3(16.5, 0, 12.4), 0.0, Vector3(2.4, 0, 0), P.SAGE], [&"clothes_rail", Vector3(21.5, 0, 12.4), 0.0, Vector3(2.4, 0, 0), P.CHARCOAL], [&"clothes_rail", Vector3(-6.8, 0, -1.6), 90.0, Vector3(2.4, 0, 0), P.CREAM], [&"clothes_rail", Vector3(6.8, 0, -1.6), 90.0, Vector3(2.4, 0, 0), P.NAVY], [&"folded", Vector3(-3.4, 0, -1.6), 0.0, Vector3(1.9, 0.8, 1.2), P.TIMBER_LIGHT], [&"folded", Vector3(3.4, 0, -1.6), 0.0, Vector3(1.9, 0.8, 1.2), P.TIMBER_LIGHT], [&"form", Vector3(0, 0, -1.6), 20.0, NONE, P.BRICK],
		# Upstairs on the left: more to wear.
		[&"clothes_rail", Vector3(-26.0, up, 8.0), 90.0, Vector3(2.4, 0, 0), P.NAVY], [&"clothes_rail", Vector3(-23.0, up, 8.0), 90.0, Vector3(2.4, 0, 0), P.CREAM], [&"clothes_rail", Vector3(-26.0, up, 12.4), 90.0, Vector3(2.4, 0, 0), P.SAGE], [&"clothes_rail", Vector3(-23.0, up, 12.4), 90.0, Vector3(2.4, 0, 0), P.BRICK], [&"clothes_rail", Vector3(-13.6, up, 12.4), 90.0, Vector3(2.4, 0, 0), P.TEAL], [&"clothes_rail", Vector3(-11.0, up, 12.4), 90.0, Vector3(2.4, 0, 0), P.CHARCOAL], [&"folded", Vector3(-18.4, up, 10.4), 90.0, Vector3(2.2, 0.8, 1.2), P.TIMBER_LIGHT], [&"form", Vector3(-18.4, up, 13.4), 0.0, NONE, P.NAVY], [&"form", Vector3(-13.0, up, 8.4), 30.0, NONE, P.MUSTARD], [&"clothes_rail", Vector3(-22.5, up, -10.4), 0.0, Vector3(2.4, 0, 0), P.CHARCOAL], [&"clothes_rail", Vector3(-15.0, up, -10.4), 0.0, Vector3(2.4, 0, 0), P.CREAM],
		# On the right: rooms that nobody ever lived in.
		[&"rug", Vector3(14.4, up, 11.2), 0.0, Vector3(3.2, 0, 2.6), P.BRICK], [&"sofa", Vector3(14.4, up, 13.4), 180.0, Vector3(2.4, 0, 0), P.GREEN], [&"sofa", Vector3(12.2, up, 11.2), 90.0, Vector3(1.0, 0, 0), P.GREEN], [&"low_table", Vector3(14.4, up, 11.6), 0.0, Vector3(1.1, 0.42, 0.6), WALNUT], [&"home_bed", Vector3(21.4, up, 12.0), 180.0, NONE, P.NAVY], [&"home_bed", Vector3(25.6, up, 12.0), 180.0, NONE, P.BRICK], [&"rug", Vector3(23.5, up, 11.6), 90.0, Vector3(3.2, 0, 1.6), P.TEAL], [&"table", Vector3(24.0, up, 7.4), 0.0, Vector3(2.2, 0.77, 1.0), OAK], [&"chair", Vector3(23.4, up, 6.5), 0.0, NONE, OAK], [&"chair", Vector3(24.6, up, 6.5), 0.0, NONE, OAK], [&"chair", Vector3(23.4, up, 8.3), 180.0, NONE, OAK], [&"chair", Vector3(24.6, up, 8.3), 180.0, NONE, OAK], [&"bookcase", Vector3(14.6, up, -10.0), 0.0, Vector3(1.6, 1.9, 0.28), OAK], [&"bookcase", Vector3(16.6, up, -10.0), 0.0, Vector3(1.6, 1.9, 0.28), WALNUT], [&"pot_plant", Vector3(11.8, up, 13.4), 0.0, NONE, P.BRICK],
		# And two counters to pay at.
		[&"desk", Vector3(-6.0, up, 9.0), 0.0, Vector3(3.6, 1.0, 0.7), P.BRICK_DARK], [&"desk", Vector3(6.0, up, 9.0), 0.0, Vector3(3.6, 1.0, 0.7), P.BRICK_DARK]],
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
		"furniture": [# The squad room: four desks on either side of the hall.
			[&"office_desk", Vector3(-10.8, 0, 5.4), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(-10.700000000000001, 0, 4.45), -10.0, NONE, P.NAVY], [&"office_desk", Vector3(-14.4, 0, 5.4), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(-14.3, 0, 4.45), 20.0, NONE, P.NAVY], [&"office_desk", Vector3(-10.8, 0, 8.0), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(-11.0, 0, 7.05), 0.0, NONE, P.NAVY], [&"office_desk", Vector3(-14.4, 0, 8.0), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(-14.3, 0, 7.05), -25.0, NONE, P.NAVY], [&"chair", Vector3(-10.8, 0, 6.35), 175.0, NONE, OAK], [&"divider", Vector3(-12.6, 0, 6.6), 90.0, Vector3(2.6, 1.25, 0), P.SLATE_LIGHT], [&"office_desk", Vector3(10.8, 0, 5.4), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(10.9, 0, 4.45), 10.0, NONE, P.NAVY], [&"office_desk", Vector3(14.4, 0, 5.4), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(14.5, 0, 4.45), -20.0, NONE, P.NAVY], [&"office_desk", Vector3(10.8, 0, 8.0), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(10.600000000000001, 0, 7.05), 0.0, NONE, P.NAVY], [&"office_desk", Vector3(14.4, 0, 8.0), 0.0, Vector3(1.7, 0.75, 0.8), P.STEEL], [&"task_chair", Vector3(14.5, 0, 7.05), 25.0, NONE, P.NAVY], [&"chair", Vector3(10.8, 0, 6.35), 175.0, NONE, OAK], [&"divider", Vector3(12.6, 0, 6.6), 90.0, Vector3(2.6, 1.25, 0), P.SLATE_LIGHT],
			# What a cell has: a bed that can't be moved and a basin that can't be broken.
			[&"mattress", Vector3(-17.3, 0.51, -11.34), 0.0, NONE, NONE], [&"cell_basin", Vector3(-19.2, 0, -11.45), 0.0, NONE, NONE], [&"mattress", Vector3(-12.4, 0.51, -11.34), 0.0, NONE, NONE], [&"cell_basin", Vector3(-14.3, 0, -11.45), 0.0, NONE, NONE], [&"mattress", Vector3(-7.5, 0.51, -11.34), 0.0, NONE, NONE], [&"cell_basin", Vector3(-9.4, 0, -11.45), 0.0, NONE, NONE],
			# Where a shift was told what was out there, with the last of it still on the board.
			[&"table", Vector3(-1.2, 0, -4.6), 0.0, Vector3(2.4, 0.76, 1.0), OAK], [&"chair", Vector3(-1.9, 0, -5.5), 5.0, NONE, OAK], [&"chair", Vector3(-0.6, 0, -5.5), -12.0, NONE, OAK], [&"chair", Vector3(-1.2, 0, -3.7), 170.0, NONE, OAK], [&"whiteboard", Vector3(-4.88, 1.65, -6.4), 90.0, Vector3(2.4, 1.2, 0), NONE], [&"whiteboard", Vector3(16.6, 1.65, 1.13), 0.0, Vector3(1.8, 1.1, 0), NONE],
			# Benches between the lockers.
			[&"bench", Vector3(15.4, 0, -2.6), 0.0, Vector3(1.8, 0.45, 0.36), P.TIMBER_LIGHT], [&"bench", Vector3(12.2, 0, -2.6), 0.0, Vector3(1.8, 0.45, 0.36), P.TIMBER_LIGHT], [&"plaque", Vector3(-2.0, 2.9, -11.68), 0.0, NONE, P.MUSTARD],
			[&"seats", Vector3(-7.7, 0, 11.3), 180.0, Vector3(2.16, 0, 0), P.NAVY], [&"seats", Vector3(7.7, 0, 11.3), 180.0, Vector3(2.16, 0, 0), P.NAVY], [&"pot_plant", Vector3(-2.7, 0, 11.2), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(18.9, 0, 11.0), 0.0, NONE, P.BRICK],
			[&"notices", Vector3(-13.6, 1.6, 1.13), 0.0, Vector3(1.7, 1.0, 0), NONE], [&"notices", Vector3(14.0, 1.6, 1.13), 0.0, Vector3(1.7, 1.0, 0), NONE], [&"bookcase", Vector3(-17.6, 0, 1.28), 0.0, Vector3(1.2, 1.9, 0.28), WALNUT]],
		"barriers": [[&"rack", Vector3(3.6, 0, -3.4), 75.0, Vector3(1.8, 1.25, 0.5), P.STEEL_DARK]],
		"circuits": [_circuit(AABB(Vector3(-20, -0.4, -12), Vector3(40, 4.8, 24)), [Vector3(-12, 4.24, 5), Vector3(0, 4.24, 5), Vector3(12, 4.24, 5), Vector3(-12, 4.24, -3), Vector3(12, 4.24, -8.4), Vector3(0, 4.24, -5)], [[Vector3(6.6, 1.25, 1.12), 0.0]], Fixture.COLD, 10.0)]}


# 27 by 17.
static func _flats() -> Dictionary:
	return {"boxes": [[&"pantry", Vector3(-11.6, 0, -7.9), 0.0], [&"cooler", Vector3(-9.2, 0, -7.83), 0.0], [&"gear_locker", Vector3(-3.4, 0, -7.9), 0.0], [&"tool_chest", Vector3(4.4, 0, -7.9), 0.0], [&"parts_crate", Vector3(12.2, 0, -7.85), 0.0]],
		"furniture": [# The caretaker lived on the ground floor.
			[&"bunk", Vector3(-6.2, 0, -7.0), 0.0, NONE, P.NAVY], [&"rug", Vector3(-3.6, 0, -4.4), 0.0, Vector3(3.0, 0, 2.4), P.BRICK], [&"sofa", Vector3(0.9, 0, -4.4), -90.0, Vector3(1.8, 0, 0), P.GREEN], [&"low_table", Vector3(-0.6, 0, -4.4), 90.0, Vector3(1.1, 0.42, 0.6), OAK], [&"table", Vector3(-11.6, 0, -3.4), 90.0, Vector3(1.4, 0.76, 0.8), OAK], [&"chair", Vector3(-10.7, 0, -3.4), -90.0, NONE, OAK], [&"chair", Vector3(-11.6, 0, -2.2), 180.0, NONE, OAK], [&"bookcase", Vector3(-0.6, 0, -0.87), 180.0, Vector3(1.4, 1.9, 0.28), WALNUT], [&"picture", Vector3(-3.4, 1.65, -0.71), 180.0, Vector3(0.9, 0.7, 0), P.NAVY],
			# He mended things, and dried the washing.
			[&"workbench", Vector3(2.05, 0, -4.4), 90.0, Vector3(2.2, 0, 0), NONE], [&"clothes_rail", Vector3(11.8, 0, -4.6), 90.0, Vector3(2.4, 0, 0), P.SKY], [&"stool", Vector3(3.1, 0, -3.9), 0.0, NONE, OAK],
			# The hall.
			[&"seats", Vector3(4.0, 0, -0.05), 0.0, Vector3(2.16, 0, 0), P.CHARCOAL], [&"notices", Vector3(2.4, 1.65, -0.48), 0.0, Vector3(1.5, 0.9, 0), NONE], [&"rug", Vector3(0, 0, 5.4), 0.0, Vector3(2.0, 0, 3.6), P.BRICK_DARK], [&"sofa", Vector3(-12.6, 0, 3.6), 90.0, Vector3(1.8, 0, 0), P.GREEN], [&"bookcase", Vector3(-10.6, 0, -0.34), 0.0, Vector3(1.2, 1.9, 0.28), WALNUT], [&"task_chair", Vector3(-4.0, 0, 1.4), 0.0, NONE, P.CHARCOAL],
			 [&"desk", Vector3(-4.0, 0, 2.4), 0.0, Vector3(2.4, 1.0, 0.7), P.TIMBER],
			[&"sofa", Vector3(12.6, 0, 3.6), -90.0, Vector3(1.8, 0, 0), P.GREEN], [&"low_table", Vector3(11.2, 0, 3.6), 90.0, Vector3(1.1, 0.42, 0.6), OAK], [&"pot_plant", Vector3(12.7, 0, 7.9), 0.0, NONE, P.BRICK], [&"pot_plant", Vector3(-12.7, 0, 7.9), 0.0, NONE, P.BRICK]],
		"barriers": [[&"rack", Vector3(4.6, 0, 2.6), 25.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"circuits": [_circuit(AABB(Vector3(-13.5, -0.4, -8.5), Vector3(27, 4.6, 17)), [Vector3(-7, 4.04, 3.4), Vector3(7, 4.04, 3.4), Vector3(-6, 4.04, -4.4), Vector3(7, 4.04, -4.4)], [[Vector3(0.0, 1.25, -0.48), 0.0]], Fixture.WARM)]}


# 30 by 20, the kitchen and the office behind the desk.
static func _hotel() -> Dictionary:
	return {"boxes": [[&"pantry", Vector3(-13.6, 0, -9.4), 0.0], [&"cooler", Vector3(-11.6, 0, -9.33), 0.0], [&"pantry", Vector3(-6.0, 0, -9.4), 0.0], [&"cooler", Vector3(-3.6, 0, -9.33), 0.0], [&"supply_crate", Vector3(4.0, 0, -9.25), 0.0], [&"tool_chest", Vector3(13.6, 0, -9.4), 0.0]],
		"furniture": [# The kitchen.
			[&"prep_table", Vector3(-7.6, 0, -6.4), 0.0, Vector3(3.0, 0.92, 0.9), NONE], [&"pot_rail", Vector3(-7.6, 2.15, -6.4), 0.0, Vector3(2.6, 2.7, 0), NONE], [&"prep_table", Vector3(-2.6, 0, -6.4), 0.0, Vector3(2.2, 0.92, 0.9), NONE], [&"sink", Vector3(-8.8, 0, -9.35), 0.0, Vector3(1.9, 0, 0), NONE], [&"sink", Vector3(1.55, 0, -7.4), -90.0, Vector3(1.9, 0, 0), NONE], [&"prep_table", Vector3(-13.6, 0, -5.6), 90.0, Vector3(2.0, 0.92, 0.8), NONE],
			# The manager's room.
			[&"office_desk", Vector3(4.6, 0, -6.6), 0.0, Vector3(1.7, 0.75, 0.8), WALNUT], [&"task_chair", Vector3(4.6, 0, -7.6), 10.0, NONE, P.CHARCOAL], [&"chair", Vector3(4.4, 0, -5.5), 180.0, NONE, WALNUT], [&"bookcase", Vector3(14.5, 0, -6.8), -90.0, Vector3(1.8, 1.9, 0.28), WALNUT], [&"clothes_rail", Vector3(12.4, 0, -4.4), 0.0, Vector3(2.2, 0, 0), P.BRICK_DARK],
			# Keys behind the desk, a cart for the bags, and tables where breakfast was.
			[&"key_rack", Vector3(-5.0, 1.65, -3.5), 0.0, Vector3(1.8, 1.1, 0), NONE], [&"trolley", Vector3(3.6, 0, -1.6), 12.0, NONE, P.BRICK_DARK], [&"task_chair", Vector3(-3.4, 0, -2.3), -15.0, NONE, P.CHARCOAL], [&"round_table", Vector3(8.4, 0, 8.2), 0.0, NONE, WALNUT], [&"chair", Vector3(7.4, 0, 8.2), 85.0, NONE, WALNUT], [&"chair", Vector3(9.3, 0, 8.5), -100.0, NONE, WALNUT], [&"round_table", Vector3(13.2, 0, 4.8), 0.0, NONE, WALNUT], [&"chair", Vector3(13.2, 0, 5.8), 180.0, NONE, WALNUT], [&"chair", Vector3(12.3, 0, 4.6), 80.0, NONE, WALNUT], [&"rug", Vector3(-12.0, 0, 6.2), 90.0, Vector3(3.2, 0, 3.0), P.BRICK_DARK], [&"sofa", Vector3(-9.8, 0, 6.0), -90.0, Vector3(1.0, 0, 0), P.GREEN],
			[&"rug", Vector3(0, 0, 5.4), 0.0, Vector3(3.2, 0, 6.4), P.NAVY], [&"sofa", Vector3(-14.1, 0, 6.2), 90.0, Vector3(1.8, 0, 0), P.GREEN], [&"sofa", Vector3(-11.6, 0, 8.6), 180.0, Vector3(1.8, 0, 0), P.GREEN], [&"low_table", Vector3(-12.0, 0, 6.2), 90.0, Vector3(1.1, 0.42, 0.6), WALNUT],
			[&"bookcase", Vector3(-14.5, 0, 2.4), 90.0, Vector3(1.3, 1.9, 0.28), WALNUT], [&"round_table", Vector3(10.6, 0, 6.6), 0.0, NONE, WALNUT], [&"chair", Vector3(9.7, 0, 6.6), 80.0, NONE, WALNUT], [&"chair", Vector3(11.5, 0, 6.5), -100.0, NONE, WALNUT], [&"chair", Vector3(-5.0, 0, -2.2), 0.0, NONE, WALNUT],
			[&"picture", Vector3(11.4, 1.7, -3.47), 0.0, Vector3(1.2, 0.8, 0), P.BRICK], [&"picture", Vector3(-12.6, 1.7, -3.47), 0.0, Vector3(1.2, 0.8, 0), P.NAVY], [&"pot_plant", Vector3(-2.4, 0, 9.1), 0.0, NONE, P.MUSTARD], [&"pot_plant", Vector3(2.4, 0, 9.1), 0.0, NONE, P.MUSTARD], [&"pot_plant", Vector3(14.1, 0, 9.1), 0.0, NONE, P.MUSTARD]],
		"barriers": [[&"rack", Vector3(2.6, 0, 1.0), 40.0, Vector3(1.8, 1.25, 0.5), P.TIMBER]],
		"circuits": [_circuit(AABB(Vector3(-15, -0.4, -10), Vector3(30, 5.4, 20)), [Vector3(-9, 4.84, 3), Vector3(9, 4.84, 3), Vector3(-7, 4.84, -6.6), Vector3(8, 4.84, -6.6)], [[Vector3(-2.0, 1.25, -3.48), 0.0]], Fixture.WARM, 10.0, 1.5)]}


# 26 by 20: the engine bays, and rooms down the right side.
static func _fire() -> Dictionary:
	return {"boxes": [[&"tool_chest", Vector3(-12.0, 0, -9.4), 0.0], [&"tool_chest", Vector3(-4.6, 0, -9.4), 0.0], [&"parts_crate", Vector3(-1.6, 0, -9.35), 0.0, P.RED],
			[&"gear_locker", Vector3(4.2, 0, -9.4), 0.0, P.RED], [&"gear_locker", Vector3(5.0, 0, -9.4), 0.0, P.RED], [&"gear_locker", Vector3(5.8, 0, -9.4), 0.0, P.RED], [&"med_cabinet", Vector3(8.0, 1.05, -9.57), 0.0], [&"supply_crate", Vector3(11.4, 0, -9.25), 0.0, P.RED]],
		"furniture": [# Both engines are out, and never came back. The gear of the shift that stayed lines the bays.
			[&"turnout", Vector3(-12.45, 0, -3.6), 90.0, Vector3(3.72, 0, 0), NONE], [&"turnout", Vector3(-12.45, 0, 4.2), 90.0, Vector3(3.72, 0, 0), NONE], [&"bench", Vector3(-11.5, 0, 0.35), 90.0, Vector3(2.0, 0.45, 0.36), P.TIMBER_LIGHT], [&"hose_rack", Vector3(2.6, 0, 0.4), -90.0, NONE, NONE], [&"wall_ladder", Vector3(2.9, 1.7, 5.4), -90.0, Vector3(5.4, 0, 0), NONE], [&"laid_hose", Vector3(-5.2, 0, 1.6), 3.0, Vector3(0, 0, 12.0), NONE], [&"workbench", Vector3(0.7, 0, -9.35), 0.0, Vector3(2.2, 0, 0), NONE], [&"stool", Vector3(0.9, 0, -8.3), 0.0, NONE, P.STEEL],
			# Where they slept.
			[&"bunk", Vector3(12.0, 0, -5.0), 0.0, NONE, P.RED], [&"bunk", Vector3(4.2, 0, -1.65), 90.0, NONE, P.RED], [&"bench", Vector3(6.6, 0, -5.6), 90.0, Vector3(1.8, 0.45, 0.36), P.TIMBER_LIGHT],
			# And where they ate, watched the street and planned.
			[&"table", Vector3(8.6, 0, 2.6), 0.0, Vector3(2.6, 0.76, 1.0), P.TIMBER], [&"chair", Vector3(7.8, 0, 1.7), 5.0, NONE, OAK], [&"chair", Vector3(9.2, 0, 1.7), -10.0, NONE, OAK], [&"chair", Vector3(7.8, 0, 3.5), 180.0, NONE, OAK], [&"chair", Vector3(9.4, 0, 3.6), 160.0, NONE, OAK], [&"sink", Vector3(4.6, 0, -0.55), 0.0, Vector3(1.9, 0, 0), NONE], [&"office_desk", Vector3(10.6, 0, 8.2), 180.0, Vector3(1.6, 0.75, 0.75), P.STEEL], [&"chair", Vector3(11.0, 0, 7.2), 10.0, NONE, OAK], [&"sofa", Vector3(12.2, 0, 4.6), -90.0, Vector3(1.8, 0, 0), P.BRICK_DARK], [&"whiteboard", Vector3(3.1, 1.65, 5.0), 90.0, Vector3(2.2, 1.2, 0), NONE], [&"notices", Vector3(7.4, 1.65, -0.88), 0.0, Vector3(1.7, 1.0, 0), NONE]],
		"barriers": [],
		"circuits": [_circuit(AABB(Vector3(-13, -0.4, -10), Vector3(26, 5.8, 20)), [Vector3(-8, 5.24, 3), Vector3(-1.4, 5.24, 3), Vector3(-5, 5.24, -6), Vector3(8, 5.24, 4), Vector3(8, 5.24, -6)], [[Vector3(2.88, 1.25, -2.6), -90.0]], Fixture.COLD, 10.0, 1.5)]}


# 14.8 by 16: a stockroom behind the counter. Its back door is at x = 4.4.
static func _store(boxes: Array) -> Dictionary:
	return {"boxes": boxes, "furniture": [], "barriers": [[&"rack", Vector3(3.4, 0, 4.4), 15.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"circuits": [_circuit(AABB(Vector3(-7.4, -0.4, -8), Vector3(14.8, 4.7, 16)), [Vector3(-3.4, 4.14, 2.6), Vector3(3.4, 4.14, 2.6), Vector3(0, 4.14, -5.6)], [[Vector3(1.6, 1.25, -3.48), 0.0]])]}
