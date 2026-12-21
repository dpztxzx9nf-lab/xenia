extends Node

# Procedural gunshots, clicks, and a chainsaw loop. No audio files.

const MIX := 22050

var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _saw: AudioStreamPlayer
var _clips: Dictionary = {}
var _saw_on := false


func _ready() -> void:
	for i in 8:
		var voice := AudioStreamPlayer.new()
		voice.bus = "Master"
		add_child(voice)
		_voices.append(voice)
	_saw = AudioStreamPlayer.new()
	_saw.bus = "Master"
	add_child(_saw)
	_clips["rifle"] = _shot_rifle(0.18, 1.0, 210.0, 42.0)
	_clips["smg"] = _shot_rifle(0.13, 0.82, 260.0, 52.0)
	_clips["pistol"] = _shot_pistol(false)
	_clips["pistol_heavy"] = _shot_pistol(true)
	_clips["boom"] = _shot_boom()
	_clips["rpg"] = _shot_rpg()
	_clips["blast"] = _blast()
	_clips["dry"] = _click(0.055, 1800.0, 0.55)
	_clips["bolt"] = _mech(0.16, 420.0, 0.42)
	_clips["pump"] = _mech(0.20, 280.0, 0.50)
	_clips["reload_pistol"] = _reload(0.95, 3)
	_clips["glock_mag_out"] = _click(0.045, 1450.0, 0.42)
	_clips["glock_mag_seated"] = _click(0.064, 940.0, 0.68)
	_clips["reload_rifle"] = _reload(1.25, 4)
	_clips["reload_heavy"] = _reload(1.55, 5)
	_clips["reload_shotgun"] = _reload_shells()
	_clips["saw"] = _saw_loop()
	_saw.stream = _clips["saw"]


func play_shot(kind: String) -> void:
	_play(String(kind), 1.0, randf_range(0.96, 1.05))


func play_dry() -> void:
	_play("dry", 0.85, randf_range(0.94, 1.06))


func play_cycle(mode: String) -> void:
	if mode == "bolt":
		_play("bolt", 0.7, 1.0)
	elif mode == "pump":
		_play("pump", 0.75, 1.0)


func play_glock_reload_cue(seated: bool) -> void:
	_play("glock_mag_seated" if seated else "glock_mag_out", 0.8, 1.0)


func play_reload(kind: String) -> void:
	var clip := "reload_rifle"
	if kind == "pistol" or kind == "pistol_heavy":
		clip = "reload_pistol"
	elif kind == "boom":
		clip = "reload_heavy"
	elif kind == "shotgun":
		clip = "reload_shotgun"
	_play(clip, 0.8, 1.0)


func play_blast() -> void:
	_play("blast", 1.0, randf_range(0.94, 1.04))


func set_saw(on: bool) -> void:
	if on == _saw_on:
		return
	_saw_on = on
	if on:
		_saw.pitch_scale = 1.0
		_saw.play()
	else:
		_saw.stop()


func set_saw_cutting(cutting: bool) -> void:
	if not _saw_on:
		return
	_saw.pitch_scale = 0.82 if cutting else 1.0


func _play(clip: String, volume: float, pitch: float) -> void:
	if not _clips.has(clip) or _voices.is_empty():
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = _clips[clip]
	voice.volume_db = linear_to_db(clampf(volume, 0.05, 1.0))
	voice.pitch_scale = pitch
	voice.play()


func _shot_rifle(seconds: float, gain: float, body_hz: float, decay: float) -> AudioStreamWAV:
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in n:
		var t := float(i) / float(MIX)
		var env := exp(-t * decay)
		var noise := rng.randf() * 2.0 - 1.0
		var crack := sin(t * 2650.0 * TAU) * exp(-t * 70.0)
		var snap := sin(t * 4200.0 * TAU) * exp(-t * 95.0)
		var body := sin(t * body_hz * TAU) * exp(-t * 18.0)
		samples[i] = clampf((noise * 0.62 + crack * 0.28 + snap * 0.16 + body * 0.22) * env * gain, -1.0, 1.0)
	return _wav(samples, false)


func _shot_pistol(heavy: bool) -> AudioStreamWAV:
	var seconds := 0.16 if heavy else 0.11
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 29 if heavy else 23
	var gain := 0.95 if heavy else 0.72
	var body_hz := 140.0 if heavy else 240.0
	for i in n:
		var t := float(i) / float(MIX)
		var env := exp(-t * (28.0 if heavy else 48.0))
		var noise := rng.randf() * 2.0 - 1.0
		var pop := sin(t * (1600.0 if heavy else 2400.0) * TAU) * exp(-t * 60.0)
		var body := sin(t * body_hz * TAU) * exp(-t * 16.0)
		samples[i] = clampf((noise * 0.48 + pop * 0.34 + body * 0.30) * env * gain, -1.0, 1.0)
	return _wav(samples, false)


func _shot_boom() -> AudioStreamWAV:
	var n := int(MIX * 0.34)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in n:
		var t := float(i) / float(MIX)
		var env := exp(-t * 12.0)
		var noise := rng.randf() * 2.0 - 1.0
		var boom := sin(t * 72.0 * TAU) * exp(-t * 8.0)
		var thump := sin(t * 118.0 * TAU) * exp(-t * 10.0)
		var crack := sin(t * 1900.0 * TAU) * exp(-t * 55.0)
		samples[i] = clampf((noise * 0.38 + boom * 0.55 + thump * 0.32 + crack * 0.22) * env, -1.0, 1.0)
	return _wav(samples, false)


func _shot_rpg() -> AudioStreamWAV:
	var n := int(MIX * 0.42)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	var prev := 0.0
	for i in n:
		var t := float(i) / float(MIX)
		var noise := rng.randf() * 2.0 - 1.0
		prev = prev * 0.86 + noise * 0.14
		var whoosh := prev * (0.25 + t * 1.6) * exp(-t * 3.4)
		var punch := sin(t * 90.0 * TAU) * exp(-t * 14.0)
		samples[i] = clampf(whoosh * 0.85 + punch * 0.45, -1.0, 1.0)
	return _wav(samples, false)


func _blast() -> AudioStreamWAV:
	var n := int(MIX * 0.55)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var prev := 0.0
	for i in n:
		var t := float(i) / float(MIX)
		var env := exp(-t * 6.5)
		var noise := rng.randf() * 2.0 - 1.0
		prev = prev * 0.7 + noise * 0.3
		var boom := sin(t * 58.0 * TAU) * exp(-t * 5.5)
		samples[i] = clampf((prev * 0.55 + boom * 0.62) * env, -1.0, 1.0)
	return _wav(samples, false)


func _click(seconds: float, hz: float, gain: float) -> AudioStreamWAV:
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	for i in n:
		var t := float(i) / float(MIX)
		var env := exp(-t * 70.0)
		samples[i] = sin(t * hz * TAU) * env * gain
	return _wav(samples, false)


func _mech(seconds: float, hz: float, gain: float) -> AudioStreamWAV:
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	for i in n:
		var t := float(i) / float(MIX)
		var env := 0.0
		if t < 0.04:
			env = exp(-t * 40.0)
		elif t > seconds * 0.45 and t < seconds * 0.45 + 0.05:
			env = exp(-(t - seconds * 0.45) * 38.0)
		var noise := rng.randf() * 2.0 - 1.0
		samples[i] = (sin(t * hz * TAU) * 0.45 + noise * 0.25) * env * gain
	return _wav(samples, false)


func _reload(seconds: float, clicks: int) -> AudioStreamWAV:
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 83
	for i in n:
		var t := float(i) / float(MIX)
		var sample := 0.0
		for c in clicks:
			var at := 0.08 + float(c) * (seconds - 0.18) / float(maxi(clicks - 1, 1))
			var dt := t - at
			if dt >= 0.0 and dt < 0.05:
				var env := exp(-dt * 55.0)
				sample += (sin(dt * (900.0 + float(c) * 180.0) * TAU) * 0.5 + (rng.randf() * 2.0 - 1.0) * 0.2) * env
		samples[i] = clampf(sample, -1.0, 1.0)
	return _wav(samples, false)


func _reload_shells() -> AudioStreamWAV:
	var seconds := 1.35
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	for i in n:
		var t := float(i) / float(MIX)
		var sample := 0.0
		for c in 5:
			var at := 0.10 + float(c) * 0.22
			var dt := t - at
			if dt >= 0.0 and dt < 0.06:
				var env := exp(-dt * 42.0)
				sample += (sin(dt * 520.0 * TAU) * 0.4 + (rng.randf() * 2.0 - 1.0) * 0.22) * env
		samples[i] = clampf(sample, -1.0, 1.0)
	return _wav(samples, false)


func _saw_loop() -> AudioStreamWAV:
	var n := int(MIX * 0.36)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	for i in n:
		var t := float(i) / float(MIX)
		var buzz := sin(t * 92.0 * TAU) * 0.28 + sin(t * 184.0 * TAU) * 0.16
		var chain := sin(t * 740.0 * TAU) * 0.10
		var noise := (rng.randf() * 2.0 - 1.0) * 0.12
		var wobble := 0.82 + 0.18 * sin(t * 18.0 * TAU)
		samples[i] = clampf((buzz + chain + noise) * wobble, -1.0, 1.0)
	return _wav(samples, true)


func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var s := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
