extends "res://tools/qa_melee_combat.gd"
## The SIG Spear, VSS and KSG in the open world: what goes through a vest, how far a shot carries, and
## the KSG's two kinds of shell, played with real key presses.
## godot --headless --path godot res://tools/qa_guns_five.tscn -- --no-signin

const Stimuli := preload("res://scripts/world_stimuli.gd")
const Solver := preload("res://scripts/ballistics/penetration_solver.gd")


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	brawl = p.player.brawl
	p.player.camera_rig.set_first_person(true)
	await _check_vest()
	_check_noise()
	await _check_tubes()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func take(kind: String) -> void:
	p.player.give_weapon(kind)
	p.player.equip_weapon(kind)
	p.player.set_loot_rarity(kind, 0)
	await ticks(60)


## One shot into the chest of an armored one. Gives the share of its damage that went through.
func share(kind: String) -> float:
	clear_zombies()
	await take(kind)
	var zombie := dummy(6.0, 0, Variants.ARMORED)
	await ticks(4)
	zombie.health = 60.0
	zombie.hit_by = kind
	var full := 1.0
	return zombie.after_armor(full, Zombie.Zone.VEST) / full


func _check_vest() -> void:
	await field()
	var spear := await share("mcx_spear")
	var m4 := await share("m4")
	ok("a vest stops most of an M4 round", m4 < 0.8, m4)
	ok("and nothing of the Spear's", spear == 1.0, spear)
	ok("the Spear goes through cover like the big rifles", Solver.caliber_of("mcx_spear") == Solver.Caliber.SNIPER_HIGH_CAL, Solver.caliber_of("mcx_spear"))
	ok("the M4 does not", Solver.caliber_of("m4") == Solver.Caliber.ASSAULT_RIFLE)
	spear = await _shoot("mcx_spear")
	m4 = await _shoot("m4")
	ok("fired, it takes its full damage through the vest", spear >= float(Weapons.spec("mcx_spear")["damage"]) * 0.99, spear)
	ok("fired, the M4 does not", m4 > 0.0 and m4 < float(Weapons.spec("m4")["damage"]) * 0.8, m4)


## Really fired, at the chest. Spread can carry one round off the vest, so a miss of the vest is shot again.
func _shoot(kind: String) -> float:
	await field()
	await take(kind)
	var zombie := dummy(5.0, 0, Variants.ARMORED)
	await ticks(4)
	Input.action_press("weapon_aim")
	await ticks(40)
	face(Vector3.RIGHT)
	p.player.camera_rig.pitch = -0.09
	await ticks(3)
	var dealt := -1.0
	for _shot in 8:
		if not is_instance_valid(zombie):
			break
		zombie.health = 60.0
		Input.action_press("attack")
		await ticks(2)
		Input.action_release("attack")
		await ticks(6)
		if not is_instance_valid(zombie):
			dealt = -1.0
			break
		dealt = 60.0 - zombie.health
		if p.player._picked_zone == Zombie.Zone.VEST:
			break
		await ticks(8)
	Input.action_release("weapon_aim")
	await ticks(20)
	return dealt


func _check_noise() -> void:
	var vss := Stimuli.gun_radius("vss", WeaponBuild.suppressed("vss"))
	ok("the VSS is silenced as it is", WeaponBuild.suppressed("vss") and WeaponBuild.flash_scale("vss") < 0.3)
	ok("it is heard no farther than 10 m", vss <= 10.0, vss)
	for kind: String in WeaponBuild.SILENCED:
		ok("nothing of the silencer of the %s is lost with no muzzle part" % kind, WeaponBuild.hush(kind) <= 1.001, WeaponBuild.hush(kind))
	for kind in Weapons.ORDER:
		if kind != "" and not Weapons.is_melee(kind) and kind not in ["vss", "crossbow", "bow", "chainsaw", "flamethrower"]:
			ok("quieter than the %s" % kind, vss < Stimuli.gun_radius(kind, kind in WeaponBuild.SILENCED))


func tap_reload() -> void:
	Input.action_press("reload")
	var press := InputEventAction.new()
	press.action = "reload"
	press.pressed = true
	p.player._unhandled_input(press)
	await ticks(2)
	Input.action_release("reload")
	await ticks(2)


func _check_tubes() -> void:
	await field()
	await take("ksg")
	var me: Node3D = p.player
	var sent := []
	me.net_shot.connect(func(_from: Vector3, ends: Array) -> void: sent.append(ends.size()))
	ok("it holds fourteen and starts on buckshot", me._mag() == 14 and not me.slugs and int(me.loaded_gun()["pellets"]) == 9, [me._mag(), me.slugs])
	me._ammo["ksg"]["mag"] = 10
	Input.action_press("weapon_aim")
	await ticks(30)
	await tap_reload()
	ok("reload while aiming changes to slugs", me.slugs and not me._reloading and int(me.loaded_gun()["pellets"]) == 1, [me.slugs, me._reloading])
	ok("and costs a moment", me._fire_cd > 0.1, me._fire_cd)
	ok("a slug reaches farther and wanders less", float(me.loaded_gun()["range"]) > 50.0 and me.reticle_spread() < 0.02, [me.loaded_gun()["range"], me.reticle_spread()])
	ok("nothing of its plain numbers has changed", int(Weapons.spec("ksg")["pellets"]) == 9)
	await ticks(40)
	Input.action_press("attack")
	await ticks(2)
	Input.action_release("attack")
	await ticks(80)
	ok("a slug is one shot", sent == [1] and me._mag() == 9, [sent, me._mag()])
	await tap_reload()
	await ticks(40)
	Input.action_press("attack")
	await ticks(2)
	Input.action_release("attack")
	await ticks(80)
	ok("back on buckshot it is nine", sent == [1, 9] and not me.slugs, [sent, me.slugs])
	me._ammo["ksg"]["mag"] = 0
	await tap_reload()
	ok("empty, reload while aiming loads it", me._reloading and not me.slugs, [me._reloading, me.slugs])
	Input.action_release("weapon_aim")
	await ticks(int(me.reload_time() * 60.0) + 30)
	ok("and it takes all fourteen", me._mag() == 14, me._mag())
	me._ammo["ksg"]["mag"] = 12
	await tap_reload()
	ok("not aimed, reload loads as ever", me._reloading and not me.slugs)
	await ticks(200)
	await take("mossberg")
	Input.action_press("weapon_aim")
	await ticks(20)
	me._ammo["mossberg"]["mag"] = 3
	await tap_reload()
	ok("another shotgun just reloads while aimed", me._reloading and not me.slugs)
	Input.action_release("weapon_aim")
