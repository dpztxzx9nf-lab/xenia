extends RefCounted
## What stands inside the shops, homes, barns and the rest of Millbrook, in the same terms as
## room_plans.gd and in the frames that poi_kit_farm.gd draws them in: front to +z, floor at y = 0.
##
## The barns have tools below and guns in the hay above. The church took people in, so food and
## medicine went there.

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Farm := preload("res://scripts/world_gen/poi/poi_kit_farm.gd")
const City := preload("res://scripts/world_gen/poi_interiors/city_rooms.gd")
const Suburb := preload("res://scripts/world_gen/poi_interiors/suburb_rooms.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const PAD := &"millbrook"


## As room_plans.gd's SHELLS: [pad, x, z, yaw, floor over the pad, plan].
static func shells() -> Array[Array]:
	var found: Array[Array] = []
	for row in Farm.STORES:
		if row[8] != &"":
			found.append([PAD, row[0], row[1], row[2], Farm.FLOOR, row[8]])
	for i in Farm.HOUSES.size():
		var row := Farm.HOUSES[i]
		var plan := String(Suburb.HOMES[row[3]])
		found.append([PAD, row[0], row[1], row[2], Farm.FLOOR, StringName(plan + "_armed" if i >= 4 else plan)])
	for barn in Farm.BARNS:
		found.append([PAD, barn.x, barn.y, barn.z, Farm.FLOOR, &"mill_barn"])
	for row: Array in [[Farm.CHURCH, &"mill_church"], [Farm.ELEVATOR, &"mill_elevator"], [Farm.DEPOT, &"mill_depot"]]:
		found.append([PAD, row[0].x, row[0].y, row[0].z, Farm.FLOOR, row[1]])
	return found


## An empty plan for a name that is not one of Millbrook's.
static func plan_of(what: StringName) -> Dictionary:
	match what:
		&"mill_barn": return {"boxes": [[&"tool_chest", Vector3(-6.6, 0, -2.6), 90.0], [&"parts_crate", Vector3(-6.5, 0, -5.6), 90.0], [&"armory_case", Vector3(0.6, Farm.LOFT, -10.1), 0.0], [&"gear_locker", Vector3(-1.8, Farm.LOFT, -10.3), 0.0]],
			"furniture": [], "barriers": [],
			"circuits": [City._circuit(AABB(Vector3(-7.4, -0.4, -11), Vector3(14.8, 10.4, 22)), [Vector3(-3.0, Farm.LOFT - 0.3, -6.0), Vector3(3.0, Farm.LOFT - 0.3, -6.0), Vector3(0.3, 9.74, 5.0)], [[Vector3(3.2, 1.25, 10.7), 180.0]], Fixture.WARM, 13.0, 1.8)]}
		&"mill_church": return {"boxes": [[&"supply_crate", Vector3(3.5, 0.24, -8.0), 0.0], [&"med_cart", Vector3(1.2, 0.24, -8.2), 0.0], [&"pantry", Vector3(3.8, 0, 8.3), 180.0]],
			"furniture": [], "barriers": [],
			"circuits": [City._circuit(AABB(Vector3(-5, -0.4, -9), Vector3(10, 9.6, 18)), [Vector3(0.3, 9.09, -4.5), Vector3(0.3, 9.09, 2.5)], [[Vector3(1.9, 1.25, 8.7), 180.0]], Fixture.WARM, 13.0, 1.8)]}
		&"mill_elevator": return {"boxes": [[&"tool_chest", Vector3(5.3, 0, 4.2), -90.0], [&"parts_crate", Vector3(1.4, 0, 5.2), 180.0], [&"gear_locker", Vector3(0, 0, -5.4), 0.0]],
			"furniture": [], "barriers": [],
			"circuits": [City._circuit(AABB(Vector3(-6, -0.4, -6), Vector3(12, 5.4, 12)), [Vector3(-2.6, 4.94, 0), Vector3(2.6, 4.94, 0)], [[Vector3(-5.7, 1.25, 3.0), 90.0]], Fixture.COLD, 9.0, 1.3)]}
		&"mill_depot": return {"boxes": [[&"gear_locker", Vector3(5.7, 0, 2.6), 180.0], [&"med_cabinet", Vector3(1.2, 1.05, -2.77), 0.0], [&"parts_crate", Vector3(5.5, 0, -2.4), 0.0]],
			"furniture": [], "barriers": [],
			"circuits": [City._circuit(AABB(Vector3(-6.5, -0.4, -3.2), Vector3(13, 3.6, 6.4)), [Vector3(-3.4, 3.14, 0.8), Vector3(3.0, 3.14, 0)], [[Vector3(-1.4, 1.25, 2.9), 180.0]], Fixture.WARM, 7.0, 1.1)]}
	return {}
