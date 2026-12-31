extends "res://tools/qa_team_jobs.gd"
## Pictures of the jobs for two at a holdout, with a second player who is only drawn:
## xvfb-run -a godot --path godot --fixed-fps 60 res://tools/capture_team_jobs.tscn -- --no-signin --out=DIR [--only=cell]

const MATE := 7

var out := "/tmp/shots"
var only := ""
var eye := Camera3D.new()
var mate_at := Vector3.ZERO  # In world metres.
var mate_yaw := 0.0
var mate_words := {}


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
		if word.begins_with("--only="):
			only = word.trim_prefix("--only=")
	Career.use_qa_account("capture_team_jobs")
	Boot.player_skin = "drift"
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	add_child(eye)
	eye.fov = 55
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(30)
	hold = p.get_node("PoiHoldouts")
	hold.fast = true
	var friend: Node3D = p._remote_for(MATE)
	friend.apply_look({"skin": "pace"})
	p.zone.atmosphere.set_time_of_day(16.0)
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	for part: String in ["cell", "breakers", "store", "night"]:
		if only == "" or part in only.split(","):
			await call("_film_" + part)
	print("DONE")
	get_tree().quit()


func _physics_process(_delta: float) -> void:
	if p and p.remotes.has(MATE):
		var at: Vector3 = p.zone.to_global(mate_at)
		var turn := Quaternion(Vector3.UP, mate_yaw)
		p.remotes[MATE].push_state({"p": [at.x, at.y, at.z], "q": [turn.x, turn.y, turn.z, turn.w], "fl": true, "w": "ak"}.merged(mate_words, true))


func _film_cell() -> void:
	await _begin(2)
	var rack := Sites.rack_of(0)
	var turn := Basis(Vector3.UP, Sites.rack_yaw_of(0))
	mate_at = Sites.stand_of(0) + Vector3(-1.5, 0.1, 1.5)
	await _stand_at(rack, Sites.rack_yaw_of(0), 1.0)
	await ticks(60)
	await shoot("cell_rack_third")
	await from(rack + turn * Vector3(1.4, 1.7, 2.6), rack + Vector3.UP * 0.8, "cell_rack")
	hold.do_job("take")
	put(rack + turn * Vector3(0, 0.12, 5))
	await ticks(60)
	await shoot("cell_carry_third")
	var me := here()
	var ahead: Vector3 = -p.player.camera_rig.camera.global_basis.z.slide(Vector3.UP).normalized()
	await from(me + ahead * 2.6 + ahead.cross(Vector3.UP) * 1.2 + Vector3.UP * 1.5, me + Vector3.UP * 1.0, "cell_carry_front")
	Input.action_press("move_forward")
	await ticks(35)
	me = here()
	await from(me + ahead.cross(Vector3.UP) * 3.0 + Vector3.UP * 1.3, me + Vector3.UP * 0.9, "cell_walk_side")
	Input.action_release("move_forward")
	p.player.camera_rig.set_first_person(true)
	put(rack + turn * Vector3(0, 0.12, 5))
	await ticks(50)
	await shoot("cell_carry_first")
	p.player.camera_rig.set_first_person(false)
	hold.do_job("drop")
	await ticks(20)
	me = p.zone.to_local(hold.view.cells[0].global_position)
	await from(me + Vector3(1.0, 1.2, 1.6), me, "cell_lying")
	# The second player has it.
	var job: TeamJob = hold.job()
	job.cell = TeamJob.Cell.CARRIED
	job.carrier = MATE
	mate_words = {"w": ""}
	put(Sites.stand_of(0) + Vector3(0.3, 0.12, 2.0))
	mate_at = Sites.stand_of(0) + Vector3(3.5, 0.05, 6.0)
	mate_yaw = PI * 0.8
	await ticks(90)
	await from(mate_at + Vector3(1.2, 1.5, 2.4).rotated(Vector3.UP, mate_yaw + PI), mate_at + Vector3.UP, "cell_mate")
	mate_words = {}
	job.act("fit", MATE, Sites.stand_of(0), false)
	await ticks(20)


func _film_breakers() -> void:
	await _begin(3)
	var rack := Sites.rack_of(0)
	var turn := Basis(Vector3.UP, Sites.rack_yaw_of(0))
	mate_at = Sites.stand_of(0) + Vector3(-1.5, 0.1, 1.5)
	await _stand_at(rack, Sites.rack_yaw_of(0), 1.0)
	await ticks(40)
	await from(rack + turn * Vector3(0.9, 1.5, 1.9), rack + Vector3.UP * 1.0, "breaker_down")
	hold.do_job("far")
	await ticks(20)
	await from(rack + turn * Vector3(0.9, 1.5, 1.9), rack + Vector3.UP * 1.0, "breaker_up")
	put(rack + turn * Vector3(0, 0.12, 5))
	face(p.zone.to_global(Sites.stand_of(0)) - p.player.global_position)
	await ticks(50)
	await shoot("breaker_run")
	hold.jobs[0].done = true


func _film_store() -> void:
	await _begin(4)
	while hold.running():
		if hold.phase == Holdouts.Phase.LIVE:
			hold.clear_wave()
		await ticks(4)
	var store := Sites.store_of(0)
	var turn := Basis(Vector3.UP, Sites.store_yaw_of(0))
	hold.rules.doors.rows[0]["many"] = 2
	mate_at = store + turn * Vector3(-0.7, 0.05, 1.5)
	mate_yaw = Sites.store_yaw_of(0) + 0.2
	await _stand_at(store, Sites.store_yaw_of(0), 1.1)
	await ticks(60)
	await shoot("store_third")
	await from(store + turn * Vector3(2.4, 1.8, 4.2), store + Vector3.UP * 1.0, "store_shut")
	Input.action_press("interact")
	hold.rules.doors.rows[0]["at"][MATE] = true
	mate_words = {"w": ""}
	await ticks(30)
	await shoot("store_prying")
	await from(store + turn * Vector3(2.2, 1.6, 2.6), store + turn * Vector3(0, 1.0, 1.0), "store_prying_side")
	p.player.camera_rig.set_first_person(true)
	await ticks(30)
	await shoot("store_prying_first")
	p.player.camera_rig.set_first_person(false)
	await ticks(60 * 7)
	Input.action_release("interact")
	await ticks(50)
	await from(store + turn * Vector3(1.8, 1.8, 4.6), store + turn * Vector3(0, 0.7, 0.6), "store_open")
	await shoot("store_open_third")
	hold.reset()


func _film_night() -> void:
	p.zone.atmosphere.set_time_of_day(23.0)
	await _film_cell()


func from(at: Vector3, to: Vector3, title: String) -> void:
	eye.look_at_from_position(p.zone.to_global(at), p.zone.to_global(to))
	var was := get_viewport().get_camera_3d()
	eye.current = true
	await shoot(title)
	was.current = true
	await get_tree().process_frame


func shoot(title: String) -> void:
	get_tree().paused = true
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var night := "night_" if p.zone.atmosphere.time_of_day > 20.0 else ""
	get_viewport().get_texture().get_image().save_jpg(out.path_join(night + title + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false
	get_tree().paused = false
	print("shot ", title)
