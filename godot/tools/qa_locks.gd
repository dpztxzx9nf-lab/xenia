extends "res://tools/qa_aim_use.gd"
## Picking locks: the lock by itself, and in the live world with a mouse, a stick and no picks at all.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_locks.tscn -- --no-signin [--only=<part>] [--shots=<folder>]
## The parts: cylinder, padlock, safe, gun, others. With --shots, look stops after the first lock.

const Padlock := preload("res://scripts/world_gen/no_fake_props/padlock.gd")
const Work := preload("res://scripts/locks/lock_work.gd")
const Cylinder := preload("res://scripts/locks/lock_cylinder.gd")
const Mates := preload("res://scripts/remote_player.gd")

var locks: Work


func _ready() -> void:
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if shots != "":
		RenderingServer.render_loop_enabled = false
	seed(5)
	SkillTrees.save_override = "user://qa_locks.json"
	Career.use_qa_account("qa_locks")
	if only in ["", "cylinder"]:
		_check_cylinder()
	if only == "cylinder":
		print("DONE fails=", fails)
		get_tree().quit(mini(fails, 1))
		return
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(100)
	locks = p.locks
	for part in ["padlock", "safe", "gun", "others"]:
		if only in ["", part] or only == "look" and part == "padlock":
			await call("_check_" + part)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


# By itself

## Somebody who sweeps until it clicks best, turns, and lets go when it shakes.
func _solve(lock: Cylinder, hears := true) -> Array:
	var time := 0.0
	var broken := [0]
	lock.snapped.connect(func() -> void: broken[0] += 1)
	var way := 1.0
	var best := -1.0
	while not lock.is_open and time < 120.0:
		time += 1.0 / 60.0
		if hears and lock.near() >= 1.0 or not hears and lock.limit() >= 1.0:
			lock.work(0.0, 1.0, 1.0 / 60.0)
			continue
		if absf(lock.angle) >= 89.0:
			way = -signf(lock.angle)
		lock.work(way * 1.4, 0.0, 1.0 / 60.0)
		best = maxf(best, lock.near())
	return [time, broken[0]]


func _check_cylinder() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	for grade in [1, 2, 3]:
		var sum := 0.0
		var most := 0.0
		for i in 60:
			var took := _solve(Cylinder.new(grade, 0.0, dice))
			sum += took[0]
			most = maxf(most, took[0])
		print("     grade %d: %.1f s on average, %.1f s at most, by somebody who listens well" % [grade, sum / 60.0, most])
		ok("grade %d can always be opened" % grade, most < 60.0, most)
		ok("grade %d has its pins" % grade, Cylinder.new(grade).pins() == [1, 2, 4][grade - 1])
	var one := Cylinder.new(1, 0.0, dice)
	one.angle = one.spots[0] + (50.0 if one.spots[0] < 0.0 else -50.0)
	for i in 30:
		one.work(0.0, 1.0, 1.0 / 60.0)
	ok("far from the spot it turns a little at most, and shakes", one.shaking and one.turn < 0.3 and one.strain > 0.2, [one.turn, one.strain])
	var before := one.strain
	for i in 20:
		one.work(0.0, 0.0, 1.0 / 60.0)
	ok("letting go gives the pick its strength back", one.strain < before and not one.shaking)
	var snapped := [0]
	one.snapped.connect(func() -> void: snapped[0] += 1)
	for i in 90:
		one.work(0.0, 1.0, 1.0 / 60.0)
	ok("holding on snaps it", snapped[0] == 1, snapped[0])
	var novice := Cylinder.new(2, 0.0, dice)
	var master := Cylinder.new(2, 1.0, dice)
	ok("somebody who is good at it has more room, and hears more", master.wide() > novice.wide() * 1.5)
	var four := Cylinder.new(3, 0.0, dice)
	for i in 2:
		four.angle = four.spots[four.done]
		while four.done == i:
			four.work(0.0, 1.0, 1.0 / 60.0)
	ok("two pins are set", four.done == 2)
	four.angle = -four.spots[2] if absf(four.spots[2]) > 30.0 else 89.0
	for i in 120:
		four.work(0.0, 1.0, 1.0 / 60.0)
		if four.done < 2:
			break
	ok("a pick that snaps lets one pin drop, not all of them", four.done == 1, four.done)


# In the world

func _key(down: bool) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = down
	Input.parse_input_event(event)


func _mouse(by: float) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(by, 0)
	event.screen_relative = event.relative
	event.position = Vector2(400, 300)
	Input.parse_input_event(event)


func _turn_it(on: bool) -> void:
	if on:
		Input.action_press("attack")
	else:
		Input.action_release("attack")


func _tap() -> void:
	_key(true)
	await ticks(5)
	_key(false)
	await ticks(6)


## With the mouse, until the lock is open or this much time is over.
func _pick_it(seconds := 20.0) -> void:
	var end := seconds * 60.0
	while locks.picking() and end > 0.0:
		end -= 1.0
		var lock := locks.lock
		if lock.is_open:
			break
		var off: float = lock.spots[lock.done] - lock.angle
		_turn_it(absf(off) < lock.wide() * 0.6)
		if absf(off) >= lock.wide() * 0.6:
			_mouse(clampf(off, -4.0, 4.0) / Work.MOUSE)
		await ticks(1)
	_turn_it(false)
	await ticks(8)


func _locked_box(inside: bool, grade := 0) -> Node3D:
	var rooms: Node = p.get_node(^"PoiInteriors")
	var all: Array = rooms.boxes() if inside else p.no_fake.containers
	for box: Node3D in all:
		p.stock.settle(box)
		if not box.locked() or grade > 0 and box.lock.grade() != grade:
			continue
		await go(p.zone.to_local(box.global_transform * Vector3(0, 0.3, 1.2)))
		if not box.grounded:
			continue
		await turn_to(box)
		if "Lock" in (rooms.offered() if inside else p.no_fake.offered()):
			return box
	return null


func _check_padlock() -> void:
	var pack: RefCounted = p.logistics.pack
	for inside: bool in [false, true]:
		var host: Node = p.get_node(^"PoiInteriors") if inside else p.no_fake
		var name_of := "a room's locker" if inside else "a locker"
		pack.slots.clear()
		var box := await _locked_box(inside)
		ok("%s is locked" % name_of, box != null)
		if box == null:
			continue
		ok("%s: without picks there is only force" % name_of, "Hold to Force" in host.offered(), host.offered())
		await _tap()
		ok("%s: and a tap does nothing" % name_of, not locks.picking() and box.locked())
		pack.slots.clear()
		pack.add("salvage", 2)
		while pack.slots.size() < pack.capacity:
			pack.slots.append({"id": "steel", "n": 1})
		await ticks(2)
		await _tap()
		ok("%s: with a full backpack no salvage is lost" % name_of, not locks.picking() and "Hold to Force" in host.offered() and pack.count("salvage") == 2, [host.offered(), pack.slots])
		pack.slots.clear()
		pack.add("salvage", 1)
		await ticks(8)
		ok("%s: salvage will do for picks" % name_of, "Pick the Lock" in host.offered(), host.offered())
		await _tap()
		ok("%s: a tap goes at it with one" % name_of, locks.picking() and pack.count("lockpick") == 2 and pack.count("salvage") == 0, pack.slots)
		await ticks(50)
		ok("%s: the player steps up to it" % name_of, Vector2(p.player.global_position.x - box.lock.face().origin.x, p.player.global_position.z - box.lock.face().origin.z).length() < 1.3)
		var yaw: float = p.player.camera_rig.yaw
		_mouse(80.0)
		await ticks(3)
		ok("%s: the mouse moves the pick and not the view" % name_of, absf(locks.lock.angle) > 5.0 and is_equal_approx(yaw, p.player.camera_rig.yaw), [locks.lock.angle, yaw, p.player.camera_rig.yaw])
		if shots != "":
			for eye: bool in [false, true]:
				await eyes(eye)
				await ticks(20)
				await shot("pick_%s_%s" % ["room" if inside else "out", "eye" if eye else "back"])
			if only == "look":
				return
		_key(true)
		await ticks(2)
		_key(false)
		await ticks(3)
		ok("%s: the key again takes the hands off it" % name_of, not locks.picking() and not p.player.hands_full and not p.player.picking and box.locked())
		await turn_to(box)
		await _tap()
		ok("%s: back at it" % name_of, locks.picking())
		await ticks(20)
		p.player.health -= 12.0
		await ticks(3)
		ok("%s: a bite takes the hands off it" % name_of, not locks.picking())
		p.player.health = p.player.max_health
		await turn_to(box)
		await _tap()
		await ticks(20)
		Input.action_press("move_back")
		await ticks(4)
		Input.action_release("move_back")
		ok("%s: so does walking off" % name_of, not locks.picking())
		await ticks(10)
		await go(p.zone.to_local(box.global_transform * Vector3(0, 0.3, 1.2)))
		await turn_to(box)
		await _tap()
		ok("%s: at it once more" % name_of, locks.picking())
		WorldStimuli.reset()
		var learned: int = Career.locks_picked
		p.skill_trees._places.clear()
		var searching: float = p.skill_trees.practice.get("searching", 0.0)
		var heard := [0]
		locks.picked.connect(func(grade: int, _at: Vector3) -> void: heard[0] = grade, CONNECT_ONE_SHOT)
		var grade: int = box.lock.grade()
		await _pick_it()
		ok("%s: it opens" % name_of, box.looted and not box.locked() and not locks.picking(), box.looted)
		ok("%s: and counts as practice" % name_of, heard[0] == grade and Career.locks_picked == learned + grade, [heard, Career.locks_picked])
		ok("%s: and the skill tree hears of it" % name_of, p.skill_trees.practice.get("searching", 0.0) >= searching + 12.0 * grade, [searching, p.skill_trees.practice])
		ok("%s: without a noise" % name_of, not WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.CRASH and noise.source in [box.get_instance_id(), box.lock.get_instance_id()]), WorldStimuli._sounds.map(func(noise: WorldStimuli.Stimulus) -> Array: return [noise.kind, noise.position.distance_to(box.global_position), noise.source]))
		ok("%s: the gun is back in hand" % name_of, not p.player.hands_full)
	# The last one snaps, sooner for somebody who has not opened all of these.
	p.skill_trees.practice.clear()
	p.skill_trees._rebuild_mods()
	pack.slots.clear()
	pack.add("lockpick", 1)
	var box := await _locked_box(false)
	if box:
		await _tap()
		var lock := locks.lock
		lock.angle = lock.spots[0] + (60.0 if lock.spots[0] < 0.0 else -60.0)
		_turn_it(true)
		await ticks(110)
		_turn_it(false)
		ok("the last pick snaps, and that was it", not locks.picking() and pack.count("lockpick") == 0 and box.locked(), pack.slots)
		await turn_to(box)
		WorldStimuli.reset()
		_key(true)
		await ticks(ceili((Padlock.FORCED + 0.3) * 60.0))
		_key(false)
		await ticks(3)
		ok("force still opens it, and is loud", box.looted and WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.CRASH))


func _check_safe() -> void:
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	pack.add("lockpick", 5)
	var tried := 0
	for till: Node3D in p.trading.registers:
		if not till.locked() or tried > 1:
			continue
		await go(p.zone.to_local(till.global_transform * Vector3(0, -0.9, 1.1)))
		if not till.grounded:
			continue
		await turn_to(till)
		if not "Pick the Lock" in p.trading.offered():
			print("     not offered here: ", p.trading.offered(), " ", till.building, " ", Facing.said(p))
			continue
		tried += 1
		await _tap()
		ok("a tap goes at the safe", locks.picking() and locks.lock.pins() == 4)
		if tried == 1:
			if shots != "":
				await ticks(50)
				await shot("safe_back")
				await eyes(true)
				await ticks(20)
				await shot("safe_eye")
			await _tap()
			ok("the key lets go of it", not locks.picking())
			await turn_to(till)
			await _tap()
		await _pick_it(40.0)
		ok("four pins open it", till.looted and not locks.picking(), [till.looted, till.building])
	ok("safes were tried", tried > 0, tried)


func _check_gun() -> void:
	p.logistics.pack.slots.clear()
	var box := await _locked_box(false)
	ok("there is a lock to shoot", box != null)
	if box == null:
		return
	p.player.take_weapon("glock")
	p.player.equip_weapon("glock")
	await ticks(40)
	await eyes(true)
	await turn_to(box.lock.face().origin)
	for i in 8:
		if not box.locked():
			break
		_turn_it(true)
		await ticks(2)
		_turn_it(false)
		await ticks(20)
		if i == 0:
			ok("one round does not do it", box.locked())
	ok("a few rounds shoot it off", box.looted, box.locked())


func _check_others() -> void:
	ok("nonsense from another game is no lock", Work.heard("x") == null and Work.heard([1, 2]) == null and Work.heard([0, 0, 0, INF, 0, 0, 0]) == null)
	p.logistics.pack.slots.clear()
	p.logistics.pack.add("lockpick", 2)
	var box := await _locked_box(false)
	if box == null:
		ok("there is a lock", false)
		return
	await _tap()
	await ticks(30)
	var st := {}
	p._add_to_state(st)
	ok("what the hands do is told to the others", st.has("lp") and st["lp"].size() == 7, st.get("lp"))
	var said := Work.heard(JSON.parse_string(JSON.stringify(st["lp"])), p._frame)
	ok("and they see it where it is", said != null and said.face.origin.distance_to(box.lock.face().origin) < 0.03 and said.face.basis.z.dot(box.lock.face().basis.z) > 0.99)
	locks.leave()
	st = {}
	p._add_to_state(st)
	ok("and that it is over", not st.has("lp"))
