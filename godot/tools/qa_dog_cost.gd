extends "res://tools/qa_dog_pack.gd"
## What dogs beside the player cost, and a full farm at a full base, in frames a second. In one and the
## same run they are there for some seconds and gone for some, over and over, so that nothing else can
## differ. Needs a screen, and saves of its own:
## godot --path godot res://tools/qa_dog_cost.tscn -- --no-signin [--rounds=10] [--only=town,city,farm]

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")
const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const LAYOUT := ["turret", "armory", "gunsmith", "turret", "garage", "vault", "generator", "turret", "home", "tower", "tower", "tower", "garden", "greenhouse", "garden", "water"]
const PACK := ["shepherd", "husky", "collie", "lab", "rottweiler", "terrier", "greyhound", "bloodhound"]
const BASE_FILE := "user://qa_dog_cost_base.json"

const TURN := 2.5
const SETTLE := 0.6
const SPOTS := {"town": [&"main_street", 0.0, 8.0], "city": [&"kelp_bay_city", 0.0, 10.0]}

var rounds := 10
var only := PackedStringArray()


func _ready() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rounds="):
			rounds = int(arg.trim_prefix("--rounds="))
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	_clean_up()
	BaseSave.path = BASE_FILE
	BaseSave.wipe()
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
		if only.is_empty() or spot in only:
			for many: int in [4, 8]:  # As many as walk along, and as many as can be kept.
				await _measure("%s, %d dogs" % [spot, many], Places.stand(SPOTS[spot]), _dogs.bind(many))
	if only.is_empty() or "farm" in only:
		await _farm()
	BaseSave.wipe()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("DONE")
	get_tree().quit()


func _dogs(with: bool, many: int) -> void:
	w.load_state({})
	if with:
		for i in many:
			own(PACK[i], Vector3(2.5 - (i % 4) * 1.6, 0, -3.0 - (i / 4) * 1.4 + (i % 4) * 0.7), i)


## Everything a base can have. Without the farm its four plots are bare ground.
func _farm() -> void:
	var bases: Bases = p.player_bases
	var spot := Vector3.ZERO
	for guess: Vector3 in [Places.stand([&"main_street", 70.0, 55.0]), Places.stand([&"camp", 48.0, 36.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	meadow = on_land(spot + Vector3(0, 0, 3.4))
	await begin()
	await get_tree().create_timer(4.0).timeout
	if not bases.plant_core(spot):
		print("COST no base: ", bases.last_error)
		return
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	bases.walls_tier = 3
	await _measure("farm", spot + Vector3(0.5, 0, 11), _beds.bind(bases))


func _beds(with: bool, bases: Bases) -> void:
	bases._bays.clear()
	bases._farm.clear()
	for i in LAYOUT.size():
		if i < 12 or with:
			bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": 3}
	if with:
		for bay: int in [12, 13, 14]:
			var beds := []
			for i in Farm.BEDS[2]:
				beds.append([(i + bay) % Farm.CROPS.size(), 0.9, 1000.0])
			bases._farm[str(bay)] = {"at": Farm.now(), "beds": beds}
		bases._farm["15"] = {"at": Farm.now(), "water": 30.0, "food": 100.0}
	bases._stood_at = Vector3.INF
	bases._raise()


## `change` puts it there, or takes it away.
func _measure(spot: String, at: Vector3, change: Callable) -> void:
	meadow = at
	await begin()
	await stand_at(meadow, meadow + Vector3(0, 0, -1))
	await get_tree().create_timer(6.0).timeout  # Until the place is all there.
	var sums := {false: 0.0, true: 0.0}
	var frames := {false: 0, true: 0}
	var worst := {false: 0.0, true: 0.0}
	for turn in rounds * 2:
		var with := turn % 2 == 1
		change.call(with)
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
	print("COST %s  without %.2f ms (%.0f fps)  with %.2f ms (%.0f fps)  difference %.2f ms  worst %.1f / %.1f ms" % [spot, before, 1000.0 / before, after, 1000.0 / after, after - before, worst[false] * 1000.0, worst[true] * 1000.0])
