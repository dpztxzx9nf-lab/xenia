extends "res://tools/qa_melee_combat.gd"
## The sledgehammer, the katana, the spear, the shovel and the riot shield, each doing what only it
## does, played alone with real presses in the open world.
## godot --headless --path godot res://tools/qa_melee_five.tscn -- --no-signin
## Add --part=table, hammer, spear, shield, padlock, stash or finds to run one part of it.

const Shield := preload("res://scripts/riot_shield.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const FIVE: Array[String] = ["sledgehammer", "katana", "spear", "shovel", "riot_shield"]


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
	if _part("table"):
		await _check_table()
	if _part("hammer"):
		await _check_hammer()
	if _part("spear"):
		await _check_spear()
	if _part("shield"):
		await _check_shield()
	if _part("padlock"):
		await _check_padlock()
	if _part("stash"):
		await _check_stash()
	if _part("finds"):
		await _check_finds()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_table() -> void:
	for kind in FIVE:
		var made: ArrayMesh = Forge.mesh(kind)
		ok("%s has a model" % kind, made != null and made.get_faces().size() > 600, made.get_aabb().size if made else null)
		p.player.equip_weapon(kind)
		await until(func() -> bool: return p.player.humanoid._weapon == kind, 2.0)
		ok("%s can be taken in hand" % kind, p.player.weapon == kind and p.player.humanoid._weapon == kind)
		var drop: Pickup = p.loot.drop_weapon(p.loot.to_local(p.player.global_position + Vector3(6, 0, 0)), kind, 0)
		ok("%s can lie in the world" % kind, drop._model != null and drop.pickup_card().contains(String(Weapons.spec(kind)["label"])), drop.pickup_card())
		p.loot.put_away(drop)
		# The weapon never jumps from one step of a swing to the next.
		var worst := 0.0
		for side in range(-1, (Melee.of(kind)["swings"] as Array).size()):
			var before := Melee.place(kind, 0.0 if side >= 0 else Melee.COCKED, side)
			for i in range(1, 101):
				var at := i / 100.0 if side >= 0 else lerpf(Melee.COCKED, 1.0, i / 100.0)
				var now := Melee.place(kind, at, side)
				worst = maxf(worst, before.origin.distance_to(now.origin))
				before = now
		ok("%s swings without a jump" % kind, worst < 0.12, worst)
	ok("the sledgehammer is the slowest and the katana quick", Weapons.cycle_time("sledgehammer") > Weapons.cycle_time("fire_axe") and Weapons.cycle_time("katana") < Weapons.cycle_time("machete"))
	ok("the spear reaches furthest", FIVE.all(func(kind: String) -> bool: return kind == "spear" or Weapons.spec(kind)["range"] < Weapons.spec("spear")["range"] - 1.0))
	ok("the katana cuts best and clean", Zombie.Limbs.EDGES["katana"] == Zombie.Limbs.EDGES.values().max() and "katana" in Zombie.Limbs.CLEAN)


func _check_hammer() -> void:
	await field()
	p.player.equip_weapon("sledgehammer")
	await ready_again()
	var one := dummy(2.0)
	one.health = 6.0
	one.full_health = 6.0
	await tap()
	await until(func() -> bool: return one.humanoid.felled, 1.6)
	ok("a blow knocks one off its feet", one.humanoid.felled and one.health < 6.0 and not one.dead, one.health)
	ok("which others are told", one.pack_state() & Variants.FLOORED != 0)
	await ticks(35)
	var low: float = (one.humanoid.head_position() - one.global_position).y
	ok("and it lies flat", low < 0.6, low)
	var up_again := await until(func() -> bool: return not one.humanoid.felled, 3.0)
	await ticks(75)
	low = (one.humanoid.head_position() - one.global_position).y
	ok("then it gets up again", up_again and low > 1.1 and one.pack_state() & Variants.FLOORED == 0, low)
	clear_zombies()
	var big := dummy(2.2, 2)
	await ready_again()
	await tap()
	await ticks(80)
	ok("a brute stays on its feet", is_instance_valid(big) and not big.humanoid.felled)
	# A picture of one, in somebody else's game.
	var seen := dummy(3.0)
	seen.replica = true
	seen.target_position = seen.global_position
	seen.show_state(Variants.FLOORED)
	ok("another game shows it down", seen.humanoid.felled)
	seen._felled_ms -= 2000
	seen.show_state(0)
	ok("and up again", not seen.humanoid.felled)
	var n: Node = p.no_fake
	ok("there are boarded doors", not n.boarded.is_empty())
	for door: Node3D in n.boarded.slice(0, 1):
		door.mend()
		put(p.zone.to_local(door.global_transform * Vector3(0.0, 0.3, 1.1)))
		await ticks(40)
		await stand(door, 0.0, 1.1)
		await ready_again()
		var blows := 0
		while door.sealed and blows < 6:
			p.player._strike()
			blows += 1
		ok("boards go down with one blow, steel with two", blows == (2 if door.steel else 1), [door.steel, blows])
		door.mend()


func _check_spear() -> void:
	await field()
	p.player.equip_weapon("spear")
	await ready_again()
	var one := dummy(3.5)
	await tap()
	await ticks(45)
	ok("it reaches one three and a half metres off", one.health < one.full_health, one.health)
	clear_zombies()
	var at: Vector3 = p.player.global_position + Vector3(1.6, 1.25, 0.0)
	var mesh := _block(at, Vector3(0.1, 2.4, 6.0))
	one = dummy(3.0)
	await ticks(3)
	await ready_again()
	await tap()
	await ticks(45)
	ok("it goes through wire mesh", one.health < one.full_health, one.health)
	one.health = one.full_health
	p.player.equip_weapon("machete")
	await ready_again()
	p.player._strike()
	ok("a machete does not", one.health == one.full_health)
	mesh.queue_free()
	var wall := _block(at, Vector3(0.3, 2.4, 6.0))
	p.player.equip_weapon("spear")
	await ready_again()
	p.player._strike()
	ok("nor does it go through a wall", one.health == one.full_health)
	wall.queue_free()
	var door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd").new()
	door.setup(&"", {"size": Vector2(6.0, 2.4), "tint": Color.WHITE}, false)
	p.add_child(door)
	door.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), at - Vector3.UP * 1.25)
	await ticks(3)
	await ready_again()
	p.player._strike()
	ok("nor through a closed door, thin as it is", one.health == one.full_health, one.health)
	door.free()
	var part := preload("res://scripts/player_bases/base_part.gd").new()
	part.key = "w3"
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.5, 3.0, 6.0)
	part.add_child(shape)
	p.add_child(part)
	part.global_position = at
	await ticks(3)
	p.player._strike()
	ok("it goes between the panels of a base's wall", one.health < one.full_health, one.health)
	part.queue_free()


## How far the worse hand of the body is from the handle it should be closed on. A closed fist holds
## what is 0.098 m from its wrist.
func _hands_off_shield() -> float:
	var body: Node3D = p.player.humanoid
	var far := 0.0
	for hand: Array in [["hand_r", Vector3.ZERO], ["hand_l", Melee.of("riot_shield")["beside"]]]:
		far = maxf(far, absf(body._bone_pos(hand[0]).distance_to(body.gun_point(hand[1])) - Melee.FIST.length()))
	return far


func _check_shield() -> void:
	await field()
	p.player.equip_weapon("riot_shield")
	await ready_again()
	var one := dummy(1.5)
	ok("it is down until it is asked for", not p.player.is_blocking())
	p.player.camera_rig.set_first_person(false)  # Otherwise nothing poses the body.
	await ticks(50)
	ok("both hands hold it", _hands_off_shield() < 0.02, _hands_off_shield())
	Input.action_press("weapon_aim")
	await ticks(14)
	ok("aim holds it up", p.player.is_blocking() and p.player.net_state()["bl"] and p.player.humanoid._raised > 0.8 and not p.player.is_aiming())
	ok("both hands still hold it", _hands_off_shield() < 0.02, _hands_off_shield())
	var had: float = p.player.health
	var fit: float = brawl.stamina
	Shield.striker = one
	p._on_zombie_attack(p.player, 20.0)
	ok("a blow from ahead stops at it", p.player.health == had and brawl.stamina < fit - 15.0, [p.player.health, brawl.stamina])
	ok("and throws back who dealt it", one.velocity.x > 1.5, one.velocity)
	one.global_position = p.player.global_position - Vector3(1.5, 0, 0)
	p._on_zombie_attack(p.player, 20.0)
	ok("one from behind does not", p.player.health < had or p.player.world_shield < 50.0 or p.player.armor < 50.0, p.player.health)
	one.global_position = p.player.global_position + Vector3(1.5, 0, 0)
	var stood := 0
	while p.player.is_blocking() and stood < 12:
		Shield.striker = one
		p._on_zombie_attack(p.player, 20.0)
		stood += 1
	ok("the arm gives way in the end", stood in range(2, 9) and not p.player.is_blocking(), stood)
	await until(func() -> bool: return p.player.is_blocking(), 4.0)
	ok("and is ready again after a breath", p.player.is_blocking())
	Shield.striker = null
	clear_zombies()
	rested()
	var two := [dummy(1.6), dummy(1.7)]
	two[1].global_position.z += 0.8
	await tap()
	var fastest := 0.0
	for i in 40:
		await get_tree().physics_frame
		fastest = maxf(fastest, two[0].velocity.x)
	ok("a bash shoves everybody ahead", fastest > 4.0 and two.all(func(z: Node3D) -> bool: return z.health < z.full_health and not z.dead), fastest)
	await ready_again()
	rested()
	for z: Node3D in two:
		z.global_position = p.player.global_position + Vector3(1.6, 0, 0)
	await hold_smash(0.9)
	await ticks(30)
	ok("a full one knocks them down", two.any(func(z: Node3D) -> bool: return z.humanoid.felled))
	Input.action_release("weapon_aim")
	await ticks(16)
	ok("let go, it comes down", not p.player.is_blocking() and p.player.humanoid._raised < 0.1)
	clear_zombies()
	Settings.remember({"toggle_aim": true})
	Input.action_press("weapon_aim")
	await ticks(4)
	Input.action_release("weapon_aim")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(30)
	ok("with Toggle Aim it stays up, also for who asks to sprint", p.player.is_blocking() and not p.player.net_sprinting, [p.player.is_blocking(), p.player.net_sprinting])
	Input.action_release("sprint")
	Input.action_release("move_forward")
	Settings.remember({"toggle_aim": false})


func _check_stash() -> void:
	await field()
	var b: Node = p.get_node("BuriedStashes")
	var least := INF
	for one in b.stashes:
		for two in b.stashes:
			if not is_same(one, two):
				least = minf(least, (one["spot"] as Vector3).distance_to(two["spot"]))
	ok("things are buried all over the map", b.stashes.size() >= 30 and least > 40.0, [b.stashes.size(), least])
	var one: Dictionary = b.stashes[0]
	put(one["spot"] + Vector3(1.5, 0.4, 0.0))
	await until(func() -> bool: return one["node"] != null, 6.0)
	ok("one is laid out where the player comes near", one["node"] != null)
	put(one["spot"] + Vector3(1.4, 0.4, 0.0))
	p.player.owned_weapons.assign(["glock"])
	p.player.equip_weapon("glock")
	await ticks(12)
	turn_to(one["node"].global_position + Vector3.UP * 0.1)
	await ticks(6)
	ok("without a shovel it says what is missing", b.hud.offered_detail().contains("shovel"), [b.hud.offered(), b.hud.offered_detail()])
	p.player.owned_weapons.append("shovel")
	var lying: int = p.loot.loose.size()
	await ticks(6)
	ok("with one it offers to dig", b.hud.offered().contains("Dig"), b.hud.offered())
	Input.action_press("interact")
	await ticks(20)
	ok("the shovel comes to hand", p.player.weapon == "shovel")
	await until(func() -> bool: return one["taken"], 5.0)
	Input.action_release("interact")
	ok("three spits of it dig it up", one["taken"] and int(one["dug"]) == 3)
	await ticks(20)
	ok("and what was in it lies on the ground", p.loot.loose.size() > lying + 1, p.loot.loose.size() - lying)
	ok("nobody finds it full again", p.stock.is_empty(one))
	b.refill(one)
	for i in 3:
		turn_to(one["node"].global_position + Vector3.UP * 0.1)
		p.player._strike()
	ok("swings of the shovel dig too", one["taken"], one["dug"])


## Everything that is new in the places lies on open floor.
func _check_finds() -> void:
	var finds: Node = p.get_node("MeleeFinds")
	for find: Dictionary in finds.finds.filter(func(row: Dictionary) -> bool: return row["weapon"] in FIVE):
		put(find["spot"] + Vector3(0.0, 0.6, 1.0))
		await until(func() -> bool: return find["laid"], 4.0)
		var clear := false
		if find["laid"]:
			var at: Vector3 = find["pickup"].global_position + Vector3.UP * 0.7
			var free := 0
			for k in 8:
				var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.RIGHT.rotated(Vector3.UP, k * PI * 0.25) * 0.9, 1)
				ray.exclude = [p.player.get_rid()]
				free += int(p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
			clear = free >= 5
		ok("%s lies within reach at %s" % [find["weapon"], find["spot"]], find["laid"] and clear)


func _check_padlock() -> void:
	await field()
	p.player.equip_weapon("sledgehammer")
	var n: Node = p.no_fake
	var box: Searchable = null
	for one: Searchable in n.containers:
		p.stock.settle(one)
		if box == null and one.kind == Searchable.Kind.LOCKER and not one.wardrobe and not one.looted:
			box = one
	put(box.spot + Vector3(0, 0.4, 0) + Basis(Vector3.UP, box.yaw) * Vector3(0, 0, 1.2))
	await until(func() -> bool: return box.grounded, 5.0)
	if box.lock == null:
		box._lock_known = false
		for key in 40:
			if Searchable.Padlock.falls_on(key):
				box.mind_lock(key)
				break
	await stand(box, -0.1, 1.2)
	await ready_again()
	turn_to(box.lock)
	ok("a padlock is on it", box.locked())
	p.player.equip_weapon("crowbar")
	p.player._strike()
	ok("a crowbar leaves it on", box.locked())
	p.player.equip_weapon("sledgehammer")
	await ready_again()
	turn_to(box.lock)
	var wall := _block(p.player.global_position.lerp(box.lock.global_position, 0.5), Vector3(1.6, 3.4, 0.08))
	wall.look_at(Vector3(box.lock.global_position.x, wall.global_position.y, box.lock.global_position.z))
	await ticks(3)
	p.player._strike()
	ok("nor does the sledgehammer reach it through a wall", box.locked())
	wall.free()
	await ready_again()
	turn_to(box.lock)
	var lying: int = p.loot.loose.size()
	p.player._strike()
	ok("one blow of the sledgehammer opens it", box.looted and not box.locked())
	await ticks(20)
	var far: Dictionary = p.get_node(^"BuriedStashes").stashes.filter(func(one: Dictionary) -> bool: return one["node"] == null)[0]
	p.stock._show_open(far)
	var emptied: bool = far["taken"]
	p.stock._shut(far)
	ok("a stash too far off to be built is emptied and filled all the same", emptied and not far["taken"])
	ok("and what was in it is on the ground", p.loot.loose.size() > lying, p.loot.loose.size() - lying)
