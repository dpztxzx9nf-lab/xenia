extends "res://tools/qa_open_world.gd"
## The interactive props of the open world, played alone: where they stand, what shots do to
## barrels and lamps, what a blast does to zombies and to the next barrel, and what the pumps
## do for a vehicle, on foot and at the wheel.
## godot --headless --path godot res://tools/qa_interactive_props.tscn
## Add -- --part=places, barrels, pumps or lamps to run one part of it.

const Props := preload("res://scripts/world_gen/interactive_props/world_interactive_props.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const Station := preload("res://scripts/world_gen/interactive_props/gas_pump_station.gd")
const Lamp := preload("res://scripts/world_gen/interactive_props/shootable_light.gd")
const Meshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")
const Sounds := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")
const PLACES_USED: Array[StringName] = [&"main_street", &"airfield", &"kelp_bay_port", &"desert_rose_motel", &"camp"]

var props: Props


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	props = p.props
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(20)
	if _part("places"):
		await _check_places()
	if _part("barrels"):
		await _check_barrels()
	if _part("pumps"):
		await _check_pumps()
	if _part("lamps"):
		await _check_lamps()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Wait for something to become true, but not for ever.
func until(what: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not what.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true


## Go and stand near a prop, and wait until it has been set down.
func visit(prop: Node3D, off: Vector3) -> void:
	put(prop.spot + off)
	await until(func() -> bool: return prop.grounded, 5.0)
	p.player.velocity = Vector3.ZERO
	await ticks(6)


## A press as a keyboard makes it, heard by everything that listens.
func press() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "interact"
		event.pressed = down
		Input.parse_input_event(event)
		await frames(2)


# Where they stand

func _check_places() -> void:
	# The stops along the highways have their own check, qa_world_density.gd, and the drums that the
	# places and the roads leave have theirs, qa_usable_props.gd.
	var barrels := props.barrels.slice(0, props.BARRELS.size() + props.PLASTIC_BARRELS.size())
	var stations := props.stations.filter(func(station: Station) -> bool: return station.pad != &"roadside")
	ok("sixteen to twenty-eight barrels", barrels.size() >= 16 and barrels.size() <= 28, barrels.size())
	ok("the camp has barrels that can chain", props.barrels.filter(func(barrel: Barrel) -> bool: return barrel.pad == &"camp").size() >= 2)
	ok("three or four pump stations", stations.size() in [3, 4], stations.size())
	ok("twelve to sixteen lamps", props.lamps.size() >= 12 and props.lamps.size() <= 16, props.lamps.size())
	var pairs := 0
	for barrel: Barrel in barrels:
		pairs += int(barrels.any(func(other: Barrel) -> bool: return other != barrel and other.spot.distance_to(barrel.spot) < 1.6))
	ok("some barrels stand close enough to chain", pairs >= 6, pairs)
	for id in PLACES_USED:
		var pad: Dictionary = p.zone.field.poi(id)
		var made := PoiKits.build(p.zone.field, pad)
		for prop: Node3D in barrels + props.stations + props.lamps:
			if prop.pad == id:
				await _check_place(prop, pad, made)


func _check_place(prop: Node3D, pad: Dictionary, made: PoiBuilder) -> void:
	var title := "%s %s (%.1f, %.1f)" % [prop.pad, prop.name.rstrip("0123456789"), prop.spot.x - pad["x"], prop.spot.z - pad["z"]]
	await visit(prop, Vector3(3.2, 0.3, 2.2))
	if not prop.grounded:
		ok("%s finds its floor" % title, false)
		return
	var size := Vector3(0.62, 0.92, 0.62)
	if prop is Station:
		size = Vector3(3.3, 4.2, 1.9)
	elif prop is Lamp:
		size = Vector3(0.7, Meshes.POLE_HEIGHT[prop.kind], 0.7)
	# The floor under the middle and near every corner, without the prop's own body.
	var own: Array[RID] = [p.player.get_rid()]
	for body: Node in [prop] + prop.find_children("*", "StaticBody3D", true, false):
		if body is StaticBody3D:
			own.append((body as StaticBody3D).get_rid())
	var worst := 0.0
	for corner: Vector2 in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var foot: Vector3 = prop.transform * Vector3(corner.x * size.x * 0.34, 0, corner.y * size.z * 0.34)
		var hit := props.floor_under(foot, own.duplicate())
		worst = maxf(worst, 9.0 if hit.is_empty() else absf(props.to_local(hit["position"]).y - foot.y))
	ok("%s rests on the ground" % title, worst < 0.05 and absf(prop.position.y - Places.height_at(prop.spot.x, prop.spot.z)) < 0.12, "%.3f m, %.3f m off the field" % [worst, prop.position.y - Places.height_at(prop.spot.x, prop.spot.z)])
	var block := BoxShape3D.new()
	block.size = size
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = block
	ask.collision_mask = 1
	ask.exclude = own
	ask.transform = props.global_transform * prop.transform * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.06, 0))
	var struck: Array = p.get_world_3d().direct_space_state.intersect_shape(ask).map(func(hit: Dictionary) -> String: return "%s/%s" % [hit["collider"].get_parent().name, hit["collider"].name])
	ok("%s is clear of everything solid" % title, struck.is_empty(), struck)
	var into := prop.transform.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(pad["x"], pad["height"], pad["z"]))
	var drawn := _drawn_through(made, into, AABB(Vector3(-size.x * 0.5, 0.17, -size.z * 0.5), size - Vector3(0, 0.17, 0)))
	if prop is Lamp:
		drawn += _drawn_through(made, into, AABB(Meshes.HEAD_AT[prop.kind] - Meshes.HEAD_SIZE[prop.kind] * 0.5, Meshes.HEAD_SIZE[prop.kind]))
	ok("%s cuts through nothing that is drawn" % title, drawn == 0, drawn)
	ok("%s is off the road" % title, p.zone.field.roads.gap_at(prop.spot.x, prop.spot.z) > (2.4 if prop is Station else 0.6), p.zone.field.roads.gap_at(prop.spot.x, prop.spot.z))


## Triangles of the place's own models inside a box round the prop.
func _drawn_through(made: PoiBuilder, into: Transform3D, box: AABB) -> int:
	var found := 0
	for bin: PoiBuilder.Bin in made.bins.values():
		var spots := into * bin.spots
		for i in range(0, bin.order.size(), 3):
			var part := AABB(spots[bin.order[i]], Vector3.ZERO).expand(spots[bin.order[i + 1]]).expand(spots[bin.order[i + 2]])
			if part.grow(0.0001).intersects(box) and _cuts([spots[bin.order[i]], spots[bin.order[i + 1]], spots[bin.order[i + 2]]], box):
				found += 1
	return found


static func _cuts(part: Array[Vector3], box: AABB) -> bool:
	var left := PackedVector3Array(part)
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			left = Geometry3D.clip_polygon(left, Plane(out, box.end[axis] if way > 0.0 else -box.position[axis]))
			if left.size() < 3:
				return false
	return true


# Barrels

## Fire the gun in hand along this line, through the player's own aiming and hit code.
func shoot(from: Vector3, at: Vector3, weapon := "m4", pellets := 1) -> Node:
	p.player.equip_weapon(weapon)
	var gun := Weapons.spec(weapon)
	var hit: Node = null
	for i in pellets:
		var target: Node = p.player._pick_combat_target(from, (at - from).normalized(), float(gun["range"]), float(gun["aim"]))
		if target:
			hit = target
			p.player._hurt_combat_target(target, float(gun["damage"]), p.player._picked_zone)
	return hit


func dummy(id: int, at: Vector3, kind := 0) -> CharacterBody3D:
	p._packs[0].left = 1
	var zombie: CharacterBody3D = p._make_zombie(id, props.to_global(at), false, kind, false, 0)
	zombie.set_physics_process(false)
	return zombie


func _check_barrels() -> void:
	var first: Barrel = props.barrels[0]
	var pair: Array = Array(props.barrels.filter(func(barrel: Barrel) -> bool: return barrel.spot.distance_to(first.spot) < 2.0), TYPE_NIL, "", null)
	await visit(first, Vector3(8.5, 0.3, 0.4))
	ok("a barrel is solid and can be shot", first.grounded and first.is_in_group("barrels") and first.collision_layer & 1 == 1)
	var eye: Vector3 = p.player.global_position + Vector3.UP * 1.5
	var ray := PhysicsRayQueryParameters3D.create(eye, first.aim_center(), 1)
	ray.exclude = [p.player.get_rid()]
	var met: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
	ok("a ray at it meets a barrel", met.get("collider") in pair, met.get("collider"))
	ok("a shot past it meets nothing", first.zone_on_ray(eye, (first.aim_center() + Vector3.UP * 1.2 - eye).normalized(), 1.0) < 0)
	var near := dummy(9101, first.spot + Vector3(2.4, 0.1, 1.9))
	var brute := dummy(9102, first.spot + Vector3(3.6, 0.1, -1.4), 2)
	var far := dummy(9103, first.spot + Vector3(10.5, 0.1, 1.6))
	var whole := [brute.health, far.health]
	await ticks(3)
	var was: int = p.player.kills
	var hp: float = p.player.health
	var hit := shoot(eye, first.aim_center())
	ok("the first rifle shot lands and it holds", hit in pair and hit.health < Barrel.HEALTH and hit.health > 0.0 and hit.leaking > 0.0 and not hit.dead, hit.health if hit else null)
	if hit == null:
		return
	shoot(eye, first.aim_center())
	ok("the second is one too many", hit.health <= 0.0 and hit.fuse >= 0.0, hit.health)
	await until(func() -> bool: return hit.dead, 1.0)
	# Counted in the game's own time: a busy computer catches several ticks up at once.
	var began := Engine.get_physics_frames()
	ok("it goes off and leaves a husk", hit.dead and hit._husk.visible and not hit._whole.visible and not hit.is_in_group("barrels"))
	ok("with a fireball and a flash", props._blasts.any(func(blast: Node3D) -> bool: return blast.busy and blast.light.visible and blast.global_position.distance_to(hit.aim_center()) < 1.0))
	ok("a zombie beside it is killed", not is_instance_valid(near) or near.dead, near.health if is_instance_valid(near) else "gone")
	ok("and counted for the player", p.player.kills > was, p.player.kills - was)
	ok("a brute near it is hurt and thrown back", brute.health < whole[0] and not brute.dead and brute.velocity.length() > 1.0, "%.1f of %.1f, %.1f m/s" % [brute.health, whole[0], brute.velocity.length()])
	ok("one well away is not", far.health == whole[1], far.health)
	var others := pair.filter(func(barrel: Barrel) -> bool: return barrel != hit)
	ok("the next barrels wait a moment", others.size() >= 1 and others.all(func(barrel: Barrel) -> bool: return not barrel.dead and barrel.fuse > 0.0), others.map(func(barrel: Barrel) -> float: return barrel.fuse))
	await until(func() -> bool: return others.all(func(barrel: Barrel) -> bool: return barrel.dead), 2.0)
	var took := (Engine.get_physics_frames() - began) * 1000 / Engine.physics_ticks_per_second
	ok("and then go off too", others.all(func(barrel: Barrel) -> bool: return barrel.dead) and took >= 100, "%d ms" % took)
	ok("those out of reach do not", props.barrels.filter(func(barrel: Barrel) -> bool: return barrel.dead).size() == pair.size())
	ok("the player is not hurt by it", p.player.health == hp, p.player.health)
	await get_tree().create_timer(1.0).timeout
	ok("the fire burns out", props._blasts.all(func(blast: Node3D) -> bool: return not blast.busy and not blast.light.visible))
	ok("a husk is back after two minutes", hit.left > 110.0 and hit.left <= 120.0, hit.left)
	hit.left = 0.05
	p.player.global_position = hit.global_position + Vector3(0.6, 0.6, 0)
	await frames(8)
	ok("but not under somebody's feet", hit.dead)
	put(first.spot + Vector3(8.5, 0.3, 0.4))
	await until(func() -> bool: return not hit.dead, 1.0)
	ok("it comes back whole", not hit.dead and hit.health == Barrel.HEALTH and hit._whole.visible and not hit._husk.visible and hit.is_in_group("barrels"))
	for barrel: Barrel in others:
		barrel.respawn()
	await ticks(4)
	eye = p.player.global_position + Vector3.UP * 1.5
	hit = shoot(eye, first.aim_center(), "mossberg", int(Weapons.spec("mossberg")["pellets"]))
	ok("one load of shot is enough", hit != null and hit.health <= 0.0, hit.health if hit else null)
	await get_tree().create_timer(0.8).timeout
	for barrel: Barrel in pair:
		barrel.respawn()
	await ticks(4)
	hit = shoot(eye, first.aim_center(), "bolt")
	ok("one sniper round is enough", hit != null and hit.health <= 0.0, hit.health if hit else null)
	await get_tree().create_timer(0.8).timeout
	for barrel: Barrel in pair:
		barrel.respawn()
	# The real trigger, with the player's own camera: aim, then hold it.
	p.player.equip_weapon("m4")
	await _aim_at(first.aim_center())
	Input.action_press("attack")
	var blown := await until(func() -> bool: return pair.any(func(barrel: Barrel) -> bool: return barrel.dead), 3.0)
	Input.action_release("attack")
	ok("holding the trigger on it does the same", blown)
	await get_tree().create_timer(0.8).timeout
	for barrel: Barrel in pair:
		if barrel.dead:
			barrel.respawn()
	p.player.rocket_exploded(first.aim_center() + Vector3(1.0, 0, 0), 6.0, 4.6)
	await until(func() -> bool: return pair.all(func(barrel: Barrel) -> bool: return barrel.dead), 2.0)
	ok("a rocket sets them all off", pair.all(func(barrel: Barrel) -> bool: return barrel.dead))
	for name: String in Sounds.CUES:
		var wave := Sounds.cue(name)
		var data: PackedByteArray = preload("res://tools/sound_data.gd").of(wave)
		var loud := 0
		for i in range(0, data.size(), 2):
			loud = maxi(loud, absi(data.decode_s16(i)))
		ok("the %s is heard" % name, loud > 6000 and loud < 32767, loud)
	clear_all()


func _aim_at(at: Vector3) -> void:
	for i in 20:
		var from: Vector3 = p.player._aim()["from"]
		var way := at - from
		p.player.camera_rig.yaw = atan2(-way.x, -way.z)
		p.player.look_yaw = p.player.camera_rig.yaw
		p.player.camera_rig.pitch = atan2(way.y, Vector2(way.x, way.z).length())
		await get_tree().physics_frame


# Pumps

func _check_pumps() -> void:
	for station: Station in props.stations:
		await _check_station(station)


func _check_station(station: Station) -> void:
	var car: CharacterBody3D = p.buggies["crossroads"]
	var side: Vector3 = Basis(Vector3.UP, station.yaw) * Vector3(0, 0, 3.4)
	await visit(station, side * 0.52 + Basis(Vector3.UP, station.yaw) * Vector3(-1.9, 0.3, 0))
	var title := String(station.pad)
	# Everything else out of the way, so it is this car that is meant.
	for other: Node3D in p.buggies.values():
		if other != car and props.to_local(other.global_position).distance_to(station.position) < 14.0:
			other.global_position += Vector3(0, 0, 40)
			other.settle()
	await frames(3)
	ok("%s: nothing offered with no vehicle there" % title, not props.hud.offered().contains("Refuel"), props.hud.offered())
	car.global_position = props.to_global(station.position + side + Vector3.UP * 0.5)
	car.global_basis = Basis(Vector3.UP, station.yaw + PI * 0.5)
	car.settle()
	await ticks(50)
	_wear(car)
	# On foot by the pump, too far from the car to get in.
	p.player.global_position = props.to_global(station.position + Basis(Vector3.UP, station.yaw) * Vector3(0.0, 0.3, -1.3))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	await frames(2)
	await look_for("] Refuel & Repair Vehicle")
	ok("%s: a vehicle by the pump is noticed" % title, props.hud.offered().begins_with("[") and props.hud.offered().ends_with("] Refuel & Repair Vehicle"), [props.hud.offered(), car.seat_in_reach(p.player)])
	Boot.map_open = true
	await until(func() -> bool: return props.hud.offered() == "" and props._at_station == null, 1.0)
	ok("%s: put away while the map is open" % title, props.hud.offered() == "" and props._at_station == null, props.hud.offered())
	Boot.map_open = false
	await until(func() -> bool: return props.hud.offered().ends_with("] Refuel & Repair Vehicle"), 1.0)
	await press()
	ok("%s: the pump starts rather than filling at once" % title, props._filling and car.fuel < 90.0, [props._filling, car.fuel])
	await until(func() -> bool: return _is_fresh(car) and not props._filling, 12.0)
	await frames(3)
	ok("%s: it is filled up and mended on foot" % title, _is_fresh(car), [car.fuel, car.boost, car.health])
	ok("%s: and says so" % title, "Vehicle Refueled & Repaired" in props.hud.toasts(), props.hud.toasts())
	# At the wheel the same key also gets the driver out, but the pump comes first.
	ok("%s: the driver gets in" % title, car.enter_seat(p.player, 0))
	props._served.clear()
	_wear(car)
	await frames(4)
	await look_for("] Refuel & Repair Vehicle")
	ok("%s: offered at the wheel" % title, props.hud.offered().ends_with("] Refuel & Repair Vehicle"), props.hud.offered())
	await press()
	await until(func() -> bool: return _is_fresh(car) and not props._filling, 12.0)
	await frames(3)
	ok("%s: E at the wheel fills it up, and the driver stays in" % title, _is_fresh(car) and car.seat_of(p.player) == 0, [car.fuel, car.boost, car.health, car.seat_of(p.player)])
	ok("%s: then the key is the driver's again" % title, props.hud.offered() == "", props.hud.offered())
	await press()
	ok("%s: E again gets out" % title, car.seat_of(p.player) < 0)
	if station == props.stations[0]:
		car.global_basis = Basis(Vector3.BACK, PI * 0.97)
		Station.service(car)
		ok("%s: one on its roof is stood up" % title, car.global_basis.y.dot(Vector3.UP) > 0.95, car.global_basis.y)
		await ticks(60)
		car.global_position = props.to_global(station.bays[0] + Vector3(3.0, 0.5, 0))
		car.global_basis = Basis.IDENTITY
		car.settle()
		await ticks(5)
		ok("%s: the canopy pumps work as well" % title, station.serves(car, props.to_local(car.global_position)))


func _wear(car: CharacterBody3D) -> void:
	car.fuel = 12.0
	car.boost = 0.1
	car.boost_wait = 5.0
	car.health = 35.0


func _is_fresh(car: CharacterBody3D) -> bool:
	return car.fuel > 99.0 and car.boost > 0.99 and car.health == 100.0


# Lamps

func _check_lamps() -> void:
	p.zone.atmosphere.set_time_of_day(0.0)
	for lamp: Lamp in [props.lamps[0], props.lamps[3]]:
		var title: String = Meshes.Lamp.keys()[lamp.kind]
		await visit(lamp, Basis(Vector3.UP, lamp.yaw) * Vector3(1.0, 0.3, 6.5))
		p.zone.atmosphere.set_time_of_day(0.0)
		props.refresh_lamps()
		ok("%s lamp is lit at night" % title, lamp.light.is_visible_in_tree() and lamp.light.light_energy > 1.0 and lamp.cone.visible and lamp._lens.material_override == Lamp._glass, lamp.light.light_energy)
		ok("no more than three real lights", props.lamps.filter(func(one: Lamp) -> bool: return one.light.visible).size() <= 3)
		var eye: Vector3 = p.player.global_position + Vector3.UP * 1.5
		ok("a shot at the pole breaks nothing", shoot(eye, lamp.global_position + Vector3.UP * 2.0) == null and not lamp.broken)
		var hit := shoot(eye, lamp.aim_center())
		ok("%s lamp is shattered by one shot" % title, hit == lamp and lamp.broken, hit)
		ok("its light and beam are out at once", not lamp.light.visible and not lamp.cone.visible and not lamp._halo.visible and not lamp._pool.visible)
		ok("and its glass is dark", lamp._lens.mesh == Meshes.broken_lens(lamp.kind) and lamp._lens.material_override != Lamp._glass)
		await get_tree().create_timer(0.6).timeout
		ok("it stays out", lamp.broken and not lamp.light.visible and not lamp.cone.visible)
		ok("a shot now goes through to nothing of ours", shoot(eye, lamp.aim_center()) == null)
		ok("it is mended after three minutes", lamp.left > 170.0 and lamp.left <= 180.0, lamp.left)
		lamp.left = 0.05
		await until(func() -> bool: return not lamp.broken, 1.0)
		await frames(3)
		ok("and lit again", not lamp.broken and lamp.light.visible and lamp.cone.visible and lamp._lens.material_override == Lamp._glass and lamp.is_in_group("barrels"))
	p.zone.atmosphere.set_time_of_day(12.0)
	props.refresh_lamps()
	ok("no lamp burns by day", props.lamps.all(func(one: Lamp) -> bool: return not one.light.visible and not one.cone.visible))
