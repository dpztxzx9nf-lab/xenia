extends "res://tools/qa_open_world.gd"
## The bunker vaults, played alone with real input where a player gives it: every bunker is
## whole and can be walked, the breakers bring the lamps and the lock to life, sleepers wake
## to light, shots and breakers, a breach sounds its alarm and calls the infected down the
## stairs, the vault opens on its loot, and all of it seals and starts over.
## godot --headless --path godot res://tools/qa_bunker_vaults.tscn -- --no-signin
## Add --part=shape, walk, power, sleepers, breach, reset, maps or sharing to run one part.
## With --part=server --insecure --bind=127.0.0.1 --port=<free port> it is the dedicated server
## that is raided instead.

const Ground := preload("res://tools/loot_on_ground.gd")
const Sites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Rules := preload("res://scripts/world_gen/bunker_vaults/bunker_rules.gd")
const Vaults := preload("res://scripts/world_gen/bunker_vaults/bunker_vaults.gd")
const View := preload("res://scripts/world_gen/bunker_vaults/bunker_view.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const LootBeam := preload("res://scripts/world_gen/loot_beam.gd")
const WorldMap := preload("res://scripts/world_gen/world_map.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const D := Sites.DEPTH

const ClanSites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Zombie := preload("res://scripts/zombie.gd")

var b: Vaults


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	WorldStimuli.reset()
	if "--part=server" in OS.get_cmdline_user_args():
		await _check_server()
		print("DONE fails=", fails)
		get_tree().quit(mini(fails, 1))
		return
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	b = p.bunkers
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	for part: String in ["shape", "walk", "power", "sleepers", "breach", "reset", "maps", "sharing"]:
		if _part(part):
			var began := Time.get_ticks_msec()
			await call("_check_" + part)
			print("---- %s: %.1f s" % [part, (Time.get_ticks_msec() - began) / 1000.0])
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


## Stand at a place of a bunker's own space.
func stand(i: int, at: Vector3, look := Vector3.BACK) -> void:
	var spot := Sites.frame_of(i) * at
	put(Vector3(spot.x, Places.height_at(spot.x, spot.z) + 0.1, spot.z))
	p.player.global_position = b.at(i, at + Vector3.UP * 0.05)
	p.player.velocity = Vector3.ZERO
	p.player.health = p.player.max_health
	p._snap_footing()
	p.player.force_update_transform()
	face(Sites.frame_of(i).basis * look)


## Where the player is in that space.
func at(i: int) -> Vector3:
	return Sites.into(i, here())


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame


func ray(i: int, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(b.at(i, from), b.at(i, to), 1, [p.player.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(query)


func alone() -> void:
	for id: int in p._zombies.keys():
		p._retire(p._zombies[id])
	p._zombies.clear()
	b.infected.forget()
	for row in b.rules.rows:
		row["infected"] = 0
	WorldStimuli.reset()


func start_over(i: int) -> void:
	alone()
	var row := b.rules.rows[i]
	row.merge({"phase": Rules.Phase.DARK, "left": 0.0, "mask": 0, "hatch": true, "empty": 0.0}, true)
	b.rules.changed.emit(i, "hatch", 1)
	b.views[i].settle()


func sounded(kind: int) -> bool:
	return WorldStimuli._sounds.any(func(noise: Object) -> bool: return noise.kind == kind and noise.until > WorldStimuli.now())


# Shape

func _check_shape() -> void:
	ok("five bunkers, each under a landmark", b.views.size() == 5 and Sites.SITES.size() == 5)
	var gap := INF
	for base in ClanSites.SITES:
		var yard := Places.flat([base["pad"], base["at"].x, base["at"].y])
		for i in Sites.SITES.size():
			for z: float in [-2.0, 22.0, 44.0]:
				var spot := Sites.frame_of(i) * Vector3(0, 0, z)
				gap = minf(gap, yard.distance_to(Vector2(spot.x, spot.z)))
	ok("none of them under a clan base", gap > 20.0, "%.0f m between them at least" % gap)
	for i in Sites.SITES.size():
		var id: String = Sites.SITES[i]["id"]
		stand(i, Vector3(0, 0, -4))
		await ticks(4)
		var hole := ray(i, Vector3(0, 1.0, 3.0), Vector3(0, -8, 3.0))
		var step: float = Sites.into(i, p.zone.to_local(hole["position"])).y if not hole.is_empty() else INF
		ok("%s: the ground is open over the stairs" % id, absf(step - Sites.ramp_at(3.0)) < 0.1, step)
		var beside := ray(i, Vector3(5.0, 1.0, 3.0), Vector3(5.0, -8, 3.0))
		ok("%s: and whole beside them" % id, not beside.is_empty() and absf(Sites.into(i, p.zone.to_local(beside["position"])).y) < 0.25)
		var bad: Array[String] = []
		for room: Array in [["hall", Vector3(0, 0, 20), [Vector3(-1.8, 0, 20), Vector3(1.8, 0, 13)]], ["alcove", Vector3(2.8, 0, 17.4), [Vector3(5.4, 0, 17.4), Vector3(2.8, 0, 16.0)]],
				["breaker room", Vector3(0, 0, 31), [Vector3(-5, 0, 31), Vector3(5, 0, 31), Vector3(3, 0, 27), Vector3(-3.5, 0, 35)]], ["vault", Vector3(0, 0, 40), [Vector3(-5, 0, 40), Vector3(5, 0, 40), Vector3(0, 0, 44), Vector3(3.5, 0, 35.6)]]]:
			var middle: Vector3 = room[1] + Vector3.UP * (-D + 1.0)
			if absf(_hit_y(i, middle, Vector3.DOWN * 3.0) + D) > 0.03:
				bad.append("%s floor" % room[0])
			if absf(_hit_y(i, middle, Vector3.UP * 4.0) - (-D + Sites.TALL)) > 0.1:
				bad.append("%s ceiling" % room[0])
			for wall: Vector3 in room[2]:
				var goal: Vector3 = wall + Vector3.UP * (-D + 1.0)
				# From just before the wall, square to it.
				var out := Vector3(signf(wall.x) if absf(absf(wall.x) - absf(middle.x)) > 0.1 else 0.0, 0, 0)
				if out == Vector3.ZERO or wall.z != middle.z:
					out = Vector3(0, 0, signf(wall.z - middle.z)) if wall.x == middle.x or room[0] != "hall" else out
				if ray(i, goal - out * 0.6, goal + out * 0.6).is_empty():
					bad.append("%s wall %s" % [room[0], wall])
		ok("%s: hall, alcove, breaker room and vault are closed in and solid" % id, bad.is_empty(), bad)
		var shut := ray(i, Vector3(0, -D + 1.2, 34.0), Vector3(0, -D + 1.2, 37.0))
		ok("%s: the vault door bars the way" % id, not shut.is_empty() and shut["collider"] == b.views[i].door())
		var shell: Array = b.views[i].find_children("Merged_*", "MeshInstance3D", true, false)
		ok("%s: drawn in full, with a breaker box for each breaker" % id, shell.size() == 5 and b.views[i].find_children("Breaker*", "Node3D", true, false).size() == Rules.breaker_count(i) and Rules.breaker_count(i) in [2, 3], [shell.size(), Rules.breaker_count(i)])


func _hit_y(i: int, from: Vector3, way: Vector3) -> float:
	var hit := ray(i, from, from + way)
	return Sites.into(i, p.zone.to_local(hit["position"])).y if not hit.is_empty() else INF


# On foot

func _check_walk() -> void:
	alone()
	b.rules.rows[0]["hatch"] = false
	b.views[0].settle()
	stand(0, Vector3(0, 0, -2.9))
	await ticks(10)
	var said := b.hud.offered()
	ok("the blast doors offer the key and say how it stands", "Open the blast doors" in said and "UNPOWERED" in b.hud.offered_detail(), [said, b.hud.offered_detail()])
	Input.action_press("move_forward")
	await ticks(90)
	Input.action_release("move_forward")
	ok("shut doors keep people out", at(0).z < -0.5, at(0))
	stand(0, Vector3(0, 0, -1.6))
	await ticks(5)
	await press()
	ok("the key opens them", b.rules.rows[0]["hatch"] and await until(func() -> bool: return b.views[0].hatch_gap() > 0.99, 2.0))
	stand(0, Vector3(0, 0, -1.2))
	Input.action_press("move_forward")
	var lowest := 0.0
	var off := 0.0
	for k in 900:
		await get_tree().physics_frame
		var now := at(0)
		lowest = minf(lowest, now.y)
		if now.z > 0.2:
			off = maxf(off, absf(now.y - Sites.ramp_at(now.z)))
		if now.z > 29.0:
			break
	Input.action_release("move_forward")
	ok("walks down the stairs, along the hall and into the breaker room", at(0).z > 29.0 and absf(at(0).y + D) < 0.08, at(0))
	ok("without floating or being lifted out", off < 0.35, "%.2f m off at most" % off)
	await ticks(60)
	ok("daylight does not reach down here", p.zone.atmosphere.shade > 0.95, p.zone.atmosphere.shade)
	ok("no lamp burns before the breakers are thrown", b.views[0].lamp_light(0) == 0.0 and b.views[0].lamp_light(1) == 0.0)
	var flare: Node3D = p.field_kit.put_flare(p.player.global_position + Vector3.UP, Vector3.ZERO)
	await ticks(90)
	ok("a flare comes to rest on this floor", is_instance_valid(flare) and absf(Sites.into(0, p.zone.to_local(flare.global_position)).y + D) < 0.3, Sites.into(0, p.zone.to_local(flare.global_position)).y)
	flare.queue_free()
	var frag: Node3D = p.throwables.throw_frag(Sites.frame_of(0).basis * Vector3.FORWARD)
	await ticks(45)
	ok("and a grenade stays down here too", is_instance_valid(frag) and Sites.into(0, p.zone.to_local(frag.global_position)).y < -3.0, Sites.into(0, p.zone.to_local(frag.global_position)).y if is_instance_valid(frag) else "gone")
	if is_instance_valid(frag):
		frag.queue_free()
	var before := at(0)
	p._move_origin(Vector3(here().x + 1400.0, here().y, here().z))
	await ticks(3)
	var hit := ray(0, Vector3(0, -D + 1, 31), Vector3(0, -D - 1, 31))
	ok("the bunker stays under the player when the world is moved", before.distance_to(at(0)) < 0.2 and not hit.is_empty(), [before, at(0)])
	p._move_origin(here())
	await ticks(3)
	face(Sites.frame_of(0).basis * Vector3.FORWARD)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await until(func() -> bool: return at(0).z < -1.0, 14.0)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await ticks(60)
	ok("and back up into the light", at(0).z < -1.0 and absf(at(0).y) < 0.3 and p.zone.atmosphere.shade < 0.05, [at(0), p.zone.atmosphere.shade])


# Breakers

func _check_power() -> void:
	var i := 2
	start_over(i)
	var panel := Vector3(Rules.PANEL.x, -D, 33.6)
	stand(i, panel)
	await ticks(5)
	await look_for("NO POWER")
	ok("without power the panel only says what it needs", "NO POWER" in b.hud.offered() and "3 more breakers" in b.hud.offered(), b.hud.offered())
	await press()
	ok("and pressing it does nothing", b.rules.rows[i]["phase"] == Rules.Phase.DARK)
	for k in 3:
		var place: Array = Rules.BREAKERS[k]
		stand(i, place[0] * Vector3(1, 0, 1) + place[1] * 1.2 + Vector3.UP * -D, -place[1])
		WorldStimuli.reset()
		await ticks(5)
		var rest := b.views[i].lever_angle(k)
		var red := b.views[i].pilot_glow(k)
		await look_for("Flip breaker")
		ok("breaker %d offers the key" % (k + 1), "Flip breaker %d of 3" % (k + 1) in b.hud.offered(), b.hud.offered())
		await press()
		ok("breaker %d is heard: a clunk and a hum" % (k + 1), b.rules.flipped(i, k) and sounded(WorldStimuli.Kind.BREAKER) and sounded(WorldStimuli.Kind.HUM))
		await ticks(40)
		var green := b.views[i].pilot_glow(k)
		ok("breaker %d: the handle swings over and its light turns" % (k + 1), absf(b.views[i].lever_angle(k) - rest) > 1.5 and red.r > red.g and green.g > green.r, [rest, b.views[i].lever_angle(k)])
		await until(func() -> bool: return b.views[i].lamp_light(k) > 1.0, 1.5)
		var glow := b.views[i].lamp_glow(k)
		ok("breaker %d: emergency lamps, bright enough to glow" % (k + 1), b.views[i].lamp_light(k) > 1.0 and glow.r > WorldGrade.GLOW_FROM and glow.r > glow.b * 2.0, [b.views[i].lamp_light(k), glow])
		ok("status after %d" % (k + 1), b.rules.status(i) == ["POWERING 1/3", "POWERING 2/3", "VAULT READY"][k], b.rules.status(i))
	var amber := b.views[i].lamp_glow(0)
	ok("with all three the lamps turn from red to amber", amber.g > 0.6 and amber.r > WorldGrade.GLOW_FROM, amber)


# Sleepers

func _check_sleepers() -> void:
	var i := 0
	start_over(i)
	b.rules.rows[i]["infected"] = 4
	stand(i, Vector3(0, 0, -8))
	ok("sleepers lie in the dark", await until(func() -> bool: return b.infected.sleepers[i].size() == 4, 4.0), b.infected.sleepers[i].size())
	await ticks(20)
	var fine := true
	var spots := []
	for zombie: CharacterBody3D in b.infected.sleepers[i].values():
		var spot := Sites.into(i, p.zone.to_local(zombie.global_position))
		spots.append(spot)
		fine = fine and zombie.asleep and zombie.variant == Variants.LURKER and absf(spot.y + D) < 0.12 and Sites.inside(p.zone.to_local(zombie.global_position)) == i
		# Nobody in here is bigger than a person.
		fine = fine and zombie.kind == Zombie.Kind.WALKER and zombie.scale.is_equal_approx(Vector3.ONE) and Zombie.BUILD[zombie.kind].y <= 1.1
	ok("asleep, on the floor, and of human size", fine, spots)
	# Light. The nearest one lies in the hall.
	var one := _bed(i, 0)
	stand(i, Vector3(-0.6, -D, 13.0))
	p.player.camera_rig.pitch = -0.2
	await ticks(50)
	ok("in the dark someone 5 m off is not noticed", one.asleep, one.global_position.distance_to(p.player.global_position))
	var way: Vector3 = one.aim_center() - p.player.global_position
	face(way * Vector3(1, 0, 1))
	WorldStimuli.beam(77, p.player.global_position + Vector3.UP * 1.4, (one.aim_center() - p.player.global_position - Vector3.UP * 1.4).normalized(), 25.0, deg_to_rad(18.0), [p.player.get_rid()] as Array[RID])
	var woke := await until(func() -> bool:
		WorldStimuli.beam(77, p.player.global_position + Vector3.UP * 1.4, (one.aim_center() - p.player.global_position - Vector3.UP * 1.4).normalized(), 25.0, deg_to_rad(18.0), [p.player.get_rid()] as Array[RID])
		return not one.asleep, 3.0)
	WorldStimuli.end_beam(77)
	ok("a flashlight beam wakes it", woke)
	# A breaker.
	_lay_again(i)
	await until(func() -> bool: return b.infected.sleepers[i].size() == 4, 4.0)
	stand(i, Vector3(3.6, -D, 17.0), Vector3.FORWARD)
	p.player.health = 100000.0
	var near := _bed(i, 0)
	await ticks(2)
	b.ask(i, "breaker", 0)
	ok("throwing a breaker wakes the ones near it", b.rules.flipped(i, 0) and await until(func() -> bool: return not near.asleep, 1.5))
	# A shot.
	start_over(i)
	b.rules.rows[i]["infected"] = 4
	stand(i, Vector3(0, 0, -8))
	await until(func() -> bool: return b.infected.sleepers[i].size() == 4, 4.0)
	stand(i, Vector3(0, -D, 12.4))
	await ticks(10)
	var asleep := _asleep(i)
	p.player.equip_weapon("m4")
	p._on_own_shot(Vector3.ZERO, [])
	ok("gunfire in the hall wakes them", asleep >= 3 and await until(func() -> bool: return _asleep(i) == 0, 2.0), [asleep, _asleep(i)])
	var hp: float = p.player.health
	ok("and they come and bite", await until(func() -> bool: return p.player.health < hp, 14.0), p.player.health)
	# One that dies stays dead, one that is only left behind does not.
	stand(i, Vector3(0, -D, 12.4))
	var victim: int = b.infected.sleepers[i].keys()[0]
	p._land_hit(Net.local_id, victim, 40.0, Zombie.Zone.HEAD)
	p._land_hit(Net.local_id, victim, 40.0, Zombie.Zone.HEAD)
	await ticks(20)
	ok("a dead one is counted off", b.rules.rows[i]["infected"] == 3, b.rules.rows[i]["infected"])
	stand(3, Vector3(0, 0, -5))
	b.rules.rows[3]["infected"] = 0
	ok("far from it nothing is left running", await until(func() -> bool: return b.infected.sleepers[i].is_empty() and p._zombies.is_empty(), 1.5), p._zombies.size())
	stand(i, Vector3(0, 0, -8))
	ok("and the three that lived lie there again", await until(func() -> bool: return b.infected.sleepers[i].size() == 3, 4.0) and _asleep(i) == 3, b.infected.sleepers[i].size())


func _asleep(i: int) -> int:
	return b.infected.sleepers[i].values().filter(func(zombie: Variant) -> bool: return is_instance_valid(zombie) and zombie.asleep).size()


func _bed(i: int, which: int) -> CharacterBody3D:
	var bed: Array = b.infected.BEDS[which]
	var best: CharacterBody3D
	for zombie: CharacterBody3D in b.infected.sleepers[i].values():
		var spot := Sites.into(i, p.zone.to_local(zombie.global_position))
		if best == null or Vector2(spot.x - bed[0], spot.z - bed[1]).length() < Vector2(Sites.into(i, p.zone.to_local(best.global_position)).x - bed[0], Sites.into(i, p.zone.to_local(best.global_position)).z - bed[1]).length():
			best = zombie
	return best


func _lay_again(i: int) -> void:
	start_over(i)
	b.rules.rows[i]["infected"] = 4
	stand(i, Vector3(0, 0, -8))


# The breach

func _check_breach() -> void:
	var i := 3
	start_over(i)
	b.rules.breach_time = Rules.BREACH
	ok("a breach takes 25 to 35 seconds", Rules.BREACH >= 25.0 and Rules.BREACH <= 35.0, Rules.BREACH)
	# Played through at a third of that.
	b.rules.breach_time = 10.0
	var panel := Vector3(Rules.PANEL.x - 0.4, -D, 33.4)
	stand(i, panel)
	for k in Rules.breaker_count(i):
		b.rules._flip(i, k)
	WorldStimuli.reset()
	await ticks(5)
	await look_for("Start the vault breach")
	ok("with power the panel offers the breach", "Start the vault breach" in b.hud.offered(), b.hud.offered())
	await press()
	ok("the key starts it", b.rules.rows[i]["phase"] == Rules.Phase.BREACHING, b.rules.status(i))
	ok("the klaxon sounds through WorldStimuli and lures", await until(func() -> bool: return sounded(WorldStimuli.Kind.KLAXON), 1.5) and WorldStimuli.PRIORITY[WorldStimuli.Kind.KLAXON] >= WorldStimuli.LURES)
	await ticks(20)
	ok("the clock of the breach is shown", b.hud.breach_text().begins_with("VAULT BREACH  0:") and "HOLD" in b.hud.breach_text(), b.hud.breach_text())
	var seen: Array[float] = []
	var yaw: float = b.views[i]._beacon_light.rotation.y
	for k in 40:
		await get_tree().process_frame
		seen.append(b.views[i].beacon_energy())
	ok("the amber beacon turns and beats", b.views[i]._beacon_light.rotation.y > yaw and seen.max() > 1.0 and b.views[i]._beacon_light.light_color.is_equal_approx(View.AMBER))
	await look_for("LOCKED")
	ok("the door holds until then", b.views[i].door_gap() == 0.0 and "LOCKED" in b.hud.offered(), b.hud.offered())
	ok("infected are called in up above", await until(func() -> bool: return p._zombies.size() >= 3, 4.0), p._zombies.size())
	var first := INF
	for zombie: CharacterBody3D in p._zombies.values():
		first = minf(first, Sites.into(i, p.zone.to_local(zombie.global_position)).y)
	ok("on the ground, not in the bunker", first > -1.0, first)
	p.player.health = 100000.0
	ok("the vault opens when the time is up", await until(func() -> bool: return b.rules.rows[i]["phase"] == Rules.Phase.OPEN, 11.0), b.rules.status(i))
	ok("the door slides aside", await until(func() -> bool: return b.views[i].door_gap() > 0.99, 4.0) and ray(i, Vector3(0, -D + 1.2, 34.0), Vector3(0, -D + 1.2, 37.0)).is_empty())
	var deep := await until(func() -> bool:
		p.player.health = 100000.0
		return p._zombies.values().any(func(zombie: CharacterBody3D) -> bool: return Sites.into(i, p.zone.to_local(zombie.global_position)).z > 24.0 and Sites.into(i, p.zone.to_local(zombie.global_position)).y < -5.0), 16.0)
	ok("they find the way down the stairs and through the hall", deep, p._zombies.values().map(func(zombie: CharacterBody3D) -> Vector3: return Sites.into(i, p.zone.to_local(zombie.global_position)).snappedf(0.1)))
	alone()
	# The armory.
	var rows: Array = b.armory.crates.filter(func(row: Dictionary) -> bool: return row["bunker"] == i)
	var tiers := rows.map(func(row: Dictionary) -> int: return row["tier"]).filter(func(tier: int) -> bool: return tier >= 0)
	ok("three weapon crates of rare or better, ammunition and medicine", rows.size() == 5 and tiers.size() == 3 and tiers.min() >= 2 and tiers.max() >= 3, tiers)
	var beams := rows.filter(func(row: Dictionary) -> bool: return row["beam"] != null and row["beam"].pillar_hdr() > WorldGrade.GLOW_FROM)
	ok("each under a beam that glows", beams.size() == 3, beams.size())
	ok("vault lamps are on", b.views[i].lamp_light(View.VAULT) > 1.0)
	stand(i, Vector3(0, -D, 33.6))
	Input.action_press("move_forward")
	await until(func() -> bool: return at(i).z > 41.0, 6.0)
	Input.action_release("move_forward")
	ok("walks in through the vault door", at(i).z > 41.0 and absf(at(i).y + D) < 0.08, at(i))
	await ticks(10)
	var best: Dictionary = rows.filter(func(row: Dictionary) -> bool: return row["tier"] == tiers.max() and row["crate"].position.distance_to(here()) < 2.2)[0]
	await turn_to(best["crate"])
	ok("the crate says what it holds", "Open the vault crate" in b.hud.offered() and "weapon" in b.hud.offered_detail(), [b.hud.offered(), b.hud.offered_detail()])
	await press()
	var guns: Array = p.loot.loose.filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.kind == Pickup.Kind.WEAPON and Sites.inside(one.position) == i)
	ok("it opens on a weapon of that tier", best["crate"].is_open and guns.size() == 1 and guns[0].rarity == best["tier"], guns.map(func(one: Pickup) -> String: return "%s %s" % [one.weapon, one.rarity_name()]))
	await ticks(70)
	stand(i, Sites.into(i, guns[0].position) * Vector3(1, 0, 1) + Vector3(0, -D, -0.9))
	await ticks(5)
	var gun: String = guns[0].weapon
	await turn_to(guns[0].global_position)
	await press()
	ok("which can be taken", p.player.weapon == gun, [p.player.weapon, gun])
	Ground.clear(p)
	stand(i, b.armory.STRONGBOX + Vector3(-1.3, 0, 0), Vector3.RIGHT)
	await ticks(5)
	await look_for("strongbox")
	ok("the strongbox offers the key", "strongbox" in b.hud.offered(), b.hud.offered())
	await press()
	ok("and throws out scrap, once", Ground.amount(p, "scrap") >= 60 and b.armory.boxes[0]["taken"], Ground.amount(p, "scrap"))
	stand(i, b.armory.LOCKER + Vector3(1.3, 0, 0), Vector3.LEFT)
	await ticks(5)
	await look_for("Open Stash Locker")
	ok("the stash locker down here has power", "Open Stash Locker" in p.stash.offered(), p.stash.offered())
	# Given up on.
	start_over(4)
	for k in Rules.breaker_count(4):
		b.rules._flip(4, k)
	b.rules._breach(4)
	b.rules.tick(Rules.DESERTED + 0.1, PackedInt32Array([0, 0, 0, 0, 0]), PackedInt32Array([0, 0, 0, 0, 0]))
	ok("a breach that nobody holds is lost, but not the power", b.rules.rows[4]["phase"] == Rules.Phase.POWERED)


# Starting over

func _check_reset() -> void:
	var i := 2
	start_over(i)
	b.rules.breach_time = 0.5
	b.rules.open_time = 1.0
	b.rules.cooldown_time = 2.0
	ok("open for a minute or more, then five to recover", Rules.OPEN_FOR >= 60.0 and Rules.COOLDOWN >= 120.0)
	stand(i, Vector3(0, -D, 33.0))
	for k in 3:
		b.rules._flip(i, k)
	b.rules._breach(i)
	await until(func() -> bool: return b.rules.rows[i]["phase"] == Rules.Phase.OPEN, 3.0)
	await until(func() -> bool: return b.views[i].door_gap() > 0.99, 4.0)
	var had := b.armory.count(i)
	stand(i, Vector3(0, -D, 40.0))
	await ticks(80)
	ok("it never shuts on someone inside", b.rules.rows[i]["phase"] == Rules.Phase.OPEN, b.rules.status(i))
	stand(i, Vector3(0, 0, -1.6))
	await until(func() -> bool: return b.rules.rows[i]["phase"] == Rules.Phase.COOLDOWN, 1.0)
	await ticks(3)
	await look_for("SEALED")
	ok("once they are out it seals", b.rules.rows[i]["phase"] == Rules.Phase.COOLDOWN and "RESETS IN" in b.rules.status(i) and "SEALED" in b.hud.offered(), [b.rules.status(i), b.hud.offered()])
	ok("and what was left is gone", had == 5 and b.armory.count(i) == 0, had)
	await until(func() -> bool: return b.views[i].door_gap() == 0.0 and b.views[i].hatch_gap() == 0.0, 1.9)
	var cycle: int = b.rules.rows[i]["cycle"]
	ok("then everything is as it was", await until(func() -> bool: return b.rules.rows[i]["phase"] == Rules.Phase.DARK, 3.0) and b.rules.rows[i]["mask"] == 0 and b.rules.rows[i]["cycle"] == cycle + 1 and b.rules.rows[i]["infected"] == Sites.SITES[i]["sleepers"], b.rules.pack()[i])
	await until(func() -> bool: return b.views[i].door_gap() == 0.0, 4.0)
	await ticks(30)
	ok("levers down, lamps out, doors shut", b.views[i].lever_angle(0) > 0.5 and b.views[i].lamp_light(0) < 0.05 and b.views[i].door_gap() == 0.0 and b.views[i].hatch_gap() == 0.0)
	alone()
	for k in 3:
		b.rules._flip(i, k)
	b.rules._breach(i)
	stand(i, Vector3(0, -D, 33.0))
	await until(func() -> bool: return b.rules.rows[i]["phase"] == Rules.Phase.OPEN, 3.0)
	ok("and it can be raided again", b.rules.rows[i]["phase"] == Rules.Phase.OPEN and b.armory.count(i) == 5, b.armory.count(i))


# Maps

func _check_maps() -> void:
	for i in 5:
		start_over(i)
	var said := {}
	b.rules._flip(1, 0)
	for phase in 5:
		b.rules.rows[phase]["phase"] = phase
		b.rules.rows[phase]["left"] = 65.0 if phase == Rules.Phase.COOLDOWN else 12.0
	b.rules.rows[1]["phase"] = Rules.Phase.DARK
	var map: WorldMap = p._full_map._world
	for row: Dictionary in map.vault_rows():
		said[row["name"]] = row["status"]
	ok("the world map lists each vault and how it stands", said.values() == ["UNPOWERED", "POWERING 1/2", "BREACHING 12s", "VAULT OPEN", "RESETS IN 1:05"], said)
	var top: Vector3 = Sites.frame_of(3).origin
	ok("where its stairs are", (map.vault_rows()[3]["at"] as Vector2).is_equal_approx(Vector2(top.x, top.z)))
	var globe: Array = p._full_map.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node.get("_vaults") != null)
	ok("the globe has pins for them", globe.size() == 1, globe.size())
	if globe.size() == 1:
		globe[0]._tend_pins()
		ok("one for each, in the colour of its state", globe[0]._vaults.size() == 5 and (globe[0]._vaults[3]["light"] as ShaderMaterial).get_shader_parameter("tint") == b.rules.tint(3))


# Among friends

func _check_sharing() -> void:
	for i in 5:
		start_over(i)
	var other := Rules.new()
	var heard := []
	other.changed.connect(func(i: int, what: String, part: int) -> void: heard.append([i, what, part]))
	b.rules._flip(0, 1)
	var sent: Variant = JSON.parse_string(JSON.stringify(b.rules.pack()))
	other.follow(sent)
	ok("another game follows, after the trip as text", other.flipped(0, 1) and other.pack() == b.rules.pack() and [0, "breaker", 1] in heard, heard)
	var kept := other.pack()
	for bad: Variant in [null, [], "x", [1, 2, 3, 4, 5], [[0, 0, 0, 0, 0, "a"], [], [], [], []]]:
		other.follow(bad)
	ok("and is not upset by nonsense", other.pack() == kept)
	ok("nobody reaches a breaker from outside", not b.rules.use(0, "breaker", 0, Vector3(0, 0, -20), Rules.REACH + Rules.SLACK) and not b.rules.flipped(0, 0))
	ok("but beside it they do", b.rules.use(0, "breaker", 0, Rules.BREAKERS[0][0] * Vector3(1, 0, 1) + Vector3(0, -D, 1.2), Rules.REACH + Rules.SLACK) and b.rules.flipped(0, 0))
	alone()
	# A dedicated server has the walls and the rules, and nothing to look at.
	var server := View.new()
	server.setup(1, Rules.new(), false)
	add_child(server)
	ok("on the server a bunker is solid but not drawn", server.find_children("*", "CollisionShape3D", true, false).size() > 30 and server.find_children("Merged_*", "MeshInstance3D", true, false).is_empty() and server.find_children("*", "OmniLight3D", true, false).is_empty())
	server.queue_free()


# The dedicated server

func _check_server() -> void:
	var server: Node3D = load("res://scenes/dedicated_server.tscn").instantiate()
	add_child(server)
	await ticks(5)
	var vaults: Vaults = server.bunkers
	for pack in server._packs:
		pack["rest"] = 99999.0
	var sent := []
	var send: Callable = vaults._send
	vaults._send = func(data: Dictionary) -> void:
		sent.append(data)
		send.call(data)
	var body := Node3D.new()
	server.add_child(body)
	var rec := {"id": 7, "name": "Qa", "body": body, "peer": null, "health": 100000.0, "shield": 0.0, "authed": false, "downed": false, "tick": 0}
	server._by_id[7] = rec
	var i := 1
	body.global_position = vaults.at(i, Vector3(0, 0, -5))
	ok("server: sleepers are laid down", await until(func() -> bool: return vaults.infected.sleepers[i].size() == 4, 5.0), vaults.infected.sleepers[i].size())
	vaults.handle({"do": "breaker", "i": i, "b": 0}, body)
	ok("server: nobody throws a breaker from the yard", not vaults.rules.flipped(i, 0))
	vaults.handle({"do": "breaker", "i": "x", "b": INF}, body)
	vaults.handle({"do": 5, "i": 99, "b": 0}, body)
	body.global_position = vaults.at(i, Vector3(0, 0, -1.5))
	vaults.handle({"do": "hatch", "i": i, "b": 0}, body)
	ok("server: the blast doors open, and block nobody", await until(func() -> bool: return vaults.views[i].hatch_gap() > 0.99, 3.0))
	for k in 2:
		var place: Array = Rules.BREAKERS[k]
		body.global_position = vaults.at(i, place[0] * Vector3(1, 0, 1) + place[1] * 1.2 + Vector3.UP * -D)
		vaults.handle({"do": "breaker", "i": i, "b": k}, body)
	ok("server: a survivor beside them does", vaults.rules.rows[i]["phase"] == Rules.Phase.POWERED, vaults.rules.status(i))
	vaults.rules.breach_time = 12.0
	body.global_position = vaults.at(i, Vector3(2.0, -D, 33.6))
	vaults.handle({"do": "panel", "i": i, "b": 0}, body)
	ok("server: the breach runs", vaults.rules.rows[i]["phase"] == Rules.Phase.BREACHING)
	var down := await until(func() -> bool: return server._zombies.values().any(func(zombie: CharacterBody3D) -> bool:
		var spot := Sites.into(i, server.zone.to_local(zombie.global_position))
		return not vaults.infected.sleepers[i].has(zombie.arena_id) and spot.z > 22.0 and spot.y < -5.0), 18.0)
	ok("server: the alarm brings them down the stairs", down, server._zombies.size())
	ok("server: the vault opens", await until(func() -> bool: return vaults.views[i].door_gap() > 0.99, 14.0), vaults.rules.status(i))
	ok("server: and everyone is told", sent.size() > 5 and sent.all(func(data: Dictionary) -> bool: return data["op"] == "bunker_state" and data["s"].size() == 5), sent.size())
	server._by_id.erase(7)
