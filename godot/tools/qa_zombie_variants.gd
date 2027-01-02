extends Node3D
## The zombie variants: who they are, what each one does, and where they turn up. Most of
## it happens on a bare floor, and the last part in the open world.
## godot --headless --path godot res://tools/qa_zombie_variants.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const SIX: Array[int] = [Variants.ARMORED, Variants.CRAWLER, Variants.LURKER, Variants.HOWLER, Variants.FLANKER, Variants.FRESH, Variants.BLOATER]
const Setting := Variants.Setting


## Someone to hunt, who only stands there and looks along -z.
class Prey extends CharacterBody3D:
	var health := 100.0

	func take_damage(amount: float) -> void:
		health -= amount


## What the dedicated server knows of a player: the last pose they sent.
class Host extends Node3D:
	var pose := {}

	func _record_for_body(_body: Node3D) -> Dictionary:
		return {"pose": pose}


var fails := 0
var stage: Host
var prey: Prey
var _next := 500


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	stage = Host.new()
	add_child(stage)
	_solid(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	prey = Prey.new()
	stage.add_child(prey)
	await ticks(3)
	await _check_bodies()
	await _check_armor()
	await _check_leg_shots()
	await _check_lurker()
	await _check_howler()
	await _check_flanker()
	await _check_fresh()
	await _check_bloater()
	await _clear()
	stage.queue_free()
	WorldStimuli.reset()
	await ticks(3)
	_check_shares()
	await _check_world()
	WorldStimuli.reset()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _solid(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	stage.add_child(body)
	return body


## Everyone gone, and the prey back in the middle.
func _clear() -> void:
	for zombie in get_tree().get_nodes_in_group("zombies"):
		zombie.free()
	WorldStimuli.reset()
	PublicWorldEvents.refresh_night_from_hour(12.0)
	prey.position = Vector3.ZERO
	prey.health = 100.0
	prey.set_meta("lamp", false)
	stage.pose = {}
	await ticks(1)


func _add(variant: int, at: Vector3, hunts := true, outfit := -1) -> CharacterBody3D:
	_next += 1
	while outfit >= 0 and Gear.outfit_for(_next) != outfit:
		_next += 1
	var zombie := CharacterBody3D.new()
	zombie.set_script(Zombie)
	zombie.arena_id = _next
	zombie.variant = variant
	zombie.kind = Zombie.Kind.RUNNER if variant == Variants.FRESH else Zombie.Kind.WALKER
	zombie.crawling = variant == Variants.CRAWLER
	zombie.start_state = Variants.first_state(variant)
	zombie.position = at
	zombie.player = prey if hunts else null
	zombie.chase_speed = float(Variants.PACE.get(variant, 2.3))
	zombie.notice_range = 26.0
	zombie.lose_range = 48.0
	zombie.home = at
	zombie.home_range = 3.0
	stage.add_child(zombie)
	return zombie


func _bone(zombie: CharacterBody3D, bone: String) -> Vector3:
	var skeleton: Skeleton3D = zombie.humanoid._dst
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


## What a level shot across the body at this height above the ground touches, or -1.
func _shot_at(zombie: CharacterBody3D, middle: Vector3, height: float) -> int:
	var to := Vector3(middle.x, zombie.global_position.y + height, middle.z)
	var from := to + zombie.global_basis.x * 4.0
	if zombie.humanoid.intersect_skin(from, to - zombie.global_basis.x).is_empty():
		return -1
	return zombie.zone_on_ray(from, (to - from).normalized(), 0.3)


# All six

func _check_bodies() -> void:
	var states := {}
	for variant in SIX:
		await _clear()
		var zombie := _add(variant, Vector3(0, 0.05, -20), false)
		await ticks(4)
		var title: String = Variants.NAMES[variant]
		var mesh: MeshInstance3D = zombie.humanoid._skin_mesh
		var size := mesh.mesh.get_aabb().size
		ok(title + " is the size of a person", size.y > 1.6 and size.y < 1.95 and mesh.global_basis.get_scale().is_equal_approx(Vector3.ONE), "%.2f m" % size.y)
		ok(title + " knows what it is", zombie.variant == variant and Variants.of(zombie.pack_state()) == variant)
		states[zombie.pack_state()] = title
		var skin: Vector3 = zombie.humanoid.tints["skin_tint"]
		ok(title + " is not green", skin.y <= maxf(skin.x, skin.z))
		match variant:
			Variants.ARMORED:
				ok("ARMORED wears a vest that stops shots", zombie.humanoid.gear.has(Gear.Part.VEST) and zombie.armor_stage[Gear.Part.VEST] == Gear.Stage.WHOLE)
			Variants.CRAWLER:
				var back := _bone(zombie, "spine_01")
				ok("CRAWLER is low, and so is what it bumps into with", zombie._hull.shape.height < 0.7 and zombie.humanoid.head_position().y < 0.7)
				ok("a shot over CRAWLER's back misses", _shot_at(zombie, back, 0.75) == -1)
				ok("a low one hits it", _shot_at(zombie, back, back.y - zombie.global_position.y) == Zombie.Zone.BODY)
			Variants.LURKER:
				var coat: Vector3 = zombie.humanoid.tints["coat_tint"]
				var usual: Vector3 = Zombie.Humanoid.tints_for(zombie.arena_id)["coat_tint"]
				ok("LURKER is dressed much darker than the rest", coat.length() < usual.length() * 0.65, "%.2f of the usual" % (coat.length() / usual.length()))
			Variants.HOWLER:
				var vest: MeshInstance3D = zombie.humanoid.gear.worn[Gear.Part.VEST]
				ok("HOWLER's work clothes are weathered and stop nothing", vest != null and float(vest.get_instance_shader_parameter("grime")) > 0.2 and zombie.armor_stage[0] == Gear.Stage.GONE)
			Variants.FLANKER:
				ok("FLANKER is a lean one, and stoops", zombie.humanoid.look in Zombie.LEAN and zombie.humanoid.sneaking)
			Variants.BLOATER:
				ok("BLOATER is slower and heavier than a walker", zombie.chase_speed <= Variants.PACE[Variants.BLOATER] + 0.01 and zombie.full_health > Zombie.MAX_HEALTH, [zombie.chase_speed, zombie.full_health])
				ok("and its gut is wider than a walker's", (zombie._hull.shape as CapsuleShape3D).radius > 0.33)
	ok("no two send the same state", states.size() == SIX.size(), states)
	await _clear()
	while not Gear.carries_pack(_next + 1):
		_next += 1
	var packed := _add(Variants.FRESH, Vector3(0, 0.05, -20), false)
	while Gear.carries_pack(_next + 1):
		_next += 1
	var bare := _add(Variants.FRESH, Vector3(3, 0.05, -20), false)
	ok("some FRESH still carry a day pack", packed.humanoid._dst.has_node("Daypack") and not bare.humanoid._dst.has_node("Daypack"))
	var bag: Mesh = packed.humanoid._dst.get_node("Daypack").get_child(0).mesh
	ok("of an ordinary size", bag.get_aabb().size.y < 0.55 and bag.get_aabb().size.x < 0.45, bag.get_aabb().size)


# Armored

func _dealt(zombie: CharacterBody3D, gun: String, zone: int, amount := 1.0) -> float:
	zombie.health = 50.0
	zombie.hit_by = gun
	zombie.take_hit(amount, zone)
	return 50.0 - zombie.health


func _check_armor() -> void:
	for outfit: int in Gear.LOOKS:
		await _clear()
		var title: String = "ARMORED " + String(Gear.TITLES[outfit])
		var sparks := func() -> int: return Zombie.FX.Pool.of(stage).thrown[Zombie.FX.Kind.SPARK]
		for gun: String in ["glock", "mpx", "ak"]:
			var zombie := _add(Variants.ARMORED, Vector3(0, 0.05, -20), false, outfit)
			var before: int = sparks.call()
			var got := _dealt(zombie, gun, Zombie.Zone.VEST)
			ok("%s: the vest takes most of a round from the %s" % [title, gun], got >= 0.29 and got <= 0.41, "%.2f of 1.00" % got)
			ok("%s: and sparks" % title, sparks.call() > before)
			zombie.free()
		for gun: String in ["svch", "bolt", "cal50", "mossberg"]:
			var zombie := _add(Variants.ARMORED, Vector3(0, 0.05, -20), false, outfit)
			var got := _dealt(zombie, gun, Zombie.Zone.VEST)
			ok("%s: the %s goes clean through, and wears the vest" % [title, gun], is_equal_approx(got, 1.0) and is_equal_approx(zombie.after_armor(1.0, Zombie.Zone.VEST), 1.0) and zombie._armor[0] < Gear.HOLDS[outfit][0])
			zombie.free()
		var zombie := _add(Variants.ARMORED, Vector3(0, 0.05, -20), false, outfit)
		var all := true
		for zone: int in [Zombie.Zone.HEAD, Zombie.Zone.HELMET, Zombie.Zone.BODY, Zombie.Zone.LEGS]:
			all = all and is_equal_approx(_dealt(zombie, "glock", zone, 0.2), 0.2 * (Zombie.FLESH_TAKES if zone == Zombie.Zone.BODY else 1.0))
		ok(title + ": head and limbs take it all, even from a pistol", all)


# Crawling

func _check_leg_shots() -> void:
	for variant: int in [Variants.PLAIN, Variants.ARMORED, Variants.HOWLER, Variants.FLANKER, Variants.FRESH]:
		await _clear()
		var title: String = Variants.NAMES[variant]
		var zombie := _add(variant, Vector3(0, 0.05, -14))
		await ticks(20)
		var stood: float = zombie.humanoid.head_position().y
		zombie.hit_by = "glock"
		zombie.take_hit(0.6, Zombie.Zone.LEGS)
		var early: bool = zombie.crawling
		var shots := 1
		while not zombie.crawling and shots < 8:
			shots += 1
			zombie.take_hit(0.6, Zombie.Zone.LEGS)
		ok(title + " goes down when its legs have had enough, and not before", not early and zombie.crawling and not zombie.dead and zombie.health > 0.0, "%d pistol rounds, %.1f health left" % [shots, zombie.health])
		ok(title + " tells the others", zombie.pack_state() & Variants.CRAWLS == Variants.CRAWLS and Variants.of(zombie.pack_state()) == variant)
		await ticks(6)
		var falling: float = zombie.humanoid.head_position().y
		await ticks(60)
		var low: float = zombie.humanoid.head_position().y
		ok(title + " drops, and does not snap", stood > 0.9 and falling > low + 0.1 and low < 0.7 and zombie._hull.shape.height < 0.7, "head %.2f, %.2f, %.2f m" % [stood, falling, low])
		for i in 180:
			if not zombie.humanoid.felled and zombie._rising <= 0.0:
				break  # It gets its arms under it first.
			await ticks(1)
		var from := zombie.global_position
		var quickest := 0.0
		for i in 120:
			await get_tree().physics_frame
			quickest = maxf(quickest, zombie.velocity.length())
		ok(title + " keeps dragging itself after its prey", zombie.global_position.z > from.z + 0.8 and quickest < 2.0, "%.1f m in 2 s" % (zombie.global_position.z - from.z))
	await _clear()
	var heavy := _add(Variants.PLAIN, Vector3(0, 0.05, -14))
	ok("one heavy shot to the leg is enough", not heavy.take_hit(4.6, Zombie.Zone.LEGS) and heavy.crawling and heavy.health > 0.0)
	var howler := _add(Variants.HOWLER, Vector3(4, 0.05, -14))
	howler._start_howl()
	howler.set_crawling()
	ok("a howl ends when the legs go", howler._howl_left <= 0.0)


# Lurkers

func _sleeper(at := Vector3(0, 0.05, -12)) -> CharacterBody3D:
	await _clear()
	var zombie := _add(Variants.LURKER, at)
	await ticks(30)
	return zombie


## Whether it wakes within a second.
func _wakes(zombie: CharacterBody3D) -> bool:
	for i in 60:
		if not zombie.asleep:
			return true
		await get_tree().physics_frame
	return not zombie.asleep


func _check_lurker() -> void:
	var zombie := await _sleeper()
	var at := zombie.global_position
	ok("a lurker lies still 12 m away", not await _wakes(zombie) and zombie.global_position.distance_to(at) < 0.02 and zombie.humanoid.head_position().y < 1.1)
	WorldStimuli.footstep(prey.position, false, false, prey)
	ok("someone walking there does not rouse it", not await _wakes(zombie))
	# The flashlight, as the game that holds it reports it.
	var side := prey.position + Vector3(0, 1.4, 0)
	for i in 40:
		WorldStimuli.beam(3, side, Vector3.RIGHT, 42.0, deg_to_rad(21.0))
		await get_tree().physics_frame
	ok("nor does a light pointed elsewhere", zombie.asleep)
	for i in 40:
		WorldStimuli.beam(3, side, zombie.aim_center() - side, 42.0, deg_to_rad(21.0))
		await get_tree().physics_frame
	ok("a light held on it does", not zombie.asleep)
	var top := 0.0
	var tallest := 0.0
	for i in 150:
		await get_tree().physics_frame
		top = maxf(top, zombie.velocity.length())
		tallest = maxf(tallest, zombie.humanoid.head_position().y)
	ok("it scrambles up and comes at a sprint", tallest > 1.1 and top > 5.0 and zombie.global_position.distance_to(prey.position) < 7.0, "%.1f m/s, %.1f m left" % [top, zombie.global_position.distance_to(prey.position)])
	zombie = await _sleeper()
	var wall := _solid(Vector3(0, 2, -6), Vector3(20, 4, 0.4))
	await ticks(2)
	for i in 40:
		WorldStimuli.beam(3, side, zombie.aim_center() - side, 42.0, deg_to_rad(21.0))
		await get_tree().physics_frame
	ok("light does not reach it through a wall", zombie.asleep)
	wall.free()
	# The same on the dedicated server, which only has the pose.
	zombie = await _sleeper()
	stage.pose = {"q": [0, 0, 0, 1]}
	ok("a pose without a light leaves it be", not await _wakes(zombie))
	stage.pose = {"q": [0, 1, 0, 0]}
	prey.set_meta("lamp", true)
	ok("so does a light behind the prey's back", not await _wakes(zombie))
	stage.pose = {"q": [0, 0, 0, 1]}
	ok("on a server the light in a player's pose wakes it", await _wakes(zombie))

	for row: Array in [["a flare 15 m away", 15.0, func(spot: Vector3) -> void: WorldStimuli.lure(8, spot, 60.0, 20.0)],
			["a rifle shot 25 m away", 25.0, func(spot: Vector3) -> void: WorldStimuli.gunshot("ak", spot, false)],
			["a horn 40 m away", 40.0, func(spot: Vector3) -> void: WorldStimuli.horn(spot)],
			["someone sprinting 6 m away", 6.0, func(spot: Vector3) -> void: WorldStimuli.footstep(spot, false, true)],
			["a howl 60 m away", 60.0, func(spot: Vector3) -> void: WorldStimuli.howl(spot, spot)]]:
		zombie = await _sleeper()
		prey.position = Vector3(0, 0, 150)
		var spot := zombie.global_position + Vector3(row[1], 0, 0)
		(row[2] as Callable).call(spot)
		var up := await _wakes(zombie)
		ok("%s wakes it" % row[0], up and zombie._lure.distance_to(spot) < 0.1)
	zombie = await _sleeper()
	WorldStimuli.gunshot("ak", zombie.global_position + Vector3(50, 0, 0), false)
	ok("a rifle shot 50 m away does not", not await _wakes(zombie))
	zombie = await _sleeper()
	zombie.take_hit(0.3, Zombie.Zone.BODY)
	ok("a hit does at once", not zombie.asleep and not zombie.dead)
	zombie = await _sleeper()
	prey.position = zombie.global_position + Vector3(0, 0, 4.0)
	ok("so does someone 4 m away", await _wakes(zombie))
	zombie = await _sleeper()
	prey.position = zombie.global_position + Vector3(0, 0, 5.2)
	var by_day := await _wakes(zombie)
	PublicWorldEvents.refresh_night_from_hour(23.0)
	ok("5.2 m is safe by day, and not at night", not by_day and await _wakes(zombie))


# Howlers

func _check_howler() -> void:
	await _clear()
	prey.position = Vector3(6, 0, 0)
	var howler := _add(Variants.HOWLER, Vector3(0, 0.05, -20))
	var near := _add(Variants.PLAIN, Vector3(-3, 0.05, -52))
	var sleeper := _add(Variants.LURKER, Vector3(3, 0.05, -54))
	var far := _add(Variants.PLAIN, Vector3(0, 0.05, -80), false)
	var beyond := _add(Variants.PLAIN, Vector3(0, 0.05, -110), false)
	var screams := 0
	var was := false
	var heard: WorldStimuli.Stimulus = null
	var hunting := false
	var highest := 0.0
	for i in 420:
		await get_tree().physics_frame
		screams += int(howler._howl_left > 0.0 and not was)
		was = howler._howl_left > 0.0
		if was:
			highest = maxf(highest, howler.humanoid._shriek())
		if heard == null and howler._howl_heard:
			heard = WorldStimuli.strongest(far.global_position)
			hunting = near.is_called() and near.called_to == prey
	ok("a howler screams at the sight of prey", screams == 1 and highest > 0.9, "%d in 7 s" % screams)
	ok("the scream is a noise of its own, and a loud one", heard != null and heard.kind == WorldStimuli.Kind.HOWL and heard.radius >= 60.0, heard.radius if heard else 0.0)
	ok("it points at the prey, not at the howler", heard != null and heard.goal.distance_to(prey.position) < 0.5)
	ok("those near it hunt, and a sleeper gets up", hunting and near._chasing and not sleeper.asleep)
	ok("one 60 m away comes to look", far.global_position.z > -78.0 and far._lure.distance_to(prey.position) < 0.5, "%.1f m closer" % (far.global_position.z + 80.0))
	ok("one 90 m away hears nothing", beyond._lure_left <= 0.0)
	ok("it has to wait before the next", howler._howl_wait > 4.0, "%.1f s" % howler._howl_wait)
	WorldStimuli.reset()
	WorldStimuli.howl(Vector3.ZERO, Vector3(5, 0, 0))
	WorldStimuli.shift(Vector3(100, 0, 0))
	ok("both of its places move with the floating origin", WorldStimuli.strongest(Vector3(100, 0, 0)).goal == Vector3(105, 0, 0))


# Flankers

func _check_flanker() -> void:
	var widest := {}
	var bitten := {}
	for variant: int in [Variants.PLAIN, Variants.FLANKER]:
		await _clear()
		var zombie := _add(variant, Vector3(0, 0.05, -18))
		var most := 0.0
		for i in 1100:
			await get_tree().physics_frame
			var out := zombie.global_position * Vector3(1, 0, 1)
			if out.length() > 2.5:
				most = maxf(most, absf(Vector3.FORWARD.signed_angle_to(out, Vector3.UP)))
			if prey.health < 100.0:
				break
		widest[variant] = rad_to_deg(most)
		bitten[variant] = prey.health < 100.0
	ok("a plain one walks down the line of sight", widest[Variants.PLAIN] < 15.0 and bitten[Variants.PLAIN], "%d degrees off" % widest[Variants.PLAIN])
	ok("a flanker leaves it, and still gets there", widest[Variants.FLANKER] > 45.0 and bitten[Variants.FLANKER], "%d degrees off" % widest[Variants.FLANKER])


# The freshly turned

func _check_fresh() -> void:
	await _clear()
	var zombie := _add(Variants.FRESH, Vector3(0, 0.05, -23))
	var sprint := 0
	var trot := 0
	var reel := 0
	var changes := 0
	var gait := -1
	for i in 600:
		await get_tree().physics_frame
		if prey.health < 100.0:
			break
		var pace := zombie.velocity.length()
		var now := 2 if pace > 6.0 else (0 if pace < 1.2 and zombie._winded_left > 0.0 else 1)
		sprint += int(now == 2)
		trot += int(now == 1)
		reel += int(now == 0)
		changes += int(gait >= 0 and now != gait)
		gait = now
	ok("a freshly turned one sprints, slows and stumbles by turns", sprint > 20 and trot > 20 and reel > 10 and changes >= 3, "%.1f s fast, %.1f s slower, %.1f s stumbling, %d changes" % [sprint / 60.0, trot / 60.0, reel / 60.0, changes])


# The swollen ones

func _check_bloater() -> void:
	await _clear()
	prey.position = Vector3(0, 0, -18.4)
	var zombie := _add(Variants.BLOATER, Vector3(0, 0.05, -20))
	await ticks(8)
	var whole: float = prey.health
	zombie.take_hit(99.0)
	await ticks(4)
	ok("a bloater bursts when it dies, and the gas reaches someone close", prey.health < whole, [whole, prey.health])
	await _clear()
	prey.position = Vector3(0, 0, -12)
	zombie = _add(Variants.BLOATER, Vector3(0, 0.05, -20))
	await ticks(4)
	whole = prey.health
	zombie.take_hit(99.0)
	await ticks(4)
	ok("and not someone who kept their distance", is_equal_approx(prey.health, whole), prey.health)


# Where they turn up

func _check_shares() -> void:
	var got := {}
	for setting: int in Setting.values():
		var seen := {}
		for i in 6000:
			var one := Variants.pick(Zombie.Kind.WALKER, setting)
			seen[one] = int(seen.get(one, 0)) + 1
		got[setting] = seen
	var share := func(setting: int, variant: int) -> float: return got[setting].get(variant, 0) / 60.0
	ok("every place has some of each", got.values().all(func(seen: Dictionary) -> bool: return seen.size() == 7), "and the plain ones")
	ok("the airfield has the most armor, then the port", share.call(Setting.MILITARY, Variants.ARMORED) > share.call(Setting.INDUSTRIAL, Variants.ARMORED) + 4.0 and share.call(Setting.INDUSTRIAL, Variants.ARMORED) > share.call(Setting.TOWN, Variants.ARMORED) + 4.0, "%d and %d in a hundred, in town %d" % [share.call(Setting.MILITARY, Variants.ARMORED), share.call(Setting.INDUSTRIAL, Variants.ARMORED), share.call(Setting.TOWN, Variants.ARMORED)])
	ok("lurkers keep to dark interiors", share.call(Setting.INTERIOR, Variants.LURKER) > 30.0 and share.call(Setting.INTERIOR, Variants.LURKER) > share.call(Setting.ROAD, Variants.LURKER) * 3.0, "%d in a hundred" % share.call(Setting.INTERIOR, Variants.LURKER))
	ok("howlers and flankers roam the town and the roads", [Setting.TOWN, Setting.ROAD].all(func(setting: int) -> bool: return share.call(setting, Variants.HOWLER) + share.call(setting, Variants.FLANKER) > share.call(Setting.MILITARY, Variants.HOWLER) + share.call(Setting.MILITARY, Variants.FLANKER) + 6.0))
	ok("the freshly turned are mostly where people lived", Variants.LOCAL_FRESH[Setting.TOWN] > Variants.LOCAL_FRESH[Setting.MILITARY] * 1.5 and Variants.LOCAL_FRESH[Setting.LODGING] > Variants.LOCAL_FRESH[Setting.INDUSTRIAL] * 1.5)
	var night := 0
	var day := 0
	for i in 12000:
		day += int(Variants.pick(Zombie.Kind.WALKER, Setting.TOWN) in [Variants.LURKER, Variants.HOWLER, Variants.FLANKER])
		night += int(Variants.pick(Zombie.Kind.WALKER, Setting.TOWN, true) in [Variants.LURKER, Variants.HOWLER, Variants.FLANKER])
	ok("the night brings more of the dangerous ones", night > day * 1.15, "%d%% and %d%%" % [day / 120, night / 120])


func _check_world() -> void:
	var world: Node3D = load("res://scenes/play.tscn").instantiate()
	add_child(world)
	await ticks(45)
	for i in world._packs.size():
		world._send_to_sleep(i)
		world._packs[i]["rest"] = 999.0
	var zone: Node3D = world.zone
	var where := func(spot: Array) -> int:
		var at := Places.stand(spot)
		return Variants.setting_of(at.x, at.z)
	ok("the map knows its places", where.call([&"airfield", -50.0, -108.0]) == Setting.MILITARY and where.call([&"main_street", 44.0, -64.0]) == Setting.TOWN and where.call([&"kelp_bay_port", 10.0, 298.0]) == Setting.INDUSTRIAL and where.call([&"main_street", 0.0, -900.0]) == Setting.ROAD)
	var hall := Places.stand([&"airfield", -68.0, -58.0])
	world.player.global_position = zone.to_global(hall + Vector3.UP * 0.3)
	await ticks(10)
	ok("a hangar is a dark interior, and the apron outside is not", Variants.setting_at(zone, hall + Vector3.UP * 0.1) == Setting.INTERIOR and Variants.setting_at(zone, Places.stand([&"airfield", -50.0, -108.0])) == Setting.MILITARY)
	var pack: Dictionary = world._packs.filter(func(one: Dictionary) -> bool: return one["at"].distance_to(Places.stand([&"airfield", -50.0, -108.0])) < 1.0)[0]
	var seen := {}
	var inside := 0
	for i in 400:
		var plan := Variants.arrival(Zombie.Kind.WALKER, zone.to_global(pack["at"]), zone, pack["at"], pack["spread"], [])
		seen[plan["variant"]] = int(seen.get(plan["variant"], 0)) + 1
		if plan["variant"] == Variants.LURKER:
			inside += int(Variants._roofed(zone, plan["at"]))
	ok("the pack by the hangars brings armor", seen.get(Variants.ARMORED, 0) > 70, seen)
	ok("and its lurkers wait in the hangars", inside > 20 and inside > seen.get(Variants.LURKER, 0) * 0.7, "%d of %d under a roof" % [inside, seen.get(Variants.LURKER, 0)])
	world.queue_free()
	await ticks(3)
