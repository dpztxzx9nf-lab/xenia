extends Node
## The living settlement, played through in the real open world: the beacon, both ways in, the five
## jobs, what keeps people, getting them back on their feet, and raiders who change sides.
## godot --headless --path godot res://scenes/qa/qa_living_settlement.tscn -- --no-signin
## Add --part=beacon, arrivals, jobs, upkeep, revive, raiders or save to run one part of it.

const Manager := preload("res://scripts/settlement/settlement_manager.gd")
const Survivor := preload("res://scripts/settlement/settlement_survivor.gd")
const Stations := preload("res://scripts/settlement/settlement_stations.gd")
const Beacon := preload("res://scripts/settlement/settlement_beacon.gd")
const Raiders := preload("res://scripts/raiders/raider_manager.gd")
const Raider := preload("res://scripts/raiders/raider_npc.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")

const FAST := 5  # Times real time. Each physics step stays as long as it is in the game.
const HERE := 0
const CLAIMS := "user://qa_settlement_bases.json"
const Role := Stations.Role
const State := Survivor.State

var p: Node3D
var s: Manager
var c: Bases
var m: Raiders
var fails := 0
var checks := 0
var next_id := 9400
var _started := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	checks += 1
	fails += 0 if good else 1


func _ready() -> void:
	_started = Time.get_ticks_msec()
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 60 * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	seed(7)
	Bases.save_path = CLAIMS
	_forget_claims()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	s = p.get_node("Settlement")
	c = p.clan_bases
	m = p.get_node("Raiders")
	s.dice.seed = 7
	m.dice.seed = 7
	s.answers = false
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.day_length_seconds = 1.0e9
	clear_all()
	await ticks(10)
	c.claim(HERE, "HAVEN", 3)
	stand(Vector3(2.0, 0.2, 7.0))
	await ticks(10)
	var due := 0
	for part: Array in [["beacon", _check_beacon], ["arrivals", _check_arrivals], ["jobs", _check_jobs], ["upkeep", _check_upkeep], ["revive", _check_revive], ["raiders", _check_raiders], ["save", _check_save]]:
		if _part(part[0]):
			due += 1
			tidy()
			var from := Time.get_ticks_msec()
			var steps := Engine.get_physics_frames()
			await part[1].call()
			due -= 1
			print("     ", part[0], " took ", (Time.get_ticks_msec() - from) / 1000.0, " s for ", (Engine.get_physics_frames() - steps) / 60, " s of the game")
	ok("every part ran to its end", due == 0 and checks > 0, checks)
	remove_child(p)
	p.queue_free()
	await ticks(3)
	_forget_claims()
	print("%s  qa_living_settlement  fails=%d  (%.0f s)" % ["PASS" if fails == 0 else "FAIL", fails, (Time.get_ticks_msec() - _started) / 1000.0])
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func _forget_claims() -> void:
	if FileAccess.file_exists(CLAIMS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CLAIMS))


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Physics steps until something is true, and whether it came to that. Seconds are the game's.
func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


## Drawn frames, for what is worked out in them: the prompts.
func frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


func clear_all() -> void:
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i].rest = 9999.0


## Nobody about, no noise, and the player whole.
func tidy() -> void:
	clear_all()
	for zombie: Node in p._zombies.values():
		p._retire(zombie)
	p._zombies.clear()
	for squad in m.squads:
		m._put_away(squad)
		squad.roles.clear()
		squad.rest = 99999.0
		squad.curiosity = 0.0
		squad._heard.clear()
	for raider in m.raiders:
		raider.queue_free()
	m.raiders.clear()
	for pack in m.packs:
		pack.queue_free()
	m.packs.clear()
	for who in s.settlers:
		who.queue_free()
	if s.havens.has(HERE):
		s.havens[HERE].broadcast(false)
	s._larders.clear()
	s.roster.close()
	WorldStimuli._sounds.clear()
	p.player.health = 100.0
	p.player.velocity = Vector3.ZERO


## Puts the player in the yard.
func stand(local: Vector3, look := Vector3.ZERO) -> void:
	p.player.global_position = p._open_ground(c.spot_of(HERE, local))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face(s.yard(HERE, look) - p.player.global_position)


func face(way: Vector3) -> void:
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.look_yaw = p.player.camera_rig.yaw


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	await get_tree().process_frame


## Somebody who already lives here, standing at a place in the yard.
func resident(called: String, role: int, at: Vector3) -> Survivor:
	var who := s.enlist(HERE, s.floor_at(s.yard(HERE, at)), called)
	who.set_meta(&"home", true)
	who.settle()
	s.assign(who, role)
	return who


func radio_noise() -> WorldStimuli.Stimulus:
	for noise in WorldStimuli._sounds:
		if noise.kind == WorldStimuli.Kind.RADIO and noise.source == s.havens[HERE].get_instance_id() and noise.until > WorldStimuli.now():
			return noise
	return null


# The beacon

func _check_beacon() -> void:
	c.set_power(HERE, false)
	var haven: Beacon = s.havens[HERE]
	ok("a held compound has a shortwave set and bunks", haven.radio != null and haven.bunks.size() == Beacon.BUNKS and haven.radio.is_inside_tree())
	ok("no beacon without power", not s.set_beacon(HERE, true) and not haven.on_air and radio_noise() == null)
	var near: Raiders.Patrol = m.squads[0]
	var far: Raiders.Patrol = m.squads[1]
	var middle := m.flat(s.yard(HERE, Vector3.ZERO))
	for squad: Raiders.Patrol in [near, far]:
		squad.muster(m.dice)
	near.spot = middle + Vector2(330, 0)
	near.points.assign([near.spot + Vector2(200, 0), near.spot + Vector2(240, 0)])
	near.leg = 0
	far.spot = middle + Vector2(1600, 0)
	far.points.assign([far.spot, far.spot + Vector2(60, 0)])
	far.leg = 0
	c.set_power(HERE, true)
	# With the key, at the set, as a player does it.
	stand(Beacon.SET_AT + Vector3(0, 0.2, 0.95), Beacon.SET_AT)
	await ticks(6)
	await frames()
	ok("the set offers the roster", s.offered().contains("Shortwave Radio"), s.offered())
	await press()
	ok("and opens it", s.roster.visible and s.roster.base == HERE and p.player.overlay_locked)
	var start: Button = s.roster._actions.get_child(0)
	ok("with the beacon's switch", start.text == "Start Beacon", start.text)
	start.pressed.emit()
	await ticks(4)
	var noise := radio_noise()
	ok("power on: the beacon goes on the air", haven.on_air)
	ok("and is real radio noise for WorldStimuli", noise != null and noise.radius == Beacon.NOISE and noise.position.distance_to(haven.radio.global_position) < 4.0, noise.radius if noise else "none")
	await press()
	ok("the key shuts the screen", not s.roster.visible and not p.player.overlay_locked)
	var before := near.spot.distance_to(middle)
	ok("raiders in range grow curious", await until(func() -> bool: return near.curiosity >= Raiders.Patrol.NOSY, 40.0), "%.2f" % near.curiosity)
	before = near.spot.distance_to(middle)
	await until(func() -> bool: return near.spot.distance_to(middle) < before - 3.0, 8.0)
	ok("and turn off their route towards it", near.spot.distance_to(middle) < before - 2.0, "%.0f m to %.0f m" % [before, near.spot.distance_to(middle)])
	ok("others far away know nothing", far.curiosity == 0.0, far.curiosity)
	near.spot = middle + Vector2(0, 100)
	m.bring(near)
	ok("a squad that is here comes to look", await until(func() -> bool: return near.mood == Raiders.Patrol.Mood.ALERT and near.focus.distance_to(middle) < 12.0, 4.0), near.mood)
	c.set_power(HERE, false)
	await ticks(4)
	ok("a blackout takes it off the air at once", not haven.on_air and radio_noise() == null)


# Coming in

func _check_arrivals() -> void:
	c.set_power(HERE, true)
	s.set_beacon(HERE, true)
	stand(Vector3(2.0, 0.2, 7.0), Vector3(0, 0, 20))
	# The timer itself brings somebody.
	s.answers = true
	s.larder(HERE)["answer"] = 0.1
	ok("the beacon is answered", await until(func() -> bool: return s.expected(HERE).size() == 1, 3.0))
	s.answers = false
	for who in s.settlers:
		who.queue_free()
	await ticks(2)
	# Both ways in at once: one on the road, and one beside a flare.
	var walker := s.come_by_road(HERE, 62.0)
	var from := s.gap_to_player(walker.global_position)
	var log := {"last": walker.global_position, "longest": 0.0, "walked": 0.0, "steps": 0, "solid": 0, "tall": 0.0}
	var watch := _log_walk.bind(walker, log)
	get_tree().physics_frame.connect(watch)
	var lost := s.light_flare(HERE, 30.0)
	ok("another waits outside", lost != null and lost.state == State.DISTRESS and not s.in_yard(HERE, lost.global_position))
	var lit := await until(func() -> bool: return not RoadFlare.burning().is_empty(), 3.0)
	var flare: RoadFlare = RoadFlare.burning()[0] if lit else null
	ok("and sends up a red flare with light and smoke", lit and flare.global_position.distance_to(lost.global_position) < 25.0 and flare._light.light_color == RoadFlare.GLOW and flare._smoke.multimesh.instance_count > 0)
	ok("which infected can see too", lit and WorldStimuli._lures.has(flare.get_instance_id()))
	ok("the radio lists it", p.radio.scan_alerts().any(func(row: Dictionary) -> bool: return row["title"] == "SURVIVOR FLARE"))
	var out := (lost.global_position - s.yard(HERE, Vector3.ZERO)).slide(Vector3.UP).normalized()
	# Close by, so no origin has to move and the walker's steps stay comparable.
	p.player.global_position = s.floor_at(lost.global_position + out * 1.6)
	await ticks(8)
	await frames()
	ok("the player is asked to lead them", s.offered().contains("Lead"), s.offered())
	await press()
	ok("and they follow", lost.state == State.ESCORT)
	var way := s.route(HERE, s.world_of(p.player.global_position), c.spot_of(HERE, Vector3(0, 0, 6.0)))
	for i in 60 * 60:
		if lost.state != State.ESCORT:
			break
		if not way.is_empty() and lost.global_position.distance_to(p.player.global_position) < 6.0:
			var next := s.scene_of(way[0])
			var gap: Vector3 = (next - p.player.global_position).slide(Vector3.UP)
			if gap.length() < 0.6:
				way.pop_front()
			else:
				p.player.global_position = s.floor_at(p.player.global_position + gap.normalized() * 3.4 / 60.0)
				p.player.velocity = Vector3.ZERO
		await get_tree().physics_frame
	ok("all the way home", lost.resident() and s.in_yard(HERE, lost.global_position) and s.people(HERE).has(lost), s.in_yard_space(HERE, lost.global_position))
	await until(func() -> bool: return walker.state != State.TREK, 60.0)
	get_tree().physics_frame.disconnect(watch)
	ok("somebody sets out from far down the road", walker.origin == "road" and from > 45.0, "%.0f m" % from)
	ok("walks all the way, a step at a time", log["walked"] > 35.0 and log["longest"] < 0.45, "%.0f m, longest step %.2f m" % [log["walked"], log["longest"]])
	ok("on real ground", log["solid"] > log["steps"] / 2, "%d of %d steps" % [log["solid"], log["steps"]])
	ok("and is as tall as a person", log["tall"] > 1.4 and log["tall"] < 1.75, "head joint at %.2f m" % log["tall"])
	ok("and joins the compound", s.people(HERE).has(walker) and s.in_yard(HERE, walker.global_position) and walker.role == Role.NONE, s.in_yard_space(HERE, walker.global_position))


func _log_walk(walker: Survivor, log: Dictionary) -> void:
	if walker.state != State.TREK:
		return
	var part: float = walker.global_position.distance_to(log["last"])
	log["last"] = walker.global_position
	log["longest"] = maxf(log["longest"], part)
	log["walked"] += part
	log["steps"] += 1
	log["solid"] += int(walker.is_on_floor())
	if walker.humanoid and log["steps"] > 400:
		var bones: Skeleton3D = walker.humanoid._dst
		# The most of it, as a stride dips and leans.
		log["tall"] = maxf(log["tall"], (bones.global_transform * bones.get_bone_global_pose(bones.find_bone("Head")).origin).y - walker.global_position.y)


# The five jobs

func _check_jobs() -> void:
	c.set_power(HERE, true)
	stand(Vector3(2.0, 0.2, 7.6))
	var trade: Node = p.trading
	trade.scrap = 100
	trade.cash = 50
	var unit: Node3D = c.greenhouses.units[HERE]
	for i: int in unit.beds.size():
		unit.beds[i] = {"crop": "stamina_root", "grown": 0.1, "water": 1.0}
	unit.beds[0] = {"crop": "med_herb", "grown": 1.0, "water": 1.0}
	unit.beds[1] = {"crop": "sun_hemp", "grown": 0.2, "water": 0.05}
	unit.beds[2] = {"crop": "", "grown": 0.0, "water": 0.5}
	unit.barrel = 1.0
	c.greenhouses.satchel.add_seeds("sun_hemp", 3)
	var forge: Dictionary = c.foundry.rows[HERE]
	forge["tier"] = 2
	forge["salvage"] = 0
	forge["tray"].add("steel", 2)
	(forge["line"] as Array).clear()
	c.stash.supplies = {"ammo": 9, "armor": 0, "meds": 0}
	var botanist := resident("Mina", Role.NONE, Vector3(0.0, 0, 5.6))
	# One is given their job by hand, with the key.
	botanist.set_physics_process(false)
	for i in 20:
		p.player.global_position = s.floor_at(botanist.global_position + botanist.global_basis.z * 1.3)
		face(botanist.global_position - p.player.global_position)
		await frames(1)
		if s.offered().contains(botanist.full_name):
			break
	ok("somebody looked at can be spoken to", s.offered().contains("Talk to"), s.offered())
	await press()
	ok("and shows who they are", s.roster.visible and s.roster.page == s.roster.Page.PERSON and s.roster._list.get_child_count() == 6, [s.roster._title.text, s.roster._list.get_child_count()])
	var chosen: Survivor = s.roster.person
	for button in s.roster._list.get_children():
		if button is Button and (button as Button).text.contains("Botanist") and chosen == botanist:
			(button as Button).pressed.emit()
			break
	botanist.set_physics_process(true)
	ok("a press gives them the station", botanist.role == Role.BOTANIST)
	s.roster.close()
	var buggy: Node3D = p.buggies[p.buggies.keys()[0]]
	buggy.global_position = c.garage.bay_of(HERE)["bay"].global_position + Vector3.UP * 0.7
	buggy.global_basis = c.garage.bay_of(HERE)["bay"].global_basis.orthonormalized()
	buggy.velocity = Vector3.ZERO
	buggy.fuel = 30.0
	buggy.health = 40.0
	await ticks(20)
	ok("a vehicle stands on the lift", c.garage.vehicle_on_bay(HERE) == buggy)
	var machinist := resident("Tomas", Role.MACHINIST, Vector3(2.0, 0, 6.6))
	var mechanic := resident("Niko", Role.MECHANIC, Vector3(-2.0, 0, 7.4))
	var seller := resident("Rhea", Role.QUARTERMASTER, Vector3(-3.0, 0, 6.8))
	var guard := resident("Rowan", Role.GUARD, Vector3(1.0, 0, 6.2))
	ok("the yard is felt out", await until(func() -> bool: return s.grid_of(HERE) != null, 5.0))
	for row: Array in [["greenhouse", Role.BOTANIST], ["foundry", Role.MACHINIST], ["garage lift", Role.MECHANIC], ["market dock", Role.QUARTERMASTER]]:
		var at: Vector3 = s.stations.post(HERE, row[1], 0, 0)[0]
		ok("the %s can be walked to from the gate" % row[0], s.reachable(HERE, at), at)
	ok("and so can the watchtower", s.reachable(HERE, s.tower_foot(HERE)), s.tower_foot(HERE))
	stand(Vector3(2.0, 0.2, 7.6))
	var ammo_before := int(c.stash.supplies["ammo"])
	ok("the botanist harvests into the larder", await until(func() -> bool: return int(s.larder(HERE)["crops"].get("med_herb", 0)) >= 2, 60.0), [botanist.condition(), s.in_yard_space(HERE, botanist.global_position), s.larder(HERE)["crops"]])
	ok("inside the glass house", unit.inside(unit.to_local(botanist.global_position)), unit.to_local(botanist.global_position))
	ok("waters what is dry", await until(func() -> bool: return float(unit.beds[1]["water"]) > 0.8, 40.0), unit.beds[1])
	ok("and plants what is empty", await until(func() -> bool: return unit.beds[2]["crop"] != "", 40.0), unit.beds[2])
	ok("the machinist breaks Scrap down for it", trade.scrap < 100, trade.scrap)
	ok("and makes ammo for the Clan Stash", await until(func() -> bool: return machinist.rounds_done >= 1 and int(forge["tray"].count("steel")) < 2 and _made_ammo(ammo_before, seller), 80.0), [c.stash.supplies, forge["line"], machinist.condition()])
	ok("the mechanic refuels and repairs the buggy", await until(func() -> bool: return buggy.fuel > 45.0 and buggy.health > 55.0, 50.0), "fuel %.0f, engine %.0f, %s" % [buggy.fuel, buggy.health, mechanic.condition()])
	ok("the quartermaster turns surplus into Cash", await until(func() -> bool: return s.earned > 0, 60.0) and trade.cash >= 50 + s.earned, "$%d, %s" % [s.earned, seller.condition()])
	ok("and keeps what the compound needs", int(c.stash.supplies["ammo"]) >= Stations.KEEP["ammo"], c.stash.supplies)
	ok("the guard climbs to the deck of the tower", await until(func() -> bool: return guard.on_deck(), 40.0) and guard.global_position.y - s.yard(HERE, Vector3.ZERO).y > 5.0, s.in_yard_space(HERE, guard.global_position))
	next_id += 1
	p._packs[0].left += 1
	var at := s.floor_at(s.yard(HERE, Vector3(-10.0, 0.5, -34.0)))
	at.y = s.scene_of(Vector3(0, s.ground_height(s.world_of(at)), 0)).y + 0.1
	var foe: Zombie = p._make_zombie(next_id, at, false, 0, false, 0)
	ok("sees an infected coming", await until(func() -> bool: return guard.target == foe, 6.0), guard.condition())
	var ammo_heard := await until(func() -> bool: return guard.shots > 0, 6.0)
	ok("fires real rounds that everybody hears", ammo_heard and WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.GUNSHOT and noise.source == guard.get_instance_id()), guard.shots)
	ok("with a flash and a tracer from the muzzle", await until(func() -> bool: return guard._shots.emissions > 0, 3.0), guard._shots.emissions)
	ok("and brings it down", await until(func() -> bool: return not is_instance_valid(foe) or foe.dead, 30.0) and guard.hits > 0, "%d shots, %d hits" % [guard.shots, guard.hits])
	buggy.global_position = s.yard(HERE, Vector3(0, 1.0, 24.0))


## The quartermaster may already have sold some of it, so count what left the foundry too.
func _made_ammo(before: int, seller: Survivor) -> bool:
	return int(c.stash.supplies["ammo"]) > before - Stations.MOST_SOLD * seller.rounds_done and s.stations._made.get(HERE, 0) > 0 and c.foundry.rows[HERE]["tray"].count("ammo") == 0 and (c.foundry.rows[HERE]["line"] as Array).all(func(job: Dictionary) -> bool: return job["id"] != "ammo" or float(job["left"]) > 0.0)


# What keeps them

func _check_upkeep() -> void:
	c.set_power(HERE, true)
	stand(Vector3(2.0, 0.2, 7.0))
	var team: Array[Survivor] = []
	for i in 7:
		team.append(resident("Crew%d" % i, Role.MACHINIST if i else Role.QUARTERMASTER, Vector3(-3.0 + i, 0, 7.0)))
	ok("six beds for seven people", s.has_bunk(team[5]) and not s.has_bunk(team[6]))
	var store := s.larder(HERE)
	store["rations"] = 7
	store["crops"] = {"med_herb": 3}
	store["meal"] = 0.4
	await until(func() -> bool: return store["meal"] > 1.0, 3.0)
	ok("everybody eats a ration", s.rations(HERE) == 3 and team.all(func(who: Survivor) -> bool: return who.fed), s.rations(HERE))
	s.serve_meal(HERE)
	ok("with the larder bare some go hungry", s.rations(HERE) == 0 and team.filter(func(who: Survivor) -> bool: return not who.fed).size() == 4)
	p.trading.cash = Manager.WAGE * 7 + 5
	store["pay"] = 0.4
	await until(func() -> bool: return store["pay"] > 1.0, 3.0)
	ok("wages come out of the player's Cash", p.trading.cash == 5 and team.all(func(who: Survivor) -> bool: return who.paid), p.trading.cash)
	s.pay_wages(HERE)
	ok("and when it runs out they go unpaid", p.trading.cash == 5 and team.all(func(who: Survivor) -> bool: return not who.paid))
	team[0].fed = true
	team[0].paid = true
	for who: Survivor in [team[0], team[5]]:
		who.morale = 50.0
	team[5].fed = false
	await ticks(150)
	ok("morale follows how they are kept", team[0].morale > 50.0 and team[5].morale < 50.0 and s.zeal(team[5]) < s.zeal(team[0]), "%.1f and %.1f" % [team[0].morale, team[5].morale])
	# The panel, from the terminal's own button.
	c.terminal.open_for(HERE, "Farm", "HAVEN", 0, true)
	c.terminal._people.pressed.emit()
	await ticks(3)
	var labels: Array = s.roster._rows.get(team[5].survivor_id, [])
	ok("the terminal opens the Compound Roster", s.roster.visible and not c.terminal.is_open() and s.roster._title.text.contains("COMPOUND ROSTER"), s.roster._title.text)
	ok("it says what the compound has", s.roster._facts.text.contains("Bunks 6 / 6") and s.roster._facts.text.contains("Power ON") and s.roster._facts.text.contains("Rations 0"), s.roster._facts.text)
	ok("and how each of them is", labels.size() == 3 and labels[0].text.contains("Crew5") and labels[0].text.contains("Foundry Machinist") and labels[1].text.contains("Health") and labels[1].text.contains("Stamina") and labels[2].text.contains("Bunk 6, powered") and labels[2].text.contains("HUNGRY") and labels[2].text.contains("UNPAID"), [labels[1].text, labels[2].text] if labels.size() == 3 else labels)
	var swap: Button = (s.roster._list.get_child(5) as Control).find_children("*", "Button", true, false)[0]
	swap.pressed.emit()
	ok("its buttons swap a station", team[5].role == Role.MECHANIC, team[5].title())
	s.roster.close()
	# Off to bed.
	team[1].stamina = 5.0
	ok("the tired go and sit on their bunk", await until(func() -> bool: return team[1]._seated, 45.0) and team[1].state == State.REST, [team[1].condition(), s.in_yard_space(HERE, team[1].global_position)])
	var had := team[1].stamina
	await ticks(120)
	var with_power := team[1].stamina - had
	c.set_power(HERE, false)
	had = team[1].stamina
	await ticks(120)
	ok("and sleep better with the power on", with_power > 1.0 and with_power > (team[1].stamina - had) * 1.5, "%.1f and %.1f" % [with_power, team[1].stamina - had])
	team[1].stamina = 95.0
	ok("then go back to work", await until(func() -> bool: return team[1].state == State.DUTY, 3.0))
	team[6].morale = 2.0
	ok("whoever has had enough leaves", await until(func() -> bool: return team[6].state == State.LEAVING, 2.0))


# Down and up again

func _check_revive() -> void:
	c.set_power(HERE, true)
	stand(Vector3(2.0, 0.2, 7.0))
	var hurt := resident("Imani", Role.NONE, Vector3(2.0, 0, 5.6))
	await ticks(5)
	p.survival.satchel.bandages = 0
	while p.logistics.pack.count("medkit") > 0:
		p.logistics.pack.spend("medkit")
	next_id += 1
	p._packs[0].left += 1
	var biter: Zombie = p._make_zombie(next_id, hurt.global_position + Vector3(6, 0.1, 0), false, 0, false, 0)
	p._pick_targets()
	ok("infected go for settlers", biter.player == hurt, biter.player)
	var had := hurt.health
	biter.arena_attack.call(hurt, 12.0)
	ok("and their blows land", is_equal_approx(hurt.health, had - 12.0), hurt.health)
	p._zombies.erase(next_id)
	p._retire(biter)
	hurt.take_bite(500.0)
	ok("no health left: down and bleeding", hurt.down and not hurt.dead and hurt.bleed_left > 70.0 and hurt.is_down())
	await ticks(20)
	ok("lying down, with a count over them", hurt.humanoid._downed and hurt.humanoid._clip == "Death01" and hurt.tag_text().contains("IS DOWN") and hurt._tag.visible, hurt.tag_text())
	var was := hurt.bleed_left
	await ticks(60)
	ok("the count runs down", hurt.bleed_left < was - 0.8, "%.1f" % hurt.bleed_left)
	p.player.global_position = s.floor_at(hurt.global_position + Vector3(0, 0, 1.2))
	await _hold(3.2)
	ok("empty hands help nobody", hurt.down and s.offered().contains("needs a bandage"), s.offered())
	p.survival.satchel.add_bandages(1)
	await _hold(1.0)
	ok("a short press is not enough", hurt.down and p.survival.satchel.bandages == 1, s.offered())
	await _hold(3.2)
	ok("holding the key with a bandage brings them back", not hurt.down and hurt.health > 30.0 and p.survival.satchel.bandages == 0 and not hurt.humanoid._downed, hurt.health)
	hurt.take_bite(500.0)
	p.logistics.pack.add("medkit")
	p.player.global_position = s.floor_at(hurt.global_position + Vector3(0, 0, 1.2))
	await _hold(3.2)
	ok("and so does a medkit, further", not hurt.down and hurt.health > 70.0 and p.logistics.pack.count("medkit") == 0, hurt.health)
	hurt.take_bite(500.0)
	hurt.bleed_left = 0.3
	ok("left alone they die", await until(func() -> bool: return hurt.dead, 3.0) and s.people(HERE).is_empty())


## Real holding of the key, in the game's seconds.
func _hold(seconds: float) -> void:
	await ticks(4)
	Input.action_press("interact")
	await ticks(int(seconds * 60.0))
	Input.action_release("interact")
	await get_tree().process_frame
	await get_tree().process_frame


# Raiders who change sides

func _downed(number: int, local: Vector3, zone_hit := Zombie.Zone.BODY) -> Raider:
	var squad: Raiders.Patrol = m.squads[number]
	squad.roles.assign([Meshes.Role.RIFLEMAN])
	squad.numbers.assign([number])
	squad.calm()
	squad.spot = m.flat(s.yard(HERE, local))
	m.bring(squad)
	var raider: Raider = squad.members[0]
	raider.set_physics_process(false)
	m.hurt_raider(raider, 40.0, zone_hit, p.player)
	raider.set_physics_process(true)
	return raider


func _check_raiders() -> void:
	c.set_power(HERE, true)
	stand(Vector3(0.0, 0.2, 17.0), Vector3(0, 0, 30))
	await ticks(5)
	var shot := _downed(2, Vector3(5.0, 0, 21.0), Zombie.Zone.HEAD)
	ok("a headshot leaves nobody to talk to", shot.dead and shot.spare_left == 0.0 and m.spareable_near(30.0) == null)
	var first := _downed(0, Vector3(0.0, 0, 18.4))
	ok("a raider shot down can be spared for a while", first.dead and first.spare_left > 20.0 and m.packs.size() == 2, first.spare_left)
	p.player.global_position = s.floor_at(first.global_position + Vector3(0, 0, -1.2))
	await ticks(6)
	await frames()
	ok("their pack is searched first", m.offered().contains("Search") and not s.offered().contains("Spare"), m.offered())
	await press()
	await frames()
	ok("the key offers it", s.offered().contains("Spare"), s.offered())
	await press()
	ok("and asks what to do with them", s.roster.visible and s.roster.page == s.roster.Page.RAIDER and s.roster._list.get_child_count() == 3)
	p.trading.cash = Manager.BUYOUT - 1
	ok("no Cash, no buyout", not s.roster.take_raider(Role.MECHANIC, true) and p.trading.cash == Manager.BUYOUT - 1 and s.settlers.is_empty())
	p.trading.cash = Manager.BUYOUT + 30
	(s.roster._list.get_child(2) as Button).pressed.emit()
	await ticks(3)
	var bought: Survivor = s.settlers[0] if not s.settlers.is_empty() else null
	ok("Cash makes a loyal mechanic of them", bought != null and bought.role == Role.MECHANIC and bought.morale > 70.0 and p.trading.cash == 30 and not s.roster.visible, p.trading.cash)
	ok("no raider is left lying there", not is_instance_valid(first) and m.raiders.all(func(one: Variant) -> bool: return one != first))
	var second := _downed(1, Vector3(1.5, 0, 18.4))
	p.player.global_position = s.floor_at(second.global_position + Vector3(0, 0, -1.0))
	await ticks(4)
	ok("another is spared for nothing", s.turn_raider(second, Role.GUARD, false) == "" and p.trading.cash == 30)
	var spared: Survivor = s.settlers[-1]
	ok("and stands guard, but trusts less", spared.role == Role.GUARD and spared._weapon == Survivor.GUN and spared.morale < bought.morale, spared.morale)
	stand(Vector3(0.0, 0.2, 6.5))
	ok("both walk in and are at home", await until(func() -> bool: return s.people(HERE).size() == 2, 30.0), [bought.condition(), spared.condition()])
	var third := _downed(3, Vector3(0.0, 0, 18.0))
	third.spare_left = 0.2
	ok("after that it is too late", await until(func() -> bool: return third.spare_left <= 0.0, 2.0) and s.turn_raider(third, Role.GUARD, false) != "")
	# Living raiders take settlers for enemies, and guards take raiders for theirs.
	var squad: Raiders.Patrol = m.squads[2]
	squad.roles.assign([Meshes.Role.SCOUT])
	squad.numbers.assign([0])
	squad.spot = m.flat(s.yard(HERE, Vector3(0, 0, 30.0)))
	m.bring(squad)
	var foe: Raider = squad.members[0]
	var foe_known := foe.get_instance_id()
	ok("raiders count settlers among their targets", m.is_threat(spared) and await until(func() -> bool: return m.threats().has(spared), 2.0))
	ok("and a guard shoots a raider", await until(func() -> bool: return spared.hits > 0, 40.0), "%d shots, %d hits" % [spared.shots, spared.hits])
	foe = instance_from_id(foe_known) as Raider
	var before := bought.health
	m.hurt_person(bought, 10.0, foe if is_instance_valid(foe) else third)
	ok("a raider's round hurts a settler", bought.health < before, bought.health)


# On disk and back

func _check_save() -> void:
	c.set_power(HERE, true)
	stand(Vector3(2.0, 0.2, 7.0))
	var who := resident("Suna", Role.BOTANIST, Vector3(1, 0, 7))
	who.morale = 71.0
	who.paid = false
	s.larder(HERE)["rations"] = 13
	s.store_crop(HERE, "sun_hemp", 4)
	s.set_beacon(HERE, true)
	var kept: Variant = JSON.parse_string(JSON.stringify(s.pack_state()))
	tidy()
	await ticks(3)
	s.load_state(kept)
	var back := s.people(HERE)
	ok("people come back as they were", back.size() == 1 and back[0].full_name == "Suna" and back[0].role == Role.BOTANIST and absf(back[0].morale - 71.0) < 1.0 and not back[0].paid, back.map(func(one: Survivor) -> Array: return [one.full_name, one.title(), one.morale, one.paid]))
	ok("and so do the larder and the beacon", s.larder(HERE)["rations"] == 13 and int(s.larder(HERE)["crops"]["sun_hemp"]) == 4 and s.havens[HERE].on_air)
	tidy()
	await ticks(2)
	s.load_state({"people": [7, {"base": 5}, {"base": "farmhouse", "name": 3, "role": [], "health": "x", "skin": "nobody"}], "larders": {"x": 1, "farmhouse": {"rations": -5, "crops": 2}}})
	ok("a damaged file does no harm", s.people(HERE).size() <= 1 and s.larder(HERE)["rations"] >= 0)
	var at := s.people(HERE)[0].global_position if not s.people(HERE).is_empty() else Vector3.ZERO
	var local := s.world_of(at)
	p.player.global_position = p._open_ground(c.spot_of(HERE, Vector3(60, 0.3, 60)))
	await ticks(3)
	ok("the moving origin carries people and bunks along", s.world_of(s.people(HERE)[0].global_position).distance_to(local) < 1.5 and s.in_yard_space(HERE, s.havens[HERE].radio.global_position).distance_to(Beacon.SET_AT) < 0.05)
	c.release(HERE)
	c.terminal.released.emit(HERE)
	await ticks(2)
	ok("a base given up is left by everybody", s.people(HERE).is_empty() and not s.havens.has(HERE))
