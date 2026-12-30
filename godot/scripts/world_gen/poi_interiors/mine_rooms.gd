extends RefCounted
## What stands inside the buildings and the tunnels of Cinder Ridge, in the same terms as
## room_plans.gd and in the frames that poi_kit_mine.gd draws them in: front to +z, floor at y = 0.
##
## Tools lie where they were used. What is worth a fight is where the company kept it locked, in
## the powder magazine and the office, and where somebody carried it in to hide: down the drifts.

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Mine := preload("res://scripts/world_gen/poi/poi_kit_mine.gd")
const City := preload("res://scripts/world_gen/poi_interiors/city_rooms.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const OAK := Color("8f6a45")
const NONE := Vector3.ZERO
const PAD := &"cinder_ridge"
const PATH := 0.0  # The tunnels go straight in from the yard.


## As room_plans.gd's SHELLS: [pad, x, z, yaw, floor over the pad, plan].
static func shells() -> Array[Array]:
	var found: Array[Array] = []
	for i in Mine.SHEDS.size():
		var row := Mine.SHEDS[i]
		found.append([PAD, row[0], row[1], row[2], Mine.FLOOR, [&"mine_shop", &"mine_office", &"mine_change"][i]])
	for row in Mine.STORES:
		if row[7] != &"":
			found.append([PAD, row[0], row[1], row[2], Mine.FLOOR, row[7]])
	for i in Mine.SHACKS.size():
		found.append([PAD, Mine.SHACKS[i].x, Mine.SHACKS[i].y, Mine.SHACKS[i].z, Mine.FLOOR, &"mine_shack_armed" if i % 4 == 3 else &"mine_shack"])
	found.append([PAD, Mine.MILL.x, Mine.MILL.y, Mine.MILL.z, Mine.FLOOR, &"mine_mill"])
	found.append([PAD, Mine.SHAFT.x, Mine.SHAFT.y + 24.0, Mine.SHAFT.z, Mine.FLOOR, &"mine_engine"])
	found.append([PAD, Mine.MAGAZINE.x, Mine.MAGAZINE.y, Mine.MAGAZINE.z, Mine.FLOOR, &"mine_magazine"])
	found.append([PAD, -117.0, -75.0, 0.0, PATH, &"mine_drifts"])
	found.append([PAD, -159.0, -87.0, 0.0, PATH, &"mine_stope"])
	return found


## An empty plan for a name that is not one of the mine's.
static func plan_of(what: StringName) -> Dictionary:
	match what:
		&"mine_shop": return _plan([[&"tool_chest", Vector3(9.3, 0, -2.6), -90.0], [&"parts_crate", Vector3(9.2, 0, -5.4), -90.0], [&"parts_crate", Vector3(-9.2, 0, -4.6), 90.0, P.TEAL], [&"gear_locker", Vector3(4.4, 0, -6.86), 0.0]],
			City._circuit(AABB(Vector3(-10, -0.4, -7.5), Vector3(20, 9.4, 15)), [Vector3(-6.0, 5.06, 0), Vector3(0.0, 5.06, 0), Vector3(6.0, 5.06, 0)], [[Vector3(0, 1.25, 7.2), 180.0]], Fixture.COLD, 9.0, 1.3))
		&"mine_office": return _plan([[&"armory_case", Vector3(6.2, 0, 2.6), -90.0], [&"gear_locker", Vector3(2.7, 0, 4.4), 180.0], [&"pantry", Vector3(-6.4, 0, -3.0), 90.0]],
			City._circuit(AABB(Vector3(-7, -0.4, -5), Vector3(14, 4.0, 10)), [Vector3(-3.0, 3.44, 1.0), Vector3(4.4, 3.44, 0)], [[Vector3(1.4, 1.25, 4.7), 180.0]], Fixture.WARM, 7.0, 1.1))
		&"mine_change": return _plan([[&"gear_locker", Vector3(-1.6, 0, -4.4), 0.0], [&"gear_locker", Vector3(0.0, 0, -4.4), 0.0], [&"gear_locker", Vector3(1.6, 0, -4.4), 0.0], [&"med_cart", Vector3(8.3, 0, 2.8), -90.0], [&"pantry", Vector3(-8.4, 0, 2.8), 90.0]],
			City._circuit(AABB(Vector3(-9, -0.4, -5), Vector3(18, 4.2, 10)), [Vector3(-4.6, 3.64, 1.4), Vector3(4.6, 3.64, 1.4)], [[Vector3(-3.6, 1.25, 4.7), 180.0]], Fixture.COLD, 8.0, 1.2))
		&"mine_shack": return _shack([&"gear_locker", Vector3(0.6, 0, -3.4), 0.0])
		&"mine_shack_armed": return _shack([&"armory_case", Vector3(0.6, 0, -3.4), 0.0])
		&"mine_mill": return _plan([[&"tool_chest", Vector3(-9.3, 0, 12.0), 90.0], [&"parts_crate", Vector3(-9.2, 0, 15.6), 90.0], [&"gear_locker", Vector3(0.4, 0, -18.4), 0.0], [&"armory_case", Vector3(-7.4, 3.6, -17.4), 0.0], [&"parts_crate", Vector3(-9.0, 3.6, -11.0), 90.0]],
			City._circuit(AABB(Vector3(-10, -0.4, -19), Vector3(20, 18.4, 38)), [Vector3(-2.0, 7.5, 12.0), Vector3(-2.0, 11.8, 0.0), Vector3(-2.0, 16.86, -13.0)], [[Vector3(1.0, 1.25, 18.7), 180.0]], Fixture.COLD, 15.0, 1.8))
		&"mine_engine": return _plan([[&"tool_chest", Vector3(-6.3, 0, 2.8), 90.0], [&"parts_crate", Vector3(-6.2, 0, -3.4), 90.0], [&"gear_locker", Vector3(0, 0, -4.4), 0.0]],
			City._circuit(AABB(Vector3(-7, -0.4, -5), Vector3(14, 5.6, 10)), [Vector3(-3.4, 5.04, 1.4), Vector3(3.4, 5.04, 1.4)], [[Vector3(2.2, 1.25, 4.7), 180.0]], Fixture.WARM, 9.0, 1.3))
		&"mine_magazine": return _plan([[&"armory_case", Vector3(-0.4, 0, -3.3), 0.0], [&"armory_case", Vector3(2.4, 0, -3.3), 0.0], [&"supply_crate", Vector3(3.6, 0, 0.4), -90.0]],
			City._circuit(AABB(Vector3(-4.5, -0.4, -4), Vector3(9, 3.6, 8)), [Vector3(0, 3.11, 0)], [[Vector3(1.5, 1.25, 3.7), 180.0]], Fixture.WARM, 7.0, 1.0))
		&"mine_drifts": return _plan([[&"tool_chest", Vector3(8.3, 0, -7.2), -90.0], [&"parts_crate", Vector3(-8.2, 0, 7.4), 90.0], [&"supply_crate", Vector3(-2.1, 0, -33.0), 90.0]],
			City._circuit(AABB(Vector3(-46, -0.4, -40), Vector3(116, 4.8, 91)), [Vector3(0, 4.36, 0), Vector3(-6, 4.36, -6), Vector3(18, 4.36, 0), Vector3(36, 4.36, 0), Vector3(54, 4.36, 0), Vector3(0, 4.36, 24), Vector3(0, 4.36, 42), Vector3(0, 4.36, -24), Vector3(-30, 4.36, 0)], [[Vector3(-9.0, 1.25, -8.5), 90.0]], Fixture.WARM, 9.0, 1.2))
		&"mine_stope": return {"boxes": [[&"armory_case", Vector3(0, 0, -8.3), 0.0], [&"gear_locker", Vector3(-2.4, 0, -4.6), 90.0]], "furniture": [], "barriers": [], "circuits": []}
	return {}


static func _plan(boxes: Array, circuit: Dictionary) -> Dictionary:
	return {"boxes": boxes, "furniture": [], "barriers": [], "circuits": [circuit]}


static func _shack(bedroom: Array) -> Dictionary:
	return {"boxes": [bedroom, [&"pantry", Vector3(2.9, 0, 2.2), -90.0]],
		"furniture": [[&"bed", Vector3(2.5, 0, -2.6), 0.0, NONE, P.BRICK_DARK], [&"rug", Vector3(0.95, 0, -2.0), 0.0, Vector3(1.3, 0, 1.8), P.BRICK_DARK], [&"bookcase", Vector3(-3.03, 0, -2.0), 90.0, Vector3(1.3, 1.9, 0.28), OAK],
			[&"table", Vector3(1.1, 0, 1.6), 0.0, Vector3(1.2, 0.76, 0.75), OAK], [&"chair", Vector3(1.4, 0, 2.3), 180.0, NONE, OAK], [&"chair", Vector3(0.8, 0, 0.9), 0.0, NONE, OAK],
			[&"curtains", Vector3(1.6, 0.9, 3.69), 180.0, Vector3(1.6, 1.3, 0), P.MUSTARD], [&"picture", Vector3(1.5, 1.6, -0.29), 0.0, Vector3(1.2, 0.8, 0), P.GREEN], [&"coats", Vector3(-2.45, 1.7, -0.29), 0.0, NONE, P.NAVY]], "barriers": [],
		"circuits": [City._circuit(AABB(Vector3(-3.5, -0.4, -4), Vector3(7, 3.2, 8)), [Vector3(0, 2.74, 1.6), Vector3(0, 2.74, -2.0)], [[Vector3(0.1, 1.25, 3.7), 180.0]], Fixture.WARM, 6.0, 1.0)]}
