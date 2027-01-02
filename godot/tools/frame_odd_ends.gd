extends "res://tools/qa_open_world.gd"
## Frame rate of what the other tools leave out: the skills (O), the Gunsmith at a base, a fully built truck from
## close by, a smoke cloud, the settlement at the farm by day, and a flight over Main Town. Each beside the
## bare place it is in, in turns, because a laptop slows down as it gets warm. For a real graphics card,
## with a user folder of its own:
##   godot --path godot --resolution 1920x1080 res://tools/frame_odd_ends.tscn -- --no-signin [--turns=3] [--packed]

const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")
const CalmSky := preload("res://tools/calm_sky.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Town := preload("res://scripts/settlements/settlement_plan.gd")
const LASTS := 5.0
const BUILD: Array[String] = ["ram_plow", "heavy_plates", "jerry_rack", "roof_rack", "supercharger", "run_flats"]

var _house := Vector3.ZERO
var _sums := {}  # What -> all milliseconds of its frames.


func _ready() -> void:
	var turns := 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--turns="):
			turns = int(arg.trim_prefix("--turns="))
	Career.use_qa_account("frame_odd_ends")
	BaseSave.path = "user://frame_odd_ends.json"
	BaseSave.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(2.0)
	Engine.max_fps = 0
	OS.low_processor_usage_mode_sleep_usec = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	CalmSky.hold(get_tree())
	p.zone.atmosphere.paused = true
	p.zone.atmosphere.set_time_of_day(11.0)
	p.zone.atmosphere.snap()
	clear_all()
	for each: Node in get_tree().get_nodes_in_group("raider_manager"):
		each._clear()
		each.set_physics_process(false)
	print("COST GPU %s  size %s  %s build" % [RenderingServer.get_video_adapter_name(), get_viewport().size, "debug" if OS.is_debug_build() else "release"])
	var bases: Node3D = p.player_bases
	var yard := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 120.0, 60.0]), Places.stand([&"camp", 48.0, 36.0])]:
		await _stand(guess + Vector3(0, 0.3, 5.6), 0.0)
		if bases.valid_surface(guess)["ok"]:
			yard = guess
			break
	if not yard.is_finite():
		print("COST no room for a base")
		get_tree().quit(1)
		return
	if not bases.plant_core(yard):
		print("COST no base: ", bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	p.trading.add_hardware(300)
	p.trading.add_scrap(600)
	if not bases.place_or_upgrade("gunsmith", 0):
		print("COST no Gunsmith: ", bases.last_error)
	var truck: Node3D = p.buggies["barn"]
	p.player.equip_weapon("m4")
	for turn in turns:
		if "--packed" in OS.get_cmdline_user_args():
			await _packed()
			continue
		clear_all()
		await _stand(town(-9, 10), 0.9)
		await _time("plaza")
		p.skill_panel.show_skills()
		await _wait(0.5)
		await _time("plaza, skills open")
		p.skill_panel.close()
		await _wait(0.5)
		var can: Node3D = p.throwables.throw_smoke(Vector3.FORWARD.rotated(Vector3.UP, p.player.camera_rig.yaw))
		await _wait(4.0)
		p.player.global_position = can.global_position + Vector3.UP * 0.2
		await _time("plaza, inside smoke")
		can.queue_free()
		WorldStimuli.reset()
		await _stand(yard + bases.Catalog.bay_offset(0).rotated(Vector3.UP, bases._yaw) + Vector3.UP * 0.1, 0.0)
		await _time("base")
		bases.overlay.open_for(p.player)
		await _wait(1.0)
		if not bases.overlay.is_open():
			print("COST the Gunsmith stayed shut")
		await _time("base, Gunsmith open")
		bases.overlay.close()
		await _stand(p.zone.to_local(truck.global_transform * Vector3(-3.2, 0.2, -3.6)), 0.0)
		_face(truck.global_position)
		await _wait(1.0)
		truck.wear(0)
		await _time("plain truck")
		truck.wear(BUILD.reduce(func(build: int, id: String) -> int: return CarParts.with(build, id), 0))
		await _wait(0.5)
		await _time("fully built truck")
		truck.wear(0)
		await _stand(Town.frame_of(0) * Vector3(2.5, 0.3, 13.0), 0.0)
		_face(p.zone.to_global(Town.frame_of(0) * Vector3(-0.5, 1.0, 2.0)))
		await _wait(1.0)
		await _time("farm settlement by day")
		await _fly()
		await _packed()
	for what: String in _sums:
		print("COST MEAN %s" % _told(what, _sums[what]))
	print("DONE")
	BaseSave.wipe()
	get_tree().quit()


func _process(_delta: float) -> void:
	if p and p.player:
		p.player.max_health = 1e9
		p.player.health = 1e9


func _fly() -> void:
	var craft: Node3D = p.aircraft.helicopters["airfield"]
	await _stand(p.zone.to_local(craft.global_transform * Vector3(2.1, 0.3, -0.6)), 0.0)
	craft.fuel = craft.fuel_max
	if not craft.board(p.player):
		print("COST could not board")
		return
	craft.move_to(p.zone.to_global(town(-120, 40, 45.0)))
	craft.rpm = 1.0
	craft.autopilot = [0.0, 0.0, 0.0, 0.0]
	await _wait(8.0)
	await _time("hovering over Main Town")
	craft.autopilot = [0.0, 1.0, 0.0, 0.0]
	await _wait(3.0)
	await _time("flying on")
	craft.autopilot = []
	p.aircraft.put_down()
	await _wait(0.5)


## A motel full of infected: seen from the street, from inside, and while it burns.
func _packed() -> void:
	clear_all()
	for slot: int in p.hordes.bands.keys():
		p.hordes.end(slot)
	var house: Houses.House = Houses.all()[Houses.all().find_custom(func(one: Houses.House) -> bool: return one.pad == &"desert_rose_motel" and one.what == &"lodging")]
	var slot: int = p.hordes.fill(house, 0.75)
	var street: Vector3 = house.stand * Vector3(4.0, 0.2, 24.0)
	var middle: Vector3 = house.stand * Vector3(0, 1.5, 2.0)
	_house = middle
	await _stand(street, 0.0)
	_face(p.zone.to_global(middle))  # After moving, as that shifts the origin.
	await _wait(6.0)
	_up("in front")
	await _time("in front of a full house")
	await _stand(house.stand * Vector3(0.0, 0.3, 3.4), 0.0)
	_face(p.zone.to_global(house.stand * Vector3(0.6, 1.1, -3.0)))
	_up("inside")
	await _time("inside a full house")
	await _stand(street, 0.0)
	_face(p.zone.to_global(middle))  # After moving, as that shifts the origin.
	p.throwables._on_bottle_shattered(p.zone.to_global(house.stand * Vector3(0, 0.3, 2.6)), Vector3.UP, null)
	await _wait(9.0)
	_up("fire")
	await _time("a full house on fire")
	# Put out, or the next turn starts in what is left of it.
	p.packed_view.fire.burning.clear()
	for fire: Variant in p.throwables.fires:
		if is_instance_valid(fire):
			fire.queue_free()
	p.throwables.fires.clear()
	p.hordes.end(slot)
	clear_all()


func _up(where: String) -> void:
	var near := 0
	for zombie: Node3D in get_tree().get_nodes_in_group("zombies"):
		near += int(zombie.visible and zombie.global_position.distance_to(p.player.global_position) < 40.0)
	print("COST %s: %d infected within 40 m, %.0f m from the middle of it" % [where, near, p.player.global_position.distance_to(p.zone.to_global(_house))])


func _stand(at: Vector3, yaw: float) -> void:
	put(at)
	p.player.camera_rig.yaw = yaw
	p.player.camera_rig.pitch = 0.0
	p.player.look_yaw = yaw
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await _wait(5.0)


func _face(at: Vector3) -> void:
	var to: Vector3 = at - p.player.global_position
	p.player.camera_rig.yaw = atan2(-to.x, -to.z)
	p.player.look_yaw = p.player.camera_rig.yaw


func _time(what: String) -> void:
	var gaps: Array[float] = []
	var before := Time.get_ticks_usec()
	var end := before + int(LASTS * 1e6)
	while before < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		gaps.append((now - before) / 1000.0)
		before = now
	print("COST %s" % _told(what, gaps))
	_sums.get_or_add(what, []).append_array(gaps)


func _told(what: String, gaps: Array) -> String:
	var row := gaps.duplicate()
	row.sort()
	return "%-26s fps %4.0f  p99 %.1f  worst %.1f  draws %.0f" % [what, row.size() * 1000.0 / row.reduce(func(a: float, b: float) -> float: return a + b), row[int(row.size() * 0.99)], row[-1], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
