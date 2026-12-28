extends RefCounted
## The look of a clan garage: a steel hydraulic pad, a gantry of work lamps, the console, and
## the bullbar and rack that go on a vehicle once the bay has fitted them.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Gear := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")
const Look := preload("res://scripts/world_gen/clan_base_mesh.gd")

const STEEL := Color("8A939C")
const STEEL_DARK := Color("4A535C")
const YELLOW := Color("E2B02A")
const RUBBER := Color("2A2D33")
const WARM := Color("FFE3A3")
const DEAD := Color("2B2622")
## How far the rack moves from over the tail of the muscle car: over the truck's bed, and behind the
## buggy's seats.
const RACK_AT := {"pickup_truck": Vector3(0, 0.02, 1.0), "dune_buggy": Vector3(0, -0.10, 0.72)}
const PAD := Vector3(5.4, 0.16, 4.6)
const LIFT := 0.42
const LAMP_GLOW := 1.8


static func bay() -> Node3D:
	var root := Node3D.new()
	root.name = "GarageBay"
	var pad := Node3D.new()
	pad.name = "Pad"
	root.add_child(pad)
	Kit.box(pad, Vector3(0, PAD.y * 0.5, 0), PAD, STEEL_DARK)
	Kit.box(pad, Vector3(0, PAD.y + 0.01, 0), Vector3(PAD.x - 0.28, 0.04, PAD.z - 0.28), STEEL)
	for x: float in [-1.7, 1.7]:
		Kit.box(pad, Vector3(x, PAD.y + 0.03, 0), Vector3(0.18, 0.03, PAD.z - 0.5), YELLOW)
	var body := StaticBody3D.new()
	body.name = "PadBody"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(PAD.x, PAD.y, PAD.z)
	shape.shape = block
	shape.position.y = PAD.y * 0.5
	body.add_child(shape)
	body.set_meta(&"surface", "metal")
	pad.add_child(body)
	for x: float in [-2.35, 2.35]:
		Kit.box(root, Vector3(x, 0.55, 0), Vector3(0.22, 1.1, 0.22), STEEL)
		Kit.drum(root, Vector3(x, 0.72, 0), 0.09, 0.7, STEEL_DARK)
		Kit.box(root, Vector3(x, 1.18, 0), Vector3(0.34, 0.12, 0.34), YELLOW)
	var gantry := Node3D.new()
	gantry.name = "Gantry"
	root.add_child(gantry)
	for x: float in [-2.45, 2.45]:
		Kit.box(gantry, Vector3(x, 2.15, 0), Vector3(0.16, 4.3, 0.16), STEEL_DARK)
	Kit.box(gantry, Vector3(0, 4.28, 0), Vector3(5.1, 0.14, 0.18), STEEL)
	var lamps: Array[Node3D] = []
	for x: float in [-1.4, 1.4]:
		var lamp := _work_lamp()
		lamp.position = Vector3(x, 4.18, 0)
		gantry.add_child(lamp)
		lamps.append(lamp)
	root.set_meta(&"lamps", lamps)
	return root


static func _work_lamp() -> Node3D:
	var root := Node3D.new()
	root.name = "WorkLamp"
	Kit.box(root, Vector3(0, 0, 0), Vector3(0.72, 0.1, 0.28), STEEL_DARK)
	var tube := Kit.box(root, Vector3(0, -0.08, 0), Vector3(0.62, 0.06, 0.16), DEAD)
	tube.name = "Tube"
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = WARM
	light.omni_range = 7.5
	light.position.y = -0.45
	light.shadow_enabled = false
	light.visible = false
	root.add_child(light)
	return root


static func set_lamps(bay_root: Node3D, on: bool, night: float, near: bool) -> void:
	var lamps: Array = bay_root.get_meta(&"lamps", [])
	for lamp: Node3D in lamps:
		(lamp.get_node(^"Tube") as MeshInstance3D).material_override = Look.lit(WARM, LAMP_GLOW) if on else Look.dull(DEAD, 1.0)
		var light := lamp.get_node(^"Light") as OmniLight3D
		light.visible = on and near
		light.light_energy = 0.85 + 1.2 * night if light.visible else 0.0


static func lamp_hdr(bay_root: Node3D) -> float:
	var lamps: Array = bay_root.get_meta(&"lamps", [])
	if lamps.is_empty():
		return 0.0
	var mesh := (lamps[0] as Node3D).get_node(^"Tube") as MeshInstance3D
	var tint := (mesh.material_override as StandardMaterial3D).albedo_color.srgb_to_linear()
	return maxf(tint.r, maxf(tint.g, tint.b))


static func set_lift(bay_root: Node3D, up: bool) -> void:
	var pad := bay_root.get_node(^"Pad") as Node3D
	var high := LIFT if up else 0.0
	if not is_equal_approx(pad.position.y, high):
		pad.position.y = high


static func lifted(bay_root: Node3D) -> bool:
	return (bay_root.get_node(^"Pad") as Node3D).position.y > 0.2


static func console() -> Node3D:
	var root := Node3D.new()
	root.name = "GarageConsole"
	Kit.box(root, Vector3(0, 0.52, 0), Vector3(0.92, 1.04, 0.48), STEEL_DARK)
	Kit.box(root, Vector3(0, 1.08, 0.02), Vector3(1.02, 0.08, 0.56), STEEL)
	Kit.box(root, Vector3(0, 1.42, -0.06), Vector3(0.7, 0.5, 0.12), STEEL_DARK)
	var screen := Kit.box(root, Vector3(0, 1.42, 0.01), Vector3(0.6, 0.38, 0.02), DEAD)
	screen.name = "Screen"
	var led := Kit.ball(root, Vector3(0.38, 1.12, 0.2), 0.03, Look.RED)
	led.name = "Led"
	Kit.solid(root, Vector3(0, 0.7, 0), Vector3(0.96, 1.4, 0.52))
	Look._words(root, "GARAGE", Vector3(0, 1.86, 0.08))
	return root


static func set_console(root: Node3D, on: bool, claimed: bool) -> void:
	(root.get_node(^"Screen") as MeshInstance3D).material_override = Look.lit(Look.AMBER, 1.45) if on else Look.dull(Look.AMBER if claimed else DEAD, 0.4)
	(root.get_node(^"Led") as MeshInstance3D).material_override = Look.lit(Look.GREEN) if on else Look.dull(Look.RED, 0.7)


## Bullbar on the nose and a cargo rack over the tail. Helicopters get a nose guard and a belly rack.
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
