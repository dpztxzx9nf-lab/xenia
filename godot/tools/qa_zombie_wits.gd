extends "res://tools/qa_sound_light.gd"
# What one infected knows: seeing, losing, searching, smelling and going back.

const Traces := preload("res://scripts/player_traces.gd")
const Wits := preload("res://scripts/zombie_wits.gd")

var stage: Node3D
var walls: Array[Node3D] = []


func _ready() -> void:
	Engine.max_fps = 0
	WorldSfx.silent = true
	WorldStimuli.reset()
	stage = _stage()
	await ticks(10)
	player.set_physics_process(false)
	kit.queue_free()
	await _eyes()
	await _loses()
	await _remembers()
	await _ears_and_nose()
	await _others()
	await _masks()
	await _smoke()
	await _cost()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## One in a poncho covered in blood, see survival/quick_items.gd.
func _masks() -> void:
	player.set_meta(&"exposure", 1.0)
	player.set_meta(&"masked", true)
	player.net_speed = 2.5
	player.position = Vector3(0, 0.05, -4)
	var made := wake_one(Vector3(0, 0.05, 0))
	ok("nobody minds one in a bloody poncho right before them", not await live(made, 3.0, func() -> bool: return made.wits.mood != Wits.Mood.IDLE))
	player.position = Vector3(0, 0.05, 1.3)
	ok("nor right behind them", not await live(made, 1.5, func() -> bool: return made.wits.mood != Wits.Mood.IDLE))
	var steps := WorldStimuli.sound(WorldStimuli.Kind.FOOTSTEP, player.global_position, 12.0, player)
	ok("their steps are like any other", not made.wits.minds(steps))
	player.net_speed = 7.0
	ok("but not when they run", made.wits.minds(steps))
	player.position = Vector3(0, 0.05, -5)
	ok("which soon gives them away", await live(made, 3.0, func() -> bool: return made.wits.hunting()))
	player.net_speed = 2.5
	await live(made, 1.0)
	ok("and it does not forget that for a poncho", made.wits.hunting())
	await clear(made)
	player.position = Vector3(0, 0.05, -0.6)
	made = wake_one(Vector3(0, 0.05, 0))
	ok("one they push against finds out after a moment", not await live(made, 0.5, func() -> bool: return made.wits.hunting()) and await live(made, 2.5, func() -> bool: return made.wits.hunting()))
	await clear(made)
	player.set_meta(&"masked", false)
	player.net_speed = 0.0


func _smoke() -> void:
	player.position = Vector3(0, 0.05, -14)
	var made := wake_one(Vector3(0, 0.05, 0))
	WorldStimuli.smoke(Vector3(0, 0, -7))
	WorldStimuli.skip(3.0)
	ok("nobody sees through smoke", not await live(made, 3.0, func() -> bool: return made.wits.mood == Wits.Mood.HUNT))
	WorldStimuli.skip(WorldStimuli.SMOKE_FOR)
	ok("until it is gone", await live(made, 3.0, func() -> bool: return made.wits.hunting()))
	made._chasing = false
	made.set_physics_process(false)
	WorldStimuli.smoke(player.global_position)
	WorldStimuli.skip(3.0)
	ok("and a cloud round somebody it hunts makes it lose them", await live(made, 4.0, func() -> bool: return made.wits.searching()))
	await clear(made)
	WorldStimuli.smoke(Vector3.ZERO)
	WorldStimuli.skip(3.0)
	WorldStimuli.shift(Vector3(100, 0, 0))
	ok("it moves with the world", WorldStimuli.in_smoke(Vector3(90, 1, 0), Vector3(110, 1, 0)) and not WorldStimuli.in_smoke(Vector3(-10, 1, 0), Vector3(10, 1, 0)))
	ok("past its edge the view is free", not WorldStimuli.in_smoke(Vector3(90, 1, 5), Vector3(110, 1, 5)))
	WorldStimuli.reset()


func wake_one(at: Vector3, turn := 0.0, sort := 0) -> CharacterBody3D:
	var made := _zombie(stage, at)
	made.wits = Wits.new(made)
	made.nature = Zombie.Nature.new(sort)
	made.rotation.y = turn
	made._wander_t = 1e9  # It stands where it is until something moves it.
	made._wander_dir = Vector3.ZERO
	return made


func live(made: CharacterBody3D, seconds: float, until := Callable()) -> bool:
	for i in int(seconds * 60.0):
		if i % 12 == 0:
			made.player = made.wits.think([player] as Array[Node3D], player, 0.2)
		await ticks(1)
		if until.is_valid() and until.call():
			return true
	return false


func wall(at: Vector3, size: Vector3, group := &"") -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	if group != &"":
		body.add_to_group(group)
	stage.add_child(body)
	walls.append(body)


func clear(made: Node) -> void:
	made.queue_free()
	for each in walls:
		each.queue_free()
	walls.clear()
	WorldStimuli.reset()
	await ticks(2)


func _eyes() -> void:
	player.set_meta(&"exposure", 1.0)
	player.position = Vector3(0, 0.05, -14)
	var made := wake_one(Vector3(0, 0.05, 0))
	ok("it notices who stands before it", await live(made, 3.0, func() -> bool: return made._chasing))
	await clear(made)
	made = wake_one(Vector3(0, 0.05, 0), PI)
	await live(made, 3.0)
	ok("not who stands behind it", not made._chasing and made._lure_left <= 0.0)
	player.position = Vector3(0, 0.05, 1.9)
	made.rotation.y = 0.0
	ok("unless they are right there", await live(made, 0.5, func() -> bool: return made._chasing))
	await clear(made)
	player.position = Vector3(0, 0.05, -14)
	wall(Vector3(0, 2, -7), Vector3(20, 5, 0.4))
	made = wake_one(Vector3(0, 0.05, 0))
	await live(made, 3.0)
	ok("not through a wall", not made._chasing)
	await clear(made)
	wall(Vector3(0, 2, -7), Vector3(20, 5, 0.1), &"glass_panes")
	made = wake_one(Vector3(0, 0.05, 0))
	ok("but through a window", await live(made, 3.0, func() -> bool: return made._chasing))
	await clear(made)
	# Somebody who hides behind the very door it stands at.
	player.position = Vector3(0, 0.05, -6)
	wall(Vector3(0, 2, -1.1), Vector3(20, 5, 0.2), &"breakable")
	made = wake_one(Vector3(0, 0.05, 0))
	var blows := [0]
	made.swung.connect(func() -> void: blows[0] += 1)
	await live(made, 4.0)
	ok("it leaves a door alone while it knows of nobody", blows[0] == 0 and not made._chasing, blows)
	made.wits.told(player)
	ok("and beats at it once it does", await live(made, 4.0, func() -> bool: return blows[0] > 0))
	await clear(made)
	player.position = Vector3(0, 0.05, -14)
	player.set_meta(&"exposure", 0.4)
	made = wake_one(Vector3(0, 0.05, 0))
	await live(made, 3.0)
	ok("nor who lies low in the dark", not made._chasing)
	player.set_meta(&"exposure", 1.0)
	await clear(made)
	# Off to the side of its look, still in daylight, lost once the cone closes.
	player.position = Vector3(sin(0.95) * 14.0, 0.05, -cos(0.95) * 14.0)
	made = wake_one(Vector3(0, 0.05, 0))
	ok("in the light it still catches who stands off to the side", await live(made, 3.0, func() -> bool: return made._chasing))
	await clear(made)
	WorldStimuli.darkness = 1.0
	made = wake_one(Vector3(0, 0.05, 0))
	await live(made, 3.0)
	ok("in the dark that same place is out of its cone", not made._chasing)
	WorldStimuli.darkness = 0.0
	await clear(made)


func _loses() -> void:
	player.position = Vector3(0, 0.05, -12)
	var made := wake_one(Vector3(0, 0.05, 0))
	await live(made, 3.0, func() -> bool: return made._chasing)
	# They slip behind a long wall, and are gone from there.
	wall(Vector3(0, 2, -9), Vector3(24, 5, 0.4))
	var lost := player.position
	await live(made, 1.6)
	player.position = Vector3(60, 0.05, -60)
	await live(made, 2.0)
	ok("behind a wall it loses them", not made._chasing and made.wits.searching())
	ok("and goes where it saw them last, not where they are", made._lure.distance_to(lost) < 1.0, made._lure)
	ok("and it does not keep their live place once they are gone", made.wits.last_seen.distance_to(lost) < 1.5, made.wits.last_seen)
	var leads := {}
	var ends: bool = await live(made, 70.0, func() -> bool:
		leads[made._lure.snappedf(0.1)] = true
		return made.wits.mood == Wits.Mood.IDLE)
	ok("it looks in some places near there", leads.size() >= 2, leads.size())
	ok("and gives up", ends)
	ok("it remembers the place", made.wits.places.size() == 1 and made.wits.places[0]["at"].distance_to(lost) < 6.0, made.wits.places)
	var pack := {}
	Wits.put_away(made, pack, stage)
	await clear(made)
	made = wake_one(Vector3(30, 0.05, 30))
	Wits.recall(made, pack, stage)
	ok("and still does when its pack comes back", made.wits.places.size() == 1 and pack["minds"].is_empty())
	await clear(made)


func _remembers() -> void:
	player.position = Vector3(150, 0.05, 150)
	var made := wake_one(Vector3(0, 0.05, 0))
	var there := Vector3(18, 0, 0)
	made.wits.places.append({"at": there, "worth": 1.0})
	made._wander_t = 0.0
	var nearest := [INF]
	await live(made, 400.0, func() -> bool:
		nearest[0] = minf(nearest[0], made.global_position.distance_to(there))
		return made.wits.searching())
	ok("on its rounds it goes back there", nearest[0] < 5.0, nearest[0])
	ok("and thinks less of it when nobody is there", made.wits.places.size() == 1 and made.wits.places[0]["worth"] < 1.0, made.wits.places)
	made.wits.shift(Vector3(100, 0, 0))
	ok("its memory moves with the world", made.wits.places[0]["at"].distance_to(there + Vector3(100, 0, 0)) < 0.1)
	await clear(made)


func _ears_and_nose() -> void:
	player.position = Vector3(0, 0.05, 11)
	var made := wake_one(Vector3(0, 0.05, 0))
	WorldStimuli.footstep(player.position, false, true, player)
	ok("steps behind it make it come and look", await live(made, 6.0, func() -> bool: return made._chasing))
	await clear(made)
	player.position = Vector3(0, 0.05, 11)
	wall(Vector3(0, 2, 5.5), Vector3(20, 5, 0.4))
	made = wake_one(Vector3(0, 0.05, 0))
	WorldStimuli.footstep(player.position, false, true, player)
	ok("a wall takes most of a sprint", not await live(made, 4.0, func() -> bool: return made._lure_left > 0.0 or made.wits.searching()))
	await clear(made)
	player.position = Vector3(0, 0.05, 11)
	wall(Vector3(0, 2, 5.5), Vector3(20, 5, 0.1), &"glass_panes")
	made = wake_one(Vector3(0, 0.05, 0))
	WorldStimuli.footstep(player.position, false, true, player)
	ok("glass still lets a sprint through", await live(made, 6.0, func() -> bool: return made._lure_left > 0.0 or made.wits.searching() or made._chasing))
	await clear(made)
	player.position = Vector3(0, 0.05, 11)
	wall(Vector3(0, 2, 5.5), Vector3(20, 5, 0.4))
	made = wake_one(Vector3(0, 0.05, 0))
	WorldStimuli.gunshot("ak", player.position, false)
	ok("a rifle still carries through a wall", await live(made, 4.0, func() -> bool: return made._lure_left > 0.0 or made.wits.searching()))
	await clear(made)
	player.position = Vector3(0, 0.05, 16)
	wall(Vector3(0, 2, 8), Vector3(20, 5, 0.4))
	made = wake_one(Vector3(0, 0.05, 0))
	WorldStimuli.gunshot("ak", player.position, true)
	ok("a suppressed shot through a wall does not", not await live(made, 3.0, func() -> bool: return made._lure_left > 0.0 or made.wits.searching()))
	await clear(made)
	made = wake_one(Vector3(0, 0.05, 0))
	player.health = 30.0
	ok("it smells blood", await live(made, 4.0, func() -> bool: return made.wits.searching() and made._lure.distance_to(player.position) < 6.0))
	player.health = 100.0
	await clear(made)
	player.position = Vector3(0, 0.05, 1.6)
	made = wake_one(Vector3(0, 0.05, 0))
	player.set_meta("crouching", true)
	await live(made, 2.0)
	ok("who creeps up behind it is not struck", not made._chasing and made._swing_in < 0.0)
	player.remove_meta("crouching")
	made.provoke(player)
	await live(made, 0.3)
	ok("a hit tells it who", made._chasing)
	await clear(made)


func _others() -> void:
	var body := Node3D.new()
	stage.add_child(body)
	body.position = Vector3(5, 0, 0)
	Traces.leave(body, 4.0, false, Vector3.FORWARD)
	ok("others are heard walking", WorldStimuli.strongest(Vector3.ZERO) != null)
	WorldStimuli.reset()
	body.set_meta("crouching", true)
	Traces.leave(body, 1.0, false, Vector3.FORWARD)
	ok("and not creeping", WorldStimuli.strongest(Vector3.ZERO) == null)
	body.set_meta("lamp", true)
	Traces.leave(body, 0.0, false, Vector3.FORWARD)
	ok("their lamp shines", WorldStimuli.beam_on(Vector3(5, 1, -10)) != null)
	WorldStimuli.reset()
	Traces.drive(body, {"l": Vector3(12, 0, 0), "th": 0.6, "e": 3})
	ok("their engine is heard", WorldStimuli.strongest(Vector3(40, 0, 0)) != null)
	Traces.drive(body, {"l": [0, 0, 0], "th": 0.0, "e": 0})
	body.queue_free()
	WorldStimuli.reset()


func _cost() -> void:
	player.position = Vector3(0, 0.05, -20)
	var crowd: Array[CharacterBody3D] = []
	for i in 40:
		crowd.append(wake_one(Vector3(i % 8 * 2.0 - 8.0, 0.05, floorf(i / 8.0) * 2.0)))
	await ticks(4)
	var open: Array[Node3D] = [player]
	var began := Time.get_ticks_usec()
	for k in 200:
		for made in crowd:
			made.wits.think(open, player, 0.0)
	var each := (Time.get_ticks_usec() - began) / 200.0
	print("COST forty of them, one look: %.0f us, or %.1f us a frame at 145" % [each, each * 5.0 / 145.0])
	ok("looking about costs little", each < 4000.0, each)
	for made in crowd:
		made.queue_free()
