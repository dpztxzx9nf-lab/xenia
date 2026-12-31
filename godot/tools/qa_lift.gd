extends "res://tools/qa_open_world.gd"
## Carrying a survivor who is down, and being carried, with a second player who is only drawn:
## godot --headless --path godot --fixed-fps 60 res://tools/qa_lift.tscn -- --no-signin
## On a display it takes pictures too: xvfb-run -a godot ... -- --no-signin --out=DIR

const MATE := 7

var out := ""
var eye := Camera3D.new()
var mate_at := Vector3.ZERO  # In world metres.
var mate_yaw := 0.0
var mate_words := {}


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
	Career.use_qa_account("qa_lift")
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
	put(town(-2, 0))
	face(Vector3.RIGHT)
	mate_at = here() + Vector3(1.3, 0, 0.2)
	mate_words = {"dn": true, "w": ""}
	await ticks(140)
	await _carry()
	await _carried()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _physics_process(_delta: float) -> void:
	if p and p.remotes.has(MATE):
		var at: Vector3 = p.zone.to_global(mate_at) + p._frame
		var turn := Quaternion(Vector3.UP, mate_yaw)
		p.remotes[MATE].push_state({"p": [at.x, at.y, at.z], "q": [turn.x, turn.y, turn.z, turn.w], "fl": true, "w": "ak"}.merged(mate_words, true))


func _carry() -> void:
	var friend: Node3D = p.remotes[MATE]
	ok("both keys are offered beside somebody who is down", "Revive" in p._prompt.text and "Carry" in p._prompt.text, p._prompt.text)
	var gun: String = p.player.weapon
	await tap("reload")
	await ticks(20)
	ok("the second one picks them up", p.lift.carrying == MATE and p.player.hands_full and friend.humanoid.lifted)
	ok("the gun is put away", p.player.weapon == "")
	var hips: Vector3 = friend.humanoid._bone_pos("pelvis")
	var head: Vector3 = friend.humanoid._bone_pos("Head") if friend.humanoid._dst.find_bone("Head") >= 0 else friend.humanoid._bone_pos("neck_01")
	var back: Vector3 = p.player.humanoid.global_basis.z
	ok("they lie over a shoulder, head down behind", hips.y - p.player.global_position.y > 1.3 and head.y < hips.y - 0.25 and (head - hips).dot(back) > 0.2, [hips - p.player.global_position, head - hips])
	await from_side("lift_side", 2.8, 0.0)
	await from_side("lift_front", 0.9, 2.6)
	await from_side("lift_back", -1.2, -2.4)
	await shoot("lift_third")
	var start := here()
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(60)
	await from_side("lift_walk", 2.8, 0.6)
	await ticks(60)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	var pace := here().distance_to(start) / 2.0
	ok("one walks with them, and does not run", pace > 1.5 and pace < 4.5, pace)
	p.player.camera_rig.set_first_person(true)
	await ticks(40)
	await shoot("lift_first")
	p.player.camera_rig.set_first_person(false)
	mate_at = here()  # As the server says.
	await ticks(10)
	ok("the key now sets them down", "Set" in p._prompt.text and "down" in p._prompt.text, p._prompt.text)
	await tap("interact")
	await ticks(20)
	ok("it does", p.lift.carrying == 0 and not friend.humanoid.lifted and not friend.humanoid.top_level and p.player.weapon == gun, p.player.weapon)
	ok("they lie on the ground again", friend.humanoid._bone_pos("pelvis").y - friend.global_position.y < 0.6, friend.humanoid._bone_pos("pelvis").y - friend.global_position.y)
	await from_side("lift_set_down", 1.6, -2.2)
	await tap("reload")
	await ticks(10)
	mate_words = {"dn": false, "w": "ak"}
	await ticks(30)
	ok("who is up again is let go", p.lift.carrying == 0 and not friend.humanoid.lifted)
	mate_words = {"dn": true, "w": ""}
	await ticks(60)
	await tap("reload")
	await ticks(10)
	ok("(carrying again)", p.lift.carrying == MATE)
	await tap("attack")
	await ticks(10)
	ok("reaching for a gun drops them", p.lift.carrying == 0)
	mate_words = {}
	await ticks(60)


func _carried() -> void:
	p.player.go_down()
	await ticks(60)
	# The second player picks this one up and walks off.
	Net.local_id = 3
	mate_at = here() + Vector3(1, 0, 0)
	mate_words = {"lf": 3, "w": "", "s": 3.0}
	var from := here()
	for i in 90:
		mate_at += Vector3(0.05, 0, 0)
		await ticks(1)
	var friend: Node3D = p.remotes[MATE]
	ok("who is carried goes along", p.player.global_position.distance_to(friend.global_position) < 0.4 and here().distance_to(from) > 3.0, here() - from)
	ok("over their shoulder", p.player.humanoid.lifted and p.player.humanoid._bone_pos("pelvis").y - friend.global_position.y > 1.2, p.player.humanoid._bone_pos("pelvis") - friend.global_position)
	ok("and is told by whom", "carrying you" in p._prompt.text, p._prompt.text)
	var at: Vector3 = friend.global_position
	eye.look_at_from_position(at + Vector3(1.2, 1.5, 2.8), at + Vector3.UP * 1.05)
	eye.current = true
	await shoot("lifted_side")
	p.player.camera_rig.camera.current = true
	await shoot("lifted_view")
	mate_words = {}
	await ticks(30)
	ok("set down, their body is their own again", not p.player.humanoid.lifted and not p.player.humanoid.top_level and p.player.dying)
	Net.local_id = 0
	p.player.revive(40.0)
	await ticks(150)
	ok("and gets up", p.player.humanoid._bone_pos("Head" if p.player.humanoid._dst.find_bone("Head") >= 0 else "neck_01").y - p.player.global_position.y > 1.2, p.player.humanoid._bone_pos("neck_01") - p.player.global_position)


func tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await ticks(2)


func from_side(title: String, right: float, ahead: float) -> void:
	var body: Basis = p.player.humanoid.global_basis.orthonormalized()
	var at: Vector3 = p.player.global_position
	eye.look_at_from_position(at + body.x * -right - body.z * ahead + Vector3.UP * 1.5, at + Vector3.UP * 1.05)
	eye.current = true
	await shoot(title)
	p.player.camera_rig.camera.current = true
	await get_tree().process_frame


func shoot(title: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(title + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false
	print("shot ", title)
