extends "res://tools/qa_open_world.gd"
## Hunter blinds off the roads: each has a lean-to, a crate, and room to walk up.
## godot --headless --path godot res://tools/qa_detour_blinds.tscn -- --no-signin

const Blinds := preload("res://scripts/world_gen/detour_blinds.gd")
const Ambience := preload("res://scripts/region_ambience.gd")


func _ready() -> void:
	Engine.max_fps = 0
	Career.use_qa_account("qa_detour_blinds")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(28)
	clear_all()
	var blinds: Node3D = p.get_node_or_null("DetourBlinds")
	ok("the open world raises the hunter blinds", blinds != null)
	if blinds == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	ok("there is a blind off each later road", blinds.blinds.size() == Blinds.SITES.size(), blinds.blinds.size())
	for i in blinds.blinds.size():
		var root: Node3D = blinds.blinds[i]
		var at := Places.stand([Blinds.SITES[i][0], Blinds.SITES[i][1], Blinds.SITES[i][2]])
		ok("%s blind sits on the ground" % Blinds.SITES[i][0], absf(root.position.y - at.y) < 0.2, [root.position, at])
		var crates: Array = p.no_fake.containers.filter(func(box: Node) -> bool: return box.global_position.distance_to(root.global_position) < 4.0)
		ok("%s blind has a crate to search" % Blinds.SITES[i][0], not crates.is_empty(), crates.size())
		put(root.position + Vector3(0.0, 0.12, 3.2))
		await ticks(16)
		ok("%s blind can be walked up to" % Blinds.SITES[i][0], p.player.is_on_floor(), here())
	var before: Vector3 = blinds.blinds[0].global_position
	blinds.shift_world(Vector3(12.0, 0.0, 0.0))
	ok("blinds move with the floating origin", blinds.blinds[0].global_position.distance_to(before + Vector3(12.0, 0.0, 0.0)) < 0.05, blinds.blinds[0].global_position)
	blinds.shift_world(Vector3(-12.0, 0.0, 0.0))
	ok("blinds come back after the origin returns", blinds.blinds[0].global_position.distance_to(before) < 0.05, blinds.blinds[0].global_position)
	var spots: Dictionary = Places.SOUND_SPOTS
	for named: String in ["millbrook", "timber", "lookout", "cinder", "gulch", "city", "maple", "cove"]:
		ok("%s has a place sound" % named, spots.has(named), spots.keys())
	var from_later := false
	for accent: Dictionary in Ambience.ACCENTS:
		if "millbrook" in accent["from"] or "cinder" in accent["from"] or "cove" in accent["from"]:
			from_later = true
	ok("later places have their own creaks and rings", from_later)
	remove_child(p)
	p.queue_free()
	await ticks(4)
	var server: Node = load("res://scripts/dedicated_server.gd").new()
	server.insecure = true
	server.auth_mode = "local"
	server.port = 7818
	add_child(server)
	await ticks(16)
	var server_blinds: Node3D = server.get_node_or_null("DetourBlinds")
	ok("the dedicated server raises the hunter blinds", server_blinds != null)
	if server_blinds:
		ok("the server raises every blind", server_blinds.blinds.size() == Blinds.SITES.size(), server_blinds.blinds.size())
		var solid := 0
		for root: Node3D in server_blinds.blinds:
			if root.has_node("Solids"):
				solid += 1
		ok("every server blind has a solid wall", solid == Blinds.SITES.size(), solid)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))
