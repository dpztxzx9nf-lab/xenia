extends "res://tools/qa_open_world.gd"
## Weapon blueprints and the mods built from them, played alone in the open world: finding,
## buying and keeping them, the bench, and what each does to a zombie, a gun and its model.
## godot --headless --path godot res://tools/qa_weapon_blueprints_mods.tscn -- --no-signin
## Add --part=finds, bench, melee, guns, models or save to run one part of it.

const Ground := preload("res://tools/loot_on_ground.gd")
const System := preload("res://scripts/weapon_mods/weapon_mod_system.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Save := preload("res://scripts/weapon_mods/weapon_mod_save.gd")
const Meshes := preload("res://scripts/weapon_mods/weapon_mod_meshes.gd")
const Sounds := preload("res://scripts/weapon_mods/weapon_mod_sounds.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Melee := preload("res://scripts/melee.gd")

const SAVE := "user://qa_weapon_mods.json"
const GLOW := 1.2
const OPEN := Vector2(4.0, 40.0)  # A clear stretch of Main Street, well outside the camp.
const FAST := 3  # Times real time. Each physics step stays as long as it is in the game.
const HAND: Array[String] = ["combat_knife", "camp_hatchet", "crowbar", "baseball_bat", "iron_club", "machete", "fire_axe"]

var m: System
var next_id := 9300


func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 60 * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	seed(7)
	_wipe()
	Save.path = SAVE
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	m = p.get_node_or_null("WeaponMods")
	ok("the open world has its weapon mods", m != null)
	if m:
		clear_all()
		p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
		await ticks(20)
		for part: Array in [["finds", _check_finds], ["bench", _check_bench], ["melee", _check_melee], ["guns", _check_guns], ["models", _check_models], ["save", _check_save]]:
			if _part(part[0]):
				_forget()
				await part[1].call()
				clear_all()
		p.free()
		ok("the mods stay behind in the open world", Registry.fitted.is_empty() and WeaponBuild.mag_size("m4", 30) == 30, Registry.fitted)
	_wipe()
	print("%s  qa_weapon_blueprints_mods fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func _wipe() -> void:
	for file: String in [SAVE, SAVE + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


## Back to knowing nothing.
func _forget() -> void:
	m.unlocked.clear()
	m.crafted = {}
	m.equipped = {}
	m._show()
	m.save()
	for wounds: Dictionary in [m._burning, m._bleeding, m._shocked, m._snagged]:
		wounds.clear()
	p.trading.hardware = 0
	p.trading.scrap = 0


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		p.player.health = 100.0  # They do hit back.
		await get_tree().physics_frame
	return what.call()


## Know it, build it and wear it, whatever it costs.
func give(kind: String, id: String) -> bool:
	p.trading.hardware = 9999
	p.trading.scrap = 9999
	m.unlock(id)
	return m.fit(kind, id) if m.built(kind, id) else m.craft(kind, id)


func street(x := 0.0, z := 0.0, up := 0.05) -> Vector3:
	return p.zone.to_global(town(OPEN.x + x, OPEN.y + z, up))


func zombie(at: Vector3, kind := 0) -> CharacterBody3D:
	next_id += 1
	p._packs[0].left += 1
	var made: CharacterBody3D = p._make_zombie(next_id, at, false, kind, false, 0)
	made.health = 500.0
	made.full_health = 500.0
	return made


## A real swing of what is in hand, at someone put right in front.
func hit(target: CharacterBody3D, smash := false) -> void:
	target.global_position = p.player.global_position + Vector3.FORWARD * 1.3
	target.velocity = Vector3.ZERO
	target._stunned = 0.0
	face(Vector3.FORWARD)
	p.player.camera_rig.pitch = -0.1
	p.player.brawl.stamina = 100.0
	p.player._fire_cd = 0.0
	await until(func() -> bool: return p.player.brawl.stamina >= 99.0 and p.player._strike_in < 0.0, 1.0)
	target.global_position = p.player.global_position + Vector3.FORWARD * 1.3
	if smash:
		p.player.brawl.charge = 1.0
		p.player.brawl._release()
	else:
		p.player.brawl._light()
	await until(func() -> bool: return p.player._strike_in < 0.0, 2.0)


# Finding them

func _check_finds() -> void:
	var laid := System.FINDS.map(func(row: Array) -> String: return row[3])
	laid.sort()
	var all: Array = Registry.ORDER.duplicate()
	all.sort()
	ok("there are six blueprints, and one place for each", Registry.ORDER.size() == 6 and laid == all, laid)
	ok("three for hand weapons and three for guns", Registry.for_weapon("crowbar").size() == 3 and Registry.for_weapon("m4").size() == 3)
	ok("nothing is known at first", m.unlocked.is_empty() and not m.knows(Registry.COIL))
	for row: Array in System.FINDS:
		var id: String = row[3]
		var at := m.find_at(row)
		put(at + Vector3(3.0, 0.2, 0.0))
		await until(func() -> bool: return m.pickups.any(func(one: Variant) -> bool: return is_instance_valid(one) and one.id == id), 3.0)
		var lying: Variant = null
		for one in m.pickups:
			if is_instance_valid(one) and one.id == id:
				lying = one
		ok("%s lies at %s" % [Registry.label_of(id), row[0]], lying != null)
		if lying == null:
			continue
		var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
		var ball := PhysicsShapeQueryParameters3D.new()
		var round_shape := SphereShape3D.new()
		round_shape.radius = 0.32
		ball.shape = round_shape
		ball.transform.origin = m.to_global(lying._to)
		ball.exclude = [p.player.get_rid()]
		var inside := space.intersect_shape(ball, 4).map(func(met: Dictionary) -> String: return str(met["collider"]))
		ok("  in the open, on the floor", inside.is_empty() and absf(lying._to.y - at.y) < 1.2, [inside, lying._to.y - at.y])
		var trim: ShaderMaterial = lying.find_child("Trim", true, false).material_override
		ok("  a %s with a glowing band" % ("rolled tube" if Registry.SPECS[id]["melee"] else "folder"),
			lying.find_child("Tube" if Registry.SPECS[id]["melee"] else "Folder", true, false) != null and trim.get_shader_parameter("emission_energy_multiplier") > GLOW)
		await until(func() -> bool: return lying.met, 3.0)  # Seen from further off first.
		put(m.to_global(lying._to) - Vector3.UP * 0.5)
		p.player.global_position = m.to_global(lying._to) - Vector3.UP * 0.55
		ok("  walking up to it unlocks it", await until(func() -> bool: return m.knows(id), 2.0), m.unlocked)
	ok("the screen says what was found", m.hud.banner_text().begins_with("BLUEPRINT FOUND"), m.hud.banner_text())
	ok("a second copy is worth nothing", not m.unlock(Registry.COIL) and m.unlocked.size() == 6)
	var known: Array = m.unlocked.duplicate()
	m.unlocked.clear()
	m.restore()
	ok("what was found is there after a reload", m.unlocked.size() == 6 and known.all(m.knows), m.unlocked)
	# Out of the containers.
	_forget()
	var tries := 0
	for i in 4000:
		tries += int(m.roll("locker") != "")
	ok("a locker holds one now and then", tries > 400 and tries < 720, tries / 4000.0)
	var box: Node3D = p.no_fake.containers[0]
	var before: float = m.dice.randf()
	var found := ""
	for number in 400:
		m.dice.seed = number
		if m.roll("locker") != "":
			m.dice.seed = number
			found = "seed %d" % number
			break
	put(p.zone.to_global(box.spot) + Vector3(0, 0.3, 1.8))
	await until(func() -> bool: return box.grounded, 4.0)
	m.dice.seed = int(found.trim_prefix("seed "))
	p.no_fake.search(box)
	ok("and it comes out of the door", box.kind == 0 and m.pickups.any(func(one: Variant) -> bool: return is_instance_valid(one) and one.age < 0.1), [found, before])
	for one in m.pickups:
		if is_instance_valid(one):
			one.queue_free()
	for id in Registry.ORDER:
		m.unlock(id)
	ok("nothing more once all are known", range(300).all(func(_i: int) -> bool: return m.roll("locker") == ""))


# The bench

func _check_bench() -> void:
	var ui: CanvasLayer = p.benches.mod_bench
	put(p.benches.bench_at(1) + Vector3(0, 0.1, 1.3))
	await ticks(10)
	p.player.equip_weapon("crowbar")
	await look_for("Use Weapon Bench")
	p.benches.tick(true, "E", false)
	ok("a hand weapon can go on the bench", "Use Weapon Bench" in p.benches.offered(), p.benches.offered())
	p.benches.tick(true, "E", true)
	ok("and opens its three mods", ui.is_open() and p.benches.ui_open() and ui._buttons.size() == 3 and p.player.overlay_locked)
	ok("without money the blueprint cannot be bought", ui.offer(Registry.COIL)[1] == false and not ui.press(Registry.COIL) and not m.knows(Registry.COIL), ui.offer(Registry.COIL))
	var price: Array = Registry.SPECS[Registry.COIL]["price"]
	var craft: Array = Registry.SPECS[Registry.COIL]["craft"]
	p.trading.hardware = price[0] + craft[0]
	p.trading.scrap = price[1] - 1
	ok("Cash alone is not enough", not ui.press(Registry.COIL) and p.trading.hardware == price[0] + craft[0], [p.trading.hardware, p.trading.scrap])
	p.trading.scrap = price[1] + craft[1]
	ui._refresh()
	ui._buttons[Registry.COIL].pressed.emit()
	ok("Cash and Scrap together buy it", m.knows(Registry.COIL) and p.trading.hardware == craft[0] and p.trading.scrap == craft[1], [p.trading.hardware, p.trading.scrap])
	ok("then it can be built", "Build" in ui._buttons[Registry.COIL].text and not ui._buttons[Registry.COIL].disabled, ui._buttons[Registry.COIL].text)
	ui._buttons[Registry.COIL].pressed.emit()
	ok("which costs both again and bolts it on", m.is_fitted("crowbar", Registry.COIL) and p.trading.hardware == 0 and p.trading.scrap == 0, [p.trading.hardware, p.trading.scrap])
	ui.press(Registry.COIL)
	ok("taking it off is free", not m.is_fitted("crowbar", Registry.COIL) and m.built("crowbar", Registry.COIL))
	ui.press(Registry.COIL)
	ok("so is putting it back", m.is_fitted("crowbar", Registry.COIL))
	ok("it is on this weapon only", not m.built("fire_axe", Registry.COIL))
	give("crowbar", Registry.TORCH)
	ok("a second one on the head takes the first one's place", m.equipped["crowbar"] == ([Registry.TORCH] as Array[String]), m.equipped)
	p.benches.tick(true, "E", true)
	ok("E closes it and frees the player", not p.benches.ui_open() and not p.player.overlay_locked)
	await ticks(3)
	await get_tree().process_frame
	await get_tree().process_frame  # This is told before the nodes have had theirs.
	ok("the badge names the mod in hand", m.hud.badge_text() == "TORCH EDGE", m.hud.badge_text())
	p.player.equip_weapon("m4")
	await ticks(6)
	await get_tree().process_frame
	await get_tree().process_frame  # This is told before the nodes have had theirs.
	ok("and goes away with a plain weapon", m.hud.badge_text() == "", m.hud.badge_text())
	p.benches.tick(true, "E", true)
	ok("a gun opens the Gunsmith", p.benches.overlay.is_open() and not ui.is_open() and p.benches.overlay.studio._save_button.visible)
	p.benches.overlay.studio._save_button.pressed.emit()
	ok("with a way to the blueprints", ui.is_open() and not p.benches.overlay.is_open() and p.player.overlay_locked)
	ui.parts_wanted.emit()
	ok("and back", p.benches.overlay.is_open() and not ui.is_open())
	p.benches.close_ui()
	p.player.equip_weapon("mossberg")
	ui.open_for(p.player)
	ok("a gun without a box magazine takes no drum", not Registry.fits("mossberg", Registry.DRUM) and ui.offer(Registry.DRUM)[1] == false and Registry.fits("mossberg", Registry.CAN), ui.offer(Registry.DRUM))
	ui.close()


# On hand weapons

func _check_melee() -> void:
	put(town(OPEN.x, OPEN.y))
	await ticks(10)
	p.player.equip_weapon("baseball_bat")
	var plain := zombie(street(0, -1.3))
	await hit(plain)
	var bare: float = 500.0 - plain.health
	var bare_stop: float = plain._stunned
	ok("a plain bat lands a plain blow", bare > 0.0 and not m.is_burning(plain) and not m.is_bleeding(plain) and bare_stop < 0.55, [bare, bare_stop])
	plain.health = 500.0
	await ticks(90)
	ok("and nothing follows it", plain.health == 500.0, plain.health)
	await hit(plain, true)
	var smash_stop := await _stopped_for(plain)
	retire(plain)

	# The coil.
	give("baseball_bat", Registry.COIL)
	var one := zombie(street(0, -1.3))
	WorldStimuli._sounds.clear()
	await hit(one)
	ok("the coil stops them for longer than the bat does", one._stunned > 0.9 and one._stunned > bare_stop * 1.5, [bare_stop, one._stunned])
	ok("with arcs all over them", m._sparks.any(func(spark: Node3D) -> bool: return spark.fired == 1))
	var arc: ShaderMaterial = m._sparks[0]._strands[0].material_override
	var tint: Color = arc.get_shader_parameter("tint")
	ok("bright cyan and over the glow cut", arc.get_shader_parameter("emission_energy_multiplier") > GLOW and tint.b > 0.9 and tint.g > 0.7 and tint.r < 0.4, tint)
	var zap: Variant = null
	for noise in WorldStimuli._sounds:
		if noise.source == m.get_instance_id():
			zap = noise
	ok("zombies hear the zap", zap != null and zap.kind == WorldStimuli.Kind.CRASH and is_equal_approx(zap.radius, System.ZAP_NOISE), zap.radius if zap else 0)
	var at: Vector3
	one._chasing = true
	await ticks(35)  # The blow itself pushes it back first.
	at = one.global_position
	await ticks(15)
	ok("it stands still while it is stunned", one.global_position.distance_to(at) < 0.15 and one._stunned > 0.0, [one.global_position.distance_to(at), one._stunned])
	one._stunned = 0.0
	await hit(one)
	ok("the same one is not shocked again at once", one._stunned < 0.9, one._stunned)
	await until(func() -> bool: return m._shocked.is_empty(), 4.0)
	await hit(one)
	ok("but is once the coil has recharged", one._stunned > 0.9, one._stunned)
	p.player.brawl._land_kick()
	ok("a kick carries no current", m._shocked.size() == 1 and m._sparks.reduce(func(sum: int, spark: Node3D) -> int: return sum + spark.fired, 0) == 2)
	retire(one)

	# The torch.
	give("baseball_bat", Registry.TORCH)
	var two := zombie(street(0, -1.3))
	await hit(two)
	var after: float = two.health
	ok("the torch sets them alight", m.is_burning(two), after)
	await ticks(75)
	var mid: float = two.health
	ok("the fire goes on hurting", mid < after - System.BURN["bite"], after - mid)
	await until(func() -> bool: return not m.is_burning(two), 5.0)
	var burnt: float = after - two.health
	var most: float = System.BURN["bite"] * System.BURN["for"] / System.BITE
	ok("for three seconds in all", absf(burnt - most) < System.BURN["bite"] * 1.1, [burnt, most])
	mid = two.health
	await ticks(90)
	ok("and then goes out", two.health == mid, two.health)
	two.health = 0.4
	m._ignite(two)
	var kills: int = p._zombie_kills
	ok("a fire can finish them, and it counts", await until(func() -> bool: return not is_instance_valid(two) or two.dead, 3.0) and p._zombie_kills == kills + 1, p._zombie_kills - kills)

	# The barbs.
	give("baseball_bat", Registry.BARBS)
	var three := zombie(street(0, -1.3))
	await hit(three)
	after = three.health
	ok("the barbs open a wound", m.is_bleeding(three) and not m.is_burning(three))
	ok("a light swing does not snag", m._snagged.is_empty())
	await until(func() -> bool: return not m.is_bleeding(three), 7.0)
	most = System.BLEED["bite"] * System.BLEED["for"] / System.BITE
	ok("that bleeds for five seconds", absf(after - three.health - most) < System.BLEED["bite"] * 1.1, [after - three.health, most])
	await hit(three, true)
	ok("a smash snags them", m._snagged.size() == 1)
	var barbed_stop := await _stopped_for(three)
	ok("so it staggers for longer than a plain smash", barbed_stop > smash_stop + 0.4, [smash_stop, barbed_stop])
	var brute := zombie(street(0, -1.3), Zombie.Kind.BRUTE)
	await hit(brute)
	ok("a brute bleeds as well", m.is_bleeding(brute))
	retire(three)
	retire(brute)
	m.take_off("baseball_bat", Registry.BARBS)
	var last := zombie(street(0, -1.3))
	await hit(last)
	ok("with everything off, the bat is as it was", m._bleeding.is_empty() and is_equal_approx(500.0 - last.health, bare), [500.0 - last.health, bare])
	for cue: String in Sounds.CUES:
		if Sounds.cue(cue) == null or Sounds.cue(cue).data.size() < 1000:
			ok("there is a sound for %s" % cue, false)
	# In someone else's game, the blows are sent on to whoever runs the zombies.
	give("baseball_bat", Registry.COIL)
	p._pending_hits.clear()
	p.is_keeper = false
	last._stunned = 0.0
	var who: int = last.arena_id
	m._shock(last)
	m._ignite(last)
	m._tick_wounds(m._burning, System.BURN, System.BITE, m._lick)
	var sent: Array = p._pending_hits.keys()
	p.is_keeper = true
	p._pending_hits.clear()
	ok("online, the shock and the fire are passed on", [[who, Zombie.Zone.MELEE, Melee.How.SLAM, 0], [who, Zombie.Zone.BODY, Melee.How.SWING, 0]].all(func(blow: Array) -> bool: return sent.any(func(key: Array) -> bool: return key.slice(0, 4) == blow)), sent)


## Out of the world, so that it does not get in the way.
func retire(who: CharacterBody3D) -> void:
	p._zombies.erase(who.arena_id)
	p._retire(who)


## Seconds from now that it is held up.
func _stopped_for(who: CharacterBody3D) -> float:
	var held := 0.0
	for i in 200:
		p.player.health = 100.0
		await get_tree().physics_frame
		held += float(who._stunned > 0.0) / 60.0
	return held


# On guns

func _check_guns() -> void:
	put(town(OPEN.x, OPEN.y))
	await ticks(10)
	p.player.equip_weapon("m4")
	await ticks(4)
	var recoil: float = WeaponBuild.recoil_scale("m4")
	var raise: float = WeaponSights.raise_time("m4")
	ok("a plain M4 holds 30", p.player.mag_capacity("m4") == 30)
	ok("the drum goes on", give("m4", Registry.DRUM))
	ok("it holds 40% more", p.player.mag_capacity("m4") == 42, p.player.mag_capacity("m4"))
	p.player._ammo["m4"] = {"mag": 0, "reserve": 90}
	p.player._start_reload()
	await until(func() -> bool: return not p.player._reloading, 5.0)
	ok("and a reload fills all of it", p.player._ammo["m4"] == {"mag": 42, "reserve": 48}, p.player._ammo["m4"])
	ok("the kick is much lighter", WeaponBuild.recoil_scale("m4") < recoil * 0.70, [recoil, WeaponBuild.recoil_scale("m4")])
	ok("the headshots are as they were", Registry.headshot_scale("m4") == 1.0)
	m.take_off("m4", Registry.DRUM)
	ok("taking it off puts the spare rounds back", p.player._ammo["m4"] == {"mag": 30, "reserve": 60}, p.player._ammo["m4"])
	ok("and leaves the recoil as it was", is_equal_approx(WeaponBuild.recoil_scale("m4"), recoil))

	var target := zombie(street(0, -8))
	target.set_physics_process(false)
	var before: float = target.health
	p.player._hurt_combat_target(target, 1.0, Zombie.Zone.HEAD)
	var head: float = before - target.health
	give("m4", Registry.OPTIC)
	before = target.health
	p.player._hurt_combat_target(target, 1.0, Zombie.Zone.HEAD)
	ok("the optic adds a quarter to a headshot", is_equal_approx((before - target.health) / head, 1.25), [head, before - target.health])
	before = target.health
	p.player._hurt_combat_target(target, 1.0, Zombie.Zone.BODY)
	ok("and nothing to the body", is_equal_approx(before - target.health, Zombie.FLESH_TAKES), before - target.health)
	ok("the sights come up 30% faster", is_equal_approx(WeaponSights.raise_time("m4"), raise * 0.70), [raise, WeaponSights.raise_time("m4")])
	var mark: Color = WeaponSights.gun("m4")["mark"][2]
	ok("round an amber mark", mark.r > 0.9 and mark.g > 0.2 and mark.g < 0.6, mark)

	# The lamps of the building interiors cannot be aimed at yet: they are in the group for it
	# without the `zone_on_ray` that takes, and any shot that comes to them ends in an error.
	for lamp in get_tree().get_nodes_in_group("barrels"):
		if not lamp.has_method("zone_on_ray"):
			lamp.remove_from_group("barrels")
	var loud := _shot_radius()
	give("m4", Registry.CAN)
	ok("the can goes beside the optic", m.equipped["m4"].size() == 2, m.equipped["m4"])
	var quiet := _shot_radius()
	ok("a shot carries a fifth as far", is_equal_approx(quiet, loud * 0.20), [loud, quiet])
	var far := zombie(street(0, -30))
	far.set_physics_process(false)
	target.global_position = p.player.global_position + Vector3.FORWARD * 5.0
	await ticks(3)
	var eye: Vector3 = p.player.camera_rig.camera.global_position
	var way: Vector3 = (target.humanoid.head_position() - eye).normalized()
	ok("the aim still finds the one in front", p.player._pick_combat_target(eye, way, 60.0, 0.1) == target)
	_shot_radius()
	ok("so one 30 metres off does not hear it", WorldStimuli.strongest(far.global_position) == null)
	m.take_off("m4", Registry.CAN)
	_shot_radius()
	ok("which it does without", WorldStimuli.strongest(far.global_position) != null)
	give("m4", Registry.CAN)
	give("m4", Registry.DRUM)
	ok("the drum's brake and the can cannot share a muzzle", m.is_fitted("m4", Registry.DRUM) and not m.is_fitted("m4", Registry.CAN) and m.is_fitted("m4", Registry.OPTIC), m.equipped["m4"])
	ok("other guns are left alone", p.player.mag_capacity("ak") == 30 and WeaponBuild.recoil_scale("ak") == 1.0)
	WeaponBuild.set_field("m4", ["suppressor"])
	ok("the Gunsmith build under it is kept", WeaponBuild.part_id("m4", "muzzle") == "suppressor" and not WeaponBuild.suppressed("m4"))
	WeaponBuild.set_field("m4", [])


## How far the shot just fired is heard, in calm weather.
func _shot_radius() -> float:
	WorldStimuli._sounds.clear()
	WorldStimuli.darkness = 0.0
	p.player._ammo["m4"]["mag"] = 5
	p.player._shoot(Weapons.spec("m4"))
	for noise in WorldStimuli._sounds:
		if noise.kind == WorldStimuli.Kind.GUNSHOT:
			return noise.radius
	return 0.0


# On the models

func _pieces(rifle: Node) -> Array[String]:
	var made: Array[String] = []
	for title: String in Meshes.NODES.values() + [Meshes.DRUM_NODE]:
		if rifle.find_child(title, true, false):
			made.append(title)
	return made


func _check_models() -> void:
	put(town(OPEN.x, OPEN.y))
	var body: Node3D = p.player.humanoid._rifle
	var rig: Node3D = p.player.camera_rig
	for id: String in Registry.ORDER:
		var kind := "crowbar" if Registry.SPECS[id]["melee"] else "m4"
		p.player.equip_weapon(kind)
		await ticks(4)
		# The old weapon stays in hand while it dips away.
		ok("%s: the %s comes up" % [Registry.label_of(id), kind], await until(func() -> bool: return p.player.humanoid._weapon == kind, 2.0))
		var plain := _count(body)
		var want: Array[String] = [Meshes.NODES[id]]
		if id == Registry.DRUM:
			want.append(Meshes.DRUM_NODE)
		give(kind, id)
		var shown := _pieces(body)
		ok("%s is on the weapon the body holds" % Registry.label_of(id), shown == want, shown)
		if rig.get("_view_preview") != null and is_instance_valid(rig._view_preview):
			rig._view_preview.present(p.player, false, false, 0.016)
			ok("  and on the one in front of the eye", _pieces(rig._view_preview._model) == want, _pieces(rig._view_preview._model))
		m.take_off(kind, id)
		ok("  and comes off again without a trace", _pieces(body).is_empty() and _count(body) == plain, [plain, _count(body)])
	# Every weapon, with everything it takes.
	var bad := PackedStringArray()
	var glowing := PackedStringArray()
	var gun := Rifle.new()
	gun.use_saved_build = true
	add_child(gun)
	var fitted := 0
	for kind in Weapons.ORDER:
		for id: String in Registry.for_weapon(kind):
			if not Registry.fits(kind, id):
				continue
			fitted += 1
			Registry.fitted = {kind: [id]}
			WeaponBuild.mods_changed()
			gun.show_kind(kind)
			gun.animate(0.016, 0.2)
			gun.animate(0.016, -1.0)
			var piece := gun.find_child(Meshes.NODES[id], true, false) as MeshInstance3D
			if piece == null or piece.mesh == null or piece.mesh.get_aabb().size.length() < 0.02 or piece.mesh.get_aabb().size.length() > 0.8:
				bad.append("%s on %s" % [id, kind])
				continue
			var lit := 0
			for part: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
				lit += int(float((part.material_override as ShaderMaterial).get_shader_parameter("emission_energy_multiplier")) > GLOW)
			if id in [Registry.COIL, Registry.TORCH, Registry.OPTIC] and lit == 0:
				glowing.append("%s on %s" % [id, kind])
	ok("all %d pairings of weapon and mod have a model" % fitted, bad.is_empty() and fitted > 45, bad)
	ok("the coils, hot edges and optics glow", glowing.is_empty(), glowing)
	Registry.fitted = {"m4": [Registry.CAN]}
	WeaponBuild.mods_changed()
	gun.show_kind("m4")
	var tip: Vector3 = gun.get_meta("muzzle_local")
	ok("shots leave from the front of the can", tip.x > 0.75, tip)
	gun.preview_spec = WeaponBuild.defaults("m4")
	gun.show_kind("m4")
	ok("the Gunsmith's own bench shows none of it", _pieces(gun).is_empty())
	gun.free()
	var friend := Rifle.new()
	add_child(friend)
	friend.show_kind("m4")
	ok("nor do weapons that are not the player's", _pieces(friend).is_empty())
	friend.free()
	m._show()


func _count(rifle: Node) -> int:
	return rifle.find_children("*", "MeshInstance3D", true, false).size()


# From one evening to the next

func _check_save() -> void:
	give("machete", Registry.TORCH)
	give("machete", Registry.BARBS)
	give("scar", Registry.OPTIC)
	give("scar", Registry.DRUM)
	var kept := [m.unlocked.duplicate(), m.crafted.duplicate(true), m.equipped.duplicate(true)]
	m.unlocked = []
	m.crafted = {}
	m.equipped = {}
	m._show()
	ok("without them the guns are plain", WeaponBuild.mag_size("scar", 20) == 20)
	m.restore()
	ok("blueprints, builds and what is fitted are all saved", m.unlocked.size() == 4 and m.crafted.size() == 2 and m.equipped["machete"] == ([Registry.BARBS] as Array[String]) and m.equipped["scar"].size() == 2, [kept, m.equipped])
	ok("and work again at once", WeaponBuild.mag_size("scar", 20) == 28 and m.built("machete", Registry.TORCH), WeaponBuild.mag_size("scar", 20))
	p.player.equip_weapon("scar")
	await until(func() -> bool: return p.player.humanoid._weapon == "scar", 2.0)
	ok("the model has them too", _pieces(p.player.humanoid._rifle).size() == 3, _pieces(p.player.humanoid._rifle))
	var owner := Save.owner_key()
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"owners": {owner: {"unlocked": ["bomb", 4, Registry.CAN], "crafted": {"m4": [Registry.CAN, Registry.DRUM, Registry.COIL], "spoon": [Registry.CAN]},
		"equipped": {"m4": [Registry.CAN, Registry.DRUM, Registry.COIL], "ak": [Registry.CAN]}}}}))
	file.close()
	m.restore()
	ok("a damaged save does no harm", m.unlocked == ([Registry.CAN] as Array[String]) and m.crafted.keys() == ["m4"] and m.crafted["m4"].size() == 2 and m.equipped.keys() == ["m4"] and m.equipped["m4"].size() == 1, [m.unlocked, m.crafted, m.equipped])
	file = FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	m.restore()
	ok("nor does one that cannot be read", m.unlocked.is_empty() and m.equipped.is_empty() and Registry.fitted.is_empty())
