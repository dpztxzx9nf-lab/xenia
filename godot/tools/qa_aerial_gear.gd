extends "res://tools/qa_open_world.gd"
## The recon drone and the parachute in the open world, played alone with real key presses:
## timeout 90 godot --headless --path godot res://tools/qa_aerial_gear.tscn -- --no-signin
## Add --part=keys, drone, tags, harm, chute, bail, deploy, stuck or friends to run one part of it.

const Gear := preload("res://scripts/aerial_gear/aerial_gear_manager.gd")
const Drone := preload("res://scripts/aerial_gear/recon_drone.gd")
const Chute := preload("res://scripts/aerial_gear/parachute_controller.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Flare := preload("res://scripts/road_flare.gd")
const Awareness := preload("res://scripts/stealth/stealth_awareness.gd")

const FAST := 3  # Times real time. Each physics step stays as long as it is in the game.
const OPEN := Vector2(4.0, 40.0)  # A clear stretch of Main Street.
const GLOW := 1.2


## Every error of the engine and the scripts. The published game may stop dead on one that is
## only a line in the log here.
class Errors extends Logger:
	var lines: PackedStringArray = []
	var _lock := Mutex.new()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			_lock.lock()
			lines.append("%s:%d %s" % [file, line, rationale if rationale != "" else code])
			_lock.unlock()


var g: Gear
var next_id := 9300


func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 60 * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for id: String in ["drone", "parachute", "road_flare"]:
		preload("res://scripts/field_gear/field_gear.gd").give(p, id, 6 if id == "road_flare" else 1)  # Nobody starts with one.
	g = p.get_node_or_null("AerialGear")
	if g == null:
		ok("the open world has its aerial gear", false)
		get_tree().quit(1)
		return
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	await ticks(20)
	for part: Array in [["keys", _check_keys], ["drone", _check_drone], ["tags", _check_tags], ["harm", _check_harm], ["chute", _check_chute], ["bail", _check_bail], ["deploy", _check_deploy], ["stuck", _check_stuck], ["friends", _check_friends]]:
		if _part(part[0]):
			await tidy()
			# A script error ends a part early, and nothing else would say so.
			ok("part %s ran to its end" % part[0], await part[1].call() == true)
	await tidy()
	print("%s  qa_aerial_gear fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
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


func tidy() -> void:
	for action in ["jump", "crouch", "move_forward", "move_back", "move_left", "move_right", "interact"]:
		Input.action_release(action)
	clear_all()
	for zombie: Node in p._zombies.values():
		p._retire(zombie)
	p._zombies.clear()
	for squad in p.get_node("Raiders").squads:
		p.get_node("Raiders")._put_away(squad)
		squad.roles.clear()
		squad.rest = 9999.0
	if is_instance_valid(g.drone):
		g._pack()
	for flare: Node in p.find_children("*", "Node3D", false, false):
		if flare is Flare:
			flare.free()  # It burns on, and is heard before anything else.
	g.tags.clear()
	g.battery = 1.0
	g.chassis = Drone.HEALTH
	g.broken = false
	g.parachute.steer_override = Vector2.INF
	p.player.health = 100.0
	p.player.armor = 0.0
	put(town(OPEN.x, OPEN.y))
	face(Vector3.BACK)
	await until(p.player.is_on_floor, 2.0)
	await ticks(4)
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	await ticks(3)
	key(code, false)
	await ticks(3)


func press(action: String) -> void:
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)


func launch() -> Drone:
	g.deploy()
	await until(func() -> bool: return g.drone and g.drone.phase == Drone.Phase.FLYING, 2.0)
	return g.drone


## High over the street, where nothing is in the way.
func lift(metres: float) -> void:
	g.drone.global_position = p.player.global_position + Vector3.UP * metres
	g.drone.velocity = Vector3.ZERO


func buzz() -> WorldStimuli.Stimulus:
	for noise in WorldStimuli._sounds:
		if g.drone and noise.source == g.drone.get_instance_id() and noise.until > WorldStimuli.now():
			return noise
	return null


func infected(at: Vector3) -> Zombie:
	next_id += 1
	p._packs[0].left += 1
	return p._make_zombie(next_id, at, false, 0, false, 0)


func aim_at(at: Vector3) -> void:
	for i in 3:
		var way := (at - g.drone.camera.global_position).normalized()
		g.drone.look_yaw = atan2(-way.x, -way.z)
		g.drone.look_pitch = asin(way.y)
		g.drone._point()


func _check_keys() -> bool:
	var kit = p.field_kit
	kit.flare_wait = 0.0
	p.player.equip_weapon("m4")
	var gun: String = p.player.weapon
	await tap(KEY_X)
	ok("a tap on X throws the drone up", g.piloting(), g.drone)
	ok("and no flare", kit.flare_wait == 0.0)
	await until(func() -> bool: return g.drone.phase == Drone.Phase.FLYING, 2.0)
	ok("the view is the drone's, with its HUD", get_viewport().get_camera_3d() == g.drone.camera and g.recon.visible)
	ok("the weapon is away and the player waits", p.player.weapon == "" and p.player.chat_controls_locked)
	var stood: Vector3 = p.player.global_position
	Input.action_press("move_forward")
	await ticks(40)
	Input.action_release("move_forward")
	ok("the flying keys move the drone and not the player", stood.distance_to(p.player.global_position) < 0.05 and g.drone.velocity.length() > 5.0, g.drone.velocity.length())
	key(KEY_X, true)
	await ticks(2)
	key(KEY_X, false)
	ok("X calls it back and the player has their view and gun again", not g.piloting() and get_viewport().get_camera_3d() == p.player.camera_rig.camera and p.player.weapon == gun and not p.player.chat_controls_locked, p.player.weapon)
	ok("it flies back into the pack", await until(func() -> bool: return g.drone == null, 12.0))
	await ticks(3)
	ok("nothing of it is left behind", get_tree().get_nodes_in_group("recon_drones").is_empty() and not g._handset.visible and not g.recon.visible)
	var wheel: CanvasLayer = p.hud.wheel
	key(KEY_X, true)
	ok("holding X brings the gadget wheel up", await until(func() -> bool: return wheel.visible, 1.0) and wheel.is_open)
	wheel.at = wheel.items.find("flare")
	key(KEY_X, false)
	await until(func() -> bool: return kit.flare_wait > 0.0, 1.5)  # The arm swings first.
	ok("letting go throws the flare that was chosen, and sends up no drone", not wheel.visible and not wheel.is_open and kit.flare_wait > 0.0 and g.drone == null)
	key(KEY_X, true)
	await until(func() -> bool: return wheel.visible, 1.0)
	key(KEY_X, false)
	await ticks(3)
	ok("letting go with nothing chosen does nothing", not wheel.visible and g.drone == null)
	Boot.map_open = true
	await tap(KEY_X)
	Boot.map_open = false
	ok("X does nothing with the map open", g.drone == null)
	return true


## The view, the keys and the gun are the player's own again.
func on_foot(gun: String) -> bool:
	var rig: Node3D = p.player.camera_rig
	return not g.piloting() and get_viewport().get_camera_3d() == rig.camera and rig.camera.global_transform.is_finite() \
			and rig.visible and rig.is_processing() and rig.is_physics_processing() \
			and p.player.weapon == gun and not p.player.chat_controls_locked and not g.recon.visible and not g._handset.visible


## From the tap on X to back in the pack, from both views, without one error.
func _check_deploy() -> bool:
	var errors := Errors.new()
	OS.add_logger(errors)
	var rig: Node3D = p.player.camera_rig
	var was_first: bool = rig.first_person
	p.player.equip_weapon("m4")
	var gun: String = p.player.weapon
	for first: bool in [false, true]:
		var view := "first person" if first else "third person"
		rig.set_first_person(first)
		await ticks(5)
		await tap(KEY_X)
		ok("%s: X deploys the drone" % view, g.piloting() and p.player.weapon == "")
		await until(func() -> bool: return g.drone.phase == Drone.Phase.FLYING, 2.0)
		var eye: Camera3D = g.drone.camera
		var from: Vector3 = g.drone.global_position
		var sound := true
		for action in ["jump", "move_forward", "move_right"]:
			Input.action_press(action)
			for i in 30:
				await get_tree().physics_frame
				sound = sound and get_viewport().get_camera_3d() == eye and eye.is_current() and eye.global_transform.is_finite() \
						and is_finite(eye.fov) and g.drone.velocity.is_finite()
			Input.action_release(action)
		ok("%s: its camera is current and finite all the way" % view, sound and from.distance_to(g.drone.global_position) > 3.0, g.drone.global_position - from)
		await tap(KEY_X)
		ok("%s: recalled, the view and the gun are back" % view, on_foot(gun), p.player.weapon)
		ok("%s: it is stowed" % view, await until(func() -> bool: return g.drone == null, 12.0))
		await ticks(3)
		ok("%s: and all is still as it was" % view, on_foot(gun) and not is_instance_valid(eye) and get_tree().get_nodes_in_group("recon_drones").is_empty())
	rig.set_first_person(was_first)
	OS.remove_logger(errors)
	ok("no errors from deploying to stowing", errors.lines.is_empty(), errors.lines.slice(0, 3))
	return true


## What used to leave the player without a view or without their keys.
func _check_stuck() -> bool:
	var errors := Errors.new()
	OS.add_logger(errors)
	p.player.equip_weapon("m4")
	var gun: String = p.player.weapon
	await launch()
	g.drone.queue_free()
	await ticks(3)
	ok("a drone that something else frees gives the controls back", on_foot(gun), [p.player.chat_controls_locked, p.player.weapon])
	await launch()
	g.drone.velocity = Vector3(NAN, 0.0, 0.0)
	await ticks(3)
	ok("one that is nowhere is back in the pack", g.drone == null and on_foot(gun))
	# A squad mate of the infected without their numbers, near someone who is low.
	var raider: Node3D = p.get_node("Raiders")._make(4 * 9200, 1, 0, p.player.global_position + Vector3(0, 0.1, 9), 0.0, true)
	ok("a raider has no awareness to show", Awareness.of(raider) == Awareness.State.UNAWARE)
	var near := infected(p.player.global_position + Vector3(6, 0.1, 6))
	near.set_physics_process(false)
	near._chasing = true
	ok("and an infected still has", Awareness.of(near) == Awareness.State.ALERTED)
	near._chasing = false
	near._lure_left = 2.0
	ok("also when it follows a noise", Awareness.of(near) == Awareness.State.INVESTIGATING)
	p._retire(near)
	p._zombies.clear()
	p._packs[0].left -= 1  # Or its pack would send another in its place.
	# Not seen yet, so there is nowhere to aim.
	raider.target = p.player
	raider._move(1.0 / 60.0)
	ok("a raider who has not seen its target aims at no place", is_finite(raider.pitch), raider.pitch)
	p.get_node("Raiders").raiders.erase(raider)
	raider.queue_free()
	# X let go in a seat, with the drone still on its way home.
	var craft: Node3D = p.aircraft.helicopters.values()[0]
	put(p.zone.to_local(craft.global_position) + Vector3(2.2, 0.3, 0))
	await until(p.player.is_on_floor, 2.0)
	await launch()
	lift(60.0)
	g.recall()
	key(KEY_X, true)
	await ticks(2)
	ok("gets into a seat with X held", craft.board(p.player) and g.drone != null)
	var seat := get_viewport().get_camera_3d()
	key(KEY_X, false)
	await ticks(5)
	ok("letting go of it does not take the view from the seat", not g.piloting() and get_viewport().get_camera_3d() == seat and seat != p.player.camera_rig.camera)
	ok("and out again", craft.leave_seat(p.player))
	await ticks(5)
	ok("on foot with view and gun", on_foot(gun), p.player.weapon)
	# Put away in the middle of coming home, with a step still to go.
	await launch()
	g.recall()
	g._pack()
	await ticks(3)
	ok("put away early it does not come home twice", g.drone == null and on_foot(gun))
	OS.remove_logger(errors)
	ok("no errors in any of that", errors.lines.is_empty(), errors.lines.slice(0, 3))
	return true


func _check_drone() -> bool:
	var d := await launch()
	ok("four props and lit lamps", d.model.props.size() == 4 and d.model.green.emission_energy_multiplier > GLOW and d.model.red.emission_energy_multiplier > GLOW and d.model.lens.emission_energy_multiplier > GLOW)
	var turned: float = d.model.props[0].rotation.y
	for i in 3:
		await get_tree().process_frame
	ok("the props spin", d.model.spin_rate > 10.0 and not is_equal_approx(turned, d.model.props[0].rotation.y), d.model.spin_rate)
	lift(30.0)
	d.look_yaw = 0.0
	# Each key on its own, and where that takes it.
	for row: Array in [["move_forward", Vector3.FORWARD], ["move_back", Vector3.BACK], ["move_left", Vector3.LEFT], ["move_right", Vector3.RIGHT], ["jump", Vector3.UP], ["crouch", Vector3.DOWN]]:
		lift(30.0)
		var from := d.global_position
		Input.action_press(row[0])
		await ticks(45)
		Input.action_release(row[0])
		var gone := d.global_position - from
		ok("%s moves it that way" % row[0], gone.dot(row[1]) > 2.5 and (gone - row[1] * gone.dot(row[1])).length() < 0.6, gone)
	var yaw := d.look_yaw
	var tilt := d.look_pitch
	var mouse := InputEventMouseMotion.new()
	mouse.screen_relative = Vector2(120, 80)
	mouse.relative = mouse.screen_relative
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()
	await ticks(2)
	ok("the mouse turns and tilts the gimbal", d.look_yaw < yaw - 0.1 and d.look_pitch < tilt - 0.1, [d.look_yaw - yaw, d.look_pitch - tilt])
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	Input.parse_input_event(wheel)
	Input.flush_buffered_events()
	await ticks(2)
	ok("the wheel zooms in", d.zoom > 1.2 and d.magnification() == d.zoom, d.zoom)
	Input.action_press("weapon_aim")
	await ticks(2)
	ok("holding aim zooms further", d.magnification() >= Drone.PEEK)
	Input.action_release("weapon_aim")
	# Noise.
	lift(40.0)
	WorldStimuli._sounds.clear()
	WorldStimuli._lures.clear()
	await ticks(40)
	ok("nobody hears it from up high", buzz() == null, d.above_ground)
	lift(4.0)
	await ticks(40)
	var noise := buzz()
	ok("low down it is heard", noise != null and noise.kind == WorldStimuli.Kind.HUM and noise.radius >= Drone.BUZZ_RADIUS.y, d.above_ground)
	var near := infected(p.player.global_position + Vector3(6, 0.1, 6))
	var ear := WorldStimuli.strongest(near.global_position)
	ok("and that is what an infected under it hears", ear != null and ear.source == d.get_instance_id(), [ear.kind, ear.radius, ear.position.distance_to(near.global_position), instance_from_id(ear.source)] if ear else [])
	p._retire(near)  # Or it would have the pilot before the flight is over.
	p._zombies.clear()
	# Battery.
	lift(40.0)
	d.battery = 1.0
	var start := d.battery
	await ticks(180)
	ok("the battery lasts 90 seconds", absf((start - d.battery) * 90.0 - 3.0) < 0.1 and Drone.FLIGHT_TIME == 90.0, (start - d.battery) * 90.0)
	# Range.
	d.global_position = p.player.global_position + Vector3(0, 40, 130)
	await ticks(2)
	ok("a clean picture at 136 m", not d.is_weak() and d.signal_left() == 1.0 and g.piloting(), d.range_out())
	d.global_position = p.player.global_position + Vector3(0, 40, 160)
	for i in 4:
		await get_tree().process_frame
	ok("static and a warning past 145 m", d.is_weak() and g.recon._snow.visible and "SIGNAL" in g.recon.warning() and g.piloting(), g.recon.warning())
	ok("the ground out there is asked for", g.solid_spots().size() == 1)
	d.global_position = p.player.global_position + Vector3(0, 40, 170)
	d.look_yaw = PI
	Input.action_press("move_forward")
	var furthest := [0.0]
	var broke := await until(func() -> bool:
		furthest[0] = maxf(furthest[0], d.range_out())
		return d.phase == Drone.Phase.RETURNING, 3.0)
	Input.action_release("move_forward")
	ok("flown past 180 m it turns back by itself", broke and furthest[0] < 181.0 and not g.piloting(), furthest[0])
	ok("and says why", "SIGNAL LOST" in g.hud.note, g.hud.note)
	ok("it comes all the way home", await until(func() -> bool: return g.drone == null, 17.0))
	d = await launch()
	lift(20.0)
	d.battery = 0.01
	ok("a spent battery sends it home", await until(func() -> bool: return d.phase == Drone.Phase.RETURNING, 2.0) and not g.piloting() and "BATTERY" in g.hud.note, g.hud.note)
	ok("and into the pack", await until(func() -> bool: return g.drone == null, 12.0))
	ok("it will not go up again empty", not g.deploy() and g.drone == null, g.battery)
	var low := g.battery
	await ticks(180)
	ok("it charges in the pack", absf((g.battery - low) * Gear.RECHARGE - 3.0) < 0.1, g.battery)
	return true


func _check_tags() -> bool:
	var target := infected(p.player.global_position + Vector3(0, 0.1, 16))
	target.set_physics_process(false)
	var d := await launch()
	lift(9.0)
	await ticks(2)
	d.look_pitch = 0.5
	d._point()
	ok("the empty sky has nothing to tag", g.spot_and_tag().is_empty() and g.tags.is_empty())
	aim_at(target.aim_center())
	await tap(KEY_F)
	ok("F tags the infected in the middle of the picture", g.tags.size() == 1 and g.tags[0]["node"] == target and g.tags[0]["kind"] == "zombie", g.tags)
	ok("and does not work the flashlight", not p.field_kit.on)
	ok("for twelve seconds", Gear.TAG_FOR == 12.0 and g.tags[0]["left"] > 11.5, g.tags[0]["left"])
	target.global_position += Vector3(2, 0, 0)
	await ticks(2)
	ok("the mark goes along", (g.tags[0]["at"] as Vector3).distance_to(target.aim_center()) < 0.1)
	var before: Vector3 = d.global_position + p._frame
	p._shift_world(Vector3(100, 0, 0))
	p._shift_world(Vector3(-100, 0, 0))
	ok("moving the world's origin loses neither", before.distance_to(d.global_position + p._frame) < 0.01 and (g.tags[0]["at"] as Vector3).distance_to(target.aim_center()) < 0.1)
	await ticks(int(60 * 10.8))
	ok("it is still there after 11 s", g.tags.size() == 1, g.tags[0]["left"] if g.tags.size() else 0)
	await ticks(75)
	ok("and gone after 12", g.tags.is_empty())
	d.battery = 1.0
	# The other kinds, each from close by.
	var car: Node3D = p.buggies.values()[0]
	var heli: Node3D = p.aircraft.helicopters.values()[0]
	var crate: Node3D = p.loot.crates[0]
	var raiders := p.get_node("Raiders")
	var raider: Node3D = raiders._make(4 * 9000, 1, 0, p.player.global_position + Vector3(4, 0.1, 14), 0.0, true)
	await ticks(2)
	for row: Array in [[raider, "raider"], [car, "vehicle"], [heli, "vehicle"], [crate, "loot"]]:
		var body: Node3D = row[0]
		body.visible = true
		var middle := Gear._middle_of(body, row[1])
		var got := {}
		for way: Vector3 in [Vector3(0, 7, 5), Vector3(5, 7, 0), Vector3(-5, 7, 0), Vector3(0, 7, -5), Vector3(0.2, 8, 0)]:
			d.global_position = middle + way
			aim_at(middle)
			got = g.spot_and_tag()
			if got.get("node") == body:
				break
		ok("tags a %s: %s" % [row[1], body.get_script().resource_path.get_file()], got.get("node") == body and got.get("kind") == row[1] and got.get("left") == 12.0, got.get("title"))
	raider.queue_free()
	return true


func _check_harm() -> bool:
	var d := await launch()
	lift(6.0)
	await ticks(2)
	var hits: float = d.health
	# A real bullet's ray, from beside it.
	var from := d.global_position + Vector3(6, 0, 0)
	p.player.global_position.x += 6.0
	var hit: Dictionary = p.player._world_hit(from, Vector3.LEFT, 20.0)
	ok("a bullet's ray meets it", hit.get("collider") == d, hit.get("collider"))
	ok("and takes some of it", p.player._strike_breakable(hit, Vector3.LEFT, 1.0, &"shot") and is_equal_approx(d.health, hits - 1.0), d.health)
	lift(10.0)
	d.global_position.z += 12.0
	await ticks(3)
	var m := p.get_node("Raiders")
	var raider: Node3D = m._make(4 * 9100, 1, 0, d.global_position + Vector3(0, -9.5, 8), 0.0, false)
	m._threats_at = -1.0
	ok("raiders see a low drone as a threat", d in m.threats())
	raider._take_on(d)
	hits = d.health
	ok("and can shoot it down", await until(func() -> bool: return not is_instance_valid(d) or d.health < hits, 8.0), d.health if is_instance_valid(d) else 0)
	raider.queue_free()
	if g.drone:
		d.global_position = p.player.global_position + Vector3.UP * 60.0
		await ticks(2)
		m._threats_at = -1.0
		ok("up high it is left alone", d not in m.threats())
		p._zombies.clear()
		p.player.rocket_exploded(d.global_position, 6.0, 5.0)
	await ticks(2)
	ok("a rocket wrecks it", g.drone == null and g.broken and not g.piloting())
	ok("the view and the controls are back", get_viewport().get_camera_3d() == p.player.camera_rig.camera and not p.player.chat_controls_locked)
	p.trading.scrap = 10
	g.press_drone()
	ok("without the Scrap it stays broken", g.broken and g.drone == null and p.trading.scrap == 10, g.hud.note)
	p.trading.scrap = 100
	g.press_drone()
	ok("X rebuilds it for Scrap", not g.broken and g.chassis == Drone.HEALTH and p.trading.scrap == 100 - Gear.rebuild_cost(), p.trading.scrap)
	g.press_drone()
	ok("and it flies again", g.piloting() and g.drone.health == Drone.HEALTH)
	p.player.take_damage(5.0)
	await ticks(2)
	ok("its pilot is told when they are hurt", g.recon.warning() == "YOU ARE UNDER ATTACK", g.recon.warning())
	p.player.take_damage(500.0)
	await ticks(2)
	ok("and going down ends the flight", not g.piloting() and p.player.dying and not p.player.chat_controls_locked)
	p.player.revive(100.0)
	return true


## Off into the air over the street, as if off a tower.
func drop(metres: float, push := Vector3.ZERO) -> void:
	p.player.global_position += Vector3.UP * metres
	p.player.velocity = push
	await ticks(16)


func _check_chute() -> bool:
	var c: Chute = g.parachute
	var who: CharacterBody3D = p.player
	await press("jump")
	await ticks(20)
	ok("an ordinary jump offers nothing", c.prompt() == "" and not c.is_open)
	await until(who.is_on_floor, 2.0)
	await drop(5.0)
	ok("nor does a 5 m drop", c.prompt() == "", c.height)
	await until(who.is_on_floor, 2.0)
	who.equip_weapon("m4")
	await drop(45.0)
	for i in 3:
		await get_tree().process_frame
	ok("the prompt is shown on a long fall", c.prompt() == "[Space] Deploy Parachute" and g.hud.prompt == c.prompt(), g.hud.prompt)
	await until(func() -> bool: return who.velocity.y < -14.0, 2.0)
	var fast: float = who.velocity.y
	await press("jump")
	ok("jump opens it", c.is_open and who.traversal == c and who.weapon == "", c.is_open)
	await ticks(60)
	ok("it slows the fall to a glide", who.velocity.y > -Chute.GLIDE.y - 0.4 and who.velocity.y < -2.0 and fast < -14.0, [fast, who.velocity.y])
	for i in 2:
		await get_tree().process_frame
	ok("canopy, lines and harness are drawn", c._canopy.is_visible_in_tree() and c._canopy.lines.is_visible_in_tree() and c._harness.visible == who.humanoid.visible and c.fill == 1.0)
	# Real keys for the steering, one way and then the other.
	for row: Array in [["move_right", -1.0], ["move_left", 1.0]]:
		var was := c.heading
		Input.action_press(row[0])
		await ticks(45)
		Input.action_release(row[0])
		var turned := was.signed_angle_to(c.heading, Vector3.UP)
		ok("%s turns and banks it" % row[0], turned * row[1] > 0.5 and -c.bank * row[1] > 0.25, [turned, c.bank])
	who.global_position.y += 60.0
	await ticks(60)
	var glide := who.velocity
	Input.action_press("move_forward")
	await ticks(90)
	Input.action_release("move_forward")
	ok("forward dives: faster and steeper", who.velocity.y < glide.y - 3.0 and Vector2(who.velocity.x, who.velocity.z).length() > 12.0 and c.pitch < -0.2, who.velocity)
	Input.action_press("move_back")
	await ticks(75)
	ok("back flares: slower and flatter", who.velocity.y > -2.6 and Vector2(who.velocity.x, who.velocity.z).length() < 6.0 and c.pitch > 0.2, who.velocity)
	await ticks(200)
	ok("held too long it stops flying", who.velocity.y < -4.0, who.velocity)
	Input.action_release("move_back")
	await ticks(60)
	# Cut away, and open it again.
	await press("crouch")
	ok("crouch cuts it away", not c.is_open and who.traversal == null and who.weapon == "m4")
	await ticks(30)
	ok("and the fall goes on", who.velocity.y < -8.0, who.velocity.y)
	ok("after a moment it can be opened again", await until(c.can_open, 3.0) and c.open())
	put(town(OPEN.x, OPEN.y))
	who.global_position += Vector3.UP * 14.0
	face(Vector3.BACK)
	c.heading = Vector3.BACK
	p.survival.fall_left = 0.0
	var hp: float = who.health
	var slowest := [0.0]
	var down := await until(func() -> bool:
		if c.is_open:
			slowest[0] = who.velocity.y
		return not c.is_open, 12.0)
	ok("it lands by itself", down and await until(who.is_on_floor, 0.5), slowest[0])
	ok("softly", slowest[0] > -3.2, slowest[0])
	ok("with no fall damage and no limp", who.health == hp and p.survival.fall_left == 0.0, [who.health, p.survival.fall_left])
	ok("the gun is back and nothing holds the player", who.weapon == "m4" and who.traversal == null)
	await until(func() -> bool: return not c._canopy.visible, 2.0)
	ok("the canopy is packed", not c._canopy.visible and not c._harness.visible and is_zero_approx(who.humanoid.rotation.z))
	var stood: Vector3 = who.global_position
	Input.action_press("move_forward")
	await ticks(40)
	Input.action_release("move_forward")
	ok("they walk on at once", stood.distance_to(who.global_position) > 1.0, stood.distance_to(who.global_position))
	# The lowest and latest it can be opened after 12 m, and the same fall without it.
	await tidy()
	await until(func() -> bool: return c._repack <= 0.0, 3.0)
	p.survival.fall_left = 0.0
	await drop(12.0)
	ok("12 m up is enough for it", c.open())
	await until(func() -> bool: return not c.is_open, 8.0)
	await ticks(5)
	ok("and that landing does no harm", p.survival.fall_left == 0.0 and who.is_on_floor(), p.survival.fall_left)
	await drop(14.0)
	await until(who.is_on_floor, 3.0)
	await ticks(2)
	ok("without it, the same fall hurts", p.survival.fall_left > 0.0, p.survival.fall_left)
	return true


func _check_bail() -> bool:
	var who: CharacterBody3D = p.player
	var craft: Node3D = p.aircraft.helicopters.values()[0]
	put(p.zone.to_local(craft.global_position) + Vector3(2.2, 0.3, 0))
	await ticks(10)
	ok("gets into the helicopter", craft.board(who), craft)
	await ticks(5)
	craft.move_to(craft.global_position + Vector3.UP * 60.0)
	await ticks(5)
	for i in 3:
		await get_tree().process_frame
	ok("in the air it offers a way out", "Bail Out" in g.hud.prompt, [g.hud.prompt, craft.altitude])
	await tap(KEY_X)
	ok("X throws no drone from a seat", g.drone == null)
	Input.action_press("interact")
	await until(func() -> bool: return p.aircraft.flown() == null, 2.0)
	Input.action_release("interact")
	await ticks(3)
	ok("holding the use key jumps out", p.aircraft.flown() == null and who.is_physics_processing() and not who.match_controls_locked and not who.is_on_floor(), [p.aircraft.flown(), who.is_physics_processing(), who.match_controls_locked, who.is_on_floor()])
	ok("with room for the parachute", await until(g.parachute.can_open, 2.0) and g.parachute.open(), g.parachute.height)
	await ticks(60)
	ok("which opens", g.parachute.is_open and who.velocity.y > -6.0, who.velocity)
	return true


## What a friend has in the air is what this player would be told of their own.
func _check_friends() -> bool:
	var told: Array[Dictionary] = []
	g.friends.tell = func(words: Dictionary) -> void: told.append(words.duplicate())
	await ticks(20)
	ok("with nothing in the air nothing is said", told.is_empty(), told.size())
	await launch()
	lift(20.0)
	await until(func() -> bool: return not told.is_empty(), 1.0)
	var drone_word: Dictionary = {} if told.is_empty() else told[-1]
	g._pack()
	await ticks(30)
	ok("a drone is told, and once that it is gone", drone_word.has("d") and told[-1].get("sure") == true and told.filter(func(words: Dictionary) -> bool: return words.has("sure")).size() == 1, told.size())
	told.clear()
	await drop(60.0)
	await until(func() -> bool: return p.player.velocity.y < -14.0, 2.0)
	await press("jump")
	await ticks(50)
	var chute_word: Dictionary = {} if told.is_empty() else told[-1]
	ok("so is a parachute", chute_word.has("c") and chute_word["c"][0] > 0.9, chute_word)
	g.parachute.cut_away()
	await tidy()
	g.friends.tell = g.friends._tell_friends
	var friend: Node3D = p._remote_for(77)
	var at: Vector3 = p.player.global_position + Vector3(4, 12, -6)
	friend.global_position = at
	friend.push_state({"p": WorldNet.pack_vec3(at + p._frame), "q": [0, 0, 0, 1], "fl": false})
	await ticks(4)
	var say := func(words: Dictionary) -> void:
		var copy := words.duplicate()
		copy["t"] = Gear.FriendsAir.Shared.OP
		Net.message.emit(77, copy)
	drone_word["c"] = chute_word.get("c")
	say.call(drone_word)
	await ticks(10)
	for i in 3:
		await get_tree().process_frame
	var row: Dictionary = g.friends._seen.get(77, {})
	ok("a friend hangs from a canopy and flies a drone here", g.friends.count_of(77) == 2 and row["canopy"].is_visible_in_tree() and row["harness"].visible)
	if g.friends.count_of(77) == 2:
		ok("over their shoulders", row["canopy"].global_position.distance_to(friend.global_position + Vector3.UP * Chute.HANG) < 0.05 and row["canopy"].global_basis.y.y > 0.5)
		var hand: Vector3 = friend.humanoid._dst.global_transform * friend.humanoid._dst.get_bone_global_pose(friend.humanoid._dst.find_bone("hand_l")).origin
		ok("with a hand on a riser", hand.y > friend.global_position.y + 1.5, hand - friend.global_position)
		ok("the drone is where they fly it", row["drone"].global_position.distance_to(WorldNet.vec3(drone_word["d"]) - p._frame) < 0.1, row["drone"].global_position)
		ok("and the infected and raiders here take no notice of it", not row["drone"].is_in_group(&"recon_drones"))
	say.call({"c": ["a", 1, {}], "d": [NAN, 0, 0, 0, 0]})
	await ticks(4)
	ok("nonsense ends it", g.friends.count_of(77) == 0)
	say.call(drone_word)
	ok("what was under way before the last word does not bring it back", g.friends.count_of(77) == 0)
	OS.delay_msec(450)  # By the real clock, which a test outruns.
	say.call(drone_word)
	ok("but a new one is shown", g.friends.count_of(77) == 2)
	p.remotes.erase(77)
	friend.queue_free()
	await ticks(10)
	ok("and goes when they leave", g.friends.count_of(77) == 0)
	return true
