extends Node
## Stills of fishing, from the bank to the card.
## godot --path godot --fixed-fps 60 --resolution 1280x720 res://tools/capture_fishing.tscn -- --no-signin --out=<folder> --what=river|eyes|big|shore|log [--dogs=lab,pointer]

const Fishing := preload("res://scripts/fishing/fishing.gd")
const Creel := preload("res://scripts/fishing/fish_creel.gd")
const Fight := preload("res://scripts/fishing/fish_fight.gd")
const Guest := preload("res://scripts/fishing/fish_guest.gd")
const Dog := preload("res://scripts/wildlife/companion_dog.gd")

var p: Node3D
var f: Fishing
var out := "user://"
var what := "river"
var _dogs: PackedStringArray = []
var _yaw := 0.0
var _pitch := -0.12
var _held := false  # The view is held still.


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--what="):
			what = arg.trim_prefix("--what=")
		elif arg.begins_with("--dogs="):
			_dogs = arg.trim_prefix("--dogs=").split(",")
	# Nothing is drawn between the stills, which is far quicker without a graphics card. It needs
	# --fixed-fps 60, and must go if fishing ever gets GPU particles.
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_fishing")
	Creel.path = "user://capture_fishing_%s.json" % what
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Creel.path))
	Boot.player_skin = "drift"
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	preload("res://scripts/field_gear/field_gear.gd").give(p, "fishing_rod", 1)  # Nobody starts with one.
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	f = p.fishing
	p.zone.atmosphere.set_time_of_day(16.0 if what != "shore" else 18.2)
	var field: WorldField = p.zone.field
	var z := 1500.0 if what != "big" else 2060.0
	var side := field.river_x(z) + 8.0
	var way := Vector2.LEFT
	if what == "shore":
		z = 3700.0
		side = 760.0
		while f.waters.at(side, z).is_empty():
			z += 1.0
		z -= 1.5
		way = Vector2.DOWN
	else:
		while not f.waters.at(side, z).is_empty():
			side += 0.25
		side += 0.8
	p.player.global_position = p.zone.to_global(Vector3(side, field.height_at(side, z) + 0.3, z))
	_yaw = atan2(-way.x, -way.y)
	_held = true
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await _wait(60, 20)
	await _wait(60)
	# For some seconds after a jump the far ground is still drawn, and it lies higher.
	for i in 40:
		if p.zone.terrain.is_settled():
			break
		await _wait(30)
	if what == "eyes":
		p.player.camera_rig.set_first_person(true)
	if what == "log":
		for id: String in ["rainbow_trout", "smallmouth", "bluegill", "pike", "channel_cat", "carp", "striper", "tuna", "mahi", "salmon"]:
			f.creel.land(id, Fishing.Catalog.weigh(id, 0.7))
		f.take_out()
		f.log_view.shown = "mahi"
		f.log_view.open()
		await _shoot("log")
		get_tree().quit()
		return
	var wild: Node3D = p.get_node("Wildlife")
	for i in _dogs.size():
		var dog := Dog.new()
		dog.soul = 7 + i
		dog.order = Dog.Order.FOLLOW
		dog.setup(wild, _dogs[i], wild.here + Vector3(2.0, 0, i * 2.0 - 1.0), 0.0)
		wild.add_child(dog)
		wild._take_on(dog)
	await _shoot(what + "-offer")
	f.take_out()
	await _wait(50)
	await _shoot(what + "-ready")
	Input.action_press("attack")
	await _wait(35)
	await _shoot(what + "-wind")
	Input.action_release("attack")
	await _wait(70 if _dogs.is_empty() else 420)
	await _shoot(what + "-wait")
	var id: String = {"river": "smallmouth", "eyes": "rainbow_trout", "big": "flathead", "shore": "striper"}[what]
	var fish := {"key": "x", "id": id, "kilos": {"river": 2.4, "eyes": 1.6, "big": 58.0, "shore": 7.5}[what], "infected": false, "legend": "ferryman" if what == "big" else "",
		"home": Vector2(f.lure.x, f.lure.z), "wide": 0.0, "pace": 0.1, "phase": 0.0, "level": f.lure.y, "deep": 0.3}
	f.guest = Guest.new(fish, fish["home"] + Vector2(0.6, 0.6), f.bait)
	f.guest.trust = 1.0
	f.guest.doing = Guest.Doing.LOOKS
	await _wait(12)
	await _shoot(what + "-bite")
	f._set_hook()
	_held = false
	f.fight._choose(Fight.Mood.RUN)
	Input.action_press("attack")
	Input.action_press("move_left" if f.fight.pull_side > 0.0 else "move_right")
	await _wait(40)
	await _shoot(what + "-fight")
	f.fight._choose(Fight.Mood.LEAP)
	Input.action_release("attack")
	await _wait(28)
	await _shoot(what + "-leap")
	for action: String in ["move_left", "move_right"]:
		Input.action_release(action)
	await _wait(30)
	if f.phase == Fishing.Phase.FIGHT:
		f._land()
	await _wait(75 if _dogs.is_empty() else 270)
	await _shoot(what + "-catch")
	get_tree().quit()


func _shoot(called: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join("%s.jpg" % called), 0.92)
	RenderingServer.render_loop_enabled = false
	print("WROTE ", called)


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = 100.0
		if _held:
			p.player.look_yaw = _yaw
			p.player.camera_rig.yaw = _yaw
			p.player.camera_rig.pitch = _pitch
		await get_tree().process_frame
		if pause:
			OS.delay_msec(pause)
