extends Node
## Hordes in the player's own world: the roads they walk, what turns, holds and gathers them, who
## comes up near a player and in what place, the end of one, a base on their way, and a new host.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_hordes.tscn -- --no-signin

const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const View := preload("res://scripts/world_gen/hordes/horde_view.gd")
const PackLife := preload("res://scripts/world_gen/pack_life.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")

const SAVE := "user://qa_hordes.json"
const NOBODY := [Vector3(9000, 0, 9000)]

var fails := 0
var p: Node3D
var hordes: Hordes
var roads: WorldRoadSplines


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		await get_tree().physics_frame


func until(done: Callable, most: int) -> bool:
	for i in most:
		if done.call():
			return true
		await ticks(1)
	return done.call()


func _wipe() -> void:
	Save.path = SAVE
	SkillTrees.save_override = "user://qa_hordes_skills.json"
	for path: String in [SAVE, SkillTrees.save_override]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	hordes = p.hordes
	roads = Places.field().roads
	WorldStimuli.darkness = 0.0
	_check_start()
	_quiet()
	_check_roads()
	_check_noise()
	_check_lights()
	_check_gathering()
	_check_setting_off()
	_check_camp()
	_check_handed_over()
	await _check_near()
	await _check_base()
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _quiet() -> void:
	WorldStimuli._sounds.clear()
	for slot: int in hordes.bands.keys():
		hordes.end(slot)
	hordes.heed.clear()
	for pack: Dictionary in p._packs:
		pack["gone"] = 0.0


## So many seconds, all at once, with nobody near. `each` is called every second.
func pass_time(seconds: int, each := Callable()) -> void:
	for i in seconds:
		WorldStimuli.skip(1.0)
		for k in 5:
			hordes.tick(0.2, NOBODY)
		if each.is_valid() and each.call() == true:
			return


func on_road(line: StringName, step: int, dir: int, many := 16) -> int:
	var road := roads.line(line)
	var i: int = road["first"] + step
	return hordes.start(roads.point(i), many, {"road": roads.lines.find(road), "i": i, "dir": dir})


func at(slot: int) -> Vector2:
	return Hordes._flat(hordes.row(slot)["at"])


func shoot(spot: Vector2) -> void:
	WorldStimuli.gunshot("m4", p.zone.to_global(Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y)), false, self)


func _check_start() -> void:
	ok("two hordes are on the road from the start", hordes.bands.size() == 2 and hordes.bands.values().all(func(band: Dictionary) -> bool: return band["road"] >= 0), hordes.bands.keys().map(func(slot: int) -> int: return hordes.size_of(slot)))
	ok("neither is near the camp", hordes.bands.keys().all(func(slot: int) -> bool: return at(slot).length() > 500.0), hordes.bands.keys().map(func(slot: int) -> int: return roundi(at(slot).length())))


func _check_roads() -> void:
	var slot := on_road(&"bay_highway", 200, -1)
	var from := at(slot)
	var widest := [0.0]
	pass_time(300, func() -> void: widest[0] = maxf(widest[0], roads.gap_at(at(slot).x, at(slot).y)))
	ok("a horde keeps to its road and to its pace", widest[0] < 8.0 and absf(from.distance_to(at(slot)) - 300.0 * Hordes.PACE) < 60.0, [widest[0], from.distance_to(at(slot))])
	# From here to the town no other road leaves this one, where it could turn off.
	slot = on_road(&"bay_highway", 70, -1)
	var seen := {}
	pass_time(1500, func() -> void: seen[roads.lines[hordes.bands[slot]["road"]]["id"]] = true)
	ok("where roads meet it goes straight on", seen.has(&"valley_highway") and seen.size() == 2, seen.keys())
	_quiet()
	slot = on_road(&"lookout_fire_road", 490, 1)
	pass_time(120)
	ok("where one ends it turns back", hordes.bands[slot]["dir"] == -1 and roads.lines[hordes.bands[slot]["road"]]["id"] == &"lookout_fire_road", hordes.bands[slot])
	_quiet()


func _check_noise() -> void:
	var slot := on_road(&"bay_highway", 200, -1)
	var spot := at(slot) + Vector2(220, 40)
	shoot(spot)
	pass_time(3)
	ok("gunfire turns it off the road", hordes.bands[slot]["why"] == Hordes.Why.SHOTS and hordes.bands[slot]["goal"].distance_to(spot) < 1.0, hordes.bands[slot]["goal"])
	var nearest := [INF]
	pass_time(200, func() -> bool:
		nearest[0] = minf(nearest[0], at(slot).distance_to(spot))
		return hordes.bands[slot]["why"] == Hordes.Why.ROAD)
	ok("it goes and looks, and then on along the road", nearest[0] < 10.0 and hordes.bands[slot]["why"] == Hordes.Why.ROAD, nearest)
	# Somebody drives ahead of it, slowly enough to be followed.
	var lead := at(slot)
	for i in 60:
		lead += Vector2(0, 3.0)
		if i % 8 == 0:
			WorldStimuli.engine(p.zone.to_global(Vector3(lead.x, Places.height_at(lead.x, lead.y), lead.y)), 0.4, self)
		pass_time(1)
	ok("an engine leads it away", hordes.bands[slot]["why"] == Hordes.Why.ENGINE and at(slot).distance_to(lead) < 110.0, at(slot).distance_to(lead))
	WorldStimuli._sounds.clear()
	WorldStimuli.gunshot("m4", p.zone.to_global(Vector3(at(slot).x + 200.0, 0, at(slot).y)), true, self)
	var goal: Vector2 = hordes.bands[slot]["goal"]
	pass_time(2)
	ok("a silenced shot that far off does not", hordes.bands[slot]["goal"].distance_to(goal) < 1.0 or hordes.bands[slot]["why"] == Hordes.Why.ROAD)
	_quiet()


func _check_lights() -> void:
	var gens: Node3D = p.poi_gens
	var i: int = gens.index_of(&"desert_rose_motel")
	var there := Hordes._flat(gens.generator_at(i))
	var was: bool = gens.rows[i]["on"]
	gens.rows[i]["on"] = true
	var slot := on_road(&"scrubland_highway", 310, -1)
	pass_time(5)
	ok("by day nobody sees that a place has power", hordes.bands[slot]["why"] == Hordes.Why.ROAD, at(slot).distance_to(there))
	WorldStimuli.darkness = 1.0
	pass_time(5)
	ok("at night its lights draw a horde", hordes.bands[slot]["why"] == Hordes.Why.LIGHTS, hordes.bands[slot]["why"])
	pass_time(600)
	var stood := at(slot)
	pass_time(120)
	ok("and hold it there", stood.distance_to(there) < 20.0 and stood.distance_to(at(slot)) < 1.0, stood.distance_to(there))
	ok("which is told to the others", hordes.pack_rows()[0][6] == 0)
	gens.rows[i]["on"] = false
	pass_time(60)
	ok("until they go out", hordes.bands[slot]["why"] == Hordes.Why.ROAD and stood.distance_to(at(slot)) > 60.0)
	_quiet()
	gens.rows[i]["on"] = true
	slot = on_road(&"scrubland_highway", 310, -1, Hordes.FEW - 1)
	pass_time(5)
	var drawn: int = hordes.bands[slot]["why"]
	gens.rows[i]["on"] = false
	pass_time(5)
	ok("a few who are left over stay with a pack when it goes dark", drawn == Hordes.Why.LIGHTS and not hordes.bands.has(slot), drawn)
	gens.rows[i]["on"] = was
	WorldStimuli.darkness = 0.0
	_quiet()


func _check_gathering() -> void:
	var slot := on_road(&"bay_highway", 200, -1, 10)
	pass_time(900)
	ok("those it passes come along, up to a full horde", hordes.size_of(slot) > 10 and hordes.size_of(slot) <= Hordes.MOST, hordes.size_of(slot))
	var missing := 0.0
	for index in p._packs.size():
		if PackLife.settled(index):
			missing += p._packs[index].get("gone", 0.0)
	ok("and are missing where they lived", is_equal_approx(missing, hordes.size_of(slot) - 10.0), missing)
	_quiet()
	slot = on_road(&"bay_highway", 200, -1, 10)
	on_road(&"bay_highway", 180, 1, 9)
	pass_time(120)
	ok("two that meet become one", hordes.bands.size() == 1 and hordes.size_of(hordes.bands.keys()[0]) >= 19, hordes.bands.size())
	_quiet()


func _check_setting_off() -> void:
	pass_time(1800)
	ok("in a quiet world none ever sets off", hordes.bands.is_empty())
	var spot := Hordes._flat(Places.stand([&"airfield", 0.0, -60.0]))
	shoot(spot)
	pass_time(30)
	ok("nor for a single shot", hordes.bands.is_empty())
	var seconds := [0]
	pass_time(400, func() -> bool:
		shoot(spot)
		seconds[0] += 1
		return not hordes.bands.is_empty())
	ok("a long fight sets those who heard it off", not hordes.bands.is_empty() and seconds[0] > 20, "%d s, %d groups" % [seconds[0], hordes.bands.size()])
	var sum: int = hordes.bands.keys().reduce(func(all: int, slot: int) -> int: return all + hordes.size_of(slot), 0)
	ok("enough of them for a horde", sum >= Hordes.ENOUGH and sum <= Hordes.MOST, sum)
	WorldStimuli._sounds.clear()
	pass_time(400)
	ok("and they come together", hordes.bands.size() == 1 and hordes.size_of(hordes.bands.keys()[0]) >= Hordes.ENOUGH, hordes.bands.keys().map(func(slot: int) -> int: return hordes.size_of(slot)))
	_quiet()


func _check_camp() -> void:
	var slot := on_road(&"bay_highway", 30, -1)
	var nearest := [INF]
	var camp := Hordes._flat(Places.camp())
	pass_time(300, func() -> void: nearest[0] = minf(nearest[0], at(slot).distance_to(camp)))
	ok("it walks round the camp", nearest[0] > Places.CAMP_SIZE + 3.0 and at(slot).length() > 100.0, nearest)
	_quiet()


func _check_handed_over() -> void:
	var slot := on_road(&"coast_highway", 200, -1, 18)
	shoot(at(slot) + Vector2(150, 0))
	pass_time(4)
	var was: Dictionary = hordes.bands[slot].duplicate()
	var where := at(slot)
	hordes.follow(JSON.parse_string(JSON.stringify(hordes.pack_rows())))
	hordes.bands.clear()
	hordes.adopt()
	ok("whoever takes over has the same horde on the same errand", hordes.bands.size() == 1 and hordes.size_of(slot) == 18 and at(slot).distance_to(where) < 1.0 and hordes.bands[slot]["why"] == was["why"] and hordes.bands[slot]["goal"].distance_to(was["goal"]) < 1.0, hordes.bands)
	ok("nonsense from another game is ignored", Hordes.checked([[9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "x", [1], [0, 1e9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]]).is_empty() and Hordes.checked(null).is_empty())
	ok("the wind it comes from is named", View.wind_of(Vector2(0, -1)) == "NORTH" and View.wind_of(Vector2(1, 1)) == "SOUTHEAST")
	_quiet()


func stand(spot: Vector3) -> void:
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await ticks(4)


func up() -> Array:
	return p._zombies.values().filter(func(each: Node3D) -> bool: return hordes.owns(int(each.get_meta("pack"))) and not each.dead)


func _check_near() -> void:
	for pack: Dictionary in p._packs:
		if not pack.get("horde", false):
			pack["rest"] = 1e9
	var road := roads.line(&"bay_highway")
	await stand(roads.point(road["first"] + 200) + Vector3(70, 0, 0))
	p.player.set_physics_process(false)
	p.player.set_meta(&"exposure", 0.05)
	var slot := on_road(&"bay_highway", 214, -1, 22)
	var nearest := INF
	var most := 0
	var known := {}
	for i in 900:
		await ticks(1)
		most = maxi(most, up().size())
		for zombie: Node3D in up():
			if not known.has(zombie.arena_id):
				known[zombie.arena_id] = true
				nearest = minf(nearest, zombie.global_position.distance_to(p.player.global_position))
	ok("near a player they are real, so many at once", most == Hordes.BODIES and hordes.size_of(slot) == 22, [most, hordes.size_of(slot)])
	ok("and none of them comes up close by", nearest > Hordes.UNSEEN - 3.0, nearest)
	hordes.built = func(_spot: Vector3) -> bool: return true
	for zombie: Node3D in up().slice(0, 4):
		p._land_hit(Net.local_id, zombie.arena_id, 400.0, 1)
	await ticks(120)
	var fewer := up().size()
	var first := hordes.place_of(at(slot), hordes.bands[slot]["head"], 0)
	hordes.built = func(spot: Vector3) -> bool: return Hordes._flat(spot).distance_to(first) < 4.0
	for i in 40:
		first = hordes.place_of(at(slot), hordes.bands[slot]["head"], 0)
		await ticks(12)
	ok("nobody comes up indoors, and one roof doesn't hold the rest up", fewer == Hordes.BODIES - 4 and up().size() == Hordes.BODIES, [fewer, up().size()])
	hordes.built = p.player_bases.inside
	var one: CharacterBody3D = up()[0]
	var spot: Vector3 = p.zone.to_local(one.global_position)
	var state := {"v": p.PROTOCOL, "term": p._term, "dead": [], "next": 0, "z": p._zombies.values().map(func(each: Node3D) -> Array: return [each.arena_id, spot.x, spot.y, spot.z, 0.0, 0.0, 1.0, 0, 0, 3 if each == one else int(each.get_meta("pack"))])}
	var own: Variant = one.get_meta("pack")
	var keeper: int = p._keeper
	p.is_keeper = false
	p._keeper = 7
	p._accept_state(7, state)
	ok("who has gone over to a base is known to be of another pack elsewhere", one.get_meta("pack") == 3, one.get_meta("pack"))
	one.set_meta("pack", own)
	p._keeper = keeper
	p.is_keeper = true
	var from := at(slot)
	var before := _middle()
	await ticks(1200)
	var went := before.distance_to(_middle())
	ok("they walk on together", went > 24.0 and went < 48.0 and _spread() < 22.0, [went, from.distance_to(at(slot)), _spread()])
	await stand(roads.point(road["first"] + 20))
	await ticks(60)
	ok("left behind, the horde is as large as it was", up().is_empty() and hordes.size_of(slot) == 18, hordes.size_of(slot))
	await stand(Vector3(at(slot).x + 60.0, 0, at(slot).y))
	p.player.set_physics_process(false)
	await until(func() -> bool: return up().size() >= 12, 1200)
	p.player.set_meta(&"exposure", 1.0)
	var fell := 0
	for i in 6000:
		if hordes.size_of(slot) <= 0 or not hordes.bands.has(slot):
			break
		if i % 6 == 0:
			for zombie: Node3D in up().slice(0, 1):
				p._land_hit(Net.local_id, zombie.arena_id, 40.0, 1)
				fell += 1
		await ticks(1)
	await ticks(30)
	ok("all of them can be killed, and then it is gone", not hordes.bands.has(slot) and fell == 18, fell)
	p.player.set_physics_process(true)
	_quiet()
	await _check_far_cost()


func _check_far_cost() -> void:
	var road := roads.line(&"bay_highway")
	await stand(roads.point(road["first"] + 170))
	on_road(&"bay_highway", 200, -1, Hordes.MOST)
	await ticks(60)
	var view: View = p.horde_view
	var began := Time.get_ticks_usec()
	for i in 200:
		view._process(1.0 / 60.0)
	var each := (Time.get_ticks_usec() - began) / 200.0
	ok("a crowd far off costs next to nothing", view._crowds[0].visible and view._crowds[0].multimesh.visible_instance_count == Hordes.MOST and each < 250.0, "%d us a frame" % each)
	_quiet()


func _middle() -> Vector2:
	var sum := Vector2.ZERO
	for zombie: Node3D in up():
		sum += Hordes._flat(p.zone.to_local(zombie.global_position)) / up().size()
	return sum


func _spread() -> float:
	var middle := _middle()
	var gaps := up().map(func(zombie: Node3D) -> float: return Hordes._flat(p.zone.to_local(zombie.global_position)).distance_to(middle))
	gaps.sort()
	return gaps[gaps.size() * 9 / 10] if not gaps.is_empty() else INF


func _check_base() -> void:
	var bases: Bases = p.player_bases
	var spot := Places.stand([&"camp", 160.0, 120.0])
	await stand(spot)
	p.trading.add_hardware(9000, "QA")
	p.trading.add_scrap(3000, "QA")
	ok("a base with a generator stands", bases.plant_core(spot) and bases.place_or_upgrade("generator", 0), bases.last_error)
	var core := Hordes._flat(bases.core_at())
	var slot := hordes.start(Vector3(core.x + 170.0, 0, core.y), 20, {"goal": core + Vector2(171, 0), "why": Hordes.Why.NOISE})
	hordes._back_to_road(slot)
	var attacks: RefCounted = bases.watch.attacks
	attacks.owner_spot = func(_whose: int) -> Vector3: return Vector3(9000, 0, 9000)
	hordes.tick(0.2, NOBODY)
	ok("while its owner is away a horde lets it be", hordes.bands[slot]["why"] == Hordes.Why.ROAD and attacks.open_bases().is_empty())
	attacks.owner_spot = bases.watch._owner_spot
	hordes.tick(0.2, NOBODY)
	ok("with the owner home its generator draws it", hordes.bands[slot]["why"] == Hordes.Why.BASE, attacks.open_bases())
	ok("and it attacks", await until(func() -> bool: return attacks.left_of(0) >= 5, 60 * 120), [attacks.left_of(0), hordes.pack_rows()])
	ok("with no more at once than any attack", attacks.left_of(0) + attacks.draw.coming(0) <= attacks.MOST_COMING, attacks.left_of(0))
	await until(func() -> bool: return not _sent().is_empty(), 600)
	ok("and none of those wants back to its place in the horde", not _sent().is_empty() and _sent().all(func(zombie: Node3D) -> bool: return not zombie.wits.marches()), _sent().size())
	bases.toggle_power()
	ok("shut the generator down and it moves on", await until(func() -> bool: return not hordes.bands.has(slot) or hordes.bands[slot]["why"] == Hordes.Why.ROAD, 600), hordes.bands)


func _sent() -> Array:
	return p._zombies.values().filter(func(each: Node3D) -> bool: return each.siege != null and each.wits != null and not each.dead)
