extends "res://tools/qa_open_world.gd"
## The sound of the live world: what every kind of floor says, who can be heard walking, how the
## infected are placed by ear, and what the country does by day, by night and in the wind.
##   godot --headless --path godot res://tools/qa_world_sound.tscn -- --no-signin
## Add --part=floors, --part=ears or --part=sky to run a third of it, side by side, and
## --record=DIR to also write what each situation sounds like, as .wav files.

const Ambience := preload("res://scripts/region_ambience.gd")
const Remote := preload("res://scripts/remote_player.gd")

var zone: Node3D:
	get:
		return p.zone
var tap := AudioEffectCapture.new()
var record := ""
var ended := 0  # A script error stops a check early without failing it.


func _ready() -> void:
	Engine.max_fps = 120
	seed(11)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--record="):
			record = arg.trim_prefix("--record=")
	# WorldSfx says nothing without a screen. Here it has to speak.
	WorldSfx.silent = false
	WorldSfx._ready()
	tap.buffer_length = 30.0
	AudioServer.add_bus_effect(0, tap)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	clear_all()
	p.player._audio.silent = true  # Its chimes would be louder than what is measured here.
	var parts := {"floors": [_check_floors], "ears": [_check_loops, _check_ears, _check_turns, _check_friend], "sky": [_check_sky, _check_mix, _check_cost]}
	var ran := 0
	for part: String in parts:
		if "--part=" + part in OS.get_cmdline_user_args() or not "--part=" in " ".join(OS.get_cmdline_user_args()):
			for check: Callable in parts[part]:
				await check.call()
				ran += 1
	ok("every check ran to its end", ran > 0 and ran == ended, [ran, ended])
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


# Tools

func _db(value: float) -> float:
	return linear_to_db(maxf(value, 0.00001))


## What reached the speakers: [peak, loudness, share of the left ear, loudness above 2 kHz].
func _read(named := "") -> Array[float]:
	var heard := tap.get_buffer(tap.get_frames_available())
	var peak := 0.0
	var left := 0.0
	var right := 0.0
	var sharp := 0.0
	var held := 0.0
	var ease_by := 1.0 - exp(-TAU * 2000.0 / AudioServer.get_mix_rate())
	for frame in heard:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		left += frame.x * frame.x
		right += frame.y * frame.y
		var mid := (frame.x + frame.y) * 0.5
		held += (mid - held) * ease_by
		sharp += (mid - held) * (mid - held)
	var count := maxf(heard.size(), 1.0)
	if record != "" and named != "":
		_write(named, heard)
	return [_db(peak), _db(sqrt((left + right) * 0.5 / count)), left / maxf(left + right, 1e-12), _db(sqrt(sharp / count))]


func _write(named: String, heard: PackedVector2Array) -> void:
	var bytes := PackedByteArray()
	bytes.resize(heard.size() * 4)
	for i in heard.size():
		bytes.encode_s16(i * 4, int(clampf(heard[i].x, -1.0, 1.0) * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(clampf(heard[i].y, -1.0, 1.0) * 32767.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.stereo = true
	made.mix_rate = int(AudioServer.get_mix_rate())
	made.data = bytes
	made.save_to_wav(record.path_join(named + ".wav"))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _hush(on: bool) -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Ambient"), on)


func _ambience() -> Node:
	return p.get_node("RegionAmbience")


func _eye() -> Transform3D:
	return p.get_viewport().get_camera_3d().global_transform


## Seen from the camera: metres to the right, up and ahead.
func _from_eye(right: float, up: float, ahead: float) -> Vector3:
	var eye := _eye()
	var flat := (-eye.basis.z).slide(Vector3.UP).normalized()
	return eye.origin + flat.cross(Vector3.UP) * right + Vector3.UP * up + flat * ahead


# Checks

func _check_loops() -> void:
	for clip: String in ["air_wind", "air_night"]:
		var made: AudioStreamWAV = load("res://audio/soundscape/%s.wav" % clip)
		ok("%s goes round" % clip, made.loop_mode == AudioStreamWAV.LOOP_FORWARD, made.get_length())
	ended += 1


## A place in the country where the ground is what is asked for.
func _find(kind: String) -> Vector3:
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var around := {"sand": Vector2(3900, 300), "snow": Vector2(0, -5200), "water": Vector2(zone.field.river_x(0.0), 0.0)}
	var middle: Vector2 = around.get(kind, Vector2(400, 300))
	for i in 6000:
		var spread := 40.0 if kind == "water" else 200.0 + i * 0.3
		var at := middle + Vector2(dice.randfn(0.0, spread), dice.randfn(0.0, spread))
		var spot := Vector3(at.x, zone.height_at(at.x, at.y), at.y)
		if zone.field.slope_at(at.x, at.y) > (0.7 if kind == "water" else 0.25) or kind == "water" and zone.field.river_level(at.y) - spot.y > 0.6:
			continue
		if zone.ground_kind(zone.to_global(spot)) == kind:
			return spot
	return Vector3.INF


func _check_floors() -> void:
	var places := {"grass": _find("grass"), "gravel": _find("gravel"), "sand": _find("sand"), "snow": _find("snow"), "water": _find("water"),
		"concrete": Places.stand([&"main_street", 0.0, 6.0])}
	for kind: String in places:
		var spot: Vector3 = places[kind]
		ok("there is %s to walk on" % kind, spot.is_finite(), spot)
		if not spot.is_finite():
			continue
		put(spot + Vector3.UP * 0.1)
		await ticks(20)
		clear_all()
		ok("standing on %s" % kind, WorldSfx.surface_under(p.player) == kind, [WorldSfx.surface_under(p.player), here(), p.player.is_on_floor()])
		_hush(true)
		tap.clear_buffer()
		Input.action_press("move_forward")
		await _wait(3.0)
		Input.action_release("move_forward")
		var heard := _read("steps_" + kind)
		ok("walking on %s is heard" % kind, heard[0] > -42.0 and heard[0] < -6.0, heard)
		if kind == "concrete":
			await _wait(0.5)
			var dragged := [WorldSfx.zombie_step(p.player.global_position, true), WorldSfx.zombie_step(p.player.global_position, true)]
			ok("a crowd dragging its feet over concrete takes turns", dragged == [true, false], dragged)
	# Floors that were built. Their bodies hold many shapes, each with its own floor.
	var said := {}
	for site: Array in [[&"kelp_bay_port", "pier", "wood"], [&"fire_lookout", "lookout deck", "wood"], [&"kelp_bay_port", "container", "metal"], [&"kelp_bay_port", "quay", "concrete"]]:
		var pad: Dictionary = zone.field.poi(site[0])
		var made := PoiKits.build(zone.field, pad, PoiBuilder.SOLID)
		var named: String = {"pier": "MainPier", "lookout deck": "LookoutTower", "container": "UpperYard", "quay": "Quay"}[site[1]]
		var spot := Vector3.INF
		var along := Vector3.BACK
		for solid in made.solids:  # The highest: another may stand on the first.
			if solid["group"] != StringName(named) or not solid.has("size") or minf(solid["size"].x, solid["size"].z) < 2.0 or solid["tread"] != StringName(site[2]):
				continue
			var top: float = pad["height"] + solid["xf"].origin.y + solid["size"].y * 0.5
			if not spot.is_finite() or top > spot.y:
				spot = Vector3(pad["x"] + solid["xf"].origin.x, top, pad["z"] + solid["xf"].origin.z)
				along = solid["xf"].basis.x if solid["size"].x > solid["size"].z else solid["xf"].basis.z
		put(spot + Vector3.UP * 0.1)
		p.player.global_position = zone.to_global(spot + Vector3.UP * 0.1)
		for i in 240:
			await get_tree().physics_frame
			if i > 20 and p.player.is_on_floor():
				break
		said[site[1]] = WorldSfx.surface_under(p.player)
		if record != "":
			tap.clear_buffer()
			face(along)  # Down its longer side, so as not to walk off it at once.
			Input.action_press("move_forward")
			await _wait(1.8 if site[1] == "container" else 2.5)
			Input.action_release("move_forward")
			_read("steps_" + site[1])
		ok("the %s sounds like %s" % [site[1], site[2]], said.get(site[1]) == site[2], [said.get(site[1]), here(), p.player.is_on_floor()])
	_hush(false)
	ended += 1


func _open_field() -> void:
	put(_find("grass") + Vector3.UP * 0.1)
	await ticks(30)
	clear_all()
	await ticks(5)


func _groan(at: Vector3, named := "") -> Array[float]:
	await _wait(1.9)
	seed(4)
	WorldSfx._last_take["zombie_groan"] = 3
	tap.clear_buffer()
	WorldSfx._last_groan_ms = -10000
	WorldSfx.zombie_groan(at)
	await _wait(1.4)
	return _read(named)


func _check_ears() -> void:
	await _open_field()
	_hush(true)
	var left := await _groan(_from_eye(-8, 0, 1), "groan_left")
	var right := await _groan(_from_eye(8, 0, 1), "groan_right")
	var ahead := await _groan(_from_eye(0, 0, 8), "groan_ahead")
	var behind := await _groan(_from_eye(0, 0, -8), "groan_behind")
	var far := await _groan(_from_eye(0, 0, 24))
	ok("one on the left is in the left ear", left[2] > 0.8, left)
	ok("one on the right is in the right ear", right[2] < 0.2, right)
	ok("one straight ahead is in both", absf(ahead[2] - 0.5) < 0.12, ahead)
	ok("one behind has less edge than one ahead", behind[3] - behind[1] < ahead[3] - ahead[1] - 1.5, [behind, ahead])
	ok("a far one is fainter", far[1] < ahead[1] - 6.0, [far[1], ahead[1]])
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(30, 12, 0.3)
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = _from_eye(0, 0, 5)
	wall.look_at(_eye().origin)
	await ticks(3)
	ok("a wall is noticed", WorldSfx.ear_bus(_from_eye(0, 0, 8)) == WorldSfx.WALLED)
	var walled := await _groan(_from_eye(0, 0, 8), "groan_behind_wall")
	ok("one behind a wall is dull and fainter", walled[1] < ahead[1] - 3.0 and walled[3] < ahead[3] - 10.0, [walled, ahead])
	wall.queue_free()
	await ticks(3)
	_hush(false)
	ended += 1


## The nearest must be heard, however many groan further off.
func _check_turns() -> void:
	_hush(true)
	await _wait(2.0)
	var close := 0
	for i in 60:
		for k in 12:
			WorldSfx.zombie_groan(_from_eye(randf_range(-60, 60), 0, 70 + k))
		close += int(WorldSfx.zombie_groan(_from_eye(4, 0, 6)))
		await _wait(0.05)
	ok("a crowd out of earshot takes no turns", close >= 3, close)
	await _wait(1.5)
	# A real one that stands still still gives itself away, and so does its swing.
	var zombie: CharacterBody3D = p._make_zombie(900001, _from_eye(3, -1.5, 5), true, 0, false, 0, 0, 0.0)
	zombie.target_position = zombie.global_position
	tap.clear_buffer()
	await _wait(6.0)
	var still := _read("zombie_standing_still")
	ok("one that stands still is heard close by", still[0] > -48.0, still)
	tap.clear_buffer()
	zombie.swing_out()
	await _wait(0.6)
	var swung := _read()
	ok("its swing is heard", swung[0] > -30.0, swung)
	zombie.queue_free()
	p._zombies.erase(900001)
	_hush(false)
	ended += 1


## Somebody else walking past.
func _check_friend() -> void:
	# Nothing else may be heard: no squad far away, no drop on its way down.
	_ambience()._gunfire_wait = 1e6
	_ambience()._volleys = 0
	var drops := p.get_node_or_null(^"SupplyDrops")
	if drops:
		drops.process_mode = Node.PROCESS_MODE_DISABLED
	_hush(true)
	var friend: Node3D = Remote.new()
	add_child(friend)
	await _wait(0.4)
	var heard := await _pass_by(friend, 4.5, 4.0, {}, "friend_walks_past")
	ok("a friend's steps are heard", heard[0] > -40.0, heard)
	await _wait(1.0)
	tap.clear_buffer()
	var loud := {}  # What else can be heard meanwhile.
	for i in 15:
		await _wait(0.1)
		for voice: Node in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false) + get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
			if voice.playing and voice.stream and voice.volume_db > -60.0:
				loud[str(voice.get_path())] = voice.stream.resource_path.get_file()
	heard = _read()
	ok("one whose messages stopped coming does not walk on the spot", heard[0] < -70.0, [heard, loud])
	heard = await _pass_by(friend, 1.2, 4.0, {"pr": true, "mt": "prone", "mw": 1.0})
	ok("a friend crawling is heard", heard[0] > -60.0, heard)
	await _wait(0.6)
	heard = await _pass_by(friend, 0.0, 2.0, {})  # Their own feet are still: the seat moves.
	ok("a friend in a vehicle does not run beside it", heard[0] < -70.0, heard)
	friend.set_process(false)
	friend.global_position = _from_eye(0, 0, 400)
	var booms := {}
	for kind: String in ["crossbow", "ak47"]:
		WorldSfx._cue_ms.erase("far_shots")
		friend._weapon = kind
		friend._render_shot({"from": [0.0, 0.0, 0.0]})
		booms[kind] = WorldSfx._cue_ms.has("far_shots")
	ok("a friend's gun is heard from afar, a crossbow is not", booms == {"crossbow": false, "ak47": true}, booms)
	friend.queue_free()
	_hush(false)
	ended += 1


## A friend goes from the left to the right, and says to be moving their own feet at `pace`.
func _pass_by(friend: Node3D, pace: float, seconds: float, also: Dictionary, named := "") -> Array[float]:
	var from := _from_eye(-9, 0, 5)
	var to := _from_eye(9, 0, 5)
	tap.clear_buffer()
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < seconds * 1000.0:
		var at := zone.to_local(from.lerp(to, (Time.get_ticks_msec() - began) / (seconds * 1000.0)))
		at.y = zone.height_at(at.x, at.z)
		at = zone.to_global(at)
		friend.push_state({"p": [at.x, at.y, at.z], "q": [0.0, 0.0, 0.0, 1.0], "s": pace, "fl": true, "w": ""}.merged(also))
		await _wait(0.05)
	return _read(named)


func _sky(hour: float, seconds: float, named: String) -> Array[float]:
	zone.atmosphere.set_time_of_day(hour)
	await _wait(Ambience.FADE + 0.8)
	tap.clear_buffer()
	await _wait(seconds)
	return _read(named)


func _check_sky() -> void:
	await _open_field()
	var air := _ambience()
	for song: Dictionary in air._songs:
		song["wait"] = 3.5
	var day := await _sky(11.0, 14.0, "valley_day")
	ok("no crickets at eleven in the morning", not air._night.playing)
	ok("a bird has sung", air._songs[0]["last"] >= 0)
	ok("the day is quiet but not silent", day[1] > -52.0 and day[1] < -24.0, day)
	for song: Dictionary in air._songs:
		song["wait"] = 4.0 if song["voice"].name == "Owl" else 9.0
	var night := await _sky(0.0, 14.0, "valley_night")
	ok("crickets at midnight", air._night.playing and night[1] > -50.0 and night[1] < -24.0, night)
	WorldSfx._cue_ms.erase("far_shots")
	var shots := 0
	tap.clear_buffer()
	for i in 3:
		shots += int(WorldSfx.far_shots(_from_eye(-300, 0, 350)))
		await _wait(2.6)
	ok("gunfire far off to the left", shots == 3, _read("distant_gunfire"))
	ok("none of it from next door, or from the far side of the map", not WorldSfx.far_shots(_from_eye(0, 0, 60)) and not WorldSfx.far_shots(_from_eye(0, 0, 3000)))
	zone.atmosphere.climate.force_state(WorldWeather.State.THUNDERSTORM, 0.5)
	var storm := await _sky(15.0, 9.0, "storm")
	ok("the wind is up in a storm", air._wind.playing and storm[1] > day[1] + 3.0 and storm[0] < -1.0, [storm, day, air._blow])
	zone.atmosphere.climate.release()
	put(p.VaultSites.HUB + Vector3.UP * 0.1)
	await ticks(60)
	await _wait(5.0)  # A howling storm takes over four seconds to fade.
	ok("no wind and no crickets under the ground", not air._wind.playing and not air._night.playing, air._open)
	ended += 1


## Infected coming in from all round, at night, with the country going on behind them.
func _check_mix() -> void:
	await _open_field()
	zone.atmosphere.set_time_of_day(0.0)
	await _wait(3.0)
	tap.clear_buffer()
	await _wait(3.0)
	var country := _read()
	var bodies: Array[CharacterBody3D] = []
	for i in 9:
		var out := Vector2.from_angle(TAU * i / 9.0)
		var at := _from_eye(out.x * 24, -1.5, out.y * 24)
		var zombie: CharacterBody3D = p._make_zombie(900010 + i, at, true, 0, false, 0, 0, 0.0)
		bodies.append(zombie)
	tap.clear_buffer()
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 11000:
		var share := (Time.get_ticks_msec() - began) / 11000.0
		for i in bodies.size():
			var out := Vector2.from_angle(TAU * i / 9.0) * lerpf(24.0, 3.0, minf(share * (1.0 + 0.05 * i), 1.0))
			bodies[i].target_position = _from_eye(out.x, -1.5, out.y)
			bodies[i].target_speed = 1.9
		await _wait(0.05)
	var crowd := _read("night_horde_closing_in")
	ok("infected close by stand out of the night", crowd[1] > country[1] + 6.0 and crowd[0] < -1.0, [crowd, country])
	for i in bodies.size():
		p._zombies.erase(900010 + i)
		bodies[i].queue_free()
	ended += 1


func _check_cost() -> void:
	var air := _ambience()
	var began := Time.get_ticks_usec()
	for i in 600:
		air._process(0.0069)
	var frame := (Time.get_ticks_usec() - began) / 600.0
	ok("the ambience costs next to nothing a frame", frame < 60.0, "%.1f us" % frame)
	began = Time.get_ticks_usec()
	for i in 300:
		WorldSfx.ground_at(p.player.global_position)
	ok("asking for a floor", (Time.get_ticks_usec() - began) / 300.0 < 300.0, "%.1f us" % ((Time.get_ticks_usec() - began) / 300.0))
	began = Time.get_ticks_usec()
	for i in 300:
		WorldSfx.ear_bus(_from_eye(5, 0, 9))
	ok("asking for a wall", (Time.get_ticks_usec() - began) / 300.0 < 120.0, "%.1f us" % ((Time.get_ticks_usec() - began) / 300.0))
	ended += 1
