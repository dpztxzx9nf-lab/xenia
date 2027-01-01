extends "res://tools/qa_dog_ties.gd"
## Stills of what passes between a player and their dogs, for a person to look at. Needs a screen:
## godot --path godot --resolution 1280x720 res://tools/capture_dog_ties.tscn -- --no-signin --out=<folder> [--only=hand,belly,stick,chew,beside,over,cargo,card] [--breed=lab]

var _out := "user://"
var _breed := "lab"
var _eye := Camera3D.new()


func _ready() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--breed="):
			_breed = arg.trim_prefix("--breed=")
	RenderingServer.render_loop_enabled = false
	_clean_up()
	Climate.hold(1.4)  # A mild day, whatever the date.
	Career.use_qa_account("qa_wildlife_dogs")
	Save.path = FILES[0]
	TradeSave.path = FILES[1]
	Boot.camera_first_person = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	add_child(_eye)
	_eye.fov = 34
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.set_time_of_day(10.0)
	p.zone.atmosphere.snap()
	clear_all()
	w._loose = false
	for row in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if Places.field().slope_at(row["spot"].x, row["spot"].y) < 0.12:
			meadow = on_land(Vector3(row["spot"].x, 0, row["spot"].y))
			break
	await begin()
	p.zone.terrain.flush()
	p.zone.pois.flush()
	for i in 60:
		await both(1)
		OS.delay_msec(10)
	for what: String in ["hand", "belly", "stick", "chew", "beside", "over", "cargo", "card"]:
		if only == "" or what in only.split(","):
			await call("_shoot_" + what)
	_clean_up()
	get_tree().quit()


## From beside the two of them, or through the player's own eyes.
func shoot(title: String, at := Vector3.INF, from := Vector3(1.6, 0.9, 2.6)) -> void:
	if at.is_finite():
		_eye.global_position = p.zone.to_global(at + from)
		_eye.look_at(p.zone.to_global(at))
		_eye.make_current()
	else:
		p.player.camera_rig.camera.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("%s.png" % title))
	RenderingServer.render_loop_enabled = false
	print("WROTE ", title)


func eyes(first: bool) -> void:
	p.player.camera_rig.set_first_person(first)
	p.player.camera_rig.camera.make_current()  # What is aimed at is seen by whichever camera is on.
	await both(20)


func _pet_until(pose: int, limit := 9000) -> void:
	await _look_at_dog()
	Input.action_press("interact")
	var until := Time.get_ticks_msec() + limit
	while Time.get_ticks_msec() < until and w.companion.pose != pose:
		await both(1)
	await both(50)
	if w.companion.pose != pose:
		print("NOT YET ", [w.companion.pose, w.crew.hands.strokes, w.crew.hands.busy(), w.offered(), w.companion.bond, w.companion._uneasy])


func _middle() -> Vector3:
	return (w.here + w.companion.position) * 0.5 + Vector3.UP * 0.55


func _shoot_hand() -> void:
	for first: bool in [false, true]:
		var dog := await fresh(_breed, Vector3(1.2, 0, 0))
		dog.bond = 0.3
		live(1.0)
		await eyes(first)
		await _pet_until(Dog.Pose.LEAN)
		if first:
			await shoot("hand_eyes")
		else:
			await shoot("hand_side", _middle())
			await shoot("hand_back", _middle(), Vector3(-1.6, 1.0, -2.6))
			await shoot("hand_play")
		Input.action_release("interact")
		await both(20)


func _shoot_belly() -> void:
	for first: bool in [false, true]:
		var dog := await fresh(_breed, Vector3(1.2, 0, 0))
		dog.bond = 0.9
		live(1.0)
		await eyes(first)
		await _pet_until(Dog.Pose.BELLY)
		if first:
			await shoot("belly_eyes")
		else:
			await shoot("belly_side", _middle())
			await shoot("belly_top", _middle(), Vector3(0.4, 2.6, 1.6))
		Input.action_release("interact")
		await both(20)


func _shoot_stick() -> void:
	await eyes(false)
	var dog := await fresh(_breed, Vector3(3, 0, 1))
	live(1.0)
	w.crew.take_stick(dog)
	dog._take_up(&"bring_stick", 1.45)
	live(0.5)
	await shoot("stick_mouth", dog.position + Vector3.UP * 0.4, Vector3(1.2, 0.5, 1.6))
	live(15.0, func() -> bool: return w.crew.stick.by == null)
	live(1.5)
	await shoot("stick_waits", _middle())
	await turn_to(w.crew.stick.global_position)
	await both(6)
	await shoot("stick_play")


func _shoot_chew() -> void:
	await eyes(false)
	var dog := await fresh("husky", Vector3(3, 0, 1))
	live(1.0)
	w.crew.take_stick(dog)
	dog._take_up(&"chew", 1.45)
	live(5.0)
	await shoot("chew", dog.position + Vector3.UP * 0.3, Vector3(1.4, 0.8, 1.6))


func _shoot_beside() -> void:
	await eyes(false)
	await fresh(_breed)
	p.player.health = 30.0
	live(40.0, func() -> bool: return w.crew.warmth() > 0.0)
	live(4.0)
	await shoot("beside", _middle(), Vector3(2.4, 1.0, 2.0))
	await shoot("beside_low", w.companion.position + Vector3.UP * 0.3, Vector3(0.6, 0.6, -2.4))
	p.player.health = 100.0


func _shoot_over() -> void:
	await eyes(false)
	await fresh("shepherd")
	live(1.0)
	p.player.health = 12.0
	live(5.0)
	await shoot("over", _middle(), Vector3(2.4, 1.0, 2.4))
	p.player.health = 100.0


func _shoot_cargo() -> void:
	await eyes(false)
	var dog := await fresh(_breed)
	live(0.6)
	var Spill := preload("res://scripts/world_gen/loot_spill.gd")
	var at: Vector3 = p.zone.to_global(on_land(w.here + Vector3(12, 0, 0)))
	var thing: Node3D = Spill.put(p, ["hardware", 4], at + Vector3.UP * 0.3, at)
	thing.age = 5.0
	await both(3)
	w.crew.errands.send_to(&"fetch", thing, w.to_local(thing.global_position))
	live(12.0, func() -> bool: return dog.cargo == thing)
	live(0.6)
	await shoot("cargo", dog.position + Vector3.UP * 0.4, Vector3(1.0, 0.5, 1.6))


func _shoot_card() -> void:
	await eyes(false)
	var dog := await fresh(_breed)
	own("husky", Vector3(-2, 0, 1), 3)
	dog.skills[&"get"] = 0.7
	dog.skills[&"fetch"] = 0.35
	live(1.0)
	p.hud.kit._open_pack()
	await both(30)
	await shoot("card")
