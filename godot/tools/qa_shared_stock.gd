extends "res://tools/qa_money.gd"
## What was emptied stays empty, and how it comes to have something in it again.
## godot --headless --path godot res://tools/qa_shared_stock.tscn -- --no-signin
## What several players see of each other's searches is in qa_coop_shared_net.gd.

const Rules := preload("res://scripts/world_gen/stock/world_stock.gd")
const Keeper := preload("res://scripts/world_gen/stock/stock_keeper.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const BOOK := "user://qa_shared_stock_book.json"
const HOUR := 3600.0


func _file(id: String) -> String:
	return "user://qa_shared_stock_%s.json" % id


func _files() -> Array[String]:
	return super() + ([BOOK] as Array[String])


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	_check_numbers()
	_check_thin()
	_check_bands()
	_check_book()
	await _start()
	clear_all()
	await ticks(40)
	await _check_world()
	p.queue_free()
	await ticks(5)
	_clean_up()
	print("%s  qa_shared_stock  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _rules() -> Rules:
	var rules := Rules.new()
	rules.path = ""
	rules.dice.seed = 11
	return rules


## So many containers in a row through a place.
func _row_of(place: StringName, count: int) -> Array[int]:
	var keys: Array[int] = []
	for i in count:
		keys.append(Rules.key_of(Places.stand([place, i * 3.0 - 30.0, 12.0])))
	return keys


func _empty_all(rules: Rules, keys: Array[int]) -> void:
	for key in keys:
		rules.open(key, [["ammo", 1]], Rules.spot_of(key))
	rules.news()


func _filled(rules: Rules, keys: Array[int]) -> int:
	return keys.filter(func(key: int) -> bool: return not rules.is_empty(key)).size()


func _check_numbers() -> void:
	var worst := 0.0
	for at: Vector3 in [Vector3(-5210.4, 33.2, 4801.7), Vector3(0, 0, 0), Vector3(6120.05, -14.6, -5333.33), Vector3(12.3, 310.0, -0.1)]:
		var key := Rules.key_of(at)
		worst = maxf(worst, Rules.spot_of(key).distance_to(at))
		ok("the number of a place survives JSON", int(JSON.parse_string(JSON.stringify([key]))[0]) == key and Rules.is_key(key), key)
	ok("and says where it is", worst < 0.25, worst)


func _check_thin() -> void:
	var rules := _rules()
	var rows := [["gun", 1, "ak", Rarity.Tier.LEGENDARY], ["armor", 50], ["swap", 100, "till"], ["scrap", 10]]
	ok("a first haul is all there", Rules.thin(rows, 1.0, rules.dice) == rows)
	var guns := 0
	var best := 0
	var most := 0
	var poor := 0
	for i in 400:
		var left := Rules.thin(rows, 0.6, rules.dice)
		most = maxi(most, left.filter(func(row: Array) -> bool: return row[0] == "swap")[0][1])
		poor += int(left.all(func(row: Array) -> bool: return row[0] in ["swap", "scrap"]))
		for row: Array in left:
			if row[0] == "gun":
				guns += 1
				best = maxi(best, row[3])
	ok("what is left later is less, with few guns and no great ones", guns > 60 and guns < 180 and best == Rarity.Tier.RARE and most < 100, [guns, best, most])
	ok("but never next to nothing", poor == 0, poor)
	ok("and what held nothing holds nothing", Rules.thin([], 0.5, rules.dice) == [])


func _check_bands() -> void:
	var rules := _rules()
	var keys := _row_of(&"main_street", 60)
	var from := Rules.spot_of(keys[0])
	ok("somebody far off opens nothing", rules.open(keys[0], [["ammo", 1]], from + Vector3(30, 0, 0)) == null and not rules.is_empty(keys[0]))
	ok("the first has it, and the next nothing", rules.open(keys[0], [["ammo", 1]], from) == [["ammo", 1]] and rules.open(keys[0], [["ammo", 1]], from) == null)
	_empty_all(rules, keys)
	var here := Places.stand([&"main_street", 0.0, 12.0])
	for i in 12 * 60:
		rules.tick(60.0, [here])
	ok("nothing comes back while a player is about, not in twelve hours", _filled(rules, keys) == 0, _filled(rules, keys))
	var steps: Array[int] = []
	var jump := 0
	for i in 24 * 60:
		var was := _filled(rules, keys)
		rules.tick(60.0, [])
		jump = maxi(jump, _filled(rules, keys) - was)
		if i % 60 == 59:
			steps.append(_filled(rules, keys))
	ok("without one it comes back bit by bit", steps[0] < 60 and steps[-1] >= 54 and jump <= 14, [steps, jump])
	ok("and never as full as it was", keys.all(func(key: int) -> bool: return rules.parts[key] <= Rules.QUIET_MOST), rules.parts.values().max())
	var quiet := _rules()
	var crowd := _rules()
	for one: Rules in [quiet, crowd]:
		_empty_all(one, keys)
	for i in 24 * 60:
		crowd.busy[&"main_street"] = 160.0
		quiet.busy[&"main_street"] = 0.0
		quiet.tick(60.0, [])
		crowd.tick(60.0, [])
	var sums := [quiet, crowd].map(func(one: Rules) -> float: return one.parts.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0) / 60.0)
	ok("a place that is always searched stays thin", sums[1] < sums[0] * 0.75 and sums[1] > 0.2, sums)
	var hours: Array[float] = []
	for turn in 12:
		var one := _rules()
		one.dice.seed = turn
		_empty_all(one, keys)
		var gone := 0.0
		while _filled(one, keys) < 20 and gone < 48.0 * HOUR:
			one.tick(60.0, [])
			gone += 60.0
		hours.append(snappedf(gone / HOUR, 0.1))
	hours.sort()
	print("hours until a third of 60 has something in it again: ", hours)
	ok("a third of a place is back within hours", hours[6] < 4.0 and hours[0] > 0.05, hours)


func _check_book() -> void:
	var rules := _rules()
	rules.path = BOOK
	var keys := _row_of(&"millbrook", 30)
	_empty_all(rules, keys)
	rules.save()
	var again := _rules()
	again.path = BOOK
	again.load_all(Time.get_unix_time_from_system())
	ok("a restart fills nothing", _filled(again, keys) == 0 and again.parts.size() == 30 and again.busy.size() == 1, again.parts.size())
	var later := _rules()
	later.path = BOOK
	later.load_all(Time.get_unix_time_from_system() + 30 * HOUR)
	ok("but the world goes on while nobody is in it", _filled(later, keys) > 15, _filled(later, keys))
	FileAccess.open(BOOK, FileAccess.WRITE).store_string("{nonsense")
	later.load_all(0.0)
	ok("a spoilt book only means full containers", later.parts.is_empty())


func _check_world() -> void:
	var stock: Keeper = p.stock
	var all := stock.things()
	var keys := {}
	var same: Array = []
	var wrong: Array = []
	for thing: Variant in all:
		var key := stock.key_of(thing)
		if keys.has(key):
			same.append(Rules.spot_of(key))
		keys[key] = thing
		if thing is Node3D and thing.get("grounded") == true:
			var gap: Vector3 = p.zone.to_local(thing.global_position) - Rules.spot_of(key)
			if Vector2(gap.x, gap.z).length() > 0.3 or absf(gap.y) > 2.5:
				wrong.append([thing.name, gap])
	ok("every container has a number of its own", same.is_empty() and all.size() > 300, [all.size(), same.slice(0, 5)])
	ok("that says where it stands", wrong.is_empty(), wrong.slice(0, 5))
	# One of each sort, opened by somebody else and filled again.
	put(town(0, 30))
	await ticks(60)
	var sorts := {}
	for thing: Variant in stock.things():
		var sort: String = thing["of"].name if thing is Dictionary else "%s %s" % [(thing.get_script() as Script).resource_path.get_file(), thing.title() if thing.has_method("title") else "can"]
		if thing.get("grounded") != false and not sorts.has(sort) and not Keeper.is_open(thing):
			sorts[sort] = thing
	var cash: int = p.trading.hardware
	var looted: int = Career.loot_crates + Career.wrecks_looted
	for sort: String in sorts:
		stock.rules._put(stock.key_of(sorts[sort]), 0.0)
	await ticks(150)
	ok("what is empty is seen to be", sorts.values().all(Keeper.is_open), sorts.keys().filter(func(sort: String) -> bool: return not Keeper.is_open(sorts[sort])))
	ok("and pays nobody here", p.loot.loose.filter(func(one: Node) -> bool: return one.passing).is_empty() and p.trading.hardware == cash and Career.loot_crates + Career.wrecks_looted == looted)
	for sort: String in sorts:
		stock.rules._put(stock.key_of(sorts[sort]), 0.5)
	await ticks(150)
	ok("what has something in it again is shut", not sorts.values().any(Keeper.is_open), sorts.keys().filter(func(sort: String) -> bool: return Keeper.is_open(sorts[sort])))
	print("sorts: ", sorts.keys())
	var pried: Variant = sorts.values().filter(func(thing: Variant) -> bool: return thing is Node and thing.get("style") == &"crate" and "_whole" in thing)
	for crate: Node in pried:
		ok("a crate has its lid again", crate.get_node_or_null(^"Lid") == null and crate.get_node_or_null(^"Hollow") == null and crate.search(), crate.name)
	# By the player's own hand.
	var crate: Node3D = p.loot.crates.filter(func(one: Node3D) -> bool: return one.grounded and not one.is_open)[0]
	p.loot.open(crate)
	await ticks(6)
	ok("the player's own is paid out", crate.is_open and p.loot.loose.any(func(one: Node) -> bool: return one.passing) and stock.is_empty(crate))
	p.loot.crates.map(func(one: Node3D) -> void: one.pickups.map(func(old: Node) -> void: old.queue_free()))
	await ticks(120)
	ok("and stays open", crate.is_open and Career.loot_crates + Career.wrecks_looted == looted + 1, Career.loot_crates + Career.wrecks_looted - looted)
	# The landmarks have crates of their own.
	var far: Node3D = p.landmarks.stores.crates[0]
	put(far.spot + Vector3(0, 0.3, 1.6))
	for i in 200:
		await get_tree().create_timer(0.05, true, false, true).timeout
		OS.delay_msec(20)
		if far.grounded:
			break
	p.landmarks.stores.open(far)
	ok("a crate at a landmark pays as well, and only once", far.is_open and not far.pickups.is_empty() and stock.is_empty(far) and p.loot.loose.all(func(one: Variant) -> bool: return one not in far.pickups), [far.grounded, far.is_open, far.pickups.size(), stock.is_empty(far)])
	stock.rules._put(stock.key_of(far), 0.5)
	stock._held.clear()
	await ticks(150)
	ok("and is filled like all others", not far.is_open)
