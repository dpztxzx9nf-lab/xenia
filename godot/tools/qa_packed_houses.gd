extends "res://tools/qa_hordes.gd"
## Crowds that fill a building: how they get in, stay in, come out and are shut in, who is up in there
## when somebody comes, what it shows of it, what is trapped inside, and a fire in it.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_packed_houses.tscn -- --no-signin
## With --only=rules, rooms, lure, boards or fire it does that part, so they can run side by side.

const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")
const Loot := preload("res://tools/loot_on_ground.gd")

var house: Houses.House


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	hordes = p.hordes
	roads = Places.field().roads
	WorldStimuli.darkness = 0.0
	WorldStimuli.hushed = func(_at: Vector3) -> bool: return true
	house = Houses.all()[Houses.all().find_custom(func(one: Houses.House) -> bool: return one.pad == &"desert_rose_motel" and one.what == &"lodging")]
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	_check_first()
	_quiet()
	for pack: Dictionary in p._packs:
		if not pack.get("horde", false):
			pack["rest"] = 1e9
	for part: Array in [["rules", _check_rules], ["rooms", _check_rooms], ["lure", _check_lure], ["boards", _check_boards], ["fire", _check_fire]]:
		if only in ["", part[0]]:
			await (part[1] as Callable).call()
			_quiet()
	WorldStimuli.hushed = Callable()
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Everybody else's noise is hushed here, so only this one is heard.
func shoot(spot: Vector2) -> void:
	var was := WorldStimuli.hushed
	WorldStimuli.hushed = Callable()
	super(spot)
	WorldStimuli.hushed = was


func middle() -> Vector2:
	return Hordes._flat(house.middle)


func _check_first() -> void:
	var packed: Array = hordes.bands.keys().filter(func(slot: int) -> bool: return hordes.house_of(slot) != null)
	ok("two buildings are full from the start", packed.size() == 2, packed.map(func(slot: int) -> Array: return [hordes.house_of(slot).pad, hordes.house_of(slot).title, hordes.size_of(slot)]))
	ok("with fewer than they hold", packed.all(func(slot: int) -> bool: return hordes.size_of(slot) >= Hordes.ENOUGH and hordes.size_of(slot) < hordes._full(slot)))
	ok("there are many to choose from", Houses.all().size() > 50, Houses.all().size())
	ok("no two of them are mistaken for each other", Houses.all().all(func(one: Houses.House) -> bool: return Houses.at(Hordes._flat(one.middle)) == one))


func _check_rules() -> void:
	# A horde that found nobody near it.
	var slot := crowd(middle() + Vector2(50, 20), 20)
	pass_time(1)
	ok("a crowd near a building sets off for it", hordes.bands[slot].get("house") == house and hordes.house_of(slot) == null, hordes.bands[slot])
	var key: int = p.stock.rules.key_of(house.bag)
	p.stock.rules._put(key, 0.0)
	pass_time(60)
	ok("and is in it soon after", hordes.house_of(slot) == house and at(slot).distance_to(middle()) < 0.1, at(slot))
	ok("there is something in the pack of whoever hid there", not p.stock.rules.is_empty(key))
	ok("the others are told where it is", Houses.at(Vector2(hordes.pack_rows()[0][1], hordes.pack_rows()[0][2])) == house)
	hordes.follow(JSON.parse_string(JSON.stringify(hordes.pack_rows())))
	hordes.bands.clear()
	hordes.adopt()
	ok("whoever takes over has them in there as well", hordes.house_of(slot) == house and hordes.size_of(slot) == 20)
	shoot(middle() + Vector2(6, 0))
	pass_time(20)
	ok("a fight inside is nothing to leave for", hordes.house_of(slot) == house)
	WorldStimuli._sounds.clear()
	shoot(middle() + Vector2(70, 0))
	pass_time(2)
	ok("nor is a single shot outside", hordes.house_of(slot) == house, hordes.bands[slot]["drawn"])
	var lure := middle() + Vector2(70, 0)
	var seconds := [0]
	pass_time(90, func() -> bool:
		shoot(lure)
		seconds[0] += 1
		return hordes.house_of(slot) == null)
	ok("noise that goes on brings them out", hordes.house_of(slot) == null and hordes.bands[slot]["goal"].distance_to(lure) < 1.0 and seconds[0] > 5, seconds)
	WorldStimuli._sounds.clear()
	pass_time(200)
	ok("with nobody there they go back in", hordes.house_of(slot) != null, hordes.bands[slot])
	_quiet()
	slot = hordes.fill(house, 0.5)
	hordes.row(slot)["count"] = house.holds
	pass_time(3)
	ok("a full one spills into the street", hordes.size_of(slot) == house.holds - house.holds / 2 and hordes.house_of(slot) == house and hordes._walking() == 1, hordes.pack_rows())
	_quiet()
	slot = hordes.fill(house, 0.3)
	var before := hordes.size_of(slot)
	pass_time(1500)
	ok("more wander in", hordes.size_of(slot) > before, [before, hordes.size_of(slot)])
	_quiet()
	var homes := hordes.homes
	hordes.homes = func() -> Array: return [house.middle + Vector3(40, 0, 0)]
	slot = crowd(middle() + Vector2(50, 20), 20)
	pass_time(3)
	ok("none next to a base", not hordes.bands[slot].has("house"))
	hordes.homes = homes
	_quiet()
	# Where the road ends.
	var near := on_road(&"bay_highway", 200, -1, 12)
	var found := false
	for other in Houses.all():
		if not hordes.may_stand(Hordes._flat(other.middle)):
			continue
		var i := 0
		for n in roads.px.size():
			if Hordes._flat(other.middle).distance_to(Vector2(roads.px[n], roads.pz[n])) < Hordes._flat(other.middle).distance_to(Vector2(roads.px[i], roads.pz[i])):
				i = n
		if Hordes._flat(other.middle).distance_to(Vector2(roads.px[i], roads.pz[i])) < 80.0:
			slot = hordes.start(roads.point(i), 14, {"road": roads.road_of[i], "i": i, "dir": 1})
			found = hordes._ends_here(slot)
			break
	ok("a horde whose road ends in a town goes in there", found and hordes.bands.has(near), hordes.bands.get(slot))


## The player some metres in front of the door, with their eyes on it.
func before_door(far: float) -> void:
	var out := house.way_out(house.doors[0])
	await stand(house.doors[0] + out * far)
	p.player.set_meta(&"exposure", 0.05)
	p.player.set_physics_process(false)
	var way: Vector3 = -(p.zone.global_basis * out)
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.look_yaw = p.player.camera_rig.yaw


func inside_now() -> int:
	return up().filter(func(each: Node3D) -> bool: return house.has(p.zone.to_local(each.global_position), 0.3)).size()


func _check_rooms() -> void:
	var slot := hordes.fill(house, 0.7)
	var many := hordes.size_of(slot)
	await before_door(40.0)
	await until(func() -> bool: return up().size() >= Hordes.BODIES, 900)
	await ticks(60)
	ok("they are up in its rooms, so many at once", up().size() == Hordes.BODIES and inside_now() == Hordes.BODIES, [up().size(), inside_now(), many])
	var upstairs := up().filter(func(each: Node3D) -> bool: return p.zone.to_local(each.global_position).y > house.middle.y + 2.5).size()
	ok("on both floors", upstairs > 1 and upstairs < Hordes.BODIES - 1, upstairs)
	var were := {}
	for each: Node3D in up():
		were[each.arena_id] = p.zone.to_local(each.global_position)
	await ticks(900)
	var moved: Array = up().map(func(each: Node3D) -> float: return were.get(each.arena_id, Vector3.INF).distance_to(p.zone.to_local(each.global_position)))
	ok("with nobody about they stand where they are", inside_now() == Hordes.BODIES and moved.all(func(far: float) -> bool: return far < 4.0) and moved.filter(func(far: float) -> bool: return far < 0.6).size() >= Hordes.BODIES / 2, moved)
	p.packed_view.look()
	var signs: Variant = p.packed_view.signs.get(house.id)
	ok("its door is scratched and there is blood before it", signs != null and signs.scratches.size() >= 2 and signs.blood.laid >= 4, [signs.scratches.size(), signs.blood.laid] if signs else null)
	var bag: Node3D = signs.bag
	ok("the pack lies on the floor in there and can be found", bag != null and not bag.looted and p.get_node("PoiInteriors").boxes().has(bag) and p.stock.key_of(bag) == p.stock.rules.key_of(house.bag))
	ok("nobody sees any of them from far off through the walls", not p.horde_view._crowds[slot].visible)
	var people := [p.zone.to_local(p.player.global_position)]
	var began := Time.get_ticks_usec()
	for i in 100:
		hordes.tick(0.2, people)
	var tick := (Time.get_ticks_usec() - began) / 100.0
	began = Time.get_ticks_usec()
	for i in 100:
		p.packed_view.look()
	var sight := (Time.get_ticks_usec() - began) / 100.0
	ok("it costs next to nothing", tick < 2500.0 and sight < 2500.0, "%d us five times a second, %d us twice a second" % [tick, sight])
	# One after another falls, and the rest come from where nobody looks.
	var close := INF
	var fell := 0
	var known := up()
	p.player.global_position = p.zone.to_global(house.doors[0] - house.way_out(house.doors[0]) * 1.2 + Vector3.UP * 0.1)
	for i in 4000:
		if not hordes.bands.has(slot):
			break
		if i % 20 == 0 and not up().is_empty():
			p._land_hit(Net.local_id, up()[0].arena_id, 60.0, 1)
			fell += 1
		await ticks(1)
		for each: Node3D in up():
			if not known.has(each):
				known.append(each)
				close = minf(close, each.global_position.distance_to(p.player.global_position))
	ok("all of them can be killed, room by room", fell >= many and not hordes.bands.has(slot), [fell, many])
	ok("and none came up beside the player", close >= Hordes.BESIDE - 1.0, close)
	p.packed_view.look()
	ok("what it looked like stays while the player is there", p.packed_view.signs.has(house.id) and p.packed_view.full.is_empty())
	p.player.global_position = bag.global_position + Vector3(0.9, 0.1, 0)
	await ticks(5)
	var opened: bool = p.get_node("PoiInteriors").search(bag)
	await ticks(90)
	var lying := get_tree().get_nodes_in_group("loot").size()
	ok("the pack spills what was in it", opened and bag.looted and p.stock.is_empty(bag), lying)
	p.player.set_physics_process(true)
	await stand(house.middle + Vector3(260, 0, 0))
	p.packed_view.look()
	await ticks(3)
	ok("and is gone once they have left", not p.packed_view.signs.has(house.id) and not is_instance_valid(bag))


func _check_lure() -> void:
	var slot := hordes.fill(house, 0.4)
	await before_door(34.0)
	await until(func() -> bool: return up().size() >= 12, 900)
	for each: Node3D in up():
		each.asleep = false
	var lure := house.doors[0] + house.way_out(house.doors[0]) * 60.0
	await stand(house.middle + Vector3(80, 0, 40))
	p.player.set_physics_process(false)
	p.player.set_meta(&"exposure", 0.02)
	WorldStimuli.hushed = Callable()
	for i in 60 * 60:
		if i % 30 == 0:
			WorldStimuli.horn(p.zone.to_global(lure), self)
		await ticks(1)
		if inside_now() <= 3:
			break
	ok("a horn down the street empties it", inside_now() <= 4 and hordes.house_of(slot) == null, [inside_now(), up().size(), hordes.bands.get(slot)])
	WorldStimuli.hushed = func(_at: Vector3) -> bool: return true
	p.player.set_physics_process(true)


func _check_boards() -> void:
	await before_door(3.0)
	await ticks(60)
	var out := house.way_out(house.doors[0])
	var wall: Node3D = p.get_node("SiegeTactics").put_planks(Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), p.zone.to_global(house.doors[0] + out * 0.15)), Vector2(1.35, 2.04))
	ok("its door can be boarded up", wall != null and hordes._nailed_up(house))
	var slot := crowd(middle() + Vector2(50, 20), 20)
	for i in 10:
		hordes.tick(0.2, NOBODY)
	ok("nobody goes into one that is boarded up", hordes.bands[slot].get("house") != house)
	hordes.end(slot)
	slot = hordes.fill(house, 0.5)
	ok("those who are in it are not heard", hordes._moans().is_empty())
	var stays := true
	for i in 300:
		shoot(middle() + Vector2(60, 0))
		hordes.tick(0.2, NOBODY)
		stays = stays and hordes.house_of(slot) == house
	WorldStimuli._sounds.clear()
	ok("and do not get out for a noise", stays)
	hordes.row(slot)["count"] = house.holds
	hordes.tick(0.2, NOBODY)
	ok("nor spill into the street", hordes.size_of(slot) == house.holds)
	if wall:
		wall.breach()
	await ticks(3)
	ok("until the boards are down", not hordes._nailed_up(house))
	p.player.set_physics_process(true)


func _check_fire() -> void:
	var slot := hordes.fill(house, 0.7)
	var many := hordes.size_of(slot)
	await before_door(16.0)
	await until(func() -> bool: return up().size() >= Hordes.BODIES, 900)
	p.packed_view.look()
	var bag: Node3D = p.packed_view.signs[house.id].bag
	var told := [0]
	p.throwables.tell = func(words: Dictionary) -> void: told[0] += int(int(words["w"]) == p.throwables.What.KINDLED)
	p.throwables._on_bottle_shattered(p.zone.to_global(house.doors[0] - house.way_out(house.doors[0]) * 1.8 + Vector3.UP * 0.1), Vector3.UP, null)
	ok("a bottle through the door sets it alight", p.packed_view.fire.burning.has(house.id))
	var most := 0
	var seconds := 0
	while p.packed_view.fire.burning.has(house.id) and seconds < 120:
		await ticks(60)
		seconds += 1
		most = maxi(most, p.throwables.fires.size())
	ok("it burns from end to end, no more than a few fires at once", seconds > 20 and seconds < 110 and most <= p.throwables.MOST_FIRES and told[0] > 6, [seconds, most, told[0]])
	ok("most of those inside burn", not hordes.bands.has(slot) or hordes.size_of(slot) < many / 3, [many, hordes.size_of(slot) if hordes.bands.has(slot) else 0])
	ok("and so does what was trapped with them", bag.looted and not bag.visible and p.stock.is_empty(bag))
	p.player.set_physics_process(true)
