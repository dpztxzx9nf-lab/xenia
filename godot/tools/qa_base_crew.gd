extends "res://tools/qa_base_siege.gd"
## The nights on which people come for a base: when, how many, the truck, the charge on the wall, the
## bag, and each way that it can end. Alone, in the player's own world.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_crew.tscn -- --no-signin [--only=robbed,pulled,killed,beaten,bag,unseen,guns,hands,schedule]

const Crew := preload("res://scripts/player_bases/base_crew.gd")
const Npc := preload("res://scripts/raiders/raider_npc.gd")

var m: Node3D
var trail := PackedStringArray()


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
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
	m = p.get_node("Raiders")
	for squad in m.squads:
		squad.roles.clear()
		squad.rest = 1e9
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
	bases.gate_locked = true
	bases._raise()
	bases.nights_held = 3
	bases.stir = 420.0
	for part: Array in [["schedule", _check_schedule], ["robbed", _check_robbed], ["pulled", _check_pulled], ["killed", _check_killed], ["beaten", _check_beaten], ["bag", _check_bag], ["unseen", _check_unseen], ["guns", _check_guns], ["hands", _check_hands], ["handover", _check_handover]]:
		if only == "" or part[0] in only.split(","):
			await _tidy()
			await part[1].call()
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _tidy() -> void:
	for crew: Crew in siege.crews.duplicate():
		crew.quit()
	await ticks(30)
	siege.rows.clear()
	for squad in m.squads:
		m._put_away(squad)
		if "busy" in squad:
			squad.leave()
	bases.wear = {}
	bases._raise()
	bases.stash_hardware = 800
	bases.stash_scrap = 200
	await ticks(20)


## They are this many seconds away.
func send(seconds := 1.0) -> Crew:
	var crew := siege.begin_crew(0, 3)
	siege.rows[0]["eta"] = seconds
	return crew


## Out of their sight, but near enough that they come as people.
func hide() -> void:
	await stand(bases.core_at() + Vector3(0, 0, -150.0))


func row() -> Dictionary:
	return siege.rows.get(0, {})


func living() -> Array:
	return siege.crews[0].living() if not siege.crews.is_empty() else []


func at(who: Node3D) -> Vector3:
	return p.zone.to_local(who.global_position)


## Until something is so, with a word on each new thing that they do.
func follow(done: Callable, seconds: float) -> bool:
	var last := ""
	for i in int(seconds * 60.0):
		if done.call():
			return true
		if not siege.crews.is_empty():
			var crew := siege.crews[0]
			var words := "%s up=%d sect=%d fuse=%s blasts=%d carrier=%d loot=%s flees=%s" % [Crew.Stage.keys()[crew.stage], crew.left(), crew.section, crew.fuse > 0.0, crew.blasts, crew.carrier, crew.loot, crew._flees]
			if words != last:
				last = words
				print("  %5.1f %s" % [i / 60.0, words])
		await ticks(1)
	return done.call()


func _check_numbers() -> void:
	var core := Vector3(812.4, 10.0, -344.0)
	var nights := range(30).filter(func(night: int) -> bool: return Crew.comes(core, night, 5))
	ok("they come every third night", nights.size() == 10 and range(9).all(func(i: int) -> bool: return nights[i + 1] - nights[i] == Crew.EVERY), nights)
	ok("but never to a base that has yet to hold two", not range(30).any(func(night: int) -> bool: return Crew.comes(core, night, 1)))
	ok("more of them for a base that is known, and for more people", Crew.size_for(2, 1) == 3 and Crew.size_for(9, 1) == 5 and Crew.size_for(9, 4) == Crew.MOST)
	var way := Crew.place(0.0, Vector3(100, 0, 100), 0.0, 1.0, false)
	ok("the way in is as long as it is said to be", Crew._flat(way, Vector3(100, 0, 100)) > Crew.LANE)
	ok("what another game says of them is checked", Crew.checked([[1, 2], "x", range(Crew.PARTS).map(func(_i: int) -> int: return 99999)]).is_empty())


## By the clock: the third night is theirs, and the radio says so.
func _check_schedule() -> void:
	await stand(bases.core_at() + Vector3(2, 0, 5))
	var core: Vector3 = bases.core_at()
	var day: float = siege.day.call()
	var night := floori(p.zone.atmosphere._seconds / day) + 1
	while not Crew.comes(core, night, bases.nights_held):
		night += 1
	p.zone.atmosphere._seconds = Siege.arrives(core, night, day) - 900.0
	await ticks(20)
	ok("the board says who is expected", bases.watch.night.when_words(bases).begins_with("Raiders expected"), bases.watch.night.when_words(bases))
	p.zone.atmosphere._seconds = Siege.arrives(core, night, day) - Siege.LEAD + 1.0
	ok("a crew sets out in place of a horde", await until(func() -> bool: return not siege.crews.is_empty(), 300) and row()["slot"] == Siege.BY_ROAD, row())
	ok("and the radio says so", await until(func() -> bool: return said("raid_raiders"), 1500), told())
	var here := told()
	ok("with how many and from where", not here.is_empty() and here[0]["line"].contains("in a truck, from the"), here)
	ok("the next night is a horde's again", not Crew.comes(core, night + 1, bases.nights_held))


## Nobody stops them.
func _check_robbed() -> void:
	await hide()
	var crew := send(16.0)
	var cash: int = bases.stash_hardware
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK, 25.0)
	ok("they park and get out", crew.stage == Crew.Stage.WORK, crew.stage)
	ok("not in the yard and not far", Crew._flat(crew.stop, bases.core_at()) > 38.0 and Crew._flat(crew.stop, bases.core_at()) < 72.0, Crew._flat(crew.stop, bases.core_at()))
	await ticks(200)
	ok("all of them", living().size() == crew.size, living().size())
	ok("a truck is there to be seen, and to stand behind", bases.watch.night.show.shown.size() == 1 and is_instance_valid(bases.watch.night.show.shown.values()[0].body))
	ok("the charge goes on the wall", await follow(func() -> bool: return crew.fuse > 0.0, 60.0), crew.section)
	var part := "w%d" % crew.section
	ok("which takes a while to blow", await follow(func() -> bool: return bases.stage_of(part) == 2, 20.0), bases.wear)
	ok("and leaves everything else standing", bases.gaps().size() == 1, bases.wear)
	ok("somebody comes out with the bag", await follow(func() -> bool: return crew.carrier != 0, 90.0), living().map(func(one: Node3D) -> Vector3: return at(one) - bases.core_at()))
	ok("nothing is lost yet", bases.stash_hardware == cash, bases.stash_hardware)
	await ticks(20)
	ok("the bag is on the back of whoever has it", bases.watch.night.show.shown.values()[0].bag != null)
	ok("once the truck is gone it is", await follow(func() -> bool: return bases.stash_hardware < cash, 90.0) and bases.stash_hardware == cash - ceili(cash * 0.25), bases.stash_hardware)
	ok("and the night counts for nothing", bases.nights_held == 3)
	ok("the truck drives off", await follow(func() -> bool: return siege.crews.is_empty(), 30.0) and bases.watch.night.show.shown.is_empty())
	print("NEWS ", p.find_child("WorldNews", true, false).spoken)


func _check_pulled() -> void:
	await hide()
	var crew := send()
	await follow(func() -> bool: return crew.fuse > 0.0, 80.0)
	var sect := crew.section
	var spot := Crew.charge_at(bases, sect, 1.4)
	ok("not from inside", not siege.meddle(crew.id, "pull", Crew.charge_at(bases, sect, -1.0)))
	p.player.global_position = p.zone.to_global(spot + Vector3.UP * 0.1)
	await ticks(2)
	bases.watch.night.ask_crew(crew.id, "pull")
	ok("somebody outside pulls it off", crew.fuse <= 0.0 and bases.stage_of("w%d" % sect) == 0, crew.fuse)
	await hide()
	ok("and they try elsewhere", await follow(func() -> bool: return crew.section >= 0 and crew.section != sect, 40.0), [sect, crew.section])


func down(one: Node3D) -> void:
	m._on_player_hit(one, 40.0, Zombie.Zone.BODY)


func _check_killed() -> void:
	await hide()
	var crew := send()
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK and living().size() == crew.size, 30.0)
	var nights: int = bases.nights_held
	for one: Node3D in living():
		down(one)
	ok("with all of them down the night is held", await follow(func() -> bool: return bases.nights_held == nights + 1, 10.0), row())
	ok("and the truck stays", crew.stage == Crew.Stage.STAYS and is_instance_valid(bases.watch.night.show.shown[crew.id].truck))
	ok("nobody drops a crate as well", siege.crates.is_empty())
	ok("it is not searched from afar", not siege.meddle(crew.id, "search", crew.stop + Vector3(20, 0, 0)))
	await stand(crew.stop + Vector3(cos(crew.side), 0, sin(crew.side)) * 2.2)
	var before: int = p.loot._all_pickups().size()
	bases.watch.night.ask_crew(crew.id, "search")
	await ticks(10)
	ok("what is in it falls out", crew.open and p.loot._all_pickups().size() >= before + 6, [before, p.loot._all_pickups().size()])
	ok("once", not siege.meddle(crew.id, "search", crew.stop))


func _check_beaten() -> void:
	await hide()
	var crew := send()
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK and living().size() == crew.size, 30.0)
	var nights: int = bases.nights_held
	for one: Node3D in living().slice(1):
		down(one)
	ok("the last one gives up on it", await follow(func() -> bool: return crew._flees, 5.0))
	ok("and drives off with nothing", await follow(func() -> bool: return crew.stage == Crew.Stage.OFF, 40.0) and not crew.loot and bases.stash_hardware == 800, crew.loot)
	await ticks(30)
	ok("which counts as a night held", bases.nights_held == nights + 1)


func _check_bag() -> void:
	await hide()
	var crew := send()
	await follow(func() -> bool: return crew.carrier != 0, 180.0)
	await ticks(90)
	var who: Node3D = m._find(crew.carrier)
	down(who)
	ok("the bag falls where its bearer does", await follow(func() -> bool: return crew.bag.is_finite(), 3.0) and crew.bag.distance_to(at(who)) < 2.0, crew.bag)
	ok("somebody else goes for it", await follow(func() -> bool: return crew.carrier != 0, 40.0), crew.bag)
	for one: Node3D in living():
		down(one)
	ok("with nobody left all of it is safe", await follow(func() -> bool: return crew.stage == Crew.Stage.STAYS, 5.0) and bases.stash_hardware == 800, bases.stash_hardware)
	# And once more, for somebody who takes it back.
	await _tidy()
	crew = send()
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK, 30.0)
	crew.bag = Crew._on_ground(bases.core_at() + Vector3(0, 0, 30))
	ok("the owner can have it back", not siege.meddle(crew.id, "bag", crew.bag + Vector3(9, 0, 0)) and siege.meddle(crew.id, "bag", crew.bag + Vector3(1, 0, 0)) and not crew.bag.is_finite())


func _check_unseen() -> void:
	await stand(bases.core_at() + Vector3(-300, 0, -260))
	var crew := send()
	ok("with nobody near they take it all the same", await follow(func() -> bool: return crew.stage == Crew.Stage.OFF, 120.0) and crew.loot, crew._alone)
	ok("after about as long as it takes them otherwise", crew._alone > 60.0, crew._alone)
	ok("and nobody was ever in the scene", m.raiders.is_empty(), m.raiders.size())
	await _tidy()
	crew = send()
	await follow(func() -> bool: return crew._alone > 20.0, 60.0)
	await hide()
	ok("whoever hurries home still finds them at it", await follow(func() -> bool: return living().size() == crew.size, 20.0), living().size())
	await _tidy()
	await hide()
	crew = send()
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK and living().size() == crew.size, 30.0)
	var first: Node3D = crew.squad.members[0]
	crew.carrier = first.raider_id
	crew._to_truck(bases, first, crew.stop, 0.0)
	crew._away = Crew.AWAY_FOR + 1.0
	await stand(bases.core_at() + Vector3(0, 0, -900.0))
	ok("whoever sat in the truck already gets away with it", await follow(func() -> bool: return crew.stage == Crew.Stage.OFF and crew.loot, 10.0), crew.stage)
	await _tidy()
	await stand(bases.core_at() + Vector3(-300, 0, -260))
	crew = send()
	await follow(func() -> bool: return crew._alone > 1.0, 60.0)
	var used: RefCounted = crew.squad
	crew._due.clear()
	await follow(func() -> bool: return crew.stage == Crew.Stage.STAYS, 5.0)
	ok("once the guns got them all, others can be sent out", crew.stage == Crew.Stage.STAYS and crew.squad == null and not used.busy)


func _check_guns() -> void:
	bases._bays["2"] = {"kind": "turret", "tier": 1}
	bases._raise()
	await ticks(10)
	await hide()
	var crew := send()
	ok("the gun has power", bases.live_turrets() == [2], bases.live_turrets())
	ok("they shoot at the gun on its mast", await follow(func() -> bool: return float(bases.wear.get("b2", 0.0)) > 0.0, 60.0), [bases.wear, living().map(func(one: Node3D) -> Array: return [one.role, at(one) - bases.core_at(), one.mark - one.global_position, one._stuck, one._go.is_finite(), one.shots, one.has_target()])])
	var hurt := await follow(func() -> bool: return living().any(func(one: Node3D) -> bool: return one.health < one.max_health) or crew.left() < crew.size, 90.0)
	ok("and it at them", hurt)
	for one: Node3D in living().slice(1):
		down(one)
	var one: Node3D = living()[0] if not living().is_empty() else null
	if one:
		# Right behind the wall, and then a few steps out in the open.
		var gun: Vector3 = bases.bay_spot(2)
		var wall := Vector3.INF
		for i in Crew.Catalog.SECTIONS:
			var section: Vector3 = bases.part_spot("w%d" % i)
			if section.distance_to(gun) < wall.distance_to(gun):
				wall = section
		var out := (wall - bases.core_at()).slide(Vector3.UP).normalized()
		var seen := []
		for far: float in [0.9, 11.0]:
			var spot := Crew._on_ground(wall + out * far)
			one.global_position = p.zone.to_global(spot + Vector3.UP * 0.05)
			one.force_update_transform()
			PhysicsServer3D.body_set_state(one.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, one.global_transform)
			seen.append(bases._raider_near(2, 60.0) == one)
		ok("but not through the wall", seen == [false, true], seen)
	await stand(bases.core_at() + Vector3(3, 0, 6))
	bases._bays.erase("2")


## Another game runs them from now on, while a second crew is at somebody else's base.
func _check_handover() -> void:
	await hide()
	var other: RefCounted = m.spare_crew()
	other.busy = true
	var crew := send()
	other.busy = false
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK and living().size() == crew.size, 30.0)
	var ours: Array = crew.squad.members.duplicate()
	var stranger: Node3D = m.enlist(other, 0, 0, ours[0].global_position + Vector3(6, 0, 0), 0.0)
	other.roles.append(0)
	other.numbers.append(0)
	other.members.assign([stranger])
	var told := siege.pack()
	crew.squad.leave()
	siege.crews.clear()
	siege.rows.clear()
	siege.adopt(told["rows"], [], 0.0, told["crews"])
	var now: Crew = siege.crews[0] if not siege.crews.is_empty() else null
	ok("they carry on for whoever runs them next", now != null and now.stage == Crew.Stage.WORK and now.squad.members.size() == ours.size() and ours.all(func(one: Node3D) -> bool: return one in now.squad.members and one.squad == now.squad), [told["crews"]])
	ok("and those at another base stay there", stranger.squad == other and other.members == [stranger])
	down(stranger)
	var last: Node3D = now.squad.members[-1]
	now.squad.members.erase(last)
	m.raiders.erase(last)
	last.queue_free()
	now._due.assign([last.role])  # As if one still sat in the truck.
	told = siege.pack()
	now.squad.leave()
	siege.crews.clear()
	siege.rows.clear()
	siege.adopt(told["rows"], [], 0.0, told["crews"])
	now = siege.crews[0]
	ok("whoever had yet to get out still does", await follow(func() -> bool: return now.squad.members.size() == ours.size() and now._due.is_empty(), 5.0), told["crews"])
	var first: Node3D = now.squad.members[0]
	now.carrier = first.raider_id
	now.charges = 1
	now._shunned[3] = true
	told = siege.pack()
	now.squad.leave()
	siege.crews.clear()
	siege.rows.clear()
	siege.adopt(told["rows"], [], 0.0, told["crews"])
	now = siege.crews[0]
	ok("a charge that was pulled is gone for the next game too", now.charges == 1 and now._shunned.keys() == [3], [now.charges, now._shunned])
	ok("the bag is where the one who has it is", now.carrier == first.raider_id and now._bag_was.distance_to(at(first)) < 0.1, now._bag_was)
	now._to_truck(bases, first, now.stop, 0.0)
	told = siege.pack()
	now.squad.leave()
	siege.crews.clear()
	siege.rows.clear()
	siege.adopt(told["rows"], [], 0.0, told["crews"])
	now = siege.crews[0]
	ok("what is in the truck stays in it, with whoever sits there", now.loot and now._aboard == 1 and now._flees and now.squad.members.size() == ours.size() - 1, told["crews"])
	ok("and they drive off with it", await follow(func() -> bool: return now.stage == Crew.Stage.OFF and now.loot, 60.0))
	await _tidy()
	crew = send()
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK and living().size() == crew.size, 30.0)
	now = crew
	ok("they still get to the wall", await follow(func() -> bool: return now.fuse > 0.0, 90.0))
	told = siege.pack()
	now.squad.leave()
	siege.crews.clear()
	siege.rows.clear()
	siege.adopt(told["rows"], [], Crew.FUSE + 1.0, told["crews"])
	now = siege.crews[0]
	ok("a charge that was due while nobody ran them still goes off", now.fuse > 0.0 and await follow(func() -> bool: return now.blasts == 1, 3.0))
	for one: Node3D in living():
		down(one)
	await follow(func() -> bool: return now.stage == Crew.Stage.STAYS, 10.0)
	told = siege.pack()
	siege.adopt([], [], 3.0, told["crews"])
	now = siege.crews[0] if siege.crews.size() == 1 else null
	ok("a truck that was left is still there for the next game", now != null and now.stage == Crew.Stage.STAYS and now.id == crew.id and siege.meddle(now.id, "search", now.stop))
	now._solid = Crew.solid(p.zone, now.stop, now.side, now.hand)  # As on the server.
	var block := now._solid
	now.age = Crew.LIES
	await ticks(30)
	ok("nothing is left to walk into once the truck has gone", not is_instance_valid(block) and siege.crews.is_empty())
	await _tidy()
	crew = send()
	await follow(func() -> bool: return crew.stage == Crew.Stage.WORK and living().size() == crew.size, 30.0)
	var behind: Array = crew.squad.members.duplicate()
	crew.squad.leave()
	crew.squad = null
	siege.crews.clear()
	siege.rows.clear()
	m._take_over()  # As if their truck had gone, and the game that ran them after it.
	var them: RefCounted = behind[0].squad
	ok("those a truck left behind are nobody's to send out again", them.busy and them.roles.size() == behind.size() and m.spare_crew() != them and them.way_home != Vector2.ZERO)
	for one: Node3D in behind:
		down(one)
	await ticks(60)
	ok("until the last of them is gone", not them.busy and them.roles.is_empty())
	crew = send()
	await follow(func() -> bool: return crew._alone > 1.0 or crew.stage == Crew.Stage.WORK, 30.0)
	crew.section = 0
	crew.fuse = 5.0
	crew._leave_truck()
	ok("no charge ticks on once nobody is left", crew.fuse <= 0.0 and crew.section < 0 and int(crew.pack()[8]) == -1)


## Nobody lets go of a gun, whatever they do and also when they are shot.
func _check_hands() -> void:
	await hide()
	var crew := send()
	var usual := {}  # Where the right hand is on each gun, seen from that gun.
	var worst := {}
	var struck := {}
	var frame := 0
	while crew.stage != Crew.Stage.OFF and frame < 60 * 110:
		frame += 1
		await get_tree().process_frame
		for one: Npc in living():
			var body := one.humanoid
			if body == null or not body._posed or not body._carries_long_gun() or body._reload_phase >= 0.0 or body._rifle.bolt_reach() > 0.0:
				continue
			if frame % 240 == 0:
				one._hurt_wait = 0.0
				one.show_hit()
				struck[one.raider_id] = body.is_reacting()
			var hand: Vector3 = body._gun_frame().affine_inverse() * body._bone_xf_world("hand_r").origin
			if not usual.has(one.raider_id):
				usual[one.raider_id] = hand
			var off := hand.distance_to(usual[one.raider_id])
			if off > float(worst.get(body._weapon, [0.0])[0]):
				worst[body._weapon] = [snappedf(off, 0.001), body._clip, body.is_reacting(), one.busy_hands, one.aiming, snappedf(one._pace_now(), 0.1)]
	ok("they flinch when they are shot", not struck.is_empty() and struck.values().all(func(yes: bool) -> bool: return yes), struck)
	ok("and the hand stays on the gun all the while", not worst.is_empty() and worst.values().all(func(far: Array) -> bool: return far[0] < 0.06), worst)
