extends Node3D
## Checks the soundscape and measures the real mix. It plays into the dummy driver, so it needs no speakers:
##   godot --headless --path godot res://tools/qa_soundscape.tscn
## Add -- and any of files, world, surfaces, guns, places, marks, course, vehicles or crowd to check only those.
## Add --record=DIR to also write what things in the world sound like, a few to a file.

const GUN := preload("res://scripts/gun_audio.gd")
const SFX := preload("res://scripts/world_sfx.gd")
const VEHICLE := preload("res://scripts/vehicles/vehicle_audio.gd")
const PROFILES := preload("res://scripts/vehicles/vehicle_profiles.gd")
const Box := preload("res://scripts/audio/sound_box.gd")
const Acoustics := preload("res://scripts/audio/acoustics_manager.gd")
const SOUNDSCAPE := "res://audio/soundscape/"


## The little of a vehicle that its sound looks at.
class Ride extends Node3D:
	var condition := preload("res://scripts/vehicles/vehicle_condition.gd").new()
	var body := preload("res://scripts/vehicles/vehicle_physics.gd").new()
	var vehicle_class := "dune_buggy"
	var profile: Dictionary
	var engine := 3
	var rpm := 900.0
	var throttle := 0.0
	var boosting := false
	var slip := 0.0
	var speed := 0.0
	var handbrake := false
	var brake := 0.0
	var paved := true
	var radio_on := false
	func grounded() -> bool:
		return true
	func top_speed_share() -> float:
		return absf(speed) / float(profile["top_speed"])


var _failed := 0
var _finished := 0
var _sfx: Node
var _tap := AudioEffectCapture.new()
var _record := ""


func _ready() -> void:
	var eye := Camera3D.new()
	add_child(eye)
	eye.make_current()
	# WorldSfx says nothing without a screen. This one is made to speak.
	_sfx = SFX.new()
	_sfx.silent = false
	add_child(_sfx)
	_tap.buffer_length = 40.0
	AudioServer.add_bus_effect(0, _tap)
	var only := Array(OS.get_cmdline_user_args())
	for word: String in only.duplicate():
		if word.begins_with("--"):
			only.erase(word)
			if word.begins_with("--record="):
				_record = word.trim_prefix("--record=")
	var parts := {
		"files": _files, "world": _world, "surfaces": _surfaces, "guns": _guns, "places": _places, "marks": _marks, "course": _course,
		"vehicles": _vehicles, "crowd": _crowd,
	}
	var wanted := parts.keys().filter(func(part: String) -> bool: return only.is_empty() or part in only)
	for part: String in wanted:
		await parts[part].call()
	# A script error ends a part early without failing it.
	_check("all %d parts ran to their end" % wanted.size(), wanted.size() > 0 and _finished == wanted.size())
	for voice in find_children("*", "AudioStreamPlayer", true, false) + find_children("*", "AudioStreamPlayer3D", true, false):
		voice.stop()
	await get_tree().create_timer(0.3).timeout
	print("SOUNDSCAPE %s" % ("passed" if _failed == 0 else "failed: %d" % _failed))
	get_tree().quit(mini(_failed, 1))


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failed += 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])


func _db(value: float) -> float:
	return linear_to_db(maxf(value, 0.00001))


## Peak and loudness of what reached the speakers over the next moment.
func _listen(seconds: float) -> Vector2:
	_tap.clear_buffer()
	await get_tree().create_timer(seconds).timeout
	return _heard()


func _heard() -> Vector2:
	var heard := _tap.get_buffer(_tap.get_frames_available())
	var peak := 0.0
	var sum := 0.0
	for frame in heard:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		sum += (frame.x * frame.x + frame.y * frame.y) * 0.5
	return Vector2(_db(peak), _db(sqrt(sum / maxf(heard.size(), 1.0))))


func _files() -> void:
	for clip: String in SFX.TAKES:
		_check("%d takes of %s" % [SFX.TAKES[clip], clip], _sfx._takes[clip].size() == SFX.TAKES[clip] and not null in _sfx._takes[clip])
		var last: AudioStream = null
		var repeated := false
		for i in 40:
			var take: AudioStream = _sfx._pick(clip)
			repeated = repeated or take == last
			last = take
		_check("%s never repeats a take" % clip, not repeated)
	for cue: String in SFX.COURSE_CUES:
		_check("course cue " + cue, _sfx._streams[cue] != null)
	for kind: String in Weapons.DEFS:
		if WeaponHandling.DEFS.has(kind) and kind not in ["crossbow", "bow", "rpg", "m79", "mgl", "chainsaw", "flamethrower"]:
			_check("%s has a class" % kind, GUN.GUNS.has(kind))
	for bus: String in ["Master", "Effects"]:
		var index := AudioServer.get_bus_index(bus)
		var guards := range(AudioServer.get_bus_effect_count(index)).filter(
				func(i: int) -> bool: return AudioServer.get_bus_effect(index, i) is AudioEffectHardLimiter).size()
		_check("one ceiling on " + bus, guards == 1)
	_finished += 1


func _surfaces() -> void:
	for pair: Array in [["GrassPatch", "grass"], ["WoodDeck", "wood"], ["SteelStairs", "metal"], ["PavedEarth", "concrete"], ["Soil", "dirt"], ["Block", "dirt"]]:
		var ground := Node3D.new()
		ground.name = pair[0]
		_check("%s sounds like %s" % pair, _sfx._classify(ground, Vector3.ZERO) == pair[1])
		ground.free()
	_finished += 1


## Every name anybody asks the box for has a sound in it.
func _world() -> void:
	var asked := {}
	var named := RegEx.create_from_string("(?:Box\\.(?:take|takes|loop)|play_3d|play_2d)\\(\"(\\w+)\"")
	for path in _scripts("res://scripts"):
		var text := FileAccess.get_file_as_string(path)
		for hit in named.search_all(text):
			asked[hit.get_string(1)] = path
		if not "sound_box.gd" in text or not "const CUES" in text or path.ends_with("wildlife_audio.gd"):
			continue
		var cues: Dictionary = (load(path) as GDScript).get_script_constant_map()["CUES"]
		for cue: String in cues:
			var how: Variant = cues[cue]
			asked[how if how is String else (how["sound"] if how is Dictionary and how.has("sound") else (how[0] if how is Array else cue))] = path
	var lost := asked.keys().filter(func(title: String) -> bool: return not title.ends_with("_") and _sfx._pick(title) == null)
	_check("all %d sounds asked for are there: %s" % [asked.size(), lost.map(func(title: String) -> String: return "%s (%s)" % [title, asked[title]])], asked.size() > 120 and lost.is_empty())
	for place: String in ["open_", "room_", "under_"]:
		for weight: String in ["light", "middle", "heavy"]:
			_check("echo %s%s" % [place, weight], not Box.takes(place + weight).is_empty())
	var loops := ["below_loop", "drain_loop", "engine_big_loop", "engine_loop", "fire_loop", "flare_loop", "furnace_loop", "mains_loop", "rain_loop"]
	_check("what goes on does so without end", loops.all(func(title: String) -> bool: return Box.loop(title).loop_mode == AudioStreamWAV.LOOP_FORWARD))
	if _record != "":
		await _reels()
	_finished += 1


func _scripts(folder: String) -> Array[String]:
	var found: Array[String] = []
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_scripts(folder.path_join(sub)))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			found.append(folder.path_join(file))
	return found


## A few seconds of each kind of thing, as heard from three metres off, for somebody to listen to.
func _reels() -> void:
	var reels := {
		"doors-and-glass": ["door_open", "door_shut", "door_bash", "door_burst", "glass", "locker", "crate_open", "dumpster", "switch"],
		"bullets-hitting": ["hit_metal", "hit_wood", "hit_concrete", "hit_asphalt", "hit_dirt", "hit_grass", "hit_glass", "hit_drywall", "ricochet", "brass_hard", "brass_soft"],
		"melee-and-limbs": ["melee_swing_heavy", "smash_flesh", "melee_hit_blade", "melee_hit_wood_bat", "melee_hit_axe_chop", "kick_thud", "limb_off", "limb_lands", "body_fall", "body_fall_hard", "slam"],
		"base-and-workshop": ["gate_slide", "hammer", "build", "steel", "plank", "forge_pour", "forge_strike", "wrench", "weld", "repair", "engine_start", "arm", "breach"],
		"food-and-wounds": ["pickup", "bite", "drink", "cook", "wrap", "wrap_done", "cash", "put_down"],
		"undergrounds-and-pods": ["grate", "rung", "shut_iron", "pod_door", "pod_pass", "hatch", "breaker", "bolt", "vault"],
		"throwables": ["pin", "clink", "tick", "boom", "ignite", "flare_pop", "plant", "snap", "can"],
		"animals": ["animal_bark", "animal_growl", "animal_whine", "animal_howl", "animal_snarl", "animal_roar", "animal_huff", "animal_grunt", "animal_squeal", "animal_caw", "animal_flap"],
	}
	for reel: String in reels:
		_tap.clear_buffer()
		for title: String in reels[reel]:
			_sfx.play_3d(title, Vector3(randf_range(-1.5, 1.5), 0, -3), -4.0, 60.0, 7.0)
			await get_tree().create_timer(minf(Box.takes(title)[0].get_length(), 2.6) + 0.3).timeout
		_write("%s.wav" % reel)


func _write(file: String) -> void:
	var heard := _tap.get_buffer(_tap.get_frames_available())
	var bytes := PackedByteArray()
	bytes.resize(heard.size() * 4)
	for i in heard.size():
		bytes.encode_s16(i * 4, int(clampf(heard[i].x, -1.0, 1.0) * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(clampf(heard[i].y, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = int(AudioServer.get_mix_rate())
	wav.data = bytes
	wav.save_to_wav(_record.path_join(file))


## The same shots in open land, in a room and in a tunnel. Each place answers in its own way.
func _places() -> void:
	var gun: Node = GUN.new()
	gun.silent = false
	add_child(gun)
	var ears := Acoustics.new()
	add_child(ears)
	var after := {}
	_tap.clear_buffer()
	for zone: int in Acoustics.Zone.values():
		ears.forced_zone = zone
		ears.sample_now()
		ears.settle()
		await get_tree().create_timer(1.0).timeout
		if _record != "":
			_tap.clear_buffer()
			for kind: String in ["glock", "m4", "m4", "m4", "mossberg", "bolt"]:
				gun.play_shot(kind)
				gun._waiting.clear()
				await get_tree().create_timer(0.12 if kind == "m4" else 1.1).timeout
			await get_tree().create_timer(1.5).timeout
			_write("shots-%s.wav" % ears.zone_name())
		gun.play_shot("m4")
		gun._waiting.clear()
		await get_tree().create_timer(0.3).timeout
		after[zone] = (await _listen(0.5)).y
	_check("a shot rings on longest in a tunnel, then in a room: %s" % [after], after[2] > after[0] + 3.0 and after[1] != after[0])
	ears.queue_free()
	gun.queue_free()
	_finished += 1


func _guns() -> void:
	var gun: Node = GUN.new()
	gun.silent = false
	add_child(gun)
	var loud := {}
	for kind: String in GUN.GUNS:
		gun.ready_weapon(kind)
		await get_tree().create_timer(0.15).timeout
		for quiet: bool in [false, true]:
			if quiet and not GUN.CLASSES[GUN.GUNS[kind][0]].has("quiet"):
				continue
			gun.play_shot(kind, quiet)
			gun._waiting.clear()
			var heard: Vector2 = await _listen(0.35)
			loud[[kind, quiet]] = heard.y
			_check("%s%s: peak %.1f dB, loudness %.1f dB" % [kind, " suppressed" if quiet else "", heard.x, heard.y], heard.x < -1.5 and heard.y > -50.0)
		if loud.has([kind, true]):
			_check("%s is quieter suppressed" % kind, loud[[kind, true]] < loud[[kind, false]] - 3.0)
	gun.ready_weapon("m4")
	await get_tree().create_timer(0.4).timeout
	_tap.clear_buffer()
	for i in 26:
		gun.play_shot("m4")
		await get_tree().create_timer(0.075).timeout
	var burst := _heard()
	_check("a long burst: peak %.1f dB, loudness %.1f dB" % [burst.x, burst.y], burst.x < -0.9 and burst.x > -12.0)
	await get_tree().create_timer(0.7).timeout
	gun.play_dry()
	_check("the empty click is heard", (await _listen(0.2)).x > -40.0)
	gun.queue_free()
	_finished += 1


func _marks() -> void:
	await get_tree().create_timer(0.7).timeout
	var was: Variant = Settings.get_value("hit_sounds")
	Settings._current["hit_sounds"] = true  # Off unless the player wants them.
	for kind: String in SFX.MARKS:
		_sfx.mark(kind)
		var heard: Vector2 = await _listen(0.5)
		_check("%s mark: peak %.1f dB" % [kind, heard.x], heard.x < -4.0 and heard.x > -25.0)
	Settings._current["hit_sounds"] = was
	_finished += 1


func _course() -> void:
	_sfx.play_course("course_gate")
	var gate: Vector2 = await _listen(0.6)
	_check("trial gate: peak %.1f dB" % gate.x, gate.x < -6.0 and gate.x > -28.0)
	_sfx.play_course("medal_gold")
	var heard: Vector2 = await _listen(1.0)
	_check("fanfare: peak %.1f dB" % heard.x, heard.x < -6.0 and heard.x > -25.0)
	_finished += 1


func _vehicles() -> void:
	for kind: String in PROFILES.CLASSES:
		var ride := Ride.new()
		ride.vehicle_class = kind
		ride.profile = PROFILES.of(kind)
		ride.position = Vector3(0, 0, -3)
		add_child(ride)
		var sound: Node3D = VEHICLE.new()
		sound.silent = false
		ride.add_child(sound)
		var idle := float(ride.profile["idle"])
		var top := float(ride.profile["redline"])
		var least := 100.0
		var most := -100.0
		# Hold a few speeds of the engine, a crossfade among them. None may drop out or jump.
		for i in 6:
			ride.rpm = lerpf(idle, top, i / 5.0)
			ride.throttle = 0.5
			for f in 30:
				sound.follow(ride)
				await get_tree().process_frame
			var heard: Vector2 = await _listen(0.25)
			least = minf(least, heard.y)
			most = maxf(most, heard.y)
			_check("%s at %d rpm: peak %.1f dB, loudness %.1f dB" % [kind, ride.rpm, heard.x, heard.y], heard.x < -1.5)
		_check("%s stays within %.1f dB from idle to redline" % [kind, most - least], most - least < 13.0 and least > -45.0)
		for paved: bool in [true, false]:
			ride.engine = 0
			ride.speed = 20.0
			ride.paved = paved
			for f in 40:
				sound.follow(ride)
				await get_tree().process_frame
			var rolling: Vector2 = await _listen(0.2)
			_check("%s tyres on %s: %.1f dB" % [kind, "asphalt" if paved else "gravel", rolling.y], rolling.y > -50.0 and rolling.y < -14.0)
			_check("the other surface is silent", not sound._loops["roll_gravel" if paved else "roll_asphalt"].playing)
		ride.speed = 0.0
		for f in 40:
			sound.follow(ride)
			await get_tree().process_frame
		sound.honk()
		var horn: Vector2 = await _listen(0.4)
		_check("%s horn: peak %.1f dB" % [kind, horn.x], horn.x < -1.5 and horn.x > -30.0)
		ride.queue_free()
		await get_tree().process_frame
	_finished += 1


## Everything at once: a full-auto fight in a horde beside a running engine.
func _crowd() -> void:
	var guns: Array[Node] = []
	for i in 5:
		var gun := Node3D.new()
		gun.set_script(GUN)
		gun.silent = false
		gun.spatial = i > 0
		gun.position = Vector3(i * 2 - 4, 0, -4)
		add_child(gun)
		gun.ready_weapon("lmg_tan")
		guns.append(gun)
	_tap.clear_buffer()
	for i in 40:
		for gun in guns:
			gun.play_shot("lmg_tan" if i % 2 else "ak")
		var at := Vector3(randf_range(-6, 6), 0, randf_range(-8, -2))
		_sfx.mark(["hit", "headshot", "armor", "kill"][i % 4])
		_sfx.play_impact(["flesh", "headshot", "kevlar", "helmet"][i % 4], at)
		_sfx.play_footstep(at, "metal", 9.0, false, true)
		_sfx.zombie_groan(at)
		_sfx.zombie_cue("zombie_hurt", at)
		_sfx.zombie_cue("zombie_shuffle", at)
		if i % 10 == 0:
			_sfx.zombie_howl(at)
			_sfx.zombie_death(at)
			guns[0].play_blast()
		await get_tree().create_timer(0.075).timeout
	var heard := _heard()
	_check("the whole fight: peak %.2f dB, loudness %.1f dB" % [heard.x, heard.y], heard.x <= -0.9 and heard.x > -12.0)
	_finished += 1
