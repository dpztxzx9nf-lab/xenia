extends Node
## Hordes in the player's own world: the roads they walk, what turns, holds and gathers them, who
## comes up near a player and in what place, the end of one, a base on their way, and a new host.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_hordes.tscn -- --no-signin
## With --only=rules, near, crowd or base it does that part, so the four can run side by side.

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
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if only in ["", "rules"]:
		_check_start()
		_quiet()
		_check_roads()
		_check_noise()
		_check_lights()
		_check_gathering()
		_check_setting_off()
		_check_crowds()
		_check_camp()
		_check_handed_over()
	_quiet()
	if only != "rules":
		for pack: Dictionary in p._packs:
			if not pack.get("horde", false):
				pack["rest"] = 1e9
	if only in ["", "near"]:
		await _check_near()
	if only in ["", "crowd"]:
		await _check_crowd_near()
	if only in ["", "base"]:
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
	ok("two hordes are on the road from the start", hordes.bands.values().filter(func(band: Dictionary) -> bool: return band["road"] >= 0).size() == 2, hordes.bands.keys().map(func(slot: int) -> int: return hordes.size_of(slot)))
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
		return hordes.is_crowd(slot))
	ok("it goes and looks, and stays there as a crowd", nearest[0] < 10.0 and hordes.is_crowd(slot), nearest)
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


## Stands `many` of them as a crowd where those of the airfield can hear it.
func crowd(spot: Vector2, many: int) -> int:
	var slot := hordes.start(Vector3(spot.x, 0, spot.y), many, {"goal": spot, "why": Hordes.Why.NOISE})
	hordes._stand(slot)
	return slot


func living_near(spot: Vector2, within: float) -> float:
	var sum := 0.0
	for index in p._packs.size():
		if PackLife.settled(index) and Hordes._flat(p._packs[index]["at"]).distance_to(spot) < within:
			sum += PackLife.living(p._packs[index])
	return sum


func _check_crowds() -> void:
	var spot := Hordes._flat(Places.stand([&"airfield", 0.0, -60.0]))
	var slot := crowd(spot, 12)
	var reach := Hordes.moan_reach(12)
	var lived := living_near(spot, reach)
	ok("a horde that found nobody is a crowd, which the others are told", hordes.is_crowd(slot) and View.is_crowd(hordes.pack_rows()[0]), hordes.pack_rows())
	var sizes: Array = []
	var comers := [0]
	pass_time(600, func() -> void:
		comers[0] = maxi(comers[0], hordes.bands.keys().filter(hordes._comes).size())
		if sizes.is_empty() or sizes[-1] != hordes.size_of(slot):
			sizes.append(hordes.size_of(slot)))
	ok("its moaning draws those who live near by, who walk there", sizes[-1] > 12 and comers[0] > 0 and comers[0] <= Hordes.COMERS, [sizes, comers])
	ok("where they lived there are fewer", living_near(spot, reach) < lived, [lived, living_near(spot, reach)])
	ok("the larger it is the further it carries, and a few are not heard", Hordes.moan_reach(30) > Hordes.moan_reach(12) and Hordes.moan_reach(Hordes.ENOUGH - 1) == 0.0)
	var most := [sizes[-1]]
	pass_time(5400, func() -> void: most[0] = maxi(most[0], hordes.size_of(slot)))
	ok("it never outgrows its limit, and neither does the world", most[0] <= Hordes.CROWD_MOST and hordes.bands.size() <= Hordes.SLOTS and hordes._walking() <= Hordes.HORDES, [most, hordes.bands.size()])
	print("  after 100 minutes: ", hordes.bands.keys().map(func(each: int) -> Array: return [hordes.bands[each]["why"], hordes.size_of(each)]))
	_quiet()
	slot = crowd(spot, 20)
	hordes.row(slot)["count"] = Hordes.CROWD_MOST
	pass_time(2)
	ok("a full one sends half down the road", hordes.size_of(slot) == Hordes.CROWD_MOST / 2 and hordes._walking() == 1, hordes.pack_rows())
	pass_time(60)
	ok("and they do go", hordes._walking() == 1 and hordes.size_of(slot) < Hordes.CROWD_MOST, hordes.pack_rows())
	_quiet()
	slot = crowd(spot, 20)
	var lure := spot + Vector2(140, 0)
	shoot(lure)
	pass_time(3)
	ok("a louder noise leads a crowd away", not hordes.is_crowd(slot) and hordes.bands[slot]["goal"].distance_to(lure) < 1.0)
	pass_time(120)
	ok("and it stays there instead, or goes into the building beside it", hordes.is_crowd(slot) and (at(slot).distance_to(lure) < 20.0 or hordes.bands[slot].has("house") and at(slot).distance_to(lure) < Hordes.SHELTER), at(slot).distance_to(lure))
	_quiet()
	for pack: Dictionary in p._packs:
		if not pack.get("horde", false):
			pack["gone"] = float(pack["count"])
	slot = crowd(spot, Hordes.ENOUGH - 1)
	ok("too few do not stay", not hordes.is_crowd(slot))
	_quiet()
	var home := Vector3(spot.x + 60.0, 0, spot.y)
	var homes := hordes.homes
	slot = crowd(spot, 15)
	hordes.homes = func() -> Array: return [home]
	pass_time(2)
	ok("none stays next to a base", not hordes.is_crowd(slot) and hordes.bands[slot]["why"] == Hordes.Why.ROAD)
	hordes.homes = homes
	_quiet()
	var camp := Hordes._flat(Places.camp())
	slot = crowd(camp + Vector2(120, 0), 15)
	ok("nor near the camp", not hordes.is_crowd(slot))
	_quiet()
	for k in Hordes.CROWDS + 1:
		crowd(spot + Vector2(0, 400.0 * k), 12)
	ok("only so many at once", hordes.bands.keys().filter(hordes.is_crowd).size() == Hordes.CROWDS)
	hordes.follow(JSON.parse_string(JSON.stringify(hordes.pack_rows())))
	hordes.bands.clear()
	hordes.adopt()
	ok("whoever takes over has the same crowds", hordes.bands.keys().filter(hordes.is_crowd).size() == Hordes.CROWDS)
	_quiet()


## A pack that is up hears it, and some of them walk over and are part of it from then on.
func _check_crowd_near() -> void:
	var spot := Hordes._flat(Places.stand([&"airfield", 0.0, -60.0]))
	var index := -1
	for k in p._packs.size():
		var gap := Hordes._flat(p._packs[k]["at"]).distance_to(spot)
		if PackLife.settled(k) and p._packs[k]["count"] >= 3 and gap > 50.0 and gap < 120.0:
			index = k
			break
	if index < 0:
		ok("a pack lives near the airfield", false)
		return
	var hushed := WorldStimuli.hushed
	WorldStimuli.hushed = func(_at: Vector3) -> bool: return true  # Nobody else's shots.
	hordes.heed.clear()
	var lives := Hordes._flat(p._packs[index]["at"])
	p._packs[index]["rest"] = 0.0
	await stand(Vector3(spot.x, 0, spot.y) + Vector3(lives.x - spot.x, 0, lives.y - spot.y).normalized().rotated(Vector3.UP, PI / 2) * 90.0)
	p.player.set_physics_process(false)
	p.player.set_meta(&"exposure", 0.05)
	var slot := crowd(spot, 16)
	await until(func() -> bool: return p._packs[index]["awake"] and int(p._packs[index]["due"]) == 0 and up().size() >= Hordes.BODIES, 1800)
	var ids: Array = p._zombies.values().filter(func(each: Node3D) -> bool: return int(each.get_meta("pack")) == index).map(func(each: Node3D) -> int: return each.arena_id)
	for id: int in ids:
		p._zombies[id].asleep = false
	var came := await until(func() -> bool: return ids.any(func(id: int) -> bool: return p._zombies.has(id) and hordes.owns(int(p._zombies[id].get_meta("pack")))), 60 * 240)
	ok("those who are up walk over and join", came and hordes.size_of(slot) > 16, [ids.size(), hordes.size_of(slot), hordes.heed.get(index), hordes._called, hordes.bands.get(slot)])
	ok("and the crowd stands where it stood", hordes.is_crowd(slot) and at(slot).distance_to(spot) < 20.0 and _spread() < 22.0, [at(slot).distance_to(spot), _spread()])
	ok("no more of them are up than there is room for", p._zombies.size() <= p.ACTIVE_ALONE + 4, p._zombies.size())
	p.player.set_physics_process(true)
	p.player.set_meta(&"exposure", 1.0)
	p._packs[index]["rest"] = 1e9
	for zombie: Node3D in up():
		p._zombies.erase(zombie.arena_id)
		zombie.queue_free()
	_quiet()
	WorldStimuli.hushed = hushed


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
	bases.rank = 5  # Older checks still fill every bay.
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
