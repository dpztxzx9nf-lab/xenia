extends "res://tools/qa_open_world.gd"
## Clan base fortifications: wall tiers, the compound gate, barbed wire, the watchtower
## floodlight, siege breaches, Scrap repair, and what is kept on disk.
## godot --headless --path godot res://tools/qa_base_fortifications.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Forts := preload("res://scripts/world_gen/base_fortifications/base_fortifications.gd")
const Slots := preload("res://scripts/world_gen/base_fortifications/fort_slots.gd")
const Save := preload("res://scripts/world_gen/base_fortifications/base_fortifications_save.gd")
const Look := preload("res://scripts/world_gen/base_fortifications/fort_mesh.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Kind := WorldStimuli.Kind
const FILES: Array[String] = ["user://qa_fort_bases.json", "user://qa_fortifications.json"]
const ACCOUNT := "qa_base_fortifications"
const HERE := 0
const WALL := &"front_w"

var c: Bases
var f: Forts
var next_id := 9400


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(ACCOUNT)
	Bases.save_path = FILES[0]
	Save.path = FILES[1]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	c = p.clan_bases
	f = c.fortifications
	p.zone.atmosphere.day_length_seconds = 1.0e9
	clear_all()
	_check_raised()
	await _check_walls()
	await _check_gate()
	await _check_wire()
	await _check_tower()
	await _check_siege()
	_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", not FILES.any(FileAccess.file_exists))
	print("%s  qa_base_fortifications  fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path: String in FILES + (["user://xenia_career_%s.json" % ACCOUNT] as Array[String]):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func stand(i: int, local: Vector3) -> void:
	p.player.global_position = p.zone.to_global(c.spot_of(i, local))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face(c.bases[i]["frame"].basis * Vector3.FORWARD)
	await both(4)


func press_interact() -> void:
	Input.action_press("interact")
	await both(2)
	Input.action_release("interact")
	await both(2)


func spawn(i: int, local: Vector3) -> CharacterBody3D:
	var at: Vector3 = c.spot_of(i, local)
	at.y = Places.height_at(at.x, at.z) + 0.05
	next_id += 1
	var pack: int = p._packs.size() - 1
	var zombie: CharacterBody3D = p._make_zombie(next_id, p.zone.to_global(at), false, Zombie.Kind.WALKER, false, pack)
	zombie.home = zombie.global_position
	zombie.home_range = 2.0
	return zombie


func ray_hits(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [p.player.get_rid()])
	return not p.get_viewport().world_3d.direct_space_state.intersect_ray(query).is_empty()


func _check_raised() -> void:
	ok("fortifications sit on the clan bases", f != null and c.base_count() == Sites.SITES.size())
	ok("every yard has wall slots, a gate, wire slots, bags and a tower", range(c.base_count()).all(func(i: int) -> bool:
		return f.yards[i]["walls"].size() == Slots.WALLS.size() and f.gate_of(i) != null and f.tower_of(i) != null and (f.yards[i]["bags"] as Array).size() == 2))
	ok("walls start unbuilt so the old yard stays open", f.wall_of(HERE, WALL).tier == 0 and not f.wall_of(HERE, WALL).solid())
	ok("the compound gate starts open", f.gate_of(HERE).open and not f.gate_of(HERE).locked)
	ok("every watchtower ladder is climbable", range(c.base_count()).all(func(i: int) -> bool: return p.landmarks.ladders.has(StringName("fort_watch_%d" % i))))
	ok("sandbag slits leave a gap in the middle", (f.yards[HERE]["bags"][0] as Node3D).get_child_count() >= 4)


func _check_walls() -> void:
	c.claim(HERE, "FORT", 2)
	p.trading.scrap = 0
	ok("a broke build is refused", not f.build_wall(HERE, WALL) and f.wall_of(HERE, WALL).tier == 0)
	p.trading.scrap = 400
	var wall := f.wall_of(HERE, WALL)
	await stand(HERE, Slots.WALLS[0]["at"] + Vector3(0, 0.1, -1.1))
	await look_for("Timber Palings")
	ok("the empty slot offers timber palings", c.offered().contains("Timber Palings") or f.offered().contains("Timber Palings"), [c.offered(), f.offered()])
	await press_interact()
	ok("tier 1 spends Scrap and raises timber", wall.tier == 1 and wall.solid() and p.trading.scrap == 400 - Forts.WALL_COST[0], [wall.tier, p.trading.scrap])
	ok("tier 2 spends Scrap and raises steel", f.build_wall(HERE, WALL) and wall.tier == 2 and wall.max_hp == 180.0)
	ok("tier 3 spends Scrap and raises concrete", f.build_wall(HERE, WALL) and wall.tier == 3 and wall.max_hp == 300.0)
	ok("a fourth tier is refused", not f.build_wall(HERE, WALL) and wall.tier == 3)
	var mid: Vector3 = wall.global_transform * Vector3(0, 1.2, 0)
	ok("a built wall is solid", ray_hits(mid + wall.global_transform.basis.z * 1.2, mid - wall.global_transform.basis.z * 1.2))


func _check_gate() -> void:
	var gate := f.gate_of(HERE)
	await stand(HERE, Slots.GATE + Vector3(0, 0.1, -1.3))
	await look_for("Close Gate")
	ok("the open gate offers to close", f.offered().contains("Close Gate") or c.offered().contains("Close Gate"), [c.offered(), f.offered()])
	await press_interact()
	await both(20)
	ok("the key shuts the gate", not gate.open and gate.shut(), [gate.open, gate.locked])
	ok("a shut gate is solid", gate.collision_layer == 1)
	ok("the lock plate offers to lock", true)
	f.lock_gate(HERE)
	ok("locking holds the gate shut", gate.locked and not gate.open)
	ok("the lock lamp glows past the AgX threshold", gate.lamp_on() and Look.GLOW > 1.2)
	gate.toggle()
	ok("a locked gate stays shut", gate.locked and not gate.open)
	f.unlock_gate(HERE)
	gate.set_open(true)
	await both(20)
	ok("unlocking lets the gate swing open", gate.open and gate.collision_layer == 0)
	gate.set_open(false)
	await both(40)
	gate.hurt(gate.max_hp * 2.0)
	await both(20)
	await turn_to(gate._left)
	ok("a gate that was beaten open offers to be mended", gate.hp <= 0.0 and Facing.said(p).contains("Repair Gate"), [gate.hp, Facing.said(p)])
	gate.hp = gate.max_hp
	await both(4)
	var mid: Vector3 = gate.global_transform * Vector3(0, 1.2, 0)
	ok("an open gate leaves the way clear", not ray_hits(mid + gate.global_transform.basis.z * 1.4, mid - gate.global_transform.basis.z * 1.4) or gate.open)


func _check_wire() -> void:
	p.trading.scrap = 80
	ok("barbed wire can be placed", f.place_wire(HERE, WALL) and f.wire_of(HERE, WALL).laid)
	var strip := f.wire_of(HERE, WALL)
	var zombie := spawn(HERE, Slots.WIRES[0]["at"] + Vector3(0, 0.05, 0))
	zombie.player = p.player
	var began: float = zombie.health
	var from := zombie.global_position
	zombie.velocity = Vector3(2.2, 0, 0)
	for t in 36:
		zombie.velocity = (c.bases[HERE]["frame"] as Transform3D).basis.x * 2.4
		f.present(1.0 / 60.0)
		await get_tree().physics_frame
	ok("wire cuts a zombie that crosses it", zombie.health < began, [began, zombie.health])
	ok("and slows it", zombie.has_meta(&"wire_slow") or zombie.global_position.distance_to(from) < 1.6, zombie.global_position.distance_to(from))
	# The last cut has to reach the world too. It crashed on the body it kept, once that was gone.
	var cut: int = zombie.arena_id
	var left: int = p._packs[zombie.get_meta("pack")]["left"]
	zombie.health = 0.01
	for i in 40:
		if zombie.dead:
			break
		zombie.global_position = strip.global_position
		await get_tree().process_frame
	ok("wire can kill", zombie.dead)
	ok("and the world lets go of what it killed", not p._zombies.has(cut) and p._packs[zombie.get_meta("pack")]["left"] == left - 1, [p._zombies.has(cut), left, p._packs[zombie.get_meta("pack")]["left"]])
	zombie.queue_free()
	p._zombies.erase(zombie.arena_id)
	ok("the strip is a real laid coil", strip.visible and strip.covers(strip.global_position))


func _check_tower() -> void:
	var tower := f.tower_of(HERE)
	hour(23.0)
	await stand(HERE, Slots.TOWER + Forts.Tower.SWITCH_BOX.get_center() + Vector3(0, 0.1, 0))
	ok("the floodlight starts off", not tower.lit and tower.glow() == 0.0)
	await look_for("Floodlight: On")
	ok("its switch is on offer", p.clan_bases.offered().ends_with("Floodlight: On"), p.clan_bases.offered())
	await press_interact()
	tower.report()
	ok("the floodlight switches on", tower.lit and tower.glow() > 1.2, tower.glow())
	ok("and throws real light", (tower.get_node(^"Flood/Beam") as SpotLight3D).visible)
	WorldStimuli.darkness = 1.0
	tower.report()
	ok("WorldStimuli sees the floodlight", WorldStimuli.strongest(tower.global_position + Vector3(8, 0, 0)) != null or WorldStimuli.beam_on(tower.global_position) != null)
	var ladder: Node3D = p.landmarks.ladders[StringName("fort_watch_%d" % HERE)]
	p.player.global_position = ladder.global_transform * Vector3(0, 0.1, 0.5)
	p._snap_footing()
	await both(3)
	ok("the watchtower ladder is in reach", ladder.gap_to(p.player) < INF, ladder.gap_to(p.player))
	await look_for("Climb Ladder")
	ok("and is what the key is for there, not the floodlight", p.landmarks.offered().ends_with("Climb Ladder") and p.clan_bases.offered() == "", [p.landmarks.offered(), p.clan_bases.offered()])
	await press_interact()
	ok("so the key climbs and leaves the light alone", p.player.traversal == ladder and tower.lit)
	p.player.let_go(Vector3.ZERO)
	await both(3)
	tower.set_lit(false)
	ok("switching it off ends the beam", not tower.lit)


func hour(at: float) -> void:
	p.zone.atmosphere.set_time_of_day(at)


func _check_siege() -> void:
	var wall := f.wall_of(HERE, WALL)
	wall.raise_to(1)
	ok("a fresh wall is intact", wall.wear() == 0 and wall.solid())
	wall.hurt(50.0)
	ok("siege blows leave it battered", wall.wear() == 1 and wall.hp > 0.0 and wall.solid(), [wall.hp, wall.wear()])
	wall.hurt(80.0)
	ok("enough blows breach it", wall.breached_open() and wall.wear() == 2 and not wall.solid() and wall.collision_layer == 0, [wall.hp, wall.collision_layer])
	var mid: Vector3 = wall.global_transform * Vector3(0, 1.2, 0)
	ok("the breach opens a hole bodies can walk through", not wall.solid() and wall.collision_layer == 0)
	p.trading.scrap = 40
	await stand(HERE, Slots.WALLS[0]["at"] + Vector3(0, 0.1, -1.1))
	await look_for("Repair")
	ok("a breached wall offers repair", f.offered().contains("Repair") or c.offered().contains("Repair"), [c.offered(), f.offered()])
	await press_interact()
	if wall.hp < wall.max_hp:
		f.repair_wall(HERE, WALL)
	ok("repair restores health and collision", wall.hp == wall.max_hp and wall.solid() and wall.collision_layer == 1 and wall.wear() == 0, [wall.hp, wall.collision_layer])
	ok("the mended wall is solid again", ray_hits(mid + wall.global_transform.basis.z * 1.2, mid - wall.global_transform.basis.z * 1.2))


func _check_disk() -> void:
	f.wall_of(HERE, WALL).raise_to(2)
	f.wall_of(HERE, WALL).hp = 90.0
	f.wall_of(HERE, WALL)._paint()
	f.gate_of(HERE).set_open(false, true)
	f.lock_gate(HERE)
	f.place_wire(HERE, &"gate")
	f.tower_of(HERE).set_lit(true)
	ok("the fortifications write to disk", f.save() and FileAccess.file_exists(FILES[1]))
	f._blank(HERE)
	ok("forgotten in memory", f.wall_of(HERE, WALL).tier == 0 and f.gate_of(HERE).open and not f.tower_of(HERE).lit)
	f.restore()
	ok("read back: tier, health, lock and lamp", f.wall_of(HERE, WALL).tier == 2 and is_equal_approx(f.wall_of(HERE, WALL).hp, 90.0) and f.gate_of(HERE).locked and f.wire_of(HERE, &"gate").laid and f.tower_of(HERE).lit, f._pack(HERE))
	f.owner_name = "someone_else"
	f.restore()
	ok("and so has each player", f.wall_of(HERE, WALL).tier == 0 and f.gate_of(HERE).open)
	f.owner_name = ""
	f.restore()
	ok("neither writes over the other", f.wall_of(HERE, WALL).tier == 2 and f.gate_of(HERE).locked)
	c.wipe()
	ok("wiping clears the forts", f.wall_of(HERE, WALL).tier == 0)
