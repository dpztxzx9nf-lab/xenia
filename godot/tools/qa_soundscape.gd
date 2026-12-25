extends Node3D
## Checks the soundscape and measures the real mix. It plays into the dummy driver, so it needs no speakers:
##   godot --headless --path godot res://tools/qa_soundscape.tscn
## Add -- and any of files, surfaces, guns, marks, course, vehicles or crowd to check only those.

const GUN := preload("res://scripts/gun_audio.gd")
const SFX := preload("res://scripts/world_sfx.gd")
const VEHICLE := preload("res://scripts/vehicles/vehicle_audio.gd")
const PROFILES := preload("res://scripts/vehicles/vehicle_profiles.gd")
const SOUNDSCAPE := "res://audio/soundscape/"


## The little of a vehicle that its sound looks at.
class Ride extends Node3D:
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


func _ready() -> void:
	var eye := Camera3D.new()
	add_child(eye)
	eye.make_current()
	# WorldSfx says nothing without a screen. This one is made to speak.
	_sfx = SFX.new()
	_sfx.silent = false
	add_child(_sfx)
	_tap.buffer_length = 6.0
	AudioServer.add_bus_effect(0, _tap)
	var only := OS.get_cmdline_user_args()
	var parts := {
		"files": _files, "surfaces": _surfaces, "guns": _guns, "marks": _marks, "course": _course,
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
		if WeaponHandling.DEFS.has(kind) and kind not in ["crossbow", "rpg", "chainsaw"]:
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
	for kind: String in SFX.MARKS:
		_sfx.mark(kind)
		var heard: Vector2 = await _listen(0.5)
		_check("%s mark: peak %.1f dB" % [kind, heard.x], heard.x < -4.0 and heard.x > -25.0)
	_finished += 1


## A course that is played by hand.
class Course extends Node:
	const BEST_FILE := "user://qa-soundscape-none.cfg"
	const COURSE_LIMIT := 90.0
	class Panel_:
		var visible := false
	class Route:
		var reached := 0
	var _is_challenge := true
	var _mode := "sprint"
	var _count_in := 3.0
	var _elapsed := 0.0
	var _hits := 0
	var _shots := 0
	var _results := Panel_.new()
	var _route := Route.new()


func _course() -> void:
	var course := Course.new()
	add_child(course)
	var watcher: Node = SFX.COURSE_AUDIO.new()
	course.add_child(watcher)
	watcher.set_process(false)
	for left: float in [2.9, 2.0, 1.0]:
		course._count_in = left
		watcher._process(0.0)
	_check("the count lights three times", watcher._lit == 3)
	course._count_in = 0.0
	watcher._process(0.0)
	_check("the run starts", watcher._running)
	course._route.reached = 1
	_check("a gate without splits", watcher._pace() == "course_gate" and watcher._reached() == 1)
	course._elapsed = 9.0
	_check("a first finish earns the fanfare", watcher._ending().begins_with("medal_") or watcher._ending() == "course_finish")
	course._elapsed = 90.0
	_check("time ran out", watcher._ending() == "course_expired")
	course._results.visible = true
	watcher._process(0.0)
	_check("the run ends once", watcher._over and not watcher._running)
	course.queue_free()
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
