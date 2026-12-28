extends "res://tools/qa_open_world.gd"
## Four-region supply drops and fast travel through the tunnel vaults:
## godot --headless --path godot res://tools/qa_region_loop.tscn -- --no-signin

const Run := preload("res://scripts/supply_run.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Regions := preload("res://scripts/world_regions.gd")
const MapIcons := preload("res://scripts/region_waypoint_map.gd")


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	_reset_unlocks()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	clear_all()
	await _check_drops()
	await _check_waypoints()
	await _check_unlock_and_travel()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _reset_unlocks() -> void:
	var file := ConfigFile.new()
	file.load("user://world_progress.cfg")
	file.set_value("waypoints", "unlocked", PackedStringArray(["town_hub"]))
	file.save("user://world_progress.cfg")


func below(spot: Vector2, from: float) -> Dictionary:
	var skip: Array[RID] = [p.player.get_rid()]
	var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(Vector3(spot.x, from, spot.y)), p.zone.to_global(Vector3(spot.x, from - 24.0, spot.y)), 1)
	ray.exclude = skip
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return hit
	hit["y"] = p.zone.to_local(hit["position"]).y
	return hit


func _check_drops() -> void:
	ok("four regions have supply drops", Run.drop_count() >= 12, Run.drop_count())
	var seen := {}
	for i in Run.drop_count():
		var drop: Dictionary = Run.drop_info(i)
		var at: Vector3 = drop["at"]
		seen[drop["region"]] = true
		var region: Dictionary = Regions.region_at(Vector2(at.x, at.z))
		ok("%s sits in %s" % [drop["cache"], drop["region"]], region["id"] == drop["region"], region["id"])
		var far := Vector2(at.x - Run.camp().x, at.z - Run.camp().z).length()
		ok("%s is away from camp" % drop["cache"], far > 100.0, far)
		put(at + Vector3.UP * 0.3)
		await ticks(1)
		var hit := below(Vector2(at.x, at.z), at.y + 10.0)
		ok("%s stands on solid ground" % drop["cache"], not hit.is_empty() and absf(float(hit.get("y", 99.0)) - at.y) < 1.2, hit.get("y", "none"))
		var packed := Run.new()
		packed.site = i
		packed.at = at
		packed.phase = Run.Phase.FIND
		packed.number = 1
		var back := Run.unpack(JSON.parse_string(JSON.stringify(packed.pack())))
		ok("%s survives a snapshot" % drop["cache"], not back.is_empty() and back["at"].distance_to(at) < 0.05, back.get("at", Vector3.ZERO))
	ok("drops cover Main Town, the pass, Red Mesa and the harbor", seen.size() == 4, seen.keys())
	var run := Run.new()
	run.site = 14
	run.at = Run.drop_spot(14)
	run.phase = Run.Phase.CARRY
	run.carrier = 1
	run.drop(1)
	ok("a harbor crate dropped on the pier stays put", run.at.distance_to(Run.drop_spot(14)) < 0.05, run.at)


func _check_waypoints() -> void:
	ok("six fast-travel stations", Regions.waypoints().size() == 6, Regions.waypoints().size())
	for point in Regions.waypoints():
		var at: Vector2 = point["at"]
		var region: Dictionary = Regions.region_at(at)
		ok("%s sits in %s" % [point["name"], point["region"]], region["id"] == point["region"], region["id"])
		# Beside it, so as not to be what is stood on.
		put(Vector3(at.x + 4.0, Places.height_at(at.x + 4.0, at.y) + 0.3, at.y))
		await ticks(1)
		var stand: Vector3 = p._waypoints.stand_at(String(point["id"]))
		var hit := below(Vector2(stand.x, stand.z), stand.y + 8.0)
		ok("%s stands on solid ground" % point["name"], not hit.is_empty() and absf(float(hit.get("y", 99.0)) + 0.12 - stand.y) < 0.8, [stand, hit.get("y", "none")])
	var icons = MapIcons.new()
	add_child(icons)
	icons.set_anchors_preset(Control.PRESET_TOP_LEFT)
	icons.size = Vector2(1600, 900)
	icons.unlocked = p._waypoints.unlocked
	icons._fit()
	var town_icon: Vector2 = icons._map(Regions.waypoint_by_id("town_hub")["at"])
	ok("the map can hit the town waypoint", icons.hit_id(town_icon) == "town_hub", town_icon)
	icons.free()


func _check_unlock_and_travel() -> void:
	put(town(40, 0))
	await ticks(4)
	p.fast_travel("pass_outpost")
	await ticks(60)
	ok("nobody travels from the street", Regions.region_at(Vector2(here().x, here().z))["id"] == Regions.HOME_ID, here())
	for row: Array in [["main_town", Regions.HOME_ID], ["red_mesa_airfield", Regions.DESERT_ID], ["kelp_bay_harbor", Regions.HARBOR_ID]]:
		var i: int = Transit.by_id(row[0])
		put(Transit.bay_of(i, true) * Vector3(0, 0.1, -0.4))
		await ticks(4)
		p.tunnel_transit.board(i, true)
		while p.tunnel_transit.busy:
			await get_tree().process_frame
		await ticks(4)
		ok("a pod leads to %s" % row[0], Transit.inside(here()) == i and Regions.region_at(Vector2(here().x, here().z))["id"] == row[1], here())
		ok("on foot", not p._riding())
	p._run.left = 0.0
	p._run.phase = Run.Phase.REST
	p._run.site = 7
	p._run.tick(0.1, {Net.local_id: [here(), true]})
	# Force a harbor contract and pick it up.
	p._run.site = 12
	p._run.at = Run.drop_spot(12)
	p._run.phase = Run.Phase.FIND
	p._run.number = maxi(p._run.number, 1)
	p._show_run(p._run.pack())
	var crate: Vector3 = Run.drop_spot(12)
	put(crate + Vector3(1.4, 0.2, 0))
	await ticks(8)
	ok("the harbor crate can be picked up", p._run.take(Net.local_id, here()), [p._run.phase, here(), crate])
	p._show_run(p._run.pack())
	ok("co-op state keeps the harbor crate", Run.unpack(p._run.pack())["site"] == 12, p._run.pack())
