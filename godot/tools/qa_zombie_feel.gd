extends Node3D
## How zombies look and take a hit: the six variants keep human sizes and wear everyday things, a
## shot moves the part it met along its own line, the dead fall that way, and eyes glint only by a
## light in the dark. Everything goes through the real zombie, on a bare floor.
## godot --headless --path godot res://tools/qa_zombie_feel.tscn

const Zombie := preload("res://scripts/zombie.gd")
const Human := preload("res://scripts/zombie_human.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
const Ragdoll := preload("res://scripts/zombie_ragdoll.gd")
const Eyes := preload("res://scripts/zombie_eyes.gd")
const Fire := preload("res://scripts/fire_glow.gd")
const Melee := preload("res://scripts/melee.gd")
const SIX: Array[int] = [Variants.ARMORED, Variants.CRAWLER, Variants.LURKER, Variants.HOWLER, Variants.FLANKER, Variants.FRESH]
const WAYS: Dictionary[String, Vector3] = {"front": Vector3.BACK, "behind": Vector3.FORWARD, "its right": Vector3.LEFT, "its left": Vector3.RIGHT}

const HURRY := 3

var passed := 0
var failed := 0
var _next := 600


func ok(what: String, good: bool, note: Variant = "") -> void:
	passed += int(good)
	failed += int(not good)
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	# Every step is one frame of 1/60 s in the game, played three times as fast.
	Engine.time_scale = HURRY
	Engine.physics_ticks_per_second = 60 * HURRY
	Engine.max_fps = 60 * HURRY
	seed(7)
	# Every kill in here is meant to be one. What it takes is in qa_zombie_balance.
	Zombie.FLESH_TAKES = 1.0
	Zombie.NOT_DONE = 0.0
	var ground := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	hull.shape = box
	ground.add_child(hull)
	ground.position.y = -0.5
	add_child(ground)
	WorldStimuli.reset()
	await ticks(2)
	await _check_bodies()
	await _check_reactions()
	await _check_wounds()
	await _check_ragdolls()
	await _check_eyes()
	WorldStimuli.reset()
	print("ZOMBIE FEEL: %d passed, %d failed, %d checks" % [passed, failed, passed + failed])
	get_tree().quit(1 if failed > 0 or passed == 0 else 0)


## One that stands where it is put and faces -Z. `still` ones are driven like a guest's copy.
func _add(variant := Variants.PLAIN, number := -1, still := true, kind := -1) -> CharacterBody3D:
	_next += 1
	var zombie := CharacterBody3D.new()
	zombie.set_script(Zombie)
	zombie.arena_id = number if number >= 0 else _next
	zombie.variant = variant
	zombie.kind = kind if kind >= 0 else (Zombie.Kind.RUNNER if variant == Variants.FRESH else Zombie.Kind.WALKER)
	zombie.crawling = variant == Variants.CRAWLER
	zombie.start_state = Variants.first_state(variant) & ~Variants.ASLEEP
	zombie.replica = still
	zombie.born_as = 0 if zombie.kind == Zombie.Kind.WALKER else -1  # The others are in qa_zombie_natures.
	add_child(zombie)
	return zombie


func _place(zombie: CharacterBody3D, bone: String) -> Transform3D:
	var skeleton: Skeleton3D = zombie.humanoid._dst
	var at := skeleton.find_bone(bone)
	return skeleton.global_transform * skeleton.get_bone_global_pose(at)


# Bodies and clothes

func _check_bodies() -> void:
	# The very first one of its kind: its clothes are still being cut, and it must not wait for them.
	var first := _add(Variants.HOWLER, 500)
	var late := first.humanoid._dst.get_node("Everyday") as MeshInstance3D
	ok("the first one comes in without waiting for its clothes", late.mesh == null)
	# One that is gone again before they are ready must not upset the others.
	var gone := _add(Variants.HOWLER, 500)
	gone.free()
	await _clothed(late)
	ok("and gets them a moment later", late.mesh != null)
	first.free()
	var stands := {}
	var meshes := {}
	var paints := {}
	for variant in SIX:
		var title: String = Variants.NAMES[variant]
		var heights: Array[float] = []
		var human := true
		var dressed := true
		var fits := true
		var plain := true
		var most := 0
		for number in range(500, 512):
			var zombie := _add(variant, number)
			var body: MeshInstance3D = zombie.humanoid._skin_mesh
			var size := body.mesh.get_aabb().size
			heights.append(size.y)
			human = human and size.y > 1.6 and size.y < 1.9 and body.global_basis.get_scale().is_equal_approx(Vector3.ONE)
			var tone: Vector3 = zombie.humanoid.tints["skin_tint"]
			plain = plain and tone.y <= maxf(tone.x, tone.z)
			var worn := zombie.humanoid._dst.get_node_or_null("Everyday") as MeshInstance3D
			await _clothed(worn)
			dressed = dressed and worn != null and worn.mesh != null and worn.skin == body.skin and worn.mesh.get_surface_count() == 1
			if worn and worn.mesh:
				# No wider than the body with its arms out, and never more than a hand's breadth off it.
				fits = fits and body.mesh.get_aabb().grow(0.20).encloses(worn.mesh.get_aabb()) and worn.mesh.get_aabb().size.y < size.y
				most = maxi(most, worn.mesh.surface_get_array_index_len(0) / 3)
				meshes["%d %d" % [variant, zombie.humanoid.look]] = worn.mesh
				paints[worn.material_override] = true
				plain = plain and _muted(worn.mesh)
			zombie.free()
		ok(title + " is the size of a person", human, "%.2f to %.2f m" % [heights.min(), heights.max()])
		ok(title + " wears everyday things on the shared skeleton", dressed)
		ok(title + "'s things fit its body", fits)
		ok(title + " has natural skin and muted clothes", plain)
		ok(title + "'s things are cheap to draw", most > 100 and most < 16000, "%d triangles at most" % most)
		var one := _add(variant, 501)
		await ticks(35)
		var hips := _place(one, "pelvis").origin
		var head := _place(one, "Head")
		stands[title] = [head.origin - hips, head.basis.y.normalized()]
		if variant == Variants.CRAWLER:
			ok("CRAWLER lies low", head.origin.y < 0.7, head.origin.y)
		else:
			ok(title + " stands within human reach", head.origin.y > 0.9 and head.origin.y < 1.75, "head %.2f m up" % head.origin.y)
		one.free()
	var closest := INF
	for a: String in stands:
		for b: String in stands:
			if a < b:
				closest = minf(closest, (stands[a][0] as Vector3).distance_to(stands[b][0]) + (stands[a][1] as Vector3).angle_to(stands[b][1]) * 0.3)
	ok("no two variants hold themselves alike", closest > 0.05, "%.3f apart at least" % closest)
	var limps := {}
	for variant in SIX:
		limps[Variants.BEARING[variant]["limp"]] = true
	ok("each has a stride of its own", limps.size() == SIX.size(), limps.keys())
	ok("one paint serves all of it, without a texture", paints.size() == 1 and (paints.keys()[0] as StandardMaterial3D).albedo_texture == null, paints.size())
	var shared := true
	for number in range(500, 512):
		var again := _add(Variants.LURKER, number)
		await _clothed(again.humanoid._dst.get_node("Everyday"))
		shared = shared and again.humanoid._dst.get_node("Everyday").mesh == meshes["%d %d" % [Variants.LURKER, again.humanoid.look]]
		again.free()
	ok("the same person in the same clothes is one mesh", shared, "%d meshes for all" % meshes.size())
	var tall := 0.0
	for number in range(500, 540):
		if Gear.carries_pack(number):
			var fled := _add(Variants.FRESH, number)
			tall = maxf(tall, fled.humanoid._dst.get_node("Daypack").get_child(0).mesh.get_aabb().size.y)
			fled.free()
	ok("a backpack is an ordinary one", tall > 0.35 and tall < 0.60, "%.2f m" % tall)
	var usual := _add()
	ok("plain zombies are left as they were", not usual.humanoid._dst.has_node("Everyday"))
	usual.free()


func _clothed(worn: MeshInstance3D) -> void:
	var waited := 0
	while worn and worn.mesh == null and waited < 600:
		waited += 1
		await get_tree().process_frame


## Nothing vivid: no color far from gray, and none that is greener than it is anything else.
func _muted(mesh: Mesh) -> bool:
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	for i in range(0, colors.size(), 7):
		var color := colors[i]
		if maxf(color.r, maxf(color.g, color.b)) - minf(color.r, minf(color.g, color.b)) > 0.22 or color.v > 0.5 or color.g > maxf(color.r, color.b) + 0.03:
			return false
	return true


# Hits that do not kill

## Hits one and returns how far each part leaned and moved along the shot, at its most, in the
## first tenth of a second and what was left of it at the end.
func _struck(zone: int, way: Vector3, gun := "ak", kind := Zombie.Kind.WALKER, side := 0.0) -> Dictionary:
	var zombie := _add(Variants.PLAIN, 612, true, kind)  # Always the same person.
	await ticks(30)
	# The idle sway stops, so that only the hit moves it.
	zombie.humanoid._anim.speed_scale = 0.0
	zombie.health = 60.0
	zombie.full_health = 60.0
	zombie.hit_by = gun
	zombie.hit_from = zombie.global_position - way * 7.0
	var tall := {Zombie.Zone.HEAD: 1.6, Zombie.Zone.LEGS: 0.5}
	zombie.hit_at = zombie.global_position + Vector3(side, tall.get(zone, 1.2), 0.0) - way * 0.12
	var before := {}
	for bone: String in ["Head", "spine_03", "pelvis", "foot_l", "foot_r"]:
		before[bone] = _place(zombie, bone)
	var health: float = zombie.health
	zombie.take_hit(1.0, zone)
	var got := {"early": 0.0, "head": 0.0, "chest": 0.0, "lag": -INF, "drop": 0.0, "foot_l": 0.0, "foot_r": 0.0, "left": 0.0, "took": health - zombie.health, "stun": zombie._stunned}
	for i in 60:
		await ticks(1)
		var head := (_place(zombie, "Head").basis.y.normalized() - (before["Head"] as Transform3D).basis.y.normalized()).dot(way)
		var chest := (_place(zombie, "spine_03").origin - (before["spine_03"] as Transform3D).origin).dot(way)
		var spine := (_place(zombie, "spine_03").basis.y.normalized() - (before["spine_03"] as Transform3D).basis.y.normalized()).dot(way)
		if i < 3:
			got["early"] = maxf(got["early"], head)
		if i < 12:
			got["head"] = maxf(got["head"], head)
			got["chest"] = maxf(got["chest"], chest)
			got["lag"] = maxf(got["lag"], spine - head)
		if i < 30:
			got["drop"] = maxf(got["drop"], (before["pelvis"] as Transform3D).origin.y - _place(zombie, "pelvis").origin.y)
			for foot: String in ["foot_l", "foot_r"]:
				got[foot] = maxf(got[foot], _place(zombie, foot).origin.distance_to((before[foot] as Transform3D).origin))
	# It stays folded over the wound for as long as it holds it.
	for i in 240:
		if zombie.humanoid.wounds.grip <= 0.0:
			break
		await ticks(1)
	got["left"] = absf((_place(zombie, "Head").basis.y.normalized() - (before["Head"] as Transform3D).basis.y.normalized()).dot(way)) \
			+ absf((_place(zombie, "spine_03").origin - (before["spine_03"] as Transform3D).origin).dot(way))
	zombie.free()
	return got


func _check_reactions() -> void:
	for from: String in WAYS:
		var way := WAYS[from]
		var head := await _struck(Zombie.Zone.HEAD, way)
		ok("a headshot from %s snaps the head along the shot" % from, head["head"] > 0.30, "%.2f" % head["head"])
		ok("within three frames", head["early"] > 0.15, "%.2f" % head["early"])
		ok("and the head comes back", head["left"] < 0.14, "%.3f" % head["left"])
		var body := await _struck(Zombie.Zone.BODY, way)
		ok("a body shot from %s drives the chest along it" % from, body["chest"] > 0.07, "%.3f m" % body["chest"])
		ok("while the head is left behind", body["lag"] > 0.05, "%.2f" % body["lag"])
		ok("less than a headshot does to the head", body["head"] < head["head"] * 0.8, "%.2f, %.2f" % [body["head"], head["head"]])
		ok("and it straightens up", body["left"] < 0.14, "%.3f" % body["left"])
	for side: float in [-0.12, 0.12]:
		var legs := await _struck(Zombie.Zone.LEGS, Vector3.BACK, "ak", Zombie.Kind.WALKER, side)
		# It faces -Z, so its left is at -X.
		var hurt := "foot_l" if side < 0.0 else "foot_r"
		var other := "foot_r" if side < 0.0 else "foot_l"
		ok("a shot to the %s leg takes that foot from under it" % ("left" if side < 0.0 else "right"), legs[hurt] > 0.08 and legs[hurt] > legs[other], "%.2f, the other %.2f m" % [legs[hurt], legs[other]])
		ok("and it dips", legs["drop"] > 0.02 and legs["drop"] < 0.4, "%.3f m" % legs["drop"])
	var man := await _struck(Zombie.Zone.HEAD, Vector3.BACK)
	var brute := await _struck(Zombie.Zone.HEAD, Vector3.BACK, "ak", Zombie.Kind.BRUTE)
	ok("a brute gives less", brute["head"] < man["head"] * 0.85, "%.2f, %.2f" % [brute["head"], man["head"]])
	ok("damage and stagger are what they were", is_equal_approx(man["took"], 1.0) and is_equal_approx(man["stun"], Zombie.REEL) and brute["stun"] == 0.0, [man["took"], man["stun"]])
	var low := _add(Variants.CRAWLER, 500)
	await ticks(20)
	var before := _place(low, "Head").basis.y.normalized()
	low.health = 50.0
	low.hit_from = low.global_position + Vector3.FORWARD * 6.0
	low.take_hit(1.0, Zombie.Zone.HEAD)
	var most := 0.0
	for i in 10:
		await ticks(1)
		most = maxf(most, before.angle_to(_place(low, "Head").basis.y.normalized()))
	ok("one on the ground jerks its head too", most > 0.2 and low.humanoid.head_position().y < 0.8, "%.2f" % most)
	low.free()


# The dead

## Kills one and follows it until it lies still.
# Shot where the drawn body is, at `bone` or part of the way to the `next` one.
func _wounded(bone: String, next: String, zone: int, shots := 1, kind := Zombie.Kind.WALKER, pace := 1.0) -> CharacterBody3D:
	var zombie := _add(Variants.PLAIN, 612, true, kind)
	zombie.target_speed = pace
	await ticks(20)
	for i in shots:
		var at := _place(zombie, bone).origin
		if next:
			at = at.lerp(_place(zombie, next).origin, 0.4)
		zombie.hit_by = "ak"
		zombie.hit_from = at + Vector3.FORWARD * 7.0
		zombie.hit_at = zombie.humanoid.intersect_skin(at + Vector3.FORWARD * 7.0, at + Vector3.BACK).get("position", at)
		zombie.show_hit(zone)
		await ticks(4)
	return zombie


# From the palm to the wound it is meant to cover.
func _off_wound(zombie: CharacterBody3D) -> float:
	var wounds: Human.Wounds = zombie.humanoid.wounds
	var wrist := _place(zombie, "hand_l" if wounds.hand > 0.0 else "hand_r")
	var skeleton: Skeleton3D = zombie.humanoid._dst
	var wound := skeleton.global_transform * (skeleton.get_bone_global_pose(wounds._bone) * wounds._spot)
	return (wrist.origin + wrist.basis.y.normalized() * Human.Wounds.PALM).distance_to(wound)


# How much of the front of it counts as which zone, in shots of a grid 3 cm apart.
func _zones(zombie: CharacterBody3D) -> Dictionary[int, int]:
	var count: Dictionary[int, int] = {}
	for x in range(-20, 21):
		for y in range(0, 62):
			var from := zombie.global_position + Vector3(x * 0.03, y * 0.03, -7.0)
			if not zombie.humanoid.intersect_skin(from, from + Vector3.BACK * 9.0).is_empty():
				var zone: int = zombie.zone_on_ray(from, Vector3.BACK, 0.3)
				count[zone] = count.get(zone, 0) + 1
	return count


func _check_wounds() -> void:
	var fresh := await _wounded("Head", "", Zombie.Zone.HEAD, 0)
	await ticks(20)
	var open := _zones(fresh)
	fresh.free()
	for row: Array in [["the belly", "spine_01", "", Zombie.Zone.BODY], ["the chest", "spine_03", "", Zombie.Zone.BODY], ["an arm", "upperarm_l", "lowerarm_l", Zombie.Zone.BODY],
			["a leg", "thigh_r", "calf_r", Zombie.Zone.LEGS], ["the head", "Head", "", Zombie.Zone.HEAD]]:
		var zombie := await _wounded(row[1], row[2], row[3], 2)
		var wounds: Human.Wounds = zombie.humanoid.wounds
		await ticks(30)
		var most := 0.0
		for i in 40:
			await ticks(1)
			most = maxf(most, _off_wound(zombie))
		ok("shot in %s, its hand goes there and stays" % row[0], wounds.grip == 1.0 and most < 0.11, "%.3f m off at most" % most)
		if row[1] == "upperarm_l":
			ok("with the hand of the other arm", wounds.side == -wounds.hand and wounds.part == Human.Wounds.Part.ARM)
		var now := _zones(zombie)
		var share := float(now.get(Zombie.Zone.HEAD, 0)) / maxf(open.get(Zombie.Zone.HEAD, 0), 1.0)
		ok("and its head is no harder to hit", share > 0.85, "%.0f%% of the unhurt one" % (share * 100.0))
		zombie.humanoid.attack()
		await ticks(6)
		ok("a blow of its own comes first", wounds.grip == 0.0)
		zombie.free()
	var worse := await _wounded("spine_01", "", Zombie.Zone.BODY, 5)
	var reel := Vector2(INF, -INF)
	for i in 80:
		await ticks(1)
		var aside := _place(worse, "pelvis").origin.x - worse.global_position.x
		reel = Vector2(minf(reel.x, aside), maxf(reel.y, aside))
	ok("a badly hurt one reels as it walks", reel.y - reel.x > 0.08, "%.2f m from side to side" % (reel.y - reel.x))
	await ticks(200)
	ok("and lets go of the wound in the end", worse.humanoid.wounds.grip == 0.0)
	worse.free()
	var brute := await _wounded("spine_01", "", Zombie.Zone.BODY, 3, Zombie.Kind.BRUTE)
	await ticks(10)
	ok("a brute pays it no heed", brute.humanoid.wounds.hurt == 0.0 and brute.humanoid.wounds.grip == 0.0)
	brute.free()


func _killed(zone: int, way: Vector3, gun: String, setup := Callable(), chance := 21) -> Dictionary:
	seed(chance)  # Two that are compared fall over the same knees.
	var zombie := _add(Variants.PLAIN, 612, false)
	await ticks(12)
	zombie.rotation = Vector3.ZERO
	zombie.velocity = Vector3.ZERO
	var start := zombie.global_position
	zombie.hit_by = gun
	zombie.hit_from = start - way * 7.0
	var tall := {Zombie.Zone.HEAD: 1.6, Zombie.Zone.LEGS: 0.5}
	zombie.hit_at = start + Vector3.UP * float(tall.get(zone, 1.2)) - way * 0.12
	if zone == Zombie.Zone.MELEE:
		zombie.hit_dir = way
	if setup.is_valid():
		setup.call(zombie)
	if zone == Zombie.Zone.LEGS:
		zombie._die(zone)  # As a guest is told of it.
	else:
		zombie.take_hit(3.2, zone)
	var rag: Node = zombie.humanoid._ragdoll
	var got := {"ragdoll": rag != null, "push": Vector3.ZERO, "down": -1.0, "rest": -1.0, "fastest": 0.0, "fell": 0.0, "aside": 0.0, "low": 9.0, "limb": 0.0, "hand": 0.0, "early": 0.0}
	if rag == null:
		zombie.free()
		return got
	for i in 230:
		await ticks(1)
		if not rag.is_simulating():
			got["rest"] = i / 60.0
			break
		got["fastest"] = maxf(got["fastest"], rag.fastest())
		if i == 1:
			var mass := 0.0
			for part: Ragdoll.Part in rag._bones.values():
				got["push"] += part.linear_velocity * part.mass
				mass += part.mass
			got["push"] /= mass
			got["early"] = (rag._bones["spine_02"] as Ragdoll.Part).linear_velocity.y
		if got["down"] < 0.0 and (rag._bones["spine_02"] as Ragdoll.Part).global_position.y < 0.40:
			got["down"] = i / 60.0
	await ticks(2)
	var chest := _place(zombie, "spine_03").origin
	got["fell"] = (chest - start).dot(way)
	got["aside"] = (chest - start).slide(Vector3.UP).slide(way).length()
	got["low"] = maxf(chest.y, _place(zombie, "Head").origin.y)
	for bone: String in ["calf_l", "calf_r", "foot_l", "foot_r"]:
		got["limb"] = maxf(got["limb"], _place(zombie, bone).origin.y)
	# On its side, the upper arm lies over the chest.
	for bone: String in ["hand_l", "hand_r"]:
		got["hand"] = maxf(got["hand"], _place(zombie, bone).origin.y)
	zombie.free()
	return got


func _check_ragdolls() -> void:
	var rows := [["a pistol", Zombie.Zone.BODY, "glock"], ["a rifle", Zombie.Zone.BODY, "ak"], ["a shotgun", Zombie.Zone.BODY, "mossberg"],
		["a headshot", Zombie.Zone.HEAD, "ak"], ["a leg shot", Zombie.Zone.LEGS, "ak"], ["a bat", Zombie.Zone.MELEE, "baseball_bat"]]
	var far := {}
	for row: Array in rows:
		var fell := 0.0
		for from: String in WAYS:
			var got := await _killed(row[1], WAYS[from], row[2])
			var push: Vector3 = got["push"]
			var title := "%s from %s" % [row[0], from]
			ok(title + " sends the body along the blow", got["ragdoll"] and push.slide(Vector3.UP).normalized().dot(WAYS[from]) > 0.85, "%.1f m/s" % push.dot(WAYS[from]))
			# A leg that gives way takes it down over that side. One that stood still crumples over
			# its own knees more than one that was walking.
			var there: bool = got["fell"] > -0.35 and got["fell"] + got["aside"] > 0.3 if row[1] == Zombie.Zone.LEGS else got["fell"] > 0.15 and got["aside"] < maxf(got["fell"], 0.75)
			ok(title + " leaves it lying that way", there and got["low"] < 0.55, "%.2f m, %.2f aside" % [got["fell"], got["aside"]])
			ok(title + " drops it with weight, and it comes to rest", got["down"] > 0.15 and got["down"] < 0.85 and got["rest"] > 0.4 and got["rest"] < 3.6, "down in %.2f s, still after %.2f s" % [got["down"], got["rest"]])
			ok(title + " flings no limb off", got["fastest"] < Ragdoll.MOST_SPEED, "%.1f m/s" % got["fastest"])
			ok(title + " leaves no limb in the air", got["limb"] < 0.62 and got["hand"] < 0.70, "legs %.2f, hands %.2f m up" % [got["limb"], got["hand"]])
			fell += float(got["fell"]) / WAYS.size()
		far[row[0]] = fell
	ok("a shotgun throws further than a pistol", far["a shotgun"] > far["a pistol"] * 1.2, far)
	var across := await _killed(Zombie.Zone.MELEE, Vector3.RIGHT, "baseball_bat", func(z: CharacterBody3D) -> void: z.hit_from = z.global_position + Vector3.BACK * 1.5)
	ok("a swing throws it the way of the swing, not away from whoever swung", (across["push"] as Vector3).slide(Vector3.UP).normalized().dot(Vector3.RIGHT) > 0.9, across["push"])
	var smashed := 0.0
	var swung := 0.0
	for chance: int in [21, 22, 23, 24, 25]:
		smashed += float((await _killed(Zombie.Zone.MELEE, Vector3.BACK, "baseball_bat", func(z: CharacterBody3D) -> void: z.struck_how = Melee.How.SMASH, chance))["early"]) / 5.0
		swung += float((await _killed(Zombie.Zone.MELEE, Vector3.BACK, "baseball_bat", Callable(), chance))["early"]) / 5.0
	ok("a blow from overhead beats it down", smashed < -1.0 and smashed < swung, [smashed, swung])
	# How the knees go is left to chance, so this is taken over a few.
	var above := 0.0
	var level := 0.0
	for chance: int in [21, 22, 23, 24, 25]:
		above += float((await _killed(Zombie.Zone.BODY, Vector3.BACK, "ak", func(z: CharacterBody3D) -> void: z.hit_from = z.global_position + Vector3(0, 8, -6), chance))["push"].y) / 5.0
		level += float((await _killed(Zombie.Zone.BODY, Vector3.BACK, "ak", Callable(), chance))["push"].y) / 5.0
	ok("a shot from a roof drives it down", above < level - 0.10, [above, level])
	var charging := await _killed(Zombie.Zone.BODY, Vector3.BACK, "ak", func(z: CharacterBody3D) -> void: z.velocity = Vector3.FORWARD * 6.0)
	ok("one that charges goes down over its own speed", (charging["push"] as Vector3).z < -0.5 and charging["fell"] < -0.3, [charging["push"], charging["fell"]])
	var stopped := await _killed(Zombie.Zone.BODY, Vector3.BACK, "mossberg", func(z: CharacterBody3D) -> void: z.velocity = Vector3.FORWARD * 6.0)
	ok("but a shotgun stops it and knocks it back", (stopped["push"] as Vector3).z > 0.5 and stopped["fell"] > 0.0, [stopped["push"], stopped["fell"]])
	await _check_loose()
	var highest := 0.0
	for number in range(500, 508):
		var sleeper := _add(Variants.LURKER, number, false)
		sleeper._fall_asleep()
		sleeper.humanoid.settle()
		await ticks(6)
		sleeper.hit_from = sleeper.global_position + Vector3.FORWARD * 7.0
		sleeper.take_hit(9.0, Zombie.Zone.HEAD)
		await ticks(100)
		highest = maxf(highest, _place(sleeper, "spine_03").origin.y)
		sleeper.free()
	ok("a lurker killed where it hides slumps to the ground", highest < 0.50, "chest %.2f m up at most" % highest)
	var crowd: Array[Node] = []
	for i in Ragdoll.MAX_ACTIVE + 6:
		var zombie := _add(Variants.PLAIN, -1, false)
		zombie.position = Vector3(i * 1.5 - 18.0, 0.0, 20.0)
		crowd.append(zombie)
	await ticks(3)
	# A horde that goes down over a second and a half, faster than anyone can shoot.
	var most := 0
	var upright := 0
	var falling: Array[Node] = []
	for i in 330:
		if i % 4 == 0 and i / 4 < crowd.size():
			var zombie: CharacterBody3D = crowd[i / 4]
			zombie.hit_from = zombie.global_position + Vector3.FORWARD * 5.0
			zombie.take_hit(9.0, Zombie.Zone.BODY)
			falling.append(zombie)
		await ticks(1)
		most = maxi(most, Ragdoll.active_count())
		for zombie: CharacterBody3D in falling.duplicate():
			if not zombie.humanoid._ragdoll.is_simulating():
				falling.erase(zombie)
				upright += int(_place(zombie, "spine_03").origin.y > 0.6)
	ok("only so many bodies are simulated at once", most <= Ragdoll.MAX_ACTIVE and most > 10, most)
	ok("and none for long", Ragdoll.active_count() == 0, Ragdoll.active_count())
	ok("nobody in a horde stops in the middle of its fall", upright == 0, upright)
	for zombie in crowd:
		if is_instance_valid(zombie):
			zombie.free()


# The dead do not keep the pose they died in: knees straighten, and arms that reached out drop.
func _check_loose() -> void:
	var kept := 0
	var straight := 0
	var apart := 0.0
	var lay: Array[Vector3] = []
	for number in range(640, 652):
		var zombie := _add(Variants.PLAIN, number, false)
		await ticks(14)
		zombie.rotation = Vector3.ZERO
		zombie.velocity = Vector3.ZERO
		var skeleton: Skeleton3D = zombie.humanoid._dst
		var joints: Array[int] = []
		for bone: String in ["upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r"]:
			joints.append(skeleton.find_bone(bone))
		var held := joints.map(func(bone: int) -> Quaternion: return skeleton.get_bone_pose_rotation(bone))
		zombie.hit_from = zombie.global_position + Vector3.FORWARD * 7.0
		zombie.hit_by = "ak"
		zombie.take_hit(3.2, Zombie.Zone.BODY)
		var tall := (_place(zombie, "calf_l").origin - _place(zombie, "thigh_l").origin).length()
		for i in 230:
			await ticks(1)
			for tag: String in ["l", "r"]:
				apart = maxf(apart, absf((_place(zombie, "calf_" + tag).origin - _place(zombie, "thigh_" + tag).origin).length() - tall))
			if not zombie.humanoid._ragdoll.is_simulating():
				break
		var turned := 0.0
		for i in joints.size():
			turned += (held[i] as Quaternion).angle_to(skeleton.get_bone_pose_rotation(joints[i])) / joints.size()
		kept += int(turned < 0.35)
		for tag: String in ["l", "r"]:
			var thigh := _place(zombie, "calf_" + tag).origin - _place(zombie, "thigh_" + tag).origin
			var shin := _place(zombie, "foot_" + tag).origin - _place(zombie, "calf_" + tag).origin
			straight += int(thigh.angle_to(shin) < 0.35)
		lay.append(_place(zombie, "Head").origin - _place(zombie, "pelvis").origin)
		zombie.free()
	# The world is moved back under the player now and then. Whoever is falling comes along.
	var moved := _add(Variants.PLAIN, 660, false)
	await ticks(14)
	moved.take_hit(9.0, Zombie.Zone.BODY)
	await ticks(12)
	var before := _place(moved, "Head").origin
	moved.global_position += Vector3(40, 0, 40)
	moved.reset_physics_interpolation()
	await ticks(2)
	ok("one that falls while the world is moved comes along", _place(moved, "Head").origin.distance_to(before + Vector3(40, 0, 40)) < 0.6, _place(moved, "Head").origin - before)
	moved.free()
	var headless := _add(Variants.PLAIN, 661, false)
	await ticks(14)
	headless.humanoid.lose_head()
	headless.hit_from = headless.global_position + Vector3.FORWARD * 7.0
	headless.hit_by = "ak"
	headless.take_hit(9.0, Zombie.Zone.HEAD)
	var whole := 0
	for part: Ragdoll.Part in headless.humanoid._ragdoll._bones.values():
		whole += int(part.bone == headless.humanoid._dst.find_bone("Head"))
	await ticks(100)
	headless.humanoid.shock_ragdoll(headless.global_position, 4.0, 1.0)
	await ticks(200)
	ok("a head that was shot off is gone from the fall as well", whole == 0 and _place(headless, "spine_02").origin.y < 0.4, "%.2f m" % _place(headless, "spine_02").origin.y)
	headless.free()
	ok("nobody lies in the pose they died in", kept == 0, "%d of 12" % kept)
	ok("knees can straighten", straight >= 4, "%d of 24" % straight)
	ok("no limb is pulled out of its joint", apart < 0.01, "%.3f m" % apart)
	var alike := 0
	for i in lay.size():
		for k in i:
			alike += int(lay[i].distance_to(lay[k]) < 0.05)
	ok("no two of them lie alike", alike <= 3, "%d of 66 pairs" % alike)


# Eyes

func _check_eyes() -> void:
	WorldStimuli.reset()
	WorldStimuli.darkness = 1.0
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	var zombie := _add(Variants.HOWLER, 500)
	await ticks(30)
	var eyes: Eyes = zombie.humanoid.eyes
	var ahead := eyes.global_basis.z.normalized()
	camera.global_position = eyes.place() + ahead * 8.0
	camera.look_at(eyes.place())
	await ticks(35)
	ok("eyes are dark when nothing shines on them", eyes.shine == 0.0 and not eyes.glint.visible, eyes.shine)
	# A flashlight, then headlights lower down and off to one side. Each reports itself every frame.
	for row: Array in [["a flashlight", ahead * 8.0 + Vector3(0.2, -0.1, 0.0), 21.0], ["headlights", ahead * 14.0 + Vector3(0.8, -0.7, 0.0), 26.0]]:
		var from: Vector3 = eyes.place() + row[1]
		var lamp := func() -> void: WorldStimuli.beam(5, from, eyes.place() - from, 45.0, deg_to_rad(row[2]))
		get_tree().physics_frame.connect(lamp)
		await ticks(45)
		var shown: float = eyes.glint.get_instance_shader_parameter(&"shine")
		ok("%s catch them" % row[0], eyes.glint.visible and eyes.shine > 0.15, eyes.shine)
		ok("%s: a glint, not a lamp" % row[0], shown <= Eyes.MOST and Eyes.MOST < 1.0 and eyes.glint.material_override == Eyes._paint, shown)
		get_tree().physics_frame.disconnect(lamp)
		WorldStimuli.end_beam(5)
		await ticks(60)
		ok("%s: gone with the light" % row[0], eyes.shine == 0.0 and not eyes.glint.visible, eyes.shine)
	var flare := RoadFlare.launch(self, zombie.global_position + ahead.slide(Vector3.UP).normalized() * 3.0 + Vector3.UP * 0.2, Vector3.ZERO)
	await ticks(45)
	ok("a road flare catches them", eyes.glint.visible and eyes.shine > 0.05, eyes.shine)
	ok("redder and fainter than a lamp", eyes.glint.material_override == Eyes._ember and eyes.shine < Eyes.FIRE_SHARE and Eyes.EMBER.g < 0.8, eyes.shine)
	# A lamp behind its head must not hide the flare in front of it.
	var back := eyes.place() - ahead * 4.0
	WorldStimuli.beam(6, back, ahead, 30.0, deg_to_rad(25.0))
	ok("a lamp behind it does not put that out", eyes.caught(camera.global_position) > 0.05, eyes.caught(camera.global_position))
	WorldStimuli.end_beam(6)
	flare.free()
	var from_behind := RoadFlare.launch(self, zombie.global_position - ahead.slide(Vector3.UP).normalized() * 3.0 + Vector3.UP * 0.2, Vector3.ZERO)
	ok("nor does a flare behind it light them", eyes.caught(camera.global_position) == 0.0)
	from_behind.free()
	WorldStimuli.darkness = 0.0
	var near := camera.global_position
	WorldStimuli.beam(5, near, eyes.place() - near, 45.0, deg_to_rad(21.0))
	ok("nothing shows by day", eyes.caught(near) == 0.0)
	WorldStimuli.darkness = 1.0
	zombie.hit_from = near
	zombie.take_hit(50.0, Zombie.Zone.BODY)
	await ticks(50)
	ok("and nothing in the dead", eyes.shine == 0.0 and not eyes.glint.visible, eyes.shine)
	zombie.free()
	camera.free()
