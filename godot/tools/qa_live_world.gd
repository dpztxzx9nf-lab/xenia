extends "res://tools/qa_open_world.gd"
## The live world over WorldField, played alone: where people, vehicles and crates stand, the
## floating origin, the hour, the lamps and the map.
## godot --headless --path godot res://tools/qa_live_world.tscn -- --no-signin
## Add --part=places, --part=travel or --part=hour to run a third of it, side by side.

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Regions := preload("res://scripts/world_regions.gd")
const Run := preload("res://scripts/supply_run.gd")
const FieldHud := preload("res://scripts/world_gen/field_hud.gd")
const NEAR_IDS := ["town_hub", "gas", "crossroads", "barn"]


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _check_spawn()
	if _part("places"):
		_check_arrivals()
		await _check_places()
	if _part("travel"):
		await _check_origin()
		await _check_drive()
	if _part("hour"):
		await _check_hour()
		_check_names()
		_check_map()
	await _check_leaving()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(named: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + named
	return true


func below(spot: Vector3, up := 6.0) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(spot + Vector3.UP * up), p.zone.to_global(spot + Vector3.DOWN * 12.0), 1)
	var skip: Array[RID] = [p.player.get_rid()]
	for buggy: CharacterBody3D in p.buggies.values():
		skip.append(buggy.get_rid())
	ray.exclude = skip
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		hit["y"] = p.zone.to_local(hit["position"]).y
	return hit


## Whatever solid thing a standing or waiting body would be inside of.
func inside(spot: Vector3, size: Vector3, yaw := 0.0) -> Array:
	var block := BoxShape3D.new()
	block.size = size
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = block
	ask.collision_mask = 1
	ask.transform = Transform3D(Basis(Vector3.UP, yaw), p.zone.to_global(spot + Vector3.UP * (size.y * 0.5 + 0.35)))
	var skip: Array[RID] = [p.player.get_rid()]
	for buggy: CharacterBody3D in p.buggies.values():
		skip.append(buggy.get_rid())
	ask.exclude = skip
	return p.get_world_3d().direct_space_state.intersect_shape(ask).map(func(hit: Dictionary) -> String: return hit["collider"].name)


func go(spot: Vector3) -> void:
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()


func _check_spawn() -> void:
	var first := here()
	var plaza: float = p.VaultSites.HUB.y
	ok("arrives on the floor of the vault hub", p.vaults.inside() and absf(first.y - plaza) < 0.1, [first, plaza])
	var low := INF
	var high := -INF
	for i in 90:
		await get_tree().physics_frame
		low = minf(low, here().y)
		high = maxf(high, here().y)
	ok("stands still from the first step", low > plaza - 0.03 and high < plaza + 0.08, [low - plaza, high - plaza])
	ok("is standing", p.player.is_on_floor() and p.zone.in_camp(p.player.global_position))
	ok("no zombies near on arrival", p._zombies.is_empty(), p._zombies.size())
	clear_all()


func _check_arrivals() -> void:
	for slot in Places.ARRIVALS.size():
		var spot := Places.arrival(slot)
		var hit := below(spot)
		ok("arrival %d is on solid paving" % slot, not hit.is_empty() and absf(hit["y"] - spot.y) < 0.02, [spot, hit.get("y")])
		ok("arrival %d is clear of everything" % slot, inside(spot, Vector3(0.9, 1.7, 0.9)).is_empty(), inside(spot, Vector3(0.9, 1.7, 0.9)))


func _check_places() -> void:
	ok("fourteen vehicles", p.buggies.size() == 14 and Highway.IDS.size() == 14)
	var kinds := {}
	var towns := {}
	for id in Highway.IDS:
		kinds[Highway.class_of(id)] = true
		towns[Places.VEHICLES[id]["spot"][0]] = true
		var at := Highway.spot(id)
		go(Vector3(at.x + 6.0, Places.height_at(at.x + 6.0, at.y) + 0.1, at.y))
		p._tick_ground()
		await ticks(50)
		var buggy: Node3D = p.buggies[id]
		var local: Vector3 = p.zone.to_local(buggy.global_position)
		var hit := below(local, 1.2)
		ok("%s waits at %s" % [id, Highway.label_of(id)], Vector2(local.x, local.z).distance_to(at) < 0.5 and not hit.is_empty() and absf(hit["y"] - local.y) < 0.12, [local, hit.get("y")])
		ok("%s is level and touching" % id, buggy.global_basis.y.y > (0.98 if Highway.class_of(id) == &"dirt_bike" else 0.995) and buggy.grounded(), buggy.global_basis.y.y)  # A bike leans on its side stand.
		ok("%s has room around it" % id, inside(local, Vector3(2.6, 1.4, 5.0), Highway.yaw_of(id)).is_empty(), inside(local, Vector3(2.6, 1.4, 5.0), Highway.yaw_of(id)))
	ok("in all four classes", kinds.size() == 4, kinds.keys())
	ok("at the town, the pass, the airfield and the harbor", towns.size() == 4, towns.keys())
	for i in Run.drop_count():
		var spot := Run.drop_spot(i)
		go(spot + Vector3(3, 0.3, 0))
		await ticks(3)
		var hit := below(spot)
		ok("%s crate lies on the ground" % Run.drop_info(i)["cache"], not hit.is_empty() and absf(hit["y"] - spot.y) < 0.15 and inside(spot, Vector3(3, 1.5, 3)).is_empty(), [hit.get("y"), spot.y, inside(spot, Vector3(3, 1.5, 3))])
		ok("and in its region", Regions.region_at(Vector2(spot.x, spot.z))["id"] == Run.drop_info(i)["region"])
	for point in Regions.waypoints():
		var stand := Places.stand(point["spot"])
		go(stand + Vector3.UP * 0.1)
		await ticks(3)
		ok("%s is clear to land on" % point["name"], inside(stand, Vector3(1.0, 1.7, 1.0)).is_empty() and Regions.region_at(point["at"])["id"] == point["region"], inside(stand, Vector3(1.0, 1.7, 1.0)))
	var bad: Array = []
	for i in p._packs.size():
		var pack: Dictionary = p._packs[i]
		go(pack["at"] + Vector3.UP * 0.3)
		await ticks(1)  # The ground left behind goes at the end of a tick.
		pack["rest"] = 0.0
		pack["left"] = 0
		p._spawn_from(i)
		if pack["left"] != 1:
			bad.append([i, pack["at"]])
	clear_all()
	ok("every pack has ground to rise from", bad.is_empty(), "%d packs, %s" % [p._packs.size(), bad])


func _check_origin() -> void:
	go(Places.arrival(0) + Vector3.UP * 0.05)
	await ticks(20)
	var worst := 0.0
	var tilt := 0.0
	var gap := 0.0
	var origins := {}
	# Straight over the hills towards the airfield, a frame at a time.
	for i in 220:
		var x := -12.0 + i * 25.0
		p.player.global_position = p.zone.to_global(Vector3(x, Places.height_at(x, -200.0) + 0.05, -200.0))
		p.player.velocity = Vector3.ZERO
		await get_tree().physics_frame
		origins[p.zone.origin.origin_x] = true
		var flat: Vector3 = p.player.global_position
		worst = maxf(worst, Vector2(flat.x, flat.z).length())
		tilt = maxf(tilt, rad_to_deg(flat.normalized().angle_to(Vector3.UP)))
		gap = maxf(gap, absf(here().x - x))
	ok("the origin keeps up", origins.size() > 4 and worst < 1100.0, "%d origins, never %.0f m off" % [origins.size(), worst])
	ok("nothing leans because of it", tilt < 4.0, "%.2f degrees" % tilt)
	ok("nobody is moved by it", gap < 0.3, gap)
	# One crossing, looked at closely.
	go(Vector3(970, Places.height_at(970, 40) + 0.05, 40))
	await ticks(5)
	var post: Node3D = p.tunnel_transit.get_child(2)
	var car: Node3D = p.buggies["gas"]
	var marks := [p.zone.to_local(post.global_position), p.zone.to_local(car.global_position), p.zone.to_local(p.player.spawn_point), p.zone.to_local(p.player.camera_rig._follow)]
	var was: float = p.zone.origin.origin_x
	put(Vector3(2100, Places.height_at(2100, 40) + 0.05, 40))
	p._move_origin(here())
	p.player.camera_rig._follow = p.player.global_position
	var after := [p.zone.to_local(post.global_position), p.zone.to_local(car.global_position), p.zone.to_local(p.player.spawn_point)]
	ok("crossed", p.zone.origin.origin_x != was, [was, p.zone.origin.origin_x])
	for i in 3:
		ok("%s stayed in the world" % ["a pod station", "a parked car", "the spawn point"][i], (after[i] as Vector3).distance_to(marks[i]) < 0.01, (after[i] as Vector3).distance_to(marks[i]))
	ok("what is sent is the shared place", (WorldNet.vec3(_state()["p"]) - Vector3(0, Boot.PLANET_RADIUS, 0)).distance_to(here()) < 0.02, _state()["p"])


func _state() -> Dictionary:
	var state: Dictionary = p.player.net_state()
	p._add_to_state(state)
	return state


## Down the valley highway at speed, over the place where the origin moves.
func _check_drive() -> void:
	var roads: WorldRoadSplines = p.zone.field.roads
	var line := roads.line(&"valley_highway")
	var from: int = line["first"] + 30
	go(roads.point(from) + Vector3(0, 0.3, 0))
	await ticks(10)
	var car: CharacterBody3D = p.buggies["crossroads"]
	var way := roads.point(from + 1) - roads.point(from)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), p.zone.to_global(roads.point(from) + Vector3.UP * 0.05))
	p._rest_vehicles()
	car.settle()
	p.player.global_position = car.global_position - car.global_basis.x * 1.6 + Vector3.UP * 0.2
	await ticks(5)
	ok("gets in", car.enter_seat(p.player, 0))
	car.work("ignition", car.sync.my_id())
	await ticks(70)
	var origin_before: float = p.zone.origin.origin_z
	var top := 0.0
	var step := 0.0
	var off := 0.0
	var speed_loss := 0.0
	var on := from + 1
	var paved := 0
	var spent := 0
	for i in 2400:
		var local: Vector3 = p.zone.to_local(car.global_position)
		while on < line["first"] + line["count"] - 4 and Vector2(roads.px[on] - local.x, roads.pz[on] - local.z).length() < 16.0:
			on += 1
		var goal := Vector3(roads.px[on] - local.x, 0, roads.pz[on] - local.z)
		var nose := (-car.global_basis.z).slide(Vector3.UP).normalized()
		car.autopilot = [1.0 if car.speed < 34.0 else 0.0, 0.0, clampf(-nose.signed_angle_to(goal.normalized(), Vector3.UP) * 1.6, -0.6, 0.6), false]
		var before := car.velocity.length()
		await get_tree().physics_frame
		var now: Vector3 = p.zone.to_local(car.global_position)
		step = maxf(step, now.distance_to(local))
		speed_loss = maxf(speed_loss, before - car.velocity.length())
		off = maxf(off, absf(now.y - p.zone.field.height_at(now.x, now.z)))
		top = maxf(top, car.speed)
		paved += int(car.paved)
		spent = i + 1
		if now.z < -1300.0:
			break
	var ended: Vector3 = p.zone.to_local(car.global_position)
	ok("drives a kilometre of highway", ended.z < -1250.0, "%.0f m/s at most, %s" % [top, ended])
	ok("over a new origin without a jolt", p.zone.origin.origin_z != origin_before and step < 1.2 and speed_loss < 3.0, "%.2f m the longest step, lost %.2f m/s at once" % [step, speed_loss])
	ok("on the road and not through it", off < 0.6 and paved > spent * 0.9, "%.2f m off, paved %d of %d" % [off, paved, spent])
	car.autopilot = [0.0, 1.0, 0.0, false]
	for i in 300:
		await get_tree().physics_frame
		if absf(car.speed) < 0.5:
			break
	car.autopilot = []
	car.exit_vehicle(p.player)
	await ticks(30)
	ok("gets out onto the ground", p.player.is_on_floor() and absf(here().y - below(here())["y"]) < 0.06, [here().y, below(here())["y"]])
	p.player.take_damage(500)
	await ticks(170)
	ok("dying out here ends in the vault hub", not p.player.dying and p.vaults.inside() and absf(here().y - p.VaultSites.HUB.y) < 0.08, here())


func _check_hour() -> void:
	put(Places.arrival(0) + Vector3.UP * 0.05)
	p.zone.load_all()
	var sky: WorldAtmosphere = p.zone.atmosphere
	sky.set_time_of_day(12.0)
	await ticks(20)
	ok("lamps are down by day", p.night_lights.power < 0.01 and not p.buggies["town_hub"].lights_on, p.night_lights.power)
	sky.set_time_of_day(20.5)
	await ticks(30)
	ok("lamps are up at night", p.night_lights.power > 0.95, p.night_lights.power)
	ok("every vehicle has its headlights on", p.buggies.values().all(func(car: Node3D) -> bool: return car.lights_on))
	var place: Node3D = p.zone.pois.node_of(&"main_street")
	var heads: PackedVector3Array = place.get_node("Detail").get_meta(&"lamp_heads")
	ok("the town knows its streetlamps", heads.size() >= 7, heads.size())
	ok("the nearest ones light the street", p.night_lights._lights.any(func(light: OmniLight3D) -> bool: return light.visible and light.light_energy > 0.4))
	p.buggies["town_hub"].work("lights", 1)
	await ticks(20)
	ok("a driver can still switch them off", not p.buggies["town_hub"].lights_on)
	sky.set_time_of_day(9.0)
	await ticks(20)
	ok("and dawn puts them all out", p.buggies.values().all(func(car: Node3D) -> bool: return not car.lights_on))
	# Two games that hear the same clock.
	p._follow_clock(20000.0)
	var mine := sky.time_of_day
	var other := WorldAtmosphere.new()
	other.setup(p.zone.field, true)
	other.sync_clock(20000.0)
	ok("the same clock is the same hour", is_equal_approx(mine, other.time_of_day), [mine, other.time_of_day])
	other.free()
	ok("nonsense does not move the sun", _keeps_clock(NAN) and _keeps_clock("noon") and _keeps_clock(-4.0) and _keeps_clock(null))


func _keeps_clock(what: Variant) -> bool:
	var was: float = p.zone.atmosphere._seconds
	p._follow_clock(what)
	return p.zone.atmosphere._seconds == was


func _check_names() -> void:
	for row: Array in [[&"main_street", "Main Town · Valley"], [&"fire_lookout", "Fire Lookout · Rocky Mountains"], [&"airfield", "Red Mesa Airfield"], [&"kelp_bay_port", "Kelp Bay Harbor"]]:
		var at := Places.flat([row[0], 0.0, 0.0])
		ok("the strip reads %s" % row[1], Places.title_at(at.x, at.y) == row[1], Places.title_at(at.x, at.y))
	ok("the hour reads like a clock", FieldHud.clock_text(8.5) == "08:30 AM" and FieldHud.clock_text(0.0) == "12:00 AM" and FieldHud.clock_text(21.25) == "09:15 PM", FieldHud.clock_text(21.25))
	ok("north is north", FieldHud.heading_of(Vector3.FORWARD) == 0.0 and is_equal_approx(FieldHud.heading_of(Vector3.RIGHT), PI * 0.5))


func _check_map() -> void:
	p._set_map_open(true)
	var map: Control = p._full_map.get_node("RoadMap")
	map._sheet.size = Vector2(800, 800)
	map._sheet.position = Vector2(32, 50)
	ok("the map covers the whole core", map.place_on(Vector2(-8000, -8000)).is_equal_approx(Vector2.ZERO) and map.place_on(Vector2(8000, 8000)).is_equal_approx(Vector2(800, 800)))
	ok("with all fourteen places named", map.labels().size() == 14, map.labels())
	ok("and every road", map._lines.size() == p.zone.field.roads.lines.size(), map._lines.size())
	var town := Places.flat([&"main_street", 0.0, 0.0])
	ok("a click on the town finds its waypoint", map.hit_id(map.place_on(town) + map._sheet.position) == "town_hub")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(600, 300)
	var under: Vector2 = map.world_at(wheel.position)
	map.handle(wheel)
	ok("the wheel zooms at the pointer", map._zoom > 1.0 and map.world_at(wheel.position).distance_to(under) < 1.0, map.world_at(wheel.position))
	map._click(map._sheet.position + map.place_on(Vector2(1000, 1000)), false)
	ok("a click leaves a mark there", Boot.location_marks.size() == 1 and Vector2(Boot.location_marks[0].x, Boot.location_marks[0].z).distance_to(Vector2(1000, 1000)) < 1.0, Boot.location_marks)
	map._click(map._sheet.position + map.place_on(Vector2(1000, 1000)), false)
	ok("and another takes it away", Boot.location_marks.is_empty())
	map._click(map._sheet.position + map.place_on(Vector2(1000, 1000)), false)
	map._click(map._sheet.position + map.place_on(Vector2(3000, -500)), false)
	ok("a second waypoint takes the place of the first", Boot.location_marks.size() == 1 and Vector2(Boot.location_marks[0].x, Boot.location_marks[0].z).distance_to(Vector2(3000, -500)) < 1.0, Boot.location_marks)
	map._click(map._sheet.position + map.place_on(Vector2(-2000, 2000)), true)
	ok("a right click anywhere clears it", Boot.location_marks.is_empty())
	var globe: Control = p._full_map.get_node("GlobeMap")
	ok("the map opens on the globe", globe.visible and not map.flat)
	var worst := 0.0
	for id in Places.PLACES:
		var spot := Places.flat([id, 0.0, 0.0])
		worst = maxf(worst, globe.spot_of(globe.way_of(spot)).distance_to(spot))
	ok("every place keeps its spot on the ball", worst < 1.0, worst)
	p._full_map.show_flat(true)
	ok("and changes to the flat map", map.flat and map._sheet.visible and not globe.visible)
	p._full_map.show_flat(false)
	map.selected = &""
	p._full_map._pick_place(&"lighthouse", false)
	ok("a row in the list chooses its place", map.selected == &"lighthouse" and Boot.location_marks.is_empty())
	var corner := preload("res://scripts/minimap.gd")
	var middle: Vector2 = corner.MID
	ok("the corner map leaves what is in view alone", corner.to_rim(middle + Vector2(20, -30)).is_equal_approx(middle + Vector2(20, -30)))
	var pinned: Vector2 = corner.to_rim(middle + Vector2(900, -300))
	ok("and holds the rest at the rim, the same way", is_equal_approx(pinned.x, corner.INNER.end.x) and is_equal_approx((pinned - middle).angle(), Vector2(900, -300).angle()), pinned)
	ok("the compass reads degrees", FieldHud.bearing_text(deg_to_rad(47.0)) == "047° NE" and FieldHud.bearing_text(deg_to_rad(359.8)) == "000° N", FieldHud.bearing_text(deg_to_rad(47.0)))
	p._set_map_open(false)


func _check_leaving() -> void:
	remove_child(p)
	p.queue_free()
	await ticks(3)
	ok("other modes get their round world and tables back", not Boot.flat_world and not Regions.live)
