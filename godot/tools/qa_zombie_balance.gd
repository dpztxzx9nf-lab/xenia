extends Node3D
## Zombies that are hit and stay alive: they catch themselves or go down, fall by physics, get up from
## where they came to lie, knock over those behind them, and take more than they used to.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_zombie_balance.tscn

const Zombie := preload("res://scripts/zombie.gd")
const Balance := preload("res://scripts/zombie_balance.gd")
const Ragdoll := preload("res://scripts/zombie_ragdoll.gd")
const Variants := preload("res://scripts/zombie_variants.gd")

# Somebody to take hold of.
class Prey extends CharacterBody3D:
	var health := 500.0
	var felt := 0
	var bites := 0
	func gripped(_by: Node3D) -> void:
		felt += 1
	func take_damage(amount: float) -> void:
		health -= amount
		bites += 1

# Speaks up once everybody has posed for this frame.
class Last extends Node:
	signal posed
	func _ready() -> void:
		process_priority = 1000
	func _process(_delta: float) -> void:
		posed.emit()

var _last := Last.new()
var passed := 0
var failed := 0
var _next := 900


func ok(what: String, good: bool, note: Variant = "") -> void:
	passed += int(good)
	failed += int(not good)
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await _last.posed


func _ready() -> void:
	seed(11)
	add_child(_last)
	var ground := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	hull.shape = WorldBoundaryShape3D.new()
	ground.add_child(hull)
	add_child(ground)
	WorldStimuli.reset()
	_check_sums()
	await _check_stagger()
	await _check_falls()
	await _check_legs()
	await _check_row()
	await _check_dying()
	await _check_copies()
	await _check_toughness()
	await _check_pile()
	await _check_crowd()
	await _check_grabs()
	print("ZOMBIE BALANCE: %d passed, %d failed, %d checks" % [passed, failed, passed + failed])
	get_tree().quit(1 if failed > 0 or passed == 0 else 0)


func _add(at := Vector3.ZERO, kind := 0, copy := false, number := -1) -> CharacterBody3D:
	_next += 1
	var one := CharacterBody3D.new()
	one.set_script(Zombie)
	one.arena_id = number if number >= 0 else _next
	one.kind = kind
	one.born_as = 0
	one.replica = copy
	one.position = at
	one.target_position = at
	one.home_range = 0.01
	add_child(one)
	one.health = 60.0
	one.full_health = 60.0
	return one


func _hit(one: CharacterBody3D, gun: String, amount: float, zone := 0, from := Vector3(0, 0, -8)) -> bool:
	one.hit_by = gun
	one.hit_from = one.global_position + from
	return one.take_hit(amount, zone)


# Where a bone is drawn.
func _seen(one: CharacterBody3D, bone: String) -> Vector3:
	var rig: Skeleton3D = one.humanoid._dst
	return rig.get_global_transform_interpolated() * rig.get_bone_global_pose(rig.find_bone(bone)).origin


func _clear() -> void:
	for child in get_children():
		if child is Zombie:
			child.free()
	await ticks(1)


func _after(pushes: int, each: float, apart: float) -> Array:
	var b := Balance.new()
	var given := 0
	var went := 0.0
	var time := 0.0
	while time < 6.0:
		if given < pushes and time >= given * apart - 0.0001:
			b.push(Vector3.BACK * each)
			given += 1
		if b.tick(1.0 / 60.0):
			return ["falls", time]
		went += b.step_speed().length() / 60.0
		time += 1.0 / 60.0
		if given == pushes and b.is_still():
			return ["stands", time, went]
	return ["never rests", time]


func _check_sums() -> void:
	ok("a nudge is held by the ankles", _after(1, 0.25, 0.0)[0] == "stands" and _after(1, 0.25, 0.0)[2] == 0.0)
	var one := _after(1, 0.5, 0.0)
	ok("a rifle round costs it a step", one[0] == "stands" and one[2] > 0.1 and one[2] < 0.5, one)
	ok("several slow ones cost it a step each", _after(5, 0.5, 0.5)[0] == "stands")
	ok("the same ones fast bring it down", _after(5, 0.5, 0.1)[0] == "falls", _after(5, 0.5, 0.1))
	ok("a close blast brings it down at once", _after(1, 2.2, 0.0)[0] == "falls")
	var coarse := Balance.new()
	coarse.push(Vector3.BACK * 2.2)
	ok("also when time comes in large pieces", coarse.tick(1.0))


func _check_stagger() -> void:
	var one := _add()
	await ticks(20)
	var from := one.global_position
	_hit(one, "ak", 1.05)
	var lean := 0.0
	var back := 0.0
	for i in 40:
		await ticks(1)
		lean = maxf(lean, one.humanoid.off_feet.length())
		back = maxf(back, (one.global_position - from).z)
	ok("a rifle round drives it back, and it leans", back > 0.1 and back < 1.2 and lean > 0.05 and not one.humanoid.felled, "%.2f m, %.2f" % [back, lean])
	await ticks(120)
	ok("and it stands still again", one.balance.is_still() and one.humanoid.off_feet == Vector2.ZERO)
	await _clear()
	var brute := _add(Vector3.ZERO, Zombie.Kind.BRUTE)
	await ticks(10)
	for i in 4:
		_hit(brute, "mossberg", 4.2)
		await ticks(20)
	ok("a brute is not felled by a shotgun", not brute.humanoid.felled)
	await _clear()


func _check_falls() -> void:
	var times: Array[float] = []
	var rests: Array = []
	for way: Vector3 in [Vector3(0, 0, -8), Vector3(0, 0, 8), Vector3(8, 0, 0), Vector3(-6, 0, -6)]:
		var one := _add()
		await ticks(20)
		one.rotation.y = 0.0
		_hit(one, "mossberg", 4.2, 0, way)
		await ticks(12)
		ok("a close shotgun blast takes it off its feet", one.humanoid.felled and one.humanoid.is_falling() and not one.dead)
		ok("others are told", one.pack_state() & Variants.FLOORED != 0)
		var low := INF
		var far := 0.0
		var jump := 0.0
		var was: Vector3 = _seen(one, "pelvis")
		var head_was: Vector3 = _seen(one, "Head")
		var head_jump := 0.0
		var up_at := -1.0
		for i in 360:
			await ticks(1)
			var hips: Vector3 = _seen(one, "pelvis")
			var head: Vector3 = _seen(one, "Head")
			low = minf(low, hips.y)
			jump = maxf(jump, hips.distance_to(was))
			head_jump = maxf(head_jump, head.distance_to(head_was))
			was = hips
			head_was = head
			far = maxf(far, (hips - one.global_position).slide(Vector3.UP).length())
			if up_at < 0.0 and not one.humanoid.felled and one._rising <= 0.0:
				up_at = i / 60.0
				break
		times.append(up_at)
		ok("it lies on the ground, not in it", low > 0.03 and low < 0.35, "%.2f m" % low)
		ok("no part of it jumps", jump < 0.16 and head_jump < 0.32, "hips %.2f, head %.2f m in a frame" % [jump, head_jump])
		ok("and it stays with its body", far < 0.6, "%.2f m" % far)
		ok("it gets up again", up_at > 0.5 and one.humanoid.head_position().y > 1.0, "after %.1f s, head at %.2f m" % [up_at, one.humanoid.head_position().y])
		await ticks(30)
		ok("upright, where it is", one.humanoid.transform.is_equal_approx(Transform3D.IDENTITY) and one.pack_state() & Variants.FLOORED == 0)
		await _clear()
	# Killed on the ground.
	var one := _add()
	await ticks(20)
	_hit(one, "mossberg", 4.2)
	await ticks(50)
	var bodies := Ragdoll.active_count()
	one.health = 0.5
	_hit(one, "ak", 2.1, Zombie.Zone.HEAD)
	await ticks(2)
	ok("one that lies there can be finished, as the same body", one.dead and Ragdoll.active_count() == bodies and not one.humanoid._ragdoll.is_alive())
	await ticks(240)
	ok("and comes to rest", one.humanoid.is_ragdoll_settled())
	await _clear()
	# Killed while it gets up.
	one = _add()
	await ticks(20)
	_hit(one, "mossberg", 4.2)
	await ticks(20)
	one._get_up()
	await ticks(15)
	one.health = 0.5
	_hit(one, "ak", 1.05)
	await ticks(4)
	ok("so can one that is getting up", one.dead and one.humanoid.has_ragdoll())
	await _clear()
	# More than physics is meant to carry at once.
	var many: Array = []
	for i in 20:
		many.append(_add(Vector3(i * 3.0, 0, 0)))
	await ticks(5)
	for each: CharacterBody3D in many:
		_hit(each, "mossberg", 4.2)
	await ticks(14)
	ok("twenty at once all go down, and not all by physics", many.all(func(z: CharacterBody3D) -> bool: return z.humanoid.felled) and Ragdoll.active_count() <= 14, Ragdoll.active_count())
	await ticks(330)
	ok("and get up", many.all(func(z: CharacterBody3D) -> bool: return not z.humanoid.felled and z.humanoid.head_position().y > 0.9), many.filter(func(z: CharacterBody3D) -> bool: return z.humanoid.felled).size())
	await _clear()


func _check_legs() -> void:
	var one := _add(Vector3.ZERO, Zombie.Kind.RUNNER)
	await ticks(10)
	var prey := Node3D.new()
	add_child(prey)
	prey.position = Vector3(0, 0, -60)
	one.player = prey
	one.arena_speed = 4.9
	await ticks(60)
	ok("it runs", one.velocity.length() > 4.0, one.velocity.length())
	_hit(one, "ak", 1.05, Zombie.Zone.LEGS)
	await ticks(25)
	ok("a runner shot in the leg goes over it", one.humanoid.felled and one.humanoid.is_falling())
	await ticks(200)
	ok("and comes on", not one.humanoid.felled and not one.crawling and one.velocity.length() > 2.0, one.velocity.length())
	await ticks(30)
	one._leg_damage = 40.0
	_hit(one, "ak", 1.05, Zombie.Zone.LEGS)
	await ticks(6)
	ok("a ruined leg throws it down at a run", one.crawling and one.humanoid.is_falling())
	await ticks(150)
	ok("and it crawls on from there", one.crawling and not one.humanoid.felled and one.velocity.length() > 0.4 and one.humanoid.head_position().y < 0.9, [one.velocity.length(), one.humanoid.head_position().y])
	prey.queue_free()
	await _clear()


func _check_row() -> void:
	var front := _add()
	var behind := _add(Vector3(0.1, 0, 0.75))
	var beside := _add(Vector3(1.3, 0, 0))
	await ticks(10)
	_hit(front, "mossberg", 4.2)
	var shaken := 0.0
	var calm := 0.0
	for i in 40:
		await ticks(1)
		shaken = maxf(shaken, maxf(behind.balance.strain(), float(behind.humanoid.felled)))
		calm = maxf(calm, beside.balance.strain())
	ok("one thrown back takes the one behind it along", shaken > 0.3, shaken)
	ok("and not the one beside it", calm == 0.0, calm)
	await _clear()


func _check_dying() -> void:
	var rose := 0
	var fell := 0
	for i in 60:
		var one := _add(Vector3(i % 10 * 4.0, 0, i / 10 * 4.0), 0, false, 5000 + i)
		one.health = 0.5
		one.full_health = 3.0
		if _hit(one, "ak", 1.05):
			fell += 1
		elif one.health > 0.0 and one.pack_state() & Variants.PLAYS_DEAD:
			rose += 1
			ok("one of them is only down for now", not one.dead and one.humanoid.felled) if rose == 1 else null
	ok("about one in five was not done", rose >= 5 and rose <= 20 and rose + fell == 60, rose)
	await ticks(60 * 7)
	var up := get_children().filter(func(z: Node) -> bool: return z is Zombie and not z.dead and not z.humanoid.felled)
	ok("those get up again", up.size() == rose, [up.size(), rose])
	var heir := _add(Vector3(0, 0, 90))
	heir.show_state(up[0].pack_state(), true)
	heir.health = 0.5
	ok("and whoever takes one over knows that it was down", not heir.humanoid.felled and _hit(heir, "ak", 1.05))
	var again := up.all(func(z: CharacterBody3D) -> bool:
		z.health = 0.5
		return _hit(z, "ak", 1.05))
	ok("but only once", again)
	await _clear()
	var finished := true
	for i in 40:
		var one := _add(Vector3(i * 3.0, 0, 0), 0, false, 5000 + i)
		one.health = 1.5
		one.full_health = 3.0
		finished = finished and _hit(one, "ak", 2.1, Zombie.Zone.HEAD)
	ok("a headshot always ends it", finished)
	await _clear()


func _check_copies() -> void:
	var one := _add(Vector3.ZERO, 0, true)
	await ticks(10)
	one.hit_from = Vector3(0, 0, -8)
	one.show_state(Variants.FLOORED)
	ok("another game sees it fall by physics", one.humanoid.is_falling())
	one.target_position = Vector3(0, 0, 1.6)
	await ticks(80)
	var off: float = (one.humanoid.hips_position() - one.target_position).slide(Vector3.UP).length()
	ok("close to where the one that runs it has it", off < 0.9, "%.2f m" % off)
	await _wait_ms(260)
	one.show_state(0)
	await ticks(1)
	var was: Vector3 = _seen(one, "pelvis")
	var jump := 0.0
	for i in 90:
		await ticks(1)
		jump = maxf(jump, _seen(one, "pelvis").distance_to(was))
		was = _seen(one, "pelvis")
	ok("gets up without a jump", jump < 0.12 and one.humanoid.head_position().y > 1.0, "%.2f m" % jump)
	ok("and ends up in the same place", one.humanoid.transform.is_equal_approx(Transform3D.IDENTITY) and one.global_position.distance_to(one.target_position) < 0.05)
	one.hit_by = "ak"
	one.show_hit(Zombie.Zone.BODY)
	await ticks(4)
	ok("a shot of one's own shows before anybody answers", one.balance.strain() > 0.05)
	one.show_state(Variants.FLOORED)
	one.show_state(Variants.FLOORED | 1)
	await ticks(40)
	await _wait_ms(260)
	one.show_state(1)
	await ticks(40)
	ok("one that lost its legs crawls on from where it fell", one.humanoid.crawling and not one.humanoid.is_falling() and one.humanoid.head_position().y < 0.9)
	await _clear()


func _check_pile() -> void:
	# Five die on the same spot, one after the other.
	seed(4)
	var dead: Array = []
	for i in 5:
		var one := _add(Vector3(0.05 * i, 0, 0.1 * i))
		one._spent = true
		await ticks(5)
		one.health = 0.5
		_hit(one, "ak", 2.1, Zombie.Zone.HEAD)
		dead.append(one)
		await ticks(100)
		for lies: CharacterBody3D in dead:
			lies._die_t = 7.0  # For as long as it takes.
	var heights := dead.map(func(z: CharacterBody3D) -> float: return z.lies_at().y)
	ok("the dead lie on each other", heights.max() > heights.min() + 0.06 and heights.max() < 0.9, heights)
	var lumps := dead.filter(func(z: CharacterBody3D) -> bool: return is_instance_valid(z.humanoid._ragdoll) and is_instance_valid(z.humanoid._ragdoll._lump)).size()
	ok("also once they have come to rest", lumps > 0, lumps)
	# A blast takes the lowest away. Nobody stays up in the air.
	var resting := func(z: CharacterBody3D) -> bool: return not z.humanoid._ragdoll.is_simulating()
	await ticks(200)
	dead.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool: return a.lies_at().y < b.lies_at().y)
	var here: Vector3 = dead[0].lies_at()
	var above := dead.filter(func(z: CharacterBody3D) -> bool: return resting.call(z) and z.lies_at().y > here.y + 0.03 and z.lies_at().distance_to(here) < 1.15)
	dead[0].thrown_by_blast(here + Vector3(0.4, 0, 0), 0.01, 0.0)
	ok("those that lose what they lie on come down", above.size() > 0 and not above.any(resting), above.size())
	for i in 300:
		await ticks(1)
		for z: CharacterBody3D in dead:
			z._die_t = 7.0
	var walker := _add(Vector3(0, 0, 3))
	var prey := Node3D.new()
	add_child(prey)
	prey.position = Vector3(0, 0, -40)
	walker.player = prey
	walker.arena_speed = 1.5
	var most := 0.0
	var jump := 0.0
	var was := 0.0
	for i in 300:
		await ticks(1)
		most = maxf(most, walker.humanoid.position.y)
		jump = maxf(jump, absf(walker.humanoid.position.y - was))
		was = walker.humanoid.position.y
	ok("whoever comes that way goes over them", most > 0.12 and jump < 0.04 and walker.position.z < -1.0, [most, jump, walker.position.z])
	ok("and is down on the ground again behind them", walker.humanoid.position.y == 0.0)
	for i in dead.size():
		if is_instance_valid(dead[i]):
			dead[i]._die_t = minf(dead[i]._die_t, 1.3)
		await ticks(90)
	ok("they leave nothing behind", get_tree().root.find_children("*", "StaticBody3D", true, false).filter(func(b: StaticBody3D) -> bool: return b.collision_layer == Ragdoll.BODIES).is_empty())
	# Five die across one that is only down, and that gets up under them.
	seed(4)
	var under := _add(Vector3(6, 0, 0))
	await ticks(5)
	under._knock_flat(60.0, Vector3(0, 0, 1.5))
	await ticks(120)
	var over: Array = []
	for i in 5:
		var one := _add(under.lies_at() * Vector3(1, 0, 1) + Vector3(0.12 * i - 0.24, 0, 0.3))
		one._spent = true
		await ticks(5)
		one.health = 0.5
		_hit(one, "ak", 2.1, Zombie.Zone.HEAD)
		over.append(one)
		await ticks(240)
		for lies: CharacterBody3D in over:
			lies._die_t = 7.0
	here = under.lies_at()
	above = over.filter(func(z: CharacterBody3D) -> bool: return resting.call(z) and z.lies_at().y > here.y + 0.03 and z.lies_at().distance_to(here) < 1.15)
	under._get_up()
	ok("so do those on one that gets up", above.size() > 0 and not above.any(resting), above.size())
	under.queue_free()
	for one: CharacterBody3D in over:
		one.humanoid.leave_pile()
		one.queue_free()
	await ticks(3)
	prey.queue_free()
	await _clear()


func _check_crowd() -> void:
	var prey := Node3D.new()
	add_child(prey)
	prey.position = Vector3(0, 0, -60)
	var slow := _add(Vector3(0.1, 0, 0))
	slow.player = prey
	slow.arena_speed = 1.0
	# Most get past it, so there are a few of them.
	for i in 4:
		var quick := _add(Vector3(0.1 * i, 0, 5 + 3 * i), Zombie.Kind.RUNNER)
		quick.player = prey
		quick.arena_speed = 5.0
	var shaken := 0.0
	for i in 220:
		await ticks(1)
		shaken = maxf(shaken, maxf(slow.balance.strain(), float(slow.humanoid.felled)))
	ok("a runner that hits another one shoves it", shaken > 0.1, shaken)
	await _clear()
	prey.queue_free()
	# What one game sees of somebody else's shots.
	var real := _add()
	var copy := _add(Vector3(5, 0, 0), 0, true)
	await ticks(10)
	_hit(real, "ak", 1.9)
	await ticks(1)
	copy.show_state(real.pack_state())
	await ticks(3)
	ok("somebody else's hit is seen on the copy", real.pack_state() & Variants.REELS != 0 and copy.balance.strain() > 0.1, copy.balance.strain())
	await _clear()


# What another game guessed is given this long on the clock on the wall.
func _held_one(at: Vector3, prey: Node3D) -> CharacterBody3D:
	var one := _add(at)
	one.player = prey
	one.arena_speed = 2.0
	one.rotation.y = 0.0
	for i in 90:
		await ticks(1)
		if one.grips():
			break
	return one


func _check_grabs() -> void:
	_clear()
	await ticks(2)
	var was := Zombie.GRABS
	Zombie.GRABS = 100.0
	var prey := Prey.new()
	add_child(prey)
	var one := await _held_one(Vector3(0, 0, 1.4), prey)
	ok("it takes hold of somebody", one.grips() and prey.bites == 0, prey.bites)
	ok("and others hear of it", one.pack_state() & Variants.GRIPS != 0)
	await ticks(20)
	var hands := (_seen(one, "hand_l") + _seen(one, "hand_r")) * 0.5
	ok("its hands are on them", hands.distance_to(prey.global_position + Vector3.UP * 1.36) < 0.25, hands)
	ok("they feel it", prey.felt > 10, prey.felt)
	var second := _add(Vector3(0.9, 0, 0))
	ok("nobody else takes hold too", not second._may_hold(prey))
	await ticks(100)
	ok("it bites as long as it holds", prey.bites >= 1 and prey.bites <= 3, prey.bites)
	# They walk, and it comes along until it slips off.
	var walked := 0.0
	while one.grips() and walked < 8.0:
		prey.global_position.z -= 1.5 / 60.0
		walked += 1.5 / 60.0
		await ticks(1)
	ok("pulling gets them loose", walked > Zombie.PULLS_FREE * 0.8 and walked < Zombie.PULLS_FREE * 1.4, walked)
	ok("and it is left off balance", not one.balance.is_still() or one.humanoid.felled)
	ok("who got away is left alone for a while", not one._may_hold(prey))
	prey.remove_meta(&"gripped_again")
	one.queue_free()
	second.queue_free()
	await ticks(2)
	one = await _held_one(prey.global_position + Vector3(0, 0, 1.4), prey)
	var held: bool = one.grips()
	one.hit_by = "glock"
	one.struck_how = Zombie.Melee.How.SWING
	one.take_hit(0.35, Zombie.Zone.BODY)
	await ticks(3)
	ok("a pistol shot does not tear the grab loose", held and one.grips(), held)
	prey.remove_meta(&"gripped_again")
	one.queue_free()
	await ticks(2)
	one = await _held_one(prey.global_position + Vector3(0, 0, 1.4), prey)
	held = one.grips()
	one.hit_by = "kick"
	one.struck_how = Zombie.Melee.How.KICK
	one.take_hit(0.4, Zombie.Zone.MELEE)
	await ticks(3)
	ok("a kick tears the grab loose", held and not one.grips(), held)
	prey.remove_meta(&"gripped_again")
	one.queue_free()
	await ticks(2)
	one = await _held_one(prey.global_position + Vector3(0, 0, 1.4), prey)
	held = one.grips()
	_hit(one, "mossberg", 4.2)
	await ticks(3)
	ok("a hard hit breaks the hold", held and not one.grips(), held)
	prey.remove_meta(&"gripped_again")
	one.queue_free()
	await ticks(2)
	one = await _held_one(prey.global_position + Vector3(0, 0, 1.4), prey)
	held = one.grips()
	one.take_hit(999.0, 1)
	ok("so does death", held and not one.grips() and one.pack_state() & Variants.GRIPS == 0, held)
	# A door shuts between them.
	prey.remove_meta(&"gripped_again")
	one = await _held_one(prey.global_position + Vector3(0, 0, 1.4), prey)
	held = one.grips()
	var door := StaticBody3D.new()
	var leaf := CollisionShape3D.new()
	leaf.shape = BoxShape3D.new()
	(leaf.shape as BoxShape3D).size = Vector3(2, 4, 0.05)
	door.add_child(leaf)
	add_child(door)
	door.global_position = (one.global_position + prey.global_position) * 0.5
	await ticks(3)
	ok("so does a door between them", held and not one.grips(), held)
	door.queue_free()
	one.queue_free()
	await ticks(2)
	# One that strikes at nothing goes after its own arm.
	Zombie.GRABS = 0.0
	prey.remove_meta(&"gripped_again")
	one = _add(prey.global_position + Vector3(0, 0, 1.4))
	one.player = prey
	one.arena_speed = 2.0
	for i in 90:
		await ticks(1)
		if one._swing_in >= 0.0:
			break
	prey.global_position += Vector3(0, 0, -6)
	var off := 0.0
	for i in 60:
		await ticks(1)
		off = maxf(off, one.balance.strain())
	ok("a blow at nothing takes it along", off > 0.2, off)
	Zombie.GRABS = was
	prey.queue_free()


func _wait_ms(time: int) -> void:
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < time:
		await ticks(1)


func _check_toughness() -> void:
	var guns := {"ak": [3, 2], "m4": [4, 2], "glock": [5, 3], "mossberg": [1, 1], "bolt_action": [1, 1]}
	for gun: String in guns:
		var spec := Weapons.spec(gun)
		if spec.is_empty():
			continue
		var damage := float(spec["damage"]) * maxf(float(spec.get("pellets", 1)), 1.0)
		var need: Array[int] = []
		for zone: int in [Zombie.Zone.BODY, Zombie.Zone.HEAD]:
			var one := _add()
			one._spent = true
			one.health = 3.0
			one.full_health = 3.0
			var count := 1
			while not _hit(one, gun, damage * (2.0 if zone == Zombie.Zone.HEAD else 1.0), zone) and count < 20:
				count += 1
			need.append(count)
			one.free()
		ok("%s: %d to the body, %d to the head" % [gun, need[0], need[1]], need[1] == guns[gun][1] and need[0] >= guns[gun][0] and need[0] <= guns[gun][0] + 2, "was %s" % [guns[gun]])
