extends "res://tools/qa_open_world.gd"
## The fittings of the vault hub, used in the live world with real input: the signs and the map
## boards tell the truth, the wall switches work the lights, every lamp can be shot out, the rack
## arms whoever comes, the lockers and toolboxes open for good, and all of it is solid.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_vault_hub.tscn -- --no-signin
## Add --part=signs, solid, levers, rack, search, boards or lamps to run one part. With a display,
## --shots=<folder> takes pictures of the live player down there instead.

const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/tunnel_vaults.gd")
const Save := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")
const PARTS: Array[String] = ["signs", "solid", "levers", "rack", "search", "boards", "lamps"]
## Where the player stands, where they look, and how far up.
const SHOTS := {
	"wide": [Vector3(-0.8, 0.05, -3.5), Vector3(4.4, 0, -10.0), 0.04],
	"spawn": [Vector3(-1.3, 0.05, 4.4), Vector3(0.6, 0, -9), 0.0], "supplies": [Vector3(-1.0, 0.05, -4.2), Vector3(-4.2, 0, -8.6), 0.0],
	"rack": [Vector3(1.9, 0.05, -4.6), Vector3(4.4, 0, -7.0), 0.02], "map": [Vector3(1.4, 0.05, -11.0), Vector3(4.4, 0, -12.1), 0.05],
	"gate": [Vector3(-1.6, 0.05, 1.4), Vector3(4.2, 0, -0.1), 0.06], "dark": [Vector3(-1.3, 0.05, 4.4), Vector3(0.6, 0, -9), 0.0],
}

var v: Vaults


func _ready() -> void:
	Engine.max_fps = 0
	Save.path = "user://qa_vault_hub_%d.json" % OS.get_process_id()
	var folder := ""
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			folder = arg.trim_prefix("--shots=")
		elif arg.begins_with("--part="):
			only = arg.trim_prefix("--part=")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	await ticks(30)
	v = p.vaults
	if folder != "":
		await _take_shots(folder, only)
	else:
		for part in PARTS:
			if only == "" or part == only:
				await call("_check_" + part)
	if FileAccess.file_exists(Save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Stand in the hub and look at a place in it.
func _stand(at: Vector3, toward: Vector3) -> void:
	put(Sites.HUB + Vector3(at.x, 0.05, at.z))
	face((toward - at).slide(Vector3.UP))
	await ticks(6)


## In front of something that hangs or stands at a wall.
func _before(at: Vector3, yaw: float, off := 1.25) -> void:
	await _stand(Sites.stood(at, yaw) * Vector3(0, 0, off), at)


func _tap(action: String) -> void:
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)
	await ticks(2)


## What the one prompt on the screen says.
func _prompts() -> String:
	return " | ".join(v.hud.Prompt.of(v.hud).shown())


func _check_signs() -> void:
	for i in Sites.STATIONS.size():
		var title := String(Sites.STATIONS[i]["name"]).to_upper()
		var mine: Array = v.view.signs.filter(func(row: Dictionary) -> bool: return row["station"] == i)
		ok("%s: over its bay, across the hub both ways and on both maps" % title, mine.size() == 5, mine.size())
		ok("%s: by its name" % title, mine.all(func(row: Dictionary) -> bool: return row["label"].text == title))
		var out := Transit.street_of(i) - Sites.HUB
		var real := Vector2(out.x, out.z)
		ok("%s: %s is how far its station is" % [title, Sites.far_words(i)], absf(Sites.distance_of(i) - real.length()) < 30.0 and mine.all(func(row: Dictionary) -> bool: return row["far"].text.contains(Sites.far_words(i).get_slice(" ", 0))))
		var toward := {"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "SE": Vector2(1, 1), "S": Vector2(0, 1), "SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1)}
		ok("%s: and which way" % title, absf(real.angle_to(toward[Sites.bearing_of(i)])) < PI * 0.13)
		# It hangs over its own gate, and faces the hub.
		var over: Label3D = mine[2]["label"] if mine[2]["label"].position.distance_to(Sites.gate_of(i).origin) < 5.0 else mine[0]["label"]
		var faces := over.global_basis.z
		ok("%s: the sign looks into the hub" % title, faces.dot(-Sites.gate_of(i).basis.z) > 0.99, faces)


func _check_solid() -> void:
	var space := p.get_world_3d().direct_space_state
	var things: Array[Array] = [["the rack", Sites.RACK + Vector3.UP, Sites.RACK_YAW]]
	for row in Sites.BOARDS:
		things.append(["a map board", row[0], row[1]])
	for row in Sites.SWITCHES:
		things.append(["a switch box", row[1], row[2]])
	for row in Sites.CONTAINERS:
		things.append(["a toolbox on its ledge" if row[0] else "a locker", row[1] + Vector3.UP * (0.15 if row[0] else 0.9), row[2]])
	for thing in things:
		var frame := Sites.stood(thing[1], thing[2])
		var from: Vector3 = p.zone.to_global(Sites.HUB + frame * Vector3(0, 0, 2.5))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, p.zone.to_global(Sites.HUB + frame.origin), 1))
		ok("%s at %s is solid" % [thing[0], thing[1]], not hit.is_empty() and from.distance_to(hit["position"]) < 2.5, hit.get("position"))
		# Walked into, slid along, and walked away from.
		await _before(Vector3(thing[1].x, 0, thing[1].z), thing[2], 1.4)
		var side := frame.basis.x
		for lean: float in [0.0, 0.8, -0.8]:
			face(-frame.basis.z + side * lean)
			Input.action_press("move_forward")
			await ticks(35)
		var at := here() - Sites.HUB
		var room := (Sites.LONG if absf(frame.basis.z.z) > 0.5 else Sites.HALF) - 0.2
		var deep := absf(at.z) if absf(frame.basis.z.z) > 0.5 else absf(at.x)
		face(frame.basis.z)
		await ticks(35)
		Input.action_release("move_forward")
		ok("%s keeps people out and lets them go" % thing[0], deep < room and at.y > -0.1 and (here() - Sites.HUB - at).dot(frame.basis.z) > 0.9, [at, here() - Sites.HUB])
	for i in Sites.STATIONS.size():
		for side: float in [-1.0, 1.0]:
			var gate := Sites.gate_of(i)
			var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(Sites.HUB + gate * Vector3(side * 2.82, 1.2, -2.0)), p.zone.to_global(Sites.HUB + gate * Vector3(side * 2.82, 1.2, 0.2)), 1)
			var hit := space.intersect_ray(ray)
			ok("gate %d: its post is solid" % (i + 1), not hit.is_empty() and ray.from.distance_to(hit["position"]) < 1.85)


func _lamp_of(circuit: StringName) -> int:
	if circuit == &"beacons":
		return Sites.strips().size()
	if circuit == &"exits":
		return 0
	if circuit == &"bunks":
		return 8
	return 5


func _check_levers() -> void:
	var lights := v.view.lights
	ok("overhead zones start on", lights.is_on(&"bunks") and lights.is_on(&"chamber") and lights.is_on(&"exits") and lights.is_on(&"beacons"))
	ok("the strips of every zone burn", lights.glow(0) > 0.99 and lights.glow(5) > 0.99 and lights.glow(8) > 0.99)
	ok("the chamber fill is warm and bright", lights._hall[2].light_energy > 2.4 and lights._hall[2].light_color.r > lights._hall[2].light_color.b, [lights._hall[2].light_energy, lights._hall[2].light_color])
	ok("the bunks and the exits are lit too", lights._hall[0].light_energy > 2.4 and lights._hall[4].light_energy > 2.4, [lights._hall[0].light_energy, lights._hall[4].light_energy])
	ok("the walls take the warm fill", float(lights._coats[0].get_shader_parameter(&"mains")) > 0.99)
	for k in Sites.SWITCHES.size():
		var row := Sites.SWITCHES[k]
		var circuit: StringName = row[0]
		var title: String = v.props.title_of(circuit)
		await _before(row[1], row[2])
		await look_for("%s: Switch Off")
		ok("switch %d asks for the key" % k, _prompts() == "[E] %s: Switch Off" % title or v.offered().ends_with("%s: Switch Off" % title), _prompts())
		ok("switch %d: one prompt on the screen" % k, v.hud.Prompt.of(v.hud).shown().size() == 1, _prompts())
		var first := _lamp_of(circuit)
		var lever: Node3D = v.props.levers[k]["lever"]
		var up := lever.rotation.x
		await _tap("interact")
		await ticks(40)
		ok("switch %d puts them out" % k, not lights.is_on(circuit) and lights.glow(first) < 0.01, lights.glow(first))
		ok("switch %d is thrown over" % k, absf(lever.rotation.x - up) > 1.0)
		if circuit != &"beacons":
			for other: StringName in [&"bunks", &"chamber", &"exits"]:
				if other != circuit:
					ok("%s stays lit while %s is off" % [other, circuit], lights.is_on(other) and lights.glow(_lamp_of(other)) > 0.99)
		if circuit == &"chamber":
			ok("the rack fill goes with the chamber", lights._rack.light_energy < 0.05)
			ok("the bays keep their own light", p.tunnel_transit.hub_bays.all(func(set: Dictionary) -> bool: return set["pod"].get_node(^"Lamp").visible))
		await look_for("%s: Switch On")
		ok("and says how to undo it", v.offered().ends_with("%s: Switch On" % title), v.offered())
		await _tap("interact")
		await ticks(40)
		ok("switch %d lights them again" % k, lights.is_on(circuit) and lights.glow(first) > 0.99)
	for circuit: StringName in [&"bunks", &"chamber", &"exits"]:
		lights.flip(circuit)
	await ticks(40)
	ok("every overhead zone can go dark together", float(lights._coats[0].get_shader_parameter(&"mains")) < 0.01 and lights.glow(0) < 0.01 and lights.glow(5) < 0.01 and lights.glow(8) < 0.01)
	for circuit: StringName in [&"bunks", &"chamber", &"exits"]:
		lights.flip(circuit)
	await ticks(40)
	ok("and come back on together", lights.glow(0) > 0.99 and lights.glow(5) > 0.99 and lights.glow(8) > 0.99 and float(lights._coats[0].get_shader_parameter(&"mains")) > 0.99)


func _check_rack() -> void:
	for k in Sites.RACK_GUNS.size():
		var slot: Dictionary = v.props.slots[k]
		var kind: String = slot["kind"]
		var title: String = Weapons.spec(kind)["label"]
		p.player.owned_weapons.erase(kind)
		await _before(Vector3(slot["at"].x, 0, slot["at"].z), Sites.RACK_YAW)
		await turn_to(slot["gun"].global_position + Vector3.UP * 0.55)
		ok("%s is on offer" % title, slot["gun"].visible and v.offered().ends_with("Take " + title), v.offered())
		await _tap("interact")
		ok("%s is in hand, loaded" % title, p.player.weapon == kind and p.player._ammo[kind]["mag"] > 0 and p.player._ammo[kind]["reserve"] > 0, p.player.weapon)
		ok("%s: its place is empty" % title, not slot["gun"].visible and not v.offered().ends_with(title), v.offered())
		await _tap("interact")
		ok("%s cannot be taken twice" % title, not slot["gun"].visible)
		slot["left"] = 0.0
		await ticks(4)
		ok("%s does not come back while they look" % title, not slot["gun"].visible)
	await _stand(Vector3(0, 0, 14), Vector3(0, 0, 20))
	ok("the rack fills up behind their back", v.props.slots.all(func(slot: Dictionary) -> bool: return slot["gun"].visible))
	var kind: String = Sites.RACK_GUNS[0]
	p.player.set_loot_rarity(kind, 4)
	p.player._ammo[kind]["reserve"] = 0
	await _before(Vector3(v.props.slots[0]["at"].x, 0, v.props.slots[0]["at"].z), Sites.RACK_YAW)
	await turn_to(v.props.slots[0]["gun"].global_position + Vector3.UP * 0.55)
	ok("someone who has one is offered rounds for it", v.offered().contains("Restock"), v.offered())
	await _tap("interact")
	ok("and keeps their better one", p.player.loot_rarity_of(kind) == 4 and p.player._ammo[kind]["reserve"] > 0)


func _check_search() -> void:
	ok("they are with all the other lockers", v.props.containers.size() == Sites.CONTAINERS.size() and v.props.containers.all(func(box: Node3D) -> bool: return box in p.no_fake.containers))
	for box: Node3D in v.props.containers:
		var at := box.position - Sites.HUB
		var title: String = box.title()
		await _before(Vector3(at.x, 0, at.z), rad_to_deg(box.yaw), 1.2)
		await turn_to(box)
		ok("%s at %s asks to be searched" % [title, at], _prompts().ends_with("Search " + title), _prompts())
		var before: int = p.loot.loose.size()
		await _tap("interact")
		ok("%s opens" % title, box.looted)
		ok("%s: something falls out" % title, p.loot.loose.size() > before)
		await ticks(60)
		var fell: Array = p.loot.loose.slice(before)
		for pickup: Node3D in fell:
			ok("%s: and lands in the open" % title, absf(pickup.position.x - Sites.HUB.x) < Sites.HALF + 0.1 and pickup.position.y - Sites.HUB.y > -0.1 and pickup.position.y - Sites.HUB.y < pickup.HOVER + 0.3, pickup.position - Sites.HUB)
			# Out of the way of the next one.
			p.loot.put_away(pickup)
		ok("%s stands open" % title, box.swung() > 1.5, box.swung())
	await _stand(Vector3(0, 0, 10), Vector3(0, 0, 20))
	await ticks(60)
	ok("all of them stay open", v.props.containers.all(func(box: Node3D) -> bool: return box.looted and box.swung() > 1.5))


func _check_boards() -> void:
	for row in Sites.BOARDS:
		await _before(row[0], row[1], 1.6)
		await look_for("Read the Map")
		ok("a map board asks for the key", v.offered().contains("Read the Map"), v.offered())
		await _tap("interact")
		ok("and opens the map", Boot.map_open)
		p._set_map_open(false)
		await ticks(4)
	ok("which takes nobody anywhere", not p.can_travel("desert_pad"))


func _check_lamps() -> void:
	var lights := v.view.lights
	ok("every lamp has glass that can be shot", lights.lamps.size() == Sites.strips().size() + Sites.beacons().size() and lights.lamps.all(func(lamp: Node3D) -> bool: return lamp.is_in_group(&"breakable")))
	p.player.take_weapon("m4")
	await ticks(40)
	var amber := Sites.strips().size()
	for k: int in [5, 12 + 6, amber + 1, amber + 6]:
		var lamp: Node3D = lights.lamps[k]
		var at: Vector3 = lamp.position
		var out := Vector3(at.x - signf(at.x) * 2.4, 0, at.z + 2.0) if absf(at.x) < 4.3 else Vector3(signf(at.x) * 3.4, 0, at.z)
		await _stand(out, at)
		for shot in 12:
			if lamp.broken:
				break
			await _aim_at(lamp.aim_center())
			Input.action_press("attack")
			await ticks(3)
			Input.action_release("attack")
			await ticks(5)
		ok("lamp %d is shot out" % k, lamp.broken and lights.glow(k) == 0.0)
	ok("the others burn on", lights.glow(0) > 0.99 and lights.glow(amber) > 0.99)
	for lamp in lights.lamps:
		if lamp.broken:
			lamp.left = 0.01
	await ticks(4)
	ok("they are mended in time", lights.lamps.all(func(lamp: Node3D) -> bool: return not lamp.broken))


## The camera over the shoulder looks a little across the way the player faces.
func _aim_at(at: Vector3) -> void:
	for again in 4:
		var way := (at - p.get_viewport().get_camera_3d().global_position).normalized()
		p.player.camera_rig.yaw = atan2(-way.x, -way.z) - p.player.camera_rig._shoulder_yaw()
		p.player.camera_rig.pitch = asin(way.y)
		await ticks(2)


func _take_shots(folder: String, only: String) -> void:
	for id: String in SHOTS:
		if only != "" and id not in only.split(","):
			continue
		var row: Array = SHOTS[id]
		if id == "dark":
			for lever in v.props.levers:
				if lever["circuit"] != &"beacons" and v.view.lights.is_on(lever["circuit"]):
					v.props.flip(lever)
		await _stand(row[0], row[1])
		p.player.camera_rig.pitch = row[2]
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		print("SHOT %s  draws %d  primitives %d" % [id, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		get_viewport().get_texture().get_image().save_png(folder.path_join(id + ".png"))
