extends "res://tools/qa_open_world.gd"
## The horizon landmarks, the ladders and the ziplines, played alone with real input.
## godot --headless --path godot res://tools/qa_landmarks_verticality.tscn -- --no-signin
## Add --part=world, --part=ladders or --part=ziplines to run a third of it, side by side.

const Landmarks := preload("res://scripts/world_gen/horizon_landmarks.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const Zipline := preload("res://scripts/world_gen/rooftop_zipline.gd")

const FOUR: Array[StringName] = [&"radar_tower", &"dark_hangar", &"beached_freighter", &"broken_overpass"]
## Game seconds in a real one. Physics steps stay a sixtieth long.
const HURRY := 6.0
## Half the ground each one covers, for trees and roads: along x and z.
const FOOTPRINTS: Dictionary[StringName, Vector2] = {
	&"radar_tower": Vector2(9, 9), &"dark_hangar": Vector2(25, 20), &"beached_freighter": Vector2(20, 42), &"broken_overpass": Vector2(87, 8),
	&"town_launch": Vector2(5, 5), &"harbor_launch": Vector2(5, 5), &"summit_launch": Vector2(5, 5), &"meadow_landing": Vector2(6, 6),
}

var marks: Landmarks


func _ready() -> void:
	Engine.max_fps = 0
	Engine.max_physics_steps_per_frame = 12
	seed(9)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	marks = p.landmarks
	if marks == null:
		ok("the world raises its horizon landmarks", false)
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	clear_all()
	for pack in p._packs:
		pack["rest"] = 99999.0
	Engine.time_scale = HURRY
	Engine.physics_ticks_per_second = roundi(60 * HURRY)
	await ticks(20)
	if _part("world"):
		_check_landmarks()
		await _check_hangar()
		await _check_stores()
		await _check_origin()
	if _part("ladders"):
		for id in _on_land():
			await _check_ladder(id, marks.ladders[id])
		await _check_let_go()
		await _check_ladder_down()
	if _part("ziplines"):
		ok("three or four ziplines", marks.ziplines.size() in [3, 4], marks.ziplines.keys())
		for id: StringName in marks.ziplines:
			await _check_ride(id, marks.ziplines[id])
		await _check_early()
		await _check_moved()
	print("DONE fails=", fails)
	Engine.time_scale = 1.0
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func press(action: StringName) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


## Everything solid that the player's own body would be inside of, a little slimmer than it is.
func touching() -> Array:
	var body := CapsuleShape3D.new()
	body.radius = 0.24
	body.height = 1.6
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = body
	ask.collision_mask = 1
	ask.transform = Transform3D(Basis.IDENTITY, p.player.global_position + Vector3.UP * 0.95)
	ask.exclude = [p.player.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_shape(ask, 4).map(func(hit: Dictionary) -> String: return hit["collider"].name)


func stand(at: Vector3, up := 0.05) -> void:
	put(at + Vector3.UP * up)
	await ticks(14)
	await get_tree().process_frame


# The landmarks

func _check_landmarks() -> void:
	ok("all four horizon landmarks stand", FOUR.all(func(id: StringName) -> bool: return marks.landmarks.has(id)), marks.landmarks.keys())
	var shapes := 0
	for id: StringName in marks.landmarks:
		var root: Node3D = marks.landmarks[id]
		var count := 0
		var sound := root.global_transform.is_finite()
		for node: Node in root.find_children("*", "Node3D", true, false):
			sound = sound and (node as Node3D).global_transform.is_finite()
			if node is CollisionShape3D:
				count += 1
				sound = sound and node.shape != null and node.get_parent() is StaticBody3D and _has_size(node.shape)
		shapes += count
		ok("%s has sound bodies and places" % id, sound and count > 0, "%d shapes" % count)
		var gap := absf(root.position.y - p.zone.field.height_at(root.position.x, root.position.z))
		ok("%s is set down on the ground" % id, gap < 0.01, "%.3f m" % gap)
		_check_buried(id, root)
		if FOOTPRINTS.has(id):  # A road bridge belongs on its road.
			var around := FOOTPRINTS[id]
			var plants := _plants(Rect2(Vector2(root.position.x, root.position.z) - around, around * 2.0))
			ok("%s has no tree or rock growing through it" % id, plants.is_empty(), plants)
			var road := INF
			for i in 41:
				for j in 5:
					road = minf(road, p.zone.field.roads.gap_at(root.position.x + lerpf(-around.x, around.x, i / 40.0), root.position.z + lerpf(-around.y, around.y, j / 4.0)))
			ok("%s stands clear of the roads" % id, road > 3.0, road)
		for piece: Node in root.find_children("*", "MeshInstance3D", true, false):
			var coat: Material = piece.material_override if piece.material_override else piece.mesh.surface_get_material(0)
			var matte: bool = coat is ShaderMaterial and coat.shader.resource_path.ends_with("poi_matte.gdshader")
			if not matte and (not (coat is StandardMaterial3D) or coat.next_pass != null or coat.grow):
				ok("%s is painted plainly" % id, false, piece.name)
	print("collision shapes in all: ", shapes)
	for id in FOUR:
		var tall := 0.0
		for piece: Node in marks.landmarks[id].find_children("*", "MeshInstance3D", true, false):
			if piece.visibility_range_end == 0.0 and piece.mesh is ArrayMesh:
				tall = maxf(tall, (marks.landmarks[id].global_transform.affine_inverse() * piece.global_transform * piece.get_aabb()).end.y)
		ok("%s is on the skyline from any distance" % id, tall > 10.0, "%.1f m" % tall)


static func _has_size(shape: Shape3D) -> bool:
	if shape is BoxShape3D:
		return shape.size.is_finite() and shape.size.x > 0.0 and shape.size.y > 0.0 and shape.size.z > 0.0
	if shape is CylinderShape3D:
		return shape.radius > 0.0 and shape.height > 0.0
	return shape is ConvexPolygonShape3D and shape.points.size() >= 6 and Array(shape.points).all(func(spot: Vector3) -> bool: return spot.is_finite())


## No gap may show under it: its lowest solid at the middle of each side reaches into the soil.
func _check_buried(id: StringName, root: Node3D) -> void:
	var deepest := INF
	for node: Node in root.find_children("*", "CollisionShape3D", true, false):
		var box: AABB = marks.global_transform.affine_inverse() * (node.global_transform * node.shape.get_debug_mesh().get_aabb())
		var foot := box.get_center()
		deepest = minf(deepest, box.position.y - p.zone.field.height_at(foot.x, foot.z))
	ok("%s goes down into the soil" % id, deepest < -0.3 and deepest > -8.0, "%.2f m" % deepest)


func _plants(area: Rect2) -> Array:
	var found := []
	var field: WorldField = p.zone.field
	var cell := WorldWilderness.CELL
	var ground := func(x: float, z: float) -> Vector2: return Vector2(field.height_at(x, z), field.slope_at(x, z))
	for cx in range(floori(area.position.x / cell) - 1, ceili(area.end.x / cell) + 1):
		for cz in range(floori(area.position.y / cell) - 1, ceili(area.end.y / cell) + 1):
			var luck := hash(Vector3i(cx, cz, WorldWilderness.SEED))
			var at := Vector2(cx + 0.1 + 0.8 * WorldWilderness._part(luck, 0), cz + 0.1 + 0.8 * WorldWilderness._part(luck, 6)) * cell
			if not area.has_point(at):
				continue
			var pick := WorldWilderness._pick(field, at.x, at.y, WorldWilderness._part(luck, 12), WorldWilderness._part(luck, 18), ground, false)
			if not pick.is_empty() and pick[0] not in [&"tuft", &"sage", &"bush"]:
				found.append([pick[0], at])
	return found


## Dark inside at noon: from anywhere in the store, a wall or the roof is in the sun's way.
func _check_hangar() -> void:
	var root: Node3D = marks.landmarks[&"dark_hangar"]
	var turn := Basis(Vector3.UP, -PI * 0.5)
	await stand(root.position + turn * Vector3(0, 0.1, 19.0))
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var lit := 0
	for hour: float in [9.0, 12.0, 15.0]:
		var sun: Vector3 = WorldAtmosphere.sun_direction(hour)
		for x: float in [-14.0, -5.0, 5.0, 14.0]:
			for z: float in [-20.0, -13.0, -4.0, 6.0]:
				var from: Vector3 = marks.to_global(root.position + turn * Vector3(x, 1.2, z))
				var ray := PhysicsRayQueryParameters3D.create(from, from + sun * 200.0, 1, [p.player.get_rid()])
				lit += int(space.intersect_ray(ray).is_empty())
	ok("no sun reaches the back of the hangar", lit == 0, "%d of 48 spots lit" % lit)
	# On foot from the door to the store at the back.
	var way: Array[Vector3] = [Vector3(11.0, 0, 17.0), Vector3(11.0, 0, 4.0), Vector3(-9.0, 0, -3.0), Vector3(-9.0, 0, -13.0)]
	Input.action_press("move_forward")
	for step in way:
		var goal: Vector3 = root.position + turn * step
		for i in 700:
			var gap := goal - here()
			if Vector2(gap.x, gap.z).length() < 0.6:
				break
			face(gap)
			await get_tree().physics_frame
	Input.action_release("move_forward")
	var left: Vector3 = root.position + turn * way[-1] - here()
	ok("the hangar can be walked right through to its store", Vector2(left.x, left.z).length() < 1.0 and p.player.is_on_floor(), left)


func _check_stores() -> void:
	ok("the landmarks hold supply crates", marks.stores.crates.size() >= 5, marks.stores.crates.size())
	for crate in marks.stores.crates:
		await stand(crate.spot + Basis(Vector3.UP, crate.yaw) * Vector3(0, 0.1, 1.35), 0.1)
		for i in 60:
			if crate.grounded:
				break
			await get_tree().physics_frame
		face(Basis(Vector3.UP, crate.yaw) * Vector3.FORWARD)
		await ticks(12)
		await get_tree().process_frame
		var named := "the %s in the %s" % [crate.title(), crate.pad]
		ok("%s stands on its floor" % named, crate.grounded and absf(crate.position.y - crate.spot.y) < 0.6, crate.position - crate.spot)
		await look_for("Open ")
		ok("%s can be reached" % named, marks.stores.hud.offered().contains("Open "), [marks.stores.hud.offered(), here() - crate.position, touching()])
		await press(&"interact")
		ok("%s opens and gives something" % named, crate.is_open and not crate.pickups.is_empty(), crate.pickups.size())


## The origin moves as people travel. Landmarks have to keep to the ground, bodies and all.
func _check_origin() -> void:
	for id in FOUR:
		var root: Node3D = marks.landmarks[id]
		put(root.position + Vector3(0, 60, 0))
		await get_tree().physics_frame
		var off: float = marks.global_position.distance_to(p.zone.global_position)
		var from: Vector3 = p.zone.to_global(root.position + Vector3.UP * 55.0)
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, 1, [p.player.get_rid()]))
		ok("%s keeps its place when the origin moves" % id, off < 0.001 and not hit.is_empty() and root.is_ancestor_of(hit["collider"]), [off, p._frame])


# Ladders

## The ladders of the piers begin in the sea, for swimmers. scripts/water offers those.
func _on_land() -> Array:
	return marks.ladders.keys().filter(func(id: StringName) -> bool: return not String(id).begins_with("water_"))


func _foot_of(ladder: Ladder) -> Vector3:
	return ladder.transform * Vector3(0, 0, Ladder.STAND_OFF + 0.35)


func _check_ladder(id: StringName, ladder: Ladder) -> void:
	p.player.camera_rig.set_first_person(marks.ladders.keys().find(id) % 2 == 1)
	p.player.equip_weapon("m4")
	await stand(_foot_of(ladder))
	ok("%s ladder can be walked up to" % id, p.player.is_on_floor() and touching().is_empty(), [here() - _foot_of(ladder), touching()])
	await turn_to(ladder.global_transform * Vector3(0, 1.3, 0))
	ok("%s ladder says Climb Ladder" % id, marks.offered().begins_with("[") and marks.offered().ends_with("] Climb Ladder"), marks.offered())
	await press(&"interact")
	ok("%s ladder takes hold on the key" % id, p.player.traversal == ladder and p.player.weapon == "", p.player.traversal)
	if p.player.traversal != ladder:
		return
	var sounds := ladder.rungs_rung
	var worst := 0.0
	var blocked := []
	var views := true
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 2400:
		await get_tree().physics_frame
		if p.player.traversal != ladder:
			break
		if ladder.phase == Ladder.Phase.CLIMB:
			var spot := ladder.transform.affine_inverse() * here()
			worst = maxf(worst, Vector2(spot.x, spot.z - Ladder.STAND_OFF).length())
		var in_way := touching().filter(func(named: String) -> bool: return named != "Ladder")
		if not in_way.is_empty() and blocked.is_empty():
			blocked = [ladder.climbed, ladder.phase, in_way]
		views = views and p.player.camera_rig.camera.global_transform.is_finite()
	Input.action_release("move_forward")
	Input.action_release("sprint")
	ok("%s ladder is climbed in line, %.1f m" % [id, ladder.height], worst < 0.02 and views, "%.3f m off" % worst)
	ok("%s ladder is clear all the way up" % id, blocked.is_empty(), blocked)
	ok("%s ladder rings at its rungs" % id, ladder.rungs_rung - sounds >= floori(ladder.height / 0.6), ladder.rungs_rung - sounds)
	await ticks(30)
	var landed := ladder.transform * ladder.landing
	ok("%s ladder sets them down on top" % id, p.player.traversal == null and p.player.is_on_floor() and here().distance_to(landed) < 0.5, [here() - landed, touching()])
	ok("%s ladder gives the weapon back" % id, p.player.weapon == "m4", p.player.weapon)


## From the top all the way down again, and off at the bottom.
func _check_ladder_down() -> void:
	p.player.camera_rig.set_first_person(false)
	for id: StringName in [&"radar_tower", &"beached_freighter", &"dark_hangar", _on_land()[-1]]:
		var ladder: Ladder = marks.ladders[id]
		await stand(ladder.transform * ladder.landing)
		await look_for("] Climb Ladder")
		ok("%s ladder is offered from the top" % id, marks.offered().ends_with("] Climb Ladder"), [marks.offered(), here() - ladder.transform * ladder.landing])
		await press(&"interact")
		Input.action_press("move_back")
		for i in 2400:
			await get_tree().physics_frame
			if p.player.traversal != ladder:
				break
		Input.action_release("move_back")
		await ticks(20)
		var foot := ladder.transform * Vector3(0, 0, Ladder.STAND_OFF)
		ok("%s ladder is climbed down to the ground" % id, p.player.traversal == null and p.player.is_on_floor() and here().distance_to(foot) < 0.8, here() - foot)


func _check_let_go() -> void:
	var ladder: Ladder = marks.ladders[&"radar_tower"]
	await stand(_foot_of(ladder))
	await turn_to(ladder.global_transform * Vector3(0, 1.3, 0))
	await press(&"interact")
	Input.action_press("move_forward")
	await ticks(110)
	Input.action_release("move_forward")
	var high := ladder.climbed
	await ticks(20)
	ok("holding still stays on the rungs", p.player.traversal == ladder and absf(ladder.climbed - high) < 0.06 and high > 3.0, [high, ladder.climbed])
	await press(&"jump")
	var away := ladder.transform.affine_inverse() * here()
	ok("jump lets go of a ladder at once", p.player.traversal == null and ladder.phase == Ladder.Phase.IDLE, p.player.traversal)
	await ticks(120)
	var spot := ladder.transform.affine_inverse() * here()
	ok("and drops them clear of it", p.player.is_on_floor() and spot.z > away.z and spot.z > 1.0 and here().y < ladder.position.y + 0.6, spot)
	# Shot off the rungs: down to where friends can reach.
	await stand(_foot_of(ladder))
	await turn_to(ladder.global_transform * Vector3(0, 1.3, 0))
	await press(&"interact")
	Input.action_press("move_forward")
	await ticks(110)
	Input.action_release("move_forward")
	p.player.go_down()
	await ticks(3)
	ok("going down on a ladder falls to the ground", p.player.traversal == null and here().y < ladder.position.y + 0.5, here().y - ladder.position.y)
	p.player.revive(100.0)
	await ticks(5)


# Ziplines

func _board(line: Zipline) -> bool:
	await stand(line.position + line.start_spot() - Vector3.UP * (Zipline.CABLE_OVER - Zipline.HANG))
	await look_for("Ride Zipline")
	var offer := marks.offered()
	await press(&"interact")
	return offer.begins_with("[") and offer.ends_with("] Ride Zipline") and p.player.traversal == line


func _check_ride(id: StringName, line: Zipline) -> void:
	p.player.camera_rig.set_first_person(marks.ziplines.keys().find(id) % 2 == 1)
	p.player.equip_weapon("m4")
	ok("%s runs from high to low" % id, line.start_spot().y - line.end_spot().y > 12.0 and line.length > 90.0, "%.0f m long, %.0f m down" % [line.length, line.start_spot().y - line.end_spot().y])
	ok("%s says Ride Zipline and takes hold" % id, await _board(line), [marks.offered(), here() - line.position - line.start_spot(), touching()])
	if p.player.traversal != line:
		return
	var fastest := 0.0
	var worst := 0.0
	var step := 0.0
	var lowest := INF
	var blocked := []
	var last := here()
	var took := 0
	for i in 3600:
		await get_tree().physics_frame
		if p.player.traversal != line:
			break
		took += 1
		var spot := here()
		step = maxf(step, spot.distance_to(last))
		last = spot
		fastest = maxf(fastest, line.speed)
		if took > 15:
			var along := line.position + line._start + line._way * line.travelled + Vector3.DOWN * Zipline.HANG
			worst = maxf(worst, spot.distance_to(along))
			if line.travelled > 6.0 and line.travelled < line.length - 14.0:
				lowest = minf(lowest, spot.y - p.zone.height_at(spot.x, spot.z))
			var in_way := touching()
			if not in_way.is_empty() and blocked.is_empty():
				blocked = [line.travelled, in_way]
	ok("%s rides smoothly along the cable" % id, worst < 0.05 and step < 0.5 and fastest > 10.0, "%.1f s, %.1f m/s at most, %.2f m a step, %.3f m off" % [took / 60.0, fastest, step, worst])
	ok("%s touches nothing on the way" % id, blocked.is_empty() and lowest > 1.0, ["%.1f m over the ground at least" % lowest, blocked])
	var off := here()
	var carried: float = p.player.velocity.slide(Vector3.UP).length()
	ok("%s ends at its far portal with some speed left" % id, line.last_end == "end" and p.player.traversal == null and carried > 2.0, [line.last_end, carried])
	await ticks(60)
	var goal := line.position + line.end_spot()
	ok("%s sets them down at the end" % id, p.player.is_on_floor() and here().distance_to(goal) < 4.0 and (here() - off).dot(line._way) > 0.15 and touching().is_empty(), [here() - goal, touching()])
	ok("%s gives the weapon back" % id, p.player.weapon == "m4", p.player.weapon)


func _check_early() -> void:
	p.player.camera_rig.set_first_person(false)
	var line: Zipline = marks.ziplines[&"radar_to_hangar"]
	ok("boards again after a ride", await _board(line))
	await ticks(150)
	var at := here()
	await press(&"jump")
	ok("jump lets go of a zipline at once", p.player.traversal == null and line.last_end == "early" and p.player.velocity.dot(line._way) > 3.0, [line.last_end, p.player.velocity])
	await ticks(260)
	ok("and falls to the ground under it", p.player.is_on_floor() and here().y < at.y - 5.0, here() - at)


## A fast travel or a server's correction in mid ride wins over the cable.
func _check_moved() -> void:
	var line: Zipline = marks.ziplines[&"town_to_overpass"]
	ok("boards at the town launch", await _board(line))
	await ticks(60)
	var home := town(-13.0, -3.4)
	put(home)
	await ticks(10)
	ok("being moved elsewhere lets go of the cable", p.player.traversal == null and here().distance_to(home) < 2.0, here() - home)
