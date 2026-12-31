extends Node3D
## The inside of one place, put up from a plan of room_plans.gd: what there is to search and to
## break, the furniture in one mesh and one body, and the lights with their switches.
##
## It stands in its building's own frame. The shell round it belongs to somebody else.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Plans := preload("res://scripts/world_gen/poi_interiors/room_plans.gd")
const Box := preload("res://scripts/world_gen/poi_interiors/poi_container.gd")
const Barrier := preload("res://scripts/world_gen/poi_interiors/wood_barrier.gd")
const Circuit := preload("res://scripts/world_gen/poi_interiors/light_circuit.gd")
const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Shapes := preload("res://scripts/world_gen/poi_interiors/interior_meshes.gd")
const Furniture := preload("res://scripts/world_gen/poi_interiors/room_furniture.gd")
const Break := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const Kit := preload("res://scripts/map_kit.gd")

const FAR := 80.0

var pad := &""
var archetype := &""
var boxes: Array[Box] = []
var barriers: Array[Barrier] = []
var circuits: Array[Circuit] = []


## Where the inside of a row of room_plans.gd's shells() stands, in world metres.
static func stand_of(row: Array) -> Transform3D:
	var ground: Dictionary = Places.field().poi(row[0])
	var foot: float = Places.QUAY_TOP + 1.0 if is_nan(row[4]) else float(ground["height"]) + float(row[4])
	return Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), Vector3(ground["x"] + row[1], foot, ground["z"] + row[2]))


func setup(what: StringName, place: StringName) -> void:
	name = "Room" + String(what).get_slice(":", 0).to_pascal_case()
	pad = place
	archetype = StringName(String(what).get_slice(":", 0))
	var plan := Plans.plan_of(what)
	for row: Array in plan["boxes"]:
		var made := Box.new()
		made.furnish(row[0], pad, row[1], deg_to_rad(row[2]), row[3] if row.size() > 3 else null)
		add_child(made)
		boxes.append(made)
	for row: Array in plan["barriers"]:
		var made := Barrier.new()
		made.stand_in(row[0], pad, row[1], deg_to_rad(row[2]), row[3], row[4])
		add_child(made)
		barriers.append(made)
	_furnish(plan["furniture"])
	for row: Dictionary in plan["circuits"]:
		var made := Circuit.new()
		made.setup(row, row.get("on", false))
		add_child(made)
		circuits.append(made)


## All the furniture is one draw and one body.
func _furnish(rows: Array) -> void:
	if rows.is_empty():
		return
	var kit := Kit.new()
	kit.ground_shade = false
	var body := StaticBody3D.new()
	body.name = "Furniture"
	body.collision_mask = 0
	body.set_meta(&"surface", "wood")
	for row: Array in rows:
		kit.frame = Transform3D(Basis(Vector3.UP, deg_to_rad(row[2])), row[1])
		for solid: Array in Furniture.furnish(kit, row[0], row[3], row[4] if row[4] is Color else Color.WHITE):
			var shape := CollisionShape3D.new()
			var block := BoxShape3D.new()
			block.size = solid[1]
			shape.shape = block
			shape.transform = kit.frame * Transform3D(Basis.IDENTITY, solid[0])
			body.add_child(shape)
	var shown: MeshInstance3D = kit.commit(body, Break.wood())["main"]
	shown.set_meta(&"lod", &"detail")
	shown.visibility_range_end = FAR
	add_child(body)


func fixtures() -> Array[Fixture]:
	var all: Array[Fixture] = []
	for circuit in circuits:
		all.append_array(circuit.fixtures)
	return all


## A hole this wide was blown in an inside wall. A cabinet that hung there drops to the floor
## beside it, still to be searched, and a switch is gone with the plaster it was on.
func let_down(at: Vector3, wide: float) -> void:
	for box in boxes:
		if not box.hangs() or box.global_position.distance_to(at) > 3.0:
			continue
		var half := box.size_of().x * 0.5
		if _wall_behind(box, -half + 0.04) and _wall_behind(box, half - 0.04):
			continue
		var gap := box.to_local(at).x
		var aside := maxf(wide * 0.5 + half + 0.1 - absf(gap), 0.0) * (-1.0 if gap > 0.0 else 1.0)
		box.drop(aside, Plans.LOW if to_local(at).y < Plans.UP else Plans.UP)
	for circuit in circuits:
		for switch: Circuit.Switch in circuit.switches.duplicate():
			if switch.global_position.distance_to(at) < 3.0 and not _wall_behind(switch, 0.0):
				circuit.switches.erase(switch)
				switch.queue_free()


func _wall_behind(thing: Node3D, x: float) -> bool:
	var deep := (thing as Box).size_of().z * 0.5 if thing is Box else 0.0
	var y := 0.4 if thing is Box else 0.0
	var ray := PhysicsRayQueryParameters3D.create(thing.to_global(Vector3(x, y, -deep + 0.04)), thing.to_global(Vector3(x, y, -deep - 0.1)), 1)
	if thing is CollisionObject3D:
		ray.exclude = [(thing as CollisionObject3D).get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## The floating origin moved: every solid part has to be there in this very step.
func settle() -> void:
	force_update_transform()
	for list: Array in [boxes, barriers, fixtures()]:
		for body: Node3D in list:
			body.force_update_transform()
	var furniture := get_node_or_null(^"Furniture") as Node3D
	if furniture:
		furniture.force_update_transform()
