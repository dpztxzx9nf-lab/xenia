extends "res://tools/qa_raider_patrols.gd"
## Raiders as people: cover and corners, one who goes round while others shoot, what a hit does by where
## it lands and what was in the gun, the wounded and whoever fetches them, and nerve that runs out.
## godot --headless --path godot res://tools/qa_raider_minds.tscn -- --no-signin
## Add --part=cover, hits, wounded, nerve, quiet, told, tend, flank or cost to run one part of it.

const Wounds := preload("res://scripts/raiders/raider_wounds.gd")
const Nerve := preload("res://scripts/raiders/raider_nerve.gd")

var walls: Array[Node] = []


func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 60 * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	m = p.get_node("Raiders")
	m.dice.seed = 5
	clear_all()
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	await ticks(20)
	for part: Array in [["cover", _check_cover], ["hits", _check_hits], ["wounded", _check_wounded], ["nerve", _check_nerve], ["quiet", _check_quiet], ["tend", _check_tend], ["flank", _check_flank], ["told", _check_told], ["cost", _check_cost]]:
		if _part(part[0]):
			tidy()
			_clear_walls()
			await part[1].call()
	tidy()
	await ticks(3)
	print("%s  qa_raider_minds fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clear_walls() -> void:
	for wall in walls:
		wall.queue_free()
	walls.clear()


## A block on Main Street, for somebody to be behind.
func wall(x: float, z: float, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	p.add_child(body)
	body.global_position = p.zone.to_global(town(x, z, size.y * 0.5))
	walls.append(body)


## The player cannot be worn down while something else is looked at.
func hale() -> void:
	p.player.health = 100.0
	p.player.armor = 100.0


func while_hale(what: Callable, seconds: float) -> bool:
	return await until(func() -> bool:
		hale()
		return what.call(), seconds)


func hit(one: Npc, amount: float, zone: int, round := "", arm := false) -> bool:
	one.struck_arm = arm
	return m.hurt_raider(one, amount * one.round_worth(round, zone), zone, p.player, round)


func known(squad: Patrol) -> void:
	for one: Npc in squad.members:
		one._notice[p.player.get_instance_id()] = 1.0
		one._take_on(p.player)
		one.seen_at = p.player.global_position
		one._forget = 6.0
	squad.spotted(p.player, m.flat(p.player.global_position), false)


func _check_cover() -> void:
	put(town(OPEN.x, 62.0))
	face(Vector3.FORWARD)
	await ticks(10)
	wall(OPEN.x + 2.0, 37.0, Vector3(3.0, 1.0, 0.5))
	var squad := squad_at(33.0, [Role.RIFLEMAN])
	var one: Npc = squad.leader()
	known(squad)
	ok("behind something low", await while_hale(func() -> bool: return one.in_cover and one._settled and not one._peek_at.is_finite(), 10.0))
	var low := await while_hale(func() -> bool: return one._hides and one.crouched, 4.0)
	var hidden := not one.can_see(p.player) or one.crouched
	var was := one.shots
	ok("down, and then up for a burst over it", low and hidden and await while_hale(func() -> bool: return one.shots > was and not one.crouched, 9.0))
	# Kept there by rounds that go by.
	var at := one.aim_center()
	for i in 4:
		m.rounds_past(p.player, p.player.global_position + Vector3.UP * 1.5, [at + Vector3(0.7, 0.2, -6.0)])
	ok("rounds close by pin them", one.nerve.pinned(), one.nerve.pin)
	await ticks(20)
	ok("so they stay down", one._hides)
	tidy()
	_clear_walls()
	wall(OPEN.x + 1.0, 37.0, Vector3(2.4, 2.6, 0.5))
	await ticks(2)
	squad = squad_at(33.0, [Role.SCOUT])
	one = squad.leader()
	known(squad)
	ok("a corner serves as well", await while_hale(func() -> bool: return one.in_cover and one._settled and one._peek_at.is_finite(), 10.0), [one.in_cover, one._peek_at])
	was = one.shots
	ok("they step out of it to shoot", await while_hale(func() -> bool: return one.shots > was, 9.0))
	ok("and back behind it", await while_hale(func() -> bool: return one._hides and one.global_position.distance_to(one._cover) < 1.0, 8.0))


func _check_hits() -> void:
	put(town(OPEN.x, 62.0))
	await ticks(10)
	var ap := AmmoTypes.figure("ap", "raider")
	var hp := AmmoTypes.figure("hp", "raider")
	var squad := squad_at(36.0, [Role.RIFLEMAN, Role.BREACHER])
	var one: Npc = squad.leader()
	await ticks(12)
	# What the player's rays meet, on the body as it stands.
	var zones := {}
	for bone: String in ["Head", "spine_02", "calf_l", "lowerarm_l"]:
		var at: Vector3 = one.humanoid._bone_pos(bone) + (Vector3.UP * 0.09 if bone == "Head" else Vector3.ZERO)
		if bone == "calf_l":
			at = at.lerp(one.humanoid._bone_pos("foot_l"), 0.5)
		elif bone == "lowerarm_l":
			at = at.lerp(one.humanoid._bone_pos("hand_l"), 0.3)
		var from := at + one.global_basis.x * -5.0
		zones[bone] = [one.zone_on_ray(from, (at - from).normalized(), 0.2), one.struck_arm]
	ok("a ray knows head, chest, leg and arm", zones["Head"][0] == Zombie.Zone.HEAD and zones["calf_l"][0] == Zombie.Zone.LEGS and zones["lowerarm_l"][1] and zones["lowerarm_l"][0] == Zombie.Zone.BODY, zones)
	one.struck_arm = false
	ok("armor-piercing is for the plate, hollow points for what is bare", is_equal_approx(one.round_worth("ap", Zombie.Zone.BODY), ap) and is_equal_approx(one.round_worth("hp", Zombie.Zone.BODY), hp) and one.round_worth("hp", Zombie.Zone.LEGS) > 1.0 and one.round_worth("ap", Zombie.Zone.HEAD) < 1.0)
	hit(one, 0.95, Zombie.Zone.BODY)
	ok("the plate stops an ordinary round", one.wounds.bleed == 0.0 and one.wounds.daze > 0.0)
	hit(one, 0.95, Zombie.Zone.BODY, "ap")
	ok("an armor-piercing one draws blood", one.wounds.bleed > 0.0)
	one.wounds.bleed = 0.0
	one.health = one.max_health
	one._shaken = 0.0
	var sure := one.spread()
	hit(one, 0.5, Zombie.Zone.BODY, "", true)
	one._shaken = 0.0
	ok("a hit arm drops the gun for a moment and shakes", one.wounds.daze > 0.5 and one.spread() > sure * 1.2, [sure, one.spread()])
	one.wounds.bleed = 0.0
	one.health = one.max_health
	hit(one, 1.4, Zombie.Zone.LEGS)
	ok("a hit leg makes them limp", one.limps() and one.is_up())
	one.health = one.max_health
	hit(one, 1.2, Zombie.Zone.LEGS, "hp")
	ok("and another takes them off their feet, alive", one.state == Npc.State.DOWN and not one.dead and squad.fallen.has(one) and not squad.members.has(one))
	var kills: int = p.player.kills
	ok("one on the ground is still hit", not one.humanoid.intersect_skin(one.aim_center() + Vector3(0.3, 4.0, 0.3), one.aim_center() + Vector3(-0.1, -0.4, -0.1)).is_empty() or one.head_position().y - one.global_position.y < 0.9)
	hit(one, 3.0, Zombie.Zone.BODY)
	await ticks(3)
	ok("and that is the end of them, and counts", one.dead and p.player.kills == kills + 1 and m.packs.size() == 1 and squad.fallen.is_empty())
	var two: Npc = squad.leader()
	hit(two, 20.0, Zombie.Zone.HEAD)
	ok("nobody survives that in the head", two.dead)
	# Out of many shot in the body, some live and some do not.
	var lived := 0
	for i in 60:
		lived += int(Wounds.new().survives(0.9, 6.5, Wounds.Part.CHEST, false, ""))
	ok("some who fall are only wounded", lived > 20 and lived < 55, lived)


func _check_wounded() -> void:
	put(town(OPEN.x, 66.0))
	await ticks(10)
	wall(OPEN.x - 3.0, 31.0, Vector3(3.0, 1.1, 0.5))
	wall(OPEN.x + 3.5, 31.0, Vector3(3.0, 2.4, 0.5))
	var squad := squad_at(36.0, [Role.RIFLEMAN, Role.SCOUT, Role.RIFLEMAN])
	var hurt: Npc = squad.members[1]
	known(squad)
	squad.tactics._help_wait = 0.0
	hurt.go_down()
	var start := hurt.global_position
	ok("somebody goes to one who is down", await while_hale(func() -> bool: return squad.tactics.helper != null, 4.0))
	var friend: Npc = squad.tactics.helper
	ok("takes hold of them", await while_hale(func() -> bool: return hurt.state == Npc.State.HELD and friend.hands, 12.0), [hurt.state, squad.tactics._help_left])
	var apart := 0.0
	var shots := friend.shots
	while hurt.state == Npc.State.HELD and squad.tactics.patient == hurt:
		hale()
		await get_tree().physics_frame
		apart = maxf(apart, friend.global_position.distance_to(hurt.global_position))
	ok("drags them out of the open and sees to them", hurt.is_up() and squad.members.has(hurt) and hurt.global_position.distance_to(start) > 1.5, "%.1f m, at most %.1f apart, state %d" % [hurt.global_position.distance_to(start), apart, hurt.state])
	ok("with no hand free to shoot", friend.shots == shots and apart < 2.0)
	ok("one who got up is not what they were", hurt.health < hurt.max_health * 0.6 and hurt.wounds.fell)
	# A leg that gives way again leaves them lying, and so does bleeding: nobody comes a second time.
	hurt.wounds.legs = hurt.max_health * 0.25
	hit(hurt, hurt.health * 0.7, Zombie.Zone.LEGS)
	squad.tactics._help_wait = 0.0
	ok("their legs can fail them again", hurt.is_lying() and not hurt.can_be_helped(), [hurt.health, hurt.wounds.legs])
	ok("but nobody goes to them a second time", not await while_hale(func() -> bool: return squad.tactics.patient == hurt, 6.0))
	hit(hurt, 30.0, Zombie.Zone.BODY)
	ok("and does not get up twice", hurt.dead)
	# Shot down themselves, they let go.
	tidy()
	squad = squad_at(36.0, [Role.RIFLEMAN, Role.SCOUT])
	known(squad)
	squad.tactics._help_wait = 0.0
	hurt = squad.members[0]
	hurt.go_down()
	await while_hale(func() -> bool: return hurt.state == Npc.State.HELD, 14.0)
	friend = squad.leader()
	hit(friend, 30.0, Zombie.Zone.HEAD)
	await ticks(30)
	ok("whoever was pulled lies there if the one who pulled is shot", friend.dead and hurt.state != Npc.State.HELD and not hurt.dead, hurt.state)
	# Nobody comes.
	tidy()
	put(town(OPEN.x, 120.0))
	squad = squad_at(36.0, [Role.RIFLEMAN])
	hurt = squad.leader()
	hurt.wounds.last_by = p.player
	hurt.go_down()
	hurt.wounds.down_for = Wounds.BLED_OUT - 2.0
	var kills: int = p.player.kills
	ok("with nobody left they bleed out, and it counts for whoever shot them", await until(func() -> bool: return hurt.dead, 5.0) and p.player.kills == kills + 1 and m.packs.size() == 1)


func _check_nerve() -> void:
	put(town(OPEN.x, 50.0))
	await ticks(10)
	var squad := squad_at(40.0, [Role.RIFLEMAN, Role.SCOUT, Role.RIFLEMAN])
	var last: Npc = squad.members[2]
	known(squad)
	var had := last.nerve.left
	hit(squad.members[0], 30.0, Zombie.Zone.HEAD)
	hit(squad.members[0], 30.0, Zombie.Zone.HEAD)
	ok("friends who fall wear on them", last.nerve.left < had - 0.3, [had, last.nerve.left])
	hit(last, 3.5, Zombie.Zone.BODY)
	last.nerve.left = 0.05
	var gave := false
	for i in 6:
		if last.state == Npc.State.YIELDS:
			break
		last.routed = false
		last.nerve.left = 0.05
		last._go = Vector3.INF
		await while_hale(func() -> bool: return last.state == Npc.State.YIELDS or last.routed, 2.0)
	gave = last.state == Npc.State.YIELDS
	ok("the last one, hurt and with a gun on them, gives up", gave, [last.state, last.routed])
	ok("and puts their pack down", m.packs.size() == 3 and last.gave_pack)
	var shots := last.shots
	last._kneel_left = 1.0
	ok("then gets up and runs, with nothing in hand", await until(func() -> bool: return last.is_up() and last.unarmed and last.routed, 4.0) and last.shots == shots)
	var gap := last.global_position.distance_to(p.player.global_position)
	ok("away from there", await until(func() -> bool: return not is_instance_valid(last) or last.global_position.distance_to(p.player.global_position) > gap + 10.0, 12.0))
	tidy()
	put(town(OPEN.x, 72.0))
	squad = squad_at(38.0, [Role.RIFLEMAN, Role.SCOUT])
	known(squad)
	var one: Npc = squad.leader()
	one.nerve.left = 0.05
	ok("from further off they run", await while_hale(func() -> bool: return one.routed, 2.0))
	gap = one.global_position.distance_to(p.player.global_position)
	ok("and get away from it", await while_hale(func() -> bool: return one.global_position.distance_to(p.player.global_position) > gap + 8.0, 10.0))
	ok("until they have collected themselves", await while_hale(func() -> bool: return not one.routed, 15.0) and one.nerve.left > 0.3)


func _check_quiet() -> void:
	put(town(OPEN.x, 74.0))
	p.player.set_meta(&"quiet_gun", true)
	await ticks(10)
	var squad := squad_at(34.0, [Role.RIFLEMAN, Role.SCOUT])
	var one: Npc = squad.leader()
	squad.startled(one, p.player.global_position)
	ok("hit from who knows where, they get down", squad.mood == Patrol.Mood.ALERT and squad.hides_for > 2.0 and not one.has_target())
	var off := squad.focus.distance_to(m.flat(p.player.global_position))
	ok("and only know which side it came from", off > 6.0, off)
	ok("they keep low", await until(func() -> bool: return one.crouched or one._go.is_finite(), 2.0))
	ok("and then go to see", await until(func() -> bool: return squad.hides_for <= 0.0 and not one.crouched, 8.0))


func _check_tend() -> void:
	put(town(OPEN.x, 130.0))
	var squad := squad_at(36.0, [Role.RIFLEMAN])
	var one: Npc = squad.leader()
	one.wounds.bleed = 0.12
	var had := one.health
	ok("one who bleeds binds it once it is quiet", await until(func() -> bool: return one.wounds.bleed == 0.0, 8.0) and one.health < had and one.is_up())


func _check_flank() -> void:
	put(town(OPEN.x, 66.0))
	await ticks(10)
	wall(OPEN.x + 2.0, 38.0, Vector3(3.0, 1.0, 0.5))
	wall(OPEN.x - 3.0, 36.0, Vector3(3.0, 1.0, 0.5))
	var squad := squad_at(33.0, [Role.RIFLEMAN, Role.SCOUT, Role.RIFLEMAN, Role.BREACHER])
	known(squad)
	var wide := 0.0
	var flanked := false
	var pushed := false
	for i in 60 * 24:
		hale()
		await get_tree().physics_frame
		var one: Node3D = squad.tactics.flanker
		pushed = pushed or squad.tactics.pusher != null
		if one:
			flanked = true
			var a: Vector3 = (one.global_position - p.player.global_position).slide(Vector3.UP)
			for other: Node3D in squad.members:
				if other != one:
					wide = maxf(wide, a.angle_to((other.global_position - p.player.global_position).slide(Vector3.UP)))
	ok("one goes round while the others shoot", flanked and wide > 0.7, "%.0f degrees" % rad_to_deg(wide))
	ok("and a breacher closes in", pushed)
	# Out of their sight, the place where that was is kept under fire.
	tidy()
	squad = squad_at(36.0, [Role.RIFLEMAN])
	var one: Npc = squad.leader()
	known(squad)
	await while_hale(func() -> bool: return one.shots > 0, 8.0)
	wall(OPEN.x, 64.5, Vector3(6.0, 3.0, 0.5))
	await ticks(20)
	var shots := one.shots
	ok("they shoot at where somebody went out of sight", await while_hale(func() -> bool: return one.shots > shots and not one.target_seen, 5.0))


func _check_told() -> void:
	put(town(OPEN.x, 110.0))
	await ticks(10)
	var squad := squad_at(40.0, [Role.RIFLEMAN, Role.SCOUT])
	var one: Npc = squad.leader()
	var mirror := m._make(4242, Role.RIFLEMAN, 0, one.global_position + Vector3(4, 0, 0), 0.0, true)
	one.go_down()
	mirror.accept(one.pack())
	ok("another game sees them on the ground", mirror.state == Npc.State.DOWN)
	one._to(Npc.State.HELD)
	mirror.accept(one.pack())
	ok("and dragged", mirror.state == Npc.State.HELD)
	one.mended()
	mirror.accept(one.pack())
	ok("and up again", mirror.is_up() and one.pack().size() == 10 and mirror.limps() == one.limps())
	var packs := m.packs.size()
	one.yield_now()
	mirror.accept(one.pack())
	mirror.accept(one.pack())
	ok("and on their knees, with one pack for each game", mirror.state == Npc.State.YIELDS and m.packs.size() == packs + 2)
	mirror.queue_free()
	# What a player's game says to have hit: with the round and the arm, or the way older ones say it.
	var two: Npc = squad.leader()
	m.land_hits(1, [[two.raider_id, 0.5, Zombie.Zone.BODY, AmmoTypes.code("ap") * 2 + 1]], p.player)
	ok("it is told which round, and that it was the arm", two.wounds.arm_left > 0.0 and two.wounds.bleed > 0.0)
	var had := two.health
	m.land_hits(1, [[two.raider_id, 0.5, Zombie.Zone.BODY], [two.raider_id, 0.5, 0, "x"], [two.raider_id, 0.5, 0, INF]], p.player)
	ok("the old way counts, and nonsense does not", absf(had - 0.5 - two.health) < 0.001)
	m.rounds_said(p.player, {"from": [0, "a", 2], "ends": 5})
	m.rounds_said(p.player, {"from": [0, 1, 2], "ends": [[1], "x", [NAN, 0, 0]]})
	ok("nor do rounds that make no sense", two.nerve.pin == 0.0)


## Milliseconds of thinking and moving, for three squads in a fight at once.
func _check_cost() -> void:
	put(town(OPEN.x, 66.0))
	await ticks(10)
	for i in 3:
		m.squads[i].members.clear()
		known(squad_at(28.0 + i * 5.0, [Role.RIFLEMAN, Role.SCOUT, Role.RIFLEMAN, Role.BREACHER], i))
	var spent := 0
	var worst := 0
	var all: Array = m.raiders.duplicate()
	for one: Npc in all:
		one.set_physics_process(false)
	for i in 400:
		hale()
		await get_tree().physics_frame
		var from := Time.get_ticks_usec()
		for one: Npc in all:
			if is_instance_valid(one):
				one._physics_process(1.0 / 60.0)
		var took := Time.get_ticks_usec() - from
		spent += took
		worst = maxi(worst, took)
	print("COST %d raiders: %.2f ms a tick, %.2f at worst" % [all.size(), spent / 400.0 / 1000.0, worst / 1000.0])
	ok("twelve of them in a fight are affordable", spent / 400.0 < 6000.0)
