extends "res://tools/qa_base_siege.gd"
## How the horde of the night goes about it: that it comes in pushes and from other sides, climbs where
## enough of them lean on one section, can be shot off the wall, that the heavy ones go for the gate,
## that one screams from far off and brings more, and that a wall can be shored up in the middle of it.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_night_tactics.tscn -- --no-signin [--only=climb,spikes,brute,brace,pushes]

const Tactics := preload("res://scripts/player_bases/night_tactics.gd")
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
	p.trading.add_cash(9000, "QA")
	p.trading.add_scrap(3000, "QA")
	for each: Array in [["walls", -1], ["vault", 4], ["generator", 0], ["home", 8]]:
		ok("up goes %s" % each[0], bases.place_or_upgrade(each[0], each[1]), bases.last_error)
	bases.nights_held = 4
	for part: Array in [["climb", _check_climb], ["spikes", _check_spikes], ["brute", _check_brute], ["brace", _check_brace], ["pushes", _check_pushes]]:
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
		bases._asked[50] = {"peer": 7, "what": "brace", "cash": 0, "scrap": 5, "spent": "", "put": 0, "do": ""}
		bases._hear_answer(7, {"n": 50, "ok": good, "why": ""})
	ok("scrap comes back only when it was refused", int(p.trading.scrap) == scrap + 5, [scrap, p.trading.scrap])
	bases.shared = was[0]
	bases.crew = was[1]
	bases.mend()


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
