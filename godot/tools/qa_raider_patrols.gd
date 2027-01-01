extends "res://tools/qa_open_world.gd"
## Raider patrols, played alone: who walks which route, what they hear and see, the three-way
## fight between players, raiders and infected, what the dead leave, and what peers are told.
## godot --headless --path godot res://tools/qa_raider_patrols.tscn -- --no-signin
## Add --part=patrol, stimuli, chaos, player, loot or net to run one part of it.

const Ground := preload("res://tools/loot_on_ground.gd")
const Manager := preload("res://scripts/raiders/raider_manager.gd")
const Npc := preload("res://scripts/raiders/raider_npc.gd")
const Patrol := preload("res://scripts/raiders/raider_patrol.gd")
const Loot := preload("res://scripts/raiders/raider_loot.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const Zombie := preload("res://scripts/zombie.gd")

const OPEN := Vector2(4.0, 40.0)  # A clear stretch of Main Street, well outside the camp.
const FAST := 3  # Times real time. Each physics step stays as long as it is in the game.
const Role := Meshes.Role

var m: Manager
var next_id := 9100


func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 60 * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	seed(11)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	m = p.get_node("Raiders")
	m.dice.seed = 11
	clear_all()
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	await ticks(20)
	for part: Array in [["patrol", _check_patrol], ["stimuli", _check_stimuli], ["chaos", _check_chaos], ["player", _check_player], ["loot", _check_loot], ["net", _check_net]]:
		if _part(part[0]):
			tidy()
			await part[1].call()
	tidy()
	await ticks(3)
	print("%s  qa_raider_patrols fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


## Physics steps until something is true, and whether it came to that. Seconds are the game's.
func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


## No raiders, no infected, no noise, and nobody about to appear by themselves.
func tidy() -> void:
	clear_all()
	for zombie: Node in p._zombies.values():
		p._retire(zombie)
	p._zombies.clear()
	for squad in m.squads:
		m._put_away(squad)
		squad.roles.clear()
		squad.rest = 9999.0
		squad._heard.clear()
		squad._quiet_until = 0.0
	for raider in m.raiders:
		raider.queue_free()
	for pack in m.packs:
		pack.queue_free()
	m.raiders.clear()
	m.packs.clear()
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()
	WorldStimuli._beams.clear()
	p.player.health = 100.0
	p.player.armor = 0.0


## A squad standing on Main Street, looking down it (towards higher z).
func squad_at(z: float, roles: Array, number := 0) -> Patrol:
	var squad: Patrol = m.squads[number]
	squad.roles.assign(roles)
	squad.numbers.assign(range(roles.size()))
	squad.calm()
	squad.stops.clear()
	var at := m.flat(p.zone.to_global(town(OPEN.x, z)))
	squad.points.assign([at + Vector2(0, 40.0), at + Vector2(0, 60.0)])
	squad.leg = 0
	squad.step = 1
	squad.spot = at
	m.bring(squad)
	squad.stops.clear()
	return squad


func infected(z: float, x := OPEN.x) -> Zombie:
	next_id += 1
	p._packs[0].left += 1
	return p._make_zombie(next_id, p.zone.to_global(town(x, z, 0.1)), false, 0, false, 0)


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame


func noise_of(raider: Npc) -> WorldStimuli.Stimulus:
	for noise in WorldStimuli._sounds:
		if noise.source == raider.get_instance_id() and noise.until > WorldStimuli.now():
			return noise
	return null


func _check_patrol() -> void:
	ok("four routes, and those who come for a base", m.squads.size() == 4 + m.CREWS and Patrol.ROUTES.size() == 4, Patrol.ROUTES.map(func(row: Dictionary) -> String: return row["name"]))
	var paths_good := true
	var sizes: Array = []
	for i in 4:
		var points := Patrol.path(Patrol.ROUTES[i])
		var long := 0.0
		for n in range(1, points.size()):
			long += points[n].distance_to(points[n - 1])
			paths_good = paths_good and points[n].distance_to(points[n - 1]) < 260.0
		var camp := Places.camp()
		for at in points:
			paths_good = paths_good and at.distance_to(Vector2(camp.x, camp.z)) >= 60.0
		paths_good = paths_good and points.size() >= 8 and long > 200.0
		sizes.append([points.size(), roundi(long)])
	ok("each is a real walk that keeps away from the camp", paths_good, sizes)
	var counts := {}
	var kinds := {}
	for i in 60:
		var squad := Patrol.new()
		squad.setup(i % 4, m.dice)
		counts[squad.roles.size()] = true
		for role in squad.roles:
			kinds[role] = true
	ok("two to four in a squad, of all three kinds", counts.keys().size() == 3 and counts.keys().min() == 2 and counts.keys().max() == 4 and kinds.size() == 3, counts.keys())
	# A squad comes into the scene on its own when somebody is near its route, and not in their face.
	var squad: Patrol = m.squads[2]
	squad.setup(2, m.dice)
	squad.roles.assign([Role.RIFLEMAN, Role.SCOUT, Role.BREACHER])
	squad.numbers.assign([0, 0, 0])
	squad.leg = 4
	squad.spot = squad.points[3]
	var from := squad.points[8]
	put(Vector3(from.x, p.zone.height_at(from.x, from.y) + 0.3, from.y))
	var came := await until(func() -> bool: return squad.members.size() == 3, 12.0)
	ok("a squad is there when somebody comes near its road", came and m.gap_to_player(squad.leader().global_position) > 60.0 if came else false, "%.0f m" % (m.gap_to_player(squad.leader().global_position) if came else -1.0))
	if not came:
		return
	await ticks(20)
	var tall: Array = []
	var human := true
	for raider: Npc in squad.members:
		var top := raider.head_position().y - raider.global_position.y + 0.13
		tall.append("%s %.2f m" % [raider.title(), top])
		var size: Vector3 = raider.humanoid.global_basis.get_scale()
		human = human and top > 1.6 and top < 1.95 and size.is_equal_approx(Vector3.ONE) and is_equal_approx((raider._hull.shape as CapsuleShape3D).height, 1.8)
	ok("they are as tall as people are", human, tall)
	ok("the three kinds carry their own guns", squad.members.map(func(one: Npc) -> bool: return one._weapon in Npc.TRAITS[one.role]["guns"]).all(func(good: bool) -> bool: return good), squad.members.map(func(one: Npc) -> String: return one._weapon))
	var start := m.flat(squad.leader().global_position)
	var quickest := 0.0
	for i in 60 * 9:
		await get_tree().physics_frame
		quickest = maxf(quickest, squad.leader()._pace_now())
	var walked := m.flat(squad.leader().global_position).distance_to(start)
	ok("they walk their road at a walk", squad.mood == Patrol.Mood.PATROL and walked > 8.0 and quickest < 3.0, "%.1f m, at most %.1f m/s" % [walked, quickest])
	var apart := 0.0
	for raider: Npc in squad.members:
		apart = maxf(apart, raider.global_position.distance_to(squad.leader().global_position))
	ok("and stay together", apart < 14.0, "%.1f m" % apart)
	# Something to look at by the way.
	var find := m.flat(squad.leader().global_position + squad.leader()._look * 9.0)
	squad.stops[squad.leg] = find
	squad.points[squad.leg] = find
	squad._looked.clear()
	var stopped := await until(func() -> bool: return squad.mood == Patrol.Mood.INSPECT, 14.0)
	var knelt := await until(func() -> bool: return squad.leader().crouched, 6.0)
	ok("they stop and look over what lies there", stopped and knelt)
	ok("and walk on after that", await until(func() -> bool: return squad.mood == Patrol.Mood.PATROL, 9.0))
	# Lamps. The hour is the world's; what counts is that night lights them and day does not.
	for raider: Npc in squad.members:
		raider.set_lamp(true, squad.members.find(raider) < 2)
	var lamp: SpotLight3D = squad.leader()._lamp
	var glow: float = (squad.leader()._lens.get_active_material(0) as BaseMaterial3D).emission_energy_multiplier
	ok("headlamps are real lights with a glowing lens", lamp.visible and lamp.light_energy > 1.0 and glow > 1.2 and squad.members[2]._lens.visible and not squad.members[2]._lamp.visible, "glow %.1f" % glow)


func _check_stimuli() -> void:
	put(town(OPEN.x, 130.0))
	await ticks(10)
	var squad := squad_at(40.0, [Role.RIFLEMAN, Role.SCOUT])
	p.player.health = 100.0
	await ticks(30)
	ok("nothing going on: a patrol", squad.mood == Patrol.Mood.PATROL)
	var lead: Npc = squad.leader()
	var shot_at := p.zone.to_global(town(OPEN.x, 2.0)) as Vector3
	var gap := lead.global_position.distance_to(shot_at)
	WorldStimuli.gunshot("ak", shot_at, true)
	await ticks(30)
	ok("a suppressed shot that far off goes unheard", squad.mood == Patrol.Mood.PATROL, "%.0f m" % gap)
	WorldStimuli.gunshot("ak", shot_at, false)
	var heard := await until(func() -> bool: return squad.mood == Patrol.Mood.ALERT, 2.0)
	ok("a gunshot puts them on alert", heard and squad.focus.distance_to(m.flat(shot_at)) < 2.0)
	await until(func() -> bool: return lead.global_position.distance_to(shot_at) < gap - 6.0, 8.0)
	ok("and they go to see, weapons up", lead.global_position.distance_to(shot_at) < gap - 6.0 and lead.aiming, "%.0f to %.0f m" % [gap, lead.global_position.distance_to(shot_at)])
	WorldStimuli._sounds.clear()
	ok("nothing there: back to the road", await until(func() -> bool: return squad.mood == Patrol.Mood.PATROL, 40.0))
	squad._heard.clear()
	WorldStimuli.lure(77, lead.global_position + Vector3(0, 0.3, 30.0), 60.0, 10.0)
	ok("a flare draws them", await until(func() -> bool: return squad.mood == Patrol.Mood.ALERT and squad.focus_kind == WorldStimuli.Kind.FLARE, 2.0))
	WorldStimuli._lures.clear()
	squad.calm()
	squad._heard.clear()
	WorldStimuli.sound(WorldStimuli.Kind.HUM, lead.global_position + Vector3(0, 0, 25.0), 45.0, self)
	ok("so does a loud generator", await until(func() -> bool: return squad.mood == Patrol.Mood.ALERT and squad.focus_kind == WorldStimuli.Kind.HUM, 2.0))
	WorldStimuli._sounds.clear()
	squad.calm()
	squad._heard.clear()
	var lamp := lead.global_position + Vector3(0, 1.0, 26.0)
	var lit := false
	for i in 90:
		WorldStimuli.beam(78, lamp, lead.aim_center() - lamp, 45.0, 0.4)
		await get_tree().physics_frame
		lit = lit or squad.mood == Patrol.Mood.ALERT
	ok("and headlights that shine on them", lit)
	WorldStimuli._beams.clear()
	squad.calm()
	WorldStimuli._sounds.clear()
	squad._heard.clear()
	WorldStimuli.gunshot("ak", lead.global_position, false, lead)
	await ticks(30)
	ok("their own shots are no news to them", squad.mood == Patrol.Mood.PATROL)


func _check_chaos() -> void:
	put(town(OPEN.x, 130.0))
	await ticks(10)
	var squad := squad_at(40.0, [Role.RIFLEMAN, Role.SCOUT])
	var lead: Npc = squad.leader()
	# One that they see, and one out of sight and far beyond what it would notice by itself.
	var near := infected(58.0)
	near.health = 60.0
	near.full_health = 60.0
	var far := infected(-14.0)
	var far_gap := far.global_position.distance_to(lead.global_position)
	var had: float = near.health
	var fired := await until(func() -> bool: return squad.members.any(func(one: Npc) -> bool: return one.shots > 0), 8.0)
	ok("raiders open fire on an infected", fired and squad.mood == Patrol.Mood.FIGHT)
	var noise: WorldStimuli.Stimulus = null
	for raider: Npc in squad.members:
		noise = noise if noise else noise_of(raider)
	ok("their gunfire is a real noise", noise != null and noise.kind == WorldStimuli.Kind.GUNSHOT and noise.radius > 40.0, "%.0f m" % (noise.radius if noise else 0.0))
	ok("their rounds hurt it", await until(func() -> bool: return near.health < had, 6.0), "%.1f of %.0f" % [near.health, had])
	ok("it goes for them", near.player is Npc, near.player)
	var drawn := await until(func() -> bool: return far.dead or far.global_position.distance_to(lead.global_position) < far_gap - 8.0, 14.0)
	ok("the noise draws another from far off", drawn, "%.0f m, notices at %.0f" % [far_gap, far.notice_range])
	ok("and that one goes for them too", await until(func() -> bool: return far.dead or far.player is Npc, 30.0), far.global_position.distance_to(lead.global_position))
	# Bites. These start at arm's length, all round, and cannot be put down in time.
	for raider: Npc in squad.members:
		raider.health = raider.max_health
	near.health = 60.0
	near.global_position = lead.global_position + Vector3(0, 0.05, 1.0)
	for side: float in [-1.0, 1.0]:
		var other := infected(40.0)
		other.health = 60.0
		other.global_position = lead.global_position + Vector3(side, 0.05, -0.3)
	var whole := lead.health
	ok("infected that get to a raider hurt them", await until(func() -> bool: return squad.members.any(func(one: Npc) -> bool: return one.health < one.max_health), 12.0), "%.1f of %.1f" % [lead.health, whole])
	for id: int in p._zombies.keys():
		if p._zombies[id] != near and p._zombies[id] != far:
			p._retire(p._zombies[id])
			p._zombies.erase(id)
			p._packs[0].left -= 1
	# And one that is not made tougher for the check goes down to them, on the world's books.
	var third := infected(m.flat(lead.global_position).y - m.flat(p.zone.to_global(town(OPEN.x, 0.0))).y + 14.0)
	var third_id: int = third.arena_id
	var left: int = p._packs[0].left
	near.health = 0.5
	var kills: int = p.player.kills
	ok("raiders put infected down", await until(func() -> bool: return third.dead or near.dead, 20.0) and (not p._zombies.has(third_id) or not p._zombies.has(near.arena_id)) and p._packs[0].left < left)
	ok("and the player gets nothing for that", p.player.kills == kills)
	# Overrun.
	tidy()
	squad = squad_at(40.0, [Role.BREACHER, Role.SCOUT])
	lead = squad.leader()
	for i in 5:
		var one := infected(44.0 + i * 0.5, OPEN.x + (i - 2) * 1.6)
		one.health = 50.0
	ok("too many at once: they fall back", await until(func() -> bool: return squad.members.any(func(one: Npc) -> bool: return one.retreat_left > 0.0), 8.0))
	# Whoever stands nearer is whom it is after.
	tidy()
	put(town(OPEN.x, 60.0))
	squad = squad_at(20.0, [Role.RIFLEMAN])
	var chooser := infected(56.0)
	m.retarget(p._zombies)
	p._pick_targets()
	var first := chooser.player
	chooser.global_position = squad.leader().global_position + Vector3(0, 0.05, 3.0)
	p._pick_targets()
	ok("an infected goes for whoever is nearer", first == p.player and chooser.player == squad.leader())


func _check_player() -> void:
	put(town(OPEN.x, 62.0))
	face(Vector3.FORWARD)
	await ticks(20)
	var squad := squad_at(36.0, [Role.RIFLEMAN, Role.SCOUT, Role.BREACHER])
	var lead: Npc = squad.leader()
	p.player.health = 100.0
	var clock := 0.0
	var seen_at := -1.0
	var shot_at := -1.0
	var hurt_at := -1.0
	var most := 0
	while clock < 14.0 and hurt_at < 0.0:
		await get_tree().physics_frame
		clock += 1.0 / 60.0
		if seen_at < 0.0 and squad.members.any(func(one: Npc) -> bool: return one.target == p.player):
			seen_at = clock
		if shot_at < 0.0 and squad.members.any(func(one: Npc) -> bool: return one.shots > 0):
			shot_at = clock
		if p.player.health < 100.0:
			hurt_at = clock
		most = maxi(most, squad.firing_at(p.player, null))
	ok("they see a player in the open", seen_at >= 0.0, "after %.2f s" % seen_at)
	ok("and take a moment before the first shot", shot_at - seen_at >= 0.5, "%.2f s" % (shot_at - seen_at))
	ok("their rounds hurt the player", hurt_at > 0.0, "%.2f s, health %.0f" % [hurt_at, p.player.health])
	ok("no more than two fire at one player at once", most <= Patrol.MOST_FIRING, most)
	var marks := Manager.marks(p)
	ok("whoever fires shows on the map, where the shot was", marks.size() > 0 and marks[0]["kind"] == "hostile", marks.size())
	for raider: Npc in squad.members:
		raider.fired_for = 0.0
	ok("and whoever does not, does not", Manager.marks(p).is_empty())
	# How much a standing player takes: tense, and not over before it began.
	tidy()
	squad = squad_at(38.0, [Role.RIFLEMAN, Role.SCOUT, Role.RIFLEMAN])
	p.player.health = 100.0
	var lasted := 0.0
	while lasted < 30.0 and p.player.health > 1.0 and not p.player.dying:
		await get_tree().physics_frame
		lasted += 1.0 / 60.0
		if p.player.health < 20.0:
			break
	ok("standing still in the open costs most of the health, though not at once", lasted > 3.5 and lasted < 30.0, "%.1f s to lose 80" % lasted)
	# The player's own hits, by the way every gun, blade and blast goes.
	tidy()
	squad = squad_at(38.0, [Role.RIFLEMAN, Role.BREACHER])
	lead = squad.leader()
	await ticks(10)
	var had := lead.health
	var marked: int = p.player.hits_marked
	ok("the player's guns find them", p.player.combat_targets().has(lead) and not lead.humanoid.intersect_skin(lead.aim_center() + Vector3(0, 0, 5.0), lead.aim_center() - Vector3(0, 0, 5.0)).is_empty())
	var felt: float = p.player._hurt_combat_target(lead, 0.95, Zombie.Zone.BODY)
	p.player._mark_hit(Zombie.Zone.BODY, felt)
	ok("a round costs them, with a hitmarker", is_equal_approx(lead.health, had - felt) and felt > 0.0 and p.player.hits_marked == marked + 1, "%.2f" % felt)
	ok("and they know from whom", lead.target == p.player)
	var kills: int = p.player.kills
	var both := squad.members.duplicate()
	p.throwables.explode(lead.global_position + Vector3(0.4, 0.1, 0), {"radius": 7.0, "damage": 14.0, "edge": 0.3, "push": 5.0, "noise": 80.0, "wear": 10.0, "cue": "frag"})
	await ticks(4)
	ok("a grenade puts them down and counts", lead.dead and p.player.kills > kills, both.map(func(one: Npc) -> bool: return one.dead))
	ok("the dead are out of the way of everything", not lead.is_in_group("zombies") and lead.collision_layer == 0)


func _check_loot() -> void:
	put(town(OPEN.x, 90.0))
	await ticks(10)
	var squad := squad_at(40.0, [Role.BREACHER])
	var lead: Npc = squad.leader()
	await ticks(20)
	m.hurt_raider(lead, 30.0, Zombie.Zone.BODY, p.player)
	await ticks(5)
	ok("a dead raider leaves a pack", m.packs.size() == 1 and lead.dead and lead.humanoid != null and squad.rest > 0.0)
	var pack: Loot = m.packs[0]
	var holds := pack.holds.duplicate()
	var sums := true
	for role: int in [Role.SCOUT, Role.RIFLEMAN, Role.BREACHER]:
		for i in 200:
			var roll := Loot.roll(role, m.dice)
			sums = sums and roll["swap"] > 0 and roll["swap"] <= 80 and roll["scrap"] > 0 and roll["scrap"] <= 20
	ok("always with some cash and scrap", sums and holds["swap"] > 0 and holds["scrap"] > 0, holds)
	pack.holds["medkit"] = true
	pack.holds["gadget"] = "molotov"
	var cash: int = p.trading.hardware
	var scrap: int = p.trading.scrap
	Ground.clear(p)
	var thrown: int = p.throwables.pickups.size()
	p.player.global_position = pack.global_position + Vector3(0.9, 0.2, 0)
	p.player.velocity = Vector3.ZERO
	await ticks(20)
	await turn_to(pack.global_position + Vector3.UP * 0.12)
	var offered := await until(func() -> bool: return m.offered() != "", 3.0)
	ok("up close it can be searched", offered, m.offered())
	await press()
	ok("its cash and scrap land on the ground", Ground.amount(p, "swap") > 0 and Ground.amount(p, "scrap") == holds["scrap"] and p.trading.hardware == cash and p.trading.scrap == scrap, [Ground.amount(p, "swap"), Ground.amount(p, "scrap")])
	ok("a medkit and a gadget as well", Ground.amount(p, "medkit") == 1 and p.throwables.pickups.size() == thrown + 1)
	var lay := Ground.amount(p, "swap")
	await press()
	ok("only once", Ground.amount(p, "swap") <= lay and m.pack_near() == null and m.offered() == "")


func _check_net() -> void:
	put(town(OPEN.x, 110.0))
	await ticks(10)
	var squad := squad_at(40.0, [Role.RIFLEMAN, Role.SCOUT])
	await ticks(20)
	var lead: Npc = squad.leader()
	var at := lead.global_position
	# There and back through text, as it goes over the relay.
	var sent: Dictionary = JSON.parse_string(JSON.stringify(m.pack_state()))
	m._put_away(squad)
	p.is_keeper = false
	await ticks(2)
	m.accept(sent)
	ok("a peer shows the same raiders", m.raiders.size() == 2 and m.raiders[0].replica and m.raiders[0].global_position.distance_to(at) < 0.1 and m.raiders[0].role == Role.RIFLEMAN)
	m._on_player_hit(m.raiders[0], 0.9, 0)
	ok("a peer's hit is sent, not settled", m._hits.size() == 1 and is_equal_approx(m.raiders[0].health, m.raiders[0].max_health))
	m._hits.clear()
	for raider in m.raiders:
		raider.told_at -= 500  # A missing word is forgiven for a moment.
	m.accept({"r": [[1, 2], "x", [1, 9, 0, 0, 0, 0, 0, 0, 1, 0]], "s": [[4, 4]], "b": 7, "d": [["a", 1, 2]]})
	ok("rubbish is left alone", m.raiders.all(func(one: Npc) -> bool: return one.is_queued_for_deletion()))
	await ticks(2)
	p.is_keeper = false  # Alone it has taken over by now.
	m._leads = false
	m.accept(sent)
	var first := m.raiders[0]
	# The keeper leaves, and this game takes them over.
	p.is_keeper = true
	await ticks(3)
	ok("they carry on when the keeper changes", not first.replica and squad.members.has(first) and squad.members.size() == 2, [first.replica, squad.members, m.raiders, m.leads()])
	# The floating origin.
	var shared := m.shared(first.global_position)
	var by := Vector3(512, 0, -256)
	var before := first.global_position
	m.shift_world(by)
	ok("they move with the origin", first.global_position.distance_to(before + by) < 0.05)
	m.shift_world(-by)
	ok("and back", m.shared(first.global_position).distance_to(shared) < 0.05)
