extends "res://tools/qa_base_siege.gd"
## What a base gives away, how word of it spreads and is forgotten, and how the place decides who
## comes at night. In the player's own world.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_pull.tscn -- --no-signin

const Pull := preload("res://scripts/player_bases/base_pull.gd")
const PackLife := preload("res://scripts/world_gen/pack_life.gd")


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	siege = bases.watch.attacks.siege
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	var spot := _spot()
	await stand(spot)
	ok("a core stands", bases.plant_core(spot), bases.last_error)
	p.trading.add_hardware(9000, "QA")
	p.trading.add_scrap(3000, "QA")
	ok("nobody knows of a new one", bases.stir == 0.0 and Pull.given(bases, 1.0).is_empty(), bases.stir)
	_check_gives()
	await _check_spreads()
	_check_place()
	await _check_night()
	_check_screen()
	await _check_moved()
	_check_row()
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func build(walls: int, bays: Dictionary) -> void:
	bases.walls_tier = walls
	bases._bays = {}
	for bay: String in bays:
		bases._bays[bay] = {"kind": bays[bay][0], "tier": bays[bay][1]}
	bases._raise()


func small() -> void:
	build(1, {"4": ["vault", 1], "0": ["generator", 1]})


func large() -> void:
	build(3, {"0": ["generator", 3], "1": ["turret", 3], "2": ["turret", 3], "3": ["turret", 3], "4": ["vault", 3], "5": ["gunsmith", 3], "6": ["armory", 3], "7": ["garage", 3], "8": ["home", 3], "9": ["tower", 3], "10": ["tower", 3], "11": ["bunkhouse", 3]})


func all_of_it() -> float:
	return Pull.reach(Pull.given(bases, 1.0))


func _check_gives() -> void:
	small()
	var little := all_of_it()
	var given := Pull.given(bases, 1.0)
	ok("a small one hums, shines and talks", given.has(Pull.Cause.GENERATOR) and given.has(Pull.Cause.LIGHTS) and given.has(Pull.Cause.PEOPLE), given)
	ok("nothing shines by day", not Pull.given(bases, 0.0).has(Pull.Cause.LIGHTS))
	bases.toggle_lamps()
	ok("with the lamps out the generator still runs", bases.powered() and not bases.lamps_on() and not Pull.given(bases, 1.0).has(Pull.Cause.LIGHTS) and all_of_it() < little)
	var burning: Array = bases._root.find_children("*", "GeometryInstance3D", true, false).filter(func(vis: Node3D) -> bool: return vis.has_meta(&"lit") and vis.visible)
	ok("and not one of them burns, at the gate either", burning.is_empty(), burning)
	bases.toggle_lamps()
	bases.smell()
	ok("cooking can be smelled", Pull.given(bases, 1.0).has(Pull.Cause.COOKING))
	bases._cooked = 0.0
	bases.stove_on = false
	bases.folk = [[1, 0, 100.0, 100.0], [2, 0, 100.0, 100.0]]
	ok("each who lives there is heard", Pull.given(bases, 1.0)[Pull.Cause.PEOPLE] > given[Pull.Cause.PEOPLE])
	bases.folk = []
	var open: float = given[Pull.Cause.GENERATOR]
	bases.walls_tier = 3
	ok("thicker walls muffle it", Pull.given(bases, 1.0)[Pull.Cause.GENERATOR] < open)
	large()
	ok("a large one carries a good deal further", all_of_it() > little * 1.3, [little, all_of_it()])
	var away := Pull.given(bases, 1.0, true)
	ok("one whose owner is away gives no more away than it did before all this", away[Pull.Cause.LIGHTS] <= 240.0 and away[Pull.Cause.GENERATOR] <= 290.0 * 1.25 and away.size() == 2, away)


func _check_spreads() -> void:
	small()
	bases.stir = 0.0
	WorldStimuli.darkness = 1.0
	await ticks(60 * 20)
	ok("word of it spreads, but not at once", bases.stir > 5.0 and bases.stir < 60.0, bases.stir)
	ok("until it is as far as it can be heard", absf(Pull.stirred(0.0, 300.0, 3000.0) - 300.0) < 1.0)
	ok("a dark one is forgotten more slowly than it was found", Pull.stirred(300.0, 0.0, 300.0) > 300.0 - Pull.stirred(0.0, 300.0, 300.0))
	bases.stir = 60.0
	bases.shut_down = true
	var was: float = bases.stir
	WorldStimuli.sound(WorldStimuli.Kind.GUNSHOT, p.zone.to_global(bases.core_at()), 90.0, self)
	await ticks(60 * 4)
	ok("a shot in the yard gets about fast", bases.stir > was + 3.0, [was, bases.stir])
	bases.shut_down = false


func size_at(core: Vector3) -> int:
	var kept: Vector3 = bases._at
	bases._at = core
	var many := Siege.size_for(bases, 1, p._packs, all_of_it())
	bases._at = kept
	return many


func _check_place() -> void:
	var town := Places.stand([&"main_street", 190.0, 100.0])
	var remote := Vector3.INF
	for n in 4000:
		var at := Vector3(randf_range(-2500, 2500), 0.0, randf_range(-2500, 2500))
		if Places.height_at(at.x, at.z) > 2.0 and Pull.near(at, p._packs, 600.0).is_empty():
			remote = at
			break
	ok("there are remote places", remote.is_finite())
	large()
	var far := size_at(remote)
	var near := size_at(town)
	small()
	print("SIZES small remote %d, small town %d, large remote %d, large town %d" % [size_at(remote), size_at(town), far, near])
	ok("the same base draws more of them by a town", near > far * 3 / 2, [far, near])
	ok("and a small one fewer than a large one, in either place", size_at(remote) < far and size_at(town) < near)
	var core := bases._at
	bases._at = town
	large()
	var noticed := Pull.near(town, p._packs, 450.0)
	var before_it := Siege.size_for(bases, 1, p._packs, 450.0)
	for row: Array in noticed:
		PackLife.take(p._packs[row[0]], 99.0)
	ok("fewer come once the town is cleared", Siege.size_for(bases, 1, p._packs, 450.0) < before_it, [before_it, Siege.size_for(bases, 1, p._packs, 450.0)])
	for row: Array in noticed:
		PackLife.give_back(p._packs[row[0]], 99.0)
	var up: Dictionary = p._packs[noticed[0][0]]
	up["awake"] = true
	ok("nobody is counted twice who is already up and about", Pull.near(town, p._packs, 450.0).size() == noticed.size() - 1)
	up["awake"] = false
	bases._at = core
	bases._raise()
	ok("nobody comes for one that nobody has noticed", Siege.size_for(bases, 4, p._packs, Pull.UNNOTICED - 1.0) == 0)


func _check_night() -> void:
	small()
	before(Siege.LEAD + 60.0)
	bases.stir = 50.0
	bases.shut_down = true
	siege._count = 0.0
	await ticks(30)
	ok("the board says that nobody will come", bases.watch.night.expected(bases) == 0 and bases.watch.night.when_words(bases).contains("Nobody"), bases.watch.night.when_words(bases))
	before(Siege.LEAD - 1.0)
	bases.stir = 50.0
	await ticks(60 * 22)
	ok("and nobody does", siege.rows.is_empty(), siege.rows)
	bases.shut_down = false
	large()
	before(Siege.LEAD + 40.0, 1)
	bases.stir = 460.0
	siege._count = 0.0
	await ticks(30)
	var said_so: int = bases.watch.night.expected(bases)
	var all: float = p._packs.reduce(func(sum: float, pack: Dictionary) -> float: return sum + float(pack.get("gone", 0.0)), 0.0)
	before(Siege.LEAD - 1.0, 0)
	bases.stir = 460.0
	ok("for a loud one they come", await until(func() -> bool: return siege.rows.has(0) and siege.rows[0]["slot"] >= 0, 600), siege.rows)
	ok("about as many as the board said", absi(siege.rows[0]["size"] - said_so) <= 3, [said_so, siege.rows[0]["size"]])
	var gone: float = p._packs.reduce(func(sum: float, pack: Dictionary) -> float: return sum + float(pack.get("gone", 0.0)), 0.0)
	ok("and they are missing where they lived", gone > all + 2.0, [all, gone])
	siege._call_off(0)


func _check_screen() -> void:
	bases.builder.show_builder(bases)
	var words: String = bases.builder._stir.text + " | " + bases.builder._causes.text
	ok("the screen says how far it is noticed and by what", words.contains("Noticed from") and words.contains("Generator") and words.contains("Lights"), words)
	bases.builder._lamps.pressed.emit()
	ok("and puts the lights out", bases.unlit and not bases.builder._causes.text.contains("Lights"), bases.builder._causes.text)
	bases.save_state()
	bases.load_state()
	ok("which is kept on disk, like how far word has spread", bases.unlit and bases.stir > 300.0, bases.stir)
	bases.toggle_lamps()
	bases.builder.close()


func _check_moved() -> void:
	before(Siege.LEAD + 900.0)
	await ticks(30)
	bases.stir = 200.0
	var to := Places.stand([&"camp", 330.0, 240.0])
	for n in 40:
		if bases.valid_surface(to)["ok"] and Attacks._flat(to, bases.core_at()) > 220.0:
			break
		to = Places.stand([&"camp", 300.0 + n * 12.0, 240.0])
	await stand(to)
	ok("the base moves", bases.move_core(to), bases.last_error)
	ok("and nobody over there has heard of it", bases.stir < 5.0, bases.stir)


func _check_row() -> void:
	bases.stir = 333.0
	bases.unlit = true
	var row := Rules.clean(bases.pack())
	ok("others are told", row["unlit"] and absf(row["stir"] - 333.0) <= 10.0, row["stir"])
	var old: Dictionary = bases.pack()
	for key: String in ["unlit", "stir", "stove"]:
		old.erase(key)
	row = Rules.clean(old)
	ok("a game from before says nothing of it", row["stir"] == -1.0 and not row["unlit"] and not row["stove"])
	old["stir"] = 1e9
	ok("and nonsense is cut short", Rules.clean(old)["stir"] == Pull.MOST_STIR)
	ok("so is what is said of the next night", Siege.checked_due([[3, 900], "x", [1], [4, -2]]) == {3: Siege.MOST_CAME, 4: 0})
