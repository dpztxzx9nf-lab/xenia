extends "res://tools/qa_open_world.gd"
## Four-region highway, streaming, map labels and solid seams:
## godot --headless --path godot res://tools/qa_four_regions.tscn -- --no-signin

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Regions := preload("res://scripts/world_regions.gd")


func _ready() -> void:
	Engine.max_fps = 0
	seed(3)
	p = load("res://tools/classic_world.tscn").instantiate()
	add_child(p)
	await ticks(50)
	clear_all()
	_check_registry()
	_check_places()
	_check_seams()
	_check_streaming()
	await _check_look()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func below(spot: Vector2, from := 160.0) -> Dictionary:
	var skip: Array[RID] = [p.player.get_rid()]
	while true:
		var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(Vector3(spot.x, from, spot.y)), p.zone.to_global(Vector3(spot.x, -40, spot.y)), 1)
		ray.exclude = skip
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return hit
		hit["y"] = p.zone.to_local(hit["position"]).y
		return hit
	return {}


func _region(id: String) -> Node3D:
	for region: Node3D in p.zone.streamer.regions:
		if String(region.spec.get("id", "")) == id or region.name == id.to_pascal_case():
			return region
	return null


func _check_registry() -> void:
	ok("four regions are registered", Regions.all().size() == 4, Regions.all().map(func(region: Dictionary) -> String: return region["id"]))
	ok("the desert and harbor kits are named", Regions.by_id("desert_airfield").get("name") == "Red Mesa Desert" and Regions.by_id("coastal_harbor").get("name") == "Coastal Harbor")
	ok("the streamer built every extra region", p.zone.streamer.regions.size() == 3, p.zone.streamer.regions.size())
	ok("region buggies are parked", p.buggies.size() == Highway.IDS.size() and p.buggies.has("desert_hangar") and p.buggies.has("harbor_light"), p.buggies.keys())
	ok("region packs joined the town packs", p._packs.size() > 40, p._packs.size())
	var map := preload("res://scripts/vehicles/highway_map.gd").new()
	var labels: Array[String] = map.labels()
	for need in ["Red Mesa Desert", "Coastal Harbor", "DESERT ROSE MOTEL", "AIRFIELD HANGAR", "CONTROL TOWER", "KELP BAY PORT", "KELP HEAD LIGHT", "BRINE QUEEN", "SHED 4"]:
		ok("the map names %s" % need, need in labels, labels)
	map.free()


func _check_places() -> void:
	for id in ["desert_airfield", "coastal_harbor", "rocky_mountain_pass"]:
		for poi: Dictionary in Regions.by_id(id)["pois"]:
			ok("%s sits in %s" % [poi["name"], id], Regions.region_at(poi["at"])["id"] == id, poi["at"])
	for id in ["desert_gas", "desert_motel", "desert_hangar", "harbor_gate", "harbor_quay", "harbor_light"]:
		var buggy: Node3D = p.buggies.get(id)
		ok("%s is waiting" % id, buggy != null and is_instance_valid(buggy))
		if buggy == null:
			continue
		var local: Vector3 = p.zone.to_local(buggy.global_position)
		ok("%s stands on solid ground" % id, not below(Vector2(local.x, local.z), local.y + 8.0).is_empty(), local)


func _check_seams() -> void:
	p.zone.streamer.flush()
	_seam_line(Vector2(348, 0), Vector2.RIGHT, "desert west highway")
	_seam_line(Vector2(-50, 372), Vector2.DOWN, "harbor north highway")
	_drive_line(Vector2(250, 0), Vector2(370, 0), "town to Red Mesa")
	_drive_line(Vector2(-50, 250), Vector2(-50, 390), "town to Coastal Harbor")
	_drive_line(Vector2(-50, -380), Vector2(-50, -420), "town to Rocky Mountain Pass")


func _seam_line(middle: Vector2, along: Vector2, named: String) -> void:
	var side := Vector2(-along.y, along.x)
	var holes := 0
	var step := 0.0
	for i in range(-4, 5):
		var spot := middle + side * float(i) * 1.2
		var before := below(spot - along * 0.4)
		var after := below(spot + along * 0.4)
		if before.is_empty() or after.is_empty():
			holes += 1
		else:
			step = maxf(step, absf(before["y"] - after["y"]))
	ok("%s has solid ground" % named, holes == 0, holes)
	ok("%s has a flush deck" % named, step < 0.12, "%.3f m" % step)


func _drive_line(from: Vector2, to: Vector2, named: String) -> void:
	var holes := 0
	var step := 0.0
	var last := INF
	var samples := 16
	for i in samples + 1:
		var spot := from.lerp(to, float(i) / samples)
		var hit := below(spot)
		if hit.is_empty():
			holes += 1
			continue
		if is_finite(last):
			step = maxf(step, absf(hit["y"] - last))
		last = hit["y"]
	ok("%s stays on solid ground" % named, holes == 0, holes)
	ok("%s has no sudden drop" % named, step < 0.35, "%.3f m" % step)


func _check_streaming() -> void:
	var desert := _region("desert_airfield")
	var harbor := _region("coastal_harbor")
	ok("both kits expose streaming", desert != null and harbor != null and desert.has_method("stream") and harbor.has_method("load_all"))
	if desert == null or harbor == null:
		return
	put(Vector3(-50, 0.2, 0))
	p.zone.streamer.flush()
	ok("desert detail waits until someone is near", desert.loaded().size() < desert.chunk_count() or desert.chunk_count() == 0, "%d of %d" % [desert.loaded().size(), desert.chunk_count()])
	put(Vector3(768, 1.0, 0))
	p.zone.streamer.flush()
	ok("the desert streams in around a visitor", desert.chunk_count() == 0 or desert.loaded().size() > 0, desert.loaded().size())
	put(Vector3(-50, 1.0, 880))
	p.zone.streamer.flush()
	ok("the harbor streams in around a visitor", harbor.chunk_count() == 0 or harbor.loaded().size() > 0, harbor.loaded().size())


func _check_look() -> void:
	var streamer: Node = p.zone.streamer
	put(Vector3(-50, 0.2, 0))
	for i in 3:
		await get_tree().process_frame
	ok("home keeps its own name", streamer.current_name == "Rural Highway", streamer.current_name)
	put(Vector3(800, 1.0, 0))
	p.zone.streamer.flush()
	for i in 4:
		await get_tree().process_frame
	ok("the desert title comes up on the highway", streamer.current_name == "Red Mesa Desert", streamer.current_name)
	put(Vector3(-50, 1.0, 900))
	p.zone.streamer.flush()
	for i in 4:
		await get_tree().process_frame
	ok("the harbor title comes up on the coast road", streamer.current_name == "Coastal Harbor", streamer.current_name)
	put(Vector3(-50, 0.2, -700))
	p.zone.streamer.flush()
	for i in 4:
		await get_tree().process_frame
	ok("the pass title still comes up", streamer.current_name == "Rocky Mountain Pass", streamer.current_name)
