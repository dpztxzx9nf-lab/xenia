extends Node
## Bay layout, levels 1-5, specializations, moving a bay, and the save that keeps them.
## godot --headless --path godot res://tools/qa_bay_levels.tscn -- --no-signin

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Tactics := preload("res://scripts/player_bases/night_tactics.gd")

const SAVE := "user://qa_bay_levels.json"
const SKILL_SAVE := "user://qa_bay_levels_skills.json"

var fails := 0
var p: Node3D
var bases: Bases


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wipe() -> void:
	Save.path = SAVE
	SkillTrees.save_override = SKILL_SAVE
	for path: String in [SAVE, SKILL_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	_fund()
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	var spot := _spot()
	ok("a core plants", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	_check_levels()
	_check_branch()
	_check_move()
	_check_sync()
	_check_persist()
	if p:
		p.queue_free()
	await ticks(2)
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _spot() -> Vector3:
	var guesses: Array[Vector3] = [
		Places.stand([&"camp", 160.0, 120.0]),
		Places.stand([&"camp", 48.0, 36.0]),
		Vector3(90.0, Places.height_at(90.0, 70.0), 70.0),
	]
	for spot in guesses:
		if bool(bases.valid_surface(spot)["ok"]):
			return spot
	var flat := Vector3.INF
	var least := INF
	for x in range(-600, 700, 45):
		for z in range(-600, 600, 45):
			var spot := Vector3(x, Places.height_at(x, z), z)
			var low := INF
			var high := -INF
			for k in 8:
				var h := Places.height_at(x + sin(TAU * k / 8.0) * 12.0, z + cos(TAU * k / 8.0) * 12.0)
				low = minf(low, h)
				high = maxf(high, h)
			if spot.y < 1.0 or high - low > 4.0 or high - low >= least or not bool(bases.valid_surface(spot)["ok"]):
				continue
			least = high - low
			flat = spot
	return flat if flat.is_finite() else guesses[0]


func _fund() -> void:
	if bases.trade:
		bases.trade.add_hardware(20000, "QA")
		bases.trade.add_scrap(20000, "QA")


func _up(kind: String, bay: int, to: int, branch := "") -> bool:
	if bases.bay_of(bay).is_empty() and not bases.place_or_upgrade(kind, bay):
		return false
	while int(bases.bay_of(bay).get("tier", 0)) < to:
		var tier := int(bases.bay_of(bay)["tier"])
		if Catalog.has_branch(kind) and branch != "" and tier >= Catalog.BRANCH_FROM and String(bases.bay_of(bay).get("branch", "")) == "":
			if not bases.set_branch(bay, branch):
				return false
		if not bases.place_or_upgrade(kind, bay):
			return false
	if Catalog.has_branch(kind) and branch != "" and int(bases.bay_of(bay).get("tier", 0)) >= Catalog.BRANCH_FROM and String(bases.bay_of(bay).get("branch", "")) == "":
		return bases.set_branch(bay, branch)
	return int(bases.bay_of(bay)["tier"]) == to


func _check_levels() -> void:
	ok("every bay kind goes to level 5", Catalog.max_tier("generator") == 5 and Catalog.max_tier("gunsmith") == 5 and Catalog.max_tier("garage") == 5 and Catalog.max_tier("vault") == 5 and Catalog.max_tier("walls") == 5 and Catalog.max_tier("turret") == 5)
	ok("walls reach level 5", bases.place_or_upgrade("walls", -1) and bases.place_or_upgrade("walls", -1) and bases.place_or_upgrade("walls", -1) and bases.place_or_upgrade("walls", -1) and bases.place_or_upgrade("walls", -1) and bases.walls_tier == 5, bases.walls_tier)
	ok("level 5 walls hold more than level 3", Catalog.tier_stat("walls", "hp", 5) > Catalog.tier_stat("walls", "hp", 3))
	ok("wall climbs have a threshold for every wall level", Tactics.CROWD.size() >= Catalog.max_tier("walls") and Tactics.CROWD[bases.walls_tier - 1] > Tactics.CROWD[2], Tactics.CROWD)
	var gen := bases.snap_bay_for("generator")
	ok("a generator reaches level 5 after it specializes", _up("generator", gen, 5, "fuel"), bases.last_error)
	ok("level 5 pays more than level 3", Catalog.tier_stat("generator", "scrap_min", 5) > Catalog.tier_stat("generator", "scrap_min", 3))
	ok("the fuel branch pays more than the plain rig", bases.rig_rate().y > Catalog.tier_stat("generator", "scrap_min", 5), bases.rig_rate())
	var gun := bases.snap_bay_for("gunsmith")
	ok("a gunsmith reaches level 3 without a branch", _up("gunsmith", gun, 3), bases.last_error)
	ok("level 4 is refused until a branch is picked", not bases.place_or_upgrade("gunsmith", gun), bases.last_error)


func _check_branch() -> void:
	var gun := bases.snap_bay_for("gunsmith")
	ok("the gunsmith takes the ammo press", bases.set_branch(gun, "ammo_press") and bases.bay_branch(gun) == "ammo_press", bases.last_error)
	ok("and then reaches level 5", _up("gunsmith", gun, 5, "ammo_press"), bases.last_error)
	var garage := bases.snap_bay_for("garage")
	ok("the garage takes the fuel depot", _up("garage", garage, 3, "fuel_depot") and bases.branch_of("garage") == "fuel_depot", bases.last_error)
	ok("the fuel depot fills more than the plain pad", Catalog.branch_stat("garage", "fuel", 3, "fuel_depot") > Catalog.tier_stat("garage", "fuel", 3))
	var vault := bases.snap_bay_for("vault")
	ok("storage takes the trade post", _up("vault", vault, 3, "trade_post") and bases.branch_of("vault") == "trade_post", bases.last_error)
	ok("the trade post holds less than a vault of the same level", bases.vault_room() < int(Catalog.tier_stat("vault", "room", 3)))
	var scrap_was: int = p.trading.scrap
	var hardware_was: int = p.trading.hardware
	ok("the counter swaps scrap for hardware", bases.swap_scrap(8) and p.trading.scrap == scrap_was - 8 and (p.trading.hardware == hardware_was + 1 or bases.stash_hardware >= 1), [p.trading.scrap, p.trading.hardware, bases.stash_hardware])
	bases.use_vault()
	var stored_h: int = bases.stash_hardware
	var stored_s: int = bases.stash_scrap
	ok("a trade post still stores what is carried", stored_h + stored_s > 0, [stored_h, stored_s])
	ok("and still lets some of it back out", bases.withdraw_vault(mini(1, stored_h), mini(2, stored_s)) and bases.stash_hardware == stored_h - mini(1, stored_h) and bases.stash_scrap == stored_s - mini(2, stored_s), [bases.stash_hardware, bases.stash_scrap])
	var paid_h: int = p.trading.hardware
	var paid_s: int = p.trading.scrap
	ok("changing a specialization costs materials", bases.set_branch(vault, "vault") and bases.branch_of("vault") == "vault" and p.trading.hardware < paid_h and p.trading.scrap < paid_s, [p.trading.hardware, p.trading.scrap, bases.last_error])
	ok("a vault holds more than the plain store", bases.vault_room() > int(Catalog.tier_stat("vault", "room", 3)))


func _check_move() -> void:
	var from := bases._bay_with("gunsmith")
	var to := -1
	for i in Catalog.RING:
		if bases.bay_of(i).is_empty() and Catalog.fits("gunsmith", i) and not Catalog.hindered("gunsmith", i, bases._bays):
			to = i
			break
	ok("there is an empty slot for the gunsmith", to >= 0, to)
	var branch := bases.bay_branch(from)
	var tier := int(bases.bay_of(from)["tier"])
	ok("the gunsmith moves to that slot", bases.move_bay(from, to) and bases.bay_of(from).is_empty() and String(bases.bay_of(to).get("kind", "")) == "gunsmith", bases.last_error)
	ok("and keeps its level and branch", int(bases.bay_of(to)["tier"]) == tier and bases.bay_branch(to) == branch, bases.bay_of(to))
	ok("a taken slot refuses the move", not bases.move_bay(to, bases._bay_with("generator")))


func _check_sync() -> void:
	var row := Rules.clean(bases.pack())
	var gun := bases._bay_with("gunsmith")
	ok("the shared row keeps level and branch", int(row["bays"][str(gun)]["tier"]) == 5 and String(row["bays"][str(gun)].get("branch", "")) == "ammo_press", row["bays"].get(str(gun)))
	ok("the shared row keeps walls at level 5", int(row["walls"]) == 5, row["walls"])


func _check_persist() -> void:
	bases.save_state()
	var before := bases._bays.duplicate(true)
	bases._bays.clear()
	bases.walls_tier = 0
	bases.load_state()
	ok("levels and branches survive a save", bases._bays.size() == before.size() and bases.walls_tier == 5, [bases.walls_tier, bases._bays])
	var gun := bases._bay_with("gunsmith")
	ok("the moved gunsmith is still specialized", gun >= 0 and bases.bay_branch(gun) == "ammo_press" and int(bases.bay_of(gun)["tier"]) == 5, bases.bay_of(gun))
