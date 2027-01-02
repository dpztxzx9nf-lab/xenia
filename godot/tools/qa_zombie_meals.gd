extends "res://tools/qa_sound_light.gd"
# Whether they find what lies about, kneel at it and eat, and what makes them stop. Also how they
# keep each other company, and look round when one of them drops.
# godot --headless --path godot --fixed-fps 60 res://tools/qa_zombie_meals.tscn

const CombatFX := preload("res://scripts/combat_fx.gd")
const Meals := preload("res://scripts/zombie_meals.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Wits := preload("res://scripts/zombie_wits.gd")

var stage: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	WorldSfx.silent = true
	WorldStimuli.reset()
	Meals.reset()
	stage = _stage()
	await ticks(10)
	player.set_physics_process(false)
	kit.queue_free()
	player.position = Vector3(0, 0.05, 300)
	await _finds_it()
	await _posted_stays()
	await _stops_for_people()
	await _carried_off()
	await _leaves_it()
	await _company()
	await _drops()
	_shifts()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func one(at: Vector3, sort := 0, kind := 0, variant := 0) -> CharacterBody3D:
	var made := CharacterBody3D.new()
	made.set_script(Zombie)
	made.arena_id = 100 + stage.get_child_count()
	made.kind = kind
	made.variant = variant
	made.born_as = sort
	made.position = at
	made.chase_speed = 2.3
	made.notice_range = 26.0
	made.lose_range = 48.0
	stage.add_child(made)
	made.wits = Wits.new(made)
	return made


func pass_time(all: Array, steps: int, until := Callable()) -> int:
	for i in steps:
		if i % 12 == 0:
			for made: CharacterBody3D in all:
				if is_instance_valid(made) and not made.dead:
					made.player = made.wits.think([player] as Array[Node3D], player, 0.2)
			if until.is_valid() and until.call():
				return i
		await ticks(1)
	return steps


func clear(all: Array) -> void:
	Meals.reset()
	for made: Node in all:
		if is_instance_valid(made):
			made.free()


func _posted_stays() -> void:
	var idle := one(Vector3(4, 0.05, 0), 0, 0, Variants.LURKER)
	idle._take_post()
	idle.notice_range = 2.0
	var meal := Meals.lay(Vector3.ZERO, 200.0)
	await pass_time([idle], 240)
	ok("an idle one stays at its post beside a meal", idle.posted and not idle.feeding and idle.wits.meal == null and idle.global_position.distance_to(meal.place()) > 2.5, idle.global_position)
	ok("and the meal is still there", meal.left > 190.0, meal.left)
	clear([idle])


func _finds_it() -> void:
	var crowd := []
	for i in 7:
		crowd.append(one(Vector3(9 + i % 3, 0.05, i * 1.6 - 5)))
	var far := one(Vector3(60, 0.05, 0))
	var meal := Meals.lay(Vector3.ZERO, 200.0)
	await pass_time(crowd + [far], 900)
	var eats := crowd.filter(func(made: Node3D) -> bool: return made.feeding)
	ok("they come for what they smell", eats.size() == Meals.SEATS, eats.size())
	ok("and the rest do not push in", crowd.all(func(made: Node3D) -> bool: return made.feeding or made.wits.meal == null))
	ok("one far off smells nothing", far.wits.meal == null)
	var least := INF
	for a: Node3D in eats:
		for b: Node3D in eats:
			if a != b:
				least = minf(least, a.global_position.distance_to(b.global_position))
	ok("each has a place of its own", least > 0.6, least)
	ok("they face it", eats.all(func(made: Node3D) -> bool: return (-made.global_basis.z).dot((meal.place() - made.global_position).slide(Vector3.UP).normalized()) > 0.9))
	ok("on their knees", eats.all(func(made: Node3D) -> bool: return made.humanoid.head_position().y - made.global_position.y < 0.95), eats.map(func(made: Node3D) -> float: return snappedf(made.humanoid.head_position().y, 0.01)))
	ok("others are told", eats.all(func(made: Node3D) -> bool: return made.pack_state() & Variants.FEEDS != 0))
	var left := meal.left
	await pass_time(crowd, 300)
	ok("it gets less by the mouthful", left - meal.left > 20.0 and left - meal.left < 27.0, left - meal.left)
	await pass_time(crowd, 3000, func() -> bool: return meal.gone())
	await pass_time(crowd, 60)
	ok("when it is gone they get up", meal.gone() and crowd.all(func(made: Node3D) -> bool: return not made.feeding))
	clear(crowd + [far])


# Its back is as low as the knees of the others, but a shot there is no shot at its legs.
func _shot_while_down(made: CharacterBody3D) -> void:
	var back: Vector3 = made.humanoid.chest_position()
	var from := Vector3(-8, 1.5, 0)
	ok("it is bent low over it", back.y < 1.0 and made.aim_center().distance_to(back) < 0.05, back.y)
	for spot: Vector3 in [back, back.lerp(made.global_position + Vector3.UP * 0.35, 0.6)]:
		ok("a shot in the back is one at the body", made.zone_on_ray(from, (spot - from).normalized(), 0.3) == Zombie.Zone.BODY)
	var over := Vector3(made.global_position.x, 1.45, made.global_position.z)
	ok("and one over it hits nothing", made.zone_on_ray(from, (over - from).normalized(), 0.3) < 0)


func _stops_for_people() -> void:
	for case: Array in [["somebody close by", Vector3(-6, 0.05, 0), true], ["somebody a way off", Vector3(-19, 0.05, 0), false]]:
		var made := one(Vector3(1.5, 0.05, 0))
		Meals.lay(Vector3.ZERO, 500.0)
		await pass_time([made], 600, func() -> bool: return made.feeding)
		await pass_time([made], 90)
		if case[2]:
			_shot_while_down(made)
		player.position = case[1]
		await pass_time([made], 150)
		ok("%s is%s noticed over a meal" % [case[0], "" if case[2] else " not"], made._chasing == case[2] and made.feeding != case[2])
		player.position = Vector3(0, 0.05, 300)
		clear([made])
	var shot := one(Vector3(1.5, 0.05, 0))
	Meals.lay(Vector3.ZERO, 500.0)
	await pass_time([shot], 600, func() -> bool: return shot.feeding)
	player.position = Vector3(-30, 0.05, 0)
	shot.provoke(player)
	await pass_time([shot], 30)
	ok("a shot gets it up at once", shot._chasing and not shot.feeding and shot.wits.meal == null)
	player.position = Vector3(0, 0.05, 300)
	clear([shot])
	# On its knees it does not see over what it kneels behind.
	var kneels := one(Vector3(1.5, 0.05, 0))
	var wall := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	hull.shape = BoxShape3D.new()
	(hull.shape as BoxShape3D).size = Vector3(0.2, 1.2, 8)
	wall.add_child(hull)
	wall.position = Vector3(-1.2, 0.6, 0)
	stage.add_child(wall)
	Meals.lay(Vector3.ZERO, 500.0)
	await pass_time([kneels], 600, func() -> bool: return kneels.feeding)
	player.position = Vector3(-6, 0.05, 0)
	await ticks(2)
	ok("a wall to the hip hides somebody from one that kneels", kneels.feeding and not kneels.wits._in_view(player))
	kneels.feeding = false
	ok("and not from one that stands", kneels.wits._in_view(player))
	player.position = Vector3(0, 0.05, 300)
	clear([kneels, wall])
	# How another game shows it.
	var guest := one(Vector3.ZERO)
	guest.replica = true
	guest.show_state(Variants.FEEDS)
	await ticks(60)
	ok("a guest sees it kneel", guest.humanoid._fed == 1.0 and guest.pack_state() & Variants.FEEDS != 0)
	var stains: int = CombatFX.Pool.of(guest).blood.laid
	guest._groan_wait = 0.0
	await ticks(20)
	ok("and blood on the ground before it", guest._spilled and CombatFX.Pool.of(guest).blood.laid > stains)
	guest.show_state(0)
	await ticks(60)
	ok("and get up", guest.humanoid._fed == 0.0)
	clear([guest])


func _carried_off() -> void:
	var made := one(Vector3(1.5, 0.05, 0))
	var deer := Node3D.new()
	stage.add_child(deer)
	Meals.lay(Vector3.ZERO, 500.0, deer)
	await pass_time([made], 600, func() -> bool: return made.feeding)
	ok("it eats what lies there", made.feeding)
	deer.queue_free()
	await pass_time([made], 60)
	ok("and gets up when that is carried off", not made.feeding and made.wits.meal == null)
	clear([made])
	# Along the sides of somebody who lies there, and not on their head.
	var man := Node3D.new()
	stage.add_child(man)
	var meal := Meals.lay(Vector3.ZERO, 500.0, man, func() -> Array: return [Vector3(0.9, 0.2, 0), Vector3(-0.9, 0.1, 0)])
	var four := range(6).map(func(i: int) -> Node3D: return one(Vector3(i - 3.0, 0.05, 6)))
	await pass_time(four, 900)
	var eats := four.filter(func(eater: Node3D) -> bool: return eater.feeding)
	ok("four fit along a body", eats.size() == 4 and eats.all(func(eater: Node3D) -> bool: return absf(eater.global_position.z) > 0.4 and absf(eater.global_position.x) < 1.0), eats.map(func(eater: Node3D) -> Vector3: return eater.global_position))
	clear(four + [man])


func _leaves_it() -> void:
	var heavy := one(Vector3(6, 0.05, 0), 0, 2)
	var low := one(Vector3(-5, 0.05, 0), 0, 0, Variants.CRAWLER)
	low.set_crawling()
	Meals.lay(Vector3.ZERO, 500.0)
	await pass_time([heavy, low], 900)
	ok("the heavy ones leave it", heavy.wits.meal == null and not heavy.feeding)
	ok("one that crawls gets there too, and stays down", low.feeding and low.crawling and low.humanoid._fed == 0.0)
	clear([heavy, low])
	var marcher := one(Vector3(6, 0.05, 0))
	marcher.wits.march_to = Vector3(40, 0, 0)
	Meals.lay(Vector3.ZERO, 500.0)
	await pass_time([marcher], 200)
	ok("a horde walks on past", marcher.wits.meal == null and marcher.global_position.x > 10.0, marcher.global_position.x)
	clear([marcher])
	# Slow, but it gets there: nine centimetres between two looks.
	var slow := one(Vector3(12, 0.05, 0))
	slow.set_physics_process(false)
	var meal := Meals.lay(Vector3.ZERO, 500.0)
	for i in 80:
		slow.wits.think([player] as Array[Node3D], player, 0.2)
		slow.position.x -= 0.09
	ok("one that is slow does not give up on it", slow.wits.meal == meal and meal.left > 0.0)
	for i in 40:
		slow.wits.think([player] as Array[Node3D], player, 0.2)
	ok("one that cannot get there does", meal.gone() and slow.wits.meal == null)
	clear([slow])


func _company() -> void:
	seed(4)
	var crowd := []
	for i in 8:
		crowd.append(one(Vector3(cos(i * TAU / 8) * 12, 0.05, sin(i * TAU / 8) * 12), 4))
	await pass_time(crowd, 7200)
	var middle := Vector3.ZERO
	for made: Node3D in crowd:
		middle += made.global_position / crowd.size()
	var spread := 0.0
	for made: Node3D in crowd:
		spread += made.global_position.distance_to(middle) / crowd.size()
	ok("those with nothing to do stay together", spread < 12.0, spread)
	var least := INF
	for a: Node3D in crowd:
		for b: Node3D in crowd:
			if a != b:
				least = minf(least, a.global_position.distance_to(b.global_position))
	ok("without standing in one spot", spread > 1.5 and least > 0.4, [spread, least])
	clear(crowd)


func _drops() -> void:
	var near := one(Vector3(4, 0.05, 0))
	var far := one(Vector3(14, 0.05, 0))
	var hit := one(Vector3.ZERO)
	near._wander_t = 100.0
	near._wander_dir = Vector3.ZERO
	await ticks(20)
	hit._die()
	await ticks(10)
	ok("one beside it looks at what fell", near.humanoid.watch.is_finite() and near.humanoid.watch.distance_to(hit.global_position) < 1.0 and not near._chasing)
	ok("one further off does not", not far.humanoid.watch.is_finite())
	await ticks(260)
	ok("and that passes", not near.humanoid.watch.is_finite())
	clear([near, far, hit])


func _shifts() -> void:
	Meals.reset()
	var meal := Meals.lay(Vector3(5, 0, 5), 50.0)
	Meals.shift(Vector3(100, 0, -20))
	ok("it moves along with the world", meal.place().is_equal_approx(Vector3(105, 0, -15)))
	Meals.reset()
