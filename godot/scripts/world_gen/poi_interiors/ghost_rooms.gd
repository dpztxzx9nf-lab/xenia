extends RefCounted
## What stands inside the buildings of Silver Gulch, in the same terms as room_plans.gd and in the
## frames that poi_kit_ghost.gd draws them in: front to +z, floor at y = 0.
##
## Nobody took much when they left. What is worth a fight is where it always was: in the
## strongroom, in the sheriff's back room, and upstairs with whoever paid for the best bed.

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Ghost := preload("res://scripts/world_gen/poi/poi_kit_ghost.gd")
const City := preload("res://scripts/world_gen/poi_interiors/city_rooms.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const NONE := Vector3.ZERO
const PAD := &"silver_gulch"
const PLANS: Array[StringName] = [&"gulch_assay", &"gulch_goods", &"gulch_barber", &"gulch_wire", &"gulch_smithy", &"gulch_coffins", &"gulch_bank", &"gulch_jail", &"gulch_press"]
const OAK := Color("8f6a45")


## As room_plans.gd's SHELLS: [pad, x, z, yaw, floor over the pad, plan].
static func shells() -> Array[Array]:
	var found: Array[Array] = []
	for row in Ghost.SHOPS:
		found.append([PAD, row[0], row[1], row[2], Ghost.FLOOR, PLANS[row[8]]])
	for i in Ghost.HALLS.size():
		var row := Ghost.HALLS[i]
		found.append([PAD, row[0], row[1], row[2], Ghost.FLOOR, [&"gulch_saloon", &"gulch_hotel"][i]])
	for i in Ghost.CABINS.size():
		found.append([PAD, Ghost.CABINS[i].x, Ghost.CABINS[i].y, Ghost.CABINS[i].z, Ghost.FLOOR, &"mine_shack_armed" if i == 4 else &"mine_shack"])
	found.append([PAD, Ghost.LIVERY.x, Ghost.LIVERY.y, Ghost.LIVERY.z, Ghost.FLOOR, &"mill_barn"])
	found.append([PAD, Ghost.CHURCH.x, Ghost.CHURCH.y, Ghost.CHURCH.z, Ghost.FLOOR, &"mill_church"])
	return found


## An empty plan for a name that is not one of the ghost town's.
static func plan_of(what: StringName) -> Dictionary:
	match what:
		&"gulch_assay": return _shop(10.0, 12.0, [[&"tool_chest", Vector3(-3.6, 0, -5.4), 0.0], [&"supply_crate", Vector3(-1.4, 0, -5.25), 0.0]],
			[[&"chair", Vector3(3.4, 0, 3.6), -120.0, NONE, OAK], [&"bookcase", Vector3(1.2, 0, -5.5), 0.0, Vector3(1.2, 1.9, 0.28), OAK]])
		&"gulch_goods": return _shop(14.0, 16.0, [[&"pantry", Vector3(-5.8, 0, -7.4), 0.0], [&"supply_crate", Vector3(-3.6, 0, -7.25), 0.0], [&"parts_crate", Vector3(-1.2, 0, -7.35), 0.0]],
			[[&"stool", Vector3(-1.4, 0, 0.0), 0.0, NONE, OAK]])
		&"gulch_barber": return _shop(11.0, 12.0, [[&"med_cabinet", Vector3(-0.2, 1.05, -5.57), 0.0], [&"med_cart", Vector3(1.4, 0, -5.4), 0.0]],
			[[&"chair", Vector3(4.4, 0, 1.0), -90.0, NONE, OAK], [&"chair", Vector3(4.4, 0, 2.2), -90.0, NONE, OAK], [&"coats", Vector3(5.2, 1.75, 3.6), -90.0, NONE, P.NAVY]])
		&"gulch_wire": return _shop(10.0, 12.0, [[&"gear_locker", Vector3(-4.3, 0, -5.4), 0.0], [&"parts_crate", Vector3(-2.2, 0, -5.35), 0.0]],
			[[&"desk", Vector3(3.6, 0, 1.2), -90.0, Vector3(1.4, 0.76, 0.7), OAK], [&"chair", Vector3(2.8, 0, 1.2), 90.0, NONE, OAK]])
		&"gulch_smithy": return _shop(13.0, 13.0, [[&"tool_chest", Vector3(0.4, 0, -5.9), 0.0], [&"parts_crate", Vector3(2.4, 0, -5.85), 0.0]], [], Vector3(0, 1.25, 6.2))
		&"gulch_coffins": return _shop(10.0, 12.0, [[&"gear_locker", Vector3(-4.3, 0, -5.4), 0.0], [&"supply_crate", Vector3(-2.0, 0, -5.25), 0.0]],
			[[&"chair", Vector3(3.6, 0, 3.0), -90.0, NONE, OAK]])
		&"gulch_bank": return _shop(13.0, 14.0, [[&"armory_case", Vector3(-4.6, 0, -6.4), 0.0], [&"armory_case", Vector3(-2.6, 0, -6.4), 0.0], [&"supply_crate", Vector3(0.4, 0, -6.25), 0.0, P.STEEL_DARK], [&"gear_locker", Vector3(3.4, 0, -6.4), 0.0]],
			[[&"desk", Vector3(4.6, 0, 3.4), -90.0, Vector3(1.6, 0.78, 0.8), OAK], [&"chair", Vector3(3.6, 0, 3.4), 90.0, NONE, OAK]])
		&"gulch_jail": return _shop(14.0, 14.0, [[&"armory_case", Vector3(2.4, 0, -6.4), 0.0], [&"gear_locker", Vector3(6.4, 0, -4.0), -90.0], [&"supply_crate", Vector3(-3.8, 0, -6.1), 0.0]],
			[[&"chair", Vector3(3.6, 0, -0.4), 0.0, NONE, OAK], [&"coats", Vector3(-6.7, 1.75, 4.6), 90.0, NONE, P.BRICK_DARK], [&"stool", Vector3(-3.4, 0, -0.6), 0.0, NONE, OAK]])
		&"gulch_press": return _shop(10.0, 12.0, [[&"parts_crate", Vector3(-3.8, 0, -5.35), 0.0], [&"pantry", Vector3(-1.4, 0, -5.4), 0.0]],
			[[&"table", Vector3(3.6, 0, 1.6), 90.0, Vector3(2.2, 0.8, 0.8), OAK]])
		&"gulch_saloon": return _hall(20.0, [[&"pantry", Vector3(-7.4, 0, -7.4), 0.0], [&"cooler", Vector3(-5.4, 0, -7.33), 0.0]],
			[[&"round_table", Vector3(3.6, 0, 4.4), 0.0, NONE, OAK], [&"chair", Vector3(3.6, 0, 5.4), 180.0, NONE, OAK], [&"chair", Vector3(4.5, 0, 4.0), -70.0, NONE, OAK], [&"chair", Vector3(2.5, 0, 4.2), 100.0, NONE, OAK],
				[&"round_table", Vector3(0.6, 0, -1.6), 0.0, NONE, OAK], [&"chair", Vector3(-0.4, 0, -1.3), 80.0, NONE, OAK], [&"chair", Vector3(1.7, 0, -1.9), -80.0, NONE, OAK],
				[&"round_table", Vector3(4.6, 0, -4.2), 0.0, NONE, OAK], [&"chair", Vector3(4.4, 0, -5.2), 10.0, NONE, OAK], [&"stool", Vector3(0.6, 0, -6.0), 0.0, NONE, OAK],
				[&"stool", Vector3(-5.4, 0, -2.4), 0.0, NONE, OAK], [&"stool", Vector3(-5.4, 0, 0.2), 0.0, NONE, OAK], [&"stool", Vector3(-5.4, 0, 2.6), 0.0, NONE, OAK]])
		&"gulch_hotel": return _hall(18.0, [[&"pantry", Vector3(-6.4, 0, -7.4), 0.0], [&"cooler", Vector3(-4.4, 0, -7.33), 0.0]],
			[[&"sofa", Vector3(3.4, 0, 6.6), 180.0, Vector3(1.8, 0, 0), P.BRICK_DARK], [&"low_table", Vector3(3.4, 0, 5.2), 0.0, Vector3(1.1, 0.42, 0.6), OAK], [&"rug", Vector3(0, 0, 3.4), 0.0, Vector3(3.0, 0, 4.4), P.BRICK_DARK],
				[&"sofa", Vector3(-8.0, 0, 5.6), 90.0, Vector3(1.8, 0, 0), P.GREEN], [&"pot_plant", Vector3(-8.0, 0, 7.1), 0.0, NONE, P.BRICK],
				[&"table", Vector3(-1.2, 0, -5.6), 0.0, Vector3(2.4, 0.78, 1.0), OAK], [&"chair", Vector3(-1.2, 0, -4.7), 180.0, NONE, OAK]])
	return {}


static func _shop(wide: float, deep: float, boxes: Array, furniture: Array, switch := Vector3.INF) -> Dictionary:
	var spot := switch if switch != Vector3.INF else Vector3(1.0, 1.25, deep * 0.5 - 0.3)
	return {"boxes": boxes, "furniture": furniture, "barriers": [],
		"circuits": [City._circuit(AABB(Vector3(-wide * 0.5, -0.4, -deep * 0.5), Vector3(wide, 3.9, deep)), [Vector3(-1.6, 3.34, 2.4), Vector3(0, 3.34, -deep * 0.5 + 2.4)], [[spot, 180.0]], Fixture.WARM, 8.0, 1.1)]}


## Both floors of the saloon or the hotel. Upstairs they differ only in how wide they are.
static func _hall(wide: float, boxes: Array, furniture: Array) -> Dictionary:
	var up := Ghost.UP
	var left := -wide * 0.5 + 0.3
	boxes = boxes + [[&"armory_case", Vector3(left + 0.35, up, 6.7), 90.0], [&"gear_locker", Vector3(left + 0.35, up, -6.4), 90.0], [&"supply_crate", Vector3(left + 7.6, up, -7.25), 0.0], [&"med_cabinet", Vector3(left + 0.13, up + 1.05, 1.2), 90.0]]
	furniture = furniture + [[&"bed", Vector3(left + 4.0, up, 3.7), 0.0, NONE, P.BRICK_DARK], [&"rug", Vector3(left + 7.0, up, 5.4), 0.0, Vector3(2.8, 0, 2.2), P.NAVY], [&"desk", Vector3(left + 12.4, up, 7.2), 180.0, Vector3(1.4, 0.76, 0.6), OAK],
		[&"bed", Vector3(left + 3.4, up, -6.6), 0.0, NONE, P.GREEN], [&"chair", Vector3(left + 5.4, up, -6.9), 20.0, NONE, OAK],
		[&"bed", Vector3(left + 3.4, up, 1.2), 180.0, NONE, P.SKY], [&"stool", Vector3(left + 5.2, up, 1.7), 0.0, NONE, OAK], [&"picture", Vector3(left + 6.6, up + 1.6, 2.24), 180.0, Vector3(0.9, 0.7, 0), P.BRICK]]
	var low := up - 0.28
	var high := up + 3.04
	return {"boxes": boxes, "furniture": furniture, "barriers": [],
		"circuits": [
			City._circuit(AABB(Vector3(-wide * 0.5, -0.4, -8), Vector3(wide, up + 0.1, 16)), [Vector3(-3.4, low, 3.0), Vector3(3.4, low, 3.0), Vector3(-1.0, low, -5.4)], [[Vector3(1.2, 1.25, 7.7), 180.0]], Fixture.WARM, 10.0, 1.2),
			City._circuit(AABB(Vector3(-wide * 0.5, up - 0.3, -8), Vector3(wide, 3.6, 16)), [Vector3(-1.0, high, 5.2), Vector3(left + 3.0, high, -5.2), Vector3(left + 3.0, high, -0.2), Vector3(wide * 0.5 - 2.6, high, -3.0)], [[Vector3(1.1, up + 1.25, 7.7), 180.0]], Fixture.WARM, 8.0, 1.0)]}
