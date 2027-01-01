extends "res://tools/qa_aim_use.gd"
## What teaches a skill in the live world, and what the skills that came with the branches do there.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_skill_deeds.tscn -- --no-signin [--only=<part>] [--shots=<folder>]
## The parts: kills, creeping, ground, fists, pack, wreck, books, body, workshop, stand.

const Zombies := preload("res://scripts/zombie.gd")
const Senses := preload("res://scripts/stealth/stealth_senses.gd")
const Wits := preload("res://scripts/zombie_wits.gd")
const SAVE := "user://qa_skill_deeds.json"
const OPEN := Vector3(-150, 0, 420)

var skills: SkillTrees


func _ready() -> void:
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if shots != "":
		RenderingServer.render_loop_enabled = false  # Needs --fixed-fps.
	seed(5)
	SkillTrees.save_override = SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(60)
	skills = p.skill_trees
	await go(Vector3(OPEN.x, p.zone.height_at(OPEN.x, OPEN.z), OPEN.z))
	await ticks(30)
	for part in ["kills", "creeping", "ground", "fists", "pack", "wreck", "books", "body", "workshop", "stand"]:
		if only in ["", part]:
			learn([])
			skills.practice.clear()
			skills._places.clear()
			await call("_check_" + part)
			_clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func learn(ids: Array) -> void:
	skills.unlocked.assign(ids)
	skills._rebuild_mods()
	skills.changed.emit()


func _clear() -> void:
	for id: int in p._zombies.keys():
		p._zombies[id].queue_free()
		p._zombies.erase(id)
	p.player._crowd_until = 0


## One of the infected so far ahead of the player, looking away from them, who stands still.
func infected(ahead: float, aside := 0.0, kind := 0) -> CharacterBody3D:
	var way: Vector3 = -p.player.global_basis.z
	var at: Vector3 = p.player.global_position + way * ahead + way.cross(Vector3.UP) * aside
	var flat: Vector3 = p.zone.to_local(at)
	flat.y = p.zone.height_at(flat.x, flat.z) + 0.05
	var id: int = p._next_id
	p._next_id += 1
	var made: CharacterBody3D = p._make_zombie(id, p.zone.to_global(flat), false, kind, false, 0, 0, p.player.rotation.y)
	made.set_physics_process(false)
	p.player._crowd_until = 0
	return made


func grown(branch: String) -> float:
	return skills.practice.get(branch, 0.0)


func _check_kills() -> void:
	p.player.take_weapon("m4")
	p.player.equip_weapon("m4")
	await ticks(5)
	p.player._hurt_combat_target(infected(8.0), 30.0, Zombies.Zone.BODY)
	await ticks(2)
	ok("a kill with a gun is practice in Shooting", is_equal_approx(grown("shooting"), 3.0) and grown("brawling") == 0.0, skills.practice)
	p.player._hurt_combat_target(infected(8.0), 30.0, Zombies.Zone.HEAD)
	await ticks(2)
	ok("a headshot is twice that", is_equal_approx(grown("shooting"), 9.0), skills.practice)
	p.player._hurt_combat_target(infected(70.0), 30.0, Zombies.Zone.HEAD)
	await ticks(2)
	ok("and from far off three times, with the lesson for One breath", is_equal_approx(grown("shooting"), 18.0) and "one_breath" in skills.lessons, skills.practice)
	p.player._hurt_combat_target(infected(4.0), 30.0, Zombies.Zone.BLAST)
	await ticks(2)
	ok("a blast is bench work", is_equal_approx(grown("bench"), 2.0), skills.practice)
	p.player.health = 12.0
	for i in 3:
		p.player._hurt_combat_target(infected(8.0), 30.0, Zombies.Zone.BODY)
		await ticks(1)
	p.player.health = 100.0
	ok("three kills close to death teach Last stand", "last_stand" in skills.lessons, skills.tries)
	# One breath.
	learn(["one_breath"])
	ok("nobody holds their breath from the hip", not p.player.breath_held())
	Input.action_press("weapon_aim")
	await ticks(75)
	ok("a second of aiming does it", p.player.breath_held(), [p.player.is_aiming(), p.player._breath])
	p.player._breath_shot = true
	var mark := infected(20.0)
	var felt: float = p.player._hurt_combat_target(mark, 0.2, Zombies.Zone.BODY)
	p.player._breath_shot = false
	p.player._breath = 0.0
	var plain: float = p.player._hurt_combat_target(mark, 0.2, Zombies.Zone.BODY)
	Input.action_release("weapon_aim")
	p.player._breath_shot = true
	p.player._fire_bolt(Weapons.spec("crossbow"))
	p.player._breath_shot = false
	p.player._fire_bolt(Weapons.spec("crossbow"))
	var bolts: Array = p.player.get_parent().get_children().filter(func(node: Node) -> bool: return is_instance_of(node, preload("res://scripts/crossbow_bolt.gd")))
	ok("a bolt remembers the breath until it lands", bolts.size() == 2 and bolts[0].breath and not bolts[1].breath, bolts)
	ok("and that shot hits half as hard again", is_equal_approx(felt, plain * 1.5) and not p.player.breath_held(), [felt, plain])


func _check_creeping() -> void:
	var one := infected(7.0)
	Input.action_press("crouch")
	await ticks(40)
	Input.action_release("crouch")
	p.player.net_crouching = true
	p.player.set_physics_process(false)
	await ticks(40)
	ok("somebody who knows of nothing is seen as that", SkillTrees.live().practice_watch.unaware(one, p.player) and skills.practice_watch._near.size() == 1, [one._chasing, skills.practice_watch._near, p.player.net_crouching])
	one.global_position += -p.player.global_basis.z * 15.0
	await ticks(40)
	ok("to creep past them is practice in Stealth", is_equal_approx(grown("stealth"), 6.0) and skills.tries.get("silent_kill", 0) == 1, [skills.practice, skills.tries])
	one.global_position -= -p.player.global_basis.z * 15.0
	await ticks(40)
	one.global_position += -p.player.global_basis.z * 15.0
	await ticks(40)
	ok("once for each of them", is_equal_approx(grown("stealth"), 6.0), skills.practice)
	var other := infected(7.0)
	await ticks(40)
	other._chasing = true
	other.player = p.player
	await ticks(40)
	ok("one that notices starts the row over", skills.tries.get("silent_kill", 0) == 0 and is_equal_approx(grown("stealth"), 6.0), skills.tries)
	var late := infected(7.0, 2.0)
	await ticks(40)
	skills.tries["silent_kill"] = 3
	late._chasing = true
	late.player = p.player
	late.global_position += -p.player.global_basis.z * 15.0
	await ticks(40)
	ok("so does one that notices and is out of reach at once", skills.tries.get("silent_kill", 0) == 0 and is_equal_approx(grown("stealth"), 6.0), skills.tries)
	for i in 10:
		var next := infected(7.0, i - 5.0)
		await ticks(20)
		next.global_position += -p.player.global_basis.z * 15.0
		await ticks(20)
	ok("ten in a row teach Silent kill", "silent_kill" in skills.lessons, skills.tries)
	_clear()
	# What they can see of somebody who has learned it.
	var senses: Senses = p.stealth.senses
	p.player.velocity = Vector3.ZERO
	WorldStimuli.darkness = 1.0
	var plain := senses.unseen(false)
	learn(["cool_head"])
	var cool := senses.unseen(false)
	learn(["cool_head", "night_owl"])
	var dark := senses.unseen(false)
	var lit := senses.unseen(true)
	learn(["cool_head", "still_life"])
	var still := senses.unseen(false)
	p.player.velocity = Vector3(1, 0, 0)
	var moving := senses.unseen(false)
	p.player.velocity = Vector3.ZERO
	ok("the Stealth skills take off what shows", is_equal_approx(plain, 1.0) and is_equal_approx(cool, 0.85) and is_equal_approx(dark, 0.595) and is_equal_approx(lit, 0.85) and is_equal_approx(still, 0.51) and is_equal_approx(moving, 0.85), [plain, cool, dark, lit, still, moving])
	senses.unseen(false)
	ok("other games are told", is_equal_approx(p._local_state().get("un", 1.0), 0.51) if p.has_method("_local_state") else senses.hidden < 0.6, senses.hidden)
	var body := Node3D.new()
	add_child(body)
	var all := Wits._shows(body)
	body.set_meta(&"unseen", Wits.heard_unseen(0.51))
	ok("and go by it", is_equal_approx(Wits._shows(body), all * 0.51) and Wits.heard_unseen("x") == 1.0 and Wits.heard_unseen(-5) == 0.35 and Wits.heard_unseen(NAN) == 1.0)
	body.free()
	p.player.net_crouching = false
	p.player.set_physics_process(true)


func _check_ground() -> void:
	p.player.net_sprinting = true
	p.player.set_physics_process(false)
	var watch: Node = skills.practice_watch
	watch._look_at_ground()
	watch._look_at_ground()
	ok("ground to run over counts once", is_equal_approx(grown("running"), 2.0), skills.practice)
	p.player.global_position += Vector3(30, 0, 0)
	watch._look_at_ground()
	ok("and the next piece again", is_equal_approx(grown("running"), 4.0) or not p.player.is_on_floor(), skills.practice)
	p.player.global_position -= Vector3(30, 0, 0)
	p.player.net_sprinting = false
	p.player.set_physics_process(true)
	var pool: float = p.player._tac_pool()
	learn(["long_legs"])
	ok("Long legs sprint 60% longer", is_equal_approx(p.player._tac_pool(), pool * 1.6))
	skills.practice["running"] = 700.0
	p.survival.wounds.break_leg()
	await ticks(40)
	var lame: bool = p.survival.wounds.lame()
	p.survival.wounds.mend_leg()
	await ticks(40)
	ok("a leg that has healed teaches Sure feet", lame and "sure_feet" in skills.lessons, [lame, skills.lessons])


func _check_fists() -> void:
	p.player.take_weapon("crowbar")
	p.player.equip_weapon("crowbar")
	await ticks(5)
	p.player._hurt_combat_target(infected(1.5), 30.0, Zombies.Zone.MELEE)
	await ticks(2)
	var shooting := grown("shooting")
	p.player._hurt_combat_target(infected(8.0), 30.0, Zombies.Zone.BODY, "crossbow")
	await ticks(2)
	ok("a bolt that lands with the crowbar drawn is still a shot", grown("shooting") > shooting, skills.practice)
	skills.practice["shooting"] = 0.0
	ok("a kill by hand is Close combat", is_equal_approx(grown("brawling"), 6.0) and grown("shooting") == 0.0, skills.practice)
	ok("and a quiet one is Stealth as well", is_equal_approx(grown("stealth"), 10.0), skills.practice)
	for i in 4:
		p.player._hurt_combat_target(infected(1.5), 30.0, Zombies.Zone.MELEE)
		await ticks(1)
	ok("five in a hurry teach Make room", "hard_shove" in skills.lessons)
	_clear()
	await ticks(3)
	learn([])
	var tough := infected(1.5)
	tough.rotation.y += PI
	var plain: float = p.player._hurt_combat_target(tough, 0.2, Zombies.Zone.MELEE)
	learn(["duelist"])
	p.player._crowd_until = 0
	var duel: float = p.player._hurt_combat_target(tough, 0.2, Zombies.Zone.MELEE)
	infected(5.0)
	var two: float = p.player._hurt_combat_target(tough, 0.2, Zombies.Zone.MELEE)
	ok("a Duelist hits one harder, and two not", is_equal_approx(duel, plain * 1.3) and is_equal_approx(two, plain), [plain, duel, two])
	_clear()
	await ticks(3)
	learn(["silent_kill"])
	var back := infected(1.5)
	p.player._hurt_combat_target(back, 0.1, Zombies.Zone.MELEE)
	ok("a tap from behind is a Silent kill", back.dead)
	back = infected(1.5)
	p.player._hurt_combat_target(back, 0.1, Zombies.Zone.HEAD)
	ok("and so is one on the head", back.dead)
	var front := infected(1.5)
	front.rotation.y += PI
	p.player._hurt_combat_target(front, 0.1, Zombies.Zone.MELEE)
	ok("from the front it is not", not front.dead)
	front.rotation.y -= PI
	front._chasing = true
	front.player = p.player
	p.player._hurt_combat_target(front, 0.1, Zombies.Zone.MELEE)
	ok("nor on one that has noticed", not front.dead)
	var brute := infected(1.5, 0.0, Zombies.Kind.BRUTE)
	p.player._hurt_combat_target(brute, 0.1, Zombies.Zone.MELEE)
	ok("nor on a brute", not brute.dead)
	_clear()
	await ticks(3)
	for way: Array in [[[], 3], [["hard_shove"], 6]]:
		learn(way[0])
		var ring: Array = range(6).map(func(i: int) -> Node: return infected(1.1, (i - 2.5) * 0.42))
		await ticks(1)
		p.player.cam_forward = -p.player.global_basis.z
		var hurt := ring.map(func(one: Node) -> float: return one.health)
		p.player.brawl._land_kick()
		var moved := range(6).filter(func(i: int) -> bool: return ring[i].dead or ring[i].health < hurt[i]).size()
		ok("a kick reaches %s of six with %s" % [way[1], way[0]], moved == way[1], moved)
		_clear()
		await ticks(3)
	var costs: float = p.player.brawl.costs(28.0)
	learn(["steady_swing"])
	ok("Easy swing takes less out of them", is_equal_approx(p.player.brawl.costs(28.0), costs * 0.7))


func _check_pack() -> void:
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	pack.add("salvage", 9)
	p.player.take_weapon("m4")
	p.player.equip_weapon("m4")
	p.player._ammo["m4"]["reserve"] = 10
	p.player.armor = 0.0
	learn(["hand_loader"])
	p.player.belts["cal50"] = {"mag": 0, "reserve": 7}
	ok("a Hand loader makes rounds of salvage", p.logistics.use_item(pack, 0) and p.player._ammo["m4"]["reserve"] == 10 + int(Weapons.spec("m4")["mag"]) and pack.count("salvage") == 6 and is_equal_approx(grown("bench"), 3.0), [p.player._ammo["m4"], pack.count("salvage"), skills.practice])
	ok("and none for the gun on a truck", p.player.belts["cal50"]["reserve"] == 7, p.player.belts)
	p.player.belts.erase("cal50")
	learn(["hand_loader", "field_repair"])
	ok("with Field repair the armor comes first", p.logistics.use_item(pack, 0) and is_equal_approx(p.player.armor, 25.0) and is_equal_approx(grown("mechanic"), 8.0), p.player.armor)
	p.player.armor = 100.0
	ok("and then the rounds", p.logistics.use_item(pack, 0) and p.player._ammo["m4"]["reserve"] == 10 + 2 * int(Weapons.spec("m4")["mag"]))


func _check_wreck() -> void:
	var car: Node3D = get_tree().get_nodes_in_group("vehicles").filter(func(one: Node) -> bool: return one.has_method("limps"))[0]
	car._wake()
	car._seats[0] = {"local": true, "player": p.player}
	var seated: bool = car.local_seat() == 0
	car.engine = car.Engine_.ON
	car.fuel = 50.0
	car.health = 0.0
	ok("a wrecked engine is dead", seated and not car.limps())
	car._kill_engine()
	ok("and stops", car.engine == car.Engine_.OFF)
	learn(["limp_home"])
	car.engine = car.Engine_.ON
	car._kill_engine()
	ok("for somebody who has read the book it keeps turning", car.limps() and car.engine == car.Engine_.ON and car.condition.status(50.0, 0.0, true) == "LIMPING HOME")
	car._seats[0] = {}
	ok("but not without them", not car.limps())
	car.health = 100.0
	car.engine = car.Engine_.OFF


func _check_books() -> void:
	skills.lessons.clear()
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	for book: String in ["book_guns", "book_cars", "book_locks"]:
		skills.tries.clear()
		ok("%s has a picture and a shape" % book, load("res://assets/icons/items/%s.png" % book) != null and preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd").mesh_of(book) != null)
		pack.add(book, 1)
		ok("it is read out of the backpack, and stays there", p.logistics.use_item(pack, pack.find(book)) and pack.count(book) == 1 and skills.has_read(book))
		ok("once is enough", not p.logistics.use_item(pack, pack.find(book)))
	skills.lessons.clear()
	skills.tries["fine_tuning"] = 100000
	skills.lessons.clear()
	for style: StringName in p.stock.BOOKS:
		var box: Node3D = p.stock.Box.new()
		box.style = style
		for id in SkillTrees.LESSONS:
			skills.tries[id] = 100000
		ok("%s holds the book that belongs there" % style, p.stock._book_in(box) == p.stock.BOOKS[style], p.stock._book_in(box))
		box.free()
	skills.tries["fine_tuning"] = 100000
	var before: int = p.logistics.supplies.supplies.filter(func(one: Node) -> bool: return one.item == "book_guns").size()
	var crate: Node3D = p.loot.crates[3]
	var was := here()
	await go(crate.spot + Basis(Vector3.UP, crate.yaw) * Vector3(0, 0, 1.4))
	p.loot.open(crate)
	await ticks(60)
	ok("one comes out of a crate", p.logistics.supplies.supplies.filter(func(one: Node) -> bool: return one.item == "book_guns").size() == before + 1)
	await go(was)


## Cleaning, suppressors made by hand, the drone and the hook, and hauling.
func _check_workshop() -> void:
	const Wear := preload("res://scripts/gun_wear.gd")
	var who: CharacterBody3D = p.player
	who.take_weapon("m4")
	who.equip_weapon("m4")
	await ticks(60)
	who._ammo["m4"]["mag"] = who.mag_capacity("m4")
	for hand: Array in [[[], 1.0], [["gun_care"], 0.5]]:
		learn(hand[0])
		skills.practice.clear()
		who.wear.dirt["m4"] = 0.9
		who._start_work(&"clean")
		ok("cleaning takes %d%%" % (hand[1] * 100.0), is_equal_approx(who._work_time, Wear.CLEANING * hand[1]), who._work_time)
		Input.action_press("reload")
		await ticks(ceili(who._work_time * 60.0) + 5)
		Input.action_release("reload")
		ok("and a dirty gun teaches Bench work", who.wear.of("m4") == 0.0 and is_equal_approx(grown("bench"), 8.0), [who.wear.of("m4"), skills.practice])
		who.wear.jams["m4"] = true
		who._start_work(&"jam")
		await ticks(70)
		ok("so does a jam", not who.wear.jammed("m4") and is_equal_approx(grown("bench"), 11.0), skills.practice)
		who.wear.dirt.erase("m4")
		who.wear.shot("m4", 2, 20)
		ok("how fast it gets dirty", is_equal_approx(who.wear.of("m4") / Wear.per_shot("m4", 2), 1.0 if hand[1] == 1.0 else 0.67))
		who.wear.clean("m4")
	# At the bench.
	learn([])
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	GunParts.take_off("m4", "muzzle")
	pack.slots.clear()
	p.trading.scrap = 50
	var bench := preload("res://scripts/gunsmith_field.gd").new()
	p.add_child(bench)
	bench.open_for(who, "m4")
	await ticks(5)
	bench.studio._select_category("muzzle")
	var offered := func() -> Array: return bench.studio._choices("muzzle").map(func(row: Dictionary) -> String: return row["id"])
	ok("nobody builds a suppressor without knowing how", "suppressor" not in offered.call(), offered.call())
	learn(["can_maker"])
	bench.studio._fill_shelf()
	ok("a Suppressor maker is offered one", "suppressor" in offered.call(), offered.call())
	bench.studio._pick_part("suppressor")
	ok("but not without the scrap", GunParts.at("m4", "muzzle") != "suppressor" and p.trading.scrap == 50)
	p.trading.scrap = 100
	bench.studio._pick_part("suppressor")
	ok("it is built and goes onto the gun", GunParts.at("m4", "muzzle") == "suppressor" and p.trading.scrap == 40 and pack.count("part_suppressor") == 0 and WeaponBuild.suppressed("m4"), [GunParts.on("m4"), p.trading.scrap])
	bench.close()
	bench.queue_free()
	GunParts.take_off("m4", "muzzle")
	pack.slots.clear()
	# The drone and the hook.
	const Gear := preload("res://scripts/aerial_gear/aerial_gear_manager.gd")
	var hook: Node = preload("res://scripts/grapple_winch.gd").new()
	var was: Array = [Gear.rebuild_cost(), hook.reach()]
	learn(["tinkerer"])
	ok("a Tinkerer mends for less and throws further", was == [35, 30.0] and Gear.rebuild_cost() == 18 and hook.reach() == 36.0, [was, Gear.rebuild_cost(), hook.reach()])
	hook.free()
	# Hauling.
	learn([])
	var limit := Carry.limit()
	learn(["strong_back"])
	ok("a Strong back carries more", is_equal_approx(Carry.limit() - limit, 27.0), [limit, Carry.limit()])
	learn([])
	skills.practice.clear()
	var watch: Node = skills.practice_watch
	watch.set_physics_process(false)
	who.owned_weapons.assign(["m4"])
	var start := who.global_position
	var walk := func() -> void:
		for i in 70:
			who.global_position = start + Vector3(float(i % 2), 0, 0)
			watch._look_at_load()
		who.global_position = start
	await ticks(10)
	walk.call()
	ok("walking with little teaches nothing", grown("running") == 0.0, skills.practice)
	pack.put({"id": "armor", "n": 10})
	who.carry.pack.slots.append({"id": "armor", "n": 10})
	walk.call()
	ok("with a heavy load it teaches Running", is_equal_approx(grown("running"), 3.0), [skills.practice, who.carry.filled(), who.is_on_floor()])
	watch.set_physics_process(true)
	pack.slots.clear()


func _check_body() -> void:
	var bear: Node3D = p.get_node(^"Wildlife").add_bear(p.player.global_position + Vector3(30, 0, 0))
	bear.dead = true
	p.get_node(^"Wildlife").dress(bear)
	ok("a bear teaches Apex hunter", "apex_hunter" in skills.lessons, skills.lessons)
	var kit: Node = p.survival
	p.player.health = 100.0
	kit.bleeding = true
	kit.wounds.open_for = 0.0
	kit._tick_bleed(1.0)
	var lost: float = 100.0 - p.player.health
	learn(["slow_bleed"])
	p.player.health = 100.0
	kit._tick_bleed(1.0)
	ok("Slow bleed costs half", is_equal_approx(100.0 - p.player.health, lost * 0.5) and lost > 1.0, [lost, 100.0 - p.player.health])
	ok("a real wound that is treated is practice", kit.treat("bleeding") and is_equal_approx(grown("survival"), 15.0), skills.practice)
	ok("and nothing is none", not kit.treat("bleeding") and is_equal_approx(grown("survival"), 15.0))
	p.player.health = 100.0


func _check_stand() -> void:
	var who: CharacterBody3D = p.player
	who.take_weapon("glock")
	who.take_weapon("m4")
	who.equip_weapon("m4")
	await ticks(10)
	who.go_down()
	await ticks(20)
	ok("without the skill somebody who is down lies there", who.dying and not who.last_stand and who.humanoid._downed)
	who.revive(60.0)
	await ticks(30)
	learn(["last_stand"])
	who.go_down()
	await ticks(40)
	ok("with it they have the pistol out", who.dying and who.last_stand and who.weapon == "glock" and not who.humanoid._downed, [who.weapon, who.last_stand])
	var told: Dictionary = who.net_state()
	ok("other games are told that they are down, and how", told["dn"] and told.get("ls", false) and told["mt"] == "prone" and told["w"] == "glock", told)
	var one := infected(8.0)
	var had: int = who._ammo["glock"]["mag"]
	if shots != "":
		await shot("last_stand")
	Input.action_press("weapon_aim")
	await ticks(40)
	ok("they can aim", who.is_aiming() and who.camera_rig._is_aiming)
	if shots != "":
		await shot("last_stand_aim")
	Input.action_release("weapon_aim")
	await ticks(30)
	Input.action_press("attack")
	await ticks(3)
	Input.action_release("attack")
	await ticks(20)
	ok("and shoot", who._ammo["glock"]["mag"] == had - 1, [had, who._ammo["glock"]])
	ok("alone they get ten seconds", p._bleed_left > 5.0 and p._bleed_left <= 10.0, p._bleed_left)
	who._hurt_combat_target(one, 30.0, Zombies.Zone.BODY)
	ok("what they hit is hit", one.dead)
	await ticks(60)
	ok("a kill gets them up", not who.dying and is_equal_approx(who.health, p.REVIVE_HEALTH), who.health)
	who.go_down()
	await ticks(10)
	who.health = 0.0
	who._ammo["glock"] = {"mag": 0, "reserve": 12}
	var press := InputEventAction.new()
	press.action = "reload"
	press.pressed = true
	who._unhandled_input(press)
	ok("they can reload while down", who._reloading)
	ok("but not twice in a row", who.last_stand and p._bleed_left <= 5.0, p._bleed_left)
	who.revive(60.0)
	await ticks(60)
	ok("helped up they stand as before", not who.dying and not who.last_stand and not who.net_prone and who.humanoid._move_tech_kind == "")
	who._ammo["glock"] = {"mag": 0, "reserve": 0}
	who.go_down()
	await ticks(10)
	ok("with no rounds there is no last stand", not who.last_stand and who.humanoid._downed)
	who.revive(60.0)
	await ticks(20)
