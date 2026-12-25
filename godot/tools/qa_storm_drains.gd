extends "res://tools/qa_open_world.gd"
## The storm drains under the island, played alone with real input where a player gives it:
## every grate and culvert leads down and every ladder up again, the tunnels join them all and
## can be walked, lamps glow until they are shot, smugglers' crates pay once, sleepers of human
## size lie in the dark, and the maps show the entrances that have been found.
## godot --headless --path godot res://tools/qa_storm_drains.tscn -- --no-signin
## Add --part=shape, climb, walk, lamps, caches, zombies, maps or server to run one part.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/storm_drains.gd")
const Save := preload("res://scripts/world_gen/storm_drains/drain_save.gd")
const Lamp := preload("res://scripts/world_gen/storm_drains/drain_lamp.gd")
const Bunkers := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Zombie := preload("res://scripts/zombie.gd")
const FASTER := 3
const PARTS: Array[String] = ["shape", "climb", "walk", "lamps", "caches", "zombies", "maps", "server"]

var d: Drains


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


## Where the player is in the network's space.
func at() -> Vector3:
	return Sites.into(here())


## Stand at a place of the network's space.
func stand(spot: Vector3, look := Vector3.FORWARD) -> void:
	put(Sites.HUB + spot + Vector3.UP * 0.03)
	p.player.health = p.player.max_health
	face(look)


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame


func ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(p.zone.to_global(Sites.HUB + from), p.zone.to_global(Sites.HUB + to), 1, [p.player.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(query)


func empty() -> void:
	for id: int in p._zombies.keys():
		p._retire(p._zombies[id])
	p._zombies.clear()
	d.infected.forget()
	for k in Sites.BEDS.size():
		d.infected.rest[k] = 9999.0


# Shape

func _check_shape() -> void:
	empty()
	var openings: int = Sites.Openings.GRATES.size() + Sites.Openings.CULVERTS.size()
	ok("every grate and culvert in the streets is an entrance", Sites.entrances().size() == openings and p.get_node("PoiInteriors").drains.all().size() == openings, openings)
	# Under the ground everywhere, with room to spare, and nowhere near a bunker.
	var over := INF
	for x in range(int(Sites.BOUNDS.position.x), int(Sites.BOUNDS.end.x) + 1, 12):
		for z in range(int(Sites.BOUNDS.position.y), int(Sites.BOUNDS.end.y) + 1, 12):
			over = minf(over, Places.height_at(Sites.HUB.x + x, Sites.HUB.z + z) - Sites.HUB.y - Sites.SHAFT_TOP)
	ok("the tunnels lie well below the land", over > 10.0, "%.1f m of ground over them at least" % over)
	var gap := INF
	for i in Bunkers.SITES.size():
		var vault := Bunkers.frame_of(i) * Bunkers.MIDDLE
		gap = minf(gap, Vector2(vault.x - Sites.HUB.x, vault.z - Sites.HUB.z).length())
	ok("and well clear of the bunkers", gap > 300.0, "%.0f m" % gap)
	# Every landing reaches every other one, and passes a junction on the way.
	var joined := true
	var through := true
	var pads: Array[StringName] = []
	for id in Sites.ROOMS:
		if Sites.is_landing(id):
			pads.append(id)
	for a in pads:
		for b in pads:
			if a != b:
				var way := Sites.route(a, b)
				joined = joined and way.size() >= 3
				through = through and way.slice(1, -1).all(func(id: StringName) -> bool: return not Sites.is_landing(id))
	ok("all eight landmarks are joined, through junction chambers", pads.size() == 8 and joined and through, pads)
	await ticks(3)
	# The same ways as the zombies' navigation finds them.
	var lost: Array[String] = []
	for i in Sites.entrances().size():
		var from: Vector3 = p.zone.to_global(Sites.landing_of(0).origin)
		var to: Vector3 = p.zone.to_global(Sites.landing_of(i).origin)
		var path := NavigationServer3D.map_get_path(d.infected.nav_map(), from, to, true)
		if i > 0 and (path.is_empty() or path[-1].distance_to(to) > 1.0):
			lost.append(Sites.title_of(i))
	ok("there is a walkable path from Main Town to every ladder", lost.is_empty(), lost)
	stand(Vector3.ZERO)
	await ticks(3)
	var open: Array[String] = []
	for run in Sites.runs():
		var frame := Sites.frame_of(run)
		for part: float in [0.15, 0.5, 0.85]:
			var z: float = run["long"] * part
			var middle := frame * Vector3(0, 1.2, z)
			for shot: Array in [[Vector3.DOWN * 3.0, "floor", 1.2 + Sites.DEEP], [Vector3.UP * 4.0, "vault", Sites.CROWN - 1.2], [frame.basis.x * 5.0, "wall", Sites.HALF], [frame.basis.x * -5.0, "wall", Sites.HALF]]:
				var hit := ray(middle, middle + shot[0])
				var far: float = INF if hit.is_empty() else Sites.into(p.zone.to_local(hit["position"])).distance_to(middle)
				# A niche is deeper than its wall, and a lamp or a locker stands out from it.
				if far > shot[2] + Sites.NICHE.z + 0.1 or far < shot[2] - 0.35:
					open.append("%s to %s: %s %.2f" % [run["from"], run["to"], shot[1], far])
	ok("every tunnel has a floor, two walls and a vault", open.is_empty(), open)
	open.clear()
	for id in Sites.ROOMS:
		var middle := Vector3(Sites.ROOMS[id]["at"].x, 1.5, Sites.ROOMS[id]["at"].y)
		for way: Vector3 in [Vector3.DOWN * 3.0, Vector3.UP * 6.0]:
			if ray(middle, middle + way).is_empty():
				open.append(id)
		for way in Sites.WAYS:
			var out := Vector3(way.x, 0, way.y)
			var hit := ray(middle, middle + out * (float(Sites.ROOMS[id]["half"]) + 2.5))
			if hit.is_empty() != (Sites.neighbour(id, way) != &""):
				open.append("%s %s" % [id, way])
	ok("every chamber is closed but for its tunnels", open.is_empty(), open)
	var said: Array = d.view.signs.map(func(row: Dictionary) -> String: return row["label"].text)
	for word: String in ["MAIN TOWN", "PORT", "AIRFIELD", "TIMBER"]:
		ok("a sign points to %s" % word, said.any(func(text: String) -> bool: return word in text))
	var central: Array = d.view.signs.filter(func(row: Dictionary) -> bool: return row["room"] == &"central")
	var shown := {}
	for row: Dictionary in central:
		for pad: StringName in row["pads"]:
			shown[pad] = shown.get(pad, 0) + 1
	ok("at the central junction each landmark is signed one way", central.size() == 4 and shown.size() == 8 and shown.values().max() == 1, shown)


# Down and up again

func _check_climb() -> void:
	empty()
	var bad: Array[String] = []
	for i in Sites.entrances().size():
		var title := Sites.title_of(i)
		var body: Node3D = p.get_node("PoiInteriors").drains.all()[i]
		put(Sites.exits_of(i)[0])
		face(body.global_position - p.player.global_position)
		# Its own prompt: the one of the grate before stays up until the next frame.
		await settled(func() -> bool: return p.get_node("PoiInteriors")._offered == body, 1.5)
		var said: String = p.get_node("PoiInteriors").offered()
		if p.get_node("PoiInteriors")._offered != body or "Enter Storm Drain" not in said:
			bad.append("%s offers '%s' at %s, not %s" % [title, said, here(), body.position])
			continue
		await press()
		if not await settled(func() -> bool: return Sites.inside(here()) and not d.busy, 6.0):
			bad.append("%s did not lead down" % title)
			d.busy = false
			continue
		await ticks(20)
		await settled(func() -> bool: return d.offered() != "" and p.player.is_on_floor(), 1.0)
		var spot := at()
		if absf(spot.y) > 0.08 or not p.player.is_on_floor() or Sites.where(here()).get("room", &"") != Sites.entrances()[i]["pad"]:
			bad.append("%s: landed at %s" % [title, spot])
		if d.offered() != "[%s] Climb to %s" % [p._key_name(), title]:
			bad.append("%s: its ladder offers '%s'" % [title, d.offered()])
		await press()
		if not await settled(func() -> bool: return not Sites.inside(here()) and not d.busy, 6.0):
			bad.append("%s did not lead up" % title)
			d.busy = false
			continue
		await ticks(25)
		await settled(func() -> bool: return p.player.is_on_floor(), 1.0)
		var street := here()
		var ground: float = Places.height_at(street.x, street.z)
		if Drains._flat(street, Sites.street_of(i).origin) > 2.6 or absf(street.y - ground) > 0.35 or not p.player.is_on_floor():
			bad.append("%s: came out at %s over ground %.2f" % [title, street, ground])
	ok("all entrances: down onto the landing, the ladder's own prompt, and back up beside the grate", bad.is_empty(), bad)
	ok("nothing is left dark on the screen", await until(func() -> bool: return d.hud.covered() == 0.0, 1.0), d.hud.covered())
	var clank: AudioStreamWAV = Drains.Sounds.cue("grate")
	ok("the grate has a clank", clank != null and clank.data.size() > 8000)
	# In at one landmark, out at another.
	put(Sites.exits_of(0)[0])
	await ticks(3)
	await d.use(0, true)
	var other := -1
	for i in Sites.entrances().size():
		if Sites.entrances()[i]["pad"] == &"airfield":
			other = i
			break
	stand(Sites.into(Sites.landing_of(other).origin))
	await settled(func() -> bool: return d.offered() != "", 1.0)
	await press()
	await settled(func() -> bool: return not d.busy and not Sites.inside(here()), 6.0)
	ok("someone who goes in at Main Town can come out at the airfield", Places.place_at(here().x, here().z) == &"airfield", here())


# On foot

func _check_walk() -> void:
	empty()
	stand(Sites.into(Sites.landing_of(0).origin))
	# From Main Town through the central and south junctions to the port, along the walkways.
	var route := Sites.route(&"main_street", &"kelp_bay_port")
	ok("Main Town to the port goes by the central and south junctions", route == ([&"main_street", &"central", &"south", &"kelp_bay_port"] as Array[StringName]), route)
	var stops: Array[Vector3] = [Vector3(-50, 0, 1.9), Vector3(-1.9, 0, 1.9), Vector3(-1.9, 0, 62.1), Vector3(-52, 0, 62.1)]
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var off := 0.0
	var arrived := 0
	for stop in stops:
		var reached := false
		for k in 1500:
			var way := stop - at()
			way.y = 0.0
			if way.length() < 0.8:
				reached = true
				break
			face(way)
			await get_tree().physics_frame
			off = maxf(off, absf(at().y))
		arrived += int(reached)
		if not reached:
			break
	Input.action_release("sprint")
	ok("a player walks there", arrived == stops.size(), [arrived, at()])
	ok("on level walkways, without floating or catching", off < 0.12, "%.2f m off at most" % off)
	# Across the water and out again.
	stand(Vector3(-2.0, 0, 30), Vector3.RIGHT)
	var lowest := 0.0
	for k in 120:
		await get_tree().physics_frame
		lowest = minf(lowest, at().y)
		if at().x > 1.9:
			break
	Input.action_release("move_forward")
	ok("wades through the trough and up the other side", lowest < -0.2 and lowest > -Sites.DEEP - 0.06 and at().x > 1.8 and absf(at().y) < 0.08, [lowest, at()])
	await ticks(30)
	ok("daylight does not reach down here", p.zone.atmosphere.shade > 0.95, p.zone.atmosphere.shade)
	var before := at()
	p._move_origin(Vector3(here().x + 1400.0, here().y, here().z))
	await ticks(3)
	ok("the tunnel stays under the player when the world is moved", before.distance_to(at()) < 0.2 and not ray(at() + Vector3.UP, at() + Vector3.DOWN).is_empty(), [before, at()])
	p._move_origin(here())
	await ticks(3)


# Lamps

func _check_lamps() -> void:
	empty()
	stand(Vector3(-20, 0, 1.9))
	await ticks(5)
	var least := INF
	var lit := 0
	for k in 90:
		await get_tree().process_frame
		for lamp in d.view.lamps:
			least = minf(least, lamp.glow())
	for lamp in d.view.lamps:
		lit += int(lamp.light_energy() > 0.5)
	ok("the bulkhead lamps glow through AgX, flicker and all", d.view.lamps.size() > 30 and least > 1.2, "%d lamps, %.2f at least" % [d.view.lamps.size(), least])
	ok("those near the player give light, and few enough to draw", lit >= 3 and lit <= 24, lit)
	var lamp: Lamp = d.view.lamp_near(Vector3(-20, 1.9, 0))
	# Shot from across the tunnel with a real gun.
	var side: Vector3 = lamp.transform.basis.z
	stand(lamp.position * Vector3(1, 0, 1) + side * 3.6, -side)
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
	var next: Lamp = d.view.lamp_near(Vector3(20, 1.9, 0))
	next.strike(next.aim_center(), Vector3.FORWARD, 1.0, &"blast")
	ok("a blast breaks one too", next.broken)


# Searching

func _check_caches() -> void:
	empty()
	ok("smugglers left crates and lockers", d.view.caches.size() >= 8 and d.view.caches.any(func(one: Node) -> bool: return one.kind == &"locker") and d.view.caches.any(func(one: Node) -> bool: return one.kind == &"crate"), d.view.caches.size())
	for kind: StringName in [&"crate", &"locker"]:
		var cache: Node3D = d.view.caches.filter(func(one: Node) -> bool: return one.kind == kind and not one.looted)[0]
		stand(cache.transform * Vector3(0, 0, 1.2), -cache.transform.basis.z)
		await ticks(6)
		ok("the %s offers a search" % kind, "Search Smuggler" in d.offered(), d.offered())
		var cash: int = p.trading.cash
		var scrap: int = p.trading.scrap
		var loose: int = p.loot.loose.size()
		await press()
		ok("the %s pays cash and scrap" % kind, p.trading.cash > cash and p.trading.scrap > scrap, d.last_haul)
		var dropped: Array = p.loot.loose.slice(loose).map(func(one: Pickup) -> int: return one.kind)
		ok("and ammunition and a medkit", Pickup.Kind.AMMO in dropped and Pickup.Kind.MEDKIT in dropped, dropped)
		await ticks(50)
		ok("the %s stays open" % kind, cache.looted and cache.swung() > 1.0, cache.swung())
		cash = p.trading.cash
		await press()
		ok("and has nothing more", "Search" not in d.offered() and p.trading.cash == cash and not cache.search())


# Zombies

func _check_zombies() -> void:
	empty()
	d.infected.rest.clear()
	stand(Vector3(64, 0, 1.0))
	await until(func() -> bool: return d.infected.held.size() >= 4, 5.0)
	var held := d.infected.held.values()
	ok("a handful lie in the dark tunnels", held.size() >= 3 and held.size() <= Sites.BEDS.size(), held.size())
	await ticks(20)
	var wrong: Array[String] = []
	for zombie: CharacterBody3D in held:
		var spot: Vector3 = p.zone.to_local(zombie.global_position)
		var tunnel: Dictionary = Sites.where(spot)
		if not zombie.asleep or zombie.variant != Variants.LURKER:
			wrong.append("awake")
		if absf(Sites.into(spot).y) > 0.35 or not tunnel.has("run") or not tunnel["run"]["dark"]:
			wrong.append("at %s" % Sites.into(spot))
		if zombie.kind != Zombie.Kind.WALKER or not zombie.scale.is_equal_approx(Vector3.ONE) or Zombie.BUILD[zombie.kind].y > 1.1:
			wrong.append("size")
	ok("asleep, on the floor of a dark tunnel, of human size", wrong.is_empty(), wrong)
	# A shot wakes one, and it finds its way to the player round a corner.
	var bed: int = d.infected.held.keys()[0]
	var one: CharacterBody3D = d.infected.held[bed]
	var from := Sites.into(p.zone.to_local(one.global_position))
	p.player.equip_weapon("m4")
	p._on_own_shot(Vector3.ZERO, [])
	stand(from + Vector3(7.0, -from.y, 0) if absf(from.z) < 3.0 else from + Vector3(0, -from.y, 7.0))
	p.player.health = 100000.0
	p._on_own_shot(Vector3.ZERO, [])
	ok("gunfire wakes them", await until(func() -> bool: return not one.asleep, 2.5))
	var hp: float = p.player.health
	ok("and they come and bite", await until(func() -> bool: return p.player.health < hp, 9.0), p.player.health)
	for k in 4:
		if is_instance_valid(one) and not one.dead:
			p._land_hit(Net.local_id, one.arena_id, 40.0, Zombie.Zone.HEAD)
	await ticks(20)
	ok("a dead one is not replaced at once", d.infected.rest.has(bed), d.infected.rest)
	empty()


# Maps

func _check_maps() -> void:
	d.found.clear()
	put(Places.stand([&"main_street", 60.0, 0.0]) + Vector3.UP * 0.1)
	await ticks(40)
	ok("nothing is marked before it is found", d.map_rows().is_empty(), d.map_rows())
	put(Sites.exits_of(0)[0] + Vector3(4, 0, 0))
	await until(func() -> bool: return not d.found.is_empty(), 1.5)
	var map: Control = p._full_map._world
	ok("walking up to a grate marks it", d.found == (["main_street_0"] as Array[String]), d.found)
	var street := Sites.street_of(0).origin
	ok("on the world map, where it is", map.drain_rows().size() == 1 and (map.drain_rows()[0]["at"] as Vector2).is_equal_approx(Vector2(street.x, street.z)), map.drain_rows())
	d.discover(4)
	d.discover(4)
	ok("each one once", d.found.size() == 2 and map.drain_rows().size() == 2, d.found)
	map.toggle_drains()
	ok("the pins can be put away", map.drain_rows().is_empty() and not d.pins_shown)
	map.toggle_drains()
	ok("and brought back", map.drain_rows().size() == 2)
	var kept := Save.read()
	ok("what was found is kept", kept.get("found") == ["main_street_0", Sites.entrances()[4]["id"]] and kept.get("pins") == true, kept)
	var globe: Control = p._full_map._globe
	globe._tend_pins()
	ok("the globe has them too", globe._drains.size() == 2, globe._drains.size())


# The dedicated server

class FakeLink:
	extends RefCounted
	var sent: Array = []
	func send_to(_peer: Variant, data: Dictionary, _sure: bool) -> void:
		sent.append(data)


class FakeServer:
	extends Node3D
	var _zombies := {}
	var _packs: Array[Dictionary] = []
	var _next_zombie := 1
	var _link := FakeLink.new()
	func _bodies() -> Array[Node3D]:
		return []
	func _rider_seat(_id: int) -> int:
		return -1


func _check_server() -> void:
	var host := FakeServer.new()
	add_child(host)
	var side: Drains = Drains.serve(host, p.zone)
	host.add_child(side)
	ok("a server has the walls and nothing to look at", side.view.inner == null and side.view.lamps.is_empty() and side.view.get_child_count() == 1 and side.hud == null)
	var body := Node3D.new()
	host.add_child(body)
	var rec := {"id": 7, "peer": null, "body": body}
	body.global_position = p.zone.to_global(Sites.street_of(6).origin + Vector3(30, 0, 0))
	side.handle(rec, {"i": 6, "down": true})
	ok("nobody climbs from across the street", host._link.sent.is_empty() and not rec.has("travel_grace"))
	body.global_position = p.zone.to_global(Sites.exits_of(6)[0])
	for bad: Dictionary in [{}, {"i": "6", "down": true}, {"i": 99, "down": true}, {"i": -1, "down": true}, {"i": NAN, "down": true}, {"i": 6, "down": 1}, {"i": 5, "down": true}, {"i": 6, "down": false}]:
		side.handle(rec, bad)
	ok("or by asking for nonsense", host._link.sent.is_empty())
	side.handle(rec, {"i": 6, "down": true})
	ok("beside the grate they may, and the server puts them there", host._link.sent.size() == 1 and p.zone.to_local(body.global_position).distance_to(Sites.landing_of(6).origin) < 0.01 and rec["last_pose"] == body.global_position and rec.has("travel_grace"), host._link.sent)
	side.handle(rec, {"i": 0, "down": false})
	ok("but not up a ladder at the other end of the tunnels", host._link.sent.size() == 1)
	side.handle(rec, {"i": 6, "down": false})
	ok("only up their own", host._link.sent.size() == 2 and p.zone.to_local(body.global_position).distance_to(Sites.exits_of(6)[0]) < 0.01)
	rec["downed"] = true
	side.handle(rec, {"i": 6, "down": true})
	ok("and not while they are down", host._link.sent.size() == 2)
	host.queue_free()
	await ticks(2)
