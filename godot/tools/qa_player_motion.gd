extends Node3D
## Drives the real player through every move with the real keys and measures the body as it is drawn:
## how far a planted foot drags, how sharply any joint jumps, how deep the soles sink, and how far
## the weapon drifts from the hand. Fails on sliding feet, a weapon out of hand, a view
## that shakes, a bowed neck, and feet that cross in a side step.
##   HOME=$(mktemp -d) godot --headless --fixed-fps 144 --path godot res://tools/qa_player_motion.tscn -- --no-signin
## Add --film=DIR (with a display) for pictures of each move, and --only=NAME for one of them,
## --gun=NAME for another weapon, and --dry to reload it from empty.

const SIDE := 0.02
const DRAG_MOST := 0.08  # Metres that a planted foot slides in a step, on average.
const GUN_MOST := 0.08  # Metres between a hand and the grip it holds.
const HOLD_MOST := 0.25  # Metres from a wrist to the ladder it holds.
const ZOOM_SHAKE_MOST := 0.5  # Degrees the zoom goes one way in a frame and back in the next.
const EYE_SHAKE_MOST := 0.03  # Metres, the same for the height of the camera over the feet.
const NECK_MOST := 0.80  # Radians the neck leans from upright,
const UPRIGHT: Array[String] = ["idle", "walk", "walk_empty", "walk_pistol", "back", "strafe", "jiggle", "crouch", "crouch_strafe", "crouch_aim", "aim", "fire", "zipline", "ladder"]  # in these.
const KNEE_LEAST := -2.0  # Degrees of bend. Below zero it folds backwards.
const STIFF_MOST := 0.06  # Seconds a runner's leg may be straighter than RUN_KNEE.
const RUN_KNEE := 14.0  # Recorded runners keep 20 to 40 degrees, on the level and on hills.
const CROSS_MOST := 0.10  # Metres one foot passes the other in a side step.
const KEYS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "sprint", "crouch", "jump", "dive", "weapon_aim", "attack"]
const BONES: Array[String] = ["pelvis", "spine_01", "spine_03", "neck_01", "Head", "upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
const FILM_SIZE := Vector2i(360, 420)

## name: [weapon, seconds, [[time, "+key" / "-key" / ":call"], ...], film from, film every]
const MOVES := {
	"idle": ["m4", 1.5, []],
	"walk": ["m4", 2.2, [[0.2, "+move_forward"], [1.7, "-move_forward"]]],
	"walk_empty": ["", 2.2, [[0.2, "+move_forward"], [1.7, "-move_forward"]]],
	"walk_pistol": ["glock", 2.2, [[0.2, "+move_forward"], [1.7, "-move_forward"]]],
	"back": ["m4", 2.0, [[0.2, "+move_back"], [1.6, "-move_back"]]],
	"strafe": ["m4", 2.6, [[0.2, "+move_right"], [1.2, "-move_right"], [1.2, "+move_left"], [2.2, "-move_left"]]],
	"jiggle": ["m4", 2.4, [[0.2, "+move_right"], [0.5, "-move_right"], [0.5, "+move_left"], [0.8, "-move_left"], [0.8, "+move_right"], [1.1, "-move_right"], [1.1, "+move_left"], [1.4, "-move_left"], [1.4, "+move_right"], [1.7, "-move_right"]]],
	"diagonal": ["m4", 2.6, [[0.2, "+move_right"], [0.2, "+move_forward"], [1.2, "-move_forward"], [1.2, "+move_back"], [2.2, "-move_right"], [2.2, "-move_back"]]],
	"sprint": ["m4", 2.6, [[0.2, "+move_forward"], [0.5, "+sprint"], [1.9, "-sprint"], [2.2, "-move_forward"]]],
	"sprint_stop": ["m4", 2.2, [[0.1, "+move_forward"], [0.1, "+sprint"], [1.3, "-sprint"], [1.3, "-move_forward"]]],
	"sprint_empty": ["", 2.4, [[0.2, "+move_forward"], [0.2, "+sprint"], [1.7, "-sprint"], [1.7, "-move_forward"]]],
	"tac_sprint": ["m4", 2.6, [[0.1, "+move_forward"], [0.2, "+sprint"], [0.3, "-sprint"], [0.4, "+sprint"], [2.1, "-sprint"], [2.1, "-move_forward"]]],
	"crouch": ["m4", 3.0, [[0.3, "+crouch"], [0.9, "+move_forward"], [2.0, "-move_forward"], [2.4, "-crouch"]]],
	"crouch_strafe": ["m4", 2.6, [[0.1, "+crouch"], [0.5, "+move_right"], [1.4, "-move_right"], [1.4, "+move_left"], [2.3, "-move_left"]]],
	"jump": ["m4", 1.8, [[0.3, "+jump"], [0.4, "-jump"]]],
	"jump_run": ["m4", 2.4, [[0.1, "+move_forward"], [0.1, "+sprint"], [0.8, "+jump"], [0.9, "-jump"], [2.1, "-sprint"], [2.1, "-move_forward"]]],
	"drop": ["m4", 2.0, [[0.1, ":drop"]]],
	"slide": ["m4", 2.8, [[0.1, "+move_forward"], [0.1, "+sprint"], [0.8, "+crouch"], [0.88, "-crouch"], [2.4, "-sprint"], [2.4, "-move_forward"]]],
	"slide_cancel": ["m4", 2.2, [[0.1, "+move_forward"], [0.1, "+sprint"], [0.8, "+crouch"], [0.88, "-crouch"], [1.2, "+crouch"], [1.25, "-crouch"], [2.0, "-sprint"], [2.0, "-move_forward"]]],
	"slide_fire": ["m4", 2.8, [[0.1, "+move_forward"], [0.1, "+sprint"], [0.8, "+crouch"], [0.88, "-crouch"], [1.0, "+attack"], [1.6, "-attack"], [2.4, "-sprint"], [2.4, "-move_forward"]]],
	"slide_aim": ["m4", 2.8, [[0.1, "+move_forward"], [0.1, "+sprint"], [0.8, "+crouch"], [0.88, "-crouch"], [1.0, "+weapon_aim"], [1.5, "-weapon_aim"], [2.4, "-sprint"], [2.4, "-move_forward"]]],
	"slide_slope": ["m4", 2.8, [[0.1, "+move_forward"], [0.1, "+sprint"], [0.75, ":slope"], [0.8, "+crouch"], [0.88, "-crouch"], [2.4, "-sprint"], [2.4, "-move_forward"]]],
	"dive": ["m4", 3.6, [[0.1, "+move_forward"], [0.1, "+sprint"], [0.8, "+crouch"], [1.1, "-crouch"], [1.2, "-sprint"], [1.2, "-move_forward"], [2.6, "+jump"], [2.7, "-jump"]]],
	"prone": ["m4", 4.0, [[0.2, "+crouch"], [0.5, "-crouch"], [0.55, "+crouch"], [0.6, ":prone"], [1.3, "+move_forward"], [2.7, "-move_forward"], [2.7, "-crouch"], [3.2, "+jump"], [3.3, "-jump"]]],
	"prone_empty": ["", 3.0, [[0.2, ":prone"], [0.7, "+move_forward"], [2.2, "-move_forward"], [2.4, "+jump"], [2.5, "-jump"]]],
	"vault": ["m4", 2.2, [[0.1, ":low_wall"], [0.1, "+move_forward"], [0.1, "+sprint"], [1.9, "-sprint"], [1.9, "-move_forward"]]],
	"mantle": ["m4", 2.6, [[0.1, ":high_wall"], [0.1, "+move_forward"], [0.55, "+jump"], [0.65, "-jump"], [2.2, "-move_forward"]]],
	"step_onto": ["m4", 2.6, [[0.1, ":platform"], [0.1, "+move_forward"], [0.55, "+jump"], [0.65, "-jump"], [2.2, "-move_forward"]]],
	"turn": ["m4", 2.6, [[0.3, ":turn_right"], [1.5, ":turn_left"]]],
	"flick": ["m4", 1.6, [[0.3, ":flick"]]],
	"aim": ["m4", 2.4, [[0.3, "+weapon_aim"], [0.8, "+move_right"], [1.6, "-move_right"], [2.0, "-weapon_aim"]]],
	"crouch_aim": ["m4", 2.0, [[0.2, "+crouch"], [0.5, "+weapon_aim"], [0.9, "+move_right"], [1.5, "-move_right"], [1.7, "-weapon_aim"]]],
	"fire": ["m4", 1.6, [[0.3, "+attack"], [0.9, "-attack"]]],
	"reload": ["m4", 3.2, [[0.2, ":reload"]]],
	"swap": ["m4", 1.6, [[0.3, ":glock"], [0.95, ":m4"]]],
	"stairs": ["m4", 2.6, [[0.05, ":stairs"], [0.1, "+move_forward"], [2.3, "-move_forward"]]],
	"slope": ["m4", 2.6, [[0.05, ":slope"], [0.1, "+move_forward"], [1.6, "-move_forward"]]],
	"uphill": ["m4", 2.6, [[0.05, ":hill 20"], [0.1, "+move_forward"], [0.1, "+sprint"], [2.3, "-sprint"], [2.3, "-move_forward"]]],
	"uphill_steep": ["m4", 2.8, [[0.05, ":hill 35"], [0.1, "+move_forward"], [0.1, "+sprint"], [2.5, "-sprint"], [2.5, "-move_forward"]]],
	"uphill_empty": ["", 2.6, [[0.05, ":hill 20"], [0.1, "+move_forward"], [0.1, "+sprint"], [2.3, "-sprint"], [2.3, "-move_forward"]]],
	"uphill_walk": ["m4", 3.0, [[0.05, ":hill 30"], [0.1, "+move_forward"], [2.7, "-move_forward"]]],
	"uphill_side": ["m4", 2.6, [[0.05, ":hill 25"], [0.1, "+move_forward"], [0.9, "-move_forward"], [0.9, "+move_right"], [1.6, "-move_right"], [1.6, "+move_left"], [2.3, "-move_left"]]],
	"downhill": ["m4", 2.6, [[0.05, ":hill -20"], [0.1, "+move_forward"], [0.1, "+sprint"], [2.3, "-sprint"], [2.3, "-move_forward"]]],
	"prone_hill": ["m4", 3.0, [[0.05, ":hill 20"], [0.1, "+move_forward"], [1.0, ":prone"], [2.7, "-move_forward"]]],
	"slide_downhill": ["m4", 2.8, [[0.05, ":hill -20"], [0.1, "+move_forward"], [0.1, "+sprint"], [0.8, "+crouch"], [0.88, "-crouch"], [2.4, "-sprint"], [2.4, "-move_forward"]]],
	"downhill_walk": ["m4", 3.0, [[0.05, ":hill -30"], [0.1, "+move_forward"], [2.7, "-move_forward"]]],
	"downed": ["m4", 3.4, [[0.2, ":down"], [2.0, ":revive"]]],
	"hurt": ["m4", 1.4, [[0.3, ":hurt"]]],
	"throw": ["m4", 1.6, [[0.2, ":act throw"]]],
	"loot": ["m4", 2.0, [[0.2, ":act loot"]]],
	"consume": ["m4", 2.4, [[0.2, ":act consume"]]],
	"wrap": ["m4", 2.6, [[0.2, ":act wrap"]]],
	"knife": ["combat_knife", 1.6, [[0.2, "+attack"], [0.3, "-attack"], [0.8, "+attack"], [0.9, "-attack"]]],
	"bat": ["baseball_bat", 2.2, [[0.2, "+attack"], [0.3, "-attack"], [1.1, "+attack"], [1.2, "-attack"]]],
	"axe": ["fire_axe", 2.6, [[0.2, "+attack"], [0.3, "-attack"], [1.4, "+attack"], [1.5, "-attack"]]],
	"ladder": ["m4", 3.4, [[0.1, ":ladder"], [0.4, "+move_forward"], [2.0, "-move_forward"], [2.3, "+move_back"], [3.1, "-move_back"]]],
	"zipline": ["m4", 3.0, [[0.1, ":zipline"]]],
	"drive": ["m4", 3.2, [[0.1, ":buggy 0"], [0.5, "+move_forward"], [1.2, "+move_left"], [1.9, "-move_left"], [1.9, "+move_right"], [2.6, "-move_right"], [2.6, "-move_forward"]]],
	"ride": ["m4", 1.6, [[0.1, ":buggy 1"]]],
}

var player: CharacterBody3D
var rig: Node3D
var view: SubViewport
var lens: Camera3D
var film := ""
var only := ""
var angle := 90.0
var far := 4.1
var _stiff := {}
var every := 0.0
var from := 0.0  # Film between these seconds only.
var till := 99.0
var gun := ""
var _dry := false  # Reload from empty.
var _props: Array[Node3D] = []
var _turn := 0.0
var _turn_left := 0.0
var _seen := {}
var report := {}


## Every body has been posed for this frame, and it has not been drawn yet.
signal posed


func _process(_delta: float) -> void:
	posed.emit()


func _ready() -> void:
	process_priority = 1000
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--film="):
			film = arg.trim_prefix("--film=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--angle="):
			angle = float(arg.trim_prefix("--angle="))
		elif arg.begins_with("--far="):
			far = float(arg.trim_prefix("--far="))
		elif arg.begins_with("--from="):
			from = float(arg.trim_prefix("--from="))
		elif arg.begins_with("--till="):
			till = float(arg.trim_prefix("--till="))
		elif arg.begins_with("--every="):
			every = float(arg.trim_prefix("--every="))
		elif arg.begins_with("--gun="):
			gun = arg.trim_prefix("--gun=")
		elif arg.begins_with("--tint="):
			Boot.player_tint = arg.trim_prefix("--tint=")
	_dry = "--dry" in OS.get_cmdline_user_args()
	Boot.flat_world = true
	Boot.camera_first_person = "--first" in OS.get_cmdline_user_args()
	_block(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_light()
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.manual_respawn = true
	player.position = Vector3(0, 0.02, 0)
	rig = Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	add_child(player)
	rig.target = player
	player.camera_rig = rig
	add_child(rig)
	camera.make_current()
	player.enable_field_moves()
	if film != "":
		view = SubViewport.new()
		view.size = FILM_SIZE
		view.own_world_3d = false
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		get_viewport().disable_3d = not Boot.camera_first_person
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
		add_child(view)
		lens = Camera3D.new()
		lens.fov = 34.0
		lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		view.add_child(lens)
		lens.make_current()
		RenderingServer.render_loop_enabled = false
	for i in 20:
		await get_tree().process_frame
	for title: String in MOVES:
		if only != "" and title not in only.split(","):
			continue
		await _run(title)
	print("QA-MOTION ", JSON.stringify(report))
	var failed := 0
	for title: String in report:
		var made: Dictionary = report[title]
		var slides: bool = title not in ["slide", "slide_cancel", "slide_fire", "slide_aim", "slide_slope", "slide_downhill", "dive", "prone", "prone_empty", "prone_hill", "downed", "turn", "flick"]
		if made["loose"][0] > HOLD_MOST:
			failed += 1
			print("FAIL  ", title, ": the hands are not on it")
		if made["zoom"][0] > ZOOM_SHAKE_MOST or made["eye"][0] > EYE_SHAKE_MOST:
			failed += 1
			print("FAIL  ", title, ": the view shakes, zoom ", made["zoom"], " height ", made["eye"])
		if title in UPRIGHT and made["neck"][0] > NECK_MOST:
			failed += 1
			print("FAIL  ", title, ": the neck is bowed ", made["neck"])
		if made["knee"][0] < KNEE_LEAST:
			failed += 1
			print("FAIL  ", title, ": a knee bends the wrong way ", made["knee"])
		if made["stiff"][0] > STIFF_MOST:
			failed += 1
			print("FAIL  ", title, ": running on a straight leg ", made["stiff"])
		if title in ["strafe", "crouch_strafe"] and made["cross"][0] > CROSS_MOST:
			failed += 1
			print("FAIL  ", title, ": the feet cross ", made["cross"])
		if slides and not made["drag"].is_empty() and made["drag"][1] > DRAG_MOST or made["gun"][0] > GUN_MOST:
			failed += 1
			print("FAIL  ", title)
	print("QA player motion: ", "%d FAILED" % failed if failed else "PASS")
	get_tree().quit(mini(failed, 1))


func _block(at: Vector3, size: Vector3, turn := Vector3.ZERO, tint := Color("6E7681")) -> StaticBody3D:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	var shown := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	shown.mesh = mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	if size.x > 50.0:
		var grid := Image.create(64, 64, false, Image.FORMAT_RGB8)
		grid.fill(Color("5D646E"))
		grid.fill_rect(Rect2i(0, 0, 64, 2), Color("B9C2CF"))
		grid.fill_rect(Rect2i(0, 0, 2, 64), Color("B9C2CF"))
		paint.albedo_texture = ImageTexture.create_from_image(grid)
		paint.albedo_color = Color.WHITE
		paint.uv1_triplanar = true
		paint.uv1_world_triplanar = true
		paint.uv1_scale = Vector3.ONE * 2.0
	shown.material_override = paint
	body.add_child(shown)
	body.position = at
	body.rotation = turn
	add_child(body)
	return body


func _light() -> void:
	var world := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("AFC3D6")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("DCE6F2")
	air.ambient_light_energy = 0.7
	world.environment = air
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 9.0
	add_child(sun)


func _do(what: String) -> void:
	if what.begins_with("+"):
		Input.action_press(what.substr(1))
		return
	if what.begins_with("-"):
		Input.action_release(what.substr(1))
		return
	match what:
		":drop":
			player.global_position.y += 3.0
			player.reset_physics_interpolation()
		":prone":
			player.stealth.enter_prone()
		":low_wall":
			_props.append(_block(Vector3(0, 0.45, player.global_position.z - 6.0), Vector3(3, 0.9, 0.4), Vector3.ZERO, Color("9A7B4F")))
		":platform":
			_props.append(_block(Vector3(0, 0.45, player.global_position.z - 4.5), Vector3(3, 0.9, 4.0), Vector3.ZERO, Color("9A7B4F")))
		":high_wall":
			_props.append(_block(Vector3(0, 0.8, player.global_position.z - 4.5), Vector3(3, 1.6, 4.0), Vector3.ZERO, Color("9A7B4F")))
		":stairs":
			for i in 10:
				_props.append(_block(Vector3(0, 0.09 * (i + 1), player.global_position.z - 2.0 - i * 0.32 - 2.0), Vector3(3, 0.18 * (i + 1), 4.0), Vector3.ZERO, Color("9A7B4F")))
		":slope":
			_props.append(_block(Vector3(0, 0.0, player.global_position.z - 4.5), Vector3(4, 1.0, 8.0), Vector3(deg_to_rad(20.0), 0, 0), Color("9A7B4F")))
		_ when what.begins_with(":hill"):
			# A long hill, up or down from the player's feet.
			var tilt := deg_to_rad(float(what.get_slice(" ", 1)))
			var turned := Basis(Vector3.RIGHT, tilt)
			var foot := Vector3(0, 0, player.global_position.z - 1.0)
			if tilt < 0.0:
				# Stand on top of it: the flat ground is far below.
				foot.y = 30.0
				_props.append(_block(foot + Vector3(0, -0.5, 1.5), Vector3(8, 1, 3), Vector3.ZERO, Color("9A7B4F")))
				player.global_position.y += foot.y
				player.reset_physics_interpolation()
			_props.append(_block(foot + turned * Vector3(0, -0.5, -20), Vector3(8, 1, 40), Vector3(tilt, 0, 0), Color("9A7B4F")))
		":turn_right":
			_turn = -2.6
			_turn_left = 0.9
		":turn_left":
			_turn = 2.6
			_turn_left = 0.9
		":flick":
			rig.yaw -= 1.6
		":reload":
			player._ammo[player.weapon]["mag"] = 0 if _dry else mini(3, int(Weapons.spec(player.weapon)["mag"]) - 1)
			player._start_reload()
		":down":
			player.go_down()
		":revive":
			player.revive(50.0)
		":hurt":
			player.take_damage(8.0)
		":ladder":
			var ladder: Node3D = load("res://scripts/world_gen/climbable_ladder.gd").new()
			ladder.setup(Transform3D(Basis(), Vector3(0, 0, player.global_position.z - 0.5)), 5.0, Vector3(0, 5, -0.9))
			add_child(ladder)
			_props.append(ladder)
			ladder.attach(player)
		":zipline":
			var line: Node3D = load("res://scripts/world_gen/rooftop_zipline.gd").new()
			var from := player.global_position - Vector3(0, 0.02, 0)
			_props.append(_block(from + Vector3(0, 3.0, 0), Vector3(3, 6, 3)))
			line.setup(from + Vector3(0, 6, 0), from + Vector3(0, 0, -40), "")
			add_child(line)
			_props.append(line)
			player.global_position = line.global_position + line.start_spot()
			line.attach(player)
		_ when what.begins_with(":buggy"):
			var buggy: Node3D = load("res://scripts/vehicles/drivable_buggy.gd").new()
			buggy.flat_ground = true
			buggy.has_key = true
			add_child(buggy)
			_props.append(buggy)
			buggy.global_position = player.global_position + Vector3(1.5, 0, 0)
			buggy.settle()
			buggy.enter_seat(player, int(what.get_slice(" ", 1)))
			if not Boot.camera_first_person:
				buggy.view.toggle_view()
		_ when what.begins_with(":act"):
			player.act(what.get_slice(" ", 1))
		_:
			player.equip_weapon(what.substr(1))


func _reset(weapon: String) -> void:
	for key in KEYS:
		Input.action_release(key)
	for prop in _props:
		if player.traversal == prop:
			player.let_go(Vector3.ZERO)
		if prop.has_method("exit_vehicle"):
			prop.exit_vehicle(player)
		prop.queue_free()
	_props.clear()
	_turn_left = 0.0
	player.movement_tech.reset()
	player.stealth.prone_latched = false
	player.stealth.try_stand()
	player.health = 100.0
	player.owned_weapons.clear()
	player.equip_weapon(weapon)
	player.global_position = Vector3(0, 0.02, 20)
	player.velocity = Vector3.ZERO
	player._ammo.clear()
	player._tac_left = 4.5
	player.brawl.stamina = player.brawl.MAX_STAMINA
	rig.yaw = 0.0
	rig.pitch = -0.035
	player.look_yaw = 0.0
	player.reset_physics_interpolation()
	for i in 90:
		await get_tree().process_frame


func _run(title: String) -> void:
	var plan: Array = MOVES[title].duplicate()
	if title == "reload" and gun != "":
		plan[1] = WeaponHandling.reload_seconds(gun, false) + 0.6
	await _reset(gun if gun != "" and plan[0] != "" else plan[0])
	var steps: Array = plan[2].duplicate()
	var t := 0.0
	_seen = {"snap": [0.0, 0.0, ""], "drag": [], "sink": [0.0, 0.0], "gun": [0.0, 0.0], "hip": [0.0, 0.0], "support": [0.0, 0.0], "loose": [0.0, 0.0], "zoom": [0.0, 0.0], "eye": [0.0, 0.0], "neck": [0.0, 0.0], "cross": [0.0, 0.0], "knee": [180.0, 0.0], "stiff": [0.0, 0.0]}
	_last.clear()
	var shot_at := 0.0
	var shots: Array[Image] = []
	var gap := every if every > 0.0 else float(plan[1]) / 20.0
	while t < float(plan[1]):
		while not steps.is_empty() and float(steps[0][0]) <= t:
			_do(steps.pop_front()[1])
		await posed
		var delta := get_process_delta_time()
		t += delta
		if _turn_left > 0.0:
			_turn_left -= delta
			rig.yaw += _turn * delta
		_measure(t, delta)
		if view and t >= maxf(shot_at, from) and t <= till:
			shot_at = maxf(shot_at, from) + gap
			shots.append(await _shoot())
	var made := {}
	for key: String in ["snap", "sink", "gun", "hip", "support", "loose", "zoom", "eye", "neck", "cross", "knee", "stiff"]:
		made[key] = _seen[key]
	var drags: Array = _seen["drag"]
	made["drag"] = [snappedf(drags.max(), 0.001), snappedf(drags.reduce(func(a: float, b: float) -> float: return a + b) / drags.size(), 0.001)] if not drags.is_empty() else []
	report[title] = made
	print("%-14s snap %5.1f deg @%.2f %-11s drag %s  sink %.3f @%.2f  gun %.3f @%.2f  left hand %.3f @%.2f  hip %.3f @%.2f  zoom %.2f  eye %.3f  neck %.2f  knee %.0f @%.2f" % [title, _seen["snap"][0], _seen["snap"][1], _seen["snap"][2], made["drag"], _seen["sink"][0], _seen["sink"][1], _seen["gun"][0], _seen["gun"][1], _seen["support"][0], _seen["support"][1], _seen["hip"][0], _seen["hip"][1], _seen["zoom"][0], _seen["eye"][0], _seen["neck"][0], _seen["knee"][0], _seen["knee"][1]])
	if view and not shots.is_empty():
		var across := 10
		var down := ceili(shots.size() / float(across))
		var sheet := Image.create(FILM_SIZE.x * across, FILM_SIZE.y * down, false, Image.FORMAT_RGB8)
		for i in shots.size():
			shots[i].convert(Image.FORMAT_RGB8)
			sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, FILM_SIZE), Vector2i(i % across, i / across) * FILM_SIZE)
		sheet.save_jpg(film.path_join(title + ".jpg"), 0.85)


func _shoot() -> Image:
	# Only the pictures are drawn. This needs --fixed-fps, and no GPU particles in the scene.
	RenderingServer.render_loop_enabled = true
	var made := await _picture()
	RenderingServer.render_loop_enabled = false
	return made


func _picture() -> Image:
	if Boot.camera_first_person:
		await RenderingServer.frame_post_draw
		var whole := get_viewport().get_texture().get_image()
		whole.resize(FILM_SIZE.x, FILM_SIZE.x * whole.get_height() / whole.get_width())
		var made := Image.create(FILM_SIZE.x, FILM_SIZE.y, false, whole.get_format())
		made.blit_rect(whole, Rect2i(Vector2i.ZERO, whole.get_size()), Vector2i.ZERO)
		return made
	var at := player.get_global_transform_interpolated().origin
	var middle := Vector3(at.x, maxf(at.y, 0.0) + 0.92, at.z)
	lens.global_position = middle + Vector3(0, 0.25, far).rotated(Vector3.UP, deg_to_rad(angle))
	lens.look_at(middle)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


var _last := {}


func _top(key: String, value: float, t: float, what := "") -> void:
	if value > float(_seen[key][0]):
		_seen[key] = [snappedf(value, 0.001), snappedf(t, 0.01), what] if what != "" else [snappedf(value, 0.001), snappedf(t, 0.01)]


## How far a knee is bent, in degrees, and below zero when it folds backwards.
func _knee(bones: Skeleton3D, side: String) -> float:
	var thigh := bones.find_bone("thigh_" + side)
	var hip := bones.get_bone_global_pose(thigh)
	var knee := bones.get_bone_global_pose(bones.find_bone("calf_" + side)).origin
	var ankle := bones.get_bone_global_pose(bones.find_bone("foot_" + side)).origin
	var hinge := hip.basis * (bones.get_bone_global_rest(thigh).basis.inverse() * Vector3.RIGHT)
	return rad_to_deg((knee - hip.origin).signed_angle_to(ankle - knee, hinge))


## Notes how far a value went one way since the last frame, when it had gone the other way before.
func _shaken(key: String, value: float, t: float) -> void:
	var step := value - float(_last.get(key, value))
	var before := float(_last.get(key + "_step", 0.0))
	if step * before < 0.0:
		_top(key, minf(absf(step), absf(before)), t)
	if step != 0.0:
		_last[key + "_step"] = step
	_last[key] = value


## The body as the renderer will draw it this frame, not where the physics left it.
func _measure(t: float, delta: float) -> void:
	var body: Node3D = player.humanoid
	var bones: Skeleton3D = body._dst
	var drawn := bones.global_transform
	var root := player.get_global_transform_interpolated()
	if player.traversal and player.traversal.get("climbed") != null and t > 1.0:
		for hand: String in ["hand_l", "hand_r"]:
			var spot: Vector3 = player.traversal.to_local(body._bone_pos(hand))
			_top("loose", absf(spot.z), t)
	if t > 0.2:  # The moves put the player in place before this.
		_shaken("zoom", (rig.camera as Camera3D).fov, t)
		_shaken("eye", (rig.camera as Camera3D).get_global_transform_interpolated().origin.y - root.origin.y, t)
	var now := {}
	for title in BONES:
		now[title] = bones.get_bone_pose_rotation(bones.find_bone(title)).normalized()
	var spins := {}
	if _last.has("turns"):
		for title in BONES:
			var spin: Quaternion = (now[title] as Quaternion) * (_last["turns"][title] as Quaternion).inverse()
			spins[title] = spin.normalized()
			if _last.has("spins"):
				_top("snap", rad_to_deg((spins[title] as Quaternion).angle_to(_last["spins"][title])), t, title)
	if not spins.is_empty():
		_last["spins"] = spins
	_last["turns"] = now
	var hip := (drawn * bones.get_bone_global_pose(bones.find_bone("pelvis")).origin - root.origin).y
	if _last.has("hip"):
		var fall := hip - float(_last["hip"])
		if _last.has("fall"):
			_top("hip", absf(fall - float(_last["fall"])), t)
		_last["fall"] = fall
	_last["hip"] = hip
	for side: String in ["l", "r"]:
		var bend := _knee(bones, side)
		if bend < float(_seen["knee"][0]):
			_seen["knee"] = [snappedf(bend, 0.1), snappedf(t, 0.01)]
		var running := player.is_on_floor() and (player.get_real_velocity() as Vector3).length() > 3.0 and t > 0.4
		_stiff[side] = float(_stiff.get(side, 0.0)) + delta if running and bend < RUN_KNEE else 0.0
		_top("stiff", _stiff[side], t)
	_top("neck", player.humanoid._lean_of("neck_01", "Head").length(), t)
	_top("cross", player.humanoid.to_local(player.humanoid._bone_pos("foot_l")).x - player.humanoid.to_local(player.humanoid._bone_pos("foot_r")).x, t)
	# Feet against the ground.
	for side: String in ["l", "r"]:
		var least := INF
		var at := Vector3.ZERO
		for part: String in ["foot_", "ball_"]:
			var bone := bones.find_bone(part + side)
			var spot := drawn * bones.get_bone_global_pose(bone).origin
			var clear := spot.y - bones.get_bone_global_rest(bone).origin.y
			if clear < least:
				least = clear
				at = spot
		if _props.is_empty() and player.health > 0.0:
			_top("sink", -least, t)
		var key := "foot_" + side
		var was: Dictionary = _last.get(key, {})
		var down := least < SIDE and player.is_on_floor()
		if down and was.get("down", false):
			var step: float = ((at - was["at"]) as Vector3).slide(Vector3.UP).length()
			was["drag"] = float(was["drag"]) + (step if step < 0.12 else 0.0)
			was["at"] = at
		elif down:
			_last[key] = {"down": true, "at": at, "drag": 0.0}
		elif was.get("down", false):
			(_seen["drag"] as Array).append(float(was["drag"]))
			_last[key] = {"down": false}
	# The weapon against the hand that holds it.
	var gun_node: Node3D = body._rifle
	if gun_node.visible and body.LONG_GUNS.has(body._weapon) and player.reload_phase() < 0.0:
		var points: Array = body.LONG_GUNS[body._weapon]
		var place := gun_node.global_transform
		var size := place.basis.get_scale().abs().x
		var grip: Vector3 = place * (body._on_gun(points[1]) + body.GRIP_TO_WRIST / size)
		_top("gun", grip.distance_to(drawn * bones.get_bone_global_pose(bones.find_bone("hand_r")).origin), t)
		var fore: Vector3 = place * body._support_wrist(points, size)
		if body._tac < 0.01 and player.movement_tech.state == 0:
			_top("support", fore.distance_to(drawn * bones.get_bone_global_pose(bones.find_bone("hand_l")).origin), t)
