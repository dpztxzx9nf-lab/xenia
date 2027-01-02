extends "res://tools/qa_open_world.gd"
## What lies under the places, played alone with real input where a player gives it: nothing moves
## anybody but their own feet and hands, every lid is climbed down and up again, every mouth is
## walked in and out, all of it is closed and joined up, lamps glow until they are shot, smugglers'
## crates pay once, idle infected of human size stand in the dark, and the maps show what has been found.
## godot --headless --path godot res://tools/qa_storm_drains.tscn -- --no-signin
## Add --slice=0/3 to do every third lid or mouth only, and
## --part=shape, climb, mouths, walk, lamps, caches, zombies, maps or server to run one part.

const Ground := preload("res://tools/loot_on_ground.gd")
const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/storm_drains.gd")
const Save := preload("res://scripts/world_gen/storm_drains/drain_save.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Bunkers := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Zombie := preload("res://scripts/zombie.gd")
const FASTER := 3
## Nobody ever moves further than this in one step of the physics: a long stride, or up over a lid.
const STRIDE := 0.4
const PARTS: Array[String] = ["shape", "climb", "mouths", "walk", "lamps", "caches", "zombies", "maps", "server"]

var d: Drains
var _last := Vector3.INF
var _leap := 0.0


func _ready() -> void:
	Engine.max_fps = 0
	# Three times as fast as life, in steps of the same length as ever.
	Engine.physics_ticks_per_second *= FASTER
	Engine.time_scale = FASTER
	Engine.max_physics_steps_per_frame = 24
	seed(23)
	WorldStimuli.reset()
	# Never the player's own.
	Save.path = "user://qa_storm_drains_%d.json" % OS.get_process_id()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	d = p.get_node_or_null("StormDrains")
	ok("the world has its storm drains", d != null)
	if d:
		for part in PARTS:
			if _part(part):
				var began := Time.get_ticks_msec()
				await call("_check_" + part)
				print("---- %s: %.1f s" % [part, (Time.get_ticks_msec() - began) / 1000.0])
	if FileAccess.file_exists(Save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


## Whether this run is the one that does the number, see --slice.
func _mine(number: int) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--slice="):
			return number % int(arg.get_slice("/", 1)) == int(arg.trim_prefix("--slice=").get_slice("/", 0))
	return true


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


## By the clock and not by steps, for what waits on a long jump that loads its ground.
func settled(what: Callable, seconds: float) -> bool:
	var began := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - began < seconds * 1000.0:
		await get_tree().process_frame
	return what.call()


## Every step of the physics, how far the player has gone since the last. True once it is there.
func track(what: Callable, seconds: float) -> bool:
	_last = here()
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
		_leap = maxf(_leap, here().distance_to(_last))
		_last = here()
	return what.call()


## Stand at a place in world metres.
func stand(spot: Vector3, look := Vector3.FORWARD) -> void:
	put(spot + Vector3.UP * 0.03)
	p.player.health = p.player.max_health
	face(look)


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame


func ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(p.zone.to_global(from), p.zone.to_global(to), 1, [p.player.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(query)


func empty() -> void:
	for id: int in p._zombies.keys():
		p._retire(p._zombies[id])
	p._zombies.clear()
	d.infected.forget()
	for k in Plan.POSTS.size():
		d.infected.rest[k] = 9999.0


## Walk to a place in world metres. Whether they got there within a while.
func walk(goal: Vector3, near := 0.7, seconds := 30.0) -> bool:
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var there := await track(func() -> bool:
		var way := goal - here()
		way.y = 0.0
		if way.length() > 0.05:
			face(way)
		return way.length() < near, seconds)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	return there


# Shape

func _check_shape() -> void:
	_check_pod_tunnels()
	empty()
	var lids := Sites.ways().filter(func(way: Dictionary) -> bool: return way["kind"] == &"lid").size()
	var ids := {}
	for way in Sites.ways():
		ids[way["id"]] = true
	ok("every lid stands in the street, every way in has an id of its own", p.get_node("PoiInteriors").drains.grates.size() == lids and ids.size() == Sites.ways().size(), [lids, ids.size()])
	# Nothing is any nearer under the ground than it is over it.
	var short: Array[String] = []
	var least := INF
	for way in Sites.ways():
		var reach := Sites.reach_from(way["room"])
		for other in Sites.ways():
			if other["area"] != way["area"] or not reach.has(other["room"]) or other["id"] == way["id"]:
				continue
			var a := Sites.stand_in(way["room"])
			var b := Sites.stand_in(other["room"])
			var flat := Vector2(a.x - b.x, a.z - b.z).length()
			least = minf(least, reach[other["room"]][0] - flat)
			if reach[other["room"]][0] < flat - 0.1:
				short.append("%s to %s" % [way["id"], other["id"]])
		var off := Sites.stand_in(way["room"]) - (way["street"].origin as Vector3)
		if way["kind"] == &"lid" and Vector2(off.x, off.z).length() > 11.0:
			short.append("%s is not over its room" % way["id"])
	ok("no way through is shorter than the same way in the street", short.is_empty(), short)
	var apart: Array[String] = []
	for id in Sites.areas():
		var row: Dictionary = Sites.areas()[id]
		for way: int in row["ways"]:
			var street: Vector3 = Sites.ways()[way]["street"].origin
			if absf(street.y - row["origin"].y) > 25.0:
				apart.append(Sites.ways()[way]["id"])
	ok("all of it lies right under its own place", apart.is_empty(), apart)
	# Earth over every part, and nothing of the bunkers or the pods in the way.
	var bad: Array[String] = []
	for id in Plan.ROOMS:
		var half: float = Plan.ROOMS[id]["half"]
		var made: Dictionary = Plan.CHAMBERS[Sites.made_of(id)]
		for i in range(-1, 2):
			for j in range(-1, 2):
				var at := Sites.stand_in(id, Vector2(i, j) * half)
				if Places.height_at(at.x, at.z) - at.y < float(made["tall"]) + float(made["dome"]) + 0.15:
					_say(bad, "%s is too near the surface" % id)
				for up: float in [0.5, 3.0]:
					_meets(at + Vector3.UP * up, id, bad)
	for run in Sites.runs():
		var origin: Vector3 = Sites.areas()[run["area"]]["origin"]
		var z := 0.0
		while z < minf(run["long"], run["roof"]):
			for x: float in [-1.0, 0.0, 1.0]:
				var at: Vector3 = origin + run["frame"] * Vector3(x * run["half"], 0, z)
				if Places.height_at(at.x, at.z) - at.y < (float(run["crown"]) if x == 0.0 else float(run["spring"])) + 0.3:
					_say(bad, "%s to %s is too near the surface" % [run["from"], run["to"]])
				_meets(at + Vector3.UP, "%s to %s" % [run["from"], run["to"]], bad)
			z += 3.0
	ok("earth over all of it, clear of every bunker and pod station", bad.is_empty(), bad)
	await ticks(3)
	var lost: Array[String] = []
	for id in Sites.areas():
		var rooms: Array[StringName] = Sites.areas()[id]["rooms"]
		var reach := Sites.reach_from(rooms[0])
		for room in rooms:
			if not reach.has(room):
				continue
			var from: Vector3 = p.zone.to_global(Sites.stand_in(rooms[0]))
			var to: Vector3 = p.zone.to_global(Sites.stand_in(room))
			var path := NavigationServer3D.map_get_path(d.infected.nav_map(), from, to, true)
			if room != rooms[0] and (path.is_empty() or path[-1].distance_to(to) > 1.0):
				lost.append(room)
	ok("the infected find their way from room to room", lost.is_empty(), lost)
	# Suburb, city and harbour are one; nothing else is joined to anything.
	ok("the suburb, the city and the harbor are joined on foot", Sites.reach_from(&"kc_mid").has(&"kh_north") and Sites.reach_from(&"kc_mid").has(&"kp_sea"), "%d m to Maple Heights, %d m to the beach" % [Sites.reach_from(&"kc_mid")[&"kh_north"][0], Sites.reach_from(&"kc_mid")[&"kp_sea"][0]])
	ok("and Main Town is not", not Sites.reach_from(&"kc_mid").has(&"mt_north"))
	stand(Sites.stand_in(&"mt_north"))
	await ticks(3)
	var open: Array[String] = []
	for run in Sites.runs():
		var frame: Transform3D = Transform3D(run["frame"].basis, Sites.areas()[run["area"]]["origin"] + run["frame"].origin)
		for part: float in [0.02, 0.15, 0.5, 0.85, 0.98]:
			var z: float = minf(run["long"], run["roof"]) * part
			var middle := frame * Vector3(0, 1.2, z)
			for shot: Array in [[Vector3.DOWN * 3.0, "floor", 1.2 + Sites.DEEP], [Vector3.UP * 4.0, "roof", float(run["crown"]) - 1.2], [frame.basis.x * 5.0, "wall", run["half"]], [frame.basis.x * -5.0, "wall", run["half"]]]:
				var hit := ray(middle, middle + shot[0])
				var far: float = INF if hit.is_empty() else p.zone.to_local(hit["position"]).distance_to(middle)
				# A niche is deeper than its wall, and a lamp or a locker stands out from it.
				if far > shot[2] + Sites.NICHE.z + 0.1 or far < shot[2] - 0.4:
					open.append("%s to %s: %s %.2f" % [run["from"], run["to"], shot[1], far])
	ok("every tunnel has a floor, two walls and a roof", open.is_empty(), open)
	open.clear()
	for id in Plan.ROOMS:
		var middle := Sites.stand_in(id) + Vector3.UP * 1.5
		for way: Vector3 in [Vector3.DOWN * 3.0, Vector3.UP * 6.0]:
			if ray(middle, middle + way).is_empty():
				open.append(id)
		for way in Sites.WAYS:
			var out := Vector3(way.x, 0, way.y)
			var hit := ray(middle, middle + out * (float(Plan.ROOMS[id]["half"]) + 2.5))
			if hit.is_empty() != not Sites.run_at(id, way).is_empty():
				open.append("%s %s" % [id, way])
	ok("every room is closed but for its tunnels", open.is_empty(), open)
	for id in d.view.areas:
		d.view.areas[id].draw(true)
	var signs: Array = d.view.areas[&"kelp_bay_city"].signs
	var said: Array = signs.map(func(row: Dictionary) -> String: return row["label"].text)
	for word: String in ["MAPLE HEIGHTS", "HARBOR", "HOSPITAL", "BANK"]:
		ok("a sign points to %s" % word, said.any(func(text: String) -> bool: return word in text))
	var hidden: Array = []
	for area in d.view.areas.values():
		for row: Dictionary in area.signs:
			var label: Label3D = row["label"]
			for side: float in [-0.5, 0.0, 0.5]:
				var at: Vector3 = label.global_transform * Vector3(side, -0.6, 0.0)
				if not ray(p.zone.to_local(at + label.global_basis.z * 1.2), p.zone.to_local(at + label.global_basis.z * 0.06)).is_empty():
					hidden.append("%s: %s" % [row["room"], label.text.replace("\n", " ")])
					break
	ok("nothing solid hides a sign", hidden.is_empty(), hidden)


func _say(bad: Array[String], what: String) -> void:
	bad.append(what)
	print("     ", what)


func _meets(at: Vector3, what: String, bad: Array[String]) -> void:
	if Bunkers.inside(at) >= 0 or Transit.inside(at) >= 0 or Vaults.inside(at):
		_say(bad, "%s meets something else at %s" % [what, at])


# Down and up again

func _check_climb() -> void:
	empty()
	var bad: Array[String] = []
	var inn: Node = p.get_node("PoiInteriors")
	var count := 0
	for i in Sites.ways().size():
		var way := Sites.ways()[i]
		if way["kind"] != &"lid" or not _mine(i):
			continue
		var title: String = way["name"]
		var lid: Node3D = inn.drains.lid_of(i)
		var ladder: Node3D = d.ladder_of(i)
		var street: Vector3 = way["street"].origin
		stand(street + way["street"].basis * Vector3(0, 0.12, 1.5))
		await ticks(3)
		face(street - here())
		await turn_to(lid)
		if not await settled(func() -> bool: return inn._offered == lid, 1.5):
			_say(bad, "%s offers '%s' at %s" % [title, inn.offered(), here() - street])
			continue
		_leap = 0.0
		await press()
		if not ladder.holds(p.player):
			_say(bad, "%s: its ladder does not take hold" % title)
			continue
		Input.action_press("move_back")
		var opened := await track(func() -> bool: return lid.get_meta(&"open", false), 1.0)
		var down := await track(func() -> bool: return p.player.traversal == null, 12.0)
		Input.action_release("move_back")
		await track(func() -> bool: return p.player.is_on_floor(), 1.5)
		var floor_at := Sites.stand_in(way["room"]).y - 0.03
		var foot := here()
		if not opened or not down or absf(foot.y - floor_at) > 0.12 or Drains._flat(foot, street) > 1.2 or Sites.where(foot).get("room", &"") != way["room"]:
			_say(bad, "%s: down at %s of %s, open %s" % [title, foot - street, floor_at - street.y, opened])
			p.player.traversal = null
			continue
		await turn_to(ladder.global_transform * Vector3(0, 1.4, 0))
		await track(func() -> bool: return not lid.get_meta(&"open", false) and d.offered() != "", 1.5)
		if d.offered() != "[%s] Climb to %s" % [p._key_name(), title] or lid.get_meta(&"open", false):
			_say(bad, "%s: below, it offers '%s', its lid open %s" % [title, d.offered(), lid.get_meta(&"open", false)])
		await press()
		Input.action_press("move_forward")
		var up := await track(func() -> bool: return ladder.phase == ladder.Phase.IDLE, 12.0)
		Input.action_release("move_forward")
		await track(func() -> bool: return p.player.is_on_floor(), 1.5)
		await ticks(15)
		var out := here() - street
		if not up or Vector2(out.x, out.z).length() > 2.4 or absf(out.y) > 0.4 or not p.player.is_on_floor():
			_say(bad, "%s: came out at %s" % [title, out])
			p.player.traversal = null
			continue
		if _leap > STRIDE:
			_say(bad, "%s: moved %.2f m in one step" % [title, _leap])
		await ticks(30)
		if lid.get_meta(&"open", false) or ray(street + Vector3.UP, street + Vector3.DOWN).is_empty():
			_say(bad, "%s: its lid stays open" % title)
		count += 1
	ok("every lid: opened, climbed down rung by rung, up again and out beside it", bad.is_empty(), [count, bad])
	var clank: AudioStreamWAV = Drains.Sounds.cue("grate")
	ok("a lid has a clank", clank != null and clank.get_length() > 0.2)


# In and out on foot

func _check_mouths() -> void:
	empty()
	var bad: Array[String] = []
	var count := 0
	for i in Sites.ways().size():
		var way := Sites.ways()[i]
		if way["kind"] != &"mouth" or not _mine(i):
			continue
		var street: Transform3D = way["street"]
		var climb: Dictionary = way["runs"][1]
		stand(street * Vector3(0, 0, 2.5) + Vector3.UP * 0.3, -street.basis.z)
		await ticks(12)
		_leap = 0.0
		var start := here()
		var room := Sites.stand_in(way["room"], -(way["wall"] as Vector2) * 0.8)
		if not await walk(room, 0.8, 25.0):
			_say(bad, "%s: stuck at %s from its end on the way in" % [way["name"], street.affine_inverse() * here()])
			continue
		if absf(here().y - room.y) > 0.12 or not p.player.is_on_floor():
			_say(bad, "%s: stands %.2f over the floor" % [way["name"], here().y - room.y])
		if p.zone.atmosphere.shade < 0.9:
			_say(bad, "%s: daylight in its room" % way["name"])
		if not await walk(start, 0.8, 25.0):
			_say(bad, "%s: stuck at %s from its end on the way out" % [way["name"], street.affine_inverse() * here()])
			continue
		await ticks(20)
		if Sites.inside(here()) or p.zone.atmosphere.shade > 0.1:
			_say(bad, "%s: not in the open, shade %.2f" % [way["name"], p.zone.atmosphere.shade])
		if _leap > STRIDE:
			_say(bad, "%s: moved %.2f m in one step" % [way["name"], _leap])
		if climb["roof"] >= climb["long"] - 1.0:
			_say(bad, "%s: no opening" % way["name"])
		count += 1
	ok("every mouth: walked in from the open, down to its room and back out", bad.is_empty(), [count, bad])


# On foot

func _check_walk() -> void:
	empty()
	_leap = 0.0
	stand(Sites.stand_in(&"mt_north", Vector2(1.9, 0)))
	var began := here()
	var there := true
	for room: StringName in [&"mt_south", &"mt_low"]:
		there = there and await walk(Sites.stand_in(room, Vector2(1.9, 1.9)))
	there = there and await walk(Sites.stand_in(&"mt_out", Vector2(0, 1.9)))
	ok("a player walks under Main Town from the crossing to the culvert", there, [began, here()])
	# Down the sloping main from the city towards the harbour.
	stand(Sites.stand_in(&"kc_s", Vector2(1.9, 1.9)))
	var clock := Time.get_ticks_msec()
	var high := here().y
	there = await walk(Sites.stand_in(&"km_s1", Vector2(1.9, 0)), 0.8, 60.0)
	ok("and down the sloping storm main towards the harbor", there and high - here().y > 2.5 and p.player.is_on_floor(), [high, here().y, (Time.get_ticks_msec() - clock) / 1000.0])
	ok("nobody is ever moved but by their own feet", _leap < STRIDE, "%.2f m in one step at most" % _leap)
	# Across the water and out again.
	var run := Sites.run_between(&"mt_south", &"mt_east")
	var frame := Transform3D(run["frame"].basis, run["frame"].origin + Sites.areas()[&"main_street"]["origin"])
	stand(frame * Vector3(-2.0, 0, 40), frame.basis.x)
	Input.action_press("move_forward")
	var lowest := 0.0
	for k in 120:
		await get_tree().physics_frame
		lowest = minf(lowest, (frame.affine_inverse() * here()).y)
		if (frame.affine_inverse() * here()).x > 1.8:
			break
	Input.action_release("move_forward")
	var over := frame.affine_inverse() * here()
	ok("wades through the trough and up the other side", lowest < -0.2 and lowest > -Sites.DEEP - 0.06 and over.x > 1.7 and absf(over.y) < 0.08, [lowest, over])
	await ticks(30)
	ok("daylight does not reach down here", p.zone.atmosphere.shade > 0.95, p.zone.atmosphere.shade)
	var before := here()
	p._move_origin(Vector3(here().x + 1400.0, here().y, here().z))
	await ticks(3)
	ok("the tunnel stays under the player when the world is moved", before.distance_to(here()) < 0.2 and not ray(here() + Vector3.UP, here() + Vector3.DOWN).is_empty(), [before, here()])
	p._move_origin(here())
	await ticks(3)


# Lamps

func _check_lamps() -> void:
	empty()
	var lamps_at := Sites.stand_in(&"mt_north", Vector2(1.9, 16))
	stand(lamps_at)
	d.view.areas[&"main_street"].draw(true)
	await ticks(5)
	var area: Node3D = d.view.areas[&"main_street"]
	var least := INF
	var lit := 0
	for k in 90:
		await get_tree().process_frame
		for lamp in area.lamps:
			least = minf(least, lamp.glow())
	for lamp in area.lamps:
		lit += int(lamp.light_energy() > 0.5)
	ok("the bulkhead lamps glow through AgX, flicker and all", area.lamps.size() > 20 and least > 1.2, "%d lamps, %.2f at least" % [area.lamps.size(), least])
	ok("those near the player give light, and few enough to draw", lit >= 3 and lit <= 24, lit)
	var lamp: Lamp = area.lamp_near(lamps_at - area.position)
	# Shot from across the tunnel with a real gun.
	var side: Vector3 = lamp.transform.basis.z
	stand(area.position + lamp.position * Vector3(1, 0, 1) + side * 3.6, -side)
	p.player.equip_weapon("m4")
	await ticks(30)
	for k in 8:
		if lamp.broken:
			break
		var eye: Vector3 = p.get_viewport().get_camera_3d().global_position
		var way := (lamp.aim_center() - eye).normalized()
		# The camera over the shoulder looks a little across the way the player faces.
		p.player.camera_rig.yaw = atan2(-way.x, -way.z) - p.player.camera_rig._shoulder_yaw()
		p.player.camera_rig.pitch = asin(way.y)
		await ticks(4)
		Input.action_press("attack")
		await ticks(3)
		Input.action_release("attack")
		await ticks(6)
	ok("a shot breaks one", lamp.broken, lamp.name)
	ok("and it goes dark for good", lamp.glow() == 0.0 and lamp.light_energy() == 0.0)
	await ticks(30)
	ok("it stays dark", lamp.glow() == 0.0 and lamp.light_energy() == 0.0 and not lamp.is_in_group("breakable"))
	var next: Lamp = area.lamp_near(lamps_at - area.position)
	next.strike(next.aim_center(), Vector3.FORWARD, 1.0, &"blast")
	ok("a blast breaks one too", next.broken)


# Searching

func _check_caches() -> void:
	empty()
	ok("smugglers left crates and lockers", d.view.caches.size() >= 8 and d.view.caches.any(func(one: Node) -> bool: return one.kind == &"locker") and d.view.caches.any(func(one: Node) -> bool: return one.kind == &"crate"), d.view.caches.size())
	for kind: StringName in [&"crate", &"locker"]:
		var cache: Node3D = d.view.caches.filter(func(one: Node) -> bool: return one.kind == kind and not one.looted)[0]
		stand((cache.get_parent() as Node3D).position + cache.transform * Vector3(0, 0, 1.2), -cache.transform.basis.z)
		await ticks(6)
		await turn_to(cache)
		ok("the %s offers a search" % kind, "Search Smuggler" in d.offered(), d.offered())
		var cash: int = p.trading.hardware
		var scrap: int = p.trading.scrap
		var loose: int = p.loot.loose.size()
		await press()
		ok("the %s throws out cash and scrap" % kind, Ground.amount(p, "swap") >= d.last_haul["swap"] * 0.5 and Ground.amount(p, "scrap") >= d.last_haul["scrap"] and p.trading.hardware == cash and p.trading.scrap == scrap, d.last_haul)
		var dropped: Array = p.loot.loose.slice(loose).map(func(one: Pickup) -> int: return one.kind)
		ok("and ammunition and a medkit", Pickup.Kind.AMMO in dropped and Pickup.Kind.MEDKIT in dropped, dropped)
		await ticks(50)
		ok("the %s stays open" % kind, cache.looted and cache.swung() > 1.0, cache.swung())
		cash = p.trading.hardware
		await press()
		ok("and has nothing more", "Search" not in d.offered() and p.trading.hardware == cash and not cache.search(), [d.offered(), p.trading.hardware - cash])


# Zombies

func _check_zombies() -> void:
	empty()
	d.infected.rest.clear()
	stand(Sites.stand_in(&"kc_n", Vector2(2.0, 0)))
	await until(func() -> bool: return d.infected.held.size() >= 3, 5.0)
	var held := d.infected.held.values()
	ok("a few stand idle in the dark tunnels", held.size() >= 3 and held.size() <= 12, held.size())
	await ticks(20)
	var wrong: Array[String] = []
	for zombie: CharacterBody3D in held:
		var spot: Vector3 = p.zone.to_local(zombie.global_position)
		var tunnel: Dictionary = Sites.where(spot)
		if not zombie.posted or zombie.variant != Variants.LURKER:
			wrong.append("moving")
		if not tunnel.has("run") or absf(tunnel["at"].y) > 0.35 or not tunnel["run"]["dark"]:
			wrong.append("at %s" % spot)
		if zombie.kind != Zombie.Kind.WALKER or not zombie.scale.is_equal_approx(Vector3.ONE) or Zombie.BUILD[zombie.kind].y > 1.1:
			wrong.append("size")
	ok("idle, on the floor of a dark tunnel, of human size", wrong.is_empty(), wrong)
	# A shot stirs one, and it finds its way to the player round a corner.
	var post: int = d.infected.held.keys()[0]
	var one: CharacterBody3D = d.infected.held[post]
	var run := Sites.run_between(Plan.POSTS[post][0], Plan.POSTS[post][1])
	var from: Vector3 = p.zone.to_local(one.global_position)
	p.player.equip_weapon("m4")
	stand(from + Vector3(run["way"].x, 0, run["way"].y) * 7.0)
	p.player.health = 100000.0
	p._on_own_shot(Vector3.ZERO, [])
	ok("gunfire stirs them", await until(func() -> bool: return not one.posted, 2.5))
	var hp: float = p.player.health
	ok("and they come and bite", await until(func() -> bool: return p.player.health < hp, 9.0), p.player.health)
	for k in 4:
		if is_instance_valid(one) and not one.dead:
			p._land_hit(Net.local_id, one.arena_id, 40.0, Zombie.Zone.HEAD)
	await ticks(20)
	ok("a dead one is not replaced at once", d.infected.rest.has(post), d.infected.rest)
	empty()


# Maps

func _check_maps() -> void:
	d.found.clear()
	put(Places.stand([&"main_street", 60.0, 0.0]) + Vector3.UP * 0.1)
	await ticks(40)
	ok("nothing is marked before it is found", d.map_rows().is_empty(), d.map_rows())
	put(Sites.ways()[0]["street"].origin + Vector3(4, 0.1, 0))
	await until(func() -> bool: return not d.found.is_empty(), 1.5)
	var map: Control = p._full_map._world
	ok("walking up to a lid marks it", d.found == (["main_street_0"] as Array[String]), d.found)
	var street: Vector3 = Sites.ways()[0]["street"].origin
	ok("on the world map, where it is", map.drain_rows().size() == 1 and (map.drain_rows()[0]["at"] as Vector2).is_equal_approx(Vector2(street.x, street.z)), map.drain_rows())
	d.discover(4)
	d.discover(4)
	ok("each one once", d.found.size() == 2 and map.drain_rows().size() == 2, d.found)
	map.toggle_drains()
	ok("the pins can be put away", map.drain_rows().is_empty() and not d.pins_shown)
	map.toggle_drains()
	ok("and brought back", map.drain_rows().size() == 2)
	var kept := Save.read()
	ok("what was found is kept", kept.get("found") == ["main_street_0", Sites.ways()[4]["id"]] and kept.get("pins") == true, kept)
	var globe: Control = p._full_map._globe
	globe._tend_pins()
	ok("the globe has them too", globe._drains.size() == 2, globe._drains.size())


# The dedicated server

class FakeServer:
	extends Node3D
	var _zombies := {}
	var _packs: Array[Dictionary] = []
	var _next_zombie := 1
	func _bodies() -> Array[Node3D]:
		return []


func _check_server() -> void:
	var host := FakeServer.new()
	add_child(host)
	var side: Drains = Drains.serve(host, p.zone)
	host.add_child(side)
	var area: Node3D = side.view.areas[&"main_street"]
	ok("a server has the walls and nothing to look at", area.inner == null and area.lamps.is_empty() and area.ladders.is_empty() and area.get_child_count() == 1 and side.hud == null)
	var lids: int = Sites.areas()[&"main_street"]["ways"].filter(func(i: int) -> bool: return Sites.ways()[i]["kind"] == &"lid").size()
	var mine: Node = p.get_node("StormDrains").view.areas[&"main_street"].get_child(0)
	ok("and the lids, so nothing falls down a shaft there", area.get_child(0).get_child_count() == mine.get_child_count() + lids, [area.get_child(0).get_child_count(), mine.get_child_count(), lids])
	ok("nobody can ask it to be moved", not side.has_method("handle"))
	host.queue_free()
	await ticks(2)


# The pod network runs under some of the same places.
func _check_pod_tunnels() -> void:
	const BORE := Transit.TUBE + 0.4
	var through := []
	for i in Transit.count():
		for out: bool in [true, false]:
			var metres := 0.0
			while metres < Route.length_of(i):
				var tube := Route.at(i, out, metres) * Transform3D(Basis.IDENTITY, Vector3.UP * Transit.TUBE_RISE)
				for off: Vector3 in [Vector3.ZERO, Vector3.UP * (BORE - 2.0), Vector3.RIGHT * BORE, Vector3.LEFT * BORE]:
					if Sites.inside(tube * off):
						through.append([Transit.name_of(i), metres])
						break
				metres += 2.0
	ok("no pod tunnel goes through a drain", through.is_empty(), through.slice(0, 6))
