extends "res://tools/qa_open_world.gd"
## Physical MMO gun range, time trials and quarantine zombie rounds.
## timeout 90 godot --headless --path godot res://tools/qa_mmo_arenas.tscn -- --no-signin

const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")
const TimeTrial := preload("res://scripts/mmo_arenas/world_time_trial.gd")
const GunRange := preload("res://scripts/mmo_arenas/world_gun_range.gd")
const Yard := preload("res://scripts/mmo_arenas/world_zombie_arena.gd")

var arenas: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	WorldStimuli.reset()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	arenas = p.get_node_or_null("MmoArenas")
	ok("PLAY raises the MMO arena landmarks", arenas != null)
	if arenas == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	arenas.apply_fast()
	_check_glow()
	_check_sites()
	await _check_range()
	await _check_trials()
	await _check_zombies()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_glow() -> void:
	ok("scoreboard glow sits above the AgX threshold", MeshKit.GLOW_BOARD > 1.2 and MeshKit.GLOW_BOARD > WorldGrade.GLOW_FROM, MeshKit.GLOW_BOARD)
	ok("gate glow sits above the AgX threshold", MeshKit.GLOW_GATE > 1.2, MeshKit.GLOW_GATE)
	ok("siren strobe glow sits above the AgX threshold", MeshKit.GLOW_STROBE > 1.2, MeshKit.GLOW_STROBE)


func _check_sites() -> void:
	ok("the gun range is in the world", arenas.gun_range != null)
	ok("both time-trial courses are in the world", arenas.parkour != null and arenas.highway != null)
	ok("the quarantine yard is in the world", arenas.zombies != null)
	ok("landmarks stay clear of player spawn", arenas.spawn_clear(), arenas.sites())
	var spawn: Vector3 = Places.arrival(0)
	for at: Vector3 in arenas.sites():
		ok("landmark sits on the ground", absf(at.y - Places.height_at(at.x, at.z)) < 0.08, at)
		ok("landmark is away from spawn", Vector2(at.x - spawn.x, at.z - spawn.z).length() >= 70.0, at)
	ok("parkour course has checkpoint rings", arenas.parkour.gates.size() >= 4, arenas.parkour.gates.size())
	ok("highway course has vehicle gates", arenas.highway.gates.size() >= 4, arenas.highway.gates.size())
	ok("gun range has steel at 15/35/65/100 m", arenas.gun_range.targets.size() == 4, arenas.gun_range.targets.size())
	ok("range scoreboard is lit", arenas.gun_range.glow_energy() > 1.2, arenas.gun_range.glow_energy())
	ok("trial gates are lit", arenas.parkour.glow_energy() > 1.2 and arenas.highway.glow_energy() > 1.2)


func _check_range() -> void:
	var range_node: GunRange = arenas.gun_range
	ok("range console is in reach", not range_node.offer(range_node.console_at(), "E").is_empty(), range_node.offer(range_node.console_at(), "E"))
	ok("ammo bench is in reach", range_node.offer(range_node.bench_at(), "E").get("act", "") == "ammo")
	var mag_was := 0
	if p.player._ammo.has(p.player.weapon):
		p.player._ammo[p.player.weapon]["reserve"] = 0
		mag_was = int(p.player._ammo[p.player.weapon]["mag"])
		p.player._ammo[p.player.weapon]["mag"] = 0
	ok("the ammo bench refills the gun", range_node.refill() and int(p.player._ammo[p.player.weapon]["reserve"]) > 0, p.player._ammo.get(p.player.weapon, {}))
	range_node.start_free()
	ok("free-fire raises the steel", range_node.target_up(0) and range_node.mode == GunRange.Mode.FREE, range_node.mode)
	range_node.note_shot()
	ok("a steel hit clangs and flips the target", range_node.hit_target(0) and not range_node.target_up(0) and range_node.last_clang, range_node.hits)
	ok("free-fire scores the hit", range_node.score >= 100 and range_node.hits == 1, [range_node.score, range_node.hits])
	ok("the 30s drill starts", range_node.start_drill() and range_node.mode == GunRange.Mode.COUNT, range_node.mode)
	var waited := 0.0
	while range_node.mode == GunRange.Mode.COUNT and waited < 1.0:
		await ticks(2)
		waited += 2.0 / 60.0
	ok("the drill goes live", range_node.mode == GunRange.Mode.LIVE, range_node.mode)
	for i in range_node.targets.size():
		range_node.note_shot()
		range_node.hit_target(i, i == 0)
	ok("drill hits add score", range_node.hits >= 4 and range_node.score >= 400, [range_node.hits, range_node.score])
	waited = 0.0
	while range_node.mode == GunRange.Mode.LIVE and waited < 2.0:
		await ticks(2)
		waited += 2.0 / 60.0
	ok("the drill finishes cleanly", range_node.mode == GunRange.Mode.DONE, range_node.mode)
	ok("the drill reports DPS", range_node.dps > 0.0, range_node.dps)
	ok("accuracy is computed from shots and hits", range_node.accuracy() > 0.0, range_node.accuracy())
	range_node.start_free()
	var steel: Node3D = range_node.target_body(1)
	var on_steel: Vector3 = steel.global_position + Vector3(0, 0.18, 0)
	var beside: Vector3 = on_steel + Vector3(2.4, 0, 0)
	var from: Vector3 = range_node.console_at() + Vector3(0, 1.4, 2.0)
	range_node._on_net_shot(from, [beside])
	ok("a missed shot leaves the steel standing", range_node.target_up(1), range_node.hits)
	range_node._on_net_shot(from, [on_steel])
	ok("a shot that lands on steel flips that target", not range_node.target_up(1), range_node.hits)
	# Restore a usable magazine so later shots still work.
	if p.player._ammo.has(p.player.weapon) and mag_was >= 0:
		p.player._ensure_ammo(p.player.weapon)


func _check_trials() -> void:
	ok("parkour countdown starts", arenas.parkour.start() and arenas.parkour.phase == TimeTrial.Phase.COUNTDOWN, arenas.parkour.phase)
	var waited := 0.0
	while arenas.parkour.phase == TimeTrial.Phase.COUNTDOWN and waited < 1.0:
		await ticks(2)
		waited += 2.0 / 60.0
	ok("parkour goes live after the countdown", arenas.parkour.phase == TimeTrial.Phase.LIVE, arenas.parkour.phase)
	ok("highway kiosk stays usable during a parkour run", arenas.highway.offer(arenas.highway.kiosk_at(), "E").get("act", "") == "start", arenas.highway.offer(arenas.highway.kiosk_at(), "E"))
	ok("parkour status stays at the parkour kiosk", arenas.parkour.offer(arenas.highway.kiosk_at(), "E").is_empty(), arenas.parkour.offer(arenas.highway.kiosk_at(), "E"))
	arenas.parkour.phase = TimeTrial.Phase.IDLE
	arenas.parkour.clock = 0.0
	await _run_trial(arenas.parkour, "parkour")
	await _run_trial(arenas.highway, "highway")


func _run_trial(trial: TimeTrial, tag: String) -> void:
	ok("%s start kiosk is in reach" % tag, trial.offer(trial.kiosk_at(), "E").get("act", "") == "start", trial.offer(trial.kiosk_at(), "E"))
	var cash_was: int = p.trading.hardware
	var scrap_was: int = p.trading.scrap
	ok("%s countdown starts" % tag, trial.start() and trial.phase == TimeTrial.Phase.COUNTDOWN, trial.phase)
	var waited := 0.0
	while trial.phase == TimeTrial.Phase.COUNTDOWN and waited < 1.0:
		await ticks(2)
		waited += 2.0 / 60.0
	ok("%s goes live after the countdown" % tag, trial.phase == TimeTrial.Phase.LIVE, trial.phase)
	await ticks(8)
	var gates := trial.gates.size()
	for i in gates:
		ok("%s advances checkpoint %d" % [tag, i + 1], trial.force_gate(), trial.next_gate)
	ok("%s finishes" % tag, trial.phase == TimeTrial.Phase.DONE, trial.phase)
	ok("%s records a medal tier" % tag, trial.last_medal >= 0 and trial.last_medal <= 3 and trial.medal_name() != "", [trial.last_medal, trial.medal_name()])
	ok("%s records a personal best" % tag, trial.best > 0.0, trial.best)
	await ticks(4)
	ok("%s pays Cash and Scrap" % tag, p.trading.hardware == cash_was + trial.last_hardware and p.trading.scrap == scrap_was + trial.last_scrap, [p.trading.hardware - cash_was, p.trading.scrap - scrap_was, arenas.last_reward])
	ok("%s payout is Cash and Scrap" % tag, int(arenas.last_reward.get("hardware", 0)) > 0 and int(arenas.last_reward.get("scrap", 0)) > 0, arenas.last_reward)


func _check_zombies() -> void:
	var yard: Yard = arenas.zombies
	ok("the siren lever is in reach", yard.offer(yard.siren_at(), "E").get("act", "") == "siren", yard.offer(yard.siren_at(), "E"))
	WorldStimuli.reset()
	ok("pulling the siren starts round 1", yard.pull_siren() and yard.round_number == 1 and yard.phase == Yard.Phase.LIVE, [yard.round_number, yard.phase])
	await ticks(8)
	ok("round 1 sends a grounded wave", yard.alive() > 0, yard.alive())
	var human := true
	for zombie: Variant in yard.pack:
		if is_instance_valid(zombie):
			human = human and zombie.get("humanoid") != null and int(zombie.get("kind")) != 3
	ok("the wave is human-proportioned zombies", human, yard.pack.size())
	yard._begin_round(4)
	await ticks(8)
	var brutes := 0
	for zombie: Variant in yard.pack:
		if is_instance_valid(zombie) and int(zombie.get("kind")) == 2:
			brutes += 1
	ok("round 4 sends a brute", brutes > 0, brutes)
	var home_was: Vector3 = yard.pack[0].home
	var lure_was: Vector3 = yard.pack[0]._lure
	yard.pack[0]._lure = home_was + Vector3(3, 0, 0)
	var by := Vector3(12, 0, 0)
	arenas.shift_world(by)
	ok("origin shift moves yard zombie home", yard.pack[0].home.is_equal_approx(home_was + by), [home_was, yard.pack[0].home])
	ok("origin shift moves yard zombie lure", yard.pack[0]._lure.is_equal_approx(home_was + Vector3(3, 0, 0) + by), yard.pack[0]._lure)
	arenas.shift_world(-by)
	yard.pack[0]._lure = lure_was
	yard._begin_round(1)
	await ticks(8)
	var prey: Node = yard.pack[0]
	var health_was := float(prey.get("health"))
	ok("yard zombies take open-world hits", p.player.match_hit.call(prey, 1.0, 0) and float(prey.get("health")) < health_was, [health_was, prey.get("health")])
	ok("the siren emits WorldStimuli", yard.stimuli_live and WorldStimuli.count() > 0, WorldStimuli.count())
	var heard := WorldStimuli.strongest(p.zone.to_global(yard.site) + Vector3(10, 0, 0))
	ok("the siren blast can draw infected", heard != null, heard.kind if heard else -1)
	ok("the gantry strobe is lit", yard.glow_energy() > 1.2, yard.glow_energy())
	yard.clear_wave()
	await ticks(10)
	ok("clearing the wave opens the extract window", yard.phase == Yard.Phase.BREAK, yard.phase)
	ok("round 1 pays Cash and Scrap into the pot", yard.pending_hardware > 0 and yard.pending_scrap > 0, [yard.pending_hardware, yard.pending_scrap])
	var cash_was: int = p.trading.hardware
	var scrap_was: int = p.trading.scrap
	ok("extract banks the pot", yard.extract() and yard.phase == Yard.Phase.OVER, yard.phase)
	arenas._pay(yard.banked_hardware, yard.banked_scrap, "zombie extract")
	ok("extract pays Cash and Scrap", p.trading.hardware > cash_was and p.trading.scrap > scrap_was, [p.trading.hardware - cash_was, p.trading.scrap - scrap_was])
	ok("the extract switch is in reach", yard.extract_at().distance_to(yard.site) > 1.0, yard.extract_at())
