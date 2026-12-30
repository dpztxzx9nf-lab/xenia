extends "res://tools/qa_zombie_hits.gd"
## Limbs that come off zombies, by gun and by blade, and what that does to the fight.
## godot --headless --path godot res://tools/qa_zombie_limbs.tscn -- --no-signin

const Limbs := preload("res://scripts/zombie_limbs.gd")
const Variants := preload("res://scripts/zombie_variants.gd")


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	_check_numbers()
	_check_models()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await field()
	await _check_guns()
	await _check_blades()
	await _check_fight()
	await _check_ends()
	await _check_online()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_numbers() -> void:
	var bits := Limbs.with(Limbs.with(0, Limbs.ARM_R, 2), Limbs.LEG_L, 1)
	ok("each limb keeps its own depth", Limbs.depth_of(bits, Limbs.ARM_R) == 2 and Limbs.depth_of(bits, Limbs.LEG_L) == 1 and Limbs.depth_of(bits, Limbs.ARM_L) == 0)
	ok("two losses join", Limbs.joined(bits, Limbs.with(0, Limbs.ARM_R, 3)) == Limbs.with(bits, Limbs.ARM_R, 3))
	var kept := true
	for limb in 13:
		for how in 4:
			var said := Limbs.packed(how, limb)
			kept = kept and Limbs.how_in(said) == how and Limbs.limb_said(said) == limb
			# A game from before this clamps whatever it is told.
			kept = kept and (limb == 0 or clampi(said, 0, 3) == 0)
	ok("a hit says how and where in one number", kept)
	ok("nonsense says nothing", Limbs.limb_said(-999999) == 12 and Limbs.how_in(99) == 99)
	ok("a blast takes the same from a body everywhere", Limbs.blown_off(412, 0) == Limbs.blown_off(412, 0) and Limbs.blown_off(412, 0) > 0)
	ok("boots and fists tear nothing off", Limbs.tear(3.0, "fire_axe", Melee.How.KICK) == 0.0 and Limbs.tear(3.0, "", 0) == 0.0)
	var pistol := Limbs.tear(0.62, "glock", 0)
	var rifle := Limbs.tear(1.05, "ak", 0)
	var fifty := Limbs.tear(4.6, "cal50", 0)
	ok("bigger guns tear more", pistol < rifle and rifle < fifty)
	ok("an axe more than a bat", Limbs.tear(1.0, "fire_axe", 0) > 2.0 * Limbs.tear(1.0, "baseball_bat", 0))


func _check_models() -> void:
	for title: String in ["shambler", "runner", "brute", "boss", "woman", "office", "jogger",
			"pensioner", "mechanic", "student", "hunter", "mother", "clerk", "camper", "drifter"]:
		var kit := Limbs.set_of(title)
		var whole: bool = kit.at.size() == 12 and kit.stumps.size() == 12 and kit.pieces.size() == 12
		for cut in 12:
			whole = whole and kit.pieces[cut].get_surface_count() == 2 and kit.stumps[cut].get_surface_count() == 1
			whole = whole and (cut % 3 == 0 or kit.at[cut] < kit.at[cut - 1])
		ok(title + " has every stump and piece", whole)


## Shoot this limb from two and a half metres, through the game's own test of where a shot lands.
func shoot(zombie: CharacterBody3D, limb: int, depth: int, weapon: String, amount: float) -> bool:
	var to: Vector3 = zombie.humanoid.limb_place(limb, depth)
	# From whichever side nothing else is in the way.
	for turn: float in [0.0, 1.57, -1.57, 0.8, -0.8, 3.14]:
		var from: Vector3 = to + (-zombie.global_basis.z).rotated(Vector3.UP, turn) * 2.5
		var met: Dictionary = zombie.humanoid.intersect_skin(from, to + (to - from).normalized() * 0.3)
		if met.is_empty() or Limbs.at(zombie.humanoid.person(), met.get("along", Vector4.ZERO)) != Limbs.word(limb, depth):
			continue
		zombie.hit_from = from
		zombie.hit_by = weapon
		zombie.hit_dir = Vector3.ZERO
		zombie.hit_at = met["position"]
		zombie.take_hit(amount, Zombie.Zone.BODY if Limbs.is_arm(limb) else Zombie.Zone.LEGS)
		return true
	return false


func fresh(kind := 0, health := 40.0, ahead := 5.0) -> CharacterBody3D:
	clear_zombies()
	var zombie := dummy(ahead, kind)
	zombie.health = health
	zombie.full_health = health
	await ticks(4)
	return zombie


func _check_guns() -> void:
	var zombie := await fresh()
	ok("a shot finds the hand", shoot(zombie, Limbs.ARM_L, 1, "ak", 1.05))
	ok("one rifle round takes it", zombie.lost == Limbs.with(0, Limbs.ARM_L, 1), zombie.lost)
	ok("nothing else changed", not zombie.crawling and not zombie.dead)
	ok("it is staggered", zombie._stunned > 0.2)
	await ticks(3)
	shoot(zombie, Limbs.ARM_L, 2, "ak", 1.05)
	ok("one more is not enough for the forearm", Limbs.depth_of(zombie.lost, Limbs.ARM_L) == 1)
	shoot(zombie, Limbs.ARM_L, 2, "ak", 1.05)
	ok("the next one is", Limbs.depth_of(zombie.lost, Limbs.ARM_L) == 2, zombie.lost)
	ok("and no shot meets it any more", _open_there(zombie, Limbs.ARM_L, 1))

	zombie = await fresh()
	shoot(zombie, Limbs.ARM_R, 1, "glock", 0.62)
	ok("a pistol round leaves the hand on", zombie.lost == 0)
	shoot(zombie, Limbs.ARM_R, 1, "glock", 0.62)
	shoot(zombie, Limbs.ARM_R, 1, "glock", 0.62)
	ok("three do not", zombie.lost == Limbs.with(0, Limbs.ARM_R, 1), zombie.lost)

	zombie = await fresh()
	shoot(zombie, Limbs.ARM_R, 1, "cal50", 4.6)
	ok("a .50 to the hand takes the forearm too", Limbs.depth_of(zombie.lost, Limbs.ARM_R) == 2, zombie.lost)

	zombie = await fresh()
	ok("a shot finds the foot", shoot(zombie, Limbs.LEG_R, 1, "ak", 1.05))
	ok("it comes off", Limbs.depth_of(zombie.lost, Limbs.LEG_R) == 1, zombie.lost)
	ok("and it goes down and crawls", zombie.crawling and not zombie.dead)

	zombie = await fresh(2)
	for i in 6:
		shoot(zombie, Limbs.LEG_L, 2, "ak", 1.05)
	ok("a brute keeps its legs", Limbs.depth_of(zombie.lost, Limbs.LEG_L) == 0 and not zombie.crawling)
	shoot(zombie, Limbs.ARM_L, 1, "ak", 1.05)
	ok("and its hand, for one round", zombie.lost == 0)
	shoot(zombie, Limbs.ARM_L, 1, "ak", 1.05)
	shoot(zombie, Limbs.ARM_L, 1, "ak", 1.05)
	ok("but not for three", zombie.lost == Limbs.with(0, Limbs.ARM_L, 1), zombie.lost)

	zombie = await fresh()
	zombie.hit_at = Vector3.ZERO
	zombie.hit_by = "ak"
	zombie.take_hit(1.05, Zombie.Zone.BODY)
	ok("a hit nobody placed takes nothing off", zombie.lost == 0)


func _open_there(zombie: CharacterBody3D, limb: int, depth: int) -> bool:
	var at: Vector3 = zombie.humanoid.limb_place(limb, depth)
	for way: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.BACK]:
		var met: Dictionary = zombie.humanoid.intersect_skin(at + way * 0.12, at - way * 0.12)
		if not met.is_empty() and met["along"][limb] > 0.62:
			return false
	return true


func _check_blades() -> void:
	# As the player swings: the aim passes near a hand and the edge catches it.
	for row: Array in [["machete", 1.95, true], ["fire_axe", 4.2, true], ["baseball_bat", 1.75, false], ["combat_knife", 1.1, false]]:
		var zombie := await fresh(0, 40.0, 1.6)
		_chop(zombie, row[0], row[1])
		ok("%s %s a limb with one swing" % [row[0], "takes" if row[2] else "does not take"], (zombie.lost > 0) == row[2], zombie.lost)
	var zombie := await fresh(0, 40.0, 1.6)
	_chop(zombie, "fire_axe", 4.2, Melee.How.KICK)
	ok("a kick takes nothing", zombie.lost == 0)
	zombie.struck_how = 0
	shoot(zombie, Limbs.ARM_R, 2, "glock", 0.3)
	ok("and hides no later wound", zombie.humanoid._holes.size() == 1 and zombie.humanoid._holes[0].w > 0.0, zombie.humanoid._holes)


func _chop(zombie: CharacterBody3D, weapon: String, amount: float, how := 0) -> void:
	var eye: Vector3 = p.player.global_position + Vector3.UP * 1.55
	var to: Vector3 = zombie.humanoid.limb_place(Limbs.ARM_L, 2)
	zombie.hit_from = p.player.global_position
	zombie.hit_by = weapon
	zombie.struck_how = how
	zombie.hit_at = Vector3.ZERO
	zombie.hit_dir = (to - eye).normalized()
	zombie.hit_line = eye
	zombie.take_hit(amount, Zombie.Zone.MELEE)


func _swing(zombie: CharacterBody3D) -> float:
	p.player.health = 100.0
	zombie.player = p.player
	zombie._chasing = true
	if zombie.wits:
		zombie.wits.told(p.player)
	zombie._hit_cd = 0.0
	zombie._swing_in = -1.0
	for i in 120:
		await get_tree().physics_frame
		zombie._stunned = 0.0
		if p.player.health < 100.0:
			return 100.0 - p.player.health
	return 0.0


func _check_fight() -> void:
	var zombie := await fresh(0, 40.0, 1.0)
	var whole := await _swing(zombie)
	zombie = await fresh(0, 40.0, 1.0)
	zombie.show_lost(Limbs.with(0, Limbs.ARM_L, 2))
	var one := await _swing(zombie)
	ok("one arm hits for less", whole == 12.0 and absf(one - whole * Zombie.ONE_ARMED) < 0.01, "%s and %s" % [whole, one])
	var sides := {}
	for i in 4:
		zombie.humanoid.attack()
		sides[zombie.humanoid._attack_side] = true
	ok("always with the arm it has", sides.size() == 1 and sides.has(-1.0), sides)
	zombie = await fresh(0, 40.0, 1.0)
	zombie.show_lost(Limbs.with(Limbs.with(0, Limbs.ARM_L, 2), Limbs.ARM_R, 1))
	var bite := await _swing(zombie)
	ok("and one without hands bites", absf(bite - whole * Zombie.BITES) < 0.01, bite)
	ok("from closer by", zombie._can_reach(Zombie.HIT_REACH) and not _reaches_from(zombie, 1.8))

	zombie = await fresh()
	zombie.set_crawling()
	var two_arms: float = zombie._crawl_speed()
	zombie.show_lost(Limbs.with(0, Limbs.ARM_R, 2))
	ok("a crawler with one arm is slower", zombie._crawl_speed() < two_arms * 0.7)
	for i in 6:
		if not zombie.dead:
			shoot(zombie, Limbs.ARM_L, 2, "ak", 1.05)
	ok("and with none it is over", zombie.dead, zombie.lost)


	zombie = await fresh()
	zombie.show_lost(Limbs.with(Limbs.with(0, Limbs.ARM_L, 2), Limbs.ARM_R, 2))
	ok("without arms it still walks", not zombie.dead and not zombie.crawling)
	zombie.hit_by = "ak"
	zombie.struck_how = Melee.How.KICK
	zombie.take_hit(30.0, Zombie.Zone.LEGS)
	ok("until its legs give way as well", zombie.dead, zombie.lost)


func _reaches_from(zombie: CharacterBody3D, gap: float) -> bool:
	var was := zombie.global_position
	zombie.global_position = p.player.global_position + Vector3(gap, 0, 0)
	var can: bool = zombie._can_reach(Zombie.HIT_REACH)
	zombie.global_position = was
	return can


func _check_ends() -> void:
	# The killing hit needs less. The fall goes on without what is missing.
	var zombie := await fresh(0, 0.5)
	zombie.humanoid.set_meta(&"throws", true)
	var before := Limbs.thrown
	shoot(zombie, Limbs.ARM_L, 2, "ak", 1.05)
	ok("the last round takes the forearm", zombie.dead and Limbs.depth_of(zombie.lost, Limbs.ARM_L) == 2, zombie.lost)
	ok("a piece flies off", Limbs.thrown == before + 1)
	var rag: Node = zombie.humanoid._ragdoll
	ok("the body falls without it", rag != null and not rag._bones.has("lowerarm_l") and rag._bones.has("lowerarm_r"))
	var piece: RigidBody3D = Limbs._loose[-1]
	await ticks(150)
	ok("the piece comes to rest on the ground", is_instance_valid(piece) and piece.global_position.distance_to(zombie.global_position) < 9.0 and absf((piece.global_position - p.player.global_position).y) < 1.2 and piece.linear_velocity.length() < 1.0)
	ok("and the body lies still", zombie.humanoid.is_ragdoll_settled() or rag._sim_time > 2.0)

	zombie = await fresh(0, 3.0)
	zombie.take_hit(9.0, Zombie.Zone.BLAST)
	ok("a blast tears a body apart", zombie.dead and zombie.lost > 0 and zombie.death_word() == (1 | zombie.lost << 1))
	zombie = await fresh(0, 40.0)
	zombie.take_hit(2.0, Zombie.Zone.BLAST)
	ok("and takes a foot or a shin from one that lives", zombie.crawling and (Limbs.depth_of(zombie.lost, 2) > 0) != (Limbs.depth_of(zombie.lost, 3) > 0))
	zombie = await fresh(0, 3.0)
	zombie.rammed(Vector3(12, 0, 0))
	zombie.take_hit(9.0, Zombie.Zone.BLAST)
	ok("a car leaves it in one piece", zombie.dead and zombie.lost == 0)

	for i in Limbs.PIECES_MOST + 6:
		zombie = await fresh(0, 40.0)
		zombie.humanoid.set_meta(&"throws", true)
		zombie.show_lost(Limbs.with(0, i % 4, 1))
	var lying := Limbs._loose.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())
	ok("never more pieces than %d lie about" % Limbs.PIECES_MOST, lying.size() == Limbs.PIECES_MOST, lying.size())


func _check_online() -> void:
	# What the game that runs it says, and what the others make of that.
	var zombie := await fresh()
	shoot(zombie, Limbs.ARM_R, 1, "ak", 1.05)
	shoot(zombie, Limbs.LEG_L, 1, "ak", 1.05)
	var flags: int = zombie.pack_state()
	ok("the state holds what is missing", flags >> Variants.LIMB_SHIFT & Limbs.ALL == zombie.lost and flags & 1 == 1 and Variants.of(flags) == 0)
	var far := _shown(flags)
	await ticks(2)
	ok("one that comes into view is missing the same", far.lost == zombie.lost and far.crawling and far.humanoid.limbs._bleeding.is_empty())
	var near := _shown(0)
	await ticks(2)
	near.show_state(flags)
	ok("one in view loses it there and then", near.lost == zombie.lost and not near.humanoid.limbs._bleeding.is_empty())
	near.show_state(flags | 3 << Variants.LIMB_SHIFT)
	ok("and the rest when that goes", Limbs.depth_of(near.lost, Limbs.ARM_L) == 3)

	# A guest's own shot shows at once, and is taken back if the server never agrees.
	var guest := _shown(0)
	await ticks(2)
	var to: Vector3 = guest.humanoid.limb_place(Limbs.ARM_L, 1)
	var met := {}
	for turn: float in [0.0, 1.57, -1.57, 0.8, -0.8, 3.14]:
		var from: Vector3 = to + (-guest.global_basis.z).rotated(Vector3.UP, turn) * 2.5
		met = guest.humanoid.intersect_skin(from, to + (to - from).normalized() * 0.3)
		if not met.is_empty() and Limbs.at(guest.humanoid.person(), met["along"]) == 1:
			break
	p.player.weapon = "ak"
	guest.hit_at = met["position"]
	guest.hit_by = "ak"
	var said: int = guest.foretell(1.05, Zombie.Zone.BODY)
	ok("a guest names the limb", said == Limbs.word(Limbs.ARM_L, 1), said)
	ok("and sees it go at once", guest.lost == Limbs.with(0, Limbs.ARM_L, 1))
	guest.show_state(0)
	ok("word from before that does not put it back", guest.lost > 0)
	guest._guess_ms -= Zombie.GUESS_COUNTS + 1
	guest.show_state(0)
	ok("but in the end the server is right", guest.lost == 0 and guest.humanoid._skin_mesh.get_instance_shader_parameter("ends").x > 1.0)

	# The one who runs it takes the guest's word for where it was.
	zombie = await fresh()
	zombie.hit_by = "ak"
	zombie.hit_limb = said
	zombie.take_hit(1.05, Zombie.Zone.BODY)
	ok("whoever runs it takes the same limb", zombie.lost == Limbs.with(0, Limbs.ARM_L, 1))

	var dying := _shown(0)
	p._zombies[dying.arena_id] = dying
	p._show_death(dying.arena_id, 0, Zombie.Zone.BODY, false, Limbs.with(0, Limbs.ARM_R, 3))
	ok("the news of a death brings its losses", dying.dead and dying.lost == Limbs.with(0, Limbs.ARM_R, 3))


func _shown(state: int) -> CharacterBody3D:
	_next += 1
	return p._make_zombie(_next, p.player.global_position + Vector3(6, 0.05, (_next % 5) - 2.0), true, 0, state & 1 == 1, 0, state, PI * 0.5)
