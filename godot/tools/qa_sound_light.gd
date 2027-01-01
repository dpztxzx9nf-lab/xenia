extends Node3D
## Noise, light and what zombies make of them: the stimulus list, the flashlight, headlights and
## horn, road flares, and then the same things wired into the open world.
## godot --headless --path godot res://tools/qa_sound_light.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Kind := WorldStimuli.Kind

var fails := 0
var player: CharacterBody3D
var kit: TacticalFlashlight


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(2)


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	_check_list()
	_check_beams()
	var stage := _stage()
	await ticks(12)
	await _check_zombies(stage)
	await _check_flashlight()
	await _check_flares(stage)
	await _check_vehicle(stage)
	stage.queue_free()
	await ticks(3)
	WorldStimuli.reset()
	await _check_open_world()
	print("%s  qa_sound_light, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _stage() -> Node3D:
	var stage := Node3D.new()
	add_child(stage)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	stage.add_child(floor_body)
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position = Vector3(0.0, 0.05, 0.0)
	stage.add_child(player)
	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	rig.target = player
	player.camera_rig = rig
	stage.add_child(rig)
	kit = TacticalFlashlight.new()
	player.add_child(kit)
	return stage


func _zombie(stage: Node3D, at: Vector3, prey: Node3D = null) -> CharacterBody3D:
	var zombie := CharacterBody3D.new()
	zombie.set_script(Zombie)
	zombie.arena_id = 100 + stage.get_child_count()
	zombie.position = at
	zombie.player = prey
	zombie.chase_speed = 2.3
	zombie.notice_range = 26.0
	zombie.lose_range = 48.0
	stage.add_child(zombie)
	return zombie


# The list itself

func _check_list() -> void:
	ok("nothing is heard at first", WorldStimuli.strongest(Vector3.ZERO) == null)
	WorldStimuli.gunshot("ak", Vector3(60, 0, 0), false)
	var shot := WorldStimuli.strongest(Vector3.ZERO)
	ok("a rifle carries 60 m", shot != null and shot.kind == Kind.GUNSHOT)
	ok("and not 90 m", WorldStimuli.strongest(Vector3(-30, 0, 0)) == null)
	WorldStimuli.reset()
	for row: Array in [["glock", 55.0, 55.0], ["mpx", 65.0, 65.0], ["m4", 65.0, 65.0], ["ak", 75.0, 85.0], ["mossberg", 75.0, 85.0], ["cal50", 75.0, 85.0], ["crossbow", 10.0, 18.0], ["crowbar", 10.0, 18.0]]:
		var far := WorldStimuli.gun_radius(row[0])
		ok("%s is as loud as its class" % row[0], far >= row[1] and far <= row[2], far)
	ok("a suppressor cuts attraction by about 60%", is_equal_approx(WorldStimuli.gun_radius("ak", true), WorldStimuli.gun_radius("ak") * 0.40), WorldStimuli.gun_radius("ak", true))
	ok("every weapon has a loudness of its own", Weapons.ORDER.all(func(gun: String) -> bool: return gun == "" or Weapons.is_melee(gun) or WorldStimuli.GUN_RADIUS.has(gun) or gun in ["ak", "scar"]))
	WorldStimuli.footstep(Vector3(10, 0, 0), false, false)
	ok("a walk is heard at 10 m", WorldStimuli.strongest(Vector3.ZERO) != null)
	WorldStimuli.reset()
	WorldStimuli.footstep(Vector3(5, 0, 0), true, false)
	ok("creeping is not heard at 5 m", WorldStimuli.strongest(Vector3.ZERO) == null)
	# Rank: a loud quiet-kind close by, and louder kinds further off.
	WorldStimuli.footstep(Vector3(1, 0, 0), false, true)
	WorldStimuli.gunshot("ak", Vector3(50, 0, 0), false)
	ok("a far shot beats near steps", WorldStimuli.strongest(Vector3.ZERO).kind == Kind.GUNSHOT)
	WorldStimuli.horn(Vector3(80, 0, 0))
	ok("a horn beats a shot", WorldStimuli.strongest(Vector3.ZERO).kind == Kind.HORN)
	WorldStimuli.lure(9, Vector3(0, 0, 50), 60.0, 20.0)
	ok("a flare beats a horn", WorldStimuli.strongest(Vector3.ZERO).kind == Kind.FLARE)
	WorldStimuli.horn(Vector3(20, 0, 0))
	WorldStimuli.drop_lure(9)
	ok("of two horns the nearer wins", WorldStimuli.strongest(Vector3.ZERO).position == Vector3(20, 0, 0))
	WorldStimuli.shift(Vector3(5, 0, 0))
	ok("noises move with the floating origin", WorldStimuli.strongest(Vector3.ZERO).position == Vector3(25, 0, 0))
	WorldStimuli.skip(5.5)
	ok("a shot is forgotten before a horn", WorldStimuli.count() == 2, WorldStimuli.count())
	WorldStimuli.skip(3.0)
	ok("and then the horn too", WorldStimuli.count() == 0 and WorldStimuli.strongest(Vector3.ZERO) == null)
	for i in 300:
		WorldStimuli.gunshot("lmg_tan", Vector3(i * 0.01, 0, 0), false, self)
	ok("a long burst is one noise", WorldStimuli.count() == 1)
	for i in 300:
		WorldStimuli.gunshot("ak", Vector3(i, 0, 0), false)
	ok("the list never grows past its cap", WorldStimuli.count() <= WorldStimuli.MOST_SOUNDS, WorldStimuli.count())
	WorldStimuli.hushed = func(_at: Vector3) -> bool: return true
	WorldStimuli.skip(30.0)
	WorldStimuli.horn(Vector3.ZERO)
	ok("a hushed place draws nobody", WorldStimuli.count() == 0)
	WorldStimuli.reset()


func _check_beams() -> void:
	WorldStimuli.beam(1, Vector3.ZERO, Vector3.FORWARD, 40.0, deg_to_rad(20.0))
	ok("a beam lights what is ahead", WorldStimuli.beam_on(Vector3(0, 0, -35)) != null)
	ok("not past its reach", WorldStimuli.beam_on(Vector3(0, 0, -45)) == null)
	ok("not to the side", WorldStimuli.beam_on(Vector3(20, 0, -20)) == null)
	ok("not behind", WorldStimuli.beam_on(Vector3(0, 0, 5)) == null)
	WorldStimuli.skip(1.0)
	ok("a lamp that stops reporting is off", WorldStimuli.beam_on(Vector3(0, 0, -35)) == null)
	WorldStimuli.reset()


# Zombies

func _check_zombies(stage: Node3D) -> void:
	player.position = Vector3(0, 0.05, 150)
	await ticks(3)  # Clear of the spot before anyone stands there.
	var zombie := _zombie(stage, Vector3(0, 0.05, 0))
	var horn := Vector3(30, 0, 0)
	WorldStimuli.horn(horn)
	await ticks(150)
	var left := zombie.global_position.distance_to(horn)
	ok("a zombie with nobody near walks to a horn", left < 27.0, "%.1f of 30 m left" % left)
	ok("and faces it", (-zombie.global_basis.z).dot(Vector3.RIGHT) > 0.8, -zombie.global_basis.z)
	WorldStimuli.reset()
	var deaf := _zombie(stage, Vector3(-60, 0.05, 0))
	deaf.home = deaf.position
	deaf.home_range = 4.0
	WorldStimuli.gunshot("glock", Vector3(-60, 0, 60), false)
	await ticks(60)
	ok("one out of earshot stays on its round", deaf._lure_left <= 0.0)
	deaf.queue_free()
	WorldStimuli.reset()

	# After someone 20 m away, with a flare much closer than they are.
	zombie.queue_free()
	await ticks(1)
	player.position = Vector3(0, 0.05, 20)
	zombie = _zombie(stage, Vector3(0, 0.05, 0), player)
	await ticks(20)
	ok("it chases someone in plain sight", zombie._chasing)
	WorldStimuli.gunshot("ak", Vector3(-8, 0, 0), false)
	await ticks(30)
	ok("a stray shot does not take it off them", zombie._chasing and zombie._lure_left <= 0.0)
	var bait := Vector3(-8, 0, 0)
	WorldStimuli.lure(77, bait, 60.0, 20.0)
	await ticks(240)
	left = zombie.global_position.distance_to(bait)
	ok("a flare closer than its prey does", not zombie._chasing and left < 3.0, "%.1f m from the flare" % left)
	player.position = zombie.global_position + Vector3(0, 0, 4)
	await ticks(40)
	ok("someone right beside it matters more", zombie._chasing)
	WorldStimuli.drop_lure(77)
	WorldStimuli.reset()

	# Out of sight in the dark, and then lit up.
	zombie.queue_free()
	await ticks(1)
	player.position = Vector3(0, 0.05, 35)
	zombie = _zombie(stage, Vector3(0, 0.05, 0), player)
	zombie.home_range = 2.0
	await ticks(40)
	ok("35 m away in the dark it notices nobody", not zombie._chasing)
	for i in 40:
		WorldStimuli.beam(5, Vector3(0, 1.4, 35), Vector3.FORWARD, 42.0, deg_to_rad(20.0))
		await ticks(1)
	ok("in the beam it does", zombie._chasing)
	zombie.queue_free()
	WorldStimuli.reset()
	await ticks(1)
	# The same with a wall between.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 6, 0.5)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 3, 20)
	stage.add_child(wall)
	zombie = _zombie(stage, Vector3(0, 0.05, 0), player)
	zombie.home_range = 2.0
	for i in 40:
		WorldStimuli.beam(5, Vector3(0, 1.4, 35), Vector3.FORWARD, 42.0, deg_to_rad(20.0))
		await ticks(1)
	ok("light does not go through a wall", not zombie._chasing and zombie._lure_left <= 0.0)
	wall.queue_free()
	zombie.queue_free()
	WorldStimuli.reset()
	player.position = Vector3(0, 0.05, 0)
	await ticks(4)


# The flashlight

func _check_flashlight() -> void:
	var id := kit.get_instance_id()
	ok("the flashlight starts off", not kit.on and not kit.spot.visible and not WorldStimuli.has_beam(id))
	await press(KEY_F)
	ok("F turns it on", kit.on and kit.spot.is_visible_in_tree())
	ok("it is a spotlight of 38 to 45 m without shadows", kit.spot is SpotLight3D and kit.spot.spot_range >= 38.0 and kit.spot.spot_range <= 45.0 and not kit.spot.shadow_enabled)
	ok("its beam is on the list", WorldStimuli.has_beam(id))
	ok("the pill says so", kit.status().begins_with("[F] Light On") and "[T] Flare Ready" in kit.status(), kit.status())
	ok("it clicks", kit._click_on.data.size() > 1000)
	for eyes: bool in [false, true]:
		player.camera_rig.set_first_person(eyes)
		await ticks(20)
		var ahead := -get_viewport().get_camera_3d().global_basis.z
		var off := rad_to_deg((-kit.spot.global_basis.z).angle_to(ahead))
		ok("it points where the player looks, %s" % ("from the eyes" if eyes else "over the shoulder"), off < 12.0, "%.1f degrees" % off)
	player.camera_rig.set_first_person(false)
	await press(KEY_F)
	ok("F turns it off again", not kit.spot.visible and not WorldStimuli.has_beam(id))
	player.chat_controls_locked = true
	await press(KEY_F)
	ok("F does nothing while typing", not kit.on)
	player.chat_controls_locked = false
	WorldStimuli.reset()


# Flares

func _check_flares(stage: Node3D) -> void:
	await press(KEY_T)
	ok("T throws a flare", RoadFlare.burning().size() == 1)
	if RoadFlare.burning().is_empty():
		return
	var flare := RoadFlare.burning()[0]
	ok("the next has to wait", kit.throw_flare() == null and kit.flare_wait > 2.0, kit.flare_wait)
	var peak := 0.0
	for i in 480:
		if flare.settled:
			break
		await ticks(1)
		peak = maxf(peak, flare.global_position.y)
	ok("it flies in an arc", peak > 1.6, "%.1f m" % peak)
	ok("and comes to rest on the ground", flare.settled and flare.global_position.y > 0.0 and flare.global_position.y < 0.08, flare.global_position)
	ok("some way off", flare.global_position.distance_to(player.global_position) > 4.0, flare.global_position.distance_to(player.global_position))
	ok("lying down", absf(flare._stick.basis.y.y) < 0.2)
	ok("with a red light", flare._light.visible and flare._light.light_energy > 1.0 and flare._light.light_color.r > flare._light.light_color.b * 2.0)
	var call_out := WorldStimuli.strongest(flare.global_position + Vector3(50, 0, 0))
	ok("zombies 50 m off see it", call_out != null and call_out.kind == Kind.FLARE and call_out.position.distance_to(flare.global_position) < 0.1)
	var zombie := _zombie(stage, flare.global_position + Vector3(14, 0.05, 0))
	var before := zombie.global_position.distance_to(flare.global_position)
	await ticks(150)
	var after := zombie.global_position.distance_to(flare.global_position)
	ok("one comes to look", after < before - 2.5, "%.1f to %.1f m" % [before, after])
	zombie.queue_free()
	for i in 200:
		if kit.flare_wait <= 0.0:
			break
		await ticks(1)
	kit.flare_wait = 0.0
	for i in 5:
		ok("a flare is ready after the wait", kit.throw_flare() != null)
		kit.flare_wait = 0.0
		await ticks(2)
	var live := RoadFlare.burning()
	ok("no more than four burn at once", live.size() == RoadFlare.MOST, live.size())
	ok("the oldest was used again", flare in live and flare.burn_left > RoadFlare.BURN - 1.0)
	ok("each on the list once", WorldStimuli._lures.size() == RoadFlare.MOST, WorldStimuli._lures.size())
	var below := RoadFlare.launch(stage, Vector3(500, 3, 0), Vector3(2, 0, 0), Vector3.UP, func(_at: Vector3) -> float: return 1.0)
	for i in 300:
		if below.settled:
			break
		await ticks(1)
	ok("the height of the ground stops one where nothing is solid", below.settled and absf(below.global_position.y - 1.0) < 0.1, below.global_position)
	for one in RoadFlare.burning():
		one.burn_left = 0.05
	await ticks(12)
	ok("spent flares draw nobody", RoadFlare.burning().is_empty() and WorldStimuli._lures.is_empty())
	for i in 200:
		if not is_instance_valid(below):
			break
		await ticks(1)
	ok("and are cleared away", stage.find_children("*", "RoadFlare", true, false).is_empty() and not is_instance_valid(below))
	WorldStimuli.reset()


# Vehicles

func _check_vehicle(stage: Node3D) -> void:
	for kind: String in ["pickup_truck", "dirt_bike"]:
		var car: Buggy = Buggy.new()
		car.set_class(kind)
		car.flat_ground = true
		car.position = Vector3(30, 0.1, 30)
		car.local_player = player
		stage.add_child(car)
		await ticks(20)
		var night := [true]
		car.is_dark = func() -> bool: return night[0]
		var lamps: Node = car.get_node("VehicleHeadlights")
		var id := lamps.get_instance_id()
		ok("%s: parked, its lamps are off" % kind, not car.lights_on)
		await press(KEY_F)
		ok("%s: getting in puts the flashlight away" % kind, kit.on and car.enter_seat(player, 0))
		await ticks(6)
		ok("%s: the flashlight is out while driving" % kind, not kit.spot.visible and not kit._layer.visible)
		ok("%s: headlights come on after dark" % kind, car.lights_on)
		var beams := car.model.find_children("*", "SpotLight3D", true, false)
		ok("%s: real lamps, %s" % [kind, "one" if kind == "dirt_bike" else "two"], beams.size() == (1 if kind == "dirt_bike" else 2) and beams.all(func(lamp: Node) -> bool: return lamp.is_visible_in_tree()), beams.size())
		ok("%s: the beam is on the list" % kind, WorldStimuli.has_beam(id))
		var ahead := car.global_position - car.global_basis.z * 30.0 + Vector3.UP
		ok("%s: and points ahead" % kind, WorldStimuli.beam_on(ahead) != null and WorldStimuli.beam_on(car.global_position + car.global_basis.z * 20.0) == null)
		await press(KEY_L)
		ok("%s: L is high beam" % kind, car.lights_on and car.high_beam)
		await press(KEY_L)
		await ticks(3)
		ok("%s: L again turns them off" % kind, not car.lights_on and not WorldStimuli.has_beam(id) and beams.all(func(lamp: Node) -> bool: return not lamp.visible))
		await press(KEY_L)
		await ticks(3)
		ok("%s: and on" % kind, car.lights_on and WorldStimuli.has_beam(id))
		WorldStimuli.reset()
		await press(KEY_H)
		var horn := WorldStimuli.strongest(car.global_position + Vector3(88, 0, 0))
		ok("%s: H is heard at 88 m" % kind, horn != null and horn.kind == Kind.HORN)
		ok("%s: and not at 95 m" % kind, WorldStimuli.strongest(car.global_position + Vector3(95, 0, 0)) == null)
		WorldStimuli.reset()
		car.engine = Buggy.Engine_.ON
		car.autopilot = [0.0, 0.0, 0.0, false]
		await ticks(45)
		ok("%s: idling draws nobody" % kind, WorldStimuli.strongest(car.global_position) == null)
		car.autopilot = [1.0, 0.0, 0.0, false]
		await ticks(90)
		var engine := WorldStimuli.strongest(car.global_position)
		ok("%s: driving does, for 40 to 65 m" % kind, engine != null and engine.kind == Kind.ENGINE and engine.radius >= 40.0 and engine.radius <= 65.0, engine.radius if engine else 0.0)
		car.autopilot = []
		car.exit_vehicle(player)
		await ticks(6)
		ok("%s: getting out brings the flashlight back" % kind, kit.spot.visible)
		ok("%s: an empty car's lamps draw nobody" % kind, not WorldStimuli.has_beam(id))
		await press(KEY_F)
		car.set_lights(false)
		night[0] = false
		car.enter_seat(player, 0)
		await ticks(6)
		ok("%s: by day they stay off" % kind, not car.lights_on)
		car.exit_vehicle(player)
		car.queue_free()
		await ticks(3)
		player.position = Vector3(0, 0.05, 0)
		WorldStimuli.reset()


# The open world

func _check_open_world() -> void:
	var world: Node3D = load("res://scenes/play.tscn").instantiate()
	add_child(world)
	for id: String in ["road_flare"]:
		preload("res://scripts/field_gear/field_gear.gd").give(world, id, 6 if id == "road_flare" else 1)  # Nobody starts with one.
	await ticks(40)
	player = world.player
	kit = player.get_node_or_null("TacticalFlashlight")
	ok("open world: the player carries the kit", kit != null)
	if kit == null:
		return
	# Lamps and machines elsewhere hum on all the time, so only the horn is asked about.
	WorldStimuli.horn(player.global_position)
	var horns := WorldStimuli._sounds.filter(func(noise: Variant) -> bool: return noise.kind == WorldStimuli.Kind.HORN and noise.until > WorldStimuli.now())
	ok("open world: noise in the camp draws nobody", world.zone.in_camp(player.global_position) and horns.is_empty(), [world.zone.in_camp(player.global_position), horns.size()])
	for i in world._packs.size():
		world._send_to_sleep(i)
		world._packs[i].rest = 999.0
	var street := Places.stand([&"main_street", 60.0, 0.0]) + Vector3.UP * 0.2
	player.global_position = world._open_ground(street)
	world._snap_footing()
	await ticks(20)
	ok("open world: outside the camp", not world.zone.in_camp(player.global_position))
	WorldStimuli.reset()
	WorldStimuli.hushed = world.zone.in_camp
	await press(KEY_F)
	ok("open world: F works", kit.spot.visible and WorldStimuli.has_beam(kit.get_instance_id()))
	await press(KEY_T)
	await ticks(15)  # It leaves with the hand.
	var live := RoadFlare.burning()
	ok("open world: T throws", live.size() == 1 and live[0].get_parent() == world)
	if not live.is_empty():
		for i in 480:
			if live[0].settled:
				break
			await ticks(1)
		var spot: Vector3 = world.zone.to_local(live[0].global_position)
		var gap: float = spot.y - world.zone.height_at(spot.x, spot.z)
		ok("open world: the flare lies on the ground", live[0].settled and gap > -0.15 and gap < 0.6, "%.2f m up" % gap)
		var before := WorldStimuli.strongest(live[0].global_position).position
		var shared: Vector3 = live[0].global_position + world._frame
		world._shift_world(Vector3(100, 0, 0))
		world._shift_world(Vector3(-100, 0, 0))
		ok("open world: shifting the origin there and back leaves it be", shared.distance_to(live[0].global_position + world._frame) < 0.01 and WorldStimuli.strongest(live[0].global_position).position.distance_to(before) < 0.01)
		WorldStimuli.shift(Vector3(7, 0, 0))
		ok("open world: the list moves with it", WorldStimuli.strongest(live[0].global_position).position.distance_to(before + Vector3(7, 0, 0)) < 0.01)
		WorldStimuli.shift(Vector3(-7, 0, 0))
	WorldStimuli._lures.clear()
	player.owned_weapons.append("ak")  # They only set out with a pistol.
	player._set_weapon("ak")
	player._shoot(Weapons.spec("ak"))
	var shot := WorldStimuli.strongest(player.global_position + Vector3(60, 0, 0))
	ok("open world: a shot is on the list", shot != null and shot.kind == Kind.GUNSHOT)
	kit.chat_has_key = func() -> bool: return true
	ok("open world: while T opens the chat, X throws", kit.flare_key() == KEY_X and "[X] Flare" in kit.status(), kit.status())
	ok("open world: every vehicle knows the hour", world.buggies.values().all(func(car: Node) -> bool: return car.is_dark.is_valid()))
	world.queue_free()
	await ticks(3)
	ok("open world: leaving clears the list", WorldStimuli.count() == 0 and not WorldStimuli.hushed.is_valid())
