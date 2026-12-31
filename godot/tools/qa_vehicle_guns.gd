extends "res://tools/qa_lift.gd"
## The guns on the pickup and the buggy: standing up to them, shooting, a new belt, getting down, and
## a second player at one while this one drives.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_vehicle_guns.tscn -- --no-signin
## On a display it takes pictures too: xvfb-run -a godot ... -- --no-signin --out=DIR

var car: Node3D
var which: Array[String] = ["town_hub", "harbor_yard"]  # A pickup and a buggy. --only=ID for one.


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
		elif word.begins_with("--only="):
			which.assign([word.trim_prefix("--only=")])
	Career.use_qa_account("qa_vehicle_guns")
	Boot.player_skin = "drift"
	RenderingServer.render_loop_enabled = false  # Needs --fixed-fps. Only the pictures are drawn.
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	add_child(eye)
	eye.fov = 50
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(30)
	p._remote_for(MATE).apply_look({"skin": "pace"})
	p.zone.atmosphere.set_time_of_day(11.0)
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	for id: String in which:
		car = p.buggies[id]
		mate_words = {}
		put(p.zone.to_local(car.global_transform * Vector3(2.4, 0.4, 0.2)))
		mate_at = here() + Vector3(4, 0, 0)
		await ticks(120)
		await _alone(id)
		await _with_mate(id)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _alone(id: String) -> void:
	var truck: bool = car.vehicle_class == "pickup_truck"
	var mount: Node3D = car.model.mount
	p.player.equip_weapon("m4")
	await ticks(5)
	if truck:
		put(p.zone.to_local(car.global_transform * Vector3(2.0, 0.4, 1.5)))
		await ticks(20)
		turn_to(car.global_transform * Vector3(0.9, 1.2, 1.5))
		await ticks(30)
		ok("over the side of the bed the key is for the gun", car.seat_in_reach(p.player) == car.GUN, car.seat_in_reach(p.player))
		ok("which takes them up", car.enter_seat(p.player, car.GUN) and car.gunner() == p.player)
	else:
		ok("in at the wheel", car.enter_seat(p.player, 0))
		await ticks(30)
		await key(KEY_3)
		ok("3 goes to the gun from there", car.gunner() == p.player and car.local_seat() == 1)
	await ticks(40)
	ok(id + ": their own gun is away", p.player.weapon == "" and p.player.gun_post == mount, p.player.weapon)
	var feet: Vector3 = car.global_transform.affine_inverse() * p.player.global_position
	ok("they stand at it", absf(feet.y - float(mount.gun["floor"])) < 0.12 and feet.z > (1.2 if truck else 0.2), feet)
	await shoot(id + "_first")
	car.view._look(1.2, -0.1)
	await ticks(4)
	await shoot(id + "_first_left")
	ok("the gun goes where they look", absf(mount.yaw - 1.2) < 0.05, mount.yaw)
	var barrel: Vector3 = -mount.cradle.global_basis.z
	ok("and along the view", barrel.angle_to(-car.view.camera.global_basis.z) < 0.05, barrel.angle_to(-car.view.camera.global_basis.z))
	car.view._look(-1.2, -9.0)
	await ticks(4)
	ok("over the hood it does not dip into the cab", mount.pitch >= float(mount.gun["low"][0]) - 0.01, mount.pitch)
	car.view._look(0.0, 0.1)
	var rounds: Dictionary = mount.bag()
	var had := int(rounds["mag"])
	var hurt: float = car.health
	Input.action_press("attack")
	await ticks(240)
	await shoot(id + "_fire_first")
	Input.action_release("attack")
	var gone := had - int(rounds["mag"])
	ok("it fires at its own rate", absf(gone - float(mount.gun["rpm"]) / 60.0 * 4.0) <= 2.0, gone)
	ok("not into its own vehicle", is_equal_approx(car.health, hurt), [hurt, car.health])
	# One zombie in the way.
	var there: Vector3 = car.global_transform * Vector3(6.0, 0.3, 3.0)
	var prey: Node3D = p._make_zombie(990001, there, false, 0, false, 0)
	if prey:
		await ticks(10)
		var strong: float = prey.health
		for i in 24:
			if not is_instance_valid(prey) or prey.dead:
				break
			var spot: Vector3 = (car.model.global_transform * car.model.hub.transform).affine_inverse() * prey.aim_center() - mount.eye().origin
			car.view._yaw = atan2(-spot.x, -spot.z)
			car.view._pitch = atan2(spot.y, Vector2(spot.x, spot.z).length())
			if i == 4:
				Input.action_press("attack")
			await ticks(1)
		Input.action_release("attack")
		ok("and hits what it points at", not is_instance_valid(prey) or prey.dead or prey.health < strong, strong)
		await ticks(5)
		clear_all()
	await tap("reload")
	await ticks(int(float(mount.gun["reload"]) * 24.0))
	ok("a new belt takes a while", mount.reloading > 0.0)
	await shoot(id + "_belt")
	await ticks(int(float(mount.gun["reload"]) * 40.0))
	ok("and is full", int(rounds["mag"]) == int(mount.gun["belt"]) and int(rounds["reserve"]) < int(mount.gun["spare"]), rounds)
	car.view.toggle_view()
	await ticks(60)
	await shoot(id + "_third")
	ok("their body shows from behind", p.player.humanoid.visible and p.player.humanoid.global_position.distance_to(p.player.global_position) < 0.1, [p.player.humanoid.visible, p.player.humanoid.position])
	Input.action_press("attack")
	await ticks(12)
	await shoot(id + "_fire_third")
	Input.action_release("attack")
	car.view._look(2.2, 0.0)
	await ticks(20)
	await around(id + "_side", Vector3(3.4, 2.6, 2.2))
	await around(id + "_ahead", Vector3(-2.6, 2.4, -3.2))
	car.view.toggle_view()
	await key(KEY_2)
	ok("2 sits down with their own gun again", car.gunner() == null and car.local_seat() == 1 and p.player.weapon == "m4" and p.player.gun_post == null, p.player.weapon)
	p.player.equip_weapon("glock")
	await ticks(5)
	ok("they change to another", p.player.weapon == "glock", p.player.weapon)
	await key(KEY_3)
	ok("3 stands up", car.gunner() == p.player)
	await key(KEY_2)
	ok("and the gun they changed to comes back", p.player.weapon == "glock", p.player.weapon)
	await key(KEY_3)
	await key(KEY_1)
	ok("1 goes to the wheel", car.local_seat() == 0 and car.gunner() == null and p.player.gun_post == null)
	await key(KEY_3)
	await ticks(30)
	ok("getting out from the gun", car.exit_vehicle(p.player) and p.player.gun_post == null and car.gunner() == null)
	await ticks(10)
	ok("gives the own gun back", p.player.weapon == "glock" and p.player.is_physics_processing(), p.player.weapon)
	await ticks(20)


func _with_mate(id: String) -> void:
	var mount: Node3D = car.model.mount
	var friend: Node3D = p.remotes[MATE]
	car.enter_seat(p.player, 0)
	mate_words = {"w": ""}
	await ticks(20)
	car._take(friend, 1, MATE)
	await ticks(20)
	ok(id + ": a second player rides", car.gunner() == null)
	mate_words = {"w": "", "mg": [-2.0, 0.1, 0.0]}
	await ticks(60)
	ok("they stand at the gun when their game says so", car.gunner() == friend and absf(mount.yaw + 2.0) < 0.05, mount.yaw)
	ok("nobody else can take it", not car.man_gun(p.player))
	var hand: Vector3 = friend.humanoid._bone_pos("hand_r")
	ok("with their hands on it", hand.distance_to(mount.limbs()[0][3]) < 0.08, hand.distance_to(mount.limbs()[0][3]))
	friend._queued_shots.append({"time": 0.0, "data": {"from": [0, 0, 0], "ends": [WorldNet.pack_vec3(car.global_position + Vector3(30, 2, 0) + p._frame)]}})
	await ticks(1)
	await around(id + "_mate_side", Vector3(-3.2, 2.6, 3.0))
	await around(id + "_mate_ahead", Vector3(3.0, 2.2, -3.6))
	ok("and their shots are drawn", friend._queued_shots.is_empty())
	car.view.toggle_view()
	car.engine = car.Engine_.ON
	Input.action_press("move_forward")
	await ticks(100)
	await shoot(id + "_drive")
	ok("they ride along", friend.global_position.distance_to(car.global_position) < 2.6 and car.speed > 3.0, [friend.global_position.distance_to(car.global_position), car.speed, car.engine, car.following, car.throttle, car.view.controls_free(), car.brake, car.autopilot])
	Input.action_release("move_forward")
	mate_words = {"w": "", "mg": ["x", 0, 0]}
	await ticks(10)
	ok("nonsense is not a gunner", car.gunner() == null)
	Input.action_press("jump")
	await ticks(150)
	Input.action_release("jump")
	car.exit_vehicle(friend)
	car.exit_vehicle(p.player)
	await ticks(20)


func key(code: Key) -> void:
	for down in [true, false]:
		var press := InputEventKey.new()
		press.physical_keycode = code
		press.keycode = code
		press.pressed = down
		Input.parse_input_event(press)
		Input.flush_buffered_events()
		await ticks(3)


func around(title: String, from: Vector3) -> void:
	var was := get_viewport().get_camera_3d()
	eye.look_at_from_position(car.global_transform * from, car.global_transform * Vector3(0, 1.7, 0.6))
	eye.current = true
	await shoot(title)
	was.current = true
	await get_tree().process_frame
