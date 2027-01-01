extends "res://tools/qa_open_world.gd"
## The furnished insides: the gas stations, the diner, the warehouses, the clinic, the station
## and the lodgings. Nothing stands in anything else, everything can be walked up to, and all
## of it works: containers, switches, lights, boards, glass and stairs.
## godot --headless --path godot res://tools/qa_poi_rooms.tscn -- --no-signin
## Add --only=places, boxes, lights, wood or stairs for one part of it.

const Ground := preload("res://tools/loot_on_ground.gd")
const Room := preload("res://scripts/world_gen/poi_interiors/poi_room.gd")
const Loot := preload("res://scripts/world_gen/poi_interiors/interior_loot.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Planks := preload("res://scripts/siege_tactics/plank_barricade.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const STEP := 0.25
const WIDTH := 0.36  # Of somebody who has to get through.

var i: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(17)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(24)
	i = p.get_node("PoiInteriors")
	i.dice.seed = 5
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.get_slice("=", 1)
	for part: Array in [["places", _check_places], ["boxes", _check_boxes], ["lights", _check_lights], ["wood", _check_wood], ["stairs", _check_stairs]]:
		if only in ["", part[0]]:
			await (part[1] as Callable).call()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func frames(count: int) -> void:
	for n in count:
		await get_tree().process_frame


func press() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "interact"
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)


## Go to a place in a room's own frame, and wait for its walls.
func enter(room: Room, spot: Vector3, look: Vector3) -> void:
	var at := room.global_transform * spot
	put(p.zone.to_local(at))
	at = room.global_transform * spot
	p.player.global_position = at + Vector3.UP * 0.05
	face(room.global_transform * look - at)
	p.player.camera_rig.pitch = 0.0
	await ticks(6)
	await frames(3)


func room_of(what: StringName) -> Room:
	for room: Room in i.rooms:
		if room.archetype == what:
			return room
	return null


func space() -> PhysicsDirectSpaceState3D:
	return p.get_world_3d().direct_space_state


# Where it all stands

func _check_places() -> void:
	var kinds := {}
	for room: Room in i.rooms:
		kinds[room.archetype] = true
	for what: StringName in [&"gas_station", &"diner", &"clinic", &"station", &"warehouse"]:
		ok("there is a %s" % what, kinds.has(what))
	for house: Building in i.buildings:
		# Paving has no body of its own to bump into, so ask the road map.
		var near := INF
		for x in range(-6, 7, 2):
			for z in range(-5, 8, 2):
				var at := house.transform * Vector3(x, 0, z)
				near = minf(near, p.zone.field.roads.gap_at(at.x, at.z))
		ok("%s: no road runs through it" % house.title, near > 2.0, near)
	for room: Room in i.rooms:
		await _check_room(room)


func _check_room(room: Room) -> void:
	var tag := "%s %s" % [room.pad, room.archetype]
	var house := room.get_parent().get_parent() as Building
	var start: Vector3 = {&"gas_station": Vector3(0, 0, -7.6), &"diner": Vector3(0, 0, 2.6), &"warehouse": Vector3(0, 0, 5), &"city_police": Vector3(0, 0.16, 7.0), &"mill_depot": Vector3(-3, 0.16, 1.2), &"mine_shack": Vector3(0, 0.16, 1.8), &"mine_shack_armed": Vector3(0, 0.16, 1.8)}.get(room.archetype, Vector3(0, 0.16, 3.4))
	await enter(room, start, start + Vector3.FORWARD)
	await ticks(20)
	var bad := PackedStringArray()
	for box in room.boxes:
		var size := box.size_of()
		var shape := BoxShape3D.new()
		shape.size = size - Vector3(0.04, 0.06, 0.04)
		var ask := PhysicsShapeQueryParameters3D.new()
		ask.shape = shape
		ask.transform = box.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.02, 0))
		# Only the player walks on the footing, a plane without an edge.
		ask.exclude = [box.get_rid(), p.player.get_rid(), p._footing.get_rid()]
		for hit in space().intersect_shape(ask, 4):
			bad.append("%s in %s" % [box.name, hit["collider"].get_path().get_concatenated_names().right(40)])
		if box._plan.get("hung", false):
			var back := PhysicsRayQueryParameters3D.create(box.global_transform * Vector3(0, 0.4, 0), box.global_transform * Vector3(0, 0.4, -size.z * 0.5 - 0.08), 1, [box.get_rid()])
			if space().intersect_ray(back).is_empty():
				bad.append("%s hangs on nothing" % box.name)
		else:
			var down := PhysicsRayQueryParameters3D.create(box.global_transform * Vector3(0, 0.3, 0), box.global_transform * Vector3(0, -0.06, 0), 1, [box.get_rid()])
			var floor_hit := space().intersect_ray(down)
			if floor_hit.is_empty() or absf(box.to_local(floor_hit["position"]).y) > 0.04:
				bad.append("%s floats %s" % [box.name, box.to_local(floor_hit["position"]).y if floor_hit else -1.0])
	ok("%s: every container stands on its floor and in nothing else" % tag, bad.is_empty(), bad)
	bad.clear()
	for barrier in room.barriers:
		var shape := BoxShape3D.new()
		shape.size = barrier.size - Vector3(0.08, 0.08, 0.02)
		var ask := PhysicsShapeQueryParameters3D.new()
		ask.shape = shape
		ask.transform = barrier.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, barrier.size.y * 0.5 + 0.02, 0))
		ask.exclude = [barrier.get_rid(), p.player.get_rid()]
		for hit in space().intersect_shape(ask, 4):
			bad.append("%s %s in %s %s" % [barrier.name, barrier.position, hit["collider"].get_path().get_concatenated_names().right(40), room.to_local(hit["collider"].global_position)])
	ok("%s: neither do the boards and racks" % tag, bad.is_empty(), bad)
	bad.clear()
	for circuit in room.circuits:
		for switch in circuit.switches:
			var wall := PhysicsRayQueryParameters3D.create(switch.global_transform * Vector3(0, 0, 0.3), switch.global_transform * Vector3(0, 0, -0.06), 1, [p.player.get_rid()])
			var hit := space().intersect_ray(wall)
			if hit.is_empty() or absf(switch.to_local(hit["position"]).z) > 0.035:
				bad.append("switch %s" % [switch.to_local(hit["position"]).z if hit else "in the air"])
		for fixture in circuit.fixtures:
			var up := PhysicsRayQueryParameters3D.create(fixture.global_transform * Vector3(0, -0.02, 0), fixture.global_transform * Vector3(0, 0.06, 0), 1, [fixture.get_rid()])
			if room.archetype != &"warehouse" and space().intersect_ray(up).is_empty():
				bad.append("light on no ceiling")
	ok("%s: switches are on walls and lights on ceilings" % tag, bad.is_empty(), bad)
	# On foot from the door to the front of each.
	var floors: Array[Array] = [[start, room.boxes.filter(func(box: Room.Box) -> bool: return house == null or box.position.y < 2.0 and box.position.z > 0.2)]]
	if house:
		floors.append([Vector3(2.0, 0.16, -1.6), room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y < 2.0 and box.position.z < 0.2)])
		floors.append([Vector3(-3.0, 3.36, -3.75), room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y > 2.0)])
	# The hospital and the department store have a second floor.
	var up: float = {&"city_hospital": 4.4, &"city_department": 4.8}.get(room.archetype, 0.0)
	if up > 0.0:
		floors = [[start, room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y < 2.0)],
			[Vector3(0, up + 0.16, 7.0), room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y > 2.0)]]
	if room.archetype == &"mine_mill":  # The gantry along its wall.
		floors = [[start, room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y < 2.0)],
			[Vector3(-7.6, 3.76, -4.0), room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y > 2.0)]]
	if room.archetype == &"city_bank":  # Behind the door of the vault, which stands shut.
		var vault := func(box: Room.Box) -> bool: return box.position.z < -7.0 and absf(box.position.x) < 5.8
		floors = [[start, room.boxes.filter(func(box: Room.Box) -> bool: return not vault.call(box))], [Vector3(0, 0.16, -9.6), room.boxes.filter(vault)]]
	if room.archetype in [&"gulch_saloon", &"gulch_hotel"]:  # From the head of the stairs.
		floors = [[start, room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y < 2.0)],
			[Vector3(6.9 if room.archetype == &"gulch_saloon" else 5.9, 4.06, -5.0), room.boxes.filter(func(box: Room.Box) -> bool: return box.position.y > 2.0)]]
	bad.clear()
	for level in floors:
		var free := _flood(room, level[0])
		if free.size() < 20:
			bad.append("no room at %s" % level[0])
		for box: Room.Box in level[1]:
			var front: Vector3 = box.transform * Vector3(0, 0, box.size_of().z * 0.5 + 0.6)
			if not free.keys().any(func(cell: Vector2i) -> bool: return Vector2(cell.x * STEP + level[0].x, cell.y * STEP + level[0].z).distance_to(Vector2(front.x, front.z)) < 0.45):
				bad.append("%s at %s" % [box.name, box.position])
	ok("%s: a person can walk up to every one of them" % tag, bad.is_empty(), bad)
	if room.archetype == &"city_hospital":
		var body := CylinderShape3D.new()
		body.radius = WIDTH
		body.height = 1.5
		var ask := PhysicsShapeQueryParameters3D.new()
		ask.shape = body
		ask.exclude = [p.player.get_rid()]
		ask.transform = room.global_transform * Transform3D(Basis.IDENTITY, Vector3(13.0, 1.0, 12.0))
		ask.motion = room.global_transform.basis * Vector3(0, 0, -5.0)
		var way := space().cast_motion(ask)
		ok("the emergency entrance leads into the wards", way[0] == 1.0, way)
	var far: Array = room.boxes.filter(func(box: Room.Box) -> bool: return box.position.length() > i.NEAR - 2.5)
	ok("%s: and none is too far from its middle to be offered" % tag, far.is_empty(), far)


## Every spot that somebody can walk to from here, on one floor and past no door.
func _flood(room: Room, from: Vector3) -> Dictionary:
	var body := CylinderShape3D.new()
	body.radius = WIDTH
	body.height = 1.5
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = body
	# Boards may shut a store in: they are there to be broken. Nothing else is behind any.
	var out: Array[RID] = [p.player.get_rid()]
	if room.archetype == &"warehouse":
		for barrier in room.barriers:
			out.append(barrier.get_rid())
	ask.exclude = out
	var seen := {}
	var open := {}
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	while not queue.is_empty() and seen.size() < 60000:
		var cell: Vector2i = queue.pop_back()
		if seen.has(cell):
			continue
		seen[cell] = true
		var at := from + Vector3(cell.x * STEP, 0, cell.y * STEP)
		var reach := 30.0 if String(room.archetype).begins_with("city_") or room.archetype == &"maple_school" else 15.5
		var deep := minf(reach, 18.0)
		if room.archetype in [&"mine_mill", &"mine_drifts"]:
			reach = 36.0
			deep = 36.0
		if absf(at.x) > reach or absf(at.z) > deep:
			continue
		ask.transform = room.global_transform * Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.0)
		if not space().intersect_shape(ask, 1).is_empty():
			continue
		open[cell] = true
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			queue.append(cell + way)
	return open


# Searching

func _stores() -> Dictionary:
	var ammo := 0
	for kind: String in p.player._ammo:
		ammo += int(p.player._ammo[kind]["reserve"])
	var food := 0
	for id: String in p.survival.satchel.food:
		food += int(p.survival.satchel.food[id])
	return {"scrap": p.trading.scrap, "cash": p.trading.hardware, "ammo": ammo, "food": food, "bandage": p.survival.satchel.bandages,
		"medkit": p.logistics.pack.count("medkit"), "armor": p.player.armor}


func _check_boxes() -> void:
	var tried := {}
	for room: Room in i.rooms:
		for box in room.boxes:
			if tried.has(box.style) or box.looted or box.locked():
				continue
			# Not the rooms that are still shut in.
			tried[box.style] = true
			p.logistics.pack.slots.clear()
			p.player._ammo.clear()
			p.player.equip_weapon("m4")
			p.player._ensure_ammo("m4")
			p.player._ammo["m4"]["reserve"] = 0
			var front: Vector3 = box.transform * Vector3(0, 0, box.size_of().z * 0.5 + 0.75)
			front.y = 0.16 if room.get_parent().get_parent() is Building and box.position.y < 2.0 else (3.36 if box.position.y > 2.0 else 0.0)
			await enter(room, front, box.position)
			# Tills and lockers that others look after may be just as near.
			for till in p.trading.registers:
				if not till.looted:
					Ground.fill(p, till, 0.0)
			await turn_to(box)
			ok("%s: the key is for it" % box.title(), ("Search " + box.title()) in i.offered(), [i.offered(), p.no_fake.offered(), p._prompt.text])
			var before := _stores()
			Ground.clear(p)
			await press()
			await ticks(80)
			ok("%s: it stands open" % box.title(), box.looted and box.swung() > 0.25, box.swung())
			var after := _stores()
			var gained := after.keys().filter(func(key: String) -> bool: return after[key] > before[key])
			var expected: Array = {&"med_cabinet": ["bandage"], &"med_cart": ["medkit"], &"pantry": ["food"], &"cooler": ["food"], &"gear_locker": ["ammo"], &"armory_case": ["ammo"]}.get(box.style, ["scrap"])
			ok("%s: its finds fall out" % box.title(), expected.all(func(key: String) -> bool: return Ground.amount(p, key) > 0) and gained.is_empty(), [p.loot.loose.map(func(one: Node) -> String: return one.label()), gained])
			ok("%s: and lie on the floor" % box.title(), Ground.badly_placed(p).is_empty(), Ground.badly_placed(p))
			ok("%s: an empty one offers nothing" % box.title(), box.title() not in i.offered() and not i.search(box), i.offered())
			await enter(room, front, box.position)
	ok("all nine kinds were found", tried.size() == Room.Box.STYLES.size(), tried.keys())
	var never := PackedStringArray()
	for style: StringName in Loot.FINDS:
		for n in 200:
			if Loot.roll(style, i.dice).is_empty():
				never.append(style)
	ok("nothing is ever searched for nothing", never.is_empty(), never)


# Lights

func glow_near(at: Vector3) -> WorldStimuli.Stimulus:
	for noise in WorldStimuli.listed_sounds():
		if noise.kind == WorldStimuli.Kind.GLOW and noise.until > WorldStimuli.now() and noise.position.distance_to(at) < 12.0:
			return noise
	return null


func night() -> void:
	var sky: Node = p.zone.atmosphere
	sky.set_process(false)
	sky.set("time_of_day", 0.0)
	WorldStimuli.darkness = 1.0


func _dark() -> void:
	WorldStimuli.darkness = 1.0


func _check_lights() -> void:
	var room := room_of(&"diner")
	var circuit := room.circuits[0]
	await enter(room, Vector3(1.3, 0, 2.7), Vector3(1.3, 0, 3.7))
	await ticks(120)
	ok("the diner starts dark", not circuit.on and circuit.fixtures.all(func(one: Room.Fixture) -> bool: return one.shining() == 0.0))
	await look_for("Turn Light On")
	ok("a switch beside the door wins over the door", "Turn Light On" in i.offered() and p.no_fake.offered() == "", [i.offered(), p.no_fake.offered()])
	WorldStimuli.reset()
	_dark()
	circuit._find_ways()
	ok("it knows its own six windows and two doors", circuit._ways.size() == 8, circuit._ways.size())
	await press()
	await frames(20)
	ok("the key lights it", circuit.on and circuit.is_lit() and circuit.fixtures.any(func(one: Room.Fixture) -> bool: return one.shining() > 0.5))
	await look_for("Turn Light Off")
	ok("and says how to turn it off", "Turn Light Off" in i.offered(), i.offered())
	_dark()
	circuit.tell()
	var whole := glow_near(room.global_position)
	var through := whole.radius if whole else 0.0
	ok("at night it shows through the glass", whole != null, through)
	ok("and draws a zombie outside", whole != null and WorldStimuli.strongest(whole.position + Vector3(8, 0, 0)) == whole)
	var pane: Node3D = circuit._ways.filter(func(way: Node3D) -> bool: return way is Room.Circuit.Pane)[0]
	pane.strike(pane.aim_center(), Vector3.FORWARD, 1.0, &"shot")
	_dark()
	circuit.tell()
	var bare := glow_near(pane.global_position)
	ok("a broken window lets out more", bare != null and bare.radius > through * 1.5 and bare.position.distance_to(pane.aim_center()) < 0.1, bare.radius if bare else 0.0)
	var walls: Array[Node3D] = []
	for way in circuit._ways:
		var boards := Planks.new()
		boards.setup(way.size)
		p.add_child(boards)
		boards.global_transform = way.global_transform
		walls.append(boards)
	circuit.tell()
	ok("planks over all of it hide the light", glow_near(room.global_position) == null)
	walls[0].gone = true
	circuit.tell()
	ok("and not once some are down", glow_near(room.global_position) != null)
	WorldStimuli.darkness = 0.0
	circuit.tell()
	ok("by day nobody minds it", glow_near(room.global_position) == null)
	for boards in walls:
		boards.queue_free()
	pane.mend()
	# Break them all, one by one: a shot, then a blow.
	await enter(room, Vector3(4.6, 0, 1.4), Vector3(4.6, 0, 0))
	WorldStimuli.reset()
	var fixture := circuit.fixtures[1]
	var sparks: int = Pool.of(p).thrown[Pool.Kind.SPARK]
	var from: Vector3 = fixture.global_transform * Vector3(0, -2.2, 1.6)
	var way := (fixture.aim_center() - from).normalized()
	p.player.equip_weapon("m4")
	var best: Node = p.player._pick_combat_target(from, way, 40.0, 0.1)
	p.player._shot_end(best, from, way, 40.0)
	ok("a shot breaks a ceiling light", fixture.broken and fixture.shining() == 0.0 and not fixture.is_in_group("breakable"))
	ok("with sparks", Pool.of(p).thrown[Pool.Kind.SPARK] > sparks + 10)
	var pop := WorldStimuli.strongest(fixture.global_position + Vector3(6, 0, 0))
	ok("and a noise that carries", pop != null and pop.kind == WorldStimuli.Kind.CRASH and pop.source == fixture.get_instance_id())
	await enter(room, Vector3(0.0, 0.0, -2.3), Vector3(0.0, 0.0, -3.5))
	var high := circuit.fixtures[2]
	p.player.camera_rig.pitch = 0.0
	await frames(3)
	i._on_swing()
	ok("a level swing does not reach the ceiling", not high.broken)
	p.player.global_position.y += 0.45  # A small jump.
	var camera := p.get_viewport().get_camera_3d()
	camera.global_basis = Basis(Vector3.RIGHT, 0.9)
	i._on_swing()
	ok("one with the eyes raised does", high.broken, high.aim_center() - p.player.global_position)
	ok("the others still burn", circuit.is_lit() and circuit.working() == 1)
	circuit.fixtures[0].strike(Vector3.ZERO, Vector3.UP, 1.0, &"blast")
	WorldStimuli.darkness = 1.0
	circuit.tell()
	ok("with the last one the room is dark", not circuit.is_lit() and glow_near(room.global_position) == null)
	ok("and the switch says why", "Broken" in circuit.words(), circuit.words())
	for one in circuit.fixtures:
		one.left = 0.0
		one.mend()
	circuit.settle()
	ok("new ones take after the switch", circuit.is_lit())
	circuit.flip()
	var lit := 0
	for each: Room in i.rooms:
		for loop in each.circuits:
			loop.on = true
			loop.refresh()
	i._share_light()
	for each: Room in i.rooms:
		for one in each.fixtures():
			lit += int(one.shining() > 0.0)
	ok("few lights are ever real", lit <= i.REAL_LIGHTS, lit)


# Wood

func _check_wood() -> void:
	var room := room_of(&"gas_station")
	var rack := room.barriers[0]
	await enter(room, rack.position + Vector3(0, 0, 1.0), rack.position)
	p.player.equip_weapon("crowbar")
	WorldStimuli.reset()
	var bits: int = p.no_fake.debris.count()
	p.player._strike()
	ok("a swing splinters the rack", rack.broken and rack.collision_layer == 0)
	ok("with planks in the air", p.no_fake.debris.count() > bits, p.no_fake.debris.count())
	var heard := WorldStimuli.strongest(rack.global_position + Vector3(5, 0, 0))
	ok("and a crash", heard != null and heard.kind == WorldStimuli.Kind.CRASH)
	var store := room_of(&"warehouse")
	var boards := store.barriers[0]
	await enter(store, boards.position + Vector3(0, 0, 3.0), boards.position)
	p._packs[0].left = 1
	var zombie: CharacterBody3D = p._make_zombie(9301, store.global_transform * (boards.position + Vector3(0, 0.1, 1.2)), false, 0, false, 0)
	p.player.global_position = store.global_transform * (boards.position + Vector3(0, 0.1, -1.6))
	zombie.wits.told(p.player)  # It would not see anybody behind the boards.
	var t := 0
	while not boards.broken and t < 1500:
		t += 1
		p.player.health = 100.0
		await get_tree().physics_frame
	ok("a zombie smashes through the boards of the store", boards.broken, "%.1f s" % (t / 60.0))
	t = 0
	while boards.to_local(zombie.global_position).z > -0.3 and t < 600:
		t += 1
		p.player.health = 100.0
		await get_tree().physics_frame
	ok("and comes in", boards.to_local(zombie.global_position).z <= -0.3, boards.to_local(zombie.global_position))
	zombie.queue_free()
	clear_all()
	await _check_blown_wall()
	boards.left = 0.0
	boards.mend()
	ok("boards put back are whole", not boards.broken and boards.collision_layer == 1)


## A charge takes the wall away from behind a cabinet and a switch, upstairs in the clinic.
func _check_blown_wall() -> void:
	var clinic := room_of(&"clinic")
	var hung: Room.Box = clinic.boxes.filter(func(box: Room.Box) -> bool: return box.style == &"med_cabinet" and box.position.y > 3.0 and box.position.z > 0.0)[0]
	await enter(clinic, hung.position * Vector3(1, 0, 1) + Vector3(0, 3.36, 2.0), hung.position)
	var ray := PhysicsRayQueryParameters3D.create(hung.global_transform * Vector3(0.2, 0.4, -0.05), hung.global_transform * Vector3(0.2, 0.4, -0.3), 1, [hung.get_rid()])
	var hit := space().intersect_ray(ray)
	var was := hung.position
	p.get_node("SiegeTactics")._cut_hole(hit["collider"], hit["position"], -hung.global_basis.z)
	await ticks(60)
	ok("a cabinet whose wall is blown out drops beside the hole", absf(hung.position.y - 3.36) < 0.02 and absf(hung.position.x - was.x) > 0.5, [was, hung.position])
	var shape := BoxShape3D.new()
	shape.size = hung.size_of() - Vector3(0.04, 0.06, 0.04)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	ask.transform = hung.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, hung.size_of().y * 0.5 + 0.02, 0))
	ask.exclude = [hung.get_rid(), p.player.get_rid()]
	ok("and into nothing", space().intersect_shape(ask, 4).is_empty())
	ok("still to be searched", i.search(hung) and hung.looted)
	var upstairs := clinic.circuits[1]
	var switch := upstairs.switches[1]
	var count := upstairs.switches.size()
	ray = PhysicsRayQueryParameters3D.create(switch.global_transform * Vector3(0, 0, 0.05), switch.global_transform * Vector3(0, 0, -0.1), 1)
	hit = space().intersect_ray(ray)
	p.get_node("SiegeTactics")._cut_hole(hit["collider"], hit["position"], -switch.global_basis.z)
	await ticks(10)
	ok("a switch goes with its wall, and the other stays", upstairs.switches.size() == count - 1)


# Up and down in a two-storey house

func _check_stairs() -> void:
	for house: Building in i.buildings:
		var room := house.room
		house.doors[0].open(house.to_global(Vector3(0, 0, 6)))
		await enter(room, Vector3(0, 0.0, 6.0), Vector3(0, 0, 0))
		Input.action_press("move_forward")
		await ticks(50)
		Input.action_release("move_forward")
		ok("%s: walks in at the door" % house.title, house.to_local(p.player.global_position).z < 3.7, house.to_local(p.player.global_position))
		await enter(room, Vector3(Building.STAIR_X, 0.16, 1.1), Vector3(Building.STAIR_X, 0.16, -4))
		Input.action_press("move_forward")
		var t := 0
		while house.to_local(p.player.global_position).z > -3.6 and t < 240:
			t += 1
			await get_tree().physics_frame
		face(house.global_basis * Vector3.RIGHT)
		await ticks(45)
		Input.action_release("move_forward")
		var at := house.to_local(p.player.global_position)
		ok("%s: and up the stairs to the back room" % house.title, at.y > 3.3 and at.x > -2.4, at)
		var blocked := PackedStringArray()
		for circuit in room.circuits:
			circuit._find_ways()
			if circuit._ways.size() < 7:
				blocked.append(str(circuit._ways.size()))
		ok("%s: each floor knows its windows" % house.title, blocked.is_empty(), blocked)
	var house: Building = i.buildings[0]
	await enter(house.room, Vector3(-4.2, 3.36, -3.74), Vector3(-5, 3.36, -3.74))
	await look_for("Climb Ladder")
	ok("the roof ladder is on offer from the landing", "Climb Ladder" in i.offered(), i.offered())
	await press()
	Input.action_press("move_forward")
	await ticks(150)
	Input.action_release("move_forward")
	var top := house.to_local(p.player.global_position)
	ok("and it leads out onto the roof", p.player.traversal == null and top.y > 6.4, top)
	await look_for("Climb Ladder")
	await press()
	Input.action_press("move_back")
	await ticks(150)
	Input.action_release("move_back")
	var below := house.to_local(p.player.global_position)
	ok("and back down again", p.player.traversal == null and absf(below.y - 3.36) < 0.2, below)
