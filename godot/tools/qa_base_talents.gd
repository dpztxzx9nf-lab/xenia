extends "res://tools/qa_aim_use.gd"
## What the skill paths of an owner and of their clan bring to a base: the tool wall, the supply
## shelf and the training post, what they are good for, and what a second player adds.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_base_talents.tscn -- --no-signin [--shots=<folder>]

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Talents := preload("res://scripts/player_bases/base_talents.gd")
const SAVE := "user://qa_base_talents.json"
const SKILLS := "user://qa_base_talents_skills.json"
const FRIEND := 7

var bases: Node3D
var skills: SkillTrees
var uid := ClanPass.uid_of("f".repeat(64))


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
	Save.path = SAVE
	SkillTrees.save_override = SKILLS
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(60)
	bases = p.player_bases
	skills = p.skill_trees
	for near: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Places.stand([&"timber_lodge", 40.0, 30.0]), Places.stand([&"camp", 160.0, 120.0])]:
		await go(near)
		if bases.plant_core(near):
			bases.rank = 5  # Older checks still fill every bay.
			break
	ok("a base stands", bases.planted(), bases.last_error)
	p.trading.add_hardware(9000, "Test")
	p.trading.add_scrap(9000, "Test")
	if only == "":
		await _all()
	await _guest()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _all() -> void:
	await _alone()
	await _second_player()
	await _shelf()
	await _workout()
	await _tools()
	_kept()


func _wipe() -> void:
	for path: String in [SAVE, SKILLS]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func learn(path: String, count: int) -> void:
	skills.unlocked.clear()
	for tree: Dictionary in SkillTrees.PATHS:
		if tree["id"] == path:
			for branch: Dictionary in tree["branches"]:
				for step: Array in branch["steps"]:
					for perk: String in step:
						if skills.unlocked.size() < count:
							skills.unlocked.append(perk)
	skills._rebuild_mods()
	skills.changed.emit()
	await ticks(45)


func piece(title: String, base: Node3D = bases) -> Node3D:
	return base._root.get_node_or_null(NodePath(title))


## Stand in front of something that a path brought, and look at it.
func face_it(path: String, base: Node3D = bases) -> void:
	var it := piece(String(Talents.TITLES[path]).replace(" ", ""), base)
	await go(p.zone.to_local(it.global_transform * Vector3(0, 0.1, 1.5)))
	await eyes(true)
	await turn_to(it.global_transform * Talents.BOXES[path].get_center())


func press(seconds: float) -> void:
	_key(true)
	await ticks(ceili(seconds * 60.0))
	_key(false)
	await ticks(4)


func says(data: Dictionary) -> Dictionary:
	return bases._answer(FRIEND, uid, data.merged({"n": 1}))


func _alone() -> void:
	bases._set_station("walls", -1, 2)
	bases._set_station("generator", 1, 2)
	bases._set_station("turret", 4, 1)
	learn("", 0)
	await ticks(45)
	var walls: float = bases.wall_hp()
	var damage: float = bases.turret_damage()
	ok("without a path nothing stands there", Talents.PATHS.all(func(path: String) -> bool: return bases.talent(path) == 0) and piece("ToolWall") == null)
	await learn("gunsmith", 2)
	ok("two perks bring a tool wall", bases.talent("gunsmith") == 1 and piece("ToolWall") != null)
	ok("turrets hit harder", is_equal_approx(bases.turret_damage(), damage * 1.1), [damage, bases.turret_damage()])
	await learn("gunsmith", 8)
	ok("eight bring the best one", bases.talent("gunsmith") == 3)
	bases.wear = {"b1": 50.0}
	var price: Vector2i = bases.mend_price()
	bases.paths = {"who": {}, "shelf": 0}
	ok("and make repairs cheaper", price.x < bases.mend_price().x and price.x > 0, [price, bases.mend_price()])
	bases.wear = {}
	await learn("fighter", 5)
	ok("a fighter has a training post instead", bases.talent("fighter") == 2 and piece("TrainingPost") != null and piece("ToolWall") == null)
	ok("walls hold more", is_equal_approx(bases.wall_hp(), walls * 1.2) and is_equal_approx(bases.part_hp("w1"), Catalog.tier_stat("walls", "hp", 2) * 1.2), [walls, bases.wall_hp()])


func _second_player() -> void:
	bases.clan_tag = "WOLF"
	ok("a stranger brings nothing", not says({"what": "path", "path": ["scavenger", 3]})["ok"] and bases.talent("scavenger") == 0)
	bases.crew[uid] = "Bo"
	bases.shared = true
	ok("a mate brings their own path", says({"what": "path", "path": ["scavenger", 2]})["ok"] and bases.talent("scavenger") == 2 and bases.talent("fighter") == 2 and piece("SupplyShelf") != null)
	says({"what": "path", "path": ["fighter", 3]})
	ok("only one at a time, and the better of two counts", bases.talent("scavenger") == 0 and bases.talent("fighter") == 3)
	says({"what": "path", "path": ["fighter", 1]})
	ok("a worse one takes nothing away", bases.talent("fighter") == 2)
	for junk: Variant in [null, 3, [], ["boss", 2], ["fighter"], ["fighter", "x"], [2, 2], ["gunsmith", 0]]:
		says({"what": "path", "path": junk})
	ok("nonsense is no path", (bases.paths["who"] as Dictionary).size() == 1)
	says({"what": "path", "path": ["scavenger", 99]})
	ok("no rank is higher than three", bases.talent("scavenger") == 3)
	var told := Rules.clean(JSON.parse_string(JSON.stringify(bases.pack())))
	ok("others hear of all of it", Talents.rank_of(told["paths"], "scavenger", told["uid"], true) == 3 and Talents.rank_of(told["paths"], "fighter", told["uid"], true) == 2, told["paths"])
	bases.toggle_share()
	ok("not while the base is not shared", bases.talent("scavenger") == 0 and piece("SupplyShelf") == null)
	bases.toggle_share()


func _shelf() -> void:
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	await face_it("scavenger")
	ok("an empty shelf says so", "Supply Shelf 3" in Facing.said(p), Facing.said(p))
	pack.add("bundle", 5)
	await ticks(3)
	ok("it takes what is carried", "Put 5 Bundles" in Facing.said(p), Facing.said(p))
	await press(0.1)
	ok("all of it", bases.on_shelf() == 5 and pack.count("bundle") == 0, [bases.on_shelf(), pack.count("bundle")])
	p.player.take_weapon("m4")
	p.player._ammo["m4"]["reserve"] = 10
	var bandages: int = p.survival.satchel.bandages
	await ticks(3)
	await press(0.1)
	ok("one is a magazine and a bandage", bases.on_shelf() == 4 and p.survival.satchel.bandages == bandages + 1 and p.player._ammo["m4"]["reserve"] == 10 + int(Weapons.spec("m4")["mag"]), [bases.on_shelf(), p.survival.satchel.bandages - bandages])
	pack.add("bundle", 2)
	await ticks(3)
	await press(1.0)
	ok("a hold adds more", bases.on_shelf() == 6 and pack.count("bundle") == 0, bases.on_shelf())
	ok("a mate takes one", says({"what": "shelf", "put": -1})["put"] == -1 and bases.on_shelf() == 5)
	ok("never more than one", says({"what": "shelf", "put": -30})["put"] == -1 and bases.on_shelf() == 4)
	ok("and only fills it to the brim", says({"what": "shelf", "put": 99})["put"] == 32 and bases.on_shelf() == 36)
	ok("a full one takes nothing", not says({"what": "shelf", "put": 1})["ok"])
	ok("as many lie on it", piece("SupplyShelf").get_node(^"Goods").multimesh.visible_instance_count == 36)
	ok("a raid can empty some of it", bases.lose_shelf(20) == 20 and bases.on_shelf() == 16)
	says({"what": "path", "path": ["scavenger", 1]})
	ok("a smaller shelf gives less, and keeps the rest", bases.on_shelf() == 12 and bases.paths["shelf"] == 16)
	ok("also when somebody takes one", says({"what": "shelf", "put": -1})["put"] == -1 and bases.paths["shelf"] == 15, bases.paths["shelf"])
	var full: Array = [p.player._ammo["m4"]["reserve"], p.survival.satchel.bandages]
	p.player._ammo["m4"]["reserve"] = SkillTrees.most_reserve("m4")
	p.survival.satchel.bandages = p.survival.Catalog.MOST
	bases.take_bundle()
	ok("somebody with no room keeps the bundle", pack.count("bundle") == 1 and p.survival.satchel.bandages == p.survival.Catalog.MOST, pack.count("bundle"))
	ok("and does not open it from the backpack", not p.logistics.open_bundle())
	pack.spend("bundle")
	p.player._ammo["m4"]["reserve"] = full[0]
	p.survival.satchel.bandages = full[1]
	says({"what": "path", "path": ["scavenger", 3]})
	bases._asked[50] = {"peer": FRIEND, "what": "shelf", "hardware": 0, "scrap": 0, "spent": "", "put": 3, "do": ""}
	bases._hear_answer(FRIEND, {"n": 50, "ok": true, "put": 1})
	ok("what did not fit in a friend's shelf comes back", pack.count("bundle") == 2, pack.count("bundle"))
	if shots != "":
		await face_it("scavenger")
		await shot("supply_shelf")


func _workout() -> void:
	SkillTrees._warm_until = 0
	var pool: float = p.player.brawl.max_stamina()
	await face_it("fighter")
	ok("the post offers a workout", "Hold to Work Out" in Facing.said(p), Facing.said(p))
	var kicks: int = p.player.brawl.kicks
	_key(true)
	await ticks(20)
	if shots != "":
		await eyes(false)
		await ticks(40)
		await shot("training_post")
	await ticks(140)
	_key(false)
	await ticks(3)
	ok("three kicks at it", p.player.brawl.kicks == kicks + 3, p.player.brawl.kicks - kicks)
	ok("and the stamina is up by a fifth for fifteen minutes", is_equal_approx(p.player.brawl.max_stamina(), pool * 1.2) and absf(SkillTrees.workout_left() - 900.0) < 30.0, [pool, p.player.brawl.max_stamina(), SkillTrees.workout_left()])
	SkillTrees.even_fight = true
	ok("not in a match", is_equal_approx(SkillTrees.modifier("melee_damage_mult"), 1.0))
	SkillTrees.even_fight = false
	SkillTrees._warm_until = 0


func _tools() -> void:
	await learn("gunsmith", 5)
	await face_it("gunsmith")
	ok("the tool wall says what it does", "Tool Wall 2" in Facing.said(p), Facing.said(p))
	await ticks(40)
	ok("parts are cheaper beside it", is_equal_approx(SkillTrees.bench_scale, 0.8), SkillTrees.bench_scale)
	bases.wear = {"b1": 60.0, "w2": 70.0}
	await ticks(3)
	ok("it repairs everything", "Repair the Whole Base" in Facing.said(p), Facing.said(p))
	if shots != "":
		await shot("tool_wall")
	await press(1.0)
	ok("at once", bases.wear.is_empty(), bases.wear)
	if shots != "":
		var at: Vector3 = bases.core_at()
		learn("fighter", 8)
		says({"what": "path", "path": ["scavenger", 3]})
		bases.paths["who"][ClanPass.uid_of("e".repeat(64))] = ["gunsmith", 3]
		bases._raise()
		await go(at + Vector3(0, 0, 7.5).rotated(Vector3.UP, bases._yaw))
		await eyes(false)
		await turn_to(p.zone.to_global(bases.core_at() + Vector3.UP * 1.0))
		await ticks(60)
		await shot("all_three")
		bases.paths["who"].erase(ClanPass.uid_of("e".repeat(64)))
		await learn("gunsmith", 5)
	await go(bases.core_at() + Vector3(60, 0, 0))
	await ticks(45)
	ok("and as dear as ever away from it", is_equal_approx(SkillTrees.bench_scale, 1.0), SkillTrees.bench_scale)


func _kept() -> void:
	var was: Dictionary = bases.paths.duplicate(true)
	bases.save_state()
	bases.paths = {}
	bases.load_state()
	ok("it is all there after a restart", bases.paths == was, [was, bases.paths])
	bases.drop_mate(uid)
	ok("whoever is let go takes their path along", bases.talent("scavenger") == 0 and not (bases.paths["who"] as Dictionary).has(uid))


## The same in somebody else's base.
func _guest() -> void:
	await learn("gunsmith", 5)
	var row: Dictionary = bases.pack()
	var at: Vector3 = bases.core_at()
	bases.wipe()
	bases._raise()
	row["uid"] = uid
	row["crew"] = {ClanPass.uid(): "Me"}
	row["shared"] = true
	row["paths"] = {"who": {uid: ["scavenger", 2]}, "shelf": 7}
	bases.set_process(false)  # Alone in the world it would forget them again.
	bases._follow_guest(FRIEND, Rules.clean(row))
	await go(at + Vector3(0, 0, 3))
	var guest: Node3D = bases.guests[FRIEND]
	guest.mind_distance()
	ok("their shelf is seen, with what is on it", guest.talent("scavenger") == 2 and piece("SupplyShelf", guest) != null and piece("SupplyShelf", guest).get_node(^"Goods").multimesh.visible_instance_count == 7)
	bases._paths_wait = 0.0
	bases._path_told.clear()
	bases._asked.clear()
	bases._mind_paths(0.1)
	ok("their game is told what this player brings", bases._asked.values().any(func(asked: Dictionary) -> bool: return asked["what"] == "path"), bases._asked)
	row["paths"]["who"][ClanPass.uid()] = Talents.mine()
	row["paths"]["shelf"] = 6
	bases._follow_guest(FRIEND, Rules.clean(row))
	ok("and what comes back shows", guest.talent("gunsmith") == 2 and piece("ToolWall", guest) != null and piece("SupplyShelf", guest).get_node(^"Goods").multimesh.visible_instance_count == 6)
	bases._asked.clear()
	bases._path_told.clear()
	bases._paths_wait = 0.0
	bases._mind_paths(0.1)
	ok("they are not told twice", bases._asked.is_empty())


## As a keyboard sends it. Pressed straight from a physics step, one is missed now and then.
func _key(down: bool) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = down
	Input.parse_input_event(event)
