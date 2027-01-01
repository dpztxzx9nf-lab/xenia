extends RefCounted
## What a garage puts on a helicopter: armor at the nose and a rack in the hold. The parts of vehicles
## on wheels are in car_part_meshes.gd.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const STEEL := Color("8A939C")
const STEEL_DARK := Color("4A535C")


static func fit_kit(craft: Node3D, armor: bool, trunk: bool) -> void:
	var hub := _hub_of(craft)
	if hub == null:
		return
	var old := hub.get_node_or_null(^"GarageKit")
	if old:
		hub.remove_child(old)
		old.free()
	if not armor and not trunk:
		return
	var kit := Node3D.new()
	kit.name = "GarageKit"
	hub.add_child(kit)
	if armor:
		Kit.box(kit, Vector3(0, 0.72, -2.55), Vector3(1.15, 0.1, 0.1), STEEL)
		for x: float in [-0.48, 0.48]:
			Kit.box(kit, Vector3(x, 0.95, -2.42), Vector3(0.08, 0.52, 0.08), STEEL_DARK)
	if trunk:
		Kit.box(kit, Vector3(0, 0.42, 0.85), Vector3(1.35, 0.08, 1.4), STEEL_DARK)
		for x: float in [-0.62, 0.62]:
			Kit.box(kit, Vector3(x, 0.62, 0.85), Vector3(0.06, 0.4, 1.35), STEEL)


static func _hub_of(craft: Node3D) -> Node3D:
	var model: Variant = craft.get("model")
	if model is Node3D and (model as Node3D).get("hub") is Node3D:
		return (model as Node3D).hub
	return craft.get_node_or_null(^"Hub") as Node3D
