extends RefCounted
## What stands inside the buildings of Gull Cove, in the same terms as room_plans.gd and in the
## frames that poi_kit_cove.gd draws them in: front to +z, floor at y = 0.
##
## A village that fed itself: every kitchen has its stores. The cannery packed food for the whole
## coast, and whoever held out there last kept their guns in the office over the vats.

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Cove := preload("res://scripts/world_gen/poi/poi_kit_cove.gd")
const City := preload("res://scripts/world_gen/poi_interiors/city_rooms.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const NONE := Vector3.ZERO
const PAD := &"gull_cove"
const OAK := Color("8f6a45")
const SAIL := Color("9fc9d8")
const TINTS: Array[Color] = [P.NAVY, P.BRICK_DARK, P.TEAL]


## As room_plans.gd's SHELLS: [pad, x, z, yaw, floor over the pad, plan].
static func shells() -> Array[Array]:
	var found: Array[Array] = []
	for i in Cove.HOUSES.size():
		var row := Cove.HOUSES[i]
		found.append([PAD, row[0], row[1], row[2], Cove.FLOOR, &"cove_house_armed" if i % 4 == 2 else &"cove_house"])
	for i in Cove.COTTAGES.size():
		var row := Cove.COTTAGES[i]
		found.append([PAD, row[0], row[1], row[2], Cove.FLOOR, &"mine_shack_armed" if i == 6 else &"mine_shack"])
	for row in Cove.LOFTS:
		found.append([PAD, row[0], row[1], row[2], Cove.FLOOR, &"mine_shack"])
	for row: Array in [[Cove.CHURCH, &"mill_church"], [Cove.PUB, &"cove_pub"], [Cove.MARKET, &"cove_market"], [Cove.CHANDLER, &"cove_chandler"], [Cove.CANNERY, &"cove_cannery"], [Cove.SMOKERY, &"cove_smokery"], [Cove.YARD, &"cove_yard"]]:
		var at: Vector3 = row[0]
		found.append([PAD, at.x, at.y, at.z, Cove.FLOOR, row[1]])
	return found


## An empty plan for a name that is not one of the cove's.
static func plan_of(what: StringName) -> Dictionary:
	match what:
		&"cove_house": return _house([&"gear_locker", Vector3(-3.2, Cove.UP, 3.6), 90.0], P.SKY)
		&"cove_house_armed": return _house([&"armory_case", Vector3(-3.15, Cove.UP, 3.4), 90.0], P.BRICK_DARK)
		&"cove_pub": return _plan([[&"pantry", Vector3(-7.8, 0, -6.4), 0.0], [&"cooler", Vector3(-5.8, 0, -6.33), 0.0], [&"supply_crate", Vector3(-3.2, 0, -6.25), 0.0], [&"armory_case", Vector3(8.3, 0, -5.4), -90.0]],
			[[&"round_table", Vector3(-5.6, 0, 3.8), 0.0, NONE, OAK], [&"chair", Vector3(-5.6, 0, 5.0), 180.0, NONE, OAK], [&"chair", Vector3(-4.5, 0, 3.5), -80.0, NONE, OAK],
				[&"round_table", Vector3(4.2, 0, 3.8), 0.0, NONE, OAK], [&"chair", Vector3(3.0, 0, 3.6), 90.0, NONE, OAK], [&"chair", Vector3(5.3, 0, 4.2), -90.0, NONE, OAK],
				[&"round_table", Vector3(4.9, 0, -0.6), 0.0, NONE, OAK], [&"chair", Vector3(4.9, 0, 0.5), 180.0, NONE, OAK],
				[&"stool", Vector3(-5.6, 0, 0.4), 0.0, NONE, OAK], [&"stool", Vector3(-3.6, 0, 0.5), 0.0, NONE, OAK], [&"stool", Vector3(-1.2, 0, 0.4), 0.0, NONE, OAK],
				[&"curtains", Vector3(-6.4, 0.9, 6.69), 180.0, Vector3(2.2, 1.6, 0), P.BRICK], [&"curtains", Vector3(-3.0, 0.9, 6.69), 180.0, Vector3(2.2, 1.6, 0), P.BRICK], [&"curtains", Vector3(3.0, 0.9, 6.69), 180.0, Vector3(2.2, 1.6, 0), P.BRICK], [&"curtains", Vector3(6.4, 0.9, 6.69), 180.0, Vector3(2.2, 1.6, 0), P.BRICK],
				[&"notices", Vector3(2.4, 1.6, -2.69), 0.0, Vector3(1.6, 1.0, 0), NONE], [&"coats", Vector3(6.6, 1.75, -2.69), 0.0, NONE, P.NAVY], [&"picture", Vector3(8.69, 1.7, 0.0), -90.0, Vector3(1.2, 0.8, 0), P.TEAL], [&"picture", Vector3(8.69, 1.7, 1.7), -90.0, Vector3(0.7, 0.55, 0), P.GREEN],
				[&"sofa", Vector3(8.15, 0, -1.45), -90.0, Vector3(1.8, 0, 0), P.BRICK_DARK], [&"chair", Vector3(-6.9, 0, 3.9), 90.0, NONE, OAK], [&"chair", Vector3(4.4, 0, 2.6), 0.0, NONE, OAK]],
			City._circuit(AABB(Vector3(-9, -0.4, -7), Vector3(18, 4.2, 14)), [Vector3(-5.0, 3.64, 3.4), Vector3(4.4, 3.64, 3.4), Vector3(-4.6, 3.64, -4.8), Vector3(4.4, 3.64, -4.8)], [[Vector3(1.3, 1.25, 6.7), 180.0]], Fixture.WARM, 9.0, 1.2))
		&"cove_market": return _plan([[&"cooler", Vector3(-9.6, 0, -6.33), 0.0], [&"cooler", Vector3(-7.6, 0, -6.33), 0.0], [&"supply_crate", Vector3(-3.6, 0, -6.25), 0.0], [&"parts_crate", Vector3(1.0, 0, -6.35), 0.0], [&"gear_locker", Vector3(11.4, 0, -5.2), -90.0]],
			[[&"fish_crates", Vector3(-3.8, 0, 5.9), 180.0, NONE, NONE], [&"fish_crates", Vector3(-3.2, 0, -3.0), 0.0, NONE, NONE], [&"fish_crates", Vector3(1.4, 0, -3.0), 6.0, NONE, NONE],
				[&"fish_crates", Vector3(10.7, 0, -2.4), -90.0, NONE, NONE], [&"coats", Vector3(9.4, 1.75, -3.48), 0.0, NONE, P.MUSTARD], [&"notices", Vector3(-1.0, 1.7, -3.48), 0.0, Vector3(1.6, 1.0, 0), NONE],
				[&"stool", Vector3(-9.6, 0, -1.0), 0.0, NONE, P.STEEL], [&"stool", Vector3(3.2, 0, -1.1), 0.0, NONE, P.STEEL], [&"rope_coil", Vector3(-11.0, 0, -2.8), 0.0, NONE, P.SAND],
				[&"barrel", Vector3(-11.2, 0, 2.9), 0.0, NONE, P.TIMBER_DARK], [&"prep_table", Vector3(-1.2, 0, -6.2), 0.0, Vector3(1.7, 0.92, 0.7), NONE], [&"prep_table", Vector3(5.4, 0, -6.25), 0.0, Vector3(2.4, 0.92, 0.8), NONE],
				[&"sink", Vector3(8.6, 0, -6.35), 0.0, Vector3(2.0, 0, 0), NONE], [&"fish_crates", Vector3(3.0, 0, -6.3), 0.0, NONE, NONE]],
			City._circuit(AABB(Vector3(-12, -0.4, -7), Vector3(24, 5.0, 14)), [Vector3(-7.0, 4.44, 1.6), Vector3(0, 4.44, 1.6), Vector3(7.0, 4.44, 1.6), Vector3(0, 4.44, -5.2)], [[Vector3(3.8, 1.25, 6.7), 180.0]], Fixture.COLD, 10.0, 1.3))
		&"cove_chandler": return _plan([[&"tool_chest", Vector3(-4.8, 0, -5.9), 0.0], [&"parts_crate", Vector3(-2.4, 0, -5.85), 0.0], [&"supply_crate", Vector3(0.4, 0, -5.75), 0.0]],
			[[&"stool", Vector3(-2.8, 0, -1.8), 0.0, NONE, OAK], [&"coats", Vector3(5.7, 1.75, -1.2), -90.0, NONE, P.MUSTARD]],
			City._circuit(AABB(Vector3(-6, -0.4, -6.5), Vector3(12, 4.1, 13)), [Vector3(-2.0, 3.54, 2.6), Vector3(2.6, 3.54, 0.0), Vector3(0, 3.54, -4.4)], [[Vector3(1.2, 1.25, 6.2), 180.0]], Fixture.WARM, 8.0, 1.2))
		&"cove_cannery": return _plan([[&"tool_chest", Vector3(-14.4, 0, 0.0), 90.0], [&"parts_crate", Vector3(-14.35, 0, 6.6), 90.0], [&"supply_crate", Vector3(14.25, 0, 0.6), -90.0], [&"supply_crate", Vector3(14.25, 0, 3.0), -90.0, P.TEAL], [&"pantry", Vector3(11.0, 0, -9.4), 0.0],
				[&"armory_case", Vector3(11.4, Cove.LOFT, -9.4), 0.0], [&"armory_case", Vector3(13.4, Cove.LOFT, -9.4), 0.0], [&"gear_locker", Vector3(14.4, Cove.LOFT, -4.0), -90.0], [&"med_cabinet", Vector3(8.2, Cove.LOFT + 1.05, -9.57), 0.0]],
			[[&"desk", Vector3(12.4, Cove.LOFT, -5.8), 0.0, Vector3(1.6, 0.76, 0.8), OAK], [&"chair", Vector3(12.4, Cove.LOFT, -4.8), 180.0, NONE, OAK],
				[&"tins", Vector3(-4.6, 0, -2.4), 4.0, NONE, NONE], [&"tins", Vector3(-3.2, 0, -2.5), -6.0, NONE, NONE], [&"tins", Vector3(-3.9, 0, -1.0), 2.0, NONE, NONE],
				[&"tins", Vector3(2.8, 0, -3.2), 0.0, NONE, NONE], [&"tins", Vector3(2.8, 0, -1.8), 5.0, NONE, NONE], [&"tins", Vector3(13.6, 0, -6.6), 0.0, NONE, NONE],
				[&"tins", Vector3(13.6, 0, -5.2), 3.0, NONE, NONE], [&"prep_table", Vector3(-10.6, 0, -2.2), 0.0, Vector3(3.0, 0.92, 0.9), NONE], [&"stool", Vector3(-9.6, 0, -1.2), 0.0, NONE, P.STEEL],
				[&"stool", Vector3(-11.4, 0, -1.2), 0.0, NONE, P.STEEL], [&"stool", Vector3(-9.0, 0, 3.6), 0.0, NONE, P.STEEL], [&"stool", Vector3(-6.6, 0, 3.7), 0.0, NONE, P.STEEL],
				[&"stool", Vector3(-1.0, 0, 3.6), 0.0, NONE, P.STEEL], [&"stool", Vector3(1.4, 0, 3.5), 0.0, NONE, P.STEEL], [&"fish_crates", Vector3(-12.8, 0, 3.2), 20.0, NONE, NONE],
				[&"fish_crates", Vector3(6.0, 0, 8.9), 180.0, NONE, NONE], [&"fish_crates", Vector3(-3.0, 0, 8.9), 180.0, NONE, NONE], [&"prep_table", Vector3(-4.0, 0, 1.4), 0.0, Vector3(3.0, 0.92, 0.9), NONE],
				[&"workbench", Vector3(14.35, 0, 6.4), -90.0, Vector3(2.2, 0, 0), NONE], [&"bookcase", Vector3(14.5, Cove.LOFT, -7.4), -90.0, Vector3(1.6, 1.9, 0.28), OAK], [&"whiteboard", Vector3(9.71, Cove.LOFT + 1.6, -7.6), 90.0, Vector3(1.8, 1.1, 0), NONE],
				[&"bunk", Vector3(7.4, Cove.LOFT, -8.4), 90.0, NONE, P.NAVY]],
			City._circuit(AABB(Vector3(-15, -0.4, -10), Vector3(30, 7.8, 20)), [Vector3(-10.0, 7.24, 3.0), Vector3(-3.0, 7.24, 3.0), Vector3(4.0, 7.24, 3.0), Vector3(11.0, 7.24, 3.0), Vector3(-7.0, 7.24, -5.0), Vector3(10.0, 7.24, -6.0)], [[Vector3(9.6, 1.25, 9.7), 180.0]], Fixture.COLD, 13.0, 1.6))
		&"cove_smokery": return _plan([[&"pantry", Vector3(0.4, 0, -3.9), 0.0], [&"parts_crate", Vector3(3.2, 0, -3.85), 0.0]],
			[], {})
		&"cove_yard": return _plan([[&"tool_chest", Vector3(-6.4, 0, 2.0), 90.0], [&"tool_chest", Vector3(-6.4, 0, 5.0), 90.0], [&"parts_crate", Vector3(0.0, 0, -9.35), 0.0], [&"gear_locker", Vector3(6.4, 0, -6.4), -90.0], [&"supply_crate", Vector3(-3.4, 0, -9.25), 0.0]],
			[], City._circuit(AABB(Vector3(-7, -0.4, -10), Vector3(14, 6.4, 20)), [Vector3(-3.6, 5.84, 4.0), Vector3(3.6, 5.84, 4.0), Vector3(0, 5.84, -5.0)], [[Vector3(5.4, 1.25, 9.7), 180.0]], Fixture.COLD, 11.0, 1.5))
	return {}


static func _plan(boxes: Array, furniture: Array, circuit: Dictionary) -> Dictionary:
	return {"boxes": boxes, "furniture": furniture, "barriers": [], "circuits": [circuit] if not circuit.is_empty() else []}


## 7.6 by 10: a room and a kitchen, and two bedrooms over them.
static func _house(bedroom: Array, tint: Color) -> Dictionary:
	var up := Cove.UP
	return {"boxes": [bedroom, [&"pantry", Vector3(-2.9, 0, -4.4), 0.0], [&"cooler", Vector3(0.4, 0, -4.33), 0.0], [&"med_cabinet", Vector3(2.6, up + 1.05, -4.57), 0.0]],
		"furniture": [[&"sofa", Vector3(-3.0, 0, 1.2), 90.0, Vector3(1.8, 0, 0), tint], [&"low_table", Vector3(-1.5, 0, 1.2), 90.0, Vector3(1.0, 0.42, 0.55), OAK], [&"rug", Vector3(-1.2, 0, 1.4), 0.0, Vector3(2.4, 0, 2.8), tint],
			[&"table", Vector3(-1.4, 0, -2.6), 0.0, Vector3(1.3, 0.76, 0.8), OAK],
			[&"home_bed", Vector3(-2.72, up, 1.3), 0.0, NONE, tint], [&"home_bed", Vector3(-2.72, up, -3.6), 0.0, NONE, P.MUSTARD],
			[&"curtains", Vector3(1.5, 0.8, 4.69), 180.0, Vector3(1.9, 1.5, 0), tint], [&"bookcase", Vector3(-3.33, 0, 3.5), 90.0, Vector3(1.3, 1.9, 0.28), OAK], [&"pot_plant", Vector3(0.45, 0, 4.25), 0.0, NONE, P.BRICK],
			[&"picture", Vector3(-3.49, 1.65, 1.2), 90.0, Vector3(1.2, 0.8, 0), P.TEAL], [&"picture", Vector3(-2.0, 1.6, -1.29), 0.0, Vector3(0.7, 0.55, 0), P.BRICK], [&"coats", Vector3(1.5, 1.7, -1.29), 0.0, NONE, P.MUSTARD],
			[&"chair", Vector3(-1.75, 0, -1.95), 180.0, NONE, OAK], [&"chair", Vector3(-0.5, 0, -2.6), -90.0, NONE, OAK],
			[&"curtains", Vector3(-1.6, up + 0.8, 4.69), 180.0, Vector3(1.2, 1.4, 0), SAIL], [&"curtains", Vector3(1.6, up + 0.8, 4.69), 180.0, Vector3(1.2, 1.4, 0), SAIL], [&"curtains", Vector3(-1.6, up + 0.8, -4.69), 0.0, Vector3(1.2, 1.3, 0), SAIL],
			[&"rug", Vector3(-1.3, up, 1.7), 0.0, Vector3(1.6, 0, 2.2), tint], [&"rug", Vector3(-1.3, up, -3.1), 0.0, Vector3(1.6, 0, 2.2), P.MUSTARD],
			[&"picture", Vector3(-3.49, up + 1.6, 1.4), 90.0, Vector3(0.7, 0.55, 0), P.NAVY], [&"picture", Vector3(-3.49, up + 1.6, -3.4), 90.0, Vector3(1.2, 0.8, 0), P.GREEN],
			[&"table", Vector3(-1.7, up, -0.4), 0.0, Vector3(1.1, 0.76, 0.6), OAK], [&"chair", Vector3(-1.7, up, -0.95), 0.0, NONE, OAK], [&"pot_plant", Vector3(0.2, up, 4.2), 0.0, NONE, P.MUSTARD]],
		"barriers": [],
		"circuits": [
			City._circuit(AABB(Vector3(-3.8, -0.4, -5), Vector3(7.6, 3.2, 10)), [Vector3(-1.0, 2.74, 2.2), Vector3(-0.4, 2.74, -3.0)], [[Vector3(-0.5, 1.25, 4.7), 180.0]], Fixture.WARM, 7.0, 1.1),
			City._circuit(AABB(Vector3(-3.8, up - 0.24, -5), Vector3(7.6, 2.9, 10)), [Vector3(-1.4, up + 2.56, 2.4), Vector3(-1.4, up + 2.56, -2.4), Vector3(2.4, up + 2.56, -3.0)], [[Vector3(0.82, up + 1.25, -1.2), 90.0]], Fixture.WARM, 6.0, 1.0)]}
