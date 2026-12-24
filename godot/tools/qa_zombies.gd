extends Node
## Every zombie kind in the live zone, played alone:
## godot --headless --path godot res://tools/qa_zombies.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")

const Human := preload("res://scripts/zombie_human.gd")
# How tall each body stands, to the centimeter.
const HEIGHTS := {
	Human.Look.SHAMBLER: 1.76, Human.Look.RUNNER: 1.77, Human.Look.BRUTE: 1.90, Human.Look.BOSS: 1.94,
	Human.Look.WOMAN: 1.68, Human.Look.OFFICE: 1.80, Human.Look.JOGGER: 1.70,
}

var p: Node3D
var fails := 0
var _next := 9300


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func spawn(kind: int, gap: float, mirror := false, look := -1) -> CharacterBody3D:
	for id in p._zombies.keys():
		p._retire(p._zombies[id])
		p._zombies.erase(id)
	p.player.global_position = p.zone.to_global(Vector3(-62, 0.1, 0))
	p.player.velocity = Vector3.ZERO
	p.player.health = 100.0
	_next += 1
	# Walk on to a number that brings the wanted body.
	while look >= 0 and Zombie.look_for(kind, _next) != look:
		_next += 1
	var at: Vector3 = p.zone.to_global(Vector3(-62 + gap, 0.1, 0))
	var z: CharacterBody3D
	if kind == Zombie.Kind.BOSS:
		# Only the rounds have a boss, so this world cannot make one itself.
		z = CharacterBody3D.new()
		z.set_script(Zombie)
		z.arena_id = _next
		z.kind = kind
		z.replica = mirror
		z.position = at
		z.target_position = at
		p.add_child(z)
	else:
		z = p._make_zombie(_next, at, mirror, kind, false, 0)
	z.player = p.player
	return z


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(45)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 999.0
	_check_models()
	_check_crowd()
	await _check_shared_look()
	for kind: int in Zombie.LOOKS:
		for look: int in Zombie.LOOKS[kind]:
			await _check_body(kind, look)
	await _check_attack("shambler", Zombie.Kind.WALKER)
	await _check_attack("runner", Zombie.Kind.RUNNER)
	await _check_attack("brute", Zombie.Kind.BRUTE)
	await _check_dodge()
	await _check_replica()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Every model loads with its maps and stands at a real person's height, unscaled.
func _check_models() -> void:
	ok("there are seven people", Human.Look.size() == 7 and Human.BODIES.size() == 7 and Human.MAPS.size() == 7 and HEIGHTS.size() == 7)
	for look: int in Human.Look.values():
		var title: String = Human.Look.keys()[look]
		var body := Node3D.new()
		body.set_script(Human)
		add_child(body)
		body.setup(look, 5)
		var mesh: Mesh = body._skin_mesh.mesh
		var tall := mesh.get_aabb().size.y
		var unscaled: bool = body._skin_mesh.global_basis.get_scale().is_equal_approx(Vector3.ONE)
		ok(title + " stands at a real height", absf(tall - float(HEIGHTS[look])) < 0.006 and unscaled, "%.3f m" % tall)
		var triangles: int = mesh.surface_get_array_index_len(0) / 3
		ok(title + " has its mesh and both maps", triangles > 5000 and Human.MAPS[look][0].get_width() == 2048 and Human.MAPS[look][1].get_width() == 1024, "%d triangles" % triangles)
		body.free()


## Any run of spawn numbers brings a mixed crowd, and the same number always the same person.
func _check_crowd() -> void:
	for kind: int in [Zombie.Kind.WALKER, Zombie.Kind.RUNNER]:
		var seen := {}
		var people := {}
		for number in range(200, 212):
			var look: int = Zombie.look_for(kind, number)
			seen[look] = true
			people["%d %s" % [look, Human.tints_for(number)]] = true
		ok(Zombie.Kind.keys()[kind] + " crowd mixes every body in its pool", seen.size() == Zombie.LOOKS[kind].size() and seen.size() == 4, seen.size())
		ok(Zombie.Kind.keys()[kind] + " crowd of twelve has no two alike", people.size() == 12, people.size())
	var apart := true
	for number in 8:
		for kind: int in 2:
			for next: int in 2:
				apart = apart and Zombie.look_for(kind, number) != Zombie.look_for(next, number + 1)
	ok("two in a row are never the same person", apart)
	var steady := true
	var muted := true
	var strongest := 0.0
	for number in 3000:
		var tints: Dictionary = Human.tints_for(number)
		steady = steady and tints == Human.tints_for(number)
		for part: String in tints:
			if tints[part] is Vector3:
				var tint: Vector3 = tints[part]
				var top := maxf(tint.x, maxf(tint.y, tint.z))
				strongest = maxf(strongest, 1.0 - minf(tint.x, minf(tint.y, tint.z)) / top)
				muted = muted and top < 1.5
	ok("the same number always gives the same tints", steady)
	ok("every tint is a muted one", muted and strongest < 0.2, "strongest hue shift %.2f" % strongest)


## The host's zombie and a guest's copy of it are the same person, even when a node
## with that name is already there and the engine renames the second one.
func _check_shared_look() -> void:
	for kind: int in [Zombie.Kind.WALKER, Zombie.Kind.RUNNER]:
		var same := true
		for i in 4:
			var ours := spawn(kind, 14.0)
			var at: Vector3 = ours.global_position + Vector3(0, 0, 3)
			var copy: CharacterBody3D = p._make_zombie(ours.arena_id, at, true, kind, false, 0)
			same = same and ours.humanoid.look == copy.humanoid.look and ours.humanoid.tints == copy.humanoid.tints and ours.humanoid.gait == kind
			for part: String in copy.humanoid.tints:
				same = same and copy.humanoid._skin_mesh.get_instance_shader_parameter(part) == ours.humanoid.tints[part]
			ours.queue_free()
			await ticks(2)
		ok(Zombie.Kind.keys()[kind] + " looks the same to every player", same)


## Shots land on the body that is drawn, a hit rocks it, and it dies lying on the ground.
func _check_body(kind: int, look: int) -> void:
	var title: String = "%s %s" % [Zombie.Kind.keys()[kind], Human.Look.keys()[look]]
	var z: CharacterBody3D = spawn(kind, 14.0, true, look)
	await ticks(20)
	var body: Node3D = z.humanoid
	# People, not giants: the shape that bumps into things covers the drawn body closely.
	var tall: float = body._skin_mesh.mesh.get_aabb().size.y * body._skin_mesh.global_basis.y.length()
	var hull: float = (z.find_children("*", "CollisionShape3D", false, false)[0].shape as CapsuleShape3D).height
	ok(title + " fits its collision shape", body.look == look and hull - tall > -0.06 and hull - tall < 0.13, "%.3f m, collision %.3f m" % [tall, hull])
	var head: Vector3 = body.head_position()
	var side := z.global_basis.x
	ok(title + " head can be hit", not body.intersect_skin(head + side * 3.0, head - side * 3.0).is_empty() and z.zone_on_ray(head + side * 3.0, -side, 1.0) == Zombie.Zone.HEAD)
	var chest: Vector3 = z.aim_center()
	ok(title + " chest can be hit", not body.intersect_skin(chest + side * 3.0, chest - side * 3.0).is_empty())
	var past := head + Vector3.UP * 0.6
	ok(title + " a shot overhead misses", body.intersect_skin(past + side * 3.0, past - side * 3.0).is_empty())
	z.hit_from = z.global_position + side * 4.0
	z.show_hit(Zombie.Zone.BODY)
	await ticks(6)
	ok(title + " leans away from a hit", (body.head_position() - head).dot(-side) > 0.015, snappedf((body.head_position() - head).dot(-side), 0.001))
	for from: Vector3 in [-z.global_basis.z, z.global_basis.z]:
		if z.dead:
			z = spawn(kind, 14.0, true, look)
			await ticks(10)
			body = z.humanoid
		z.hit_from = z.global_position + from * 4.0
		z._die(Zombie.Zone.BODY, false)
		await ticks(150)
		var low := INF
		var high := -INF
		var skeleton: Skeleton3D = body._dst
		for bone in ["Head", "spine_03", "pelvis", "calf_l", "calf_r", "foot_l", "foot_r", "hand_l", "hand_r"]:
			var y: float = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin).y - z.global_position.y
			low = minf(low, y)
			high = maxf(high, y)
		ok(title + " lies on the ground", low > -0.03 and high < 0.62, "%.2f to %.2f" % [low, high])
		p._zombies.erase(z.arena_id)


func _check_attack(title: String, kind: int) -> void:
	var z := spawn(kind, 6.5)
	z.chase_speed = p.PACE[kind]
	var swung := [-1.0]
	z.swung.connect(func() -> void: swung[0] = 0.0)
	var top := 0.0
	var pushed := 0.0
	var waited := 0.0
	for i in 600:
		await get_tree().physics_frame
		if swung[0] >= 0.0:
			swung[0] += 1.0 / 60.0
			top = maxf(top, z.velocity.length())
		if p.player.health < 100.0:
			waited = swung[0]
			break
	for i in 6:
		await get_tree().physics_frame
		pushed = maxf(pushed, p.player.velocity.length())
	var due: float = Zombie.Humanoid.ATTACK_LANDS[kind]
	ok(title + " lands a blow after its wind-up", waited > due - 0.06 and waited < due + 0.12, "%.2f s, health %d" % [waited, p.player.health])
	if kind == Zombie.Kind.RUNNER:
		ok("runner lunges", top > 6.0, snappedf(top, 0.1))
	if kind == Zombie.Kind.BRUTE:
		ok("the slam throws the player back", pushed > 2.5, snappedf(pushed, 0.1))


## Stepping out during the wind-up avoids the slam altogether.
func _check_dodge() -> void:
	var z := spawn(Zombie.Kind.BRUTE, 1.6)
	var swung := [false]
	z.swung.connect(func() -> void: swung[0] = true)
	for i in 240:
		if swung[0]:
			break
		await get_tree().physics_frame
	p.player.global_position = p.zone.to_global(Vector3(-68, 0.1, 0))
	await ticks(62)
	ok("a slam can be dodged", swung[0] and p.player.health == 100.0, p.player.health)


## Guests see the slam from the swing flag alone. It shoves them, and the host owns the damage.
func _check_replica() -> void:
	var z := spawn(Zombie.Kind.BRUTE, 1.5, true)
	z.target_yaw = PI * 0.5
	await ticks(40)
	z.humanoid.attack()
	var pushed := 0.0
	for i in 70:
		await get_tree().physics_frame
		pushed = maxf(pushed, p.player.velocity.length())
	ok("a guest is shoved but not hurt by the copy", pushed > 2.5 and p.player.health == 100.0, snappedf(pushed, 0.1))
