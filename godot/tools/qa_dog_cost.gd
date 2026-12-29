extends "res://tools/qa_dog_pack.gd"
## What four dogs beside the player cost, in frames a second. In one and the same run they are there
## for some seconds and gone for some, over and over, so that nothing else can differ. Needs a screen:
## godot --path godot res://tools/qa_dog_cost.tscn -- --no-signin [--rounds=10]

const TURN := 2.5
const SETTLE := 0.6
const SPOTS := {"town": [&"main_street", 0.0, 8.0], "city": [&"kelp_bay_city", 0.0, 10.0]}

var rounds := 10
var _times := {}


func _ready() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rounds="):
			rounds = int(arg.trim_prefix("--rounds="))
	_clean_up()
	Career.use_qa_account("qa_wildlife_dogs")
	Save.path = FILES[0]
	TradeSave.path = FILES[1]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	clear_all()
	w._loose = false
	for spot: String in SPOTS:
		await _measure(spot, Places.stand(SPOTS[spot]))
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("DONE")
	get_tree().quit()


func _measure(spot: String, at: Vector3) -> void:
	meadow = at
	await begin()
	await get_tree().create_timer(6.0).timeout  # Until the place is all there.
	var sums := {false: 0.0, true: 0.0}
	var frames := {false: 0, true: 0}
	var worst := {false: 0.0, true: 0.0}
	for turn in rounds * 2:
		var with := turn % 2 == 1
		w.load_state({})
		if with:
			for i in 4:
				own(["shepherd", "husky", "collie", "lab"][i], Vector3(2.5 - i * 1.6, 0, -3.0 + i * 0.7), i)
		var gone := 0.0
		var last := Time.get_ticks_usec()
		while gone < TURN + SETTLE:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var took := (now - last) / 1.0e6
			last = now
			gone += took
			# Round in a circle, so that the dogs have somewhere to go.
			var way := Vector2.from_angle(Time.get_ticks_msec() * 0.0004) * 4.0
			p.player.global_position = p.zone.to_global(on_land(at + Vector3(way.x, 0, way.y)))
			if gone > SETTLE:
				sums[with] += took
				frames[with] += 1
				worst[with] = maxf(worst[with], took)
	var before: float = sums[false] / frames[false] * 1000.0
	var after: float = sums[true] / frames[true] * 1000.0
	print("COST %s  without %.2f ms (%.0f fps)  with four dogs %.2f ms (%.0f fps)  difference %.2f ms  worst %.1f / %.1f ms" % [spot, before, 1000.0 / before, after, 1000.0 / after, after - before, worst[false] * 1000.0, worst[true] * 1000.0])
