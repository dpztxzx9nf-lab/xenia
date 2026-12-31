extends "res://tools/qa_wildlife_expansion.gd"
## The herds, the hunters, the birds and the infected of the live world: that every sort has a home
## and comes up there, and that they live with each other as they should.
## godot --headless --path godot res://tools/qa_wild_world.tscn -- --no-signin [--part=homes|lives|birds|cost]

const Mine := "user://qa_wild_world"

var _part := ""


func _ready() -> void:
	Engine.max_fps = 0
	for one in OS.get_cmdline_user_args():
		if one.begins_with("--part="):
			_part = one.trim_prefix("--part=")
	Career.use_qa_account("qa_wild_world" + _part)
	Save.path = Mine + _part + ".json"
	TradeSave.path = Mine + _part + "_trade.json"
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.set_time_of_day(9.0)
	clear_all()
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if Places.field().slope_at(one["spot"].x, one["spot"].y) < 0.12:
			meadow = on_land(Vector3(one["spot"].x, 0, one["spot"].y))
			break
	for row: Array in [["homes", _check_homes], ["lives", _check_lives], ["birds", _check_birds], ["cost", _check_many], ["charge", _try_charges]]:
		if _part == row[0] or _part == "" and row[0] != "charge":
			await row[1].call()
	p.queue_free()
	await ticks(3)
	for path: String in [Save.path, TradeSave.path, "user://xenia_career_qa_wild_world%s.json" % _part]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("%s  qa_wild_world %s DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", _part, fails])
	get_tree().quit(mini(fails, 1))


func _check_homes() -> void:
	var many := {}
	for sort: int in Spawns.SORTS:
		var how: Dictionary = Spawns.SORTS[sort]
		var found: Array[Dictionary] = Spawns.sort_near(sort, Vector2(0, -600), 5200.0)
		many[how["kind"]] = found.size()
		if found.is_empty():
			ok("%s live somewhere" % how["kind"], false)
			continue
		await empty()
		p.zone.atmosphere.set_time_of_day(1.0 if how.has("night") else 9.0)
		var spot: Vector2 = found[found.size() / 2]["spot"]
		var off := 34.0 if how.has("small") else 62.0
		put(Vector3(spot.x + off, maxf(Places.height_at(spot.x + off, spot.y), Spawns.water_at(spot.x + off, spot.y) if is_finite(Spawns.water_at(spot.x + off, spot.y)) else -9.0) + 0.2, spot.y))
		await both(2)
		WorldStimuli.darkness = 0.9 if how.has("night") else 0.0
		w.dice.seed = sort
		w._loose = true
		var came := live(14.0, func() -> bool: return w._groups.keys().any(func(key: Vector3i) -> bool: return key.z == sort) and w._births.is_empty())
		w._loose = false
		var mine: Array = []
		for key: Vector3i in w._groups:
			if key.z == sort:
				mine = w._groups[key]
		var good := came >= 0.0 and not mine.is_empty() and mine.all(func(one: Variant) -> bool: return is_instance_valid(one) and absf(one.position.y - one.floor_y(one.position)) < 1.2)
		ok("%s come up where they live, on the ground or the water" % how["kind"], good, ["%.1f s" % came, mine.map(func(one: Variant) -> String: return one.coat if is_instance_valid(one) else "gone")])
		if not good:
			for one: Variant in mine:
				if is_instance_valid(one):
					print("   ", one.coat, " ", one.position, " floor ", one.floor_y(one.position), " land ", Places.height_at(one.position.x, one.position.z), " water ", Spawns.water_at(one.position.x, one.position.z))
	print("groups on the whole map: ", many)
	WorldStimuli.darkness = 0.0
	p.zone.atmosphere.set_time_of_day(9.0)
	# What somebody who walks through the country has round them.
	var met := []
	for spot: Vector2 in [Vector2(700, -900), Vector2(-900, 300), Vector2(400, -2200), Vector2(1500, 800), Vector2(-600, -1500), Vector2(-1600, 900)]:
		await empty()
		put(on_land(Vector3(spot.x, 0, spot.y)) + Vector3.UP)
		await both(2)
		w._loose = true
		live(16.0)
		w._loose = false
		var alive := {}
		for herd: Array in w.wild_herds():
			for one: Variant in herd:
				if is_instance_valid(one):
					alive[one.called()] = int(alive.get(one.called(), 0)) + 1
		met.append(alive.values().reduce(func(sum: int, one: int) -> int: return sum + one, 0))
		print("round ", spot, ": ", alive)
	ok("there is life wherever somebody goes, and never too much of it", met.all(func(n: int) -> bool: return n >= 3 and n <= 64), met)


## A herd that belongs together, as the map would raise it.
func herd(coats: Array, at: Vector3, sort := 7) -> Array:
	var key := Vector3i(9000 + sort, w._groups.size(), sort)
	w._groups[key] = []
	for i in coats.size():
		w._groups[key].append(w.raise_one(key, i, coats[i], on_land(at + Vector3((i % 3) * 5.0, 0, (i / 3) * 5.0)), 0.0))
	return w._groups[key]


func _check_lives() -> void:
	await empty()
	await stand_at(meadow + Vector3(75, 0, 0), meadow)
	var elk := herd(["elk_bull", "elk_cow", "elk_cow", "elk_calf", "elk_cow"], meadow)
	live(20.0)
	ok("elk stay together and feed or rest", elk.all(func(one: Node3D) -> bool: return one.position.distance_to(elk[0].position) < 40.0 and one.mood == 0), elk.map(func(one: Node3D) -> float: return snappedf(one.position.distance_to(elk[0].position), 0.1)))
	elk[0].raise_alarm(elk[0].position + Vector3(10, 0, 0))
	live(2.0)
	ok("one that is startled takes the whole herd along", elk.all(func(one: Node3D) -> bool: return one.mood == 2 and one.speed > 7.0), elk.map(func(one: Node3D) -> float: return one.speed))
	await empty()
	# Bison.
	await stand_at(meadow + Vector3(40, 0, 0), meadow)
	var bison := herd(["bison_bull", "bison_cow", "bison_calf"], meadow, 11)
	live(1.0)
	await stand_at(bison[0].position + Vector3(9, 0, 0), bison[0].position)
	var turned := live(3.0, func() -> bool: return bison[0].stand == 1)
	ok("a bison bull that is crowded turns and warns", turned > 0.0 and p.player.health > 98.0, [turned, p.player.health])
	await stand_at(bison[0].position + Vector3(34, 0, 0), bison[0].position)
	ok("and leaves off when somebody backs away", live(3.0, func() -> bool: return bison[0].stand == 0) > 0.0 and p.player.health > 98.0, bison[0].stand)
	quiet()
	live(20.0)  # Whatever startled them is forgotten.
	await stand_at(bison[0].position + Vector3(8, 0, 0), bison[0].position)
	quiet()
	var hurt := live(25.0, func() -> bool: return p.player.health < 98.0)
	ok("whoever stays gets run down", hurt > 0.0 and p.player.health > 40.0, [hurt, p.player.health])
	await empty()
	# A stag of the dead and a buck.
	await stand_at(meadow + Vector3(100, 0, 0), meadow)
	var buck: Node3D = herd(["buck"], meadow, 1)[0]
	var beast: Node3D = herd(["wolf"], meadow + Vector3(200, 0, 0), 3)[0]
	beast.queue_free()
	var blight: Node3D = w.add_infected(on_land(meadow + Vector3(6, 0, 0)))
	blight.prey = buck
	buck.health = 0.3
	w.hurt(buck, blight, 30.0, 1.0)
	w.will_turn(buck)
	ok("the infected can bite a buck to death", buck.dead)
	blight.queue_free()
	var rose := live(60.0, func() -> bool: return w.infected.any(func(one: Variant) -> bool: return is_instance_valid(one) and one.coat == "blight_stag"))
	ok("and it gets up again as one of them", rose > 15.0 and not is_instance_valid(buck) or buck.is_queued_for_deletion(), rose)
	await both(2)
	await stand_at(w.infected[0].position + Vector3(9, 0, 0), w.infected[0].position)
	p.player.health = 100.0
	ok("which goes for whoever comes near", live(15.0, func() -> bool: return p.player.health < 98.0) > 0.0, p.player.health)
	await empty()
	# A cougar, from behind.
	await stand_at(meadow, meadow + Vector3(50, 0, 0))
	var cat: Node3D = herd(["cougar"], meadow + Vector3(-28, 0, 0), 16)[0]
	var struck := live(60.0, func() -> bool: return p.player.health < 98.0)
	ok("a cougar comes from behind", struck > 4.0, struck)
	await empty()
	await stand_at(meadow, meadow + Vector3(50, 0, 0))
	var fox: Node3D = herd(["fox"], meadow + Vector3(9, 0, 0), 15)[0]
	live(4.0)
	ok("a fox is gone before anybody is close", fox.position.distance_to(w.here) > 26.0 and p.player.health > 98.0, fox.position.distance_to(w.here))
	await empty()
	await stand_at(meadow, meadow + Vector3(50, 0, 0))
	var dogs := herd(["coyote", "coyote"], meadow + Vector3(30, 0, 0), 14)
	var hares := herd(["jackrabbit", "jackrabbit"], meadow + Vector3(48, 0, 0), 17)
	await stand_at(meadow + Vector3(-60, 0, 0), meadow)
	for one: Node3D in dogs:
		one._hungry_in = 0.0
	ok("coyotes catch a jackrabbit", live(600.0, func() -> bool: return hares.any(func(one: Variant) -> bool: return is_instance_valid(one) and one.dead)) > 0.0, [dogs.map(func(one: Variant) -> Array: return [one.mood, roundf(one._hungry_in), one.position - meadow] if is_instance_valid(one) else []), hares.map(func(one: Variant) -> Variant: return one.position - meadow if is_instance_valid(one) else null)])
	ok("and leave people alone", p.player.health > 98.0)
	# Meat.
	await empty()
	w.raw_meat = 0
	await stand_at(meadow, meadow + Vector3(50, 0, 0))
	var moose: Node3D = herd(["moose_cow"], w.here + Vector3(1.6, 0, 0), 12)[0]
	w.strike(moose, 50.0, Zombie.Zone.BODY)
	await both(6)
	await turn_to(moose.global_transform * moose.bulk().get_center())
	ok("a moose can be dressed", "Dress the Moose" in w.offered(), w.offered())
	await press()
	await both(4)
	ok("and feeds a camp", w.raw_meat == 9 and int(w.pelts.get("moose_hide", 0)) == 1, [w.raw_meat, w.pelts])

	await empty()
	# Wolves on an elk.
	await stand_at(meadow + Vector3(150, 0, 0), meadow)
	p.player.dying = true  # So that nobody is there for them to follow.
	elk = herd(["elk_cow", "elk_cow", "elk_calf", "elk_cow"], meadow)
	var pack := herd(["wolf", "wolf_black", "wolf", "wolf"], meadow + Vector3(-60, 0, 0), 2)
	for one: Node3D in pack:
		one._hungry_in = 0.0
	var killed := live(120.0, func() -> bool: return not w.carcasses.is_empty())
	ok("a hungry pack brings one of a herd down", killed > 0.0, killed)
	if killed > 0.0:
		var body: Node3D = w.carcasses[0]
		var ate := live(90.0, func() -> bool: return body.eaten > 0.02 and pack.filter(func(one: Node3D) -> bool: return one.meal == body).size() >= 2)
		ok("and eats it together", ate > 0.0, [ate, body.eaten])
		w._loose = true
		w._look_wait = 1.0e6
		var circled := live(60.0, func() -> bool: return w.soarers.any(func(bird: Node3D) -> bool: return bird.kind == "vulture"))
		w._loose = false
		ok("vultures circle over it before long", circled > 0.0, [circled, body.eaten if is_instance_valid(body) else 9.0, WorldStimuli.darkness, w.soarers.map(func(bird: Node3D) -> String: return bird.kind)])
		w._look_wait = 0.0

func _check_birds() -> void:
	await empty()
	await stand_at(meadow + Vector3(40, 0, 0), meadow)
	var birds := herd(["turkey", "turkey_hen", "turkey_hen", "turkey_hen"], meadow, 19)
	live(6.0)
	ok("turkeys feed on the ground", birds.all(func(one: Node3D) -> bool: return one.mood == 0 and absf(one.position.y - Places.height_at(one.position.x, one.position.z)) < 0.4), birds.map(func(one: Node3D) -> int: return one.mood))
	await stand_at(Vector3(birds.map(func(one: Node3D) -> float: return one.position.x).max() + 11.0, 0, birds[0].position.z), birds[0].position)
	quiet()
	p.player.velocity = Vector3(-1.5, 0, 0)  # Somebody who walks up to them.
	ok("and run from somebody rather than fly", live(3.0, func() -> bool: return birds.any(func(one: Node3D) -> bool: return one.mood == 2 and one.speed > 4.0)) > 0.0, birds.map(func(one: Node3D) -> int: return one.mood))
	await empty()
	await stand_at(meadow + Vector3(30, 0, 0), meadow)
	birds = herd(["quail", "quail", "quail", "quail", "quail"], meadow, 20)
	live(2.0)
	await stand_at(birds[0].position + Vector3(2.4, 0, 0), birds[0].position)
	ok("quail all burst up from under somebody's feet", live(2.0, func() -> bool: return birds.all(func(one: Node3D) -> bool: return one.mood == 3)) > 0.0, birds.map(func(one: Node3D) -> int: return one.mood))
	live(0.8)
	var high: float = birds[1].position.y - Places.height_at(birds[1].position.x, birds[1].position.z)
	w.strike(birds[1], 5.0, Zombie.Zone.BODY)
	live(4.0)
	ok("one that is shot in the air falls", birds[1].dead and high > 1.0 and absf(birds[1].position.y - Places.height_at(birds[1].position.x, birds[1].position.z)) < 0.4, [high, birds[1].position.y - Places.height_at(birds[1].position.x, birds[1].position.z)])
	live(8.0)
	ok("and the others come down again", birds.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.dead).all(func(one: Node3D) -> bool: return one.mood != 3), birds.map(func(one: Variant) -> int: return one.mood if is_instance_valid(one) else -1))
	await empty()
	var pond: Dictionary = Spawns.sort_near(22, Vector2(0, -600), 4000.0)[0]
	var wet := Vector3(pond["spot"].x, 0, pond["spot"].y)
	put(on_land(wet + Vector3(70, 0, 0)) + Vector3.UP * 0.4)
	await both(3)
	birds = herd(["mallard", "mallard_hen", "mallard_hen"], wet, 22)
	live(6.0)
	ok("ducks sit on the water", birds.all(func(one: Node3D) -> bool: return is_finite(Spawns.water_at(one.position.x, one.position.z)) and absf(one.position.y - Spawns.water_at(one.position.x, one.position.z)) < 0.15), birds.map(func(one: Node3D) -> float: return one.position.y - Spawns.water_at(one.position.x, one.position.z)))
	birds[0].bolt(birds[0].position + Vector3(12, 0, 0))
	live(8.0)
	ok("a shot sends them up and round", birds.all(func(one: Node3D) -> bool: return one.mood == 3 and one.position.y > 6.0), birds.map(func(one: Node3D) -> float: return one.position.y))
	quiet()
	ok("and they come back to it once it is quiet", live(110.0, func() -> bool: return birds.all(func(one: Node3D) -> bool: return one.mood != 3)) > 0.0, birds.map(func(one: Node3D) -> Vector3: return one.position))
	ok("on the water again", birds.all(func(one: Node3D) -> bool: return is_finite(Spawns.water_at(one.position.x, one.position.z))))


func _check_many() -> void:
	await empty()
	await stand_at(meadow + Vector3(0, 0, 60), meadow)
	herd(["bison_bull", "bison_cow", "bison_cow", "bison_cow", "bison_cow", "bison_calf", "bison_cow", "bison_cow", "elk_bull", "elk_cow", "elk_cow", "elk_cow"], meadow, 11)
	herd(["doe", "doe", "buck", "fawn"], meadow + Vector3(-30, 0, 0), 1)
	herd(["quail", "quail", "quail", "quail", "quail", "quail"], meadow + Vector3(20, 0, 20), 20)
	herd(["coyote", "coyote", "coyote"], meadow + Vector3(60, 0, 0), 14)
	herd(["blight_stag", "blight_stag"], meadow + Vector3(0, 0, -90), 24)
	for i in 4000:
		if w._to_draw.is_empty() and w._drawing.is_empty():
			break
		await get_tree().process_frame
	live(1.0)
	var worst := 0.0
	var from := Time.get_ticks_usec()
	for i in 300:
		var began := Time.get_ticks_usec()
		w.advance(1.0 / 145.0)
		worst = maxf(worst, (Time.get_ticks_usec() - began) / 1000.0)
	var each := (Time.get_ticks_usec() - from) / 300.0 / 1000.0
	ok("27 animals in view cost little of a 6.9 ms frame", each < 2.0, "%.2f ms, worst %.2f ms" % [each, worst])


## How a dozen bulls deal with somebody who stays. Not part of the check, only for tuning.
func _try_charges() -> void:
	for i in 12:
		await empty()
		await stand_at(meadow + Vector3(8, 0, 0), meadow)
		var bull: Node3D = herd(["bison_bull"], meadow, 11)[0]
		var trail := []
		var least := INF
		for k in 250:
			live(0.1)
			least = minf(least, bull.position.distance_to(w.here)) if bull.stand == 2 else least
			if trail.is_empty() or trail[-1] != [bull.stand, bull.mood]:
				trail.append([bull.stand, bull.mood])
			if p.player.health < 98.0:
				break
		print("   charge ", p.player.health < 98.0, " ", snappedf(least, 0.01), " horns ", snappedf(bull._horns(), 0.01), " ", trail)
