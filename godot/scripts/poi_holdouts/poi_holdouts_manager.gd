extends Node3D
## In-world CoD-style holdouts at the major open-world POIs and the road checkpoints.
##
## A grounded generator stands in each live place, with sandbags and a boarded barricade
## round it. [E] fires it up: a hum, a warm worklight, then escalating waves of human-scale
## zombies and infected hounds or wolves press the building. Between waves there is a short
## breather. Each wave pays hardware; finishing the holdout also drops an unlocked high-impact
## supply crate beside the generator. After that the place rests for this player, see
## holdout_rest.gd.
##
## In a shared world everybody at the generator holds it together. Whoever runs the zombies runs
## the waves too, see holdout_rules.gd, and this follows along: it tells the player how it goes,
## pays them, and gives them a crate of their own. Alone, or in a world from before this, the
## player's own game keeps the holdout. This node lies over the zone, so a place in here is
## a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const MeshKit := preload("res://scripts/poi_holdouts/holdout_mesh.gd")
const Rules := preload("res://scripts/poi_holdouts/holdout_rules.gd")
const Sounds := preload("res://scripts/poi_holdouts/holdout_sounds.gd")
const Hud := preload("res://scripts/poi_holdouts/holdout_hud.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Loot := preload("res://scripts/poi_holdouts/holdout_loot.gd")
const Rest := preload("res://scripts/poi_holdouts/holdout_rest.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const FX := preload("res://scripts/combat_fx.gd")

const TeamJob := preload("res://scripts/poi_holdouts/team_job.gd")
const PryDoors := preload("res://scripts/poi_holdouts/pry_doors.gd")
const TeamView := preload("res://scripts/poi_holdouts/team_view.gd")
const TeamMesh := preload("res://scripts/poi_holdouts/team_mesh.gd")
const PryPose := preload("res://scripts/coop/pry_pose.gd")
const Burden := preload("res://scripts/coop/burden.gd")

## This player has just held out to the end somewhere, with somebody else there or without.
signal held(site: int, together: bool)

const CARRY_PACE := 0.86
const ME_ALONE := 1  # This player's number where there are no others.
const REACH := 3.4
const CRATE_REACH := 3.4
const HOLD_RANGE := 38.0
const LEAVE_RANGE := TeamJob.LEAVE_RANGE
const WARN_AT := 0.75  # Of that. From here the screen says to turn back.
const STAND_EVERY := 0.15
const BETWEEN := 8.0
const HOUND_SEES := 36.0
const WAVES := 4
const RESTOCK := 3  # Magazines after each wave but the last.
const HUM_RADIUS := 58.0
const LIGHT_RANGE := 22.0
const TOUGHNESS := {Zombie.Kind.WALKER: 3.0, Zombie.Kind.RUNNER: 2.4, Zombie.Kind.BRUTE: 13.0}
const PACE := {Zombie.Kind.WALKER: 2.15, Zombie.Kind.RUNNER: 3.55, Zombie.Kind.BRUTE: 1.85}

const SIGN_EVERY := 1.0
const PATIENCE := 2.5  # Seconds. A world from before this never answers.
const EMPTY_STAYS := 60.0  # Seconds an opened crate is still there.

enum Phase { IDLE, LIVE, BREAK, DONE }

var host: Node
var zone: Node3D
var player: Node3D
var hud: Hud
var _stand_wait := 0.0
var phase := Phase.IDLE
var wave := 0
var waves_total := WAVES
var active := -1
var hardware_paid := 0
var last_hardware := 0
var crate_open := false
var crate_loot: Array[Array] = []
var fast := false
var pack: Array = []
var infected: Array = []
var views: Array[Node3D] = []
var sites: Array[Vector3] = []

## The holdouts of the shared world, while this game is the one that runs its zombies.
var rules := Rules.new()
var rest := Rest.new()
var ways := Ways.new()  # For the holdout that this game keeps for itself.

var view: TeamView
var burden: Burden
var jobs: Dictionary[int, TeamJob] = {}  # Site -> what its generator needs in this wave.
var _bar: Node3D  # In their hands.
var _prying := -1  # The store that this player has their bar at.
var _told_team := 0  # Which wave's job has been announced.
var _creak := 0.0

var _pads: Array[StringName] = []  # What each site is called in `rest`.
var _sign_wait := 0.0
var _world_hit: Callable
var _heard: Array = []  # What there is in the shared world, as Rules.pack() tells it.
var _following := false  # The holdout at `active` is one of those.
var _left := 0
var _fought := 0  # The last wave that this player was there for.
var _me := 0  # Who we were in the world that heard our hello.
var _teller := 0  # Who runs the zombies, on the relay.
var _knows := false  # They answered.
var _hush := 0.0
var _asked := -1  # The generator we asked them to start.
var _ask_wait := 0.0
var _offer := ""
var _break_left := 0.0
var _clock := 0.0
var _hum_wait := 0.0
var _next_id := 92000
var _crate: Node3D
var _flood: OmniLight3D
var _hum: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var dice := RandomNumberGenerator.new()
var _rule_spots: Array = []
var _rule_people: Dictionary = {}
var _idle_wait := 0.0


static func boot(owner_play: Node, world: Node3D, who: Node3D) -> Node3D:
	var made := new()
	made.setup(owner_play, world, who)
	return made


func setup(owner_play: Node, world: Node3D, who: Node3D) -> void:
	name = "PoiHoldouts"
	host = owner_play
	zone = world
	player = who
	dice.randomize()
	rules.setup(owner_play, world)
	rules.spill = _spill_store


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	hud = Hud.new()
	add_child(hud)
	_raise_sites()
	view = TeamView.new()
	add_child(view)
	if player:
		burden = Burden.new()
		burden.setup(player)
		burden.put_down.connect(_put_down)
		add_child(burden)
	_flood = OmniLight3D.new()
	_flood.name = "HoldoutWorkLight"
	_flood.light_color = Color("FFE3A3")
	_flood.light_energy = 0.0
	_flood.omni_range = LIGHT_RANGE
	_flood.shadow_enabled = false
	_flood.visible = false
	add_child(_flood)
	_hum = _voice3d("HoldoutHum")
	_voice = _voice3d("HoldoutVoice")
	if player:
		_world_hit = player.match_hit
		player.match_hit = _on_player_hit


func _exit_tree() -> void:
	if player and player.match_hit == _on_player_hit:
		player.match_hit = _world_hit
	_silence()


func _process(delta: float) -> void:
	_follow()
	_clock += delta
	_tick_shared(delta)
	if _following:
		if phase == Phase.LIVE:
			_pulse_stimuli()
	elif phase == Phase.LIVE:
		_watch_wave()
		_keep_targets()
		_tend_wave(delta)
		_pulse_stimuli()
	elif phase == Phase.BREAK:
		_break_left -= delta
		if _break_left <= 0.0:
			_begin_wave(wave + 1)
	if phase != Phase.IDLE and not _following:
		_check_leave()
	# Far from every generator, with none running, the racks, stores and lamp can wait a moment.
	var busy := running() or _following or not jobs.is_empty() or not rules.doors.rows.is_empty() or carrying() or _prying >= 0
	if busy:
		_idle_wait = 0.0
		_tick_team(delta)
		_paint()
	else:
		_idle_wait -= delta
		if _idle_wait <= 0.0:
			_idle_wait = 0.2
			_tick_team(0.2)
			_paint()
	_tell_standing(delta)
	_tell_rests(delta)


func tick(free: bool, key: String, pressed: bool) -> void:
	if hud == null:
		return
	var what: Variant = _aimed() if free and player and zone else null
	# While one runs, how it stands is at the top of the screen, wherever the player is.
	if what is Array:
		_offer_team(what, key, pressed)
		return
	hud.prompt.progress(-1.0)
	if what == null or what >= 0 and rest.left(_pads[what]) > 0:
		if what == null or not _say_rest(what):
			hud.offer("", "")
		_offer = ""
		return
	_offer = "OPEN SUPPLY CRATE" if what < 0 else "START HOLDOUT GENERATOR"
	hud.offer(key, _offer)
	if pressed:
		var here := zone.to_local(player.global_position)
		if what < 0:
			open_crate(here)
		elif phase == Phase.IDLE or _crate == null:
			start(what, here)


func offered() -> String:
	return hud.offered() if hud else ""


func site_count() -> int:
	return Sites.count()


func generator_at(i: int) -> Vector3:
	return sites[i] if i >= 0 and i < sites.size() else Vector3.INF


func crate_at() -> Vector3:
	if _crate == null or not is_instance_valid(_crate):
		return Vector3.INF
	return to_local(_crate.global_position)


func running() -> bool:
	return phase == Phase.LIVE or phase == Phase.BREAK


func flood_lit() -> bool:
	if _flood == null or _flood.light_energy <= 1.0:
		return false
	if active < 0 or active >= views.size():
		return false
	var flood := views[active].get_node_or_null("Flood") as MeshInstance3D
	return flood != null and flood.material_override != null and (flood.material_override as StandardMaterial3D).emission_enabled


func humming() -> bool:
	return _hum != null and _hum.playing


func alive() -> int:
	if _following:
		return _left
	var n := 0
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			n += 1
	for beast: Variant in infected:
		if _beast_pressing(beast):
			n += 1
	return n


func owns(node: Node) -> bool:
	if node == null:
		return false
	for zombie: Variant in pack:
		if zombie == node:
			return true
	return false


func start(i: int, here: Vector3) -> bool:
	if i < 0 or i >= sites.size():
		return false
	if phase != Phase.IDLE and phase != Phase.DONE:
		return false
	if _flat(here, sites[i]) > REACH or rest.left(_pads[i]) > 0:
		return false
	if not Net.is_online():
		_start_alone(i)
	elif _runs_world():
		# The first wave is sized by who is near, so those places are gathered even if the last look was idle.
		var spots: Array = host._bodies().map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))
		if not rules.start(i, here, 0.0, spots):
			return false
		_spread()
	elif _asked < 0:
		_asked = i
		_ask_wait = PATIENCE
		_send({"do": "start", "i": i}, 0 if Net.using_dedicated else _teller)
	return true


func _start_alone(i: int) -> void:
	_clear_crate()
	active = i
	wave = 0
	hardware_paid = 0
	last_hardware = 0
	crate_open = false
	crate_loot.clear()
	phase = Phase.LIVE
	_light_up(true)
	_play("crank")
	rules.doors.rows.erase(i)
	_begin_wave(1)
	if hud:
		hud.announce("HOLDOUT  ·  %s" % Sites.title_of(i).to_upper(), "Generator live. Hold the building.", "wave")


func open_crate(here: Vector3) -> bool:
	if _crate == null or crate_open:
		return false
	if _flat(here, crate_at()) > CRATE_REACH:
		return false
	crate_open = true
	_play("latch")
	_give_crate()
	if hud:
		hud.announce("SUPPLY CRATE OPEN", "Goods, kit and a rare find.", "clear")
	_leave_crate()
	if not running():
		_reset_idle()
	return true


func reset(why := "exit") -> void:
	if phase == Phase.IDLE and _crate == null:
		return
	_clear_pack()
	if not _following:
		_clear_crate()
		jobs.erase(active)
	_following = false
	_light_up(false)
	_play("reset")
	if hud:
		hud.announce("HOLDOUT ENDED", {"exit": "The generator is quiet.", "left": "You left the generator."}.get(why, "Holdout complete."), "reset")
	_reset_idle()


func clear_wave() -> void:
	if _following:
		return
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.has_method("take_hit"):
			zombie.take_hit(999.0, Zombie.Zone.BODY)
	for beast: Variant in infected:
		if is_instance_valid(beast) and beast.has_method("take_hit") and beast.get("dead") != true:
			beast.take_hit(999.0, Zombie.Zone.BODY)
	if job():
		job().done = true
	_watch_wave()


# What takes two, see team_job.gd and pry_doors.gd

func _my_number() -> int:
	return Net.local_id if Net.is_online() else ME_ALONE


## Everybody this game knows of: number -> [where in world metres, whether they stand].
func _people() -> Dictionary:
	var found := {}
	if player and zone:
		found[_my_number()] = [zone.to_local(player.global_position), not player.dying]
	if host and host.get("remotes") is Dictionary:
		for id: int in host.remotes:
			var body: Variant = host.remotes[id]
			if is_instance_valid(body) and body.got_state:
				found[id] = [zone.to_local(body.global_position), not body.is_down()]
	return found


## What the generator needs of whoever holds out here, or null.
func job() -> TeamJob:
	var found: TeamJob = jobs.get(active)
	return found if found and phase == Phase.LIVE and found.open() else null


func carrying() -> bool:
	return burden != null and burden.busy() and _bar == null


## Do a part of it: "take", "drop", "fit", "far" or "near".
func do_job(what: String) -> void:
	var here := zone.to_local(player.global_position)
	if not _following:
		if jobs.has(active) and jobs[active].act(what, _my_number(), here, true):
			_show_team()
	elif _runs_world():
		if rules.work(active, what, _my_number(), here, _people()):
			_spread()
	else:
		_send({"do": "job", "i": active, "what": what}, 0 if Net.using_dedicated else _teller)


func _put_down() -> void:
	if _bar:
		pry(_prying, false)
		return
	burden.leave()
	_play("set_down")
	do_job("drop")


func pry(i: int, on: bool) -> void:
	_prying = i if on else -1
	if on:
		_bar = PryPose.bar()
		add_child(_bar)
		_bar.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var tip := view.wedge(i, player.global_position)
		burden.take(_bar, 0.0, 0.0, PryPose.bar, PryPose.hold.bind(_bar, tip), PryPose.in_view.bind(tip))
	elif _bar:
		burden.leave()
		_bar.queue_free()
		_bar = null
	if not Net.is_online() or _runs_world():
		if rules.doors.pry(i, _my_number(), on, zone.to_local(player.global_position)) and Net.is_online():
			_spread()
	else:
		_send({"do": "pry", "i": i, "on": on}, 0 if Net.using_dedicated else _teller)


func _spill_store(rows: Array, from: Vector3, spot: Vector3) -> void:
	if host.get("supply_drops"):
		host.supply_drops.spill(rows, from, spot)


## The parts of it that the crosshair may be on: [what, site].
func _weigh_team(look: Aim) -> void:
	var needs := job()
	if needs:
		match needs.kind:
			TeamJob.Kind.CELL:
				if carrying():
					look.thing(["fit", active], views[active])
				elif needs.cell in [TeamJob.Cell.RACKED, TeamJob.Cell.LYING]:
					look.thing(["take", active], view.cell_to_take(needs))
			TeamJob.Kind.BREAKERS:
				if needs.far_left <= 0.0:
					look.area(["far", active], view.racks[active].global_transform, AABB(Vector3(0.05, 0.6, -0.3), Vector3(0.62, 0.95, 0.75)), Aim.REACH, view.racks[active])
				if needs.near_left <= 0.0:
					look.thing(["near", active], views[active])
	if not carrying():
		for i: int in rules.doors.rows:
			if not rules.doors.rows[i]["open"] and _before_doors(i):
				look.thing(["pry", i], view.stores[i])


## Near enough for a bar, and not behind the store.
func _before_doors(i: int) -> bool:
	var spot: Vector3 = view.stores[i].to_local(player.global_position)
	return absf(spot.x) < 1.3 and spot.z > TeamMesh.STORE.z * 0.5 and spot.z < TeamMesh.STORE.z * 0.5 + 1.5


const TEAM_WORDS := {"take": "TAKE THE POWER CELL", "fit": "FIT THE POWER CELL", "far": "THROW THE FAR BREAKER", "near": "THROW THE GENERATOR BREAKER"}

func _offer_team(what: Array, key: String, pressed: bool) -> void:
	if what[0] == "pry":
		var row: Dictionary = rules.doors.rows[what[1]]
		var hands: int = row["at"].size()
		_offer = "HOLD TO PRY THE STORE OPEN"
		hud.offer(key, _offer, "" if _prying < 0 else "Two of you have it" if hands > 1 else "Much faster with a second player" if Net.is_online() else "")
		hud.prompt.progress(row["work"] if row["work"] > 0.0 else -1.0)
		if pressed and _prying < 0:
			pry(what[1], true)
		return
	hud.prompt.progress(-1.0)
	_offer = TEAM_WORDS[what[0]]
	hud.offer(key, _offer)
	if pressed:
		if what[0] in ["far", "near"]:
			_play("breaker")
			player.act("loot")
		do_job(what[0])


func _tick_team(delta: float) -> void:
	if player == null or zone == null:
		return
	# A holdout of this game's own, also in a world whose keeper knows nothing of holdouts.
	var own: TeamJob = jobs.get(active) if not _following and phase == Phase.LIVE else null
	if own:
		own.tick(delta, _people())
	if not Net.is_online():
		# Nobody else is here to keep these.
		if rules.doors.rows:
			for i: int in rules.doors.tick(delta, _people())[1]:
				_open_store(i)
	elif not _runs_world():
		for each: TeamJob in jobs.values():
			if each == own:
				continue
			each.far_left = maxf(each.far_left - delta, 0.0)
			each.near_left = maxf(each.near_left - delta, 0.0)
		for row: Dictionary in rules.doors.rows.values():
			if not row["open"]:
				PryDoors.work(row, delta)
				row["work"] = minf(row["work"], 0.99)
	if _prying >= 0 and (not Input.is_action_pressed("interact") or player.dying or Boot.map_open or not rules.doors.rows.has(_prying) or rules.doors.rows[_prying]["open"] or not _before_doors(_prying)):
		pry(_prying, false)
	_show_team()
	_hear_team(delta)


## Loot for all comes out where the doors were. Alone nobody else is told.
func _open_store(i: int) -> void:
	var turn := Basis(Vector3.UP, Sites.store_yaw_of(i))
	var from := Sites.store_of(i) + turn * Vector3(0, 0.9, 0.95)
	_spill_store(Loot.store_rows(dice, rules.doors.rows[i]["many"], Sites.is_post(i)), from, from + turn * Vector3(0, 0, 2.0))


func _show_team() -> void:
	var bearer := func(id: int) -> Node3D: return host.remotes.get(id) if host and host.get("remotes") is Dictionary else null
	view.show_jobs(jobs, bearer, _my_number())
	view.show_stores(rules.doors, bearer, _my_number())
	var needs := job()
	var mine := needs != null and needs.cell == TeamJob.Cell.CARRIED and needs.carrier == _my_number()
	if mine and not burden.busy() and view.cells.has(active):
		burden.swimmer = host.water.swimmer if host.get("water") else null
		burden.take(view.cells[active], TeamMesh.GRIPS, CARRY_PACE, TeamMesh.cell)
		_play("lift")
	elif not mine and carrying():
		burden.leave()
	view.point(_goals(needs))


func _goals(needs: TeamJob) -> Array:
	var goals: Array = []
	var rack := Vector3.UP * 1.9
	if player.dying:
		return goals
	if needs and needs.kind == TeamJob.Kind.CELL:
		if carrying():
			goals.append([sites[active] + rack, "FIT IT HERE", Hud.GOLD])
		elif needs.cell == TeamJob.Cell.CARRIED:
			goals.append([needs.cell_at + rack, "COVER THEM", Hud.GREEN])
		else:
			goals.append([(Sites.rack_of(active) if needs.cell == TeamJob.Cell.RACKED else needs.cell_at) + rack, "POWER CELL", Hud.GOLD])
	elif needs and needs.kind == TeamJob.Kind.BREAKERS:
		for each: Array in [[Sites.rack_of(active), needs.far_left, "FAR BREAKER"], [sites[active], needs.near_left, "GENERATOR BREAKER"]]:
			goals.append([each[0] + rack, "%s UP  %d" % [each[2], ceili(each[1])] if each[1] > 0.0 else each[2], Hud.GREEN if each[1] > 0.0 else Hud.GOLD])
	else:
		var here := zone.to_local(player.global_position)
		for i: int in rules.doors.rows:
			if not rules.doors.rows[i]["open"] and _flat(here, sites[i]) < LEAVE_RANGE:
				goals.append([Sites.store_of(i) + Vector3.UP * 2.6, "PRY IT OPEN", Hud.GOLD])
	return goals


## A bar in a steel door is heard a long way off, and by more than people.
func _hear_team(delta: float) -> void:
	_creak -= delta
	for i: int in rules.doors.rows:
		var row: Dictionary = rules.doors.rows[i]
		if row["at"].is_empty() or _creak > 0.0:
			continue
		_creak = 0.7
		WorldSfx.play_made(Sounds.cue("pry"), view.stores[i].global_position + Vector3.UP, -4.0, 40.0, 8.0)


## What the wave asks for, once as it begins and once when it is done.
func _tell_job() -> void:
	var needs: TeamJob = jobs.get(active)
	if needs == null or needs.kind == TeamJob.Kind.NONE or phase != Phase.LIVE:
		_told_team = 0
		return
	var mark := wave * 2 + int(needs.done)
	if mark == _told_team:
		return
	var fresh := _told_team == 0
	_told_team = mark
	if needs.done:
		if not fresh:
			_play("crank")
			hud.announce("POWER IS BACK", "The generator holds. Clear the rest.", "clear")
		return
	_play("reset")
	if needs.kind == TeamJob.Kind.CELL:
		hud.announce("WAVE %d  ·  GENERATOR RUNNING DOWN" % wave, "One brings a power cell, the others hold the generator" if Net.is_online() else "Bring a power cell from the rack", "wave")
	else:
		hud.announce("WAVE %d  ·  BREAKERS TRIPPED" % wave, "Throw both together, one of you at each" if Net.is_online() else "Throw the far one, then run for the generator", "wave")


# In a shared world

## On the relay one of the players does. The dedicated server has rules of its own.
func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and host != null and host.get("is_keeper") == true


## This game has just become the one that runs the zombies.
func take_over() -> void:
	if not Net.is_online():
		return
	rules.adopt(_heard, jobs)
	_spread()


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			if _runs_world():
				_send(_words(), from)
		"start":
			if not _runs_world() or not ClanPass.number(data.get("i")):
				return
			var body: Variant = host.remotes.get(from)
			var spots: Array = host._bodies().map(func(other: Node3D) -> Vector3: return zone.to_local(other.global_position))
			if is_instance_valid(body) and not body.is_down() and rules.start(int(data["i"]), zone.to_local(body.global_position), 1.4, spots):
				_spread()
		"job", "pry":
			if not _runs_world() or not ClanPass.number(data.get("i")):
				return
			var body: Variant = host.remotes.get(from)
			if not is_instance_valid(body) or body.is_down():
				return
			var spot := zone.to_local(body.global_position)
			if data["do"] == "job":
				if data.get("what") is String and rules.work(int(data["i"]), data["what"], from, spot, _people(), 1.4):
					_spread()
			elif rules.doors.pry(int(data["i"]), from, data.get("on") is bool and data["on"], spot, 1.4):
				_spread()
		_:
			if data.get("rows") is Array and (Net.using_dedicated or not _runs_world() and int(host._keeper) in [0, from]):
				_knows = true
				if not _runs_world():
					_hear_jobs(data.get("jobs"))
					rules.doors.read(data.get("doors"))
				_hear(data["rows"])


func _spread() -> void:
	_send(_words())
	jobs.clear()
	for i: int in rules.rows:
		jobs[i] = rules.rows[i]["job"]
	_hear(rules.pack())


func _words() -> Dictionary:
	return {"rows": rules.pack(), "jobs": rules.pack_jobs(), "doors": rules.doors.pack()}


func _hear_jobs(told: Variant) -> void:
	var own: TeamJob = jobs.get(active) if running() and not _following else null
	jobs.clear()
	if own:
		jobs[active] = own
	if told is Array:
		for each: Variant in (told as Array).slice(0, Sites.count()):
			var made: TeamJob = TeamJob.read(each)
			if made and not (own and made.site == active):
				jobs[made.site] = made


func _hear(told: Array) -> void:
	_heard = Rules.checked(told)
	for i in views.size():
		MeshKit.set_running(views[i], _is_running(i))
	if _is_running(_asked):
		_asked = -1


func _is_running(i: int) -> bool:
	return _is_told(i) or i >= 0 and i == active and phase != Phase.IDLE


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": "ow_hold", "op": "ow_hold"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller: int = int(host.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me:
		_me = me
		_teller = teller
		_asked = -1
		_knows = false
		rules.forget()
		if not running() or _following:
			jobs.clear()
		_hear([])
		if me != 0:
			_send({"do": "hello"})
	elif teller != _teller:
		# Somebody else runs the zombies now. If their game knows nothing of this, it is over.
		_teller = teller
		_knows = false
		_hush = PATIENCE
		if teller != 0 and teller != me:
			_send({"do": "hello"}, teller)
	if _runs_world():
		_knows = true
		rules.between = 0.25 if fast else BETWEEN
		# Far from every holdout the places of the players are not needed, so they are not gathered.
		if rules.needs_spots(delta):
			_rule_spots = host._bodies().map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))
			_rule_people = _people()
		if rules.tick(delta, _rule_spots, _rule_people):
			_spread()
	elif me != 0 and not _knows and not _heard.is_empty():
		_hush -= delta
		if _hush <= 0.0:
			_hear([])
	if _asked >= 0:
		_ask_wait -= delta
		if _ask_wait <= 0.0:
			var i := _asked
			_asked = -1
			if not _knows and not running() and player and _flat(zone.to_local(player.global_position), sites[i]) <= REACH:
				_start_alone(i)
	_break_left -= delta if _following else 0.0
	_keep_up()


## Whatever the shared holdout around this player does next.
func _keep_up() -> void:
	if player == null or zone == null or not _following and running():
		return
	var here := zone.to_local(player.global_position)
	var row: Array = []
	for each: Array in _heard:
		if _flat(here, sites[each[0]]) <= LEAVE_RANGE:
			row = each
	if row.is_empty() or _following and row[0] != active:
		if _following and running():
			reset("left" if _is_told(active) else "exit")
		_following = false
		return
	if not _following:
		if row[1] == Phase.DONE:
			return
		_following = true
		active = row[0]
		wave = 0
		_fought = 0
		hardware_paid = 0
		last_hardware = 0
		phase = Phase.IDLE
		_light_up(true)
		_play("crank")
		if hud:
			hud.announce("HOLDOUT  ·  %s" % Sites.title_of(active).to_upper(), "Generator live. Hold the building.", "wave")
	_left = row[3]
	if phase == row[1] and wave == row[2]:
		_tell_job()
		return
	wave = row[2]
	phase = row[1]
	match phase:
		Phase.LIVE:
			_fought = wave
			_play("sting")
			if hud:
				hud.announce("WAVE %d" % wave, "%d incoming" % _left, "wave")
			_tell_job()
		Phase.BREAK:
			_break_left = row[4]
			if _fought == wave:
				_pay_wave(wave)
				_restock()
				_play("clear")
				if hud:
					hud.announce("WAVE %d CLEAR" % wave, _paid_words() + "   ·   reload and re-barricade", "clear")
		Phase.DONE:
			_following = false
			if _fought == wave:
				_pay_wave(wave)
				_play("clear")
				if _crate != null and not crate_open:
					# The one from last time was never opened.
					_give_crate()
				_finish()
			else:
				_reset_idle()


func _is_told(i: int) -> bool:
	return _heard.any(func(row: Array) -> bool: return row[0] == i)


func grounded(i: int) -> bool:
	if i < 0 or i >= views.size() or views[i] == null:
		return false
	return absf(views[i].position.y - sites[i].y) < 0.2


func human_scale() -> bool:
	for zombie: Variant in pack:
		if not is_instance_valid(zombie):
			continue
		if zombie.scale.distance_to(Vector3.ONE) > 0.01:
			return false
		if int(zombie.kind) == Zombie.Kind.BOSS:
			return false
		var hull := zombie.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if hull == null:
			hull = zombie.get("_hull") as CollisionShape3D
		if hull and hull.shape is CapsuleShape3D and not bool(zombie.get("crawling")):
			var tall := (hull.shape as CapsuleShape3D).height
			if tall < 1.5 or tall > 2.05:
				return false
	return true


func _raise_sites() -> void:
	sites.clear()
	views.clear()
	_pads.clear()
	for i in Sites.count():
		var at := Sites.stand_of(i)
		sites.append(at)
		_pads.append(Sites.pad_of(i))
		var view := MeshKit.generator()
		view.position = at
		view.rotation.y = Sites.yaw_of(i)
		add_child(view)
		views.append(view)
		MeshKit.set_running(view, false)
		if not Sites.is_post(i):
			add_child(MeshKit.nest(at, i))


func _follow() -> void:
	if zone == null:
		return
	if global_transform != zone.global_transform:
		global_transform = zone.global_transform


## -1 for the crate, the number of a generator, or null.
func _aimed() -> Variant:
	var look := Aim.new(player)
	if is_instance_valid(_crate) and not crate_open:
		look.thing(-1, _crate)
	_weigh_team(look)
	if not running():
		for i in views.size():
			look.thing(i, views[i])
	return look.take()


## At a generator that has paid out: when it will again, and where to go until then.
func _say_rest(near: int) -> bool:
	var here := zone.to_local(player.global_position)
	var wait := rest.left(_pads[near])
	if wait == 0:
		return false
	var next := _next_ready(here)
	var other := "Next ready: %s, %.1f km" % [Sites.title_of(next), _flat(here, sites[next]) / 1000.0] if next >= 0 else ""
	hud.prompt.say("HOLDOUT DONE  ·  READY AGAIN IN %s" % Rest.words(wait).to_upper(), Hud.GOLD, other)
	return true


func _next_ready(here: Vector3) -> int:
	var best := -1
	var least := INF
	for i in sites.size():
		var gap := _flat(here, sites[i])
		if gap < least and rest.left(_pads[i]) == 0:
			least = gap
			best = i
	return best


## Over a generator that rests: until when.
func _tell_rests(delta: float) -> void:
	_sign_wait -= delta
	if _sign_wait > 0.0:
		return
	_sign_wait = SIGN_EVERY
	for i in views.size():
		var wait := rest.left(_pads[i])
		(views[i].get_node(^"Title") as Label3D).text = "" if wait == 0 else "Ready in %s" % Rest.words(wait)


## How the holdout stands, for as long as it lasts.
func _tell_standing(delta: float) -> void:
	_stand_wait -= delta
	if _stand_wait > 0.0 or player == null or zone == null:
		return
	_stand_wait = STAND_EVERY
	var words := ""
	var urgent := false
	var away := _flat(zone.to_local(player.global_position), sites[active]) if active >= 0 else INF
	if running() and away > LEAVE_RANGE * WARN_AT:
		words = "GO BACK TO THE GENERATOR  ·  %d m" % roundi(away)
		urgent = true
	elif phase == Phase.LIVE:
		words = "WAVE %d / %d  ·  %d LEFT" % [wave, waves_total, alive()]
		if job():
			words = _job_words(job()) + ("  ·  %d LEFT" % alive() if alive() > 0 else "")
	elif phase == Phase.BREAK:
		words = "WAVE %d CLEAR  ·  NEXT IN %d" % [wave, maxi(ceili(_break_left), 0)]
	elif phase == Phase.DONE and _crate != null and not crate_open and away <= LEAVE_RANGE:
		words = "OPEN THE SUPPLY CRATE"
	hud.follow("HOLDOUT  ·  %s" % Sites.title_of(active).to_upper() if words != "" else "", words, urgent)


func _job_words(needs: TeamJob) -> String:
	if needs.kind == TeamJob.Kind.CELL:
		return "BRING IT TO THE GENERATOR" if carrying() else "COVER THE POWER CELL" if needs.cell == TeamJob.Cell.CARRIED else "FETCH THE POWER CELL"
	return "THROW BOTH BREAKERS"


func _begin_wave(number: int) -> void:
	wave = number
	phase = Phase.LIVE
	jobs[active] = TeamJob.for_wave(active, number)
	_told_team = 0
	ways.forget()
	_clear_pack()
	_spawn_wave(number)
	_play("sting")
	if hud:
		hud.announce("WAVE %d" % number, "%d incoming" % _wave_count(number), "wave")
	_tell_job()


func _wave_count(number: int) -> int:
	return mini(3 + number, 8)


func _spawn_wave(number: int) -> void:
	var count := _wave_count(number)
	for n in count:
		var way := ways.from_afar(active, n, count, zone, _where_all(), [zone.to_local(player.global_position)] if player else [])
		var kind := Zombie.Kind.WALKER
		if number >= 4 and n == 0:
			kind = Zombie.Kind.BRUTE
		elif n % 3 == 0 and number >= 2:
			kind = Zombie.Kind.RUNNER
		_make_zombie(way[0], kind)
		Ways.set_out(pack.back(), way[1], zone)
	if number >= 2:
		_spawn_infected(number >= 3)


func _make_zombie(local: Vector3, kind: int) -> void:
	var zombie := CharacterBody3D.new()
	zombie.name = "HoldoutZombie%d" % _next_id
	zombie.set_script(Zombie)
	zombie.arena_id = _next_id
	_next_id += 1
	zombie.kind = kind
	zombie.health = float(TOUGHNESS[kind])
	zombie.full_health = zombie.health
	zombie.chase_speed = float(PACE[kind])
	zombie.notice_range = 42.0
	zombie.lose_range = 64.0
	add_child(zombie)
	zombie.position = local
	zombie.home = to_global(local)
	zombie.home_range = HOLD_RANGE
	if zone and zone.get("nav_map") != null:
		zombie.nav_map = zone.nav_map
	if player:
		zombie.player = player
	pack.append(zombie)


func _spawn_infected(wolves: bool) -> void:
	var wildlife := host.get_node_or_null("Wildlife") if host else null
	if wildlife == null or not wildlife.has_method("add_infected"):
		return
	var spots := 1 if not wolves else 2
	for n in spots:
		var at: Vector3 = ways.from_afar(active, n * 3 + 1, 7, zone, _where_all(), [zone.to_local(player.global_position)] if player else [], HOUND_SEES)[0]
		var beast: Node3D = wildlife.add_infected(at, n == 0, float(n) * 1.4)
		if beast:
			beast.set_meta(&"holdout", true)
			infected.append(beast)


## Everyone in the wave who is still up.
func _pressing() -> Array:
	return pack.filter(func(zombie: Variant) -> bool: return is_instance_valid(zombie) and not zombie.dead) + infected.filter(_beast_pressing)


func _where_all() -> Array:
	return _pressing().map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))


func _tend_wave(delta: float) -> void:
	if phase == Phase.LIVE and player and not player.dying:
		ways.tend(delta, active, _pressing(), [zone.to_local(player.global_position)], zone)


func _watch_wave() -> void:
	if phase != Phase.LIVE:
		return
	_tell_job()
	if alive() > 0:
		return
	if job():
		# The wave is not over before the generator is back.
		if job().one_more(get_process_delta_time()):
			_make_zombie(Ways.open(active, Sites.way_in(active, job().late * 3, 8), zone, [], [zone.to_local(player.global_position)]), Zombie.Kind.WALKER)
		return
	_pay_wave(wave)
	_play("clear")
	if wave >= waves_total:
		if not Net.is_online():
			rules.doors.release(active, 1)
		_finish()
		return
	phase = Phase.BREAK
	_restock()
	_break_left = 0.25 if fast else BETWEEN
	if hud:
		hud.announce("WAVE %d CLEAR" % wave, _paid_words() + "   ·   reload and re-barricade", "clear")


## Each site pays a wave once until it has rested.
func _pay_wave(number: int) -> void:
	last_hardware = 0
	if rest.paid(_pads[active]) >= number:
		return
	rest.note(_pads[active], number)
	last_hardware = Loot.wave_pay(number)
	hardware_paid += last_hardware
	_add_hardware(last_hardware, "Holdout")


func _paid_words() -> String:
	return "+%d hardware" % last_hardware if last_hardware > 0 else "Already paid here"


## Rounds for the next wave, so that a new player's pistol lasts to the end.
func _restock() -> void:
	if player == null or player.dying:
		return
	var got: Dictionary = player.add_ammo(RESTOCK)
	if got["amount"] > 0:
		hud.prompt.toast("+%d Rounds  ·  %s" % [got["amount"], Weapons.spec(got["weapon"]).get("label", "")], Color("8FE3C8"))


func _finish() -> void:
	held.emit(active, _people().values().filter(func(who: Array) -> bool: return _flat(who[0], sites[active]) <= HOLD_RANGE).size() > 1)
	var wait := rest.left(_pads[active])
	if wait > 0:
		# Somebody else started it, and this player was paid here not long ago.
		if hud:
			hud.announce("HOLDOUT HELD", "Already paid here   ·   pays you again in %s" % Rest.words(wait), "clear")
		_clear_crate()
		_reset_idle()
		return
	rest.note(_pads[active], Rest.HELD)
	last_hardware = Loot.FINISH_PAY
	hardware_paid += last_hardware
	_add_hardware(last_hardware, "Holdout")
	phase = Phase.DONE
	_spawn_crate()
	_light_up(true)
	_feel_held()
	if hud:
		hud.announce("HOLDOUT HELD", "+%d hardware   ·   supply crate unlocked" % hardware_paid, "clear", 3.8)


## Dust at the generator, the crate hitting the ground, and a kick in the view if this player is there.
func _feel_held() -> void:
	if active < 0 or zone == null:
		return
	var at: Vector3 = zone.to_global(sites[active])
	FX.dust(zone, at, 1.6)
	_play("set_down")
	if player == null:
		return
	var dist := player.global_position.distance_to(at)
	var rig: Node = player.get("camera_rig")
	if rig and rig.has_method("add_shake") and not bool(Settings.get_value("reduced_flashes")):
		var kick := clampf(0.55 / maxf(dist, 8.0), 0.012, 0.04) * float(Settings.get_value("shake"))
		rig.add_shake(kick, randf_range(-kick, kick) * 0.35, 6.5)


func _spawn_crate() -> void:
	_clear_crate()
	_crate = MeshKit.crate()
	_crate.position = Sites.crate_of(active)
	_crate.rotation.y = views[active].rotation.y if Sites.is_post(active) else 0.0
	add_child(_crate)
	crate_open = false
	var known: Array = []
	var mods := host.get_node_or_null("WeaponMods") if host else null
	if mods and mods.get("unlocked") is Array:
		known = mods.unlocked
	crate_loot = Loot.crate_finds(dice, known)
	if Sites.is_post(active):
		crate_loot.append_array(Loot.ARMY)


## It stays there empty for a while, with its lid up.
func _leave_crate() -> void:
	MeshKit.open_crate(_crate)
	_crate.create_tween().tween_callback(_crate.queue_free).set_delay(EMPTY_STAYS)
	_crate = null


func _give_crate() -> void:
	Spill.burst(host, _crate.global_position + Vector3.UP * 1.0, crate_loot, "Holdout crate")


func _add_hardware(amount: int, why: String, quiet := false) -> void:
	var trading: Variant = host.get("trading") if host else null
	if trading and trading.has_method("add_hardware"):
		trading.add_hardware(amount, why, quiet)


func _check_leave() -> void:
	if player == null or zone == null or active < 0:
		return
	var here := zone.to_local(player.global_position)
	if phase == Phase.DONE:
		return
	if _flat(here, sites[active]) > LEAVE_RANGE:
		reset("exit")


func _keep_targets() -> void:
	if player == null:
		return
	var prey := _nearest_survivor()
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			zombie.player = prey


func _nearest_survivor() -> Node3D:
	var best: Node3D = player
	var gap := INF
	if player:
		gap = 0.0
		best = player
	if host and host.get("remotes") is Dictionary:
		for friend: Variant in host.remotes.values():
			if not is_instance_valid(friend) or friend.get("got_state") != true:
				continue
			if friend.has_method("is_down") and friend.is_down():
				continue
			var d: float = friend.global_position.distance_squared_to(player.global_position)
			if best == player or d < gap:
				# Prefer whoever is closer to the generator so co-op holdouts press the building.
				var to_gen: float = friend.global_position.distance_squared_to(to_global(sites[active]))
				if to_gen < HOLD_RANGE * HOLD_RANGE:
					best = friend
					gap = d
	return best


func _beast_pressing(beast: Variant) -> bool:
	if not is_instance_valid(beast) or beast.get("dead") == true:
		return false
	if active < 0:
		return false
	var at: Vector3 = beast.position if beast.get("life") != null else zone.to_local(beast.global_position)
	return _flat(at, sites[active]) <= LEAVE_RANGE


func _clear_pack() -> void:
	for zombie: Variant in pack:
		if is_instance_valid(zombie):
			zombie.queue_free()
	pack.clear()
	var wildlife := host.get_node_or_null("Wildlife") if host else null
	for beast: Variant in infected:
		if is_instance_valid(beast) and beast.get("dead") != true and beast.has_method("take_hit"):
			beast.take_hit(999.0, 0)
		if wildlife and wildlife.get("infected") is Array:
			wildlife.infected.erase(beast)
		if is_instance_valid(beast):
			beast.queue_free()
	infected.clear()


func _clear_crate() -> void:
	if _crate and is_instance_valid(_crate):
		_crate.queue_free()
	_crate = null


func _reset_idle() -> void:
	phase = Phase.IDLE
	wave = 0
	active = -1
	_break_left = 0.0
	_light_up(false)


func _light_up(on: bool) -> void:
	if active >= 0 and active < views.size():
		MeshKit.set_running(views[active], on)
		if on:
			_flood.position = sites[active] + Vector3(0, 2.6, 0)
	_flood.visible = on
	_flood.light_energy = _lamp_power() if on else 0.0
	if on:
		_hum.stream = Sounds.cue("hum")
		_hum.position = sites[active] + Vector3.UP * 0.7
		if not _hum.playing:
			_hum.play()
	else:
		_silence()
		for i in views.size():
			MeshKit.set_running(views[i], _is_told(i))


## The sun outshines the lamps. By night they light the whole yard. While the generator runs down
## they brown out, and with its breakers tripped there is next to nothing.
func _lamp_power() -> float:
	var needs := job()
	var share := 1.0
	if needs:
		share = 0.06 if needs.kind == TeamJob.Kind.BREAKERS else 0.45 + 0.12 * sin(_clock * 3.1) * sin(_clock * 7.3)
	return lerpf(1.2, 5.4, clampf(WorldStimuli.darkness, 0.0, 1.0)) * share


func _pulse_stimuli() -> void:
	_hum_wait -= get_process_delta_time()
	if _hum_wait > 0.0 or active < 0:
		return
	_hum_wait = 0.45
	var at := to_global(sites[active] + Vector3.UP * 0.8)
	WorldStimuli.hum(at, self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, to_global(sites[active] + Vector3.UP * 2.1), 34.0, self)


func _paint() -> void:
	var lit := running() or phase == Phase.DONE
	if _flood:
		_flood.light_energy = _lamp_power() if lit else 0.0
		if lit and active >= 0:
			_flood.position = sites[active] + Vector3(0, 2.6, 0)
			if player and zone and _flat(zone.to_local(player.global_position), sites[active]) < HOLD_RANGE:
				_flood.visible = true
		elif not lit:
			_flood.visible = false
	if active >= 0 and active < views.size():
		MeshKit.set_running(views[active], lit and not (job() and job().kind == TeamJob.Kind.BREAKERS))


func _on_player_hit(node: Node, amount: float, zone_hit: int) -> bool:
	if owns(node):
		if node.get("dead") == true:
			return false
		if player.dying and not player.last_stand:
			return false
		if zone_hit != Zombie.Zone.BLAST:
			node.hit_from = player.global_position
		var round: String = node.hit_round
		node.hit_by = player.weapon
		node.hit_round = round
		node.hit_dir = Zombie.blow_dir(player) if zone_hit == Zombie.Zone.MELEE or node.struck_how > 0 or Weapons.is_melee(player.weapon) else Vector3.ZERO
		if zone_hit == Zombie.Zone.HEAD:
			WorldSfx.headshot_tick()
		if node.take_hit(amount, zone_hit):
			# Worth the same as any other infected.
			host._count_kill(zone_hit, int(node.variant), node)
		_watch_wave()
		return true
	if _world_hit.is_valid():
		return bool(_world_hit.call(node, amount, zone_hit))
	return false


func _play(named: String) -> void:
	if _voice == null:
		return
	_voice.stream = Sounds.cue(named)
	if active >= 0:
		_voice.position = sites[active] + Vector3.UP * 0.8
	_voice.play()


func _silence() -> void:
	if _hum and _hum.playing:
		_hum.stop()
	WorldStimuli.silence(self)


func _voice3d(named: String) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.name = named
	voice.max_distance = 48.0
	voice.unit_size = 8.0
	voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	add_child(voice)
	return voice


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
