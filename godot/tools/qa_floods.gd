extends Node
## Storm drains that fill: how high and when by season, what the water does to whoever is in it, how
## they get out, and what it washes to the mouths.
## godot --headless --path godot res://tools/qa_floods.tscn -- --no-signin

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Save := preload("res://scripts/world_gen/storm_drains/drain_save.gd")
const SLOT := WorldWeather.SLOT
const STORM := 6  # Its place in WorldWeather.ROUND.

var fails := 0
var p: Node3D
var d: Node3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _wait(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Save.path = "user://qa_floods.json"
	Career.use_qa_account("qa_floods")
	Climate.hold(0.4)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	d = p.get_node("StormDrains")
	var air: WorldAtmosphere = p.zone.atmosphere
	air.paused = true
	air.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	_check_clock(air)
	await _check_swim()
	await _check_ladder()
	await _check_washed(air)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _peak(area: StringName) -> float:
	return Flood.deep_from(Flood.full(area, (STORM + 1) * SLOT))


func _check_clock(air: WorldAtmosphere) -> void:
	if WeeklyModifiers.storm_boost() or WeeklyModifiers.storm_slot_scale() != 1.0:
		print("note  this week changes the weather's clock")
	var town := &"main_street"
	ok("before the storm the drains only trickle", Flood.deep_from(Flood.full(town, STORM * SLOT - 200.0)) < 0.0)
	var spring := _peak(town)
	ok("a spring storm fills them", spring > 1.9 and spring <= Flood.MOST, spring)
	var half := Flood.deep_from(Flood.full(town, STORM * SLOT + 120.0))
	ok("within minutes, not at once", half > 0.1 and half < 1.2, half)
	var after := Flood.deep_from(Flood.full(town, (STORM + 1) * SLOT + 780.0))
	ok("and it has run off a quarter of an hour later", after < 0.1, after)
	Climate.hold(1.4)
	var summer := _peak(town)
	var desert := _peak(&"desert_rose_motel")
	ok("in summer it is for wading in town, and a flash flood in the desert", summer < 1.25 and summer > 0.1 and desert > 1.9, [summer, desert])
	Climate.hold(3.4)
	ok("frozen ground lets nothing down", _peak(town) < 0.0, _peak(town))
	Climate.hold(0.4)
	ok("cellars and mines stay dry", _peak(&"millbrook") < 0.0 and _peak(&"cinder_ridge") < 0.0)
	var step := 0.0
	var began := Time.get_ticks_usec()
	for i in 1200:
		step = maxf(step, absf(Flood.deep_from(Flood.full(town, STORM * SLOT + i)) - Flood.deep_from(Flood.full(town, STORM * SLOT + i + 1.0))))
	ok("it never jumps", step < 0.02, step)
	print("note  %.1f us to ask" % ((Time.get_ticks_usec() - began) / 2400.0))
	air._spell_seconds = (STORM + 0.5) * SLOT
	ok("the game's own clock says the same", Flood.deep(town) > 1.0 and Flood.rising(town), Flood.deep(town))
	air._spell_seconds = 10.0


func _put(spot: Vector3) -> void:
	p.water.swimmer.leave()
	p.player.velocity = Vector3.ZERO
	p.player.health = 100.0
	p.player.global_position = p.zone.to_global(spot)
	p.zone.terrain.flush()
	p.zone.pois.flush()


func _here() -> Vector3:
	return p.zone.to_local(p.player.global_position)


func _check_swim() -> void:
	var swimmer: Node3D = p.water.swimmer
	Flood.hold(0.0)
	var run := Sites.run_between(&"mt_bend", &"mt_top")
	var origin: Vector3 = Sites.areas()[&"main_street"]["origin"]
	var start: Vector3 = origin + run["frame"] * Vector3(1.8, 0.05, 20.0)
	_put(start)
	await _wait(60)
	ok("a dry drain is walked in", swimmer.immersion == 0.0 and not swimmer.swimming())
	Flood.hold(0.45)
	var from := _here()
	await _wait(120)
	var pulled := _here() - from
	ok("knee deep it is waded in, and pulls towards the way out", swimmer.immersion > 0.4 and not swimmer.swimming() and pulled.dot(Vector3(run["way"].x, 0, run["way"].y) * Flood.way_of(run)) > 0.02, [swimmer.immersion, pulled])
	Flood.hold(1.0)
	await _wait(90)
	ok("when it is deep they swim", swimmer.swimming(), swimmer.immersion)
	from = _here()
	await _wait(180)
	pulled = _here() - from
	ok("the current carries them", pulled.length() > 2.0 and pulled.dot(Vector3(run["way"].x, 0, run["way"].y) * Flood.way_of(run)) > 2.0, pulled)
	ok("with their head out of the water and under the roof", not swimmer.head_under and swimmer.breath > 99.0 and _here().y - origin.y < Flood.MOST, _here().y - origin.y)
	await _wait(1200)
	ok("nobody is lost through a wall", not Sites.where(_here()).is_empty(), Sites.where(_here()).get("room", Sites.where(_here()).get("run", {}).get("mouth", "")))
	ok("the tint for eyes under water is not on", not p.water._eyes_under())
	# Low rooms and service tunnels too.
	var tight := Sites.run_between(&"kc_valves", &"kc_bank")
	_put(Sites.areas()[&"kelp_bay_city"]["origin"] + tight["frame"] * Vector3(0, 0.3, 12.0))
	await _wait(240)
	ok("in the lowest tunnel there is still air", swimmer.swimming() and not swimmer.head_under, [swimmer.immersion, _here().y])
	Flood.hold(0.0)
	await _wait(120)
	ok("when it has run off they stand on their feet", not swimmer.swimming() and p.player.is_on_floor() and p.player.weapon != "", [swimmer.immersion, p.player.is_on_floor(), p.player.weapon, p.player.traversal, _here()])


func _check_ladder() -> void:
	Flood.hold(1.0)
	var i := 0
	while Sites.ways()[i]["id"] != "main_street_0":
		i += 1
	var way := Sites.ways()[i]
	var origin: Vector3 = Sites.areas()[way["area"]]["origin"]
	_put(origin + way["frame"] * Vector3(0, 0.6, 0.0))
	await _wait(40)
	ok("they swim at the foot of a ladder", p.water.swimmer.swimming())
	var rungs: Node3D = d.ladder_in_reach()
	ok("the rungs are in reach", rungs != null and rungs.number == i)
	ok("and offered", "Climb" in p.water.offers.offered(), p.water.offers.offered())
	Input.action_press("interact")
	await _wait(4)
	Input.action_release("interact")
	ok("they take hold of them", p.player.traversal == rungs, p.player.traversal)
	Input.action_press("move_forward")
	await _wait(600)
	Input.action_release("move_forward")
	ok("and climb into the street", _here().y > (way["street"] as Transform3D).origin.y - 0.4 and p.player.traversal == null, [_here().y, way["street"].origin.y])


func _check_washed(air: WorldAtmosphere) -> void:
	Flood.hold(0.0)
	d.infected.washed_out = 0
	var i := 0
	while Sites.ways()[i]["id"] != "main_street_2":
		i += 1
	var street: Transform3D = Sites.ways()[i]["street"]
	var stand := street * Vector3(6, 0, 40)
	stand.y = p.zone.field.height_at(stand.x, stand.z) + 0.2
	_put(stand)
	await _wait(60)
	var before: int = d.infected.washed_out
	# One of those who stand behind this mouth is up already.
	var posts: Array = d.infected._posts_by(i)
	var post: int = posts[0]
	var spot: Vector3 = Sites.post_of(post).origin
	var up: CharacterBody3D = d.infected.make.call(p.zone.to_global(spot), 0, 0, 0.0, d.infected._packs[post])
	p._packs[d.infected._packs[post]]["left"] += 1
	d.infected._keep(post, up.arena_id, up)
	var id: int = up.arena_id
	Flood.hold(1.0)
	await _wait(120)
	var near := 0
	for zombie: Node3D in p._zombies.values():
		near += int(p.zone.to_local(zombie.global_position).distance_to(street.origin) < 9.0)
	ok("a flood washes the infected out of the mouth", before == 0 and d.infected.washed_out > 0 and near > 0, [d.infected.washed_out, near])
	ok("whoever was up already is not there twice", not d.infected.held.has(post) and not p._zombies.has(id) and d.infected._outside.has(post), d.infected._outside.keys())
	ok("and nobody stands at their post while they are out", d.infected._outside.keys().all(func(k: int) -> bool: return not d.infected.held.has(k)))
	var once: int = d.infected.washed_out
	await _wait(240)
	ok("once a flood", d.infected.washed_out == once)
	Flood.release()
	air._spell_seconds = (STORM + 1) * SLOT + 1500.0
	await _wait(90)
	var wreck: Node3D = d.view.areas[&"main_street"].wrecks[0]
	ok("the water has gone and left a crate in the mouth", Flood.last_over(&"main_street") == STORM and wreck.there, Flood.last_over(&"main_street"))
	air._spell_seconds = 100.0
	await _wait(90)
	ok("where there was no flood there is none", not wreck.there)
	air._spell_seconds = (STORM + 1) * SLOT + 1500.0
	await _wait(90)
	var scrap: int = p.loot.loose.size()
	d.search(wreck)
	await _wait(20)
	ok("it pays", wreck.looted and p.loot.loose.size() > scrap)
	await _wait(120)
	ok("and only once", wreck.looted and not wreck.search())
	air._spell_seconds = 100.0
	await _wait(90)
	air._spell_seconds = (STORM + 1) * SLOT + 1500.0
	await _wait(400)
	ok("nor when they come back to it after the same flood", wreck.there and wreck.looted)
	air._spell_seconds = (STORM + 1 + WorldWeather.ROUND.size()) * SLOT + 1500.0
	await _wait(400)
	ok("the next flood leaves another crate, and that one is full", wreck.there and not wreck.looted and not p.stock.is_empty(wreck), [wreck._flood, wreck.looted])
	var more: int = p.loot.loose.size()
	d.search(wreck)
	await _wait(20)
	ok("which pays as well", wreck.looted and p.loot.loose.size() > more)
