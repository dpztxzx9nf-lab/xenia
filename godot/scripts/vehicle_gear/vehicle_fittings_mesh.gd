extends RefCounted
## The bullbar, the panniers and the rack that go on a vehicle, see vehicle_fittings.gd.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Gear := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")

const STEEL := Color("8A939C")
const STEEL_DARK := Color("4A535C")
const YELLOW := Color("E2B02A")
## How far the rack moves from over the tail of the muscle car: over the truck's bed, and behind the
## buggy's seats.
const RACK_AT := {"pickup_truck": Vector3(0, 0.74, -0.42), "dune_buggy": Vector3(0, -0.10, 0.72)}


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
	var heli := craft.is_in_group("aircraft")
	var profile: Variant = craft.get("profile")
	if profile is Dictionary and (profile as Dictionary).get("two_wheeled") == true:
		if armor:
			var bars := Gear.crash_bars()
			bars.name = "Bullbar"
			kit.add_child(bars)
		if trunk:
			_panniers(kit)
		return
	if armor:
		_bullbar(kit, heli)
	if trunk:
		_rack(kit, heli)
		(kit.get_node(^"Rack") as Node3D).position = RACK_AT.get(str(craft.get("vehicle_class")), Vector3.ZERO)


static func has_kit(craft: Node3D, part: String) -> bool:
	var hub := _hub_of(craft)
	if hub == null:
		return false
	var kit := hub.get_node_or_null(^"GarageKit")
	return kit != null and kit.get_node_or_null(part) != null


static func _hub_of(craft: Node3D) -> Node3D:
	var model: Variant = craft.get("model")
	if model is Node3D and (model as Node3D).get("hub") is Node3D:
		return (model as Node3D).hub
	return craft.get_node_or_null(^"Hub") as Node3D


static func _bullbar(kit: Node3D, heli: bool) -> void:
	var bar := Node3D.new()
	bar.name = "Bullbar"
	kit.add_child(bar)
	if heli:
		Kit.box(bar, Vector3(0, 0.72, -2.55), Vector3(1.15, 0.1, 0.1), STEEL)
		for x: float in [-0.48, 0.48]:
			Kit.box(bar, Vector3(x, 0.95, -2.42), Vector3(0.08, 0.52, 0.08), STEEL_DARK)
		return
	Kit.box(bar, Vector3(0, 0.52, -1.78), Vector3(1.42, 0.1, 0.1), STEEL)
	Kit.box(bar, Vector3(0, 0.78, -1.74), Vector3(1.28, 0.08, 0.08), STEEL)
	for x: float in [-0.58, 0.58]:
		Kit.box(bar, Vector3(x, 0.64, -1.62), Vector3(0.08, 0.42, 0.08), STEEL_DARK)
	Kit.box(bar, Vector3(0, 0.42, -1.86), Vector3(0.7, 0.16, 0.08), YELLOW)


## A case on each side of a bike's tail, clear of the exhaust and the back wheel.
static func _panniers(kit: Node3D) -> void:
	var rack := Node3D.new()
	rack.name = "Rack"
	kit.add_child(rack)
	Kit.box(rack, Vector3(0, 0.955, 0.70), Vector3(0.50, 0.025, 0.05), STEEL)
	for side: float in [-1.0, 1.0]:
		Kit.box(rack, Vector3(side * 0.305, 0.80, 0.70), Vector3(0.15, 0.27, 0.36), STEEL_DARK)
		Kit.box(rack, Vector3(side * 0.305, 0.950, 0.70), Vector3(0.165, 0.035, 0.375), STEEL)
		for z: float in [0.60, 0.80]:
			Kit.box(rack, Vector3(side * 0.384, 0.90, z), Vector3(0.012, 0.10, 0.03), YELLOW)


static func _rack(kit: Node3D, heli: bool) -> void:
	var rack := Node3D.new()
	rack.name = "Rack"
	kit.add_child(rack)
	if heli:
		Kit.box(rack, Vector3(0, 0.42, 0.85), Vector3(1.35, 0.08, 1.4), STEEL_DARK)
		for x: float in [-0.62, 0.62]:
			Kit.box(rack, Vector3(x, 0.62, 0.85), Vector3(0.06, 0.4, 1.35), STEEL)
		return
	Kit.box(rack, Vector3(0, 1.42, 0.55), Vector3(1.18, 0.06, 1.15), STEEL)
	for x: float in [-0.52, 0.52]:
		Kit.box(rack, Vector3(x, 1.22, 0.55), Vector3(0.06, 0.4, 1.1), STEEL_DARK)
	Kit.box(rack, Vector3(0, 1.48, 1.05), Vector3(1.18, 0.08, 0.08), YELLOW)
