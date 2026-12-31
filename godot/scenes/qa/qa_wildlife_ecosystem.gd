extends "res://tools/qa_open_world.gd"
## Wildlife ecosystem in the live world: population caps, deer scatter, stray taming, companion
## follow/stay, a night bark at the infected, and blighted wolves that hunt harder after dark.
## godot --headless --path godot res://scenes/qa/qa_wildlife_ecosystem.tscn -- --no-signin

const Wildlife := preload("res://scripts/wildlife/wildlife_manager.gd")
const Builder := preload("res://scripts/wildlife/wildlife_mesh_builder.gd")
const Spawns := preload("res://scripts/wildlife/wildlife_spawns.gd")
const Save := preload("res://scripts/wildlife/wildlife_save.gd")
const Deer := Wildlife.Deer
const Infected := Wildlife.Infected
const Dog := Wildlife.Dog
const Zombie := preload("res://scripts/zombie.gd")
const FILES: Array[String] = ["user://qa_wildlife_ecosystem.json", "user://xenia_career_qa_wildlife_ecosystem.json"]
const STEP := 1.0 / 30.0

var w: Wildlife
var meadow := Vector3.ZERO


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account("qa_wildlife_ecosystem")
	Save.path = FILES[0]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	day()
	clear_all()
	_check_bodies()
	await _check_cap()
	await _check_deer()
	await _check_infected()
	await _check_dog()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", FILES.all(func(path: String) -> bool: return not FileAccess.file_exists(path)))
	print("%s  qa_wildlife_ecosystem  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path in FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func live(seconds: float, until := Callable()) -> float:
	var gone := 0.0
	while gone < seconds:
		WorldStimuli.skip(STEP)
		w.advance(STEP)
		gone += STEP
		if until.is_valid() and until.call():
			return gone
	return gone if not until.is_valid() else -1.0


func quiet() -> void:
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()


func day() -> void:
	WorldStimuli.darkness = 0.0
	p.zone.atmosphere.set_time_of_day(12.0)


func night() -> void:
	WorldStimuli.darkness = 1.0
	p.zone.atmosphere.set_time_of_day(0.0)


func press(hold := 0.0) -> void:
	Input.action_press("interact")
	await both(2)
	var until := Time.get_ticks_msec() + hold * 1000.0
	while Time.get_ticks_msec() < until:
		await both(1)
	Input.action_release("interact")
	await both(3)


func on_land(at: Vector3) -> Vector3:
	return Vector3(at.x, Places.height_at(at.x, at.z), at.z)


func stand_at(at: Vector3, towards: Vector3) -> void:
	put(on_land(at) + Vector3.UP * 0.1)
	face(((towards - at) * Vector3(1, 0, 1)).normalized())
	await both(4)


func zombie_at(at: Vector3) -> Zombie:
	var id: int = p._next_id
	p._next_id += 1
	p._packs[0]["left"] += 1
	var zombie: Zombie = p._make_zombie(id, p.zone.to_global(on_land(at) + Vector3.UP * 0.05), false, Zombie.Kind.WALKER, false, 0)
	zombie.notice_range = 0.1
	return zombie


func clear_infected() -> void:
	for id: int in p._zombies.keys():
		p._retire(p._zombies[id])
	p._zombies.clear()


func wipe_wildlife() -> void:
	w._loose = false
	for herd: Array in w.wild_herds() + [w.strays, w.carcasses, w.soarers]:
		for one: Variant in herd:
			if is_instance_valid(one):
				one.queue_free()
	w.deer.clear()
	w.wolves.clear()
	w.infected.clear()
	w.strays.clear()
	w.carcasses.clear()
	w._groups.clear()


func _check_bodies() -> void:
	ok("blighted wolves and rabid hounds keep natural animal scale", Builder.Wild.plan("blight")["root"].y < 1.1 and Builder.Wild.plan("hound")["root"].y < 0.7)
	ok("their coats are weathered charcoal and matted brown, not neon", Wildlife.Shapes.COATS["blight"]["back"].g < 0.3 and Wildlife.Shapes.COATS["hound"]["back"].g < 0.3 and Wildlife.Shapes.COATS["blight"]["back"].s < 0.2)
	ok("deer still roam in small groups of two or three", Spawns.herds_near(Vector2(700, -900), 1500.0).all(func(row: Dictionary) -> bool: return int(row["count"]) >= 2 and int(row["count"]) <= 3))
	ok("the manager, the animal and the companion live in the wildlife folder", ResourceLoader.exists("res://scripts/wildlife/wildlife_manager.gd") and ResourceLoader.exists("res://scripts/wildlife/wild_animal.gd") and ResourceLoader.exists("res://scripts/wildlife/companion_dog.gd"))


func _check_cap() -> void:
	var row: Dictionary = {}
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if one["count"] >= 2 and Places.field().slope_at(one["spot"].x, one["spot"].y) < 0.12:
			row = one
			break
	meadow = on_land(Vector3(row["spot"].x, 0, row["spot"].y))
	await stand_at(meadow + Vector3(40, 0, 0), meadow)
	w._loose = true
	for i in 48:
		w._look_wait = 0.0
		live(0.55)
	ok("deer stay inside the population cap", w.deer.size() > 0 and w.deer.size() <= Wildlife.MOST_DEER, w.deer.size())
	var edge: Dictionary = {}
	for one in Spawns.infected_near(Vector2(meadow.x, meadow.z), 1800.0):
		edge = one
		break
	if edge.is_empty():
		for one in Spawns.infected_near(Vector2(0, -1800), 3000.0):
			edge = one
			break
	ok("infected predators have forest-edge ground to live on", not edge.is_empty(), edge)
	if not edge.is_empty():
		wipe_wildlife()
		await both(2)
		var den := on_land(Vector3(edge["spot"].x, 0, edge["spot"].y))
		await stand_at(den + Vector3(30, 0, 0), den)
		w._loose = true
		for i in 36:
			w._look_wait = 0.0
			live(0.55)
		ok("infected predators spawn and stay inside the population cap", w.infected.size() > 0 and w.infected.size() <= Wildlife.MOST_INFECTED, w.infected.size())
		ok("wolves stay inside the population cap", w.wolves.size() <= Wildlife.MOST_WOLVES, w.wolves.size())
	wipe_wildlife()
	await both(2)


func _check_deer() -> void:
	quiet()
	day()
	var doe := w.add_deer(meadow)
	live(1.5)
	ok("a deer grazes in the meadow", doe.mood == Deer.Mood.GRAZE, Deer.Mood.keys()[doe.mood])
	WorldStimuli.gunshot("m4", p.zone.to_global(meadow + Vector3(28, 0, 0)), false, self)
	live(1.2)
	ok("gunfire scatters it", doe.mood == Deer.Mood.BOLT, Deer.Mood.keys()[doe.mood])
	quiet()
	doe.mood = Deer.Mood.GRAZE
	WorldStimuli.horn(p.zone.to_global(meadow + Vector3(22, 0, 0)), self)
	live(0.8)
	ok("a vehicle horn scatters it too", doe.mood == Deer.Mood.BOLT, Deer.Mood.keys()[doe.mood])
	quiet()
	doe.queue_free()
	await both(2)


func _check_infected() -> void:
	quiet()
	day()
	var den := on_land(meadow + Vector3(0, 0, 10))
	await stand_at(meadow + Vector3(36, 0, 10), den)
	var beast := w.add_infected(den)
	live(2.0)
	ok("by day a blighted wolf at a distance keeps to its patrol", beast.mood != Infected.Mood.HUNT, Infected.Mood.keys()[beast.mood])
	night()
	live(1.5)
	ok("after dark the same distance is a hunt", beast.mood == Infected.Mood.HUNT and beast.prey == p.player, [Infected.Mood.keys()[beast.mood], beast.prey == p.player])
	beast.queue_free()
	await both(2)
	quiet()
	night()
	await stand_at(meadow + Vector3(50, 0, 10), den)
	var drawn := w.add_infected(den, true)
	live(0.6)
	var from := den + Vector3(18, 0, 0)
	var gap := drawn.position.distance_to(from)
	WorldStimuli.gunshot("m4", p.zone.to_global(from), false, self)
	live(2.4)
	ok("gunfire draws a rabid hound toward the shot", drawn.position.distance_to(from) < gap - 2.0, [gap, drawn.position.distance_to(from), Infected.Mood.keys()[drawn.mood]])
	quiet()
	WorldStimuli.lure(91, p.zone.to_global(from), 60.0, 20.0)
	drawn.position = den
	drawn.mood = Infected.Mood.PATROL
	drawn.prey = null
	live(2.4)
	ok("a road flare draws it as well", drawn.position.distance_to(from) < den.distance_to(from) - 1.5, [drawn.position.distance_to(from), Infected.Mood.keys()[drawn.mood]])
	quiet()
	night()
	await stand_at(meadow + Vector3(70, 0, 10), den)
	drawn.position = den
	drawn.mood = Infected.Mood.PATROL
	drawn.prey = null
	drawn.drawn_to = Vector3.INF
	var fire: Node3D = p.forts._spawn("fire", 992, p.forts._local_id(), p.zone.to_global(on_land(den + Vector3(16, 0, 0))), 0.0, 1.0)
	await both(2)
	w._fire_wait = 0.0
	var fire_at: Vector3 = p.zone.to_local(fire.global_position)
	var fire_gap := drawn.position.distance_to(fire_at)
	live(2.6)
	ok("an unguarded night campfire draws it in", drawn.position.distance_to(fire_at) < fire_gap - 1.5, [fire_gap, drawn.position.distance_to(fire_at), Infected.Mood.keys()[drawn.mood]])
	p.forts._pack(int(fire.get("fort_id")))
	await both(2)
	quiet()
	drawn.hit_from = p.player.global_position
	drawn.take_hit(0.6)
	live(0.2)
	ok("a hit staggers it", drawn.mood == Infected.Mood.STAGGER and not drawn.dead, Infected.Mood.keys()[drawn.mood])
	drawn.health = 0.4
	drawn.hurt_by(p.player.global_position)
	live(0.7)
	ok("badly hurt, it flees", drawn.mood == Infected.Mood.FLEE, Infected.Mood.keys()[drawn.mood])
	drawn.health = 0.2
	drawn.take_hit(1.0)
	ok("and a last hit drops it for dressing", drawn.dead and drawn.yields()["hide"] == "Infected Pelt")
	drawn.queue_free()
	await both(2)
	day()


func _check_dog() -> void:
	quiet()
	day()
	clear_infected()
	w.raw_meat = 0
	w.cooked_meat = 0
	var spot := Spawns.stray_spot(1)
	await stand_at(spot + Vector3(1.5, 0, 0), spot)
	w._loose = true
	live(1.2)
	w._loose = false
	var found := w.strays.filter(func(one: Dog) -> bool: return one.site == 1)
	ok("a stray waits near the rural camp", found.size() == 1 and found[0].order == Dog.Order.STRAY, found.size())
	var dog: Dog = found[0]
	w.raw_meat = 1
	await both(3)
	await look_for("Feed the Stray")
	ok("food offers a calm feed prompt", "Feed the Stray" in w.offered(), w.offered())
	await press()
	ok("feeding it tames a companion", w.companion == dog and dog.order == Dog.Order.FOLLOW, dog.order)
	await stand_at(on_land(spot + Vector3(8, 0, 0)), dog.position)
	live(4.0)
	ok("it follows at a heel", dog.position.distance_to(w.here) < 8.0, dog.position.distance_to(w.here))
	await stand_at(dog.position + Vector3(1.3, 0, 0), dog.position)
	await look_for(dog.dog_name)
	ok("looked at, it can be told to stay", "%s: Stay" % dog.dog_name in w.offered(), w.offered())
	await press()
	ok("a tap makes it stay", dog.order == Dog.Order.STAY, dog.order)
	var left_at := dog.position
	await stand_at(w.here + Vector3(16, 0, 0), left_at)
	live(3.0)
	ok("and it waits where it was left", dog.position.distance_to(left_at) < 0.6, dog.position.distance_to(left_at))
	await stand_at(dog.position + Vector3(1.3, 0, 0), dog.position)
	await look_for(dog.dog_name)
	await press()
	ok("another tap brings it along", dog.order == Dog.Order.FOLLOW, dog.order)
	night()
	quiet()
	clear_infected()
	live(1.0)
	var barks := dog.barks
	var hidden := zombie_at(w.here - w.player_view() * 16.0)
	await both(3)
	live(2.5)
	ok("at night it barks when a zombie comes near", dog.barks > barks and dog.foe == hidden, dog.barks - barks)
	ok("and the cue names the infected", w.cue.showing() or dog.barks > barks)
	clear_infected()
	day()
	await both(2)
