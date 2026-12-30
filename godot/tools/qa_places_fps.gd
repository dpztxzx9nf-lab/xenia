extends Node
## Frame rates at Kelp Bay City beside those at Main Town and the harbor, with the packs of each place awake.
## Needs a real graphics card and a window; use a scratch copy of the game and isolated saves:
##   godot --path godot --resolution 1920x1080 res://tools/qa_places_fps.tscn -- --no-signin --play-host=127.0.0.1 --play-port=7799

const CalmSky := preload("res://tools/calm_sky.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const CITY := &"kelp_bay_city"
const TOWN := &"main_street"
const PORT := &"kelp_bay_port"
const HOMES := &"maple_heights"
const FARMS := &"millbrook"
const MINE := &"cinder_ridge"
const GULCH := &"silver_gulch"
const COVE := &"gull_cove"
## Name, pad, where the player stands, what they look at.
const SPOTS: Array[Array] = [
	["town plaza", TOWN, Vector2(-9, 10), Vector2(-34, -4)], ["whole town", TOWN, Vector2(60, 30), Vector2(-20, -20)], ["harbor", PORT, Vector2(8, -10), Vector2(-20, 60)],
	["city avenue", CITY, Vector2(2, 74), Vector2(4, -60)], ["city crossing", CITY, Vector2(-62, 3), Vector2(60, -14)], ["city square", CITY, Vector2(20, -12), Vector2(56, -50)],
	["city shops", CITY, Vector2(86, 10), Vector2(103, 50)], ["city from the road", CITY, Vector2(-230, -30), Vector2(0, 0)],
	["suburb crescent", HOMES, Vector2(139, 90), Vector2(140, 20)], ["suburb school", HOMES, Vector2(-44, -8), Vector2(-72, 34)], ["suburb way in", HOMES, Vector2(58, 172), Vector2(40, 90)], ["suburb park", HOMES, Vector2(44, 30), Vector2(80, 20)],
	["farm street", FARMS, Vector2(3, 74), Vector2(-3, -30)], ["farm corn", FARMS, Vector2(24, -134), Vector2(60, -138)], ["farm yard", FARMS, Vector2(116, -80), Vector2(142, -98)],
	["mine street", MINE, Vector2(3, 118), Vector2(-3, -30)], ["mine pit", MINE, Vector2(112, -10), Vector2(80, -60)], ["mine tunnel", MINE, Vector2(-34, -75), Vector2(-90, -75)],
	["gulch street", GULCH, Vector2(-96, 3), Vector2(20, -3)], ["gulch square", GULCH, Vector2(12, -2), Vector2(-30, 16)],
	["cove street", COVE, Vector2(2, -100), Vector2(0, 60)], ["cove quay", COVE, Vector2(-18, 126), Vector2(70, 110)]]
const FRAMES := 600


func _ready() -> void:
	var p: Node = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(120)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	CalmSky.hold(get_tree())
	p.zone.atmosphere.paused = true
	p.zone.atmosphere.set_time_of_day(10.0)
	p.zone.atmosphere.snap()
	print("COST GPU %s  size %s" % [RenderingServer.get_video_adapter_name(), get_viewport().size])
	for spot: Array in SPOTS:
		p.player.max_health = 1e9
		p.player.health = 1e9
		var at := Places.stand([spot[1], spot[2].x, spot[2].y])
		var to := Places.stand([spot[1], spot[3].x, spot[3].y])
		p.player.global_position = p._open_ground(at)
		p.player.velocity = Vector3.ZERO
		p._snap_footing()
		await _wait(30)
		p.player.camera_rig.yaw = atan2(at.x - to.x, at.z - to.z)
		p.player.camera_rig.pitch = 0.0
		p.player.look_yaw = p.player.camera_rig.yaw
		# The ground, the plants and the shadows of this place finish loading.
		await get_tree().create_timer(9.0).timeout
		var gaps: Array[float] = []
		var before := Time.get_ticks_usec()
		for i in FRAMES:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			gaps.append((now - before) / 1000.0)
			before = now
		var sum := 0.0
		for gap in gaps:
			sum += gap
		gaps.sort()
		print("COST %-20s fps %.0f  middle %.2f ms  p99 %.2f ms  infected %d  draws %d  triangles %d" % [spot[0], FRAMES * 1000.0 / sum, gaps[FRAMES / 2], gaps[int(FRAMES * 0.99)],
			get_tree().get_nodes_in_group(&"zombies").size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
