extends "res://tools/qa_wildlife_dogs.gd"
## Bears, boars and rabbits in the live world: their size and what they cost to draw, where they
## come up and how many, how each of them behaves, what they leave behind and that it is kept.
## godot --headless --path godot res://tools/qa_wildlife_expansion.tscn -- --no-signin

const Goods := Wildlife.Goods
const OWN: Array[String] = ["user://qa_expansion.json", "user://qa_expansion_trade.json", "user://xenia_career_qa_wildlife_expansion.json"]


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	Career.use_qa_account("qa_wildlife_expansion")
	Save.path = OWN[0]
	TradeSave.path = OWN[1]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.set_time_of_day(12.0)
	clear_all()
	_check_shapes()
	await _check_spawning()
	await _check_bear()
	await _check_boar()
	await _check_rabbit()
	await _check_loot()
	await _check_cost()
	p.queue_free()
	await ticks(3)
	_wipe()
	ok("nothing of the check is left on disk", OWN.all(func(path: String) -> bool: return not FileAccess.file_exists(path)))
	print("%s  qa_wildlife_expansion  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	for path in OWN:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func empty() -> void:
	w._loose = false
	for herd: Array in w.wild_herds() + [w.carcasses, w.soarers]:
		for one: Variant in herd:
			if is_instance_valid(one):
				one.queue_free()
	w._groups.clear()
	w._births.clear()
	await both(2)
	quiet()
	p.player.health = 100.0
	p.player.armor = 0.0


func _check_shapes() -> void:
	var want := {"bear": [Vector2(0.85, 1.15), Vector2(1.5, 1.9)], "boar": [Vector2(0.75, 0.95), Vector2(1.3, 1.7)], "rabbit": [Vector2(0.25, 0.34), Vector2(0.32, 0.45)]}
	for coat: String in want:
		var mesh := Builder.Wild.mesh(coat)
		var box := mesh.get_aabb()
		var tris: int = mesh.surface_get_array_index_len(0) / 3
		ok("the %s is the size of a real one, stands on the ground and is cheap" % coat,
			box.size.y > want[coat][0].x and box.size.y < want[coat][0].y and box.size.z > want[coat][1].x and box.size.z < want[coat][1].y and absf(box.position.y) < 0.02 and tris < 6000, [box.size, box.position.y, tris])


func _check_spawning() -> void:
	var field := Places.field()
	for row: Array in [["bears", Spawns.bears_near, 36.0, 130.0, 1], ["boars", Spawns.sounders_near, 20.0, 60.0, 3], ["rabbits", Spawns.rabbits_near, 10.0, 16.0, 3]]:
		var found: Array[Dictionary] = row[1].call(Vector2(700, -900), 1800.0)
		var good := true
		for one in found:
			var at: Vector2 = one["spot"]
			good = good and field.roads.gap_at(at.x, at.y) >= row[2] and one["count"] <= row[4]
			for pad: Dictionary in field.pads:
				good = good and Vector2(pad["x"], pad["z"]).distance_to(at) >= pad["inner"] + row[3]
		ok("%s have a home in the country, off the roads and clear of places" % row[0], found.size() >= 3 and good and str(found) == str(row[1].call(Vector2(700, -900), 1800.0)), found.size())
	# Each of them comes up by itself when somebody gets near.
	for row: Array in [["bear", Spawns.bears_near, "bears", 70.0, Wildlife.MOST_BEARS], ["boar", Spawns.sounders_near, "boars", 60.0, Wildlife.MOST_BOARS], ["rabbit", Spawns.rabbits_near, "rabbits", 45.0, Wildlife.MOST_RABBITS]]:
		await empty()
		var spot: Vector2 = row[1].call(Vector2(700, -900), 1800.0)[0]["spot"]
		await stand_at(Vector3(spot.x + float(row[3]), 0, spot.y), Vector3(spot.x, 0, spot.y))
		await empty()
		w._loose = true
		live(9.0)
		var herd: Array[Node3D] = w.get(row[2])
		var near := herd.any(func(one: Node3D) -> bool: return one.flat_gap(Vector3(spot.x, 0, spot.y)) < 60.0)
		ok("a %s comes up where it lives, and no more than allowed" % row[0], herd.size() >= 1 and herd.size() <= row[4] and near, herd.size())
		ok("the %s stands on the ground" % row[0], herd.size() > 0 and absf(herd[0].position.y - Places.height_at(herd[0].position.x, herd[0].position.z)) < 0.35)
	# And is let go once it is far behind.
	put(town(-8, 0))
	await both(3)
	live(3.0)
	await both(2)
	var far := w.bears + w.boars + w.rabbits
	ok("and they are let go behind the player", far.all(func(one: Variant) -> bool: return not is_instance_valid(one) or one.position.distance_to(w.here) < Wildlife.SLEEP + 5.0), far.size())
	var row: Dictionary = {}
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if field.slope_at(one["spot"].x, one["spot"].y) < 0.12:
			row = one
			break
	meadow = on_land(Vector3(row["spot"].x, 0, row["spot"].y))


func _check_bear() -> void:
	var Bear := Wildlife.Bear
	await empty()
	await stand_at(meadow + Vector3(40, 0, 0), meadow)
	var bear := w.add_bear(meadow)
	live(4.0)
	ok("a bear minds its own business", bear.mood == Bear.Mood.FORAGE and p.player.health == 100.0)
	await stand_at(bear.position + Vector3(16, 0, 0), bear.position)
	var warned := live(2.0, func() -> bool: return bear.mood == Bear.Mood.WARN)
	ok("somebody on its ground is warned, not attacked", warned >= 0.0 and p.player.health == 100.0, warned)
	await stand_at(bear.position + Vector3(34, 0, 0), bear.position)
	ok("whoever backs off is left alone", live(2.0, func() -> bool: return bear.mood == Bear.Mood.FORAGE) >= 0.0 and p.player.health == 100.0)
	await stand_at(bear.position + Vector3(16, 0, 0), bear.position)
	var hit := live(12.0, func() -> bool: return bear.swipes > 0)
	ok("whoever stays is charged, and it hurts", hit > Bear.PATIENCE * 0.8 and absf(p.player.health - 100.0 + Bear.PLAYER_HURT) < 1.0, [hit, p.player.health])
	bear.queue_free()
	await empty()
	# Shot from further off than it would ever have cared.
	await stand_at(meadow + Vector3(38, 0, 0), meadow)
	bear = w.add_bear(meadow)
	live(0.5)
	w.strike(bear, 1.0, Zombie.Zone.BODY)
	ok("a bear that is shot comes at once, and takes more than one round", bear.mood == Bear.Mood.CHARGE and not bear.dead and bear.health == 7.0, bear.health)
	w.own_health = false
	bear._calm_down()
	bear.position = on_land(w.here + Vector3(6, 0, 0))
	bear.swipes = 0
	live(8.0)
	ok("where the server keeps health it only threatens", bear.swipes == 0 and bear.mood == Bear.Mood.WARN, bear.mood)
	w.own_health = true
	bear.queue_free()


func _check_boar() -> void:
	var Boar := Wildlife.Boar
	await empty()
	await stand_at(meadow + Vector3(30, 0, 0), meadow)
	var boar := w.add_boar(meadow)
	live(3.0)
	ok("a boar roots about", boar.mood == Boar.Mood.ROOT and boar.position.distance_to(meadow) < 12.0)
	await stand_at(boar.position + Vector3(4.0, 0, 0), boar.position)
	var warned := live(1.0, func() -> bool: return boar.mood == Boar.Mood.WARN)
	var top := [0.0]
	var hit := live(4.0, func() -> bool:
		top[0] = maxf(top[0], boar.speed)
		return boar.hits > 0)
	ok("one that is crowded paws, then charges", warned >= 0.0 and hit >= Boar.PAW * 0.7 and top[0] > 5.0 and absf(p.player.health - 100.0 + Boar.PLAYER_HURT) < 1.0, [warned, hit, top[0], p.player.health])
	p.player.health = 100.0
	var gone := live(45.0, func() -> bool:
		p.player.health = 100.0
		return boar.mood == Boar.Mood.FLEE)
	ok("after a few passes it has had enough", gone >= 0.0, gone)
	boar.queue_free()
	await empty()
	boar = w.add_boar(on_land(w.here + Vector3(25, 0, 0)))
	WorldStimuli.gunshot("ak", w.to_global(boar.position + Vector3(12, 0, 0)), false)
	ok("a gunshot puts it to flight", live(1.0, func() -> bool: return boar.mood == Boar.Mood.FLEE) >= 0.0)
	boar.queue_free()


func _check_rabbit() -> void:
	var Rabbit := Wildlife.Rabbit
	await empty()
	await stand_at(meadow + Vector3(30, 0, 0), meadow)
	var rabbit := w.add_rabbit(meadow)
	live(3.0)
	ok("a rabbit nibbles", rabbit.mood == Rabbit.Mood.NIBBLE)
	WorldStimuli.gunshot("glock", w.to_global(meadow + Vector3(10, 0, 0)), false)
	var start: Vector3 = rabbit.position
	live(2.5)
	ok("and is off at a shot", rabbit.position.distance_to(start) > 10.0 and rabbit.position.x < start.x, rabbit.position - start)
	quiet()
	live(12.0)
	await stand_at(rabbit.position + Vector3(2.0, 0, 0), rabbit.position)
	ok("nobody walks up to one", live(1.0, func() -> bool: return rabbit.mood == Rabbit.Mood.BOLT) >= 0.0)
	rabbit.queue_free()


func _check_loot() -> void:
	await empty()
	w.raw_meat = 0
	w.cooked_meat = 0
	w.pelts.clear()
	var meat := 0
	for row: Array in [["Black Bear", w.add_bear, "bear_pelt"], ["Wild Boar", w.add_boar, "boar_hide"], ["Rabbit", w.add_rabbit, "rabbit_pelt"]]:
		await stand_at(meadow + Vector3(0, 0, 20), meadow)
		var animal: Node3D = row[1].call(on_land(w.here + Vector3(1.2, 0, 0)))
		w.strike(animal, 50.0, Zombie.Zone.BODY)
		await both(6)
		await turn_to(animal.global_transform * animal.bulk().get_center())
		ok("the %s can be dressed" % row[0], "Dress the %s" % row[0] in w.offered(), w.offered())
		meat += int(animal.yields()["venison"])
		await cut_up()
		await both(4)
		ok("and gives its pelt and its meat", int(w.pelts.get(row[2], 0)) == 1 and w.raw_meat == meat, [w.pelts, w.raw_meat])
		await get_tree().create_timer(0.5).timeout
	ok("every pelt has a price", Goods.PELTS.values().all(func(one: Dictionary) -> bool: return int(one["worth"]) > 0))
	ok("mixed meat is not called venison", w.fire_words() == "Cook Game Meat  x%d" % meat, w.fire_words())
	w.use_fire()
	p.player.health = 40.0
	var ate := w.use_fire()
	ok("and it can be cooked and eaten", ate and absf(p.player.health - 40.0 - Wildlife.COOKED_HEALS) < 1.0 and w.cooked_meat == meat - 1, p.player.health)
	w.save()
	var kept := w.pelts.duplicate()
	w.pelts.clear()
	w.restore()
	ok("pelts and meat are kept on disk", w.pelts == kept and w.cooked_meat == meat - 1 and w.mixed_meat, w.pelts)
	w.load_state({"raw": 2, "cooked": 0, "hides": 3})
	ok("a save from before the pelts still loads", w.raw_meat == 2 and w.pelts.is_empty() and not w.mixed_meat)


## All of them at once, against what a frame at 145 a second has to spare.
func _check_cost() -> void:
	await empty()
	await stand_at(meadow + Vector3(0, 0, 40), meadow)
	for i in Wildlife.MOST_BEARS:
		w.add_bear(on_land(meadow + Vector3(i * 12.0, 0, -20)))
	for i in Wildlife.MOST_BOARS:
		w.add_boar(on_land(meadow + Vector3(i * 6.0, 0, 5)))
	for i in Wildlife.MOST_RABBITS:
		w.add_rabbit(on_land(meadow + Vector3(i * 4.0, 0, 12)))
	live(1.0)
	var from := Time.get_ticks_usec()
	for i in 240:
		w.advance(1.0 / 145.0)
	var each := (Time.get_ticks_usec() - from) / 240.0 / 1000.0
	ok("every bear, boar and rabbit together costs little of a 6.9 ms frame", each < 2.0, "%.2f ms" % each)
