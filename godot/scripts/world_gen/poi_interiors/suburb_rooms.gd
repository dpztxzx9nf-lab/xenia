extends RefCounted
## What stands inside the houses, the school and the shops of Maple Heights, in the same terms as
## room_plans.gd and in the frames that poi_kit_suburb.gd draws them in: front to +z, floor at y = 0.
##
## People lived here, so it is what people keep at home: food in the kitchen, medicine by the bath,
## tools in the garage. One family in three left something in the bedroom that they should not have.
## The school was a shelter, and what was brought there for hundreds is still in its gym.

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Suburb := preload("res://scripts/world_gen/poi/poi_kit_suburb.gd")
const City := preload("res://scripts/world_gen/poi_interiors/city_rooms.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const NONE := Vector3.ZERO
const PAD := &"maple_heights"
const OAK := Color("b07a45")
const WALNUT := Color("7a5233")

const HOMES: Dictionary[int, StringName] = {Suburb.House.RANCH: &"maple_ranch", Suburb.House.COLONIAL: &"maple_colonial", Suburb.House.BUNGALOW: &"maple_bungalow"}


## What each family of poi_kit_suburb.gd had: [first bed, second bed, curtains, what is framed].
const FAMILIES: Array[Array] = [
	[P.SAGE, P.MUSTARD, Color("e6d9b8"), P.GREEN], [P.BRICK_DARK, P.TEAL, P.BRICK, P.NAVY], [P.NAVY, P.CREAM, Color("e8e4d8"), P.TEAL],
	[P.RUST, P.SKY, Color("d9b18f"), P.BRICK], [P.TEAL, P.BRICK, P.MUSTARD, P.GREEN], [P.GREEN, P.RED, Color("9fc9d8"), P.RUST],
]


## The name of a home's plan with its family, as plan_of() takes it.
static func home_of(kind: int, armed: bool, family: int) -> StringName:
	return StringName("%s%s:%d" % [HOMES[kind], "_armed" if armed else "", family])


## As room_plans.gd's SHELLS: [pad, x, z, yaw, floor over the pad, plan].
static func shells() -> Array[Array]:
	var found: Array[Array] = []
	for i in Suburb.HOUSES.size():
		var row := Suburb.HOUSES[i]
		found.append([PAD, row[0], row[1], row[2], Suburb.FLOOR, home_of(row[3], i % 3 == 2, i)])
	found.append([PAD, Suburb.SCHOOL.x, Suburb.SCHOOL.y, Suburb.SCHOOL.z, Suburb.FLOOR, &"maple_school"])
	for k in 2:
		var at := Vector3((k - 1) * 14.8, 0, 0).rotated(Vector3.UP, deg_to_rad(Suburb.SHOPS.z))
		found.append([PAD, Suburb.SHOPS.x + at.x, Suburb.SHOPS.y + at.z, Suburb.SHOPS.z, Suburb.FLOOR, [&"city_grocer", &"city_pharmacy"][k]])
	return found


## An empty plan for a name that is not one of the suburb's.
static func plan_of(what: StringName) -> Dictionary:
	var said := String(what).split(":")
	var kin := FAMILIES[posmod(int(said[1]), FAMILIES.size())] if said.size() > 1 else FAMILIES[0]
	match StringName(said[0]):
		&"maple_ranch": return _ranch([&"gear_locker", Vector3(-9.6, 0, -3.9), 0.0], kin)
		&"maple_ranch_armed": return _ranch([&"armory_case", Vector3(-9.6, 0, -3.9), 0.0], kin)
		&"maple_colonial": return _colonial([&"gear_locker", Vector3(-1.0, Suburb.UP, 3.4), 90.0], kin)
		&"maple_colonial_armed": return _colonial([&"armory_case", Vector3(-1.0, Suburb.UP, 3.2), 90.0], kin)
		&"maple_bungalow": return _bungalow([&"gear_locker", Vector3(-4.6, 0, -4.4), 0.0], kin)
		&"maple_bungalow_armed": return _bungalow([&"armory_case", Vector3(-4.4, 0, -4.4), 0.0], kin)
		&"maple_school": return _school()
	return {}


static func _ranch(bedroom: Array, kin: Array) -> Dictionary:
	return {"boxes": [bedroom, [&"pantry", Vector3(-0.9, 0, -3.9), 0.0], [&"cooler", Vector3(2.6, 0, -3.83), 0.0], [&"med_cabinet", Vector3(-4.6, 1.05, -4.07), 0.0],
			[&"tool_chest", Vector3(10.2, 0, -1.6), -90.0], [&"parts_crate", Vector3(6.4, 0, -3.85), 0.0]],
		"furniture": [[&"home_bed", Vector3(-7.6, 0, -3.1), 0.0, NONE, kin[0]], [&"home_bed", Vector3(-9.2, 0, 0.8), 0.0, NONE, kin[1]],
			[&"rug", Vector3(-7.6, 0, -1.6), 90.0, Vector3(1.3, 0, 1.9), kin[0]], [&"desk", Vector3(-6.1, 0, 3.1), -90.0, Vector3(1.2, 0.76, 0.6), OAK], [&"chair", Vector3(-6.9, 0, 3.1), 90.0, NONE, OAK],
			[&"curtains", Vector3(1.4, 0.7, 4.19), 180.0, Vector3(2.6, 1.6, 0), kin[2]], [&"curtains", Vector3(-8.0, 0.9, 4.19), 180.0, Vector3(2.0, 1.4, 0), kin[2]],
			[&"picture", Vector3(-3.7, 1.65, 4.19), 180.0, Vector3(1.2, 0.8, 0), kin[3]], [&"picture", Vector3(-8.8, 1.6, -0.27), 0.0, Vector3(0.7, 0.55, 0), P.BRICK], [&"low_table", Vector3(-3.6, 0, 2.2), 0.0, Vector3(1.1, 0.42, 0.6), OAK],
			[&"bookcase", Vector3(-10.32, 0, 3.1), 90.0, Vector3(1.3, 1.9, 0.28), WALNUT], [&"pot_plant", Vector3(3.4, 0, 3.8), 0.0, NONE, P.BRICK]],
		"barriers": [],
		"circuits": [City._circuit(AABB(Vector3(-10.8, -0.4, -4.5), Vector3(21.6, 3.3, 9.0)), [Vector3(-1.0, 2.74, 2.0), Vector3(1.2, 2.74, -2.4), Vector3(-8.2, 2.74, 1.6), Vector3(7.2, 2.74, -1.6)], [[Vector3(-2.4, 1.25, -0.28), 0.0]], Fixture.WARM, 7.0, 1.1)]}


static func _colonial(bedroom: Array, kin: Array) -> Dictionary:
	var up := Suburb.UP
	return {"boxes": [bedroom, [&"pantry", Vector3(-0.7, 0, -3.9), 0.0], [&"cooler", Vector3(1.4, 0, -3.83), 0.0], [&"med_cabinet", Vector3(7.7, up + 1.05, -4.07), 0.0],
			[&"tool_chest", Vector3(-7.7, 0, -1.0), 90.0], [&"parts_crate", Vector3(-3.0, 0, -3.56), 0.0]],
		"furniture": [[&"home_bed", Vector3(1.6, up, 1.4), 0.0, NONE, kin[0]], [&"home_bed", Vector3(0.6, up, -3.1), 0.0, NONE, kin[1]],
			[&"rug", Vector3(3.2, up, 1.9), 0.0, Vector3(1.4, 0, 2.0), kin[0]], [&"desk", Vector3(3.6, up, -3.8), 0.0, Vector3(1.2, 0.76, 0.6), OAK], [&"chair", Vector3(3.6, up, -3.0), 180.0, NONE, OAK],
			[&"round_table", Vector3(7.3, 0, -1.7), 0.0, NONE, OAK], [&"chair", Vector3(6.3, 0, -1.6), 90.0, NONE, OAK],
			[&"curtains", Vector3(0.4, 0.8, 4.19), 180.0, Vector3(2.0, 1.6, 0), kin[2]], [&"curtains", Vector3(0.0, up + 0.8, 4.19), 180.0, Vector3(1.3, 1.4, 0), kin[2]], [&"curtains", Vector3(2.8, up + 0.8, 4.19), 180.0, Vector3(1.3, 1.4, 0), kin[2]],
			[&"picture", Vector3(-0.3, 1.65, -0.27), 0.0, Vector3(0.7, 0.55, 0), P.GREEN], [&"picture", Vector3(3.6, up + 1.6, 0.33), 0.0, Vector3(1.2, 0.8, 0), kin[3]], [&"low_table", Vector3(0.6, 0, 1.6), 90.0, Vector3(1.1, 0.42, 0.6), OAK], [&"pot_plant", Vector3(-0.9, 0, 3.8), 0.0, NONE, P.MUSTARD]],
		"barriers": [],
		"circuits": [
			City._circuit(AABB(Vector3(-8.4, -0.4, -4.5), Vector3(16.8, 3.2, 9.0)), [Vector3(1.6, 2.82, 2.0), Vector3(2.4, 2.82, -2.6), Vector3(-5.0, 2.64, -1.6)], [[Vector3(1.0, 1.25, -0.28), 0.0]], Fixture.WARM, 7.0, 1.1),
			City._circuit(AABB(Vector3(-1.6, up - 0.24, -4.5), Vector3(10.0, 3.0, 9.0)), [Vector3(2.0, up + 2.6, 2.4), Vector3(2.0, up + 2.6, -2.4), Vector3(6.4, up + 2.6, -2.6)], [[Vector3(5.42, up + 1.25, 0.4), 90.0]], Fixture.WARM, 6.0, 1.0)]}


static func _bungalow(bedroom: Array, kin: Array) -> Dictionary:
	return {"boxes": [bedroom, [&"pantry", Vector3(0.4, 0, -4.4), 0.0], [&"cooler", Vector3(4.3, 0, -4.33), 0.0], [&"med_cabinet", Vector3(-1.0, 1.05, -4.57), 0.0], [&"tool_chest", Vector3(4.9, 0, 3.8), -90.0]],
		"furniture": [[&"home_bed", Vector3(-2.7, 0, -3.6), 0.0, NONE, kin[0]], [&"rug", Vector3(-2.3, 0, -1.7), 90.0, Vector3(1.3, 0, 1.8), kin[0]],
			[&"desk", Vector3(-4.5, 0, -0.75), 180.0, Vector3(1.1, 0.76, 0.6), OAK], [&"chair", Vector3(-4.5, 0, -1.5), 0.0, NONE, OAK],
			[&"curtains", Vector3(-3.3, 0.8, 4.69), 180.0, Vector3(2.2, 1.5, 0), kin[2]], [&"curtains", Vector3(3.3, 0.8, 4.69), 180.0, Vector3(2.2, 1.5, 0), kin[2]],
			[&"picture", Vector3(-4.4, 1.65, -0.17), 0.0, Vector3(0.7, 0.55, 0), P.BRICK], [&"picture", Vector3(1.2, 1.65, -0.17), 0.0, Vector3(0.7, 0.55, 0), P.NAVY], [&"low_table", Vector3(-3.1, 0, 2.0), 90.0, Vector3(1.1, 0.42, 0.6), OAK],
			[&"round_table", Vector3(2.7, 0, 2.5), 0.0, NONE, WALNUT], [&"chair", Vector3(1.8, 0, 2.5), 80.0, NONE, WALNUT], [&"chair", Vector3(3.6, 0, 2.6), -100.0, NONE, WALNUT], [&"pot_plant", Vector3(-4.8, 0, 4.3), 0.0, NONE, P.BRICK]],
		"barriers": [],
		"circuits": [City._circuit(AABB(Vector3(-5.5, -0.4, -5.0), Vector3(11.0, 3.3, 10.0)), [Vector3(0.0, 2.74, 2.4), Vector3(2.6, 2.74, -2.6), Vector3(-3.0, 2.74, -2.4)], [[Vector3(-1.2, 1.25, -0.18), 0.0]], Fixture.WARM, 7.0, 1.1)]}


# 54 by 26. The kitchen and the nurse are along the back, the gym is on the right.
static func _school() -> Dictionary:
	var gym: Array[Array] = []
	for k in 5:
		gym.append([&"bed", Vector3(11.0 + (k % 2) * 2.6, 0, -8.6 + k * 4.0), 90.0, NONE, [P.TEAL, P.SKY, P.NAVY][k % 3]])
	return {"boxes": [[&"gear_locker", Vector3(-5.8, 0, 2.2), 0.0], [&"gear_locker", Vector3(-18.6, 0, 1.4), 180.0], [&"gear_locker", Vector3(-17.8, 0, 1.4), 180.0], [&"gear_locker", Vector3(-6.6, 0, -1.4), 0.0],
			[&"med_cabinet", Vector3(-2.97, 1.05, -9.4), 90.0], [&"med_cart", Vector3(-0.4, 0, -10.4), 0.0], [&"pantry", Vector3(3.0, 0, -10.4), 0.0], [&"cooler", Vector3(5.2, 0, -10.33), 0.0], [&"pantry", Vector3(8.0, 0, -10.4), 0.0],
			[&"tool_chest", Vector3(8.3, 0, 8.8), -90.0, P.NAVY],
			[&"supply_crate", Vector3(11.2, 0, -12.25), 0.0], [&"supply_crate", Vector3(13.4, 0, -12.25), 0.0, P.TEAL], [&"armory_case", Vector3(22.4, 0, -12.4), 0.0], [&"supply_crate", Vector3(24.6, 0, -12.25), 0.0], [&"supply_crate", Vector3(11.4, 0, 12.25), 180.0, P.TEAL], [&"med_cart", Vector3(13.6, 0, 12.4), 180.0]],
		"furniture": gym + [[&"office_desk", Vector3(-25.15, 0, 7.1), 90.0, Vector3(1.4, 0.75, 0.7), OAK], [&"task_chair", Vector3(-25.98, 0, 7.199999999999999), 80.0, NONE, P.NAVY], [&"bookcase", Vector3(-17.28, 0, 5.0), -90.0, Vector3(1.8, 1.9, 0.28), OAK],
			[&"notices", Vector3(-17.12, 1.7, 7.6), -90.0, Vector3(1.7, 1.0, 0), NONE], [&"office_desk", Vector3(-15.35, 0, 7.1), 90.0, Vector3(1.4, 0.75, 0.7), OAK], [&"task_chair", Vector3(-16.18, 0, 7.199999999999999), 80.0, NONE, P.NAVY],
			[&"bookcase", Vector3(-7.48, 0, 5.0), -90.0, Vector3(1.8, 1.9, 0.28), OAK], [&"notices", Vector3(-7.32, 1.7, 7.6), -90.0, Vector3(1.7, 1.0, 0), NONE], [&"office_desk", Vector3(-25.15, 0, -7.1), 90.0, Vector3(1.4, 0.75, 0.7), OAK], [&"task_chair", Vector3(-25.98, 0, -7.0), 100.0, NONE, P.NAVY],
			[&"bookcase", Vector3(-15.28, 0, -5.0), -90.0, Vector3(1.8, 1.9, 0.28), OAK], [&"notices", Vector3(-15.12, 1.7, -7.6), -90.0, Vector3(1.7, 1.0, 0), NONE], [&"office_desk", Vector3(-13.35, 0, -7.1), 90.0, Vector3(1.4, 0.75, 0.7), OAK], [&"task_chair", Vector3(-14.18, 0, -7.0), 100.0, NONE, P.NAVY],
			[&"bookcase", Vector3(-3.48, 0, -5.0), -90.0, Vector3(1.8, 1.9, 0.28), OAK], [&"notices", Vector3(-3.32, 1.7, -7.6), -90.0, Vector3(1.7, 1.0, 0), NONE], [&"notices", Vector3(-20.0, 1.65, 1.68), 180.0, Vector3(1.7, 1.0, 0), NONE],
			[&"bench", Vector3(-16.6, 0, -1.42), 0.0, Vector3(2.0, 0.45, 0.36), P.TIMBER_LIGHT], [&"picture", Vector3(-16.6, 1.65, -1.68), 0.0, Vector3(1.2, 0.8, 0), P.TEAL], [&"bench", Vector3(-13.9, 0, -1.42), 0.0, Vector3(2.0, 0.45, 0.36), P.TIMBER_LIGHT],
			[&"picture", Vector3(-13.9, 1.65, -1.68), 0.0, Vector3(0.9, 0.7, 0), P.BRICK], [&"office_desk", Vector3(4.4, 0, 8.4), 180.0, Vector3(1.6, 0.75, 0.75), P.CREAM], [&"task_chair", Vector3(4.4, 0, 9.3), 170.0, NONE, P.TEAL], [&"bookcase", Vector3(1.5, 0, 8.0), 90.0, Vector3(1.8, 1.9, 0.28), OAK],
			[&"notices", Vector3(1.32, 1.7, 4.6), 90.0, Vector3(1.7, 1.0, 0), NONE], [&"pot_plant", Vector3(1.8, 0, 10.2), 0.0, NONE, P.BRICK], [&"seats", Vector3(0.7, 0, 5.6), -90.0, Vector3(2.4, 0, 0), P.TEAL], [&"notices", Vector3(1.08, 1.75, 8.6), -90.0, Vector3(1.7, 1.0, 0), NONE],
			[&"pot_plant", Vector3(0.6, 0, 10.1), 0.0, NONE, P.SKY], [&"bed", Vector3(-1.9, 0, -4.4), 90.0, NONE, P.SKY], [&"screen", Vector3(-1.6, 0, -3.1), 0.0, Vector3(1.8, 0, 0), P.TEAL], [&"eye_chart", Vector3(-3.07, 1.6, -7.2), 90.0, NONE, NONE], [&"overbed", Vector3(-1.6, 0, -5.6), 0.0, NONE, NONE],
			[&"prep_table", Vector3(5.0, 0, -7.4), 0.0, Vector3(2.2, 0.9, 0.8), NONE], [&"table", Vector3(5.6, 0, -4.0), 0.0, Vector3(2.2, 0.76, 0.8), OAK], [&"chair", Vector3(5.0, 0, -3.2), 180.0, NONE, OAK], [&"chair", Vector3(6.2, 0, -4.8), 0.0, NONE, OAK],
			[&"sink", Vector3(8.35, 0, -6.0), -90.0, Vector3(2.0, 0, 0), NONE]],
		"barriers": [[&"rack", Vector3(-13.6, 0, 1.3), 4.0, Vector3(1.8, 1.25, 0.5), P.TIMBER_LIGHT]],
		"circuits": [
			City._circuit(AABB(Vector3(-27, -0.4, -11), Vector3(36, 4.6, 22)), [Vector3(-3, 3.74, 6), Vector3(-20, 3.74, 0), Vector3(-6, 3.74, 0), Vector3(-21, 3.74, -6), Vector3(-9, 3.74, -6), Vector3(3, 3.74, -6)], [[Vector3(-8.6, 1.25, 1.92), 0.0]], Fixture.COLD, 9.0),
			City._circuit(AABB(Vector3(9, -0.4, -13), Vector3(18, 8.0, 26)), [Vector3(14, 7.24, -6), Vector3(22, 7.24, -6), Vector3(14, 7.24, 6), Vector3(22, 7.24, 6)], [[Vector3(9.32, 1.25, 2.4), 90.0]], Fixture.COLD, 13.0, 1.6)]}
