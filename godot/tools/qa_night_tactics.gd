extends "res://tools/qa_base_siege.gd"
## How the horde of the night goes about it: that it comes in pushes and from other sides, climbs where
## enough of them lean on one section, can be shot off the wall, that the heavy ones go for the gate,
## that one screams from far off and brings more, and that a wall can be shored up in the middle of it.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_night_tactics.tscn -- --no-signin [--only=climb,spikes,brute,brace,pushes,works,gun]

const Tactics := preload("res://scripts/player_bases/night_tactics.gd")
const Works := preload("res://scripts/player_bases/base_works.gd")
const Variants := preload("res://scripts/zombie_variants.gd")


func _ready() -> void:
	Engine.max_fps = 0
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	siege = bases.watch.attacks.siege
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	_check_numbers()
	var spot := _spot()
	await stand(spot)
	ok("a core stands", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	p.trading.add_hardware(9000, "QA")
	p.trading.add_scrap(3000, "QA")
	for each: Array in [["walls", -1], ["vault", 4], ["generator", 0], ["home", 8]]:
		ok("up goes %s" % each[0], bases.place_or_upgrade(each[0], each[1]), bases.last_error)
	bases.nights_held = 4
	for part: Array in [["climb", _check_climb], ["spikes", _check_spikes], ["brute", _check_brute], ["brace", _check_brace], ["last", _check_last], ["pushes", _check_pushes], ["works", _check_works], ["gun", _check_gun]]:
		if only == "" or part[0] in only.split(","):
			await part[1].call()
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_numbers() -> void:
	var good := true
	for left in range(1, 60):
		var gone := 0
		var many := left
		while many > 0 and gone < 20:
			var next := Tactics.next_push(many, 14)
			good = good and next > 0 and next <= Tactics.PUSH
			many -= next
			gone += 1
		good = good and many == 0
	ok("every horde is used up, a push at a time", good)
	ok("no push where there is no room", Tactics.next_push(9, 0) == 0)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var first := Tactics.crowd(11, 0, 0, false, dice)
	var hard := Tactics.crowd(11, 10, 2, true, dice)
	ok("the first night brings nothing heavy", first.size() == 11 and first.all(func(who: Array) -> bool: return who[0] != Zombie.Kind.BRUTE and who[1] != Variants.HOWLER), first)
	ok("later ones do", hard.size() == 11 and hard.any(func(who: Array) -> bool: return who[0] == Zombie.Kind.BRUTE) and hard.any(func(who: Array) -> bool: return who[1] == Variants.HOWLER), hard)
	ok("and the later nights bring a bloater", hard.any(func(who: Array) -> bool: return who[1] == Variants.BLOATER), hard)
	ok("the first night still brings none of those", first.all(func(who: Array) -> bool: return who[1] != Variants.BLOATER), first)
	var proving := Tactics.crowd(11, 0, 2, true, dice, 5)
	ok("a Fortress proving raid ends with a heavy infected", proving.size() == 11 and proving.any(func(who: Array) -> bool: return who[0] == Zombie.Kind.BRUTE), proving)
	ok("what another game says of a proving raid keeps the rank bit", Siege.proving([0, 0, 0, 5 | 1 << Siege.RANK_BIT]) and not Siege.proving([0, 0, 0, 5]))
	ok("each section is found again from where one stands in front of it", range(Catalog.SECTIONS).all(func(i: int) -> bool: return Tactics.section_at(Catalog.section_offset(i) + Catalog.section_out(i) * 1.2) == i), range(Catalog.SECTIONS).map(func(i: int) -> int: return Tactics.section_at(Catalog.section_offset(i) + Catalog.section_out(i) * 1.2)))
	ok("what another game says of the pushes is told apart from the side", Siege.side_of([0, 0, 0, 5 | 2 << 3]) == 5 and Siege.push_of([0, 0, 0, 5 | 2 << 3 | 6 << 6]) == 2 and Siege.called_of([0, 0, 0, 5 | 2 << 3 | 6 << 6]) == 6)


## One of them, so far outside of a section of the wall.
func put(section: int, out: float, along := 0.0, kind := Zombie.Kind.WALKER, variant := Variants.PLAIN) -> CharacterBody3D:
	var away := Catalog.section_out(section).rotated(Vector3.UP, bases._yaw)
	var spot: Vector3 = bases.part_spot("w%d" % section) + away * out + away.cross(Vector3.UP) * along
	spot.y = Places.height_at(spot.x, spot.z) + 0.05
	var attacks: Attacks = bases.watch.attacks
	if not attacks.rows.has(0):
		attacks.rows[0] = Attacks._row(0, 0.0, 20.0)
	attacks._raise(bases, attacks.rows[0], spot, kind, variant)
	return p._zombies.values()[-1]


func inside(each: Node3D) -> bool:
	return bases.walls_in(p.zone.to_local(each.global_position))


func clear_all() -> void:
	await until(func() -> bool: kill_all(); return bases.watch.attacks.rows.is_empty() and attackers().is_empty(), 2400)
	bases.mend()


func _check_climb() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	var section := 7 + 3
	var few := put(section, 1.0)
	await ticks(60 * 9)
	ok("one alone does not get over a wall", not inside(few) and bases.stage_of("w%d" % section) < 2, bases.wear)
	await clear_all()
	for i in 4:
		put(section, 1.1 + 0.3 * (i % 2), -1.2 + 0.8 * i)
	var up: Array = []
	var climbs := await until(func() -> bool:
		up.assign(attackers().filter(func(each: CharacterBody3D) -> bool: return each.climbing()))
		return not up.is_empty(), 60 * 20)
	ok("where enough of them lean on it one climbs", climbs, bases.wear)
	if climbs:
		var one: CharacterBody3D = up[0]
		ok("which others are shown", one.pack_state() & Variants.CLIMBS != 0)
		await until(func() -> bool: return one._climb > one.CLIMB_TIME * 0.5, 200)
		var high: float = p.zone.to_local(one.global_position).y - Places.height_at(p.zone.to_local(one.global_position).x, p.zone.to_local(one.global_position).z)
		ok("it is off the ground", high > 0.6, high)
		var id: int = p._zombies.find_key(one)
		var spot := one.global_position
		var next: CharacterBody3D = p._make_zombie(90000 + id, spot, false, one.kind, false, one.get_meta("pack"), one.pack_state(), 0.0)
		ok("whoever takes over the world finds it letting go", not next.humanoid.climbing and not next.climbing())
		await ticks(1)
		p._zombies.erase(90000 + id)
		p._retire(next)
		one.take_hit(1.0)
		ok("a good shot takes it off the wall", not one.climbing() and one.pack_state() & Variants.CLIMBS == 0)
		await ticks(90)
		ok("and it falls outside", not inside(one) and p.zone.to_local(one.global_position).y - Places.height_at(p.zone.to_local(one.global_position).x, p.zone.to_local(one.global_position).z) < 0.4)
	var over := await until(func() -> bool: return attackers().any(inside), 60 * 25)
	ok("in the end one stands in the yard, and the wall still holds", over and bases.gaps().is_empty(), bases.wear)
	var in_yard := attackers().filter(inside)
	await ticks(200)
	var how := in_yard.map(func(each: Variant) -> Array:
		var at: Vector3 = p.zone.to_local(each.global_position)
		return [each.climbing(), snappedf(at.y - Places.height_at(at.x, at.z), 0.01), at - bases.core_at(), each.dead])
	ok("on the ground, and it goes on from there", how.all(func(one: Array) -> bool: return not one[0] and absf(one[1]) < 0.5), how)
	await clear_all()


## The spikes of the best walls hurt whoever climbs over them, but do not keep them out.
func _check_spikes() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	var was: int = bases.walls_tier
	bases.walls_tier = 3
	bases._raise()
	await ticks(10)
	var one := put(11, 1.2)
	var whole: float = one.health
	bases.watch.attacks._send_over(bases, one, 11)
	ok("spikes hurt one that climbs, and it goes on", one.climbing() and one.health < whole, [whole, one.health])
	await ticks(200)
	ok("until it is inside", is_instance_valid(one) and inside(one) and not one.climbing())
	bases.walls_tier = was
	bases._raise()
	await clear_all()


func _check_brute() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	var brute := put(1, 9.0, 0.0, Zombie.Kind.BRUTE)
	ok("a heavy one goes for the gate", await until(func() -> bool: return bases.wear.has("w%d" % Catalog.GATE), 60 * 40), [bases.wear, p.zone.to_local(brute.global_position) - bases.core_at()])
	var from := Engine.get_physics_frames()
	ok("which does not last", await until(func() -> bool: return bases.stage_of("w%d" % Catalog.GATE) == 2, 60 * 60), bases.wear)
	print("TIME a heavy one takes for the gate %.0f s" % ((Engine.get_physics_frames() - from) / 60.0))
	await clear_all()


func _check_brace() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	bases.wear = {"w10": 50.0}
	bases._show_wear()
	var here: Vector3 = bases.part_spot("w10")
	ok("a wall can be shored up from inside only", bases.can_brace("w10", here.lerp(bases.core_at(), 0.2)) and not bases.can_brace("w10", here + (here - bases.core_at()) * 0.2))
	var scrap := int(p.trading.scrap)
	ok("it takes scrap and gives strength", bases.brace("w10") and is_equal_approx(bases.wear["w10"], 50.0 - Catalog.BRACES) and int(p.trading.scrap) == scrap - bases.brace_price(), [bases.wear, scrap - int(p.trading.scrap)])
	bases.wear = {"w10": 100.0}
	bases._show_wear()
	ok("a broken one is past that", not bases.brace("w10"))
	bases.wear = {"w10": 60.0}
	bases._show_wear()
	var was: Array = [bases.shared, bases.crew]
	bases.shared = true
	bases.crew = {"0123456789abcdef": "Second player"}
	var answer: Dictionary = bases._answer(7, "0123456789abcdef", {"what": "brace", "n": 1, "part": "w10", "scrap": 5})
	ok("a second player can do it too", answer["ok"] and bases.wear["w10"] == 60.0 - Catalog.BRACES, [answer, bases.wear])
	answer = bases._answer(7, "0123456789abcdef", {"what": "brace", "n": 2, "part": "b4"})
	ok("only for walls", not answer["ok"] and Rules.ASKS.has("brace"), answer)
	scrap = int(p.trading.scrap)
	for good: bool in [true, false]:
		bases._asked[50] = {"peer": 7, "what": "brace", "hardware": 0, "scrap": 5, "spent": "", "put": 0, "do": ""}
		bases._hear_answer(7, {"n": 50, "ok": good, "why": ""})
	ok("scrap comes back only when it was refused", int(p.trading.scrap) == scrap + 5, [scrap, p.trading.scrap])
	bases.shared = was[0]
	bases.crew = was[1]
	bases.mend()


## One that screams keeps off while it has others to drive on, and comes itself when it has not.
func _check_last() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	var other := put(10, 14.0)
	other.set_physics_process(false)
	var loud := put(17, 18.0, 0.0, Zombie.Kind.WALKER, Variants.HOWLER)
	var gap := func() -> float: return Attacks._flat(p.zone.to_local(loud.global_position), bases.core_at())
	await ticks(60 * 12)
	ok("one that screams keeps off", gap.call() > 24.0, gap.call())
	other.take_hit(999.0)
	ok("and comes itself once it is the last", await until(func() -> bool: return gap.call() < 17.5, 60 * 40), gap.call())
	await clear_all()


func _check_pushes() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	bases.nights_held = 6
	await _begin_night()
	var row: Dictionary = siege.rows[0]
	var size: int = row["size"]
	bring(118.0)
	await until(func() -> bool: return bases.watch.attacks.at_walls(0) > 0, 3000)
	await ticks(20)
	ok("only some of them come first", bases.watch.attacks.at_walls(0) <= Tactics.PUSH and row["rest"] > 0 and row["left"] == size, [bases.watch.attacks.at_walls(0), row])
	await until(func() -> bool: return attackers().size() >= 5, 3000)
	await until(func() -> bool: kill_all(); return row["push"] >= 1, 3000)
	var groups: Array = bases.watch.attacks.draw.groups
	var from: Array = groups.map(func(group: Dictionary) -> float: return group["side"])
	ok("once they are down the next come from two other sides", groups.size() == 2 and absf(absf(angle_difference(from[0], from[1])) - PI) < 0.1 and absf(absf(angle_difference(from[0], row["side"])) - PI * 0.5) < 0.1, [from, row["side"]])
	ok("which is said, with the time it takes them to walk", await until(func() -> bool: return bases.watch.hud.standing().contains("MORE FROM"), 120), bases.watch.hud.standing())
	row["called"] = 4
	await ticks(40)  # Until it has been told.
	var who: Array = groups.map(func(group: Dictionary) -> Array: return group["who"].duplicate(true))
	p.hordes.told = p.hordes.pack_rows()
	bases.watch.walking = JSON.parse_string(JSON.stringify(bases.watch.attacks.draw.told()))
	p._become_keeper()
	var kept: Array = bases.watch.attacks.draw.groups.map(func(group: Dictionary) -> Array: return group.get("who", []))
	ok("and with the same people in each push", kept == who and not who.is_empty(), [who, kept])
	await ticks(12)
	row = siege.rows.get(0, {})
	ok("whoever takes over just then has the same night", siege.on(0) and row["push"] == 1 and row["called"] == 4 and row["left"] >= 1, row)
	var lull := Engine.get_physics_frames()
	await until(func() -> bool: return attackers().size() >= 3, 6000)
	print("TIME between two pushes %.0f s" % ((Engine.get_physics_frames() - lull) / 60.0))
	var screamer := func() -> Array: return attackers().filter(func(each: CharacterBody3D) -> bool: return each.variant == Variants.HOWLER)
	if screamer.call().is_empty():
		put(17, 26.0, 0.0, Zombie.Kind.WALKER, Variants.HOWLER)
	var before: int = row["size"]
	ok("one screams and brings more", await until(func() -> bool: return row["size"] > before, 60 * 60), row)
	var loud: Array = screamer.call()
	ok("from far off", not loud.is_empty() and Attacks._flat(p.zone.to_local(loud[0].global_position), bases.core_at()) > 24.0, loud.map(func(each: Node3D) -> float: return Attacks._flat(p.zone.to_local(each.global_position), bases.core_at())))
	ok("and drives the others on", bases.watch.attacks.rows[0].get("rage", 0.0) > 0.0)
	var most := 0
	var pushes := 0
	var won: bool = false
	for i in 60 * 400:
		most = maxi(most, attackers().size())
		pushes = maxi(pushes, row["push"])
		if row["phase"] == Siege.Phase.HELD:
			won = true
			break
		if i % 240 == 0:
			kill_all()
		await ticks(1)
	ok("the night is held once the last push is down", won, row)
	ok("never too many at once", most <= Attacks.MOST_COMING and pushes >= 2, [most, pushes, size])


## The machine gun on the wall.
func _check_gun() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	bases.nights_held = 8
	if bases.tier_of("walk") == 0:
		ok("there is no gun without a walkway", not bases.place_or_upgrade("gun", -1), bases.last_error)
		bases.place_or_upgrade("walk", -1)
	ok("up goes a gun", bases.place_or_upgrade("gun", -1), bases.last_error)
	var gun: Node3D = bases._guns_up.values()[0]
	var player: CharacterBody3D = p.player
	var own: String = player.weapon
	var section: int = bases._guns_up.keys()[0]
	ok("not from the yard", not gun.attach(player))
	player.global_position = gun.stand().origin + Vector3.UP * 0.1
	player.velocity = Vector3.ZERO
	await ticks(20)
	ok("from the walkway one takes it", gun.attach(player) and player.gun_post == gun.mount and player.weapon == "", player.weapon)
	await ticks(30)
	ok("and stands behind it", player.global_position.distance_to(gun.stand().origin) < 0.05 and gun.taken())
	var rig: Node3D = player.camera_rig
	rig.yaw += 2.5
	await ticks(4)
	ok("it covers one side and no more", absf(gun.mount.yaw) <= gun.ASIDE + 0.01 and absf(gun._turned(rig)) <= gun.ASIDE + 0.05, [gun.mount.yaw, gun._turned(rig)])
	var foe := put(section, 9.0, 0.0, Zombie.Kind.BRUTE)
	foe.set_physics_process(false)
	var whole: float = foe.health
	for eyes: bool in [true, false]:
		rig.set_first_person(eyes)
		await ticks(50)
		var view := get_viewport().get_camera_3d()
		for i in 12:
			# As somebody would, by what is under the middle of the view.
			view = get_viewport().get_camera_3d()
			var to: Vector3 = view.global_basis.inverse() * (foe.aim_center() - view.global_position)
			rig.yaw += atan2(-to.x, -to.z)
			rig.pitch += atan2(to.y, Vector2(to.x, to.z).length())
			await ticks(3)
		ok("the view is along the sights" if eyes else "or over the shoulder", (view == gun._eye) == eyes)
		whole = foe.health
		Input.action_press("attack")
		await ticks(50)
		Input.action_release("attack")
		await ticks(4)
		ok("and it hits what is in the middle of it", foe.health < whole - 3.0 or foe.dead, [whole, foe.health])
		foe.health = maxf(foe.health, 20.0)
	var bag: Dictionary = gun.mount.bag()
	bag["mag"] = 3
	bag["reserve"] = 0
	var scrap := int(p.trading.scrap)
	Input.action_press("reload")
	await ticks(2)
	Input.action_release("reload")
	ok("out of belts, it takes scrap for one", int(p.trading.scrap) == scrap - gun.BELT_SCRAP and gun.mount.reloading > 0.0, [scrap, p.trading.scrap])
	await ticks(roundi(float(gun.mount.gun["reload"]) * 60.0) + 10)
	ok("and is full again", int(bag["mag"]) == 100, bag)
	bases._raise()
	await ticks(3)
	ok("building something does not take it away", is_instance_valid(gun) and player.gun_post == gun.mount)
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(10)
	ok("one steps away with their own gun in hand", player.gun_post == null and player.traversal == null and player.weapon == own and own != "" and not gun.taken() and get_viewport().get_camera_3d() == rig.camera, player.weapon)
	gun.attach(player)
	await ticks(30)
	gun.leave()
	# A second player at it, by where they stand and what their own game says.
	var friend: Node3D = p._remote_for(7)
	var words := {"w": "", "fl": true, "mg": [0.5, -0.2, 0.0]}
	var follow := func(count: int) -> void:
		for i in count:
			var on: Vector3 = gun.stand().origin + p._frame
			var way: Quaternion = gun.stand().basis.get_rotation_quaternion()
			friend.push_state({"p": [on.x, on.y, on.z], "q": [way.x, way.y, way.z, way.w]}.merged(words))
			await ticks(1)
	await follow.call(90)
	ok("a second player is seen at it", gun.mount.user == friend and absf(gun.mount.yaw - 0.5) < 0.05 and friend._post() == gun.mount, gun.mount.yaw)
	ok("and nobody else can take it", not gun.attach(player))
	words.erase("mg")
	await follow.call(60)
	ok("until they step away", not gun.taken() and friend._post() == null and gun.attach(player))
	p.remotes.erase(7)
	friend.queue_free()
	await ticks(30)
	bases.wear = {"w%d" % section: 100.0}
	bases._show_wear()
	await ticks(5)
	ok("it goes down with the wall, and lets go", bases._guns_up.is_empty() and player.gun_post == null and player.weapon == own and own != "", player.weapon)
	bases._shown_wear = {}  # As when it has just been loaded.
	bases._raise()
	ok("nor does it hang there when a base is loaded like that", bases._guns_up.is_empty(), bases._guns_up)
	bases.wear = {}
	bases._show_wear()
	ok("a second one stands at the back", bases.place_or_upgrade("gun", -1) and bases._guns_up.size() == 2, bases.last_error)
	gun = bases._guns_up.values()[1]
	var core: Vector3 = bases.core_at()
	ok("both look outwards", bases._guns_up.values().all(func(each: Node3D) -> bool: return (-each.basis.z).dot((each.position - core).slide(Vector3.UP).normalized()) > 0.6))
	# Somebody else's base, which is taken out of sight when another stands too near or one walks off.
	var row: Dictionary = bases.pack().duplicate(true)
	bases._follow_guest(77, row)
	var theirs: Node3D = bases.guests[77]
	theirs.stand(true)
	ok("a guest's guns stand with their base", theirs._guns_up.size() == 2, [theirs._guns_up, theirs._planted, theirs._near])
	theirs.stand(false)
	ok("and go with it", theirs._guns_up.is_empty() and theirs._ladders.is_empty())
	bases.guests.erase(77)
	theirs.queue_free()
	await clear_all()


## The walkway, the floodlights and the trench.
func _check_works() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	bases.nights_held = 0
	ok("nobody builds them before a night was held", not bases.place_or_upgrade("walk", -1) and not bases.place_or_upgrade("floods", -1) and not bases.place_or_upgrade("trench", -1), bases.last_error)
	bases.nights_held = 5
	for kind: String in ["walk", "floods", "trench"]:
		ok("then up goes %s" % kind, bases.place_or_upgrade(kind, -1), bases.last_error)
	await ticks(90)
	# On the planks, all the way along each side that has them.
	var held := 0
	var asked := 0
	for section in Catalog.SECTIONS:
		if not Works.has_deck(section):
			continue
		asked += 1
		var out := Catalog.section_out(section).rotated(Vector3.UP, bases._yaw)
		var at: Vector3 = bases.part_spot("w%d" % section) - out * 0.7
		at.y = bases.deck_top(section) + 0.3
		p.player.global_position = p.zone.to_global(at)
		p.player.velocity = Vector3.ZERO
		await ticks(25)
		var now: Vector3 = p.zone.to_local(p.player.global_position)
		held += int(absf(now.y - bases.deck_top(section)) < 0.2 and Attacks._flat(now, at) < 0.3)
	ok("one can stand on the walkway behind every section", held == asked, [held, asked])
	var eye: float = p.zone.to_local(p.player.camera_rig.global_position).y - bases.wall_top(27)
	ok("and sees over the edge", bases.wall_top(27) - bases.deck_top(27) < 1.2, eye)
	ok("ladders lead up to it", bases._ladders.keys().filter(func(key: String) -> bool: return key.begins_with("walk")).size() == 5, bases._ladders.keys())
	bases.wear = {"w10": 100.0}
	bases._show_wear()
	ok("where the wall is down the planks are too", bases.deck_top(10) == INF and is_finite(bases.deck_top(9)))
	bases.wear = {}
	bases._show_wear()
	# One that comes over the wall stands on it.
	await stand(bases._at + Vector3(2, 0, 5))
	var one := put(11, 1.2)
	bases.watch.attacks._send_over(bases, one, 11)
	await ticks(170)
	var stands: float = p.zone.to_local(one.global_position).y - bases.deck_top(11)
	ok("one that climbs the wall comes down on the planks", inside(one) and (absf(stands) < 0.4 or one.velocity.length() > 0.5), stands)
	await clear_all()
	# The light.
	bases.turn_flood(1)
	ok("a floodlight shines", bases.lit_side() == 1)
	bases.toggle_lamps()
	ok("unless the lights of the base are off", bases.lit_side() == -1)
	bases.toggle_lamps()
	await ticks(3)
	ok("on that side only", bases._root.get_node(^"Floods/Pole1/Shine").visible and not bases._root.get_node(^"Floods/Pole2/Shine").visible)
	ok("which a second player's game is told", bases.pack()["flood"] == 1 and bases.pack()["ditch"] == -1)
	await _begin_night()
	var row: Dictionary = siege.rows[0]
	bring(118.0)
	await until(func() -> bool: return attackers().size() >= 5, 4000)
	if row["rest"] == 0:
		siege.hold_back(siege.rows.find_key(row), 8)  # A small base draws so few that all of them come at once.
	await until(func() -> bool: kill_all(); return row["push"] >= 1, 3000)
	var out := Catalog.section_out(7).rotated(Vector3.UP, bases._yaw)
	var groups: Array = bases.watch.attacks.draw.groups
	ok("those who hung back come to the light", groups.size() == 1 and absf(angle_difference(groups[0]["side"], atan2(out.z, out.x))) < 0.01, groups)
	# The trench.
	var scrap := int(p.trading.scrap)
	ok("the trench is lit for scrap", bases.light_ditch(1) and bases.burning_side() == 1 and int(p.trading.scrap) == scrap - Works.LIGHT_UP and not bases.light_ditch(2))
	await ticks(3)
	ok("and burns where everybody sees it", bases._root.get_node_or_null(^"Blaze") != null and bases.pack()["ditch"] == 1)
	var core: Vector3 = bases.core_at()
	var spot := core + out * (Works.DITCH + 2.5)
	var beside := core + Catalog.section_out(14).rotated(Vector3.UP, bases._yaw) * (Works.DITCH + 2.5)
	var burnt := put(10, Works.DITCH - Catalog.COMPOUND + 2.5)
	var other := put(17, Works.DITCH - Catalog.COMPOUND + 2.5)
	var whole: float = burnt.health
	await until(func() -> bool: return not is_instance_valid(burnt) or burnt.dead or burnt.health < whole - 1.5, 60 * 9)
	ok("whoever goes through it burns", not is_instance_valid(burnt) or burnt.dead or burnt.health < whole - 1.5, burnt.health if is_instance_valid(burnt) else "dead")
	ok("and nobody on the other sides", is_instance_valid(other) and other.health > whole - 1.0 and other.get_meta(&"sears", 0.0) <= 0.0)
	other.set_physics_process(false)
	other.global_position = p.zone.to_global(spot - out * 2.5)
	var harm: float = other.health
	for i in 20:
		bases.watch.attacks._sear(0, bases, other, 0.1)
	harm -= other.health
	ok("and whoever stands in it burns no faster for that", harm > Works.SEARS * 3.0 and harm < Works.SEARS * 5.5, [harm, bases.burning_side(), other.dead, other.get_meta(&"sears", 0.0), (p.zone.to_local(other.global_position) - core).rotated(Vector3.UP, -bases._yaw)])
	await until(func() -> bool: return bases.ditch == Works.SOAKING, 60 * 20)
	ok("it burns out", bases.ditch == Works.SOAKING and bases.burning_side() < 0 and not bases.light_ditch(1))
	bases._ditch_left = 0.1
	await ticks(20)
	ok("and can be lit again", bases.ditch == Works.READY)
	siege.call_off(0)
	await clear_all()
	bases.save_state()
	bases.fitted = {}
	bases.flood = -1
	bases.load_state()
	ok("it is all kept on disk", bases.fitted == {"walk": 1, "floods": 1, "trench": 1} and bases.flood == 1, [bases.fitted, bases.flood])
