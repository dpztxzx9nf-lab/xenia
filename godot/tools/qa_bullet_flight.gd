extends "res://tools/qa_melee_combat.gd"
## How bullets fly: real speed, drop and loss of energy for each gun, what they do far off, and that
## a close shot still lands the moment it is fired.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_bullet_flight.tscn -- --no-signin

const HIGH := 220.0  # Metres over the runway, where nothing else is in the way.

var me: CharacterBody3D
var landed: Array = []


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	_check_figures()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	brawl = p.player.brawl
	me = p.player
	me.rounds_landed.connect(func(from: Vector3, ends: Array) -> void: landed.append([from, ends, Engine.get_physics_frames()]))
	await field()
	await _check_wall()
	await _check_bodies()
	await _check_cover()
	await _check_moves()
	await _check_close()
	await _check_cost()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func near(what: String, got: float, want: float, slack: float) -> void:
	ok(what, absf(got - want) <= slack, "%.3f, wanted %.3f" % [got, want])


## Against published tables for these rounds.
func _check_figures() -> void:
	for kind in Weapons.ORDER:
		var gun := Weapons.spec(kind)
		if String(gun.get("mode", "")) in ["auto", "semi", "pump", "bolt"]:
			ok("%s has a round of its own" % kind, Rounds.shoots(kind))
			var load := Rounds.of(kind)
			ok("%s is on at %d m" % [kind, load[2]], absf(Rounds.rise_at(load, load[2])) < 0.001)
			print("     %-12s %4d m/s  half at %4d m  at 50/100/200/300 m: %s" % [kind, load[1], Rounds.reach(kind),
				[50, 100, 200, 300].map(func(m: int) -> String: return "%.2f m %d%% %.2f s" % [Rounds.rise_at(load, m), roundi(Rounds.power(load, Rounds.speed_at(load, m)) * 100.0), Rounds.time_to(load, m)])])
	var m4 := Rounds.of("m4")
	near("5.56 at 100 m still goes", Rounds.speed_at(m4, 100.0), 780.0, 20.0)
	near("and at 300 m", Rounds.speed_at(m4, 300.0), 600.0, 25.0)
	near("set for 100 m it is this low at 300 m", Rounds.rise_at(m4, 300.0), -0.54, 0.06)
	near("a 9 mm set for 25 m is this low at 100 m", Rounds.rise_at(Rounds.of("glock"), 100.0), -0.33, 0.06)
	near(".50 BMG keeps this speed at 300 m", Rounds.speed_at(Rounds.of("cal50"), 300.0), 755.0, 25.0)
	ok("the pistol falls far more than the big rifle", Rounds.rise_at(Rounds.of("glock"), 200.0) < Rounds.rise_at(Rounds.of("cal50"), 200.0) - 1.0)


## A slab across the way, with its near face this far off.
func slab(from: Vector3, away: float, material: String, thick: float, size := 8.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta(&"surface_material", material)
	body.set_meta(&"surface_thickness", thick)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(thick, size, size)
	shape.shape = box
	body.add_child(shape)
	p.add_child(body)
	body.global_position = from + Vector3.RIGHT * (away + thick * 0.5)
	return body


func high() -> Vector3:
	return me.global_position + Vector3.UP * HIGH


func shoot(kind: String, from: Vector3, dir := Vector3.RIGHT) -> int:
	me.weapon = kind
	landed.clear()
	me._send_rounds(Weapons.spec(kind), Rounds.of(kind), from, [dir] as Array[Vector3], 0.0, from, 0.0)
	return Engine.get_physics_frames()


func settle() -> void:
	await until(func() -> bool: return me.rounds.count() == 0, 3.0)


func _check_wall() -> void:
	for kind: String in ["glock", "m4", "honeybadger", "cal50"]:
		var from := high()
		var wall := slab(from, 200.0, "concrete", 1.0, 20.0)
		await ticks(2)
		var sent := shoot(kind, from)
		ok("%s is in the air for a while" % kind, me.rounds.count() == 1 and landed.is_empty())
		await settle()
		var end: Vector3 = landed[0][1][0] - from if landed.size() == 1 else Vector3.ZERO
		near("%s comes to the wall" % kind, end.x, 200.0, 0.05)
		near("%s as high as its table says" % kind, end.y, Rounds.rise_at(Rounds.of(kind), 200.0), 0.04)
		near("%s as late as its table says" % kind, (landed[0][2] - sent) / 60.0, Rounds.time_to(Rounds.of(kind), 200.0), 0.035)
		wall.queue_free()
		await ticks(2)


func floating(from: Vector3, away: float) -> CharacterBody3D:
	var zombie := dummy(6.0)
	zombie.health = 60.0
	zombie.set_physics_process(false)
	await ticks(3)
	zombie.global_position = from + Vector3(away, 0.0, 0.0)
	zombie.reset_physics_interpolation()
	await ticks(3)
	return zombie


func _check_bodies() -> void:
	clear_zombies()
	var close := await floating(high(), 5.0)
	me._breath_shot = true
	shoot("m4", close.global_position + Vector3(-5.0, 1.15, 0.0))
	ok("a held breath still steadies the gun after a close hit", me._breath_shot and close.health < 60.0, close.health)
	me._breath_shot = false
	clear_zombies()
	var hurt := {}
	for away: float in [8.0, 150.0]:
		for kind: String in ["glock", "m4"]:
			clear_zombies()
			var from := high()
			var zombie: CharacterBody3D = await floating(from, away)
			var chest := zombie.global_position + Vector3.UP * (1.15 - Rounds.rise_at(Rounds.of(kind), away))
			shoot(kind, from, (chest - from).normalized())
			await settle()
			await ticks(2)
			hurt[[kind, away]] = 60.0 - zombie.health
	for kind: String in ["glock", "m4"]:
		ok("%s still hurts at 150 m, but less" % kind, hurt[[kind, 150.0]] > 0.05 and hurt[[kind, 150.0]] < hurt[[kind, 8.0]] * 0.95, [hurt[[kind, 8.0]], hurt[[kind, 150.0]]])
	clear_zombies()
	# Who has walked on is missed, and who is led is not.
	for led: bool in [false, true]:
		var from := high()
		var zombie: CharacterBody3D = await floating(from, 150.0)
		var late := Rounds.time_to(Rounds.of("glock"), 150.0)
		var chest := zombie.global_position + Vector3.UP * (1.15 - Rounds.rise_at(Rounds.of("glock"), 150.0))
		if led:
			chest += Vector3.BACK * 4.0 * late
		shoot("glock", from, (chest - from).normalized())
		for i in 60:
			zombie.global_position += Vector3.BACK * 4.0 / 60.0
			await get_tree().physics_frame
		await settle()
		ok("a runner who is led is hit" if led else "a runner who is not led is missed", (zombie.health < 60.0) == led, zombie.health)
		clear_zombies()


func _check_cover() -> void:
	var from := high()
	var board := slab(from, 60.0, "wood", 0.04)
	var wall := slab(from, 120.0, "concrete", 1.0)
	await ticks(2)
	shoot("m4", from)
	await until(func() -> bool: return me.rounds.count() == 0 or me.rounds._shells[0].flying[0].gone > 75.0, 1.0)
	var left: float = me.rounds._shells[0].flying[0].left if me.rounds.count() else -1.0
	ok("a board far off takes some of it, and it flies on", left > 0.3 and left < 1.0, left)
	await settle()
	near("to the wall behind", landed[0][1][0].x - from.x, 120.0, 0.05)
	board.queue_free()
	wall.queue_free()
	await ticks(2)


func _check_moves() -> void:
	var from := high()
	var wall := slab(from, 200.0, "concrete", 1.0, 20.0)
	await ticks(2)
	shoot("m1911", from)
	await ticks(6)
	me.weapon = "m4"
	var by := Vector3(1024.0, 0.0, -1024.0)
	wall.global_position += by
	p._shift_loose(me, by)  # What the open world does to all that hangs loose from its children.
	me.rounds.shift(by)
	ok("its streak is still drawn where it is", me.rounds.global_transform == Transform3D.IDENTITY, me.rounds.global_position)
	await settle()
	near("a bullet moves along with the world", landed[0][1][0].x - from.x - by.x, 200.0, 0.05)
	ok("another gun in hand meanwhile stays there", me.weapon == "m4")
	wall.queue_free()
	await ticks(2)
	shoot("m4", from, Vector3(1.0, 1.0, 0.0).normalized())
	await ticks(int(Rounds.LONGEST * 60.0) + 5)
	ok("one that meets nothing comes to an end", me.rounds.count() == 0 and landed.size() == 1)


func _check_close() -> void:
	me.camera_rig.set_first_person(true)
	for kind: String in ["m4", "glock", "mossberg"]:
		await field()
		me.give_weapon(kind)
		me.equip_weapon(kind)
		await ticks(60)
		var zombie := dummy(3.5)
		await ticks(4)
		zombie.health = 60.0
		Input.action_press("weapon_aim")
		await ticks(40)
		face(Vector3.RIGHT)
		me.camera_rig.pitch = -0.09
		await ticks(3)
		landed.clear()
		var fired: int = me.shots_fired
		attack(true)
		await until(func() -> bool: return me.shots_fired > fired, 1.0)
		attack(false)
		ok("%s: up close the hit comes with the shot" % kind, zombie.health < 60.0, 60.0 - zombie.health)
		Input.action_release("weapon_aim")
		await ticks(30)


func _check_cost() -> void:
	clear_zombies()
	await field()
	for i in 30:
		dummy(20.0 + i)
	await ticks(4)
	me.weapon = "lmg_tan"
	var spent := 0
	var flown := 0
	for i in 100:
		if i % 2 == 0:
			me._send_rounds(Weapons.spec("lmg_tan"), Rounds.of("lmg_tan"), high(), [Vector3.RIGHT] as Array[Vector3], 0.0, high(), 0.0)
		await get_tree().physics_frame
		me.rounds._bodies_at = -1
		var start := Time.get_ticks_usec()
		me.rounds._physics_process(1.0 / 60.0)
		spent += Time.get_ticks_usec() - start
		flown += me.rounds.count()
	print("     %.1f microseconds a tick for each of %.0f bullets in the air, with 30 infected about" % [float(spent) / maxi(flown, 1), flown / 100.0])
	ok("a bullet in the air costs next to nothing", float(spent) / maxi(flown, 1) < 60.0)
