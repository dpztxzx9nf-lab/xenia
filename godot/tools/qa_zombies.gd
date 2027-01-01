extends Node
## Every zombie kind in the live zone, played alone:
## godot --headless --path godot res://tools/qa_zombies.tscn -- --no-signin
## Add --part=1/4 up to --part=4/4 to run four quarters of it at once.

const Zombie := preload("res://scripts/zombie.gd")

const Human := preload("res://scripts/zombie_human.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
# How tall each body stands, to the centimeter.
const HEIGHTS := {
	Human.Look.SHAMBLER: 1.76, Human.Look.RUNNER: 1.77, Human.Look.BRUTE: 1.90, Human.Look.BOSS: 1.94,
	Human.Look.WOMAN: 1.68, Human.Look.OFFICE: 1.80, Human.Look.JOGGER: 1.70,
	Human.Look.PENSIONER: 1.70, Human.Look.MECHANIC: 1.81, Human.Look.STUDENT: 1.72, Human.Look.HUNTER: 1.85,
	Human.Look.MOTHER: 1.68, Human.Look.CLERK: 1.69, Human.Look.CAMPER: 1.68, Human.Look.DRIFTER: 1.85,
}

const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D
var fails := 0
var _next := 9300
var _strip := Vector3.ZERO  # The runway: flat, open and away from every pack.


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


## Which share of the steps to run, counted from 0, and out of how many.
func _part() -> Vector2i:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--part="):
			var said := word.trim_prefix("--part=").split_floats("/")
			if said.size() == 2 and said[1] >= 1.0 and said[0] >= 1.0 and said[0] <= said[1]:
				return Vector2i(int(said[0]) - 1, int(said[1]))
			ok("--part reads like 1/4", false, word)
	return Vector2i(0, 1)


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func spawn(kind: int, gap: float, mirror := false, look := -1) -> CharacterBody3D:
	for id in p._zombies.keys():
		p._retire(p._zombies[id])
		p._zombies.erase(id)
	p.player.global_position = p.zone.to_global(_strip)
	p.player.velocity = Vector3.ZERO
	p.player.health = 100.0
	_next += 1
	# Walk on to a number that brings the wanted body.
	while look >= 0 and Zombie.look_for(kind, _next) != look:
		_next += 1
	var at: Vector3 = p.zone.to_global(_strip + Vector3(gap, 0, 0))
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
	_strip = Places.stand([&"airfield", -80.0, -170.0]) + Vector3.UP * 0.1
	p.player.global_position = p._open_ground(_strip)
	await ticks(4)
	var steps: Array[Callable] = [_check_models, _check_crowd, _check_shared_look]
	for kind: int in Zombie.LOOKS:
		for look: int in Zombie.LOOKS[kind]:
			steps.append(_check_body.bind(kind, look))
	steps.append_array([_check_flinches, _check_shoves, _check_deaths, _check_corpses,
			_check_attack.bind("shambler", Zombie.Kind.WALKER), _check_attack.bind("runner", Zombie.Kind.RUNNER),
			_check_attack.bind("brute", Zombie.Kind.BRUTE), _check_dodge, _check_replica, _check_mix, _check_armor,
			_check_leg_shots, _check_ankles, _check_sleeper, _check_howler, _check_flanker, _check_fresh, _check_variant_sync] as Array[Callable])
	var part := _part()
	for i in steps.size():
		# Every step starts from the same place, whichever of the others ran before it. Three of
		# them measure closely, and were set up on these people.
		_next = {_check_armor: 9360, _check_leg_shots: 9395, _check_deaths: 10800}.get(steps[i], 9300 + i * 100)
		if i % part.y == part.x:
			p.player.global_position = p._open_ground(_strip)
			await ticks(4)
			await steps[i].call()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Every model loads with its maps and stands at a real person's height, unscaled.
func _check_models() -> void:
	ok("there are fifteen people", Human.Look.size() == 15 and Human.BODIES.size() == 15 and Human.MAPS.size() == 15 and HEIGHTS.size() == 15)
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
		ok(Zombie.Kind.keys()[kind] + " crowd mixes every body in its pool", seen.size() >= Zombie.LOOKS[kind].size() - 2, seen.size())
		ok(Zombie.Kind.keys()[kind] + " crowd of twelve has no two alike", people.size() == 12, people.size())
	var apart := true
	for number in 240:
		for kind: int in 2:
			for next: int in 2:
				apart = apart and Zombie.look_for(kind, number) != Zombie.look_for(next, number + 1)
	ok("two in a row are never the same person", apart)
	var steady := true
	var muted := true
	var strongest := 0.0
	var green := false
	for number in 3000:
		var tints: Dictionary = Human.tints_for(number)
		steady = steady and tints == Human.tints_for(number)
		for part: String in tints:
			if tints[part] is Vector3:
				var tint: Vector3 = tints[part]
				var top := maxf(tint.x, maxf(tint.y, tint.z))
				strongest = maxf(strongest, 1.0 - minf(tint.x, minf(tint.y, tint.z)) / top)
				muted = muted and top < 1.5
				green = green or part == "skin_tint" and tint.y > maxf(tint.x, tint.z)
	ok("the same number always gives the same tints", steady)
	ok("nobody's skin is tinted green", not green)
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
		await _lies_still(z)
		var low := INF
		var lowest := ""
		var high := -INF
		var skeleton: Skeleton3D = body._dst
		for bone in ["Head", "spine_03", "pelvis", "calf_l", "calf_r", "foot_l", "foot_r", "hand_l", "hand_r"]:
			var spot: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
			var y := spot.y - ground_under(z, spot)
			lowest = bone if y < low else lowest
			low = minf(low, y)
			high = maxf(high, y)
		ok(title + " lies on the ground", low > -0.03 and high < 0.62, "%.2f to %.2f, lowest is %s" % [low, high, lowest])
		p._zombies.erase(z.arena_id)


## How far a bone turned from where it was, in degrees.
func _turned(z: CharacterBody3D, bone: String, from: Quaternion) -> float:
	var skeleton: Skeleton3D = z.humanoid._dst
	return rad_to_deg(from.angle_to(skeleton.get_bone_global_pose(skeleton.find_bone(bone)).basis.get_rotation_quaternion()))


## A head snaps, a leg buckles, and all of it is over in a moment.
func _check_flinches() -> void:
	for row: Array in [["head", Zombie.Zone.HEAD, "Head", 18.0], ["leg", Zombie.Zone.LEGS, "calf_l", 12.0]]:
		var z := spawn(Zombie.Kind.WALKER, 14.0, true)
		await ticks(20)
		var skeleton: Skeleton3D = z.humanoid._dst
		var rest := skeleton.get_bone_global_pose(skeleton.find_bone(row[2])).basis.get_rotation_quaternion()
		z.hit_by = "m4"
		z.hit_from = z.global_position - z.global_basis.z * 5.0
		z.hit_at = z.aim_center() - z.global_basis.x * 0.12
		z.show_hit(row[1])
		var most := 0.0
		for i in 12:
			await get_tree().process_frame
			await get_tree().physics_frame
			most = maxf(most, _turned(z, row[2], rest))
		await ticks(45)
		var left := _turned(z, row[2], rest)
		ok("a shot to the %s shows there at once, and passes" % row[0], most > float(row[3]) and left < most * 0.5, "%.0f degrees, then %.0f" % [most, left])
		ok("where it met the skin is used once", z.hit_at == Vector3.ZERO)


## Shells and heavy rifles drive a zombie back a step, never across the field.
func _check_shoves() -> void:
	for row: Array in [["m4", 1, 0.05, 0.6], ["mossberg", 8, 0.35, 1.4], ["cal50", 1, 0.25, 1.4]]:
		var z := spawn(Zombie.Kind.WALKER, 9.0)
		z.health = 500.0
		z.full_health = 500.0
		z.chase_speed = 0.01
		z.wits.told(p.player)  # As with any shot of the game's own.
		await ticks(20)
		var from := z.global_position
		var away: Vector3 = (from - p.player.global_position).slide(Vector3.UP).normalized()
		z.hit_by = row[0]
		z.hit_from = p.player.global_position
		for i in int(row[1]):
			z.take_hit(0.1, Zombie.Zone.BODY)
		var faced := 1.0
		for i in 30:
			await get_tree().physics_frame
			faced = minf(faced, -(-z.global_basis.z).dot(away))
		var back := (z.global_position - from).dot(away)
		ok("%s shoves it a step back, still facing its prey" % row[0], back > float(row[2]) and back < float(row[3]) and faced > 0.7, "%.2f m, faced %.2f" % [back, faced])
		ok("%s does not hold it for long" % row[0], z._stunned <= 0.0)
	# One that has its back to whoever shoots it.
	var struck := spawn(Zombie.Kind.WALKER, 9.0)
	var out: Vector3 = (struck.global_position - p.player.global_position).slide(Vector3.UP).normalized()
	struck.rotation.y = atan2(-out.x, -out.z)
	p._land_hit(Net.local_id, struck.arena_id, 1.0, Zombie.Zone.BODY)
	await ticks(120)
	ok("a shot from behind turns it on the shooter", struck._chasing and (-struck.global_basis.z).dot(out) < -0.7, [struck._chasing, (-struck.global_basis.z).dot(out)])


## The body takes as long as it takes to come to rest.
func _lies_still(z: CharacterBody3D) -> void:
	for i in 230:
		await ticks(1)
		if not z.humanoid._ragdoll.is_simulating():
			return


## Which way each kill goes down, that it lies flat, and that nothing meets it any more.
func _check_deaths() -> void:
	var gone := {}
	for row: Array in [["head, m4", Zombie.Zone.HEAD, "m4", true], ["body, mossberg", Zombie.Zone.BODY, "mossberg", true],
			["body, cal50", Zombie.Zone.BODY, "cal50", true], ["legs, m4", Zombie.Zone.LEGS, "m4", false], ["body, glock", Zombie.Zone.BODY, "glock", true]]:
		var z := spawn(Zombie.Kind.WALKER, 14.0, true, Human.Look.OFFICE)
		await ticks(12)
		var from := z.global_position
		var ahead := -z.global_basis.z
		z.hit_by = row[2]
		z.hit_from = from + ahead * 6.0
		z._die(row[1], false)
		p._zombies.erase(z.arena_id)
		await _lies_still(z)
		var body := bone_of(z, "Head") - bone_of(z, "pelvis")
		var lean := body.dot(ahead)
		# With a leg shot from under it, it goes down over that side, on its face or in a heap.
		ok("%s falls %s" % [row[0], "back" if row[3] else "over"], lean < -0.3 if row[3] else height_of(z, "pelvis") < 0.34, snappedf(lean, 0.01))
		ok("%s lies flat" % row[0], height_of(z, "Head") < 0.50 and height_of(z, "pelvis") < 0.34 and height_of(z, "Head") > -0.03, "head %.2f, hips %.2f" % [height_of(z, "Head"), height_of(z, "pelvis")])
		gone[row[2]] = maxf(float(gone.get(row[2], 0.0)), -(z.global_position - from).dot(ahead))
		var chest := bone_of(z, "spine_03")
		var ray := PhysicsRayQueryParameters3D.create(chest + Vector3(0, 0.6, 1.2), chest - Vector3(0, 0.1, 0.0), 0xFFFFFFFF)
		var met: Dictionary = z.get_world_3d().direct_space_state.intersect_ray(ray)
		ok("%s blocks nothing" % row[0], z.collision_layer == 0 and z._hull.disabled and met.get("collider") != z and not z in p.player.combat_targets())
		z.queue_free()  # Or the next one lies on top of it.
		await ticks(1)
	ok("a shell throws further than a pistol", gone["mossberg"] > gone["glock"] + 0.3, "%.2f m and %.2f m" % [gone["mossberg"], gone["glock"]])


## The dead stop costing anything, and never pile up.
func _check_corpses() -> void:
	var still := spawn(Zombie.Kind.WALKER, 14.0, true)
	still._die(Zombie.Zone.BODY, false)
	p._zombies.erase(still.arena_id)
	await ticks(170)
	ok("a body at rest stops working", not still.humanoid.is_processing())
	# On a slope it lies along the ground, neither in it nor over it.
	var ramp := StaticBody3D.new()
	var board := CollisionShape3D.new()
	board.shape = BoxShape3D.new()
	(board.shape as BoxShape3D).size = Vector3(14, 1, 14)
	ramp.add_child(board)
	p.add_child(ramp)
	ramp.global_transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(20.0)), p.zone.to_global(_strip + Vector3(14, 6, 0)))
	var face: Vector3 = ramp.global_basis.y
	var top: Vector3 = ramp.global_position + face * 0.5
	await ticks(2)
	for gun: String in ["glock", "mossberg"]:
		var z := spawn(Zombie.Kind.WALKER, 14.0, true)
		z.global_position = Vector3(top.x, top.y, top.z)
		z.target_position = z.global_position
		await ticks(6)
		z.hit_by = gun
		z.hit_from = z.global_position + Vector3(6, 0, 0)
		z._die(Zombie.Zone.BODY, false)
		p._zombies.erase(z.arena_id)
		await ticks(110)
		var low := INF
		var high := -INF
		for bone: String in ["Head", "spine_03", "pelvis", "foot_l", "foot_r"]:
			var over := (bone_of(z, bone) - top).dot(face)
			low = minf(low, over)
			high = maxf(high, over)
		ok("one shot with a %s lies along a slope" % gun, low > -0.06 and high < 0.5, "%.2f to %.2f" % [low, high])
	ramp.free()
	var pile: Array[Node3D] = []
	for i in Zombie.MAX_CORPSES + 4:
		var z := spawn(Zombie.Kind.WALKER, 8.0 + i * 0.5, true)
		z._die(Zombie.Zone.BODY, false)
		p._zombies.erase(z.arena_id)
		pile.append(z)
	ok("only so many lie about", Zombie._corpses.size() <= Zombie.MAX_CORPSES and pile[0]._die_t <= Zombie.SINK_TIME and pile[-1]._die_t > Zombie.SINK_TIME)
	await ticks(int((Zombie.CORPSE_TIME + 0.25) * 60.0))
	ok("and in the end they are gone", Zombie._corpses.is_empty() and not is_instance_valid(pile[-1]))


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
	p.player.global_position = p.zone.to_global(_strip + Vector3(-6, 0, 0))
	await ticks(62)
	# Cold and thirst take a little all the time. A slam takes far more.
	ok("a slam can be dodged", swung[0] and p.player.health > 95.0, p.player.health)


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
	ok("a guest is shoved but not hurt by the copy", pushed > 2.5 and p.player.health > 95.0, [snappedf(pushed, 0.1), p.player.health])


# The variants

func clear() -> void:
	for id in p._zombies.keys():
		p._retire(p._zombies[id])
		p._zombies.erase(id)


## One more zombie of a variant, `gap` meters down the street from the player.
func add(variant: int, gap: float, mirror := false, outfit := -1, aside := 0.0, huddled := false) -> CharacterBody3D:
	_next += 1
	while variant == Variants.LURKER and Variants.huddles(_next) != huddled:
		_next += 1
	while outfit >= 0 and Gear.outfit_for(_next) != outfit:
		_next += 1
	var kind := Zombie.Kind.RUNNER if variant == Variants.FRESH else Zombie.Kind.WALKER
	var at: Vector3 = p.zone.to_global(_strip + Vector3(gap, 0, aside))
	var z: CharacterBody3D = p._make_zombie(_next, at, mirror, kind, variant == Variants.CRAWLER, 0, Variants.first_state(variant), PI * 0.5)
	z.target_yaw = PI * 0.5  # Towards the player.
	return z


func reset_player() -> void:
	clear()
	p.player.global_position = p.zone.to_global(_strip)
	p.player.velocity = Vector3.ZERO
	p.player.health = 100.0
	p.survival.bleeding = false  # Or a hit in one check goes on costing health in the next.
	p.player.set_meta("crouching", false)
	p.player.dying = false
	look_at_street(true)


## Turn the view down the street, where the zombies are put, or the other way.
func look_at_street(towards: bool) -> void:
	p.player.camera_rig.yaw = -PI * 0.5 if towards else PI * 0.5
	p.player.look_yaw = p.player.camera_rig.yaw


func bone_of(z: CharacterBody3D, bone: String) -> Vector3:
	var skeleton: Skeleton3D = z.humanoid._dst
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


func height_of(z: CharacterBody3D, bone: String) -> float:
	var spot := bone_of(z, bone)
	return spot.y - (ground_under(z, spot) if z.dead else z.global_position.y)


# Open land is not level: a body lying across it has its head higher or lower than its feet were.
func ground_under(z: CharacterBody3D, spot: Vector3) -> float:
	var down := PhysicsRayQueryParameters3D.create(Vector3(spot.x, z.global_position.y + 1.0, spot.z), Vector3(spot.x, z.global_position.y - 2.0, spot.z), 1)
	return z.get_world_3d().direct_space_state.intersect_ray(down).get("position", z.global_position).y


## What a shot straight at this place from the front, or another side, touches first.
func zone_at(z: CharacterBody3D, at: Vector3, side := Vector3.ZERO) -> int:
	var from := at + (side if side != Vector3.ZERO else -z.global_basis.z) * 4.0
	var dir := (at - from).normalized()
	if z.humanoid.intersect_skin(from, at + dir).is_empty():
		return -1
	return z.zone_on_ray(from, dir, 0.3)


func _check_mix() -> void:
	seed(11)
	var walkers := {}
	var fresh := 0
	for i in 20000:
		var got := Variants.pick(Zombie.Kind.WALKER)
		walkers[got] = int(walkers.get(got, 0)) + 1
		fresh += int(Variants.pick(Zombie.Kind.RUNNER) == Variants.FRESH)
	var right := absf(fresh / 20000.0 - Variants.FRESH_SHARE) < 0.02 and Variants.pick(Zombie.Kind.BRUTE) == Variants.PLAIN
	for variant: int in Variants.WALKERS:
		right = right and absf(walkers.get(variant, 0) / 200.0 - Variants.WALKERS[variant]) < 1.0
	ok("spawns bring every variant in its share", right and walkers[Variants.PLAIN] > 10000, walkers)
	var fits := true
	for number in 400:
		fits = fits and Human.Look.keys()[Zombie.look_for(0, number, Variants.ARMORED)].to_lower() in Gear.LOOKS[Gear.outfit_for(number)]
	ok("gear only goes on the people it was cut for", fits)
	var beds := 0
	var backed := 0
	var spread := {}
	for pack in p._packs:
		p.player.global_position = p._open_ground(pack["at"] + Vector3.UP * 0.3)
		await ticks(1)
		var bed: Dictionary = Variants.find_bed(p.zone, pack["at"], pack["spread"])
		if bed.is_empty():
			continue
		beds += 1
		spread[Vector3i(bed["at"])] = true
		var ground: float = p.zone.height_at(p.zone.to_local(bed["at"]).x, p.zone.to_local(bed["at"]).z)
		backed += int(absf(p.zone.to_local(bed["at"]).y - ground) < 0.45)
	ok("most places have somewhere for a sleeper to lie", beds >= p._packs.size() * 0.8 and backed == beds, "%d of %d" % [beds, p._packs.size()])


func spark_count() -> int:
	return Zombie.FX.Pool.of(p).thrown[Zombie.FX.Kind.SPARK]


## Gear stops most of a shot, comes apart and falls off. What it leaves bare does not count.
func _check_armor() -> void:
	for outfit: int in Gear.LOOKS:
		var title := String(Gear.TITLES[outfit])
		reset_player()
		var z := add(Variants.ARMORED, 14.0, true, outfit)
		await ticks(20)
		var tall: float = z.humanoid._skin_mesh.mesh.get_aabb().size.y
		ok(title + " wearer is of normal size", tall > 1.65 and tall < 1.94, "%.2f m" % tall)
		var chest: Vector3 = z.humanoid.chest_position()
		var head: Vector3 = z.humanoid.head_position()
		# Aimed all over the front of the head, from the chin to the crown.
		var open_face := 0
		for across in range(-2, 3):
			for up in range(-5, 5):
				open_face += int(zone_at(z, head + z.global_basis.x * across * 0.02 + Vector3.UP * up * 0.022) == Zombie.Zone.HEAD)
		# A leg that stands wide is missed by a line this thin, so either will do.
		var shins: Array[int] = []
		for joint: String in ["calf_l", "calf_r"]:
			var shin := bone_of(z, joint)
			shin.y = z.global_position.y + 0.24
			shins.append(zone_at(z, shin))
		ok(title + " vest covers the chest and back", zone_at(z, chest) == Zombie.Zone.VEST and zone_at(z, chest, z.global_basis.z) == Zombie.Zone.VEST)
		var guarded := 0
		for joint: String in ["upperarm_l", "upperarm_r"]:
			var shoulder: Vector3 = bone_of(z, joint)
			var out: Vector3 = (shoulder - bone_of(z, "spine_03")).slide(Vector3.UP).normalized()
			guarded += int(zone_at(z, shoulder + out * 0.03, out) == Zombie.Zone.VEST)
		ok(title + " shoulders are covered", guarded == 2, guarded)
		var sparks := spark_count()
		z.show_hit(Zombie.Zone.VEST)
		ok(title + " vest throws sparks", spark_count() > sparks)
		ok(title + " face and shins are bare", open_face >= 15 and Zombie.Zone.LEGS in shins and not Zombie.Zone.VEST in shins, "%d%% of the head from the front" % (open_face * 2))
		var helmet: bool = Gear.HOLDS[outfit][Gear.Part.HELMET] > 0.0
		var crown: Vector3 = head + Vector3.UP * 0.04
		ok(title + (" helmet covers the skull" if helmet else " head is bare all round"), zone_at(z, crown, z.global_basis.z) == (Zombie.Zone.HELMET if helmet else Zombie.Zone.HEAD), zone_at(z, crown, z.global_basis.z))
		reset_player()
		z = add(Variants.ARMORED, 14.0, false, outfit)
		z.player = null
		await ticks(4)
		var parts := [Gear.Part.VEST, Gear.Part.HELMET] if helmet else [Gear.Part.VEST]
		for part: int in parts:
			var hit := Zombie.Zone.VEST + part
			var name_of: String = title + (" vest" if part == Gear.Part.VEST else " helmet")
			z.health = 50.0
			z.take_hit(1.0, hit)
			ok(name_of + (" stops most of a rifle round" if part == Gear.Part.VEST else " lets a shot at the head through"), is_equal_approx(50.0 - z.health, Gear.THROUGH[outfit][part]), "%.2f of 1.00" % (50.0 - z.health))
			var shots := 1
			var cracked := 0
			while z.armor_stage[part] < Gear.Stage.GONE and shots < 40:
				shots += 1
				z.take_hit(1.0, hit)
				if cracked == 0 and z.armor_stage[part] == Gear.Stage.CRACKED:
					cracked = shots
			ok(name_of + " cracks, then comes off", cracked > 1 and shots > cracked and shots == ceili(Gear.HOLDS[outfit][part]) and not z.humanoid.gear.worn[part].visible, "cracked after %d, off after %d" % [cracked, shots])
			var before: float = z.health
			z.take_hit(1.0, hit)
			ok(name_of + " protects nothing once it is off", is_equal_approx(before - z.health, 1.0))
		await ticks(60)  # Long enough to straighten up again.
		var belly: Vector3 = bone_of(z, "pelvis") + Vector3.UP * 0.10
		ok(title + " body is bare in the end", zone_at(z, belly) == Zombie.Zone.BODY, zone_at(z, belly))
		z = add(Variants.ARMORED, 18.0, false, outfit)
		var dead: bool = z.take_hit(1.05 * 2.0, Zombie.Zone.HEAD) or z.take_hit(1.05 * 2.0, Zombie.Zone.HEAD)
		ok(title + " wearer dies to two rifle shots in the face", dead)
		p._zombies.erase(z.arena_id)
		z = add(Variants.ARMORED, 22.0, false, outfit)
		var struck: Dictionary = p.Highway.roadkill(20.0, z.kind)
		ok(title + " wearer is still roadkill", z.take_hit(float(struck["damage"]), Zombie.Zone.BLAST if struck["heavy"] else Zombie.Zone.BODY))
		p._zombies.erase(z.arena_id)


## Legs give out before life does, and what is left crawls on.
func _check_leg_shots() -> void:
	for kind: int in [Zombie.Kind.WALKER, Zombie.Kind.RUNNER]:
		var title: String = Zombie.Kind.keys()[kind]
		reset_player()
		var z := spawn(kind, 9.0)
		await ticks(10)
		ok(title + " stands before it is hit", height_of(z, "Head") > 1.2)
		var shots := 0
		while not z.crawling and shots < 10:
			shots += 1
			z.take_hit(0.95, Zombie.Zone.LEGS)
		ok(title + " is brought down by leg shots", z.crawling and not z.dead, "%d rifle rounds" % shots)
		var hull: CapsuleShape3D = z._hull.shape
		ok(title + " can be passed over once down", hull.height < 0.7)
		var fell := z.global_position
		await ticks(48)
		ok(title + " lies flat within a second", height_of(z, "Head") < 0.62 and height_of(z, "pelvis") < 0.3, "head %.2f, hips %.2f" % [height_of(z, "Head"), height_of(z, "pelvis")])
		fell = z.global_position  # Thrown there by what took its legs.
		await ticks(120)
		ok(title + " drags itself on", z.global_position.distance_to(fell) > 0.7 and z.global_position.distance_to(p.player.global_position) < fell.distance_to(p.player.global_position), "%.1f m" % z.global_position.distance_to(fell))
		z = spawn(kind, 9.0)
		await ticks(4)
		ok(title + " survives even a heavy leg shot, as a crawler", not z.take_hit(4.6, Zombie.Zone.LEGS) and z.crawling and z.health > 0.0, "%.2f health" % z.health)
		ok(title + " crawler dies to the next one", z.take_hit(1.05, Zombie.Zone.BODY) or z.take_hit(1.05, Zombie.Zone.BODY))
		p._zombies.erase(z.arena_id)
		await ticks(90)
		ok(title + " shot on its way down still ends up flat", height_of(z, "Head") < 0.62, snappedf(height_of(z, "Head"), 0.01))
	for variant: int in [Variants.ARMORED, Variants.HOWLER, Variants.FLANKER, Variants.FRESH]:
		reset_player()
		var other := add(variant, 9.0)
		for i in 4:
			if not other.crawling:
				other.take_hit(0.95, Zombie.Zone.LEGS)
		await ticks(60)
		ok(Variants.NAMES[variant] + " ends up crawling too", other.crawling and not other.dead and height_of(other, "pelvis") < 0.3)
	var brute := spawn(Zombie.Kind.BRUTE, 9.0)
	brute.take_hit(7.0, Zombie.Zone.LEGS)
	ok("a brute stays on its feet", not brute.crawling)


## A crawler springs at the ankles of someone who ignores it. A jump clears it.
func _check_ankles() -> void:
	reset_player()
	var z := add(Variants.CRAWLER, 5.0)
	z.player = p.player
	await ticks(2)
	await get_tree().process_frame  # On a busy machine two ticks can share a frame, and nothing is drawn yet.
	await get_tree().process_frame
	ok("a crawler starts out flat", height_of(z, "Head") < 0.62 and z.crawling, snappedf(height_of(z, "Head"), 0.01))
	var top := 0.0
	for i in 900:
		await get_tree().physics_frame
		top = maxf(top, z.velocity.length())
		if p.player.health < 100.0:
			break
	ok("a crawler reaches the ankles with a lunge", p.player.health < 100.0 and top > 3.0, "%.1f m/s" % top)
	reset_player()
	z = add(Variants.CRAWLER, 1.9)
	z.player = p.player
	var swung := [false]
	z.swung.connect(func() -> void: swung[0] = true)
	for i in 120:
		if swung[0]:
			break
		await get_tree().physics_frame
	for i in 26:
		p.player.global_position = p.zone.to_global(_strip + Vector3(0, 0.9, 0))
		p.player.velocity = Vector3.ZERO
		await get_tree().physics_frame
	ok("jumping clears the lunge", swung[0] and p.player.health == 100.0, p.player.health)


## Lies like a dead body, and only wakes for someone close or something loud.
func _check_sleeper() -> void:
	reset_player()
	var z := add(Variants.LURKER, 9.0)
	z.player = p.player
	await ticks(30)
	var before := z.global_position
	var pose: Vector3 = z.humanoid.head_position()
	await ticks(120)
	ok("a sleeper lies flat and quite still", z.asleep and height_of(z, "Head") < 0.4 and height_of(z, "pelvis") < 0.4 and z.global_position.distance_to(before) < 0.02 and z.humanoid.head_position().distance_to(pose) < 0.004, "head %.2f" % height_of(z, "Head"))
	ok("a sleeper is not counted as nearby", p._near_count() == 0)
	# Team bots share the group and know nothing of sleep.
	var bot := Node3D.new()
	add_child(bot)
	bot.global_position = p.player.global_position
	bot.add_to_group("zombies")
	p._corner_map._sync_zombies(p.player)
	var shown: Array = p._corner_map._zombies
	ok("a sleeper is not on the corner map, a bot still is", not shown.has(z) and shown.has(bot))
	bot.free()
	ok("a sleeper can be shot where it lies", zone_at(z, z.humanoid.head_position(), Vector3.UP) == Zombie.Zone.HEAD)
	p.player.set_meta("crouching", true)
	p.player.global_position = p.zone.to_global(_strip + Vector3(6.0, 0, 0))
	await ticks(40)
	ok("creeping past at 3 m does not wake it", z.asleep, "%.1f m" % z.global_position.distance_to(p.player.global_position))
	p.player.set_meta("crouching", false)
	await ticks(3)
	ok("walking past at 3 m does", not z.asleep)
	var tallest := 0.0
	var quickest := 0.0
	var began: float = z._ambush_left
	for i in 110:
		await get_tree().physics_frame
		tallest = maxf(tallest, height_of(z, "Head"))
		quickest = maxf(quickest, z.velocity.length())
	ok("it scrambles up and springs", tallest > 1.2 and z._chasing and began > 0.0 and quickest > 5.0, "head %.2f, %.1f m/s" % [tallest, quickest])
	await _check_huddled()
	await _check_lamp()
	reset_player()
	z = add(Variants.LURKER, 20.0)
	var far := add(Variants.LURKER, 40.0)
	await ticks(5)
	Variants.hear_shot(p._zombies.values(), p.player, true)
	ok("a suppressed shot at 20 m does not wake it", z.asleep and far.asleep)
	p.player.net_shot.emit(p.player.global_position, [])
	ok("a loud shot at 20 m does, and at 40 m does not", not z.asleep and far.asleep and z.is_called())
	await ticks(200)
	ok("it goes to where the shot came from", z.global_position.distance_to(p.player.global_position) < 18.5, "%.1f m" % z.global_position.distance_to(p.player.global_position))
	reset_player()
	z = add(Variants.LURKER, 12.0)
	await ticks(5)
	z.take_hit(0.4, Zombie.Zone.BODY)
	ok("a hit wakes it", not z.asleep and not z.dead)
	z = add(Variants.LURKER, 16.0)
	await ticks(5)
	z.take_hit(9.0, Zombie.Zone.HEAD)
	p._zombies.erase(z.arena_id)
	await ticks(60)
	ok("one that is killed in its sleep stays down", z.dead and height_of(z, "pelvis") < 0.4)


## Others crouch, and are up in half the time.
func _check_huddled() -> void:
	reset_player()
	var z := add(Variants.LURKER, 9.0, false, -1, 0.0, true)
	z.player = p.player
	await ticks(30)
	var pose: Vector3 = z.humanoid.head_position()
	await ticks(90)
	var tall := height_of(z, "Head")
	ok("a crouching sleeper keeps low and quite still", z.asleep and tall > 0.5 and tall < 1.1 and z.humanoid.head_position().distance_to(pose) < 0.004, "head %.2f" % tall)
	var hips := bone_of(z, "pelvis")
	var side: Vector3 = z.global_basis.x
	ok("it can be shot where it crouches", zone_at(z, z.humanoid.head_position()) == Zombie.Zone.HEAD and not z.humanoid.intersect_skin(hips + side * 3.0, hips - side * 3.0).is_empty())
	p.player.global_position = p.zone.to_global(_strip + Vector3(5.0, 0, 0))
	var waited := 0
	while p.player.health >= 100.0 and waited < 240:
		waited += 1
		await get_tree().physics_frame
	ok("someone who walks up to it is jumped, with time to react", waited > 40 and waited < 130, "%.2f s" % (waited / 60.0))
	reset_player()
	z = add(Variants.LURKER, 14.0, false, -1, 0.0, true)
	await ticks(5)
	z.take_hit(9.0, Zombie.Zone.HEAD)
	p._zombies.erase(z.arena_id)
	await ticks(90)
	ok("one killed as it crouches ends up flat", z.dead and height_of(z, "pelvis") < 0.4 and height_of(z, "spine_03") < 0.5, "%.2f" % height_of(z, "spine_03"))


## A weapon light held on a sleeper wakes it. One pointed elsewhere, or no light, does not.
func _check_lamp() -> void:
	reset_player()
	var z := add(Variants.LURKER, 10.0)
	z.player = p.player
	await ticks(60)
	ok("being looked at does not wake a sleeper", z.asleep)
	var lamp := SpotLight3D.new()
	lamp.name = "Flashlight"
	p.player.add_child(lamp)
	look_at_street(false)
	await ticks(60)
	ok("a light pointed elsewhere does not either", z.asleep)
	look_at_street(true)
	await ticks(60)
	ok("a light held on it does", not z.asleep and z._chasing)
	lamp.free()


## Stops, breathes in and screams. Everyone within earshot comes. A hit in time prevents it.
func _check_howler() -> void:
	reset_player()
	var worn := {}
	for i in 4:
		var one := add(Variants.HOWLER, 20.0, true)
		await ticks(4)
		worn["%d %d" % [one.humanoid.gear.outfit, one.humanoid.look]] = true
		var bare := zone_at(one, one.humanoid.chest_position()) == Zombie.Zone.BODY and zone_at(one, one.humanoid.head_position()) == Zombie.Zone.HEAD
		ok("a howler's %s clothes stop nothing" % Gear.TITLES[one.humanoid.gear.outfit], bare and one.humanoid.gear.has(Gear.Part.VEST))
	ok("howlers come as road crew and rangers, two people each", worn.size() == 4, worn.keys())
	reset_player()
	var z := add(Variants.HOWLER, 20.0)
	var near := add(Variants.PLAIN, 45.0)
	var sleeper := add(Variants.LURKER, 30.0, false, -1, 1.0)
	var far := add(Variants.PLAIN, 20.0 + Variants.HOWL_RANGE + 8.0)
	near.notice_range = 5.0
	far.notice_range = 5.0
	await ticks(1)
	var stood := 0
	var heard := -1
	for i in 240:
		p._pick_targets()
		await get_tree().physics_frame
		if z._howl_left > 0.0:
			stood += 1
			if heard < 0 and near.is_called():
				heard = stood
	ok("a howler stops to scream when it sees someone", stood > 90 and stood < 115, "%.2f s" % (stood / 60.0))
	ok("the scream comes after a breath", heard > 24 and heard < 40, "%.2f s" % (heard / 60.0))
	ok("everyone in earshot comes, and nobody beyond", near._chasing and near.called_to == p.player and not sleeper.asleep and not far.is_called() and not far._chasing)
	ok("it does not scream again at once", z._howl_left <= 0.0 and z._howl_wait > 5.0, "%.1f s to wait" % z._howl_wait)
	var other: Node3D = Node3D.new()
	var open: Array[Node3D] = [other, p.player]
	ok("those it called prefer the one it saw", Variants.prey(near, open, other) == p.player)
	other.free()
	reset_player()
	z = add(Variants.HOWLER, 20.0)
	near = add(Variants.PLAIN, 45.0)
	near.notice_range = 5.0
	for i in 60:
		p._pick_targets()
		await get_tree().physics_frame
		if z._howl_left > 0.0:
			break
	await ticks(8)
	z.take_hit(0.5, Zombie.Zone.BODY)
	await ticks(90)
	ok("a hit during the breath stops the scream", not near.is_called())


## Comes round the side and closes in from there, where a plain one walks straight up.
func _check_flanker() -> void:
	var widest := {}
	for variant: int in [Variants.PLAIN, Variants.FLANKER]:
		reset_player()
		var z := add(variant, 20.0)
		z.player = p.player
		var most := 0.0
		var arrived := false
		for i in 1500:
			await get_tree().physics_frame
			var out: Vector3 = (z.global_position - p.player.global_position) * Vector3(1, 0, 1)
			if out.length() > 2.5:
				most = maxf(most, absf(Vector3.RIGHT.signed_angle_to(out, Vector3.UP)))
			if p.player.health < 100.0:
				arrived = true
				break
		widest[variant] = most
		ok(Variants.NAMES[variant] + " reaches the player", arrived)
	ok("a flanker comes in from the side", widest[Variants.FLANKER] > deg_to_rad(42.0) and widest[Variants.PLAIN] < deg_to_rad(20.0), "%d degrees, a plain one %d" % [rad_to_deg(widest[Variants.FLANKER]), rad_to_deg(widest[Variants.PLAIN])])
	# Behind someone's back there is nothing to go round.
	reset_player()
	look_at_street(false)
	await ticks(2)
	var sly := add(Variants.FLANKER, 14.0)
	sly.player = p.player
	sly.wits.told(p.player)
	var strayed := 0.0
	for i in 90:
		await get_tree().physics_frame
		strayed = maxf(strayed, absf(sly.global_position.z - p.player.global_position.z))
	ok("a flanker nobody sees comes straight", strayed < 1.5 and sly._flank_side == 0.0, "%.1f m aside" % strayed)
	# On its way in at last, and looked straight in the eye: it goes round again, but not forever.
	reset_player()
	await ticks(2)
	sly = add(Variants.FLANKER, 13.0)
	sly.player = p.player
	sly.wits.told(p.player)
	sly._flank_side = 1.0
	sly._flank_done = true
	await ticks(3)
	var again: bool = not sly._flank_done and sly._flank_rounds == 1
	sly._flank_done = true
	sly._flank_rounds = Zombie.FLANK_ROUNDS
	await ticks(3)
	ok("a flanker that is stared at breaks off, a few times", again and sly._flank_done)


## Sprints in short bursts, and is left gasping when its leap misses.
func _check_fresh() -> void:
	reset_player()
	var z := add(Variants.FRESH, 22.0)
	z.player = p.player
	var fast := 0
	var slow := 0
	var bursts := 0
	var was := false
	var rests := 0
	var reeled := 0.0
	var before := 0.0
	for i in 600:
		await get_tree().physics_frame
		var bursting: bool = z._burst_left > 0.0
		bursts += int(bursting and not was)
		was = bursting
		if z._winded_left > 0.0:
			rests += int(before <= 0.0)
			if z._winded_left < 0.25:
				reeled = maxf(reeled, z.velocity.length())
		before = z._winded_left
		fast += int(z.velocity.length() > 6.3)
		slow += int(z.velocity.length() > 2.5 and z.velocity.length() < 4.6)
		if p.player.health < 100.0:
			break
	ok("a freshly turned one comes in short sprints", bursts >= 1 and fast > 30 and slow > 20, "%d bursts, %.1f s fast, %.1f s slower" % [bursts, fast / 60.0, slow / 60.0])
	ok("every sprint ends in a short stagger", rests >= 1 and rests >= bursts - 1 and reeled < 1.2, "%d rests, %.1f m/s" % [rests, reeled])
	ok("a leap that lands does not wind it", p.player.health < 100.0 and z._winded_left <= 0.0)
	reset_player()
	z = add(Variants.FRESH, 3.2)
	z.player = p.player
	var swung := [false]
	z.swung.connect(func() -> void: swung[0] = true)
	for i in 120:
		if swung[0]:
			break
		await get_tree().physics_frame
	p.player.global_position = p.zone.to_global(_strip + Vector3(0, 0, 6.0))
	await ticks(34)
	var spent: bool = z._winded_left > 0.0 and z.humanoid.winded
	await ticks(20)
	var stopped := z.global_position
	await ticks(30)
	ok("a leap that misses leaves it winded", swung[0] and spent and p.player.health == 100.0 and z.global_position.distance_to(stopped) < 0.15, "moved %.2f m" % z.global_position.distance_to(stopped))
	var again := 0.0
	for i in 60:
		await get_tree().physics_frame
		again = maxf(again, z.velocity.length() if z._winded_left <= 0.0 else 0.0)
	ok("it gets its breath back", z._winded_left <= 0.0 and again > 1.5, "%.1f m/s" % again)


## One number in the message that was always sent carries all of it to the other players.
func _check_variant_sync() -> void:
	reset_player()
	var z := add(Variants.PLAIN, 12.0)
	ok("a plain zombie sends what it always did", z.pack_state() == 0)
	z.set_crawling()
	ok("and so does a plain one that crawls", z.pack_state() == 1)
	for variant: int in [Variants.ARMORED, Variants.CRAWLER, Variants.LURKER, Variants.HOWLER, Variants.FLANKER, Variants.FRESH]:
		reset_player()
		var host := add(variant, 14.0)
		host.player = null
		host._howl_wait = 99.0  # Only when it is told to.
		await ticks(3)
		var same := true
		var steps := []
		var copy: CharacterBody3D = null
		var changes: Array[Callable] = [func() -> void: pass]
		match variant:
			Variants.ARMORED:
				changes += [func() -> void: host.take_hit(3.2, Zombie.Zone.VEST), func() -> void: host.health = 3.0; host.take_hit(3.0, Zombie.Zone.VEST)] as Array[Callable]
			Variants.LURKER:
				changes += [func() -> void: host.wake()] as Array[Callable]
			Variants.HOWLER:
				changes += [func() -> void: host._start_howl()] as Array[Callable]
			Variants.FRESH:
				changes += [func() -> void: host._burst_left = 1.0, func() -> void: host._burst_left = 0.0; host._winded_left = 1.0] as Array[Callable]
		for change in changes:
			change.call()
			# The way it travels: as text, in a row of ten numbers.
			var flags := int(JSON.parse_string(JSON.stringify([host.pack_state()]))[0])
			if copy == null:
				# Its own number, but one that wears the same.
				var twin: int = host.arena_id + 5000
				while variant == Variants.ARMORED and Gear.outfit_for(twin) != host.humanoid.gear.outfit:
					twin += 1
				copy = p._make_zombie(twin, host.global_position + Vector3(0, 0, 4), true, host.kind, flags & 1 == 1, 0, flags, 0.0)
				if variant == Variants.ARMORED:
					copy.arena_id = host.arena_id
			copy.show_state(flags)
			same = same and copy.pack_state() == flags and copy.variant == variant and copy.asleep == host.asleep and copy.crawling == host.crawling
			steps.append(flags)
			await ticks(1)
		ok(Variants.NAMES[variant] + " looks the same to a guest at every step", same, steps)
	# A guest who joins late sees how things stand, without the noise of how they came to be.
	reset_player()
	var broken := Variants.first_state(Variants.ARMORED) | Gear.Stage.GONE << Variants.VEST_SHIFT
	var late: CharacterBody3D = p._make_zombie(9999, p.zone.to_global(_strip + Vector3(12, 0, 0)), true, 0, false, 0, broken, 0.0)
	ok("a late guest sees the vest already gone", not late.humanoid.gear.worn[Gear.Part.VEST].visible and late.pack_state() & (3 << Variants.VEST_SHIFT) == Gear.Stage.GONE << Variants.VEST_SHIFT)
	var sleeping: CharacterBody3D = p._make_zombie(9998, p.zone.to_global(_strip + Vector3(16, 0, 0)), true, 0, false, 0, Variants.first_state(Variants.LURKER), 0.0)
	await ticks(3)
	ok("and a sleeper already down", height_of(sleeping, "Head") < 0.4)
	# Whoever takes over the zombies carries on with them as they are.
	late.set_meta(&"knows", true)  # As the last host said of one that came for somebody.
	p._become_keeper()
	var kept: CharacterBody3D = p._zombies[9999]
	ok("a new host keeps variants, broken gear and sleep", kept.variant == Variants.ARMORED and kept.armor_stage[Gear.Part.VEST] == Gear.Stage.GONE and p._zombies[9998].asleep and not kept.replica)
	ok("and one that knew where people were still does, while others go by their senses", kept.wits == null and p._zombies[9998].wits != null)
	reset_player()
