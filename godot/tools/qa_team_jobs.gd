extends "res://tools/qa_open_world.gd"
## What a holdout asks for in two places at once, and the steel store at its end: there is room for
## both everywhere, one person alone can do all of it, and two are quicker.
## With `--play` it leaves out the rooms, with `--rooms` the playing.
## godot --headless --path godot res://tools/qa_team_jobs.tscn -- --no-signin

const Ground := preload("res://tools/loot_on_ground.gd")
const Holdouts := preload("res://scripts/poi_holdouts/poi_holdouts_manager.gd")
const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Loot := preload("res://scripts/poi_holdouts/holdout_loot.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const TeamJob := preload("res://scripts/poi_holdouts/team_job.gd")
const PryDoors := preload("res://scripts/poi_holdouts/pry_doors.gd")
const Mesh3 := preload("res://scripts/poi_holdouts/team_mesh.gd")

var hold: Holdouts


func _ready() -> void:
	Engine.max_fps = 0
	seed(23)
	Career.use_qa_account("qa_team_jobs")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	hold = p.get_node("PoiHoldouts")
	hold.fast = true
	_check_job()
	_check_doors()
	_check_loot()
	if not "--rooms" in OS.get_cmdline_user_args():
		await _check_cell()
		await _check_breakers()
		await _check_old_keeper()
		await _check_store()
	if not "--play" in OS.get_cmdline_user_args():
		for i in hold.site_count():
			await _check_room(i)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_job() -> void:
	var rack := Sites.rack_of(0)
	var stand := Sites.stand_of(0)
	ok("the first and the last wave ask for nothing", not TeamJob.for_wave(0, 1).open() and not TeamJob.for_wave(0, 4).open())
	var job: TeamJob = TeamJob.for_wave(0, 2)
	ok("the cell is not taken from far off", job.open() and not job.act("take", 1, stand, false))
	ok("it is taken at the rack", job.act("take", 1, rack, false) and job.cell == TeamJob.Cell.CARRIED)
	ok("by one person", not job.act("take", 2, rack, false) and not job.act("fit", 2, stand, false))
	job.tick(0.1, {1: [rack + Vector3(4, 0, 0), true]})
	var same: TeamJob = TeamJob.read(JSON.parse_string(JSON.stringify(job.pack())))
	ok("others are told all of it", same != null and same.pack() == job.pack(), [job.pack(), same.pack() if same else null])
	ok("nonsense is not believed", TeamJob.read([0, 1]) == null and TeamJob.read("x") == null and TeamJob.read([99, 1, 0, 0, [0, 0, 0], 0, 0, 0, 0, 0]) == null)
	job.tick(0.1, {1: [rack + Vector3(5, 0, 0), false]})
	ok("whoever goes down drops it there", job.cell == TeamJob.Cell.LYING and job.cell_at.distance_to(rack + Vector3(5, 0, 0)) < 0.01, job.cell_at)
	ok("and the next one picks it up", job.act("take", 2, rack + Vector3(5, 0, 1), false))
	job.tick(0.1, {})
	ok("it does not leave with somebody", job.cell == TeamJob.Cell.LYING)
	job.act("take", 2, job.cell_at, false)
	job.tick(0.1, {2: [stand + Vector3(TeamJob.LEAVE_RANGE - 1.0, 0, 0), true]})
	job.tick(0.1, {2: [stand + Vector3(TeamJob.LEAVE_RANGE + 1.0, 0, 0), true]})
	ok("whoever leaves the holdout leaves it behind, within reach of the others", job.cell == TeamJob.Cell.LYING and job.carrier == 0 and job.cell_at.distance_to(stand) < TeamJob.LEAVE_RANGE, job.cell_at)
	job.act("take", 2, job.cell_at, false)
	ok("fitted, the generator runs", job.act("fit", 2, stand, false) and not job.open())
	var pair: TeamJob = TeamJob.for_wave(0, 3)
	pair.act("far", 1, rack, false)
	pair.tick(TeamJob.STAYS_UP + 0.1, {})
	pair.act("near", 2, stand, false)
	ok("with two, a breaker trips again before one could run over", pair.open() and pair.far_left == 0.0)
	pair.act("far", 1, rack, false)
	ok("thrown together they hold", not pair.open())
	var solo: TeamJob = TeamJob.for_wave(0, 3)
	solo.act("far", 1, rack, true)
	solo.tick(TeamJob.ALONE - 1.0, {})
	solo.act("near", 1, stand, true)
	ok("alone there is time to run", not solo.open())
	var stuck: TeamJob = TeamJob.for_wave(0, 2)
	var came := 0
	for n in int(TeamJob.GIVES_UP) + 1:
		stuck.tick(1.0, {})
		came += int(stuck.one_more(1.0))
	ok("nobody is stuck on it for ever", not stuck.open() and came == TeamJob.LATE_MOST, came)
	for i in Sites.count():
		var way := Vector2(Sites.rack_of(i).x - Sites.stand_of(i).x, Sites.rack_of(i).z - Sites.stand_of(i).z).length()
		ok("%s: the rack is some way off, and near enough to run" % Sites.title_of(i), way > 14.0 and way < 28.0, way)


func _check_doors() -> void:
	var here := Sites.store_of(0)
	var took := {}
	for many: int in [1, 2]:
		var doors := PryDoors.new()
		doors.release(0, many)
		var people := {}
		for who in many:
			people[who + 1] = [here + Vector3(1, 0, 1), true]
			doors.pry(0, who + 1, true, here + Vector3(1, 0, 1))
		var secs := 0.0
		while doors.tick(0.1, people)[1].is_empty() and secs < 60.0:
			secs += 0.1
		took[many] = secs
	ok("two have a store open in a few seconds, one gets there too", absf(took[2] - PryDoors.TOGETHER) < 0.3 and absf(took[1] - PryDoors.ALONE) < 0.3, took)
	var left := PryDoors.new()
	ok("no store opens that nobody earned", not left.pry(0, 1, true, here))
	left.release(0, 1)
	left.pry(0, 1, true, here)
	left.tick(5.0, {1: [here, true]})
	var half: float = left.rows[0]["work"]
	left.tick(1.0, {1: [here + Vector3(20, 0, 0), true]})
	ok("whoever walks off lets go, and it sinks back", left.rows[0]["at"].is_empty() and left.rows[0]["work"] < half, left.rows[0])
	var copy := PryDoors.new()
	copy.read(JSON.parse_string(JSON.stringify(left.pack())))
	ok("others are told how far it is", copy.pack() == left.pack(), [copy.pack(), left.pack()])


func _check_loot() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var one := Loot.store_rows(dice, 1, false)
	var two := Loot.store_rows(dice, 2, false)
	var cash := func(rows: Array) -> int: return rows.filter(func(row: Array) -> bool: return row[0] == "cash").reduce(func(sum: int, row: Array) -> int: return sum + int(row[1]), 0)
	ok("there is something for one", one.size() >= 2 and cash.call(one) > 0, one)
	ok("and more than twice as much for two", two.size() > one.size() and cash.call(two) >= cash.call(one) * 2, two)


func _begin(wave: int) -> void:
	hold.reset()
	hold.rest.rows.clear()
	var at := hold.generator_at(0)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.4, 0.12, 1.3))
	await ticks(20)
	hold.start(0, at)
	while hold.wave < wave:
		if hold.phase == Holdouts.Phase.LIVE:
			hold.clear_wave()
		await ticks(4)
	# The wave itself is not what this is about.
	for body: Node3D in hold.pack + hold.infected:
		body.take_hit(999.0, 1)
	await ticks(4)


func _stand_at(at: Vector3, yaw: float, look_y: float) -> void:
	put(at + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.12, 1.5))
	await ticks(12)
	await turn_to(p.zone.to_global(at + Vector3.UP * look_y))
	await ticks(4)


func _check_cell() -> void:
	await _begin(2)
	var job: TeamJob = hold.job()
	ok("the second wave wants a power cell", job != null and job.kind == TeamJob.Kind.CELL and hold.phase == Holdouts.Phase.LIVE, hold.phase)
	await ticks(30)
	ok("and goes on until it has one", hold.phase == Holdouts.Phase.LIVE and hold.wave == 2)
	var cell: Node3D = hold.view.racks[0].get_node(^"Cell")
	await _stand_at(Sites.rack_of(0), Sites.rack_yaw_of(0), p.zone.to_local(cell.global_position).y - Sites.rack_of(0).y)
	ok("the rack offers it", hold.offered().ends_with("TAKE THE POWER CELL"), [hold.offered(), here() - Sites.rack_of(0)])
	await press()
	ok("[E] takes it in both hands", hold.carrying() and p.player.hands_full and job.cell == TeamJob.Cell.CARRIED, job.pack())
	ok("it is out of the rack", not cell.visible)
	p.player.health = 100.0
	put(here() + Basis(Vector3.UP, Sites.rack_yaw_of(0)) * Vector3(0, 0, 3))
	await ticks(10)
	Input.action_press("attack")
	await ticks(3)
	Input.action_release("attack")
	await ticks(4)
	ok("shooting puts it down", not hold.carrying() and not p.player.hands_full and job.cell == TeamJob.Cell.LYING, job.pack())
	var lies: Node3D = hold.view.cells[0]
	ok("it lies on the ground", absf(p.zone.to_local(lies.global_position).y - here().y) < 0.3, [p.zone.to_local(lies.global_position), here()])
	put(p.zone.to_local(lies.global_position) + Vector3(0.0, 0.1, 1.5))
	await ticks(10)
	await turn_to(lies.global_position + Vector3.UP * 0.15)
	await press()
	ok("and is picked up again", hold.carrying(), [hold.offered(), job.pack()])
	await _stand_at(Sites.stand_of(0), Sites.yaw_of(0), 0.6)
	ok("the generator takes it", hold.offered().ends_with("FIT THE POWER CELL"), hold.offered())
	await press()
	await ticks(10)
	ok("with it the wave is over", not hold.carrying() and not p.player.hands_full and (hold.phase == Holdouts.Phase.BREAK or hold.wave == 3), [hold.phase, hold.wave])
	ok("and no cell is left in the air", hold.view.cells.is_empty())


func _check_breakers() -> void:
	await _begin(3)
	var job: TeamJob = hold.job()
	ok("the third wave trips the breakers", job != null and job.kind == TeamJob.Kind.BREAKERS)
	put(Sites.rack_of(0) + Basis(Vector3.UP, Sites.rack_yaw_of(0)) * Vector3(0.35, 0.12, 1.5))
	await ticks(12)
	await turn_to(hold.view.racks[0].to_global(Vector3(0.36, 1.1, 0.3)))
	ok("the far one can be thrown", hold.offered().ends_with("THROW THE FAR BREAKER"), hold.offered())
	await press()
	ok("it stays up long enough to run", job.far_left > TeamJob.ALONE - 2.0, job.far_left)
	await _stand_at(Sites.stand_of(0), Sites.yaw_of(0), 0.6)
	ok("the near one too", hold.offered().ends_with("THROW THE GENERATOR BREAKER"), hold.offered())
	await press()
	await ticks(10)
	ok("then the wave is over", hold.phase == Holdouts.Phase.BREAK or hold.wave == 4, [hold.phase, hold.wave])


## In a shared world whose keeper has an older game, a player holds out for themselves.
func _check_old_keeper() -> void:
	await _begin(2)
	var job: TeamJob = hold.job()
	job.age = TeamJob.GIVES_UP - 0.2
	Net.connected = true
	await ticks(40)
	Net.connected = false
	ok("a holdout of one's own is not stuck for ever in a shared world either", job.done and hold.job() != job, job.pack())


func _check_store() -> void:
	while hold.running():
		if hold.phase == Holdouts.Phase.LIVE:
			hold.clear_wave()
		await ticks(4)
	ok("held to the end, the store's lock lets go", hold.rules.doors.rows.has(0), hold.rules.doors.rows)
	Ground.clear(p)
	await _stand_at(Sites.store_of(0), Sites.store_yaw_of(0), 1.1)
	ok("the store offers to be pried open", hold.offered().ends_with("HOLD TO PRY THE STORE OPEN"), hold.offered())
	Input.action_press("interact")
	await ticks(60 * 3)
	var work: float = hold.rules.doors.rows[0]["work"]
	ok("holding [E] works on it", work > 0.1 and work < 0.4, work)
	await ticks(60 * 12)
	Input.action_release("interact")
	ok("and has it open", hold.rules.doors.rows[0]["open"], hold.rules.doors.rows[0])
	await ticks(60)
	ok("what was in it lies in front", Ground.amount(p, "cash") > 0 and Ground.amount(p, "scrap") > 0, [Ground.amount(p, "cash"), Ground.amount(p, "scrap")])
	hold.reset()


## Both stand on the ground at every place, with nothing in them, room before them, and a way there.
func _check_room(i: int) -> void:
	var title := Sites.title_of(i)
	put(Sites.stand_of(i) + Vector3(0.4, 0.2, 1.4))
	await ticks(50)
	p.player.collision_layer = 0
	for each: Array in [["rack", hold.view.racks[i], Mesh3.RACK], ["store", hold.view.stores[i], Mesh3.STORE]]:
		var body: StaticBody3D = each[1]
		var size: Vector3 = each[2]
		var skip: Array[RID] = [p.player.get_rid(), body.get_rid()]
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, size.y - 0.3, size.z + 1.0)
		var look := PhysicsShapeQueryParameters3D.new()
		look.shape = box
		look.collision_mask = 1
		look.exclude = skip
		look.transform = body.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.35 + box.size.y * 0.5, 0.5))
		var hits: Array = p.get_world_3d().direct_space_state.intersect_shape(look, 4)
		ok("%s: nothing stands in the %s or before it" % [title, each[0]], hits.is_empty(), hits.map(func(hit: Dictionary) -> String: return str(hit["collider"].get_path())))
		var gaps: Array = []
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				var from := body.to_global(Vector3(x * size.x, 0.8, z * size.z))
				var down := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.0, 1, skip)
				var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(down)
				gaps.append(snappedf(body.global_position.y - hit["position"].y, 0.01) if hit else INF)
		ok("%s: the %s stands on the ground" % [title, each[0]], gaps.all(func(gap: float) -> bool: return absf(gap) < 0.1), gaps)
		var front: Vector3 = p.zone.to_local(body.to_global(Vector3(0, 0.05, size.z * 0.5 + 0.9)))
		ok("%s: one can walk from the %s to the generator" % [title, each[0]], Ways._lane(front, Sites.stand_of(i), 1.9, p.zone), _blocker(front, Sites.stand_of(i)))


## What is in the way, and how far along.
func _blocker(from: Vector3, to: Vector3) -> Array:
	for n in 60:
		var spot := from.lerp(to, n / 60.0)
		if spot.distance_to(to) < 1.9:
			break
		var hits: Array = p.get_world_3d().direct_space_state.intersect_shape(Ways._body_at(spot, p.zone), 1)
		if hits:
			return [hits[0]["collider"].get_path(), spot - to]
	return []


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	await ticks(2)
