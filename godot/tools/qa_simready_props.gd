extends "res://tools/qa_no_fake_props.gd"
## The SimReady props of the open world, played alone: they stand clear of everything, are
## searched, climbed, blown up, broken and knocked about, and are put right again.
## godot --headless --path godot res://tools/qa_simready_props.tscn -- --no-signin
## Add --part=places, search, barrels, ladders, break or loose to run one part of it.

const Ground := preload("res://tools/loot_on_ground.gd")
const SimBox := preload("res://scripts/world_gen/simready/simready_container.gd")
const Breakable := preload("res://scripts/world_gen/simready/simready_breakable.gd")
const Loose := preload("res://scripts/world_gen/simready/simready_loose.gd")
const StepLadder := preload("res://scripts/world_gen/simready/step_ladder.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const Models := preload("res://scripts/world_gen/simready/simready_models.gd")


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	n = p.no_fake
	n.dice.seed = 4
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	if _part("places"):
		await _check_where()
	if _part("search"):
		await _check_search()
	if _part("barrels"):
		await _check_barrels()
	if _part("ladders"):
		await _check_ladders()
	if _part("break"):
		await _check_break()
	if _part("loose"):
		await _check_loose()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func boxes() -> Array:
	return n.containers.filter(func(one: Node3D) -> bool: return one is SimBox)


func plastic() -> Array:
	return p.props.barrels.filter(func(one: Barrel) -> bool: return one.wide == Barrel.PLASTIC.x)


func steps() -> Array:
	return p.landmarks.ladders.values().filter(func(one: Node3D) -> bool: return one is StepLadder)


func furniture(id: StringName, place: StringName = &"") -> Array:
	return n.furniture.filter(func(one: Node3D) -> bool: return one.id == id and (place == &"" or one.pad == place))


func arrive(thing: Node3D) -> void:
	put(thing.spot + Basis(Vector3.UP, thing.yaw) * Vector3(0, 0.3, 1.4))
	await until(func() -> bool: return thing.grounded, 5.0)
	await ticks(4)


## What else is where this thing is.
func overlaps(body: CollisionObject3D) -> Array:
	var found := []
	var root: Node = body
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
		var ask := PhysicsShapeQueryParameters3D.new()
		var solid := shape.shape.duplicate()
		if solid is BoxShape3D:
			solid.size = (solid.size - Vector3.ONE * 0.08).max(Vector3.ONE * 0.02)
		else:
			solid.radius -= 0.03
			solid.height -= 0.08
		ask.shape = solid
		ask.transform = shape.global_transform.translated(Vector3.UP * 0.05)
		ask.exclude = [body.get_rid(), p.player.get_rid()]
		for hit in body.get_world_3d().direct_space_state.intersect_shape(ask):
			found.append("%s/%s" % [hit["collider"].get_parent().name, hit["collider"].name])
	return found


func _check_where() -> void:
	var counts := {}
	for one in boxes():
		counts[one.style] = counts.get(one.style, 0) + 1
	for one in n.furniture:
		counts[one.id] = counts.get(one.id, 0) + 1
	counts[&"barrel"] = plastic().size()
	counts[&"ladder"] = steps().size()
	ok("all ten kinds are in the world", Models.MODELS.keys().all(func(id: StringName) -> bool: return counts.get(id, 0) > 0), counts)
	var all: Array = boxes() + n.furniture + plastic()
	for one: Node3D in all:
		await arrive(one)
		var named := "%s at %s %s" % [one.name, one.pad, one.spot.snappedf(0.1)]
		var floor_y: float = n.to_global(one.spot).y
		var hit := overlaps(one)
		ok("%s stands clear" % named, one.grounded and one.visible and hit.is_empty() and p.zone.field.roads.gap_at(one.spot.x, one.spot.z) > 1.0, hit)
		ok("%s stands level with its floor" % named, absf(one.global_position.y - floor_y) < 0.6 and one.global_basis.y.y > 0.95, one.global_position.y - floor_y)
		var drawn := one.find_children("*", "MeshInstance3D", true, false).filter(func(piece: MeshInstance3D) -> bool: return String(piece.name).contains("SimReady") or piece.mesh is ArrayMesh)
		if drawn.is_empty() or drawn.any(func(piece: MeshInstance3D) -> bool: return piece.visibility_range_end <= 0.0):
			ok("%s is drawn, and only from near by" % named, false, drawn)
	for one: Node3D in steps():
		put(p.zone.to_local(one.global_transform * Vector3(0, 0, 1.2)))
		await ticks(12)
		var hit := overlaps(one.find_children("*", "StaticBody3D", true, false)[0])
		ok("%s stands clear" % one.name, hit.is_empty(), hit)
		var mid: Vector3 = (one.get_node(^"Upright") as Node3D).global_position
		var under := n.floor_under(n.to_local(mid + Vector3.UP * 0.4 + one.global_basis.x * 0.6))
		ok("%s is on the floor" % one.name, not under.is_empty() and absf(under["position"].y - mid.y) < 0.05, under.get("position", mid).y - mid.y)


func _check_search() -> void:
	# What the places themselves leave may be empty; qa_usable_props.gd looks at those.
	for box: SimBox in boxes().filter(func(one: SimBox) -> bool: return one.spare >= 1.0 and one.style != &"toolbox"):
		var named := "%s at %s %s" % [box.style, box.pad, box.spot.snappedf(0.1)]
		await arrive(box)
		await stand(box, 0.0, box.size_of().z * 0.5 + 0.8)
		await look_for("] Search " + box.title())
		ok("%s: the key searches it" % named, n.offered() == "[%s] Search %s" % [p._key_name(), box.title()] and box.swung() < 0.01, [n.offered(), p.landmarks.offered(), p.clan_bases.offered()])
		Ground.clear(p)  # With many about, those left behind are cleared away in between.
		var before: int = p.loot.loose.size()
		await press()
		var fell: Array = p.loot.loose.slice(before)
		ok("%s: something drops out" % named, box.looted and fell.size() >= 1, fell.size())
		await ticks(60)
		ok("%s: it stands open" % named, box.swung() > 0.35, box.swung())
		ok("%s: once" % named, n.offered() != "[%s] Search %s" % [p._key_name(), box.title()] and not n.search(box))


func _check_barrels() -> void:
	for place: StringName in [&"roadside", &"main_street"]:
		var barrel: Barrel = plastic().filter(func(one: Barrel) -> bool: return one.pad == place)[0]
		await arrive(barrel)
		put(barrel.spot + Vector3(0, 0.3, 0) + Basis(Vector3.UP, 0.0) * Vector3(0, 0, 0))
		var from: Vector3 = barrel.aim_center()
		var way := Vector3.ZERO
		for turn in 16:
			way = Basis(Vector3.UP, turn * TAU / 16.0) * Vector3(0, 0, 9.0)
			var ray := PhysicsRayQueryParameters3D.create(from + way, from, 1, [p.player.get_rid()])
			if p.get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == barrel:
				break
		put(p.zone.to_local(barrel.global_position + way + Vector3.UP * 0.3))
		await ticks(5)
		p.player.equip_weapon("m4")
		var met: Node = null
		var booms := [0]
		barrel.burst.connect(func(_one: Node3D) -> void: booms[0] += 1)
		for i in 4:
			var start: Vector3 = barrel.aim_center() + way
			var gun := Weapons.spec("m4")
			var dir: Vector3 = (barrel.aim_center() - start).normalized()
			met = p.player._pick_combat_target(start, dir, float(gun["range"]), float(gun["aim"]))
			if met == barrel:
				p.props.strike(met, float(gun["damage"]))
		ok("%s: shots find the plastic barrel and set it off" % place, met == barrel or booms[0] == 1, met)
		await until(func() -> bool: return barrel.dead, 2.0)
		ok("%s: it goes up, and leaves a husk and soot" % place, booms[0] == 1 and barrel.dead and barrel._husk.visible and barrel._soot.visible and not barrel._whole.visible)
		await ticks(60)
		put(barrel.spot + Vector3(0, 0.3, 14.0))
		barrel.left = 0.01
		await until(func() -> bool: return not barrel.dead, 2.0)
		ok("%s: a new one comes" % place, not barrel.dead and barrel._whole.visible)


func _check_ladders() -> void:
	for ladder: StepLadder in steps():
		put(p.zone.to_local(ladder.global_transform * Vector3(0, 0.1, 0.75)))
		face(-ladder.global_basis.z)
		await ticks(20)
		await frames(2)
		await look_for("] Climb Ladder")
		ok("%s says Climb Ladder" % ladder.name, p.landmarks.offered().ends_with("] Climb Ladder"), p.landmarks.offered())
		await press()
		ok("%s takes hold" % ladder.name, p.player.traversal == ladder)
		Input.action_press("move_forward")
		await until(func() -> bool: return p.player.traversal == null, 5.0)
		Input.action_release("move_forward")
		await ticks(40)
		var top: Vector3 = ladder.global_transform * ladder.landing
		ok("%s sets them down on its top" % ladder.name, p.player.is_on_floor() and p.player.global_position.distance_to(top) < 0.25, p.player.global_position - top)
		# On over whatever stands behind it.
		face(-ladder.global_basis.z)
		Input.action_press("move_forward")
		Input.action_press("jump")
		await ticks(4)
		Input.action_release("jump")
		await ticks(9)
		Input.action_release("move_forward")
		await ticks(50)
		ok("%s leads on to what is beside it" % ladder.name, p.player.is_on_floor() and p.player.global_position.y - top.y > -0.35, p.player.global_position - top)


func _check_break() -> void:
	for id: StringName in [&"pallet", &"table"]:
		for blow: StringName in [&"shot", &"melee", &"bite", &"ram", &"blast"]:
			var thing: Breakable = furniture(id, &"main_street")[0]
			await arrive(thing)
			# An earlier barrel going up beside it may already have broken it.
			if thing.broken:
				thing.mend()
			await ticks(2)
			await stand(thing, 0.0, 1.0)
			match blow:
				&"shot":
					for i in 5:
						shoot(thing.global_transform * Vector3(0.1, 1.2, 1.6), thing.aim_center() + thing.global_basis.x * 0.1)
				&"melee":
					swing()
				&"bite":
					put(thing.spot + Basis(Vector3.UP, thing.yaw) * Vector3(0.9, 0.3, 2.6))
					await ticks(3)
					var zombie := walker(9100 + n.furniture.find(thing), thing.global_transform * Vector3(0, 0.1, 1.0))
					await ticks(3)
					# It is after somebody on the other side.
					zombie.player = p.player
					zombie._lure_left = 0.0  # The last one breaking was heard.
					p.player.global_position = thing.global_transform * Vector3(0, 0.05, -1.6)
					ok("%s: a zombie finds it in its way" % id, zombie._blocking_barricade() == thing, zombie._blocking_barricade())
					for i in 8:
						thing.hurt(10.0, -thing.global_basis.z)
					clear_all()
				&"ram":
					var car: CharacterBody3D = p.buggies["crossroads"]
					n._run_down(thing, thing.aim_center(), car)
				&"blast":
					n.blast(thing.aim_center() + Vector3(1, 0, 0), 4.0)
			ok("%s: breaks to a %s" % [id, blow], thing.broken and thing.broken_by == blow and thing.collision_layer == 0 and not thing._look.visible and thing._rest.visible, [thing.health, thing.broken_by])
			if blow == &"shot":
				ok("%s: pieces fly" % id, n.debris.count() >= 5, n.debris.count())
			put(town(0, 0))
			await ticks(3)
			thing.left = 0.01
			await until(func() -> bool: return not thing.broken, 3.0)
			ok("%s: and is put back" % id, not thing.broken and thing.collision_layer == 1 and thing.is_in_group("breakable"))


func _check_loose() -> void:
	var pail: Loose = furniture(&"bucket", &"main_street").filter(func(one: Loose) -> bool: return one.spot.distance_to(town(118, 106)) < 20.0)[0]
	await arrive(pail)
	await stand(pail, 0.0, 1.0)
	var was := pail.global_position
	swing()
	ok("bucket: a swing sends it off", pail.loose and not pail.freeze)
	await until(func() -> bool: return not pail.loose, 8.0)
	ok("bucket: and it comes to rest somewhere else", not pail.loose and pail.freeze and pail.global_position.distance_to(was) > 0.3, pail.global_position - was)
	ok("bucket: on the ground", absf(pail.global_position.y - was.y) < 0.6)
	was = pail.global_position
	put(n.to_local(was + Vector3(0.3, 0.3, 2.0)))
	await ticks(10)
	shoot(p.player.global_position + Vector3.UP * 1.5, pail.aim_center())
	ok("bucket: a shot knocks it on", pail.loose)
	await until(func() -> bool: return not pail.loose, 8.0)
	put(town(0, 0))
	await ticks(3)
	pail.left = 0.01
	await until(func() -> bool: return not pail.broken, 3.0)
	ok("bucket: it is put back", n.to_local(pail.global_position).distance_to(pail.spot) < 0.02 and pail.global_basis.y.y > 0.999, n.to_local(pail.global_position) - pail.spot)
	var sofa: Loose = furniture(&"sofa", &"main_street")[0]
	await arrive(sofa)
	await stand(sofa, 0.6, 1.9)
	for i in 8:
		shoot(sofa.global_transform * Vector3(0.1, 1.2, 1.4), sofa.global_transform * Vector3(-0.3 + i * 0.08, 0.5, 0.0))
	ok("sofa: shots tear it", sofa._tears.size() >= 6 and sofa._torn == 2, [sofa._tears.size(), sofa._torn, sofa.harm])
	ok("sofa: and it still stands and stops them", sofa.collision_layer == 1 and not sofa.loose and meets(sofa, Vector3(0, 0.4, 1.0), Vector3(0, 0.4, -0.2)) == sofa)
	var before := sofa.global_position
	n._run_down(sofa, sofa.aim_center(), p.buggies["crossroads"])
	ok("sofa: a vehicle shoves it out of the way", sofa.loose and sofa.collision_layer == 0)
	await until(func() -> bool: return not sofa.loose, 8.0)
	ok("sofa: it lies there and is cover again", not sofa.loose and sofa.collision_layer == 1 and sofa.global_position.distance_to(before) > 0.05, sofa.global_position - before)
	put(town(0, 0))
	await ticks(3)
	sofa.left = 0.01
	await until(func() -> bool: return not sofa.broken, 3.0)
	ok("sofa: it is put right", sofa._tears.is_empty() and n.to_local(sofa.global_position).distance_to(sofa.spot) < 0.02)
