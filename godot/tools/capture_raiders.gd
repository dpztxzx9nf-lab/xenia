extends "res://tools/qa_raider_minds.gd"
## Stills of raiders who are hit, down, dragged, seen to, on their knees and behind cover.
## xvfb-run godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_raiders.tscn -- --no-signin --out=<folder> [--only=ground,drag,yield,cover]

var out := "user://"
var only := ""
var cam := Camera3D.new()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	seed(5)
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	m = p.get_node("Raiders")
	clear_all()
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	var day: float = p.player_bases.watch.attacks.siege.day.call()
	p.zone.atmosphere._seconds = p.zone.atmosphere._seconds - fposmod(p.zone.atmosphere._seconds, day) + day * 0.52
	p.zone.atmosphere.snap()
	cam.fov = 50.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	for layer: Node in p.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	put(town(OPEN.x, 66.0))
	await ticks(400)  # The far road is drawn too high at first.
	for part: Array in [["ground", _ground], ["drag", _drag], ["yield", _yield], ["cover", _behind]]:
		if only == "" or only == part[0]:
			tidy()
			_clear_walls()
			await part[1].call()
	get_tree().quit()


func still(title: String, one: Node3D, off: Vector3, high := 0.6) -> void:
	cam.current = true
	var at := one.global_position + Vector3.UP * high
	cam.look_at_from_position(one.global_position + off, at)
	cam.force_update_transform()
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
	RenderingServer.render_loop_enabled = false


func _ground() -> void:
	put(town(OPEN.x, 66.0))
	var squad := squad_at(36.0, [Role.RIFLEMAN, Role.SCOUT])
	await ticks(30)
	var one: Npc = squad.members[1]
	squad.tactics._help_wait = 99.0
	hit(one, 3.2, Zombie.Zone.LEGS)
	await ticks(70)
	await still("down", one, Vector3(2.2, 1.4, 1.6), 0.2)
	hit(one, 9.0, Zombie.Zone.BODY)
	await ticks(50)
	await still("dead_on_the_ground", one, Vector3(2.2, 1.6, 1.6), 0.2)


func _drag() -> void:
	put(town(OPEN.x, 66.0))
	wall(OPEN.x - 3.0, 31.0, Vector3(3.0, 1.1, 0.5))
	var squad := squad_at(36.0, [Role.RIFLEMAN, Role.SCOUT])
	await ticks(20)
	var one: Npc = squad.members[1]
	known(squad)
	squad.tactics._help_wait = 0.0
	one.go_down()
	await while_hale(func() -> bool: return one.state == Npc.State.HELD, 12.0)
	await ticks(80)
	var friend: Npc = squad.tactics.helper
	if friend:
		await still("drag_side", friend, one.global_basis.x * 2.6 + Vector3.UP * 1.3, 0.5)
		await still("drag_front", friend, one.global_basis.z * -2.9 + one.global_basis.x * 1.2 + Vector3.UP * 1.5, 0.5)
		await while_hale(func() -> bool: return friend._treated > 2.0, 14.0)
		await still("seen_to", friend, one.global_basis.x * 2.6 + Vector3.UP * 1.3, 0.5)


func _yield() -> void:
	put(town(OPEN.x, 48.0))
	var squad := squad_at(40.0, [Role.RIFLEMAN])
	await ticks(20)
	var one: Npc = squad.leader()
	one.yield_now()
	await ticks(60)
	await still("yields", one, one.global_basis.z * -2.6 + one.global_basis.x * 1.2 + Vector3.UP * 1.4, 0.7)
	one._kneel_left = 0.0
	await ticks(50)
	await still("runs", one, one.global_basis.x * 3.2 + Vector3.UP * 1.4, 0.9)


func _behind() -> void:
	put(town(OPEN.x, 62.0))
	wall(OPEN.x + 1.0, 37.0, Vector3(2.4, 2.6, 0.5))
	wall(OPEN.x - 4.0, 36.0, Vector3(2.4, 1.0, 0.5))
	await ticks(3)
	var squad := squad_at(32.0, [Role.RIFLEMAN, Role.SCOUT])
	known(squad)
	await while_hale(func() -> bool: return squad.members.all(func(one: Npc) -> bool: return one.in_cover and one._settled), 12.0)
	await still("cover", squad.leader(), Vector3(5.0, 2.6, -5.0), 1.0)
	await while_hale(func() -> bool: return squad.members.any(func(one: Npc) -> bool: return one.fired_for > 3.4), 8.0)
	await still("cover_fires", squad.leader(), Vector3(5.0, 2.6, -5.0), 1.0)
