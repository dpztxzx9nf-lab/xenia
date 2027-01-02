extends "res://tools/qa_open_world.gd"
## How firing, hitting and being hit feel, with the real player, zombies and raiders of the open
## world: hit marks and their cues, the damage arc, recoil and its return, brass and flash, and
## how bodies take a round. Nothing here may change what a shot does.
## godot --headless --path godot res://tools/qa_gunplay_feel.tscn -- --no-signin

const GunFeel := preload("res://scripts/gun_feel.gd")
const Hud := preload("res://scripts/combat_hud.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Raider := preload("res://scripts/raiders/raider_npc.gd")
const Patrol := preload("res://scripts/raiders/raider_patrol.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const ViewPunch := preload("res://scripts/view_punch.gd")
const HitLean := preload("res://scripts/hit_lean.gd")
const SPOT := Vector2(4.0, 80.0)  # A clear stretch of Main Street, well outside the camp.


## Stands in for the player's gun audio and writes down what it was asked for.
class Ear extends Node:
	var cues: Array[String] = []

	func play_cue(cue: String) -> void:
		cues.append(cue)

	func play_shot(_kind: String, _quiet := false, _loud := false, _hush := 1.0) -> void:
		pass

	func ready_weapon(_kind: String) -> void:
		pass

	func follow_reload(_kind: String, _before: float, _after: float, _dry: bool, _rounds: int = 0) -> void:
		pass

	func play_dry() -> void:
		pass

	func set_saw(_state: String) -> void:
		pass


var hud: Hud
var rig: Node3D
var ear := Ear.new()
var next_id := 9700


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	clear_all()
	for squad: Patrol in p.get_node("Raiders").squads:
		squad.rest = 9999.0
	# Nor do others come along, draw the infected away or shoot them.
	p.get_node("Raiders").process_mode = Node.PROCESS_MODE_DISABLED
	hud = p.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node is Hud)[0]
	rig = p.player.camera_rig
	add_child(ear)
	p.player._audio = ear
	Settings._current["reduced_flashes"] = false
	Settings._current["shake"] = 1.0
	await tidy()
	await _check_marks()
	await _check_arcs()
	await _check_attackers()
	await _check_recoil()
	await _check_view_model()
	await _check_brass_and_flash()
	await _check_zombies()
	await _check_grabs()
	p.get_node("Raiders").process_mode = Node.PROCESS_MODE_INHERIT
	await _check_raiders()
	print("%s  qa_gunplay_feel fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func tidy() -> void:
	for zombie: Node in p._zombies.values():
		p._retire(zombie)
	p._zombies.clear()
	put(town(SPOT.x, SPOT.y))
	p.player.health = 100.0
	p.player.armor = 0.0
	p.player.world_shield = 0.0
	hud._arcs.clear()
	await ticks(4)


func frame() -> void:
	await get_tree().physics_frame
	await get_tree().process_frame


func infected(z: float, x := 0.0, mirror := false) -> Zombie:
	next_id += 1
	p._packs[0].left += 1
	var made: Zombie = p._make_zombie(next_id, p.zone.to_global(town(SPOT.x + x, SPOT.y + z, 0.1)), mirror, 0, false, 0)
	made.health = 500.0
	made.full_health = 500.0
	made.chase_speed = 0.01
	return made


## The camera's own sum for bringing a spot to the middle of the screen.
func aim_at(spot: Vector3) -> void:
	var turn: Vector2 = rig._turn_towards(spot, true)
	rig.yaw = wrapf(rig.yaw + turn.x, -PI, PI)
	rig.pitch += turn.y


# The marks

func _check_marks() -> void:
	var who: CharacterBody3D = p.player
	ok("one hit HUD, so no number is drawn twice", p.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node is Hud).size() == 1)
	who.equip_weapon("m4")
	rig.set_first_person(true)
	var z := infected(-6.0)
	await ticks(12)
	ear.cues.clear()
	aim_at(z.humanoid.chest_position())
	await frame()
	aim_at(z.humanoid.chest_position())
	await frame()
	aim_at(z.humanoid.chest_position())
	rig._apply()
	var hits: int = who.hits_marked
	who._shoot(Weapons.spec("m4"))
	await frame()
	ok("a real round to the body shows one white number, by the body", who.hits_marked == hits + 1 and hud._numbers.size() == 1 and hud._numbers[0].tint == Color.WHITE and hud.visible \
			and (hud._numbers[0].at + who.world_shift).distance_to(z.aim_center()) < 0.8, hud._numbers)
	ok("with the plain cue", ear.cues == ["hit"], ear.cues)
	await get_tree().create_timer(Hud.NUMBER_TIME + 0.1).timeout
	ok("and it is gone in a moment", hud._numbers.is_empty())
	ear.cues.clear()
	rig.clear_recoil()
	z.velocity = Vector3.ZERO
	aim_at(z.humanoid.head_position())
	await frame()
	aim_at(z.humanoid.head_position())
	await frame()
	aim_at(z.humanoid.head_position())
	rig._apply()
	who._shoot(Weapons.spec("m4"))
	await frame()
	ok("a real round to the head shows a gold one", hud._numbers.size() == 1 and hud._numbers[0].tint == Hud.HEAD_TINT and who.hit_was_head, hud._numbers)
	ok("with a cue of its own", ear.cues == ["headshot"], ear.cues)
	var plain: AudioStreamWAV = load("res://audio/soundscape/mark_hit_1.wav")
	var crack: AudioStreamWAV = load("res://audio/soundscape/mark_headshot_1.wav")
	ok("that is another sound, and a longer one", crack.data != plain.data and crack.get_length() > plain.get_length() * 2.0, "%.2f s and %.2f s" % [plain.get_length(), crack.get_length()])
	z.health = 0.01
	ear.cues.clear()
	var kills: int = who.kills_marked
	var dealt: float = who._hurt_combat_target(z, 5.0, Zombie.Zone.HEAD)
	who._mark_hit(Zombie.Zone.HEAD, dealt)
	await frame()
	ok("a kill is counted once, and its damage joins the same number", who.kills_marked == kills + 1 and z.dead and hud._numbers.size() == 1 and hud._numbers[0].sum > dealt, hud._numbers)
	ok("and is heard as one", ear.cues == ["headshot", "kill"], ear.cues)
	await get_tree().create_timer(Hud.NUMBER_TIME + 0.1).timeout
	ok("and nothing is left on the screen", hud._numbers.is_empty())


# Where damage came from

func _check_arcs() -> void:
	await tidy()
	var who: CharacterBody3D = p.player
	var camera := get_viewport().get_camera_3d()
	var ahead := (-camera.global_basis.z).slide(Vector3.UP).normalized()
	var right := ahead.cross(Vector3.UP)
	for row: Array in [["ahead", ahead, 0.0], ["the right", right, 90.0], ["behind", -ahead, 180.0], ["the left", -right, -90.0], ["ahead and right", (ahead + right).normalized(), 45.0]]:
		hud._arcs.clear()
		who.note_attacker(who.global_position + row[1] * 8.0)
		who.take_damage(3.0)
		var at := rad_to_deg(hud._arc_bearing(hud._arcs[0])) if hud._arcs.size() == 1 else INF
		ok("a hit from %s points there" % row[0], absf(angle_difference(deg_to_rad(at), deg_to_rad(row[2]))) < 0.05, "%.0f degrees" % at)
	var arc: Dictionary = hud._arcs[0]
	var was: float = hud._arc_bearing(arc)
	rig.yaw += 0.5
	rig._apply()
	ok("it holds its place in the world as the view turns", absf(angle_difference(hud._arc_bearing(arc), was + 0.5)) < 0.05)
	rig.yaw -= 0.5
	rig._apply()
	who.shift_world(Vector3(300, 0, -120))
	ok("and as the world moves its origin", absf(angle_difference(hud._arc_bearing(arc), was)) < 0.01)
	who.shift_world(Vector3(-300, 0, 120))
	var smooth := true
	var last := 1.0
	for i in range(6, int(Hud.ARC_TIME * 60.0) + 1):
		var now := Hud.arc_strength(i / 60.0, 0.5)
		smooth = smooth and now <= last and (i == 6 or last - now < 0.05)
		last = now
	ok("it fades evenly, with no jump", smooth and last < 0.01 and Hud.arc_strength(0.05, 1.0) < 0.95)
	hud._arcs.clear()
	who.health = 100.0
	who.world_shield = 20.0
	who.note_attacker(who.global_position + right * 8.0)
	who.take_damage(5.0)
	ok("a hit the shield takes still shows where from", hud._arcs.size() == 1 and who.health == 100.0 and who.world_shield == 15.0)
	who.world_shield = 0.0
	await get_tree().create_timer(Hud.ARC_TIME + 0.15).timeout
	ok("and every arc is gone in the end", hud._arcs.is_empty())


## The way damage really travels in the open world, from each attacker to the arc.
func _check_attackers() -> void:
	await tidy()
	var who: CharacterBody3D = p.player
	var z := infected(0.0, 1.1)
	z.player = who
	var bitten := false
	for i in 240:
		await get_tree().physics_frame
		if not hud._arcs.is_empty():
			bitten = true
			break
	ok("a zombie's own blow raises an arc at that zombie", bitten and who.health < 100.0 and absf(angle_difference(hud._arc_bearing(hud._arcs[0]), hud.bearing_to(z.global_position))) < 0.15, "%.0f health" % who.health)
	# A guest or a dedicated server only hears of the damage.
	await tidy()
	var near := infected(-1.0, 0.0, true)
	var striker := infected(0.0, 1.9, true)
	await ticks(2)
	striker.humanoid.attack()
	who._attacker_ms = -10000  # The bite before this counts no more, however fast the test runs.
	who.take_damage(4.0)
	ok("damage without a source is laid to the one that strikes, not the closest", hud._arcs.size() == 1 and near.global_position.distance_to(who.global_position) < striker.global_position.distance_to(who.global_position) and absf(angle_difference(hud._arc_bearing(hud._arcs[0]), hud.bearing_to(striker.global_position))) < 0.05)
	await tidy()
	var raider := await _raider(-9.0)
	who.health = 100.0
	var chest: Vector3 = who.global_position + Vector3.UP * 1.2
	var from: Vector3 = raider.global_position + Vector3.UP * 1.3
	p.get_node("Raiders").trace(raider, from, (chest - from).normalized(), 60.0)
	ok("a raider's own round raises an arc at that raider", who.health < 100.0 and hud._arcs.size() == 1 and absf(angle_difference(hud._arc_bearing(hud._arcs[0]), hud.bearing_to(raider.global_position))) < 0.05, "%.1f health" % who.health)
	_send_home(raider)


# Recoil

func _check_recoil() -> void:
	await tidy()
	var who: CharacterBody3D = p.player
	for eyes: bool in [true, false]:
		rig.set_first_person(eyes)
		await ticks(20)
		var view := "first person" if eyes else "third person"
		for gun: String in ["m4", "mossberg", "glock", "cal50"]:
			who.equip_weapon(gun)
			await ticks(3)
			rig.clear_recoil()
			var kick := float(Weapons.spec(gun)["recoil"])
			var wide: float = rig._framing.y
			who._apply_kick(Weapons.spec(gun))
			ok("%s, %s: the whole kick arrives, no more" % [gun, view], is_equal_approx(rig._recoil_due.x, kick * WeaponBuild.recoil_scale(gun) * who.loot_recoil_scale() * SkillTrees.modifier("recoil_mult") * GunFeel.step(gun, 0.0).x))
			var climb := 0.0
			var punch := 0.0
			var back := 0.0
			for i in 12:
				await get_tree().physics_frame
				climb = maxf(climb, rig._recoil_pitch)
				punch = maxf(punch, rig.camera.fov - rig._framing.y)
				back = maxf(back, rig._punch.back())
			ok("%s, %s: it climbs and the view jumps a little" % [gun, view], climb > kick * 0.5 and climb <= kick and punch > 0.1 and punch < 3.0 and back < 0.05, "%.3f of %.3f rad, %.2f degrees of %.0f" % [climb, kick, punch, wide])
			await ticks(75)
			ok("%s, %s: and it comes back to rest by itself" % [gun, view], absf(rig._recoil_pitch) < climb * 0.06 and absf(rig._recoil_yaw) < 0.003 and absf(rig.camera.fov - rig._framing.y) < 0.01, "%.4f rad left" % rig._recoil_pitch)
	# The punch is a picture. The line that a shot follows must not know of it.
	rig.clear_recoil()
	rig._apply()
	var from: Vector3 = rig.camera.global_position
	var way: Vector3 = -rig.camera.global_basis.z
	rig._punch.strike(0.1, 1.0)
	rig._punch.advance(0.03)
	rig._apply()
	var gone: Vector3 = rig.camera.global_position - from
	ok("the punch never moves the aim", (-rig.camera.global_basis.z).cross(way).length() < 0.0001 and gone.slide(way).length() < 0.001 and gone.dot(-way) > 0.005, "%.1f cm straight back, %.2f mm aside, %.6f rad" % [gone.dot(-way) * 100.0, gone.slide(way).length() * 1000.0, (-rig.camera.global_basis.z).cross(way).length()])
	Settings._current["shake"] = 0.0
	ok("no shake means no punch", is_equal_approx(rig._punched_fov(), rig._framing.y), [rig._punched_fov(), rig._framing.y, Settings.get_value("shake")])
	Settings._current["shake"] = 1.0
	var ends: Array[float] = []
	for rate: float in [30.0, 60.0, 144.0]:
		var one := ViewPunch.new()
		one.strike(0.05, 1.0)
		for i in roundi(rate * 0.1):
			one.advance(1.0 / rate)
		ends.append(one.fov(80.0))
	ok("it runs the same at any tick rate", absf(ends[0] - ends[1]) < 0.03 and absf(ends[1] - ends[2]) < 0.03, ends)
	rig.clear_recoil()


func _check_view_model() -> void:
	var who: CharacterBody3D = p.player
	rig.set_first_person(true)
	for gun: String in ["m4", "mossberg", "glock"]:
		who.equip_weapon(gun)
		await ticks(50)
		var model: Node3D = rig._view_preview._model
		await get_tree().process_frame
		var rest := model.position
		var level := model.rotation.z
		who._shoot(Weapons.spec(gun))
		var back := 0.0
		var rise := 0.0
		for i in 14:
			await frame()
			back = maxf(back, model.position.z - rest.z)
			rise = maxf(rise, absf(model.rotation.z - level))
		await ticks(80)
		var left := absf(model.position.z - rest.z)
		ok(gun + " is driven back in the hands and returns", back > 0.008 and rise > 0.01 and left < back * 0.25, "%.0f mm, then %.0f mm" % [back * 1000.0, left * 1000.0])


func _check_brass_and_flash() -> void:
	var who: CharacterBody3D = p.player
	var timed := true
	var lit := true
	var odd: Array[String] = []
	for gun: String in Weapons.DEFS:
		var spec := Weapons.spec(gun)
		if bool(spec.get("casing", false)):
			var wait := WeaponHandling.eject_delay(gun)
			var open: Dictionary = WeaponHandling.cycle(gun, wait)
			if wait <= 0.0 or wait >= Weapons.cycle_time(gun) or float(open["action"]) < 0.5 or not WeaponHandling.PORTS.has(gun):
				timed = false
				odd.append(gun)
		if float(spec.get("flash", 0.0)) > 0.0 and WeaponHandling.flash_size(gun) < 0.1:
			lit = false
			odd.append(gun)
	ok("every case leaves through an open action, before the next shot", timed, odd)
	ok("every gun that burns powder has a flash", lit, odd)
	who.equip_weapon("m4")
	await ticks(50)
	for shell: Node3D in who._casings:
		shell.put_away()
	var shown := func() -> int: return who._casings.filter(func(shell: Node3D) -> bool: return shell.visible).size()
	who._shoot(Weapons.spec("m4"))
	var at_once: int = shown.call()
	var flashed := false
	for i in 4:
		await frame()
		flashed = flashed or who._visual_shots.flash.visible
	ok("one shot throws one case, a moment after the trigger", at_once == 0 and shown.call() == 1, [at_once, shown.call()])
	ok("and lights the muzzle", flashed)
	await ticks(12)
	ok("for no longer than a blink", not who._visual_shots.flash.visible)


# Bodies

func _check_zombies() -> void:
	rig.set_first_person(false)
	await tidy()
	# From ahead, behind and either side, the chest goes the way the round went.
	var z := infected(-7.0, 0.0, true)
	await ticks(20)
	for row: Array in [["ahead", -z.global_basis.z], ["behind", z.global_basis.z], ["its right", z.global_basis.x], ["its left", -z.global_basis.x]]:
		await ticks(45)
		z.hit_by = "m4"
		z.hit_from = z.global_position + row[1] * 5.0
		var rest: Vector3 = z.humanoid.head_position()
		z.show_hit(Zombie.Zone.BODY)
		var most := 0.0
		for i in 9:
			await frame()
			most = maxf(most, (z.humanoid.head_position() - rest).dot(-row[1]))
		ok("a zombie hit from %s rocks the other way" % row[0], most > 0.015 and most < 0.45, "%.0f mm" % (most * 1000.0))
	await tidy()
	z = infected(-7.0)
	await ticks(12)
	z.hit_by = "m4"
	z.hit_from = z.global_position + Vector3.RIGHT * 5.0
	z.velocity = Vector3.ZERO
	z.take_hit(0.1, Zombie.Zone.BODY)
	var push := z.velocity.slide(Vector3.UP)
	ok("a round shoves it straight away from the shooter", push.normalized().dot(Vector3.LEFT) > 0.99 and push.length() > 1.0 and push.length() <= float(Zombie.SHOVES["rifle"]["most"]), "%.1f m/s" % push.length())
	# Even the lightest round staggers with a headshot, but cannot hold it there.
	await ticks(60)
	z.hit_by = "glock"
	z._stunned = 0.0
	z.take_hit(0.1, Zombie.Zone.BODY)
	ok("a pistol round to the body does not stop it", z._stunned == 0.0)
	z.take_hit(0.1, Zombie.Zone.HEAD)
	ok("one to the head staggers it for a moment", is_equal_approx(z._stunned, Zombie.REEL) and z.humanoid._stumble > 0.9 and z.humanoid._snap_speed.length() > 5.0, "%.2f s" % z._stunned)
	var held := 0
	for i in 60:
		if i % 6 == 0:
			z.take_hit(0.1, Zombie.Zone.HEAD)
		await get_tree().physics_frame
		held += int(z._stunned > 0.0)
	ok("a stream of them does not freeze it", held < 25, "%d of 60 ticks" % held)
	var took := 0.1 * (11.0 + 2.0 * Zombie.FLESH_TAKES)
	ok("and it takes the damage it always did, and a little less to the body", is_equal_approx(z.full_health, 500.0) and is_equal_approx(z.health, 500.0 - took), z.health)
	var heavy := infected(-7.0, 2.0)
	heavy.kind = Zombie.Kind.BRUTE
	heavy.hit_by = "glock"
	heavy.take_hit(0.1, Zombie.Zone.HEAD)
	ok("a brute takes it standing", heavy._stunned == 0.0)


# How far the player gets on foot in this many steps.
func _walks(count: int) -> float:
	var from: Vector3 = p.player.global_position
	Input.action_press("move_forward")
	await ticks(count)
	Input.action_release("move_forward")
	return (p.player.global_position - from).slide(Vector3.UP).length()


# One comes up from behind, and takes hold.
func _gripped() -> Zombie:
	p.player.remove_meta(&"gripped_again")
	p.player.health = 100.0
	var z := infected(-1.2)
	z.chase_speed = 2.0
	z.born_as = 0
	z._take_hold.call_deferred()
	z.player = p.player
	z.wits = null
	await ticks(6)
	return z


func _check_grabs() -> void:
	await tidy()
	p.player.armor = 0.0
	rig.set_first_person(true)
	var free := await _walks(30)
	await tidy()
	var z := await _gripped()
	ok("one in the real game has hold of the player", z.grips() and p.player.is_gripped())
	await ticks(20)
	ok("who sees it and not through it", p.player._near_fade < 0.5, p.player._near_fade)
	var held := await _walks(30)
	ok("and hardly gets away from it", held < free * 0.62 and held > free * 0.15, "%.2f of %.2f m" % [held, free])
	await ticks(50)
	ok("it bites", p.player.health < 100.0, p.player.health)
	z.hit_by = "glock"
	z.take_hit(999.0, Zombie.Zone.HEAD)
	await ticks(40)
	ok("once it is dead nothing holds the player any more", not p.player.is_gripped() and p.player._near_fade == 1.0)
	# The same as another game runs it.
	await tidy()
	z = infected(-0.9, 0.0, true)
	z.show_state(z.pack_state() | Zombie.Variants.GRIPS)
	await ticks(5)
	ok("one that has somebody else leaves the player alone, however near", not p.player.is_gripped())
	z.show_held(p.player)
	await ticks(5)
	ok("one that another game runs holds the player too", p.player.is_gripped())
	z.show_state(z.pack_state() & ~Zombie.Variants.GRIPS)
	await ticks(6)
	ok("until that game says that it let go", not p.player.is_gripped())
	rig.set_first_person(false)
	await tidy()


func _raider(z: float) -> Raider:
	var manager: Node3D = p.get_node("Raiders")
	var squad: Patrol = manager.squads[0]
	squad.roles.assign([Meshes.Role.RIFLEMAN])
	squad.numbers.assign([0])
	squad.calm()
	var at: Vector2 = manager.flat(p.zone.to_global(town(SPOT.x, SPOT.y + z)))
	squad.points.assign([at + Vector2(0, -40.0), at + Vector2(0, -60.0)])
	squad.leg = 0
	squad.step = 1
	squad.spot = at
	manager.bring(squad)
	squad.stops.clear()
	var made: Raider = squad.leader()
	await ticks(6)
	return made


func _send_home(raider: Raider) -> void:
	var manager: Node3D = p.get_node("Raiders")
	manager._put_away(raider.squad)
	manager.squads[0].roles.clear()
	manager.squads[0].rest = 9999.0


func _check_raiders() -> void:
	await tidy()
	var raider := await _raider(-9.0)
	raider.set_replica(true)
	await ticks(4)
	var up := func() -> Vector3: return raider.humanoid.global_basis.y.normalized()
	for row: Array in [["ahead", -raider.global_basis.z], ["behind", raider.global_basis.z], ["the side", raider.global_basis.x]]:
		raider.hit_from = raider.global_position + row[1] * 6.0
		raider.show_hit(Zombie.Zone.BODY)
		var most := 0.0
		for i in 14:
			await get_tree().physics_frame
			most = maxf(most, up.call().dot(-row[1]))
		await ticks(50)
		ok("a raider hit from %s tips the other way and recovers" % row[0], most > 0.05 and most < 0.13 and up.call().dot(Vector3.UP) > 0.9999, "%.1f degrees" % rad_to_deg(asin(most)))
	var lean := HitLean.new()
	var far := 0.0
	for i in 60:
		lean.strike(Vector3.BACK, true)
		lean.advance(1.0 / 60.0)
		far = maxf(far, lean.turn().y.angle_to(Vector3.UP))
	ok("no burst can fold one over", far <= HitLean.MOST + 0.001, "%.1f degrees" % rad_to_deg(far))
	raider.show_hit(Zombie.Zone.HEAD)
	await ticks(3)
	raider.die()
	ok("one who falls lies straight", raider.humanoid.basis.is_equal_approx(raider._upright))
	_send_home(raider)
