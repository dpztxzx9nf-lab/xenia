extends "res://tools/qa_open_world.gd"
## What gives when something hits it hard, and the messages under the compass: vehicles throw
## zombies the way they were going, glass and fences fly from the blow, explosions reach the dead
## and the debris, and no two messages at the top of the screen ever lie over each other.
## godot --headless --path godot res://tools/qa_jolt_impacts.tscn -- --no-signin
## Add --part=launch, vehicle, debris, blast or hud to run one part of it.

const Zombie := preload("res://scripts/zombie.gd")
const Ragdoll := preload("res://scripts/zombie_ragdoll.gd")
const BlastWave := preload("res://scripts/blast_wave.gd")
const Debris := preload("res://scripts/world_gen/no_fake_props/debris.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

var _ids := 7000


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(30)
	if _part("launch"):
		await _check_launch()
	if _part("vehicle"):
		await _check_vehicle()
	if _part("debris"):
		await _check_debris()
	if _part("blast"):
		await _check_blast()
	if _part("hud"):
		await _check_hud()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func walker(at: Vector3) -> CharacterBody3D:
	_ids += 1
	p._packs[0].left = 1
	return p._make_zombie(_ids, p.zone.to_global(at), false, 0, false, 0)


## The mean speed of a thrown body.
func pace_of(zombie: CharacterBody3D) -> Vector3:
	var sum := Vector3.ZERO
	var mass := 0.0
	for pb: Ragdoll.Part in zombie.humanoid._ragdoll._bones.values():
		sum += pb.linear_velocity * pb.mass
		mass += pb.mass
	return sum / maxf(mass, 0.001)


# Vehicles and zombies

func _check_launch() -> void:
	var before := 0.0
	for pace: float in [8.0, 14.0, 22.0, 60.0, 400.0]:
		var going := Vector3(0.6, 0, -0.8) * pace
		var thrown: Vector3 = Ragdoll.launch_of(going)
		ok("at %d m/s a body goes the vehicle's way, and up" % int(pace), thrown.slide(Vector3.UP).normalized().dot(going.normalized()) > 0.999 and thrown.y > 1.5, thrown)
		ok("no slower than from a slower vehicle, and capped", thrown.length() >= before - 0.001 and thrown.length() <= Ragdoll.MOST_SPEED + 0.001 and thrown.y <= Ragdoll.MOST_RISE, thrown.length())
		before = thrown.length()
	ok("a vehicle that stands still throws nobody", Ragdoll.launch_of(Vector3.ZERO) == Vector3.ZERO and Ragdoll.launch_of(Vector3(NAN, 0, 0)) == Vector3.ZERO)
	put(town(0, 0))
	await ticks(10)
	for way: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3(-1, 0, 1).normalized()]:
		var zombie := walker(town(0, -8))
		await ticks(3)
		var from := zombie.global_position
		# Hit from behind the way it goes, but well off to the side: the vehicle's way is what counts.
		zombie.hit_from = from - way * 1.5 + way.cross(Vector3.UP) * 1.2
		zombie.rammed(way * 16.0)
		zombie.take_hit(40.0, Zombie.Zone.BLAST)
		ok("the blow kills it and it goes limp", zombie.dead and zombie.humanoid.has_ragdoll())
		await ticks(2)
		var speed := pace_of(zombie)
		ok("it leaves along the vehicle's way", speed.slide(Vector3.UP).normalized().dot(way) > 0.95 and speed.length() > 8.0 and speed.y > 1.0, speed)
		var most := 0.0
		var high := 0.0
		for i in 80:
			await get_tree().physics_frame
			if zombie.humanoid._ragdoll.is_simulating():
				most = maxf(most, zombie.humanoid._ragdoll.fastest())
				high = maxf(high, zombie.lies_at().y - from.y)
		var gone: Vector3 = (zombie.lies_at() - from).slide(Vector3.UP)
		ok("it lands down the road, not in orbit", gone.dot(way) > 4.0 and gone.length() < 30.0 and high < 5.0, "%s, %.1f m up" % [gone, high])
		ok("no bone ever goes faster than the cap", most < Ragdoll.MOST_SPEED + 3.0, most)
		p._zombies.erase(zombie.arena_id)
		zombie.queue_free()
	# One a grenade kills long after a bump is the grenade's.
	var late := walker(town(0, -8))
	await ticks(2)
	late.rammed(Vector3.RIGHT * 20.0)
	late._ram_ms -= 5000
	ok("an old bump is forgotten", late._launched(Zombie.Zone.BLAST)[1] == "blast")
	p._zombies.erase(late.arena_id)
	late.queue_free()


func _check_vehicle() -> void:
	var buggy: Node3D = p.buggies.values()[0]
	put(town(0, 24))
	await ticks(10)
	buggy.global_transform = Transform3D(Basis.IDENTITY, p.zone.to_global(town(0, 20, 0.05)))
	buggy.settle()
	await ticks(5)
	p.player.global_position = buggy.global_position + Vector3.LEFT * 1.6
	ok("the player takes the wheel", buggy.enter_seat(p.player, 0))
	buggy.engine = 3
	var soft := walker(town(0, 14))
	await ticks(2)
	soft._chasing = false
	buggy.velocity = Vector3.FORWARD * 3.4
	buggy.bumped.emit(soft, 3.4)
	ok("a slow bump kills nobody", not soft.dead and not soft.humanoid.has_ragdoll(), soft.health)
	p._zombies.erase(soft.arena_id)
	soft.queue_free()
	var zombie := walker(town(0, 4))
	await ticks(2)
	buggy.autopilot = [1.0, 0.0, 0.0, false]
	buggy.velocity = Vector3.FORWARD * 16.0
	var before := 0.0
	for i in 120:
		before = buggy.velocity.length()
		await get_tree().physics_frame
		if zombie.dead:
			break
	ok("driving into one at speed kills it", zombie.dead, before)
	ok("the driver feels it", buggy.view._jolt > 0.0 and buggy.view._catch > 0.0 and buggy.view._jolt < 0.1, [buggy.view._jolt, buggy.view._catch])
	await ticks(1)
	if zombie.humanoid.has_ragdoll():
		var speed := pace_of(zombie)
		ok("it is thrown the way the vehicle goes", speed.normalized().dot(Vector3.FORWARD) > 0.8 and speed.y > 0.5 and speed.length() < Ragdoll.MOST_SPEED + 1.0, speed)
	else:
		ok("it goes limp", false)
	ok("the vehicle hardly slows", buggy.velocity.length() > before * 0.7, buggy.velocity.length())
	buggy.autopilot = []
	buggy.velocity = Vector3.ZERO
	buggy.exit_vehicle(p.player)
	buggy.settle()


# Debris

func _fence(at: Vector3) -> Fence:
	var fence: Fence = p.no_fake.put_fence(&"main_street", &"picket", Color.WHITE, at + Vector3.LEFT * 1.2, at + Vector3.RIGHT * 1.2, true)
	fence.ground(at + Vector3.LEFT * 1.2, at + Vector3.RIGHT * 1.2)
	return fence


func _pane(at: Vector3) -> Pane:
	var row := {"kind": &"pane", "group": &"qa", "size": Vector2(1.6, 1.4), "tint": P.PANE_LIGHT, "xf": Transform3D.IDENTITY}
	return p.no_fake.fit(&"main_street", row, Transform3D(Basis.IDENTITY, at), 900)


func _drop(thing: Node3D) -> void:
	if thing is Fence:
		p.no_fake.fences.erase(thing)
	else:
		p.no_fake.panes.erase(thing)
	thing.queue_free()


func _new_pieces(old: Array) -> Array[RigidBody3D]:
	var found: Array[RigidBody3D] = []
	for piece in p.no_fake.debris._pieces:
		if is_instance_valid(piece) and not piece in old:
			found.append(piece)
	return found


func _mean(pieces: Array[RigidBody3D]) -> Vector3:
	var sum := Vector3.ZERO
	for piece in pieces:
		sum += piece.linear_velocity
	return sum / maxf(pieces.size(), 1)


func _check_debris() -> void:
	put(town(0, 0))
	await ticks(5)
	var spot := town(0, -9, 0.0)
	for how: Array in [[&"shot", 2.0], [&"melee", 2.0], [&"blast", 8.0], [&"ram", 10.0]]:
		for glass: bool in [true, false]:
			for side: float in [1.0, -1.0]:
				var old: Array = p.no_fake.debris._pieces.duplicate()
				var thing: Node3D = _pane(spot) if glass else _fence(spot)
				var way := Vector3(0.25, 0, side).normalized() * (14.0 if how[0] == &"ram" else (3.0 if how[0] == &"blast" else 1.0))
				thing.strike(thing.aim_center(), way, how[1], how[0])
				var pieces := _new_pieces(old)
				var mean := _mean(pieces)
				var spins := pieces.all(func(piece: RigidBody3D) -> bool: return piece.angular_velocity.length() > 0.2)
				ok("%s by a %s flies with the blow and tumbles" % ["glass" if glass else "a fence", how[0]], thing.broken and pieces.size() >= 5 and mean.slide(Vector3.UP).normalized().dot(way.normalized()) > 0.6 and spins, mean)
				if glass:
					ok("shards cast no shadow and can sleep", pieces.all(func(piece: RigidBody3D) -> bool: return piece.can_sleep and (piece.get_child(1) as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
				_drop(thing)
	for i in 30:
		var fence := _fence(spot)
		fence.strike(fence.aim_center(), Vector3.FORWARD * 90.0, 10.0, &"ram")
		_drop(fence)
	var debris: Debris = p.no_fake.debris
	ok("there is never more debris than the most", debris.count() <= Debris.MOST and debris.count() > 20, debris.count())
	ok("and none of it is faster than its cap", debris._pieces.all(func(piece: RigidBody3D) -> bool: return piece.linear_velocity.length() <= Debris.FASTEST + 0.01))
	await ticks(1)
	ok("what is over the most is really gone", debris.get_child_count() <= Debris.MOST, debris.get_child_count())
	# A vehicle goes through a fence and a pane, and out the other side.
	var buggy: Node3D = p.buggies.values()[0]
	for glass: bool in [false, true]:
		buggy.global_transform = Transform3D(Basis.IDENTITY, p.zone.to_global(town(0, 4, 0.05)))
		buggy.settle()
		await ticks(3)
		var thing: Node3D = _pane(spot) if glass else _fence(spot)
		buggy.engine = 3
		buggy.autopilot = [1.0, 0.0, 0.0, false]
		buggy.velocity = Vector3.FORWARD * 14.0
		var slowest := INF
		for i in 90:
			await get_tree().physics_frame
			slowest = minf(slowest, buggy.velocity.length())
			if buggy.global_position.z < p.zone.to_global(spot).z - 3.0:
				break
		ok("a vehicle breaks %s and drives on" % ("glass" if glass else "a fence"), thing.broken and buggy.global_position.z < p.zone.to_global(spot).z - 2.0 and slowest > 10.0, slowest)
		_drop(thing)
	buggy.autopilot = []
	buggy.velocity = Vector3.ZERO
	buggy.settle()
	# It lies still, falls asleep and goes away.
	await ticks(60 * 9)
	ok("all of it is cleared away", debris.count() == 0, debris.count())


# Blasts

func _check_blast() -> void:
	ok("a blast wears off with distance", BlastWave.share(0.0, 6.0) == 1.0 and BlastWave.share(3.0, 6.0) < 0.7 and BlastWave.share(6.1, 6.0) == 0.0)
	put(town(0, 16))
	await ticks(5)
	var at := town(0, -9, 0.0)
	for how: String in ["frag", "barrel"]:
		var fence := _fence(at + Vector3(0, 0, -3.5))
		var pane := _pane(at + Vector3(0, 0, 3.0))
		var far := _pane(at + Vector3(0, 0, 14.0))
		var piece: RigidBody3D = p.no_fake.debris.toss(Transform3D(Basis.IDENTITY, p.zone.to_global(at + Vector3(2.0, 0.2, 0))), Vector3(0.14, 0.5, 0.04), Color.WHITE, Vector3.ZERO)
		# One dead long enough to lie still, one that the blast will kill.
		var corpse := walker(at + Vector3(-2.6, 0, 0))
		await ticks(2)
		corpse.take_hit(40.0, Zombie.Zone.BODY)
		await ticks(95)
		corpse.humanoid.freeze_ragdoll()
		await ticks(3)
		var lay: Vector3 = corpse.lies_at()
		var near := walker(at + Vector3(1.6, 0, 1.6))
		await ticks(2)
		var middle: Vector3 = p.zone.to_global(at)
		if how == "frag":
			p.throwables.explode(middle + Vector3.UP * 0.1, p.throwables.FRAG_BLAST)
		else:
			var barrel: Node3D = p.props.barrels[0]
			var home := barrel.global_transform
			barrel.ground(barrel.get_parent().to_local(middle), Vector3.UP)
			barrel.light(0.0)
			barrel.tick(0.01)
			barrel.global_transform = home
		ok("a %s shatters glass and splinters fences in reach" % how, pane.broken and fence.broken)
		ok("and leaves what is out of reach", not far.broken)
		ok("it kills the one beside it", near.dead and near.humanoid.has_ragdoll())
		ok("the dead one is thrown again", corpse.humanoid._ragdoll.is_simulating())
		await ticks(2)
		var out: Vector3 = (near.global_position - middle).slide(Vector3.UP).normalized()
		ok("the killed go out and up", pace_of(near).dot(out) > 2.0 and pace_of(near).y > 0.5, pace_of(near))
		var back: Vector3 = (lay - middle).slide(Vector3.UP).normalized()
		ok("and so do the dead", pace_of(corpse).dot(back) > 1.5 and pace_of(corpse).y > 0.5, pace_of(corpse))
		ok("and the debris", piece.linear_velocity.x > 1.0, piece.linear_velocity)
		ok("no body is faster than the cap", near.humanoid._ragdoll.fastest() < Ragdoll.MOST_SPEED + 1.0 and corpse.humanoid._ragdoll.fastest() < Ragdoll.MOST_SPEED + 1.0)
		await ticks(40)
		ok("never more bodies moving than the most", Ragdoll.active_count() <= Ragdoll.MAX_ACTIVE, Ragdoll.active_count())
		for thing: Node3D in [fence, pane, far]:
			_drop(thing)
		for zombie: CharacterBody3D in [corpse, near]:
			p._zombies.erase(zombie.arena_id)
		await ticks(260)


# The messages under the compass

func _overlaps() -> Array:
	TopBanners.settle()  # As just before a frame is drawn.
	var rows := TopBanners.shown()
	var found: Array = []
	for i in rows.size():
		for k in range(i + 1, rows.size()):
			if (rows[i][1] as Rect2).grow(-0.5).intersects((rows[k][1] as Rect2).grow(-0.5)):
				found.append([TopBanners.Row.find_key(rows[i][0]), rows[i][1], TopBanners.Row.find_key(rows[k][0]), rows[k][1]])
	return found


func _find(kind: String) -> Node:
	return p.find_child(kind, true, false)


## At once, whatever is still up.
func _say_news(title: String, line: String) -> void:
	_find("WorldNews")._put_out({"title": title, "line": line, "voice": "", "tint": Color("FFB45E"), "urgent": false, "waits": false, "since": 0.0})


## Everything the world can say at the top of the screen, at the same time.
func say_all() -> void:
	p._run_view.announce("SUPPLY RUN", "A crate is down at Copperline Quarry (SALVAGE CACHE). Bring it home.", Color("FF6A1E"))
	_say_news("Horde on the move", "Heading for Timber Lodge")
	p.zone.atmosphere.time_of_day = 23.0
	_find("SupplyDrops")._announce("SUPPLY DROP INBOUND", "Red Mesa Airfield")
	p._drop_view._big.text = "AIRDROP"
	p._drop_view._small.text = "It lands in the hills"
	p._drop_view._banner.modulate.a = 1.0
	p.extract_beacons.hud.announce("AIRLIFT INBOUND", "Hold the pad")


func _check_hud() -> void:
	put(town(0, 0))
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP  # 16:9, as on a player's screen.
	# Without a screen these two never make theirs.
	if p.public_events._layer == null:
		p.public_events._build_hud()
	if _find("SupplyDrops")._layer == null:
		_find("SupplyDrops")._build_banner()
	var kept := float(Settings.get_value("hud_scale"))
	await _frames(5)
	ok("the compass leads the column", TopBanners.shown().size() >= 2 and TopBanners.shown()[0][0] == TopBanners.Row.COMPASS, TopBanners.shown())
	for size: float in [1.0, 0.85, 1.25]:
		Settings._current["hud_scale"] = size
		Settings.changed.emit()
		say_all()
		for i in 12:
			await get_tree().process_frame
			var found := _overlaps()
			if not found.is_empty() or i == 11:
				ok("nothing lies over anything at HUD size %.2f" % size, found.is_empty(), found)
				break
		var rows := TopBanners.shown()
		ok("and only the latest of what passes by is shown", rows.size() >= 3 and rows.filter(func(row: Array) -> bool: return row[0] >= TopBanners.Row.RUN).size() == 1, rows.map(func(row: Array) -> String: return TopBanners.Row.find_key(row[0])))
		var view: Rect2 = p._run_view._panel.get_viewport_rect()
		ok("it stays in the middle, off the sights", rows.all(func(row: Array) -> bool: return absf(row[1].get_center().x - view.size.x * 0.5) < 3.0 and row[1].end.y < view.size.y * 0.5), rows.back()[1])
		ok("it follows the HUD size", p._run_view._panel.scale.x <= size + 0.001 and p._run_view._panel.scale.x >= minf(size, 1.0) * TopBanners.LEAST - 0.001, p._run_view._panel.scale.x)
	# While they come and go, in any order.
	var clean := true
	for i in 420:
		if i == 40:
			p._run_view.announce("CRATE DROPPED", "Anyone can pick it up", Color.RED)
		if i == 90:
			_say_news("Cargo plane down", "Outside Red Mesa Airfield")
		await get_tree().process_frame
		clean = clean and _overlaps().is_empty()
	ok("nor while they come and go", clean)
	Settings._current["hud_scale"] = kept
	Settings.changed.emit()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
