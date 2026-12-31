extends "res://tools/qa_sound_light.gd"
# What sort of dead each one is: how many there are of each, how they turn, stare, walk, trip and
# go along with one another.
# godot --headless --path godot --fixed-fps 60 res://tools/qa_zombie_natures.tscn

const Nature := preload("res://scripts/zombie_nature.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Wits := preload("res://scripts/zombie_wits.gd")

var stage: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	WorldSfx.silent = true
	WorldStimuli.reset()
	stage = _stage()
	await ticks(10)
	player.set_physics_process(false)
	kit.queue_free()
	_shares()
	await _walks()
	await _far_off()
	await _shot_legs()
	await _turns()
	await _behind()
	await _called()
	await _stares()
	await _rests()
	await _goes_along()
	await _trips()
	await _guests()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func one(at: Vector3, sort := 0, turn := 0.0, minded := true, kind := 0) -> CharacterBody3D:
	var made := CharacterBody3D.new()
	made.set_script(Zombie)
	made.arena_id = 100 + stage.get_child_count()
	made.kind = kind
	made.born_as = sort
	made.position = at
	made.rotation.y = turn
	made.chase_speed = 2.3 if kind == 0 else 4.9
	made.notice_range = 26.0
	made.lose_range = 48.0
	stage.add_child(made)
	if minded:
		made.wits = Wits.new(made)
	made._wander_t = 1e9
	made._wander_dir = Vector3.ZERO
	return made


func think(all: Array, i: int) -> void:
	if i % 12 == 0:
		for made: CharacterBody3D in all:
			made.player = made.wits.think([player] as Array[Node3D], player, 0.2)


## One that is far off takes one step for two. That may change nothing about where it gets to, or when.
func _far_off() -> void:
	var near := one(Vector3(-6, 0.1, 4))
	var far := one(Vector3(6, 0.1, 4))
	await ticks(20)
	var starts := [near.global_position, far.global_position]
	far.far_off = true
	for made: CharacterBody3D in [near, far]:
		made._wander_dir = Vector3.FORWARD
	var moved := 0
	var strides := [0.0, 0.0]
	for i in 240:
		var was := far.global_position
		await ticks(1)
		moved += int(was.distance_to(far.global_position) > 0.0001)
		strides = [strides[0] + near.humanoid._speed, strides[1] + far.humanoid._speed]
	var ways := [starts[0].distance_to(near.global_position), starts[1].distance_to(far.global_position)]
	ok("one far off walks in every other step only", moved > 90 and moved < 125, moved)
	ok("and gets just as far", ways[0] > 2.0 and absf(ways[0] - ways[1]) < 0.12, ways)
	ok("with its legs at the same pace", absf(strides[0] - strides[1]) < strides[0] * 0.05, strides)
	ok("and its speed is what it was", absf(near.velocity.length() - far.velocity.length()) < 0.05, [near.velocity, far.velocity])
	ok("which is also what other games are told", absf(near.truly().length() - far.truly().length()) < 0.05, [near.truly(), far.truly()])
	var idles: bool = far._saunters()
	far._chasing = true
	ok("until it is after somebody", idles and not far._saunters())
	near.free()
	far.free()


func _shares() -> void:
	var count := {}
	var pace := 0.0
	var eyes := 0.0
	for id in 4000:
		var sort := Nature.of(id, 0, Variants.PLAIN)
		count[sort] = count.get(sort, 0) + 1
		pace += Nature.pace_of(id, 0, Variants.PLAIN) / 4000.0
		eyes += float(Nature.MIND[sort]["eyes"]) / 4000.0
	ok("each nature turns up", count.size() == Nature.Sort.size() and count.values().min() > 200, count)
	ok("a crowd is as quick as it was", pace > 0.96 and pace < 1.02, pace)
	ok("and sees about as far", eyes > 0.90 and eyes < 1.02, eyes)
	ok("the same number is the same sort of dead in every game", range(200).all(func(id: int) -> bool: return Nature.of(id, 0, 0) == Nature.of(id, 0, 0)))
	ok("heavy ones and variants keep to themselves", range(200).all(func(id: int) -> bool: return Nature.of(id, 2, 0) == 0 and Nature.of(id, 0, Variants.HOWLER) == 0))


func _foot(made: CharacterBody3D, bone: String) -> Vector3:
	var rig: Skeleton3D = made.humanoid._dst
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin


# Every one of them walks with its feet on the ground and never with a jolt.
func _walks() -> void:
	player.position = Vector3(0, 0.05, -60)
	for sort: int in Nature.Sort.values():
		var made := one(Vector3(0, 0.05, 0), sort, 0.0, false)
		made._chasing = true
		made.player = player
		made.arena_speed = 2.3
		await ticks(60)
		var from := made.global_position
		var deep := 0.0
		var jolt := 0.0
		var slid := 0.0
		var was := {}
		for i in 180:
			await ticks(1)
			for bone: String in ["foot_l", "foot_r", "Head"]:
				var at := _foot(made, bone) - made.global_position
				if was.has(bone):
					jolt = maxf(jolt, at.distance_to(was[bone]))
				was[bone] = at
			for bone: String in ["foot_l", "foot_r"]:
				deep = minf(deep, _foot(made, bone).y)
		var title: String = Nature.Sort.keys()[sort]
		ok("%s keeps its pace" % title, from.distance_to(made.global_position) > 6.0, from.distance_to(made.global_position))
		ok("%s keeps its feet above the ground" % title, deep > -0.02, deep)
		ok("%s moves without a jolt" % title, jolt < 0.20, jolt)
		made.free()


# A knee that has set gives way when it is shot, and does not flick.
func _shot_legs() -> void:
	for sort: int in Nature.Sort.values():
		var made := one(Vector3(0, 0.05, 0), sort, 0.0, false)
		made.replica = true
		made.target_position = made.position
		await ticks(40)
		var was := {"foot_l": _foot(made, "foot_l"), "foot_r": _foot(made, "foot_r")}
		made.hit_by = "ak"
		made.hit_from = Vector3(0, 0, -7)
		made.hit_at = Vector3(0.12, 0.5, -0.1)
		made.show_hit(Zombie.Zone.LEGS)
		var jolt := 0.0
		for i in 40:
			await ticks(1)
			for bone: String in was:
				jolt = maxf(jolt, _foot(made, bone).distance_to(was[bone]))
				was[bone] = _foot(made, bone)
		ok("%s takes a leg shot without a flick" % Nature.Sort.keys()[sort], jolt < 0.17, jolt)
		made.free()


func _turns() -> void:
	player.position = Vector3(0, 0.05, 9)
	var took := {}
	for sort: int in [Nature.Sort.RECENT, Nature.Sort.RIGID]:
		var made := one(Vector3(0, 0.05, 0), sort)
		made.wits.told(player)
		var fastest := 0.0
		var before := -made.global_basis.z
		took[sort] = 9.0
		var began := -1.0
		for i in 300:
			think([made], i)
			await ticks(1)
			fastest = maxf(fastest, before.angle_to(-made.global_basis.z))
			before = -made.global_basis.z
			if began < 0.0 and before.angle_to(Vector3.BACK) < 2.9:
				began = i / 60.0
			if before.angle_to(Vector3.BACK) < 0.2:
				took[sort] = i / 60.0 - began
				break
		ok("it comes round and does not spin on the spot", fastest < 0.45, fastest)
		made.free()
	ok("the rigid one takes longer over it", took[Nature.Sort.RIGID] > took[Nature.Sort.RECENT] * 1.5 and took[Nature.Sort.RIGID] < 2.5, took)


# Whoever steps behind it, right up against it, is not safe there.
func _behind() -> void:
	player.position = Vector3(0, 0.05, 0.6)
	var made := one(Vector3(0, 0.05, 0))
	made.wits.told(player)
	var swung := false
	for i in 240:
		think([made], i)
		await ticks(1)
		swung = swung or made._swing_in >= 0.0
	ok("one with somebody right behind it comes round and strikes", swung, (-made.global_basis.z).angle_to(Vector3.BACK))
	made.free()


# A howl brings every one of them, also those that see badly or give up soon.
func _called() -> void:
	player.position = Vector3(0, 0.05, 45)
	for sort: int in Nature.Sort.values():
		var made := one(Vector3(0, 0.05, 0), sort)
		made.notice_range = 5.0
		made.hear_howl(player)
		var kept := 0
		for i in 240:
			think([made], i)
			await ticks(1)
			kept += int(made._chasing)
		ok("%s comes when it is called" % Nature.Sort.keys()[sort], kept > 220, kept)
		made.free()


func _stares() -> void:
	player.position = Vector3(5, 0.05, -11)
	var first := {}
	for sort: int in [Nature.Sort.STARVED, Nature.Sort.SLACK]:
		var made := one(Vector3(0, 0.05, 0), sort)
		var looked := -1.0
		first[sort] = 9.0
		for i in 400:
			think([made], i)
			await ticks(1)
			var toward: Vector3 = made.global_basis.inverse() * (player.global_position - made.global_position)
			if looked < 0.0 and made.humanoid._look.x * -toward.x > 0.05 and made.humanoid.watch.is_finite():
				looked = i / 60.0
			if made.velocity.slide(Vector3.UP).length() > 0.4:
				first[sort] = i / 60.0
				break
		ok("its head turns to them before it sets off", looked >= 0.0 and looked < first[sort], [looked, first[sort]])
		made.free()
	ok("the starved one hardly waits, the slack one does", first[Nature.Sort.SLACK] > first[Nature.Sort.STARVED] + 0.4 and first[Nature.Sort.SLACK] < 4.0, first)


func _rests() -> void:
	player.position = Vector3(200, 0.05, 200)
	var crowd: Array[CharacterBody3D] = []
	for i in 12:
		crowd.append(one(Vector3(-22 + i * 4, 0.05, 20), i % Nature.Sort.size()))
		crowd[-1]._wander_t = 0.0
	var stood := 0
	var all := 0
	for i in 1200:
		think(crowd, i)
		await ticks(1)
		for made in crowd:
			stood += int(made.velocity.length() < 0.1)
			all += 1
	var share := float(stood) / all
	ok("with nothing about, some stand and some drift", share > 0.35 and share < 0.85, share)
	for made in crowd:
		made.free()


func _goes_along() -> void:
	player.position = Vector3(0, 0.05, -16)
	var leader := one(Vector3(0, 0.05, 0))
	var crowd: Array[CharacterBody3D] = [leader]
	for i in 5:
		# These have their backs to it all.
		crowd.append(one(Vector3(-5 + i * 2.5, 0.05, 4), Nature.Sort.SLACK, PI))
	var far := one(Vector3(0, 0.05, 22), Nature.Sort.SLACK, PI)
	crowd.append(far)
	var most := 0
	for i in 360:
		think(crowd, i)
		await ticks(1)
		most = maxi(most, crowd.slice(1, 6).filter(func(made: CharacterBody3D) -> bool: return made.wits.second_hand or made.wits.hunting()).size())
	ok("those around it go along when one sets off", most >= 3, most)
	ok("but nobody further off hears of it that way", far.wits.mood == Wits.Mood.IDLE)
	for made in crowd:
		made.free()


func _trips() -> void:
	player.position = Vector3(0, 0.05, -14)
	var body := one(Vector3(0, 0.05, -4))
	await ticks(5)
	body._die(Zombie.Zone.BODY)
	await ticks(90)
	var made := one(Vector3(body.lies_at().x, 0.05, 0))
	made.wits.told(player)
	var tripped := false
	for i in 300:
		think([made], i)
		await ticks(1)
		tripped = tripped or made.humanoid._stumble > 0.5
	ok("it stumbles over the dead", tripped)
	ok("and goes on", made.global_position.z < -6.0, made.global_position)
	made.free()
	body.free()


# A guest is told that it looks at somebody, and nothing else about it.
func _guests() -> void:
	player.position = Vector3(5, 0.05, -11)
	var made := one(Vector3(0, 0.05, 0))
	for i in 60:
		think([made], i)
		await ticks(1)
	ok("it says that it looks at somebody", made.pack_state() & Variants.WATCHES != 0)
	var copy := one(Vector3(3, 0.05, 0), 0, 0.0, false)
	copy.replica = true
	copy.show_state(made.pack_state())
	ok("and the copy takes that on", copy._watches and copy.pack_state() & Variants.WATCHES != 0)
	made.free()
	copy.free()
