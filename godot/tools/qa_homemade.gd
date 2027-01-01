extends Node
## The nail bat, the pipe shotgun and the bottle silencer: made out of the pack, used up, and what
## they are worth.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_homemade.tscn -- --no-signin

const Wear := preload("res://scripts/gun_wear.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Bag := preload("res://scripts/trade/trade_bag.gd")
const Find := preload("res://scripts/world_gen/gun_find.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Ammo := preload("res://scripts/ballistics/ammo_types.gd")
const Melee := preload("res://scripts/melee.gd")
const Rounds := preload("res://scripts/ballistics/rounds.gd")

var fails := 0
var p: Node
var who: Node
var pack: RefCounted
var quick: RefCounted


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		who.health = who.max_health
		await get_tree().physics_frame


func _ready() -> void:
	_check_numbers()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	who = p.player
	await ticks(40)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	pack = p.logistics.pack
	quick = p.survival.quick
	await _check_bat()
	await _check_gun()
	await _check_bottle()
	_check_saves()
	_check_backpack()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _punch(kind: String) -> float:
	return float(Weapons.spec(kind)["damage"]) * float(Weapons.spec(kind).get("pellets", 1))


func _check_numbers() -> void:
	ok("the nail bat hits harder than the bat, and slower", _punch("nail_bat") > _punch("baseball_bat") and Weapons.cycle_time("nail_bat") > Weapons.cycle_time("baseball_bat") and Melee.DEFS.has("nail_bat"))
	ok("an axe still hits harder", _punch("fire_axe") > _punch("nail_bat"))
	for real: String in ["mossberg", "sawed_off", "ksg", "spas12"]:
		ok("the %s beats the pipe shotgun" % real, _punch(real) >= _punch("pipe_shotgun") and Weapons.spec(real)["mag"] > 1 and float(Rounds.GUNS[real][1]) > float(Rounds.GUNS["pipe_shotgun"][1]))
	ok("it takes slugs like any twelve gauge", not Ammo.kinds("pipe_shotgun").is_empty() and Ammo.kinds("pipe_shotgun") == Ammo.kinds("mossberg"))
	ok("it never jams, but gets dirty soon", Wear.jam_chance("pipe_shotgun", 0, 1.0) == 0.0 and Wear.fouls("pipe_shotgun") and roundi(Wear.DIRTY / Wear.per_shot("pipe_shotgun", 0)) in range(15, 40), Wear.DIRTY / Wear.per_shot("pipe_shotgun", 0))
	WeaponBuild.in_field = false
	ok("there is no bottle at the lobby's Gunsmith", WeaponBuild.parts("glock", "muzzle").all(func(row: Dictionary) -> bool: return row["id"] != "bottle"))
	var found := {}
	for i in 600:
		for part in Find.roll("glock") + Find.roll("m4"):
			found[part] = true
	ok("no gun is found with a bottle on it", not found.has("bottle") and found.size() > 3, found.keys())
	var seen := {}
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	for i in 200:
		for style: StringName in [&"tool_chest", &"parts_crate", &"pantry", &"cooler"]:
			for row: Array in Gear.roll(style, &"", dice):
				seen[str(row)] = true
	ok("what it takes lies in boxes", ["nails", "pipe", "soda_bottle"].all(func(id: String) -> bool: return seen.keys().any(func(row: String) -> bool: return '"%s"' % id in row)), seen.size())


## Begin a job and wait until it is over.
func _make(id: String) -> bool:
	p.survival.wrap_left = 0.0
	who._fire_cd = 0.0  # Blows that only the test struck.
	if not quick.make(id):
		return false
	await ticks(roundi(Homemade.seconds(id) * 60.0) + 20)
	return true


func _carry(kinds: Array) -> void:
	for kind: String in who.owned_weapons.duplicate():
		if kind not in kinds:
			who.drop_weapon(kind)
	for kind: String in kinds:
		if kind not in who.owned_weapons:
			who.take_weapon(kind, 0)
	pack.slots.clear()
	await ticks(5)


func _check_bat() -> void:
	await _carry(["glock"])
	pack.add("nails", 2)
	ok("no nail bat without a bat", not await _make("make_nail_bat") and pack.count("nails") == 2)
	await _carry(["glock", "baseball_bat"])
	ok("and none without nails", not await _make("make_nail_bat"))
	pack.add("nails", 2)
	ok("with both it can be made", Homemade.offer("nails", who, pack, 0) == "Make" and await _make("make_nail_bat"))
	ok("the bat has become a nail bat", who.weapon == "nail_bat" and "baseball_bat" not in who.owned_weapons and pack.count("nails") == 1, who.owned_weapons)
	ok("good nails are not replaced", not await _make("make_nail_bat") and pack.count("nails") == 1)
	for i in 30:
		who._bite(1.0)
	ok("half the nails are left after thirty hits", absf(Homemade.left_of("nail_bat") - 0.5) < 0.02, Homemade.left_of("nail_bat"))
	who.drop_weapon("nail_bat")
	who.take_weapon("nail_bat")
	ok("laying it down makes it no newer", absf(Homemade.left_of("nail_bat") - 0.5) < 0.02)
	ok("a second box makes it as good as new", Homemade.offer("nails", who, pack, 0) == "New nails" and await _make("make_nail_bat") and Homemade.left_of("nail_bat") == 1.0 and pack.count("nails") == 0, [Homemade.offer("nails", who, pack, 0), Homemade.refusal("make_nail_bat", who, pack, 0), Homemade.left_of("nail_bat"), pack.count("nails")])
	for i in 61:
		who._bite(1.0)
	await ticks(3)
	ok("in the end it is a plain bat again", who.weapon == "baseball_bat" and "nail_bat" not in who.owned_weapons, who.owned_weapons)
	await _carry(["glock", "baseball_bat", "nail_bat"])
	who.equip_weapon("nail_bat")
	Homemade.left["nail_bat"] = 0.001
	who._bite(1.0)
	await ticks(3)
	ok("with another bat on the back there is still only one", who.owned_weapons.count("baseball_bat") == 1 and "nail_bat" not in who.owned_weapons and who.weapon == "baseball_bat", who.owned_weapons)


func _check_gun() -> void:
	await _carry(["glock"])
	p.trading.scrap = 100
	pack.add("pipe", 2)
	pack.add("nails", 1)
	ok("no pipe shotgun without tape", not await _make("make_pipe_shotgun") and p.trading.scrap == 100)
	pack.add("duct_tape", 1)
	p.trading.scrap = 2
	ok("nor without scrap", not await _make("make_pipe_shotgun"))
	p.trading.scrap = 100
	quick.make("make_pipe_shotgun")
	await ticks(60)
	p.survival.on_hurt(5.0)
	await ticks(600)
	ok("a blow stops the work, and nothing is lost", "pipe_shotgun" not in who.owned_weapons and pack.count("pipe") == 2 and p.trading.scrap == 100)
	var cost := Homemade.scrap_for("make_pipe_shotgun")
	ok("with everything there it is made", await _make("make_pipe_shotgun") and who.weapon == "pipe_shotgun" and pack.count("pipe") + pack.count("nails") + pack.count("duct_tape") == 0 and p.trading.scrap == 100 - cost, [who.weapon, p.trading.scrap])
	ok("one shell in it and a few more", who._ammo["pipe_shotgun"]["mag"] == 1 and who._ammo["pipe_shotgun"]["reserve"] == Homemade.SHELLS, who._ammo["pipe_shotgun"])
	who.set_loot_rarity("pipe_shotgun", 4)
	ok("nothing makes it a better gun", who.loot_rarity_of("pipe_shotgun") == Rarity.Tier.COMMON)
	ok("no Gunsmith part fits it", not WeaponBuild.supports("pipe_shotgun"))
	pack.add("pipe", 2)
	pack.add("nails", 1)
	pack.add("duct_tape", 1)
	ok("nobody carries two", not await _make("make_pipe_shotgun") and pack.count("pipe") == 2)
	var clean := 0
	var dirty := 0
	for i in 400:
		clean += int(Homemade.misfires(who))
	who.wear.dirt["pipe_shotgun"] = 1.0
	Homemade.dice.seed = 7
	for i in 400:
		dirty += int(Homemade.misfires(who))
	ok("a clean one always goes off, a filthy one not always", clean == 0 and dirty in range(30, 90), [clean, dirty])
	who.wear.clean("pipe_shotgun")
	who._reload_left = 0.0
	who._fire_cd = 0.0
	Input.action_press("attack")
	await ticks(4)
	Input.action_release("attack")
	ok("it fires its one shell", who._ammo["pipe_shotgun"]["mag"] == 0, who._ammo["pipe_shotgun"])
	who._start_reload()
	await ticks(260)
	ok("and the next one goes in", who._ammo["pipe_shotgun"]["mag"] == 1 and who._ammo["pipe_shotgun"]["reserve"] == Homemade.SHELLS - 1, who._ammo["pipe_shotgun"])


func _check_bottle() -> void:
	_learn([])
	await _carry(["glock", "m4"])
	who.equip_weapon("glock")
	pack.add("soda_bottle", 2)
	ok("bottles alone are litter", not await _make("make_bottle"))
	pack.add("duct_tape", 1)
	ok("with tape they become two silencers", await _make("make_bottle") and pack.count("part_bottle") == 2 and pack.count("soda_bottle") == 0 and pack.count("duct_tape") == 0, pack.count("part_bottle"))
	var loud := WeaponBuild.stimuli_scale("glock")
	ok("one is taped on", await _make("tape_bottle") and GunParts.at("glock", "muzzle") == "bottle" and pack.count("part_bottle") == 1, GunParts.on("glock"))
	ok("and it is quiet", WeaponBuild.suppressed("glock") and WeaponBuild.stimuli_scale("glock") < loud * 0.6, [loud, WeaponBuild.stimuli_scale("glock")])
	var fresh := WeaponBuild.hush("glock")
	var shots := 0
	while GunParts.at("glock", "muzzle") == "bottle" and shots < 200:
		if shots == 12:
			ok("it gets louder with use", WeaponBuild.hush("glock") > fresh * 1.1, [fresh, WeaponBuild.hush("glock")])
		Homemade.shot(who)
		shots += 1
	ok("it bursts after eighteen shots", shots == 18 and not WeaponBuild.suppressed("glock") and pack.count("part_bottle") == 1, shots)
	who.equip_weapon("m4")
	GunParts.fit("glock", "bottle", pack)
	var plain := Homemade.shots_in("glock")
	_learn(["can_maker"])
	ok("one of a Suppressor maker lasts twice as long", is_equal_approx(Homemade.shots_in("glock"), plain * 2.0), [plain, Homemade.shots_in("glock")])
	_learn([])
	GunParts.lose("glock", "bottle")
	pack.add("part_bottle", 1)
	ok("the other goes onto the rifle in hand", await _make("tape_bottle") and GunParts.at("m4", "muzzle") == "bottle")
	pack.add("part_bottle", 1)
	GunParts.take_off("m4", "muzzle")
	Homemade.left["bottle:glock"] = 0.2
	DevMode.save()
	pack.add("part_bottle", 1)
	GunParts.fit("glock", "bottle", pack)
	var file := ConfigFile.new()
	file.load(DevMode.SAVE_PATH)
	ok("a fresh one is saved as fresh", not file.get_value("loadout", "homemade", {}).has("bottle:glock"), file.get_value("loadout", "homemade", {}))
	GunParts.lose("glock", "bottle")
	ok("taken off it is torn and gone", GunParts.at("m4", "muzzle") != "bottle" and pack.count("part_bottle") == 1, pack.count("part_bottle"))
	ok("a suppressor that is on stays on", _with_suppressor() and Homemade.bottle_gun(who) != "m4", Homemade.bottle_gun(who))
	_carry(["glock", "m4"])


func _learn(ids: Array) -> void:
	p.skill_trees.unlocked.assign(ids)
	p.skill_trees._rebuild_mods()
	p.skill_trees.changed.emit()


func _with_suppressor() -> bool:
	WeaponBuild.set_field("m4", ["suppressor"])
	return GunParts.at("m4", "muzzle") == "suppressor"


func _check_saves() -> void:
	Homemade.left = {"nail_bat": 0.4, "bottle:glock": 0.25}
	DevMode.save()
	Homemade.left.clear()
	Homemade.load_state({"nail_bat": 0.4, "bottle:glock": 0.25, "junk": 3.0, "bottle:m4": "x"})
	ok("what is left of each is read back, and nothing else", Homemade.left.size() == 2 and is_equal_approx(Homemade.left_of("bottle:glock"), 0.25), Homemade.left)
	var file := ConfigFile.new()
	file.load(DevMode.SAVE_PATH)
	ok("and it is in the saved game", file.get_value("loadout", "homemade", {}).get("nail_bat", 0.0) == 0.4, file.get_value("loadout", "homemade", {}))
	Homemade.left.clear()


func _check_backpack() -> void:
	for id: String in ["nails", "pipe", "soda_bottle", "part_bottle", "nail_bat", "pipe_shotgun"]:
		ok("there is a picture of %s" % id, ResourceLoader.exists("res://assets/icons/items/%s.png" % id))
	for id: String in ["nails", "pipe", "soda_bottle"]:
		ok("%s can be swapped" % id, Bag.PACK.has(id) and Bag.WHAT_FOR.has(id))
	var bag := Bag.new(p, who)
	ok("a pipe shotgun is worth little to a trader", bag.quality("pipe_shotgun") < 40.0, bag.quality("pipe_shotgun"))
