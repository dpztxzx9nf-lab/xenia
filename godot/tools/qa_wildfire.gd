extends Node
## Wildfires: when and where one starts, how it runs, what it does to people, infected and animals,
## who flees from it, and that a base and everything built is spared.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_wildfire.tscn -- --no-signin

const Places := preload("res://scripts/world_gen/live_places.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const PackLife := preload("res://scripts/world_gen/pack_life.gd")
const Zombie := preload("res://scripts/zombie.gd")
const SLOT := WorldWeather.SLOT
const SUMMER := Vector4(0, 1, 0, 0)
const NOBODY := [Vector3(9000, 0, 9000)]

var fails := 0
var p: Node3D
var site: Vector2
var fire: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _wait(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Career.use_qa_account("qa_wildfire")
	Climate.hold(1.4)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	fire = p.get_node("Wildfire")
	var air: WorldAtmosphere = p.zone.atmosphere
	air.paused = true
	air.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	site = Wildfire.site(Vector2i(4, 1), 1440.0, SUMMER)
	_check_when()
	_check_where()
	_check_run()
	_check_hordes()
	await _check_player()
	await _check_infected()
	await _check_awake()
	await _check_out()
	await _check_animals()
	Wildfire.release()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_when() -> void:
	var turns := WorldWeather.ROUND.size()
	var start := float(turns + 1) * SLOT
	if WeeklyModifiers.storm_slot_scale() != 1.0:
		print("note  this week changes the weather's clock")
	else:
		ok("a hot dry summer has one", not Wildfire._find(Vector2i(4, 1), start, SLOT, SUMMER).is_empty())
	ok("winter has none", Wildfire._find(Vector2i(4, 1), start, SLOT, Vector4(0, 0, 0, 1)).is_empty())
	ok("nor has spring", Wildfire._find(Vector2i(4, 1), start, SLOT, Vector4(1, 0, 0, 0)).is_empty())
	ok("two games find the same one", Wildfire.site(Vector2i(4, 1), 1440.0, SUMMER) == site, site)


func _check_where() -> void:
	var least := INF
	var found := 0
	var over := 0
	for n in 12:
		var at := Wildfire.site(Vector2i(n, 1), 1440.0, SUMMER)
		if not at.is_finite():
			continue
		found += 1
		var banks := {}
		for x in range(-10, 28):
			for z in range(-12, 24):
				var spot := at + Vector2(x, z) * 60.0
				if WorldField.has_river(spot.y) and Wildfire.arrival(spot - at) < 1440.0:
					banks[signf(spot.x - Places.field().river_x(spot.y))] = true
		over += int(banks.size() > 1)
		for pad in Places.field().pads:
			var middle := Vector2(pad["x"], pad["z"])
			for k in 12:
				least = minf(least, Wildfire.arrival(middle + Vector2.from_angle(TAU * k / 12.0) * float(pad["inner"]) - at))
	ok("most summers' rounds have woods that burn", found >= 8, found)
	ok("none of them has the river in its way", over == 0, over)
	ok("and it never gets into a place", least > 1440.0, least)


func _check_run() -> void:
	Wildfire.hold(site, 600.0)
	var now := Wildfire.now()
	var head := Wildfire.head(now)
	var back := Wildfire.front(now, PI)
	ok("the wind drives it", head.distance_to(site) > back.distance_to(site) * 3.0, [head.distance_to(site), back.distance_to(site)])
	var last := -INF
	var steps := 0
	for i in 400:
		var due := Wildfire.arrival(Wildfire.WAY * i * 3.0)
		steps += int(due < last)
		last = due
	ok("and it never turns back", steps == 0, steps)
	var burns := Wildfire.head(now) - Wildfire.WAY * 8.0
	ok("it burns right behind the front", Wildfire.heat_at(burns.x, burns.y) > 0.3 or Wildfire.fuel_at(burns.x, burns.y) < 0.2, Wildfire.heat_at(burns.x, burns.y))
	ok("and not yet ahead of it", Wildfire.heat_at(head.x + Wildfire.WAY.x * 40.0, head.y + Wildfire.WAY.y * 40.0) == 0.0)
	ok("where it was stays black", Wildfire.scorched(site.x, site.y) > 0.9)
	Wildfire.hold(site, 1440.0 + Wildfire.DIES + 1.0)
	ok("rain puts it out", not Wildfire.burning() and Wildfire.heat_at(burns.x, burns.y) == 0.0)


func _check_hordes() -> void:
	var hordes: Hordes = p.hordes
	hordes._begun = true
	for slot: int in hordes.bands.keys():
		hordes.end(slot)
	Wildfire.hold(site, 60.0)
	hordes._flee_fire()
	var ran := hordes.bands.keys().filter(func(slot: int) -> bool: return hordes.bands[slot]["why"] == Hordes.Why.FIRE)
	ok("a fire that has just caught drives a horde out of the woods", ran.size() == 1 and hordes.size_of(ran[0]) == Hordes.OUT_OF_WOODS, ran)
	hordes._flee_fire()
	ok("but only once", hordes.bands.size() == 1)
	if ran.is_empty():
		return
	var slot: int = ran[0]
	var from := _flat(hordes.row(slot)["at"])
	for i in 300:
		hordes._walk(slot, 0.2, NOBODY)
	var here := _flat(hordes.row(slot)["at"])
	ok("it goes with the wind", (here - from).dot(Wildfire.WAY) > 70.0, here - from)
	# As far as it takes, with the fire behind it all the way.
	var caught := 0
	for i in 9000:
		if not hordes.bands.has(slot) or hordes.bands[slot]["why"] != Hordes.Why.FIRE:
			break
		Wildfire.hold(site, 120.0 + i * 0.2)
		hordes._walk(slot, 0.2, NOBODY)
		if hordes.bands.has(slot):
			here = _flat(hordes.row(slot)["at"])
			caught += int(Wildfire.heat_at(here.x, here.y) > 0.3)
	ok("it stays ahead of the flames", caught == 0, caught)
	ok("and ends up on a road", not hordes.bands.has(slot) or hordes.bands[slot]["why"] == Hordes.Why.ROAD, hordes.bands.get(slot))
	for each: int in hordes.bands.keys():
		hordes.end(each)
	# Those who live in its way.
	var pack: Dictionary = p._packs[0]
	var was: Vector3 = pack["at"]
	var gone: float = pack.get("gone", 0.0)
	Wildfire.hold(site, 600.0)
	hordes._fire = Wildfire.now()["id"]
	var ahead := Wildfire.head(Wildfire.now(), 60.0)
	pack["at"] = Vector3(ahead.x, 0, ahead.y)
	pack["gone"] = 0.0
	var many := floori(PackLife.living(pack))
	hordes._flee_fire()
	ok("those who live in its way leave", hordes.bands.size() == 1 and PackLife.living(pack) < 1.0 and hordes.size_of(hordes.bands.keys()[0]) == many, [many, hordes.bands.size()])
	var told: Array = hordes.pack_rows()
	hordes.follow(told)
	hordes.adopt()
	ok("and still do with another game in charge", hordes.bands.size() == 1 and hordes.bands.values()[0]["why"] == Hordes.Why.FIRE)
	pack["at"] = was
	pack["gone"] = gone
	for each: int in hordes.bands.keys():
		hordes.end(each)


func _go(spot: Vector2) -> void:
	p.player.health = 100.0
	p.player.global_position = p.zone.to_global(Vector3(spot.x, Places.height_at(spot.x, spot.y) + 0.3, spot.y))
	p.player.velocity = Vector3.ZERO
	p.zone.terrain.flush()


# A place on the front with something to burn, so many metres on with the wind.
func _by_front(ahead: float) -> Vector2:
	for k in 9:
		var spot := Wildfire.front(Wildfire.now(), (k - 4) * 0.06) + Wildfire.WAY * ahead
		if Wildfire.fuel_at(spot.x, spot.y) > 0.5:
			return spot
	return Wildfire.head(Wildfire.now()) + Wildfire.WAY * ahead


func _check_player() -> void:
	Wildfire.hold(site, 600.0)
	_go(_by_front(300.0))
	await _wait(60)
	var cool: float = p.survival_kit._around.air if p.get("survival_kit") else NAN
	ok("far from it nobody is hurt", p.player.health >= 100.0, p.player.health)
	_go(_by_front(-7.0))
	await _wait(120)
	ok("in the flames they burn", p.player.health < 97.0 and p.player.health > 50.0, p.player.health)
	var kit: Node = p.survival_kit if p.get("survival_kit") else null
	if kit:
		ok("and are hot", kit._around.air > cool + 8.0, [cool, kit._around.air])
	ok("flames stand round them", fire.flames.visible_instance_count > 40, fire.flames.visible_instance_count)
	ok("in thick smoke", fire.haze > 0.3 and p.zone.atmosphere.smoke > 0.3, fire.haze)
	var bases: Node = p.player_bases
	ok("who can ask for a base is asked", bases.has_method("inside"))


func _check_infected() -> void:
	Wildfire.hold(site, 600.0)
	var spot := _by_front(-7.0)
	_go(_by_front(45.0))
	var at := Vector3(spot.x, Places.height_at(spot.x, spot.y) + 0.1, spot.y)
	var zombie: CharacterBody3D = p.raise_held(at, Zombie.Kind.WALKER, 0, 0)
	await _wait(10)
	var had: float = zombie.health
	await _wait(150)
	ok("infected burn in it", not is_instance_valid(zombie) or zombie.dead or zombie.health < had, zombie.health if is_instance_valid(zombie) else 0)
	for each: Node in get_tree().get_nodes_in_group(&"zombies"):
		p._zombies.erase(each.arena_id)
		each.remove_from_group(&"zombies")
		each.queue_free()
	p._packs[0]["left"] = 0


# Those who are up go by where they are, wherever their pack is said to live.
func _check_awake() -> void:
	Wildfire.release()
	Wildfire.hold(site, 600.0)
	var spot := _by_front(30.0)
	_go(_by_front(150.0))
	var zombie: CharacterBody3D = p.raise_held(Vector3(spot.x, Places.height_at(spot.x, spot.y) + 0.1, spot.y), Zombie.Kind.WALKER, 0, 0)
	await _wait(10)
	zombie.wits.mood = Zombie.Wits.Mood.IDLE
	p.hordes._flee_fire()
	ok("one who is up walks out of its way", zombie.wits.march_to.is_finite() and Vector2(zombie.wits.march_to.x - zombie.global_position.x, zombie.wits.march_to.z - zombie.global_position.z).dot(Wildfire.WAY) > 40.0, zombie.wits.march_to)
	zombie.wits.mood = Zombie.Wits.Mood.IDLE
	Wildfire.hold(site, 1440.0 + Wildfire.DIES + 1.0)
	p.hordes._flee_fire()
	ok("and stops once it is out", not zombie.wits.march_to.is_finite())
	p._zombies.erase(zombie.arena_id)
	zombie.remove_from_group(&"zombies")
	zombie.queue_free()
	p._packs[0]["left"] = 0


func _check_out() -> void:
	if fire._voice == null:  # Without a display the game makes no sounds, so it gets one to look at.
		fire._voice = AudioStreamPlayer3D.new()
		fire._voice.stream = AudioStreamGenerator.new()
		fire.add_child(fire._voice)
	Wildfire.release()
	Wildfire.hold(site, 600.0)
	_go(_by_front(12.0))
	await _wait(150)
	var loud: bool = fire._voice.playing and fire._lights[0].visible
	Wildfire.hold(site, 1440.0 + Wildfire.DIES + 1.0)
	await _wait(3)
	ok("a fire that is out is silent and dark", loud and not fire._voice.playing and not fire._lights.any(func(light: Node3D) -> bool: return light.visible), loud)


func _check_animals() -> void:
	var life: Node3D = p.get_node("Wildlife")
	Wildfire.release()
	Wildfire.hold(site, 600.0)
	var spot := _by_front(35.0)
	_go(_by_front(60.0))
	# The last one with somebody who looks on from where it never gets to.
	for sort: Array in [["wolf", 2], ["bear", 4], ["doe", 1], ["blight", 3], ["buck", 1]]:
		if sort[0] == "buck":
			Wildfire.hold(site, 600.0, 660.0)
			_go(_by_front(110.0))
			await _wait(5)
			var eye: Vector3 = p.zone.to_local(p.player.global_position)
			ok("somebody looks on from safe ground", Wildfire.due_at(eye.x, eye.z) == INF)
		var at: Vector3 = life.to_local(p.zone.to_global(Vector3(spot.x, Places.height_at(spot.x, spot.y) + 0.2, spot.y)))
		var one: Node3D = life.raise_one(Vector3i(990, sort[1], sort[1]), 0, sort[0], at, 0.0)
		if one == null:
			ok("a %s to look at" % sort[0], false)
			continue
		if sort[0] == "buck":  # Something ahead of it gave it a fright first.
			one.raise_alarm(at + Vector3(Wildfire.WAY.x, 0, Wildfire.WAY.y) * 20.0)
		await _wait(150)
		if not is_instance_valid(one):
			ok("a %s runs from it" % sort[0], false, "gone")
			continue
		var gone := one.position - at
		ok("a %s runs from it" % sort[0], Vector2(gone.x, gone.z).dot(Wildfire.WAY) > 4.0, gone)
		one.queue_free()
	ok("no herd comes up where it burns", Wildfire.empties(spot.x, spot.y) and not life._raise_group({"key": Vector3i(991, 1, 1), "spot": spot, "seed": 1, "count": 3}, 3))


static func _flat(spot: Vector3) -> Vector2:
	return Vector2(spot.x, spot.z)
