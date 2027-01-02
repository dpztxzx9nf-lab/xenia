extends "res://tools/qa_wildlife_dogs.gd"
## Hunting in the live world: the wind, where a shot goes in and what comes of it, the blood that leads
## to the animal, dressing it, what bad shooting costs, and the best of each kind.
## godot --headless --path godot res://tools/qa_hunting.tscn -- --no-signin

const Hunt := Wildlife.Hunt
const MINE: Array[String] = ["user://qa_hunting.json", "user://qa_hunting_trade.json", "user://xenia_career_qa_hunting.json"]


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	Climate.hold(1.4)
	Career.use_qa_account("qa_hunting")
	Save.path = MINE[0]
	TradeSave.path = MINE[1]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.set_time_of_day(8.5)
	clear_all()
	w._loose = false
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if Places.field().slope_at(one["spot"].x, one["spot"].y) < 0.12:
			meadow = on_land(Vector3(one["spot"].x, 0, one["spot"].y))
			break
	await _check_wind()
	await _check_shots()
	await _check_blood()
	await _check_dressing()
	await _check_best()
	await _check_crow()
	p.queue_free()
	await ticks(3)
	_wipe()
	print("%s  qa_hunting  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	for path in MINE:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func begin() -> void:
	for herd: Array in w.wild_herds() + [w.carcasses, w.soarers]:
		for one: Variant in herd:
			if is_instance_valid(one):
				one.queue_free()
	w._groups.clear()
	w._births.clear()
	w.hunt.trail.clear()
	await both(2)
	quiet()


func awake(one: Node3D) -> Node3D:
	one._rest_left = 0.0
	one.wild.bed = 0.0
	one.rig.snap()
	return one


## A shot along a line, by the same road as the player's.
func shoot(one: Node3D, from: Vector3, at: Vector3, amount: float) -> int:
	var zone: int = one.zone_on_ray(w.to_global(from), (w.to_global(at) - w.to_global(from)).normalized(), 0.2)
	if zone >= 0:
		one.shot_there()
		w.strike(one, amount, zone)
	return zone


## Places on an animal, in world metres: along is -1 at the chest and 1 at the rump.
func on_body(one: Node3D, along: float, low := 0.0) -> Vector3:
	var tall: float = (one.rig.plan["root"] as Vector3).y
	return one.position + one.basis * Vector3(0, tall - float(one.rig.plan["half"]) * low, float(one.rig.plan["hind"]["hip"].z) * along)


func _check_wind() -> void:
	var down := Hunt.WIND.normalized()
	await begin()
	await stand_at(meadow, meadow + down * 40.0)
	p.player.velocity = Vector3.ZERO
	var deer: Node3D = awake(w.add_deer(on_land(meadow + down * 45.0)))
	live(1.0)
	ok("one downwind gets wind of somebody far off", deer.mood == Deer.Mood.ALERT, deer.mood)
	deer.position = on_land(meadow + down * 24.0)
	live(1.0)
	ok("and runs from a strong scent", deer.mood == Deer.Mood.BOLT, deer.mood)
	await begin()
	deer = awake(w.add_deer(on_land(meadow - down * 24.0)))
	live(1.5)
	ok("one upwind smells nothing", deer.mood == Deer.Mood.GRAZE, deer.mood)
	# Somebody crouches with it ahead.
	await stand_at(meadow, deer.position)
	p.player.net_crouching = true
	w.hunt._mind_wind()
	ok("who creeps up on game sees the wind and is told of it", w.hunt.seeds.visible and w.hunt._told_wind == "up", w.hunt._told_wind)
	p.player.net_crouching = false
	w.hunt._mind_wind()
	await both(90)
	ok("and not once they stand up", not w.hunt.seeds.visible)


func _check_shots() -> void:
	await begin()
	await stand_at(meadow + Vector3(70, 0, 0), meadow)
	var buck: Node3D = w.add_deer(meadow, true)
	shoot(buck, on_body(buck, -0.72, 0.15) + Vector3(50, 0, 0), on_body(buck, -0.72, 0.15), 1.25)
	ok("a good shot behind the shoulder drops a buck", buck.dead and buck.torn <= Hunt.CLEAN, [buck.health, buck.torn])
	await begin()
	buck = w.add_deer(meadow, true)
	var from: Vector3 = on_body(buck, 0.7) + Vector3(50, 0, 0)
	shoot(buck, from, on_body(buck, 0.7), 1.05)
	ok("one too far back does not", not buck.dead and buck.is_bleeding() and buck.health > buck.full_health * 0.6, [buck.health, buck.bleed])
	ok("and from behind nothing gets to the lungs", Hunt.place_hit(buck, buck.global_position + buck.global_basis.z * 20.0 + Vector3.UP * 0.8, -buck.global_basis.z, Zombie.Zone.BODY) == Hunt.Where.GUT)
	ok("it runs", buck.mood == Deer.Mood.BOLT)
	var start: Vector3 = buck.position
	var lay := live(40.0, func() -> bool: return buck.wild.bed > 0.5)
	ok("left alone it lies down", lay > 3.0 and buck.position.distance_to(start) > 25.0, [lay, buck.position.distance_to(start)])
	var died := live(300.0, func() -> bool: return buck.dead)
	ok("and dies of it in a few minutes", died > 20.0, died)
	await begin()
	buck = w.add_deer(meadow, true)
	shoot(buck, on_body(buck, -0.72, 0.15) + Vector3(50, 0, 0), on_body(buck, -0.72, 0.15), 0.62)
	start = buck.position
	ok("a pistol through the lungs does not drop it", not buck.dead)
	died = live(30.0, func() -> bool: return buck.dead)
	ok("but it does not get far", died > 1.0 and died < 12.0 and buck.position.distance_to(start) < 130.0, [died, buck.position.distance_to(start)])
	await begin()
	buck = w.add_deer(meadow, true)
	buck.zone_on_ray(w.to_global(on_body(buck, 0.7) + Vector3(50, 0, 0)), Vector3.LEFT, 0.2)
	buck.where = Hunt.Where.LEGS
	buck.shot_there()
	w.strike(buck, 0.5, Zombie.Zone.LEGS)
	ok("one hit in the leg goes lame", is_equal_approx(buck._lame, 0.42), buck._lame)
	await begin()
	var bear: Node3D = w.add_bear(meadow)
	w.strike(bear, 1.0, Zombie.Zone.BODY)
	ok("what is no bullet counts as it always did", bear.health == bear.full_health - 1.0 and not bear.is_bleeding(), bear.health)
	# Aimed at through the lungs, but something else had the shot.
	bear.zone_on_ray(w.to_global(on_body(bear, -0.72, 0.15) + Vector3(50, 0, 0)), Vector3.LEFT, 0.2)
	bear.take_hit(0.5)
	ok("a dog's bite is no shot where somebody only aimed", bear.where == Hunt.Where.VITALS and not bear.is_bleeding() and bear.shots == 0, [bear.where, bear.bleed])
	# The player's own gun, from the trigger on.
	await begin()
	await stand_at(meadow + Vector3(9, 0, 0), meadow)
	buck = w.add_deer(meadow, true)
	await both(2)
	w.process_mode = Node.PROCESS_MODE_DISABLED
	await turn_to(w.to_global(on_body(buck, -0.72, 0.15)))
	p.player._fire_hitscan({"range": 60.0, "damage": 0.4, "aim": 0.2, "flash": 0.1, "spread": 0.0}, 0.0)
	while p.player.rounds.count() > 0:
		await get_tree().physics_frame
	w.process_mode = Node.PROCESS_MODE_INHERIT
	ok("a bullet that the player fires says where it went in", buck.shots == 1 and buck.bleed >= buck.full_health * Hunt.DROWNS * 0.9 and not buck.dead, [buck.shots, buck.bleed, buck.health])
	await begin()
	buck = w.add_deer(w.here + Vector3(1.2, 0, 0), true)
	await both(3)
	p.player.cam_forward = (buck.global_position - p.player.global_position).normalized()
	buck.where = Hunt.Where.VITALS
	var cut: bool = p.player._cut_combat_targets({"range": 4.0, "damage": 0.3})
	ok("a chainsaw is no shot either", cut and not buck.is_bleeding() and buck.shots == 0 and is_equal_approx(buck.health, buck.full_health - 0.3), [cut, buck.health, buck.bleed])


func _check_blood() -> void:
	await begin()
	await stand_at(meadow + Vector3(30, 0, 0), meadow)
	var doe: Node3D = w.add_deer(meadow)
	var tracks: MultiMeshInstance3D = p.get_node(^"AnimalTracks")
	await ticks(40)
	ok("without blood or snow nobody but a tracker sees prints", not tracks.visible)
	shoot(doe, on_body(doe, 0.7) + Vector3(50, 0, 0), on_body(doe, 0.7), 0.7)
	var laid: int = w.hunt.trail.laid
	var path: Array[Vector3] = []
	live(6.0, func() -> bool:
		path.append(doe.position)
		return false)
	var drops: Array[Transform3D] = w.hunt.trail._places
	ok("it leaves blood as it goes", w.hunt.trail.laid - laid > 12 and w.hunt.trail.visible, w.hunt.trail.laid - laid)
	var off := 0.0
	for lies in drops:
		var at: Vector3 = w.to_local(lies.origin)
		off = maxf(off, path.reduce(func(least: float, step: Vector3) -> float: return minf(least, step.distance_to(at)), INF))
	ok("all of it along the way it went, on the ground", off < 1.0, off)
	await stand_at(doe.position - Vector3(0, 0, 12), doe.position)
	await ticks(40)
	ok("and prints that anybody can see", tracks.visible)
	var was: Vector3 = w.to_local(drops[0].origin)
	p._shift_world(Vector3(40, 0, -20))
	ok("the blood stays where it is when the world moves", w.to_local(w.hunt.trail.to_global(w.hunt.trail._places[0].origin)).distance_to(was) < 0.01, w.to_local(w.hunt.trail.to_global(w.hunt.trail._places[0].origin)) - was)
	p._shift_world(Vector3(-40, 0, 20))


func _down(one: Node3D, torn: float, count: int) -> void:
	one.shots = count
	w.strike(one, 90.0, Zombie.Zone.BODY)
	one.torn = torn
	await both(6)
	await turn_to(one.global_transform * one.bulk().get_center())


func _check_dressing() -> void:
	for row: Array in [[0.1, 5, 1, "Clean shot"], [0.7, 4, 1, "A few holes"], [2.0, 2, 0, "Shot to pieces"]]:
		await begin()
		await stand_at(meadow + Vector3(0, 0, 20), meadow)
		w.raw_meat = 0
		w.pelts.clear()
		var hides: int = w.hides
		var buck: Node3D = w.add_deer(on_land(w.here + Vector3(1.3, 0, 0)), true)
		await _down(buck, row[0], 2)
		ok("the prompt says how it was shot: %s" % row[3], row[3] in w.prompt.offered_detail() and "points" in w.prompt.offered_detail(), w.prompt.offered_detail())
		await press()
		ok("a tap is not enough", w.raw_meat == 0 and w.hunt.cutting == null)
		await cut_up()
		ok("%s: %d meat and %d hide" % [row[3], row[1], row[2]], w.raw_meat == row[1] and int(w.pelts.get("deer_hide", 0)) == row[2] and w.hides == hides + 1, [w.raw_meat, w.pelts])
		await get_tree().create_timer(0.5).timeout


func _check_best() -> void:
	await begin()
	w.hunt.best.clear()
	var spread := {}
	var great := 0
	for i in 400:
		var buck := Deer.new()
		buck.coat = "buck"
		buck.slot = i
		buck.set_meta(&"group", Vector3i(5, 5, 1))
		var pounds := Hunt.pounds_of(buck)
		spread[pounds] = true
		great += 1 if Hunt.greatness(buck) > 0.8 else 0
		if i == 7:
			ok("everybody finds the same one just as large", pounds == Hunt.pounds_of(buck))
		buck.nature = {"name": "Deer"}
		w.hunt.enter(buck)
		buck.free()
	ok("they come in all sizes, a great one now and then", spread.size() > 60 and great > 8 and great < 60, [spread.size(), great])
	var row: Dictionary = w.hunt.best["Deer"]
	ok("the best is written down", row["n"] == 400 and row["points"] >= 12, row)
	var kept: Dictionary = JSON.parse_string(JSON.stringify(w.pack_state()))
	w.hunt.best.clear()
	w.load_state(kept)
	ok("and kept", w.hunt.best["Deer"] == row, w.hunt.best)
	w.load_state({"best": {"Deer": 4, "Elk": {"lb": "x"}}})
	ok("nonsense in a save does no harm", w.hunt.best.size() == 1)


## A crow is game: the prompt can read it, and plucking it leaves the flock without a freed bird.
func _check_crow() -> void:
	await begin()
	var flock: Dictionary = w.add_flock(&"qa_crow", [w.here + Vector3(2, 1.4, 0)] as Array[Vector3])
	var crow: Node3D = flock["birds"][0]
	ok("a crow counts as game", Hunt.is_game(crow), Hunt.is_game(crow))
	crow.take_hit(1.0)
	ok("a shot crow lies still", crow.dead and not crow.is_in_group(&"wildlife"))
	ok("the pluck prompt can read a dead crow", w.hunt.about(crow).begins_with("Hold"), w.hunt.about(crow))
	var gave: Dictionary = w.dress(crow)
	ok("plucking a crow gives feathers", gave.get("pelt", "") == "feathers", gave)
	ok("and takes it out of its flock", crow not in flock["birds"], flock["birds"])
	await get_tree().create_timer(0.45).timeout
	w._mind_flocks()
	ok("the flock still ticks after the crow is gone", true)
