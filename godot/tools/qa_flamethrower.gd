extends "res://tools/qa_melee_combat.gd"
## The flamethrower, its bottles and what it sets on fire, played alone with real presses in the open world.
## godot --headless --path godot res://tools/qa_flamethrower.tscn -- --no-signin
## Add --part=spray, burn, bottle, wood, loot, tank, sites or egg to run one part of it.


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	brawl = p.player.brawl
	await field()
	for part: String in ["spray", "burn", "bottle", "wood", "loot", "tank", "sites", "egg"]:
		if _part(part) and has_method("_check_" + part):
			await call("_check_" + part)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _armed() -> void:
	await field()
	p.player.equip_weapon("flamethrower")
	p.player._ensure_ammo("flamethrower")
	p.player._ammo["flamethrower"]["mag"] = 100
	p.player._ammo["flamethrower"]["reserve"] = 3
	await until(func() -> bool: return p.player._raise_left <= 0.0 and p.player.humanoid._weapon == "flamethrower", 3.0)
	await ticks(10)


func _gas() -> float:
	return float(p.player._ammo["flamethrower"]["mag"])


func _check_spray() -> void:
	await _armed()
	var near := dummy(4.0)
	var far := dummy(12.0)
	var behind := dummy(-3.0)
	near.health = 50.0
	attack(true)
	await ticks(60)
	ok("it burns gas", _gas() < 82.0 and _gas() > 70.0, _gas())
	ok("the jet is there and says so", p.player.spraying() and p.player.net_state()["fs"] == true and p.player._flamer._stream.is_live())
	ok("one in front catches fire", BurningInfected.is_alight(near) and near.health < 50.0, near.health)
	ok("one too far and one behind do not", not BurningInfected.is_alight(far) and not BurningInfected.is_alight(behind))
	ok("it is loud", WorldStimuli._sounds.any(func(each: Variant) -> bool: return each.radius >= 50.0))
	attack(false)
	await ticks(5)
	ok("it stops with the trigger", not p.player.spraying())
	var left := _gas()
	await ticks(30)
	ok("and burns no more gas", _gas() == left)
	attack(true)
	await until(func() -> bool: return _gas() <= 0.0, 6.0)
	await ticks(3)
	ok("an empty bottle ends it", not p.player.spraying() and _gas() <= 0.0)
	attack(false)
	await until(func() -> bool: return not p.player._flamer._stream.is_live(), 2.0)
	ok("nothing of it stays in the air", not p.player._flamer._stream._outer.visible)
	ok("the ground caught", p.get_node("FireGrid").fires.active_cells().size() > 0)


func _check_burn() -> void:
	await _armed()
	var one := dummy(3.0)
	one._stunned = 0.0
	one.health = 9.0
	one._hit_cd = 0.0
	one.notice_range = 40.0
	var from: float = p.player.health
	attack(true)
	await ticks(20)
	attack(false)
	ok("a short touch is enough", BurningInfected.is_alight(one))
	ok("it panics", one.panics())
	var was: Vector3 = one.global_position
	var went := 0.0
	for i in 120:
		await ticks(1)
		went += one.global_position.distance_to(was)
		was = one.global_position
	ok("it runs about", went > 4.0, went)
	ok("and does not bite", p.player.health >= from - 0.01, p.player.health)
	var told: Array = one.pack_state() if one.pack_state() is Array else [one.pack_state()]
	ok("the others are told", (int(told[0]) & Variants.BURNS) != 0, told)
	ok("the fire hurts it", one.health < 8.4, one.health)
	await until(func() -> bool: return not is_instance_valid(one) or one.dead or not BurningInfected.is_alight(one), 8.0)
	ok("it burns out", not is_instance_valid(one) or one.dead or not BurningInfected.is_alight(one))
	clear_zombies()
	await ticks(5)
	# In a crowd it jumps over.
	var crowd: Array[CharacterBody3D] = []
	for i in 6:
		var each := dummy(6.0 + 0.7 * (i % 3))
		each.global_position.z += 0.8 * (i / 3)
		each._stunned = 9.0
		each.health = 30.0
		crowd.append(each)
	BurningInfected.set_alight(crowd[0], 6.0)
	await until(func() -> bool: return crowd.filter(BurningInfected.is_alight).size() >= 3, 6.0)
	ok("it spreads to those beside it", crowd.filter(BurningInfected.is_alight).size() >= 3, crowd.filter(BurningInfected.is_alight).size())
	# One that dies of it leaves the world's books in order.
	crowd[0].health = 0.1
	BurningInfected.set_alight(crowd[0], 3.0)
	await until(func() -> bool: return not is_instance_valid(crowd[0]) or crowd[0].dead, 3.0)
	ok("one that burns to death is taken off the list", p._zombies.values().all(func(each: Variant) -> bool: return is_instance_valid(each) and not each.dead))
	clear_zombies()
	await ticks(5)
	# Not through a wall.
	var one_side := dummy(6.0)
	var other_side := dummy(7.1)
	for each: CharacterBody3D in [one_side, other_side]:
		each._stunned = 9.0
		each.health = 30.0
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.12, 2.4, 6.0)
	wall.add_child(shape)
	p.add_child(wall)
	wall.global_position = (one_side.global_position + other_side.global_position) * 0.5 + Vector3.UP * 1.2
	await ticks(3)
	var fire: BurningInfected = BurningInfected._here
	ok("a wall keeps it from the next room", fire._walled(one_side, other_side))
	wall.free()
	await ticks(3)
	ok("and nothing else does", not fire._walled(one_side, other_side))
	# A mode without one, such as the gym, gets it with the first flame.
	fire.free()
	attack(true)
	await ticks(20)
	attack(false)
	ok("every mode has burning infected", is_instance_valid(BurningInfected._here) and BurningInfected.is_alight(one_side), is_instance_valid(BurningInfected._here))


func _check_bottle() -> void:
	await _armed()
	p.player._ammo["flamethrower"]["mag"] = 12.0
	p.player._start_reload()
	ok("a bottle can be changed", p.player._reloading and p.player.reload_time() > 2.0, p.player.reload_time())
	attack(true)
	await ticks(40)
	ok("no fire meanwhile", not p.player.spraying())
	attack(false)
	await until(func() -> bool: return not p.player._reloading, 6.0)
	ok("a whole one is on, and one less is carried", _gas() == float(p.player.mag_capacity("flamethrower")) and int(p.player._ammo["flamethrower"]["reserve"]) == 2, p.player._ammo["flamethrower"])
	var got: Dictionary = p.player.add_ammo()
	ok("a box of ammo holds two bottles", got["amount"] == 2, got)


func _check_wood() -> void:
	await _armed()
	for kind: String in ["wood", "metal"]:
		await field()
		p.player._ammo["flamethrower"]["mag"] = 100
		var wall: Node3D = p.forts.qa_place(kind, p.player.global_position + Vector3(3.0, 0.0, 0.0), PI * 0.5)
		p.forts._leave()  # The building that qa_place leaves on.
		await ticks(10)
		p.player.camera_rig.pitch = -0.22
		await ticks(4)
		var had := float(wall.get("hp"))
		attack(true)
		await ticks(100)
		attack(false)
		await ticks(120)
		var now := float(wall.get("hp")) if is_instance_valid(wall) else 0.0
		if kind == "wood":
			ok("a barricade of your own that is wood burns", now < had - 1.0, [had, now])
		else:
			ok("one of metal does not", now >= had - 0.5, [had, now])
		if is_instance_valid(wall):
			p.forts._forget(int(wall.get("fort_id")))


## Two bottles on the ground, with and without the thing that burns them.
func _check_loot() -> void:
	await _armed()
	var lie := func(count: int) -> Node3D:
		return preload("res://scripts/world_gen/loot_spill.gd").put(p, ["propane", count], p.player.global_position + Vector3.UP, p.player.global_position + Vector3(0.6, 0, 0))
	p.player._ammo["flamethrower"]["reserve"] = 0
	ok("two bottles go to the flamethrower", p.loot.take(lie.call(2)) and p.player._ammo["flamethrower"]["reserve"] == 2)
	p.player._ammo["flamethrower"]["reserve"] = SkillTrees.most_reserve("flamethrower")
	var pack: Object = p.logistics.pack
	var count := func() -> int:
		var all := 0
		for item: Dictionary in pack.slots:
			if item.get("id") == "ammo" and item.get("weapon") == "flamethrower":
				all += int(item["n"])
		return all
	ok("what it has no room for goes in the backpack", p.loot.take(lie.call(2)) and count.call() == 2, count.call())
	p.player.owned_weapons.erase("flamethrower")
	p.player.equip_weapon("m4")
	ok("so do they without a flamethrower", p.loot.take(lie.call(1)) and count.call() == 3, count.call())
	var before: int = p.player._ammo["m4"]["reserve"]
	ok("and they are no rounds for another gun", p.player._ammo["m4"]["reserve"] == before)
	var found := 0
	var dice := RandomNumberGenerator.new()
	for i in 200:
		for row: Array in preload("res://scripts/world_gen/poi_interiors/interior_loot.gd").roll(&"tool_chest", dice):
			found += int(row[0] == "propane")
	ok("tool chests in garages have them", found > 40 and found < 130, found)


func _check_tank() -> void:
	await field()
	var all: Node = p.propane
	ok("tanks and racks stand all over the map", all.tanks.size() >= 25 and all.stands.size() >= 20, [all.tanks.size(), all.stands.size()])
	var one: Node3D = all._add_tank(p.zone.to_local(p.player.global_position + Vector3(0, 0, -1.3)), 0.0, false)
	await until(func() -> bool: return one.grounded, 4.0)
	turn_to(one.aim_center())
	await ticks(6)
	ok("it can be carried", all.offered().contains("Carry Propane Tank"), all.offered())
	await press_use()
	await ticks(12)
	ok("both hands are full of it", all.carrying() and p.player.hands_full and p.player.weapon == "" and p.player.humanoid.burden.is_valid())
	var st := {}
	p._add_to_state(st)
	ok("the others hear of it", st.get("pt") == 1)
	await press_use()
	await ticks(12)
	var down: Array = all.tanks.filter(func(t: Node3D) -> bool: return not t.home)
	ok("and set down again it stands in front", not all.carrying() and down.size() == 1 and down[0].grounded and down[0].global_position.distance_to(p.player.global_position) < 1.2 and p.player.weapon != "")
	# Slantwise against a wall.
	all._drop(down[0])
	var wall := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	(slab.shape as BoxShape3D).size = Vector3(0.2, 3.0, 8.0)
	wall.add_child(slab)
	p.add_child(wall)
	wall.global_position = p.player.global_position - p.player.global_basis.z.slide(Vector3.UP).normalized().rotated(Vector3.UP, deg_to_rad(65)) * 0.45
	wall.global_rotation.y = p.player.global_rotation.y + deg_to_rad(65) + PI * 0.5
	await ticks(3)
	var can := CylinderShape3D.new()
	can.radius = 0.15
	can.height = 0.3
	var room := Transform3D(Basis.IDENTITY, all._room_ahead() + Vector3.UP * 0.6)
	ok("one set down beside a wall does not stand in it", _hits(p.get_world_3d().direct_space_state, can, room, p.player) == [], room.origin.distance_to(p.player.global_position))
	wall.free()
	down = [all._add_tank(p.zone.to_local(p.player.global_position + Vector3(0, 0, -1.0)), 0.0, false)]
	await until(func() -> bool: return down[0].grounded, 4.0)
	# At home.
	var bases: Node = p.player_bases
	bases._planted = false
	var spot: Vector3 = p.zone.to_local(p.player.global_position)
	bases._at = spot
	bases._planted = true
	turn_to(down[0].aim_center())
	await ticks(6)
	ok("in a base it can be emptied into bottles", all.offered().contains("Fill 8"), all.offered())
	var lying: int = p.loot.loose.size()
	Input.action_press("interact")
	await until(func() -> bool: return down[0].spent, 5.0)
	Input.action_release("interact")
	await ticks(10)
	var bottles := 0
	for pickup: Node3D in p.loot.loose.slice(lying):
		bottles += pickup.count if pickup.which == "flamethrower" else 0
	ok("eight of them stand round it", down[0].spent and bottles == 8, bottles)
	ok("the empty one is no danger any more", not down[0].is_in_group("barrels"))
	bases._planted = false
	for pickup: Node3D in p.loot.loose.slice(lying):
		p.loot.put_away(pickup)
	# Shot.
	all._drop(down[0])
	var full: Node3D = all._add_tank(p.zone.to_local(p.player.global_position + Vector3(0, 0, -9)), 0.0, false)
	var next: Node3D = all._add_tank(p.zone.to_local(p.player.global_position + Vector3(2, 0, -11)), 0.0, false)
	await until(func() -> bool: return full.grounded and next.grounded, 4.0)
	var victim := dummy(0.0)
	victim.global_position = full.global_position + Vector3(1.4, 0.05, 0)
	turn_to(full.aim_center())
	p.player._hurt_combat_target(full, 1.0)
	ok("one round makes it hiss", full.leaking > 0.0 and not full.dead)
	p.player._hurt_combat_target(full, 1.0)
	await ticks(40)
	ok("two blow it up, and the one beside it", full.dead and next.dead and full.gone)
	ok("and whoever stands by it", victim.dead or victim.health < 0.5, victim.health)
	# What others do.
	var here: Vector3 = p.zone.to_local(p.player.global_position + Vector3(3, 0, 0))
	all.hear(here, Desk.ON, false)
	var theirs: Node3D = all._tank_at(here)
	ok("one that a friend set down stands here too", theirs != null and theirs.grounded)
	all.hear(here, Desk.State.WHOLE, false)
	ok("and is gone when they take it", all._tank_at(here) == null)
	all.hear(here, Desk.ON, false)
	all.hear(here, Desk.State.BROKEN, true)
	var burst: Node3D = all._tank_at(here)
	burst.age = 41.0
	all._grow_old(burst)
	ok("one of theirs that blew up is cleared away", burst not in all.tanks)
	var belongs: Node3D = all.tanks[0]
	# On the open side, not in the wall that it stands by.
	var rack: Dictionary = all.stands.filter(func(each: Dictionary) -> bool: return each["spot"].distance_to(belongs.spot) < 2.0)[0]
	put(belongs.spot + Basis(Vector3.UP, rack["yaw"]) * Vector3(0, 0.6, 1.4))
	await until(func() -> bool: return belongs.grounded, 6.0)
	all.hear(belongs.position, Desk.OFF, true)
	ok("one that a friend carried off is gone", belongs.gone and not belongs._whole.visible)
	all.hear(belongs.position, Desk.State.WHOLE, true)
	ok("and comes back when the server says so", not belongs.gone and belongs._whole.visible)
	all.hear(belongs.position, Desk.ON, true)
	ok("one that a friend emptied stays, empty", not belongs.gone and belongs._whole.visible and belongs.spent)
	belongs.light(0.1)
	ok("and nothing sets an empty one off", belongs.fuse < 0.0)
	all.hear(belongs.position, Desk.State.WHOLE, true)
	var said: Array = []
	var was: Callable = p.props.told
	p.props.told = func(tank: Node3D, kind: int, state: int) -> void: said.append([tank, kind, state])
	all.fill(belongs)
	all.pick_up(belongs)
	await ticks(30)
	p.props.told = was
	ok("filling from it and carrying it off are told apart", said.map(func(row: Array) -> int: return row[2]) == [Desk.ON, Desk.OFF], said)
	all.put_down()
	all.hear(belongs.position, Desk.State.WHOLE, true)
	all.hear(belongs.position, Desk.State.BROKEN, true)
	ok("one that blew up before is gone without a sound", belongs.dead and belongs.gone and not belongs._soot.visible)


const Desk := preload("res://scripts/coop/prop_desk.gd")


func press_use() -> void:
	Input.action_press("interact")
	await ticks(3)
	Input.action_release("interact")
	await ticks(3)


## Every one of them stands on the ground, in nothing else, and can be walked up to.
func _check_sites() -> void:
	var all: Node = p.propane
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var _shard := 0
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--quarter="):
			_shard = int(word.get_slice("=", 1))
	for one: Dictionary in all.stands:
		if _shard > 0 and all.stands.find(one) % 4 != _shard - 1:
			continue
		put(one["spot"] + Basis(Vector3.UP, one["yaw"]) * Vector3(0, 0.5, 1.5))
		await until(func() -> bool: return one["node"] != null and p.zone.is_solid(one["spot"].x, one["spot"].z), 8.0)
		await ticks(4)
		if one["node"] == null:
			ok("%s stands at %s" % [one["what"], one["spot"]], false)
			continue
		var node: Node3D = one["node"]
		var box := BoxShape3D.new()
		var size: Vector3 = all.SIZES[one["what"]]
		box.size = size - Vector3(0.1, 0.3, 0.1)
		ok("%s %s is in nothing" % [one["what"], one["spot"]], _hits(space, box, node.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.12, 0)), node) == [], _hits(space, box, node.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.12, 0)), node))
		var front := BoxShape3D.new()
		front.size = Vector3(0.8, 1.2, 0.8)
		var way: Array = _hits(space, front, node.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0.95)), node)
		ok("%s %s can be walked up to" % [one["what"], one["spot"]], way == [], way)
		for tank: Node3D in all.tanks:
			if tank.spot.distance_to(one["spot"]) < 3.0:
				await until(func() -> bool: return tank.grounded, 4.0)
				var can := CylinderShape3D.new()
				can.radius = 0.13
				can.height = 0.3
				var met: Array = _hits(space, can, tank.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0)), tank)
				ok("  its tank is in nothing and level with it", tank.grounded and met == [] and absf(tank.global_position.y - node.global_position.y) < 0.25, [met, tank.global_position.y - node.global_position.y])


func _hits(space: PhysicsDirectSpaceState3D, shape: Shape3D, at: Transform3D, own: CollisionObject3D) -> Array:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = at
	query.collision_mask = 1
	query.exclude = [own.get_rid(), p.player.get_rid()]
	return space.intersect_shape(query, 6).map(func(hit: Dictionary) -> String: return str(hit["collider"].get_path()).right(60))


## The case in the pod station that says it is none.
func _check_egg() -> void:
	var all: Node = p.propane
	var one: Dictionary = all.stands.filter(func(each: Dictionary) -> bool: return each["what"] == &"case")[0]
	put(one["spot"] + Basis(Vector3.UP, one["yaw"]) * Vector3(0, 0.3, 1.4))
	await until(func() -> bool: return one["node"] != null, 8.0)
	ok("it stands in the station, on the platform", one["node"] != null and absf(one["node"].position.y - one["spot"].y) < 0.1)
	if one["node"] == null:
		return
	turn_to(one["node"].global_position + Vector3.UP * 0.3)
	await ticks(8)
	ok("it says that it is none", all.offered().contains("Not a Flamethrower"), all.offered())
	var lying: int = p.loot.loose.size()
	await press_use()
	await ticks(20)
	var out: Array = p.loot.loose.slice(lying)
	ok("and out comes one, with bottles", one["looted"] and out.any(func(each: Node3D) -> bool: return each.weapon == "flamethrower") and out.any(func(each: Node3D) -> bool: return each.which == "flamethrower"), out.size())
