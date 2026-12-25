extends Node3D
## Winch towing, ram bars and roof floodlights, on a closed yard.
## godot --headless --path godot res://tools/qa_vehicle_gear.tscn -- --no-signin

const Gear := preload("res://scripts/vehicle_gear/vehicle_gear_manager.gd")
const Winch := preload("res://scripts/vehicle_gear/winch_cable.gd")
const Ram := preload("res://scripts/vehicle_gear/ram_bar_system.gd")
const Flood := preload("res://scripts/vehicle_gear/roof_floodlight_bar.gd")
const MeshKit := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")

var fails := 0
var gear: Gear
var tug: Buggy
var tow: Buggy
var crate: RigidBody3D
var anchor: StaticBody3D
var fence: Fence


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	_build_stage()
	await ticks(12)
	await _check_winch()
	await _check_ram()
	await _check_flood()
	print("%s  qa_vehicle_gear fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _build_stage() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Yard"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child(ground)
	tug = _vehicle(Vector3(0, 0.4, 0), "pickup_truck")
	tow = _vehicle(Vector3(0, 0.4, 9.5), "dune_buggy")
	crate = MeshKit.salvage_crate()
	crate.position = Vector3(6.5, 0.2, 4.0)
	add_child(crate)
	anchor = MeshKit.winch_anchor()
	anchor.position = Vector3(-7.0, 0.0, 3.0)
	add_child(anchor)
	fence = Fence.new()
	add_child(fence)
	fence.setup(&"yard", &"picket", Color("C4A46A"), Vector3(-2.2, 0, -6.5), Vector3(2.2, 0, -6.5), true)
	fence.ground(Vector3(-2.2, 0, -6.5), Vector3(2.2, 0, -6.5))
	gear = Gear.new()
	gear.listen_keys = false
	gear.scrap_override = 80
	gear.setup(self, null, null)
	add_child(gear)


func _vehicle(at: Vector3, kind: String) -> Buggy:
	var craft := Buggy.new()
	craft.flat_ground = true
	craft.set_class(kind)
	add_child(craft)
	craft.global_position = at
	craft.settle()
	return craft


func _check_winch() -> void:
	var cable := gear.attach_winch(tug, tow, false)
	ok("winch attaches between two vehicles", cable != null and cable.attached, cable.length() if cable else -1)
	ok("winch cable mesh is visible", cable != null and cable.get_node_or_null(^"WinchCableMesh") != null and cable.get_node(^"WinchCableMesh").visible)
	var start := tow.global_position
	tug.global_position += Vector3(0, 0, -3.2)
	tug.settle()
	await ticks(2)
	for i in 36:
		tug.velocity = Vector3(0, 0, -4.5)
		cable.tick(1.0 / 60.0)
		await get_tree().physics_frame
	var moved := start.distance_to(tow.global_position)
	ok("winch pull tows the target smoothly", moved > 0.35, moved)
	ok("towed vehicle stays upright and finite", tow.global_position.is_finite() and tow.global_position.y > -0.4 and tow.global_position.y < 3.0, tow.global_position)
	ok("winch stays attached while towing", cable.attached and not cable.snapped, cable.tension)
	cable.detach()
	ok("winch detaches cleanly from the vehicle", not cable.attached)
	await ticks(2)
	var crate_cable := gear.attach_winch(tug, crate, false)
	ok("winch attaches to a salvage crate", crate_cable != null and crate_cable.attached)
	var crate_start := crate.global_position
	tug.global_position += Vector3(-2.4, 0, 0)
	tug.settle()
	for i in 28:
		crate_cable.tick(1.0 / 60.0)
		await get_tree().physics_frame
	ok("winch pull moves the salvage crate", crate_start.distance_to(crate.global_position) > 0.2, crate_start.distance_to(crate.global_position))
	crate_cable.detach()
	ok("crate winch detaches cleanly", not crate_cable.attached)
	var post := gear.attach_winch(tug, anchor, true)
	ok("winch attaches to a roadside anchor", post != null and post.attached)
	var rest := post.rest_length
	post.reel(0.4)
	ok("reel shortens the cable", post.rest_length < rest, [rest, post.rest_length])
	post.detach()
	ok("anchor winch detaches cleanly", not post.attached)
	var far := gear.attach_winch(tug, tow, false)
	if far:
		tow.global_position = tug.global_position + Vector3(0, 0, 40)
		far.tick(1.0 / 60.0)
		ok("over-tension snaps the cable", not far.attached and far.snapped)
	else:
		ok("over-tension snaps the cable", false, "no cable")


func _check_ram() -> void:
	ok("ram bar starts unfitted", not gear.ram.fitted(tug) and gear.ram.mesh_of(tug) == null)
	var before := gear.ram.ram_power_of(tug)
	ok("ram bar installs cleanly", gear.install_ram(tug) and gear.ram.fitted(tug))
	ok("ram bar 3D mesh is on the bumper", gear.ram.mesh_of(tug) != null and gear.ram.mesh_of(tug).get_child_count() >= 4)
	ok("ram bar boosts ram power", gear.ram.ram_power_of(tug) > before * 1.4, [before, gear.ram.ram_power_of(tug)])
	ok("ram bar cuts front-end damage scale", is_equal_approx(gear.ram.front_scale(tug), Ram.FRONT_KEEP))
	tug.health = 100.0
	tug.velocity = Vector3(0, 0, -12)
	tug.apply_vehicle_damage(20.0)
	var raw := tug.health
	tug.health = 100.0
	gear.ram._health[tug.get_instance_id()] = 100.0
	tug.apply_vehicle_damage(20.0)
	gear.ram._watch_front(tug)
	ok("ram bar reduces front impact damage", tug.health > raw + 8.0, [raw, tug.health])
	var fence_health := fence.health
	tug.global_position = Vector3(0, 0.4, -4.6)
	tug.velocity = Vector3(0, 0, -10)
	tug.rotation.y = 0.0
	gear.ram._ram_breakables(tug)
	ok("ram bar splinters a wooden fence", fence.broken or fence.health < fence_health, [fence.health, fence.broken])
	ok("scrap field-install spends stock", gear.spend(Ram.FIELD_COST) and gear.scrap() == 80 - Ram.FIELD_COST, gear.scrap())


func _check_flood() -> void:
	var flood := gear.flood_of(tug)
	ok("roof floodlight bar is fitted", flood != null and flood.get_node_or_null(^"RoofFloodlightBar") != null)
	ok("floodlights start off", flood.mode == Flood.Mode.OFF and flood.glow_radius() == 0.0 and not flood.spots_on())
	gear.cycle_lights(tug)
	ok("L cycles to low headlights", flood.mode == Flood.Mode.LOW and tug.lights_on and not flood.spots_on(), flood.mode)
	ok("low mode emits a modest WorldStimuli glow", flood.glow_radius() == Flood.LOW_GLOW, flood.glow_radius())
	ok("low lenses glow over AgX threshold", flood.lens_energy() > 1.2, flood.lens_energy())
	gear.cycle_lights(tug)
	await ticks(2)
	flood.tick()
	ok("L cycles to full roof floodlights", flood.mode == Flood.Mode.FLOOD and flood.spots_on(), flood.mode)
	ok("flood lenses glow over AgX threshold", flood.lens_energy() > 1.2, flood.lens_energy())
	ok("flood mode punches a farther WorldStimuli radius", flood.glow_radius() == Flood.FLOOD_GLOW and flood.glow_radius() > Flood.LOW_GLOW, flood.glow_radius())
	ok("WorldStimuli hears the flood glow", WorldStimuli.strongest(tug.global_position + Vector3(6, 0, 0)) != null)
	ok("flood beams report to WorldStimuli", WorldStimuli.has_beam(flood.get_instance_id()))
	var spots := 0
	for child in flood.get_children():
		if child is SpotLight3D and child.visible:
			spots += 1
	ok("dual SpotLight3D beams are lit", spots >= 2, spots)
	gear.cycle_lights(tug)
	flood.tick()
	ok("L cycles back to off", flood.mode == Flood.Mode.OFF and not tug.lights_on and flood.glow_radius() == 0.0 and not flood.spots_on())
	ok("off mode drops the WorldStimuli beam", not WorldStimuli.has_beam(flood.get_instance_id()))
