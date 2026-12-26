extends Node3D
## Climbs and vaults measured on the bones of the live Drift character, from the lowest ledge to
## the highest, on the player's own body and on another player's fed with what the first one sends.
##   HOME=$(mktemp -d) godot --headless --path godot res://tools/qa_climb_warp.tscn -- --no-signin
## Takes about a minute: another player's body is shown by the clock, so this runs at its real pace.
## Add --table for every frame, and --shots=<folder> with a display to look at them instead.

const Parkour := preload("res://scripts/parkour_mantle.gd")
const HEIGHTS: Array[float] = [0.55, 0.7, 0.9, 1.1, 1.25, 1.26, 1.5, 1.8, 2.05, 2.25]
const TRACKED: Array[String] = ["pelvis", "hand_l", "hand_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r"]

var player: CharacterBody3D
var friend: Node3D
var camera: Camera3D
var fails := 0
var rows: Array[Dictionary] = []
var _lip := Vector3.ZERO
var _recording := false
var _table := false
var _shots := ""
var _sole := {}


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _block(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	var shown := MeshInstance3D.new()
	shown.mesh = BoxMesh.new()
	shown.mesh.size = size
	body.add_child(shown)
	body.position = at
	add_child(body)


func _ready() -> void:
	process_priority = 1000  # After every body has been posed.
	Engine.max_fps = 60
	for arg in OS.get_cmdline_user_args():
		_table = _table or arg == "--table"
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
	_block(Vector3(0, -0.5, 0), Vector3(400, 1, 60))
	camera = Camera3D.new()
	add_child(camera)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	add_child(sun)
	Boot.player_skin = "drift"
	Boot.player_tint = ""
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position = Vector3(0, 0.05, 10)
	add_child(player)
	friend = load("res://scripts/remote_player.gd").new()
	add_child(friend)
	friend.apply_look({"skin": "drift", "female": true})
	await ticks(20)
	ok("both bodies are the live Drift character", player.humanoid._has_skin_mesh and friend.humanoid._has_skin_mesh)
	for title: String in ["foot_l", "foot_r", "ball_l", "ball_r"]:
		var bones: Skeleton3D = player.humanoid._dst
		_sole[title] = bones.get_bone_global_rest(bones.find_bone(title)).origin.y
	var lane := -90.0
	for deep: float in [4.0, 0.3]:
		for high in HEIGHTS:
			if deep < 1.0 and high > Parkour.VAULT_MAX:
				continue
			_block(Vector3(lane, high * 0.5, -deep * 0.5), Vector3(3, high, deep))
			for weapon: String in ["", "m4"]:
				await _climb(lane, high, deep, weapon)
			lane += 6.0
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Where a bone is from the lip: metres to the right, in past the face and over the top.
func _from_lip(human: Node3D, title: String) -> Vector3:
	var gap: Vector3 = human._bone_pos(title) - _lip
	return Vector3(gap.x, -gap.z, gap.y)


func _process(_delta: float) -> void:
	if not _recording:
		return
	var parkour: Node = player.movement_tech.parkour
	var row := {"on": parkour.active, "t": clampf(parkour._age / parkour._time, 0.0, 1.0), "body": Vector3(0, -player.global_position.z, player.global_position.y - _lip.y)}
	for title in TRACKED:
		row[title] = _from_lip(player.humanoid, title)
	row["f_on"] = friend._move_tech_shown in ["vault", "mantle"]
	row["f_t"] = friend.humanoid._move_tech_phase
	for title in TRACKED:
		row["f_" + title] = _from_lip(friend.humanoid, title)
	rows.append(row)


func _send() -> void:
	friend.push_state(JSON.parse_string(JSON.stringify(player.net_state())))


func _climb(x: float, high: float, deep: float, weapon: String) -> void:
	_lip = Vector3(x, high, 0)
	player.movement_tech.reset()
	player.equip_weapon(weapon)
	player.cam_forward = Vector3.FORWARD
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(x, 0.02, 0.55)
	player.rotation = Vector3.ZERO
	friend._buf.clear()
	for i in 20:
		if i % 6 == 0:
			_send()
		await ticks(1)
	rows.clear()
	_recording = true
	Input.action_press("move_forward")
	Input.action_press("jump")
	await ticks(1)
	var kind := ""
	for i in 75:
		if i == 2:
			Input.action_release("jump")
		if player.movement_tech.climbing():
			kind = player.movement_tech.state_name()
		elif kind != "":
			Input.action_release("move_forward")
		if i % 6 == 0:  # As seldom as the shared world sends it.
			_send()
		await ticks(1)
		if _shots != "" and weapon == "" and i % 5 == 0 and i < 50:
			camera.global_position = Vector3(x + 2.6, high * 0.5 + 1.2, 1.4)
			camera.look_at(Vector3(x, high * 0.5 + 0.6, -0.1))
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%03d_%02d.png" % [_shots, "over" if deep < 1.0 else "top", roundi(high * 100), i])
	_recording = false
	Input.action_release("move_forward")
	Input.action_release("jump")
	if _shots == "":  # Taking pictures leaves too few frames to measure.
		_judge(high, deep, weapon, kind)


func _judge(high: float, deep: float, weapon: String, kind: String) -> void:
	var titled := "%.2f m %s, %s" % [high, "fence" if deep < 1.0 else "ledge", weapon if weapon else "empty hands"]
	ok("%s is taken as a %s" % [titled, "vault" if high <= Parkour.VAULT_MAX else "mantle"], kind == ("vault" if high <= Parkour.VAULT_MAX else "mantle"), kind)
	if kind == "":
		return
	for who: String in ["", "f_"]:
		_judge_body(titled + (", as a friend sees it" if who else ""), who, deep, weapon == "" and deep > 1.0)


func _judge_body(titled: String, who: String, deep: float, both: bool) -> void:
	var shown := rows.filter(func(row: Dictionary) -> bool: return row["on"]) if who == "" else rows.filter(func(row: Dictionary) -> bool: return row["f_on"] and row["f_t"] > 0.0 and row["f_t"] <= 1.0)
	if _table:
		print("== ", titled)
		for row: Dictionary in shown:
			print("t %.2f body %5.2f %5.2f |" % [row[who + "t"], row["body"].y, row["body"].z], "  ".join(TRACKED.map(func(title: String) -> String: return "%s %5.2f %5.2f" % [title, row[who + title].y, row[who + title].z])))
	# A palm on the lip: the wrist a hand's breadth in, and its own thickness over it.
	var held := 0
	var asked := 0
	var closest := INF
	var sunk := 0.0
	var where := ""
	for row: Dictionary in shown:
		var t: float = row[who + "t"]
		var gap := (row[who + "hand_l"] as Vector3).distance_to(Vector3(-0.21, 0.06, 0.035))
		if both:
			gap = maxf(gap, (row[who + "hand_r"] as Vector3).distance_to(Vector3(0.21, 0.06, 0.035)))
		closest = minf(closest, gap)
		if deep > 1.0 and t > 0.22 and t < 0.58:
			asked += 1
			held += int(gap < 0.05)
		for title in TRACKED:
			var at: Vector3 = row[who + title]
			var inside := minf(minf(at.y, deep - at.y), -at.z)
			if inside > sunk:
				sunk = inside
				where = "%s at %.2f" % [title, t]
	ok("%s: the hands take the lip" % titled, closest < 0.05 and held == asked, "closest %.3f m, held %d of %d" % [closest, held, asked])
	ok("%s: nothing goes through it" % titled, sunk < 0.05, "%.3f m, %s" % [sunk, where])
	if deep > 1.0 and not shown.is_empty():
		var last: Dictionary = shown[-1]
		var gaps := ["foot_l", "foot_r", "ball_l", "ball_r"].map(func(title: String) -> float: return snappedf(last[who + title].z - _sole[title], 0.001))
		ok("%s: both feet end on the top" % titled, gaps.all(func(gap: float) -> bool: return absf(gap) < 0.06), gaps)
