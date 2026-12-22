extends Node

# Procedural movement and combat cues. No audio files.

const MIX := 22050

var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _saw: AudioStreamPlayer
var _clips: Dictionary = {}
var _saw_on := false


func _ready() -> void:
	for i in 8:
		var voice := AudioStreamPlayer.new()
		voice.bus = "Effects"
		add_child(voice)
		_voices.append(voice)
	_saw = AudioStreamPlayer.new()
	_saw.bus = "Effects"
	add_child(_saw)
	_clips["rifle"] = _shot_rifle(0.18, 1.0, 210.0, 42.0)
	_clips["smg"] = _shot_rifle(0.13, 0.82, 260.0, 52.0)
	_clips["pistol"] = _shot_pistol(false)
	_clips["pistol_heavy"] = _shot_pistol(true)
	_clips["boom"] = _shot_boom()
	_clips["rpg"] = _shot_rpg()
	_clips["blast"] = _blast()
	_clips["landing"] = _landing_step()
	_clips["boot_left"] = _boot_step(53)
	_clips["boot_right"] = _boot_step(59)
	_clips["dry"] = _click(0.055, 1800.0, 0.55)
	_clips["bolt"] = _mech(0.16, 420.0, 0.42)
	_clips["pump"] = _mech(0.20, 280.0, 0.50)
	_clips["reload_pistol"] = _reload(0.95, 3)
	_clips["glock_mag_out"] = _click(0.045, 1450.0, 0.42)
	_clips["glock_mag_seated"] = _click(0.064, 940.0, 0.68)
	_clips["reload_rifle"] = _reload(1.25, 4)
	_clips["reload_heavy"] = _reload(1.55, 5)
	_clips["reload_shotgun"] = _reload_shells()
	_clips["hit"] = _thud(0.05, 320.0, 0.30, 90.0)
	_clips["headshot"] = _crunch()
	_clips["kill"] = _thud(0.14, 120.0, 0.60, 26.0)
	_clips["buy"] = _chime([660.0, 990.0])
	_clips["deny"] = _chime([220.0, 175.0])
	_clips["round"] = _chime([196.0, 233.0, 294.0], 0.34)
	_clips["shutter"] = _mech(0.55, 130.0, 0.9)
	_clips["saw"] = _saw_loop()
	_saw.stream = _clips["saw"]


func play_shot(kind: String) -> void:
	_play(String(kind), 1.0, randf_range(0.96, 1.05))


func play_footstep(left: bool, pace: float, crouching: bool, sprinting: bool) -> void:
	var gain := 0.25
	if crouching:
		gain = 0.12
	elif sprinting:
		gain = lerpf(0.33, 0.45, smoothstep(5.8, 10.0, pace))
	gain *= lerpf(0.68, 1.0, smoothstep(0.55, 2.0, pace))
	_play("boot_left" if left else "boot_right", gain, 0.98 if left else 1.02)


func play_landing(weight: float) -> void:
	_play("landing", lerpf(0.22, 0.46, weight), lerpf(1.08, 0.96, weight))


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


func play_cue(name: String) -> void:
	_play(name, {"hit": 0.45, "headshot": 0.85, "kill": 0.7, "round": 0.6}.get(name, 0.6), randf_range(0.96, 1.04))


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


func _boot_step(seed_value: int) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * 0.10))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var body := 0.0
	for i in samples.size():
		var t := float(i) / MIX
		var noise := rng.randf_range(-1.0, 1.0)
		body = lerpf(body, noise, 0.12)
		var heel := (sin(t * 126.0 * TAU) * 0.32 + body * 0.60) * exp(-t * 58.0)
		var sole := noise * 0.12 * exp(-t * 95.0)
		samples[i] = (heel + sole) * smoothstep(0.0, 0.002, t)
	return _wav(samples, false)


func _landing_step() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * 0.13))
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var soft_noise := 0.0
	for i in samples.size():
		var t := float(i) / MIX
		var noise := rng.randf_range(-1.0, 1.0)
		soft_noise = lerpf(soft_noise, noise, 0.14)
		var attack := minf(t / 0.003, 1.0)
		var heel := (sin(t * 94.0 * TAU) * 0.31 + soft_noise * 0.55) * exp(-t * 43.0)
		var scuff := noise * 0.12 * exp(-t * 66.0)
		samples[i] = (heel + scuff) * attack
	return _wav(samples, false)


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


func _thud(seconds: float, hz: float, gain: float, decay: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * seconds))
	var rng := RandomNumberGenerator.new()
	rng.seed = 113
	var body := 0.0
	for i in samples.size():
		var t := float(i) / MIX
		body = lerpf(body, rng.randf_range(-1.0, 1.0), 0.25)
		samples[i] = (sin(t * hz * TAU) * 0.55 + body * 0.6) * exp(-t * decay) * gain
	return _wav(samples, false)


# A wet crack with a short bright edge, so headshots are easy to hear.
func _crunch() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * 0.22))
	var rng := RandomNumberGenerator.new()
	rng.seed = 127
	var wet := 0.0
	for i in samples.size():
		var t := float(i) / MIX
		var noise := rng.randf_range(-1.0, 1.0)
		wet = lerpf(wet, noise, 0.35)
		var edge := (sin(t * 1870.0 * TAU) + sin(t * 2810.0 * TAU) * 0.5) * exp(-t * 34.0) * 0.26
		samples[i] = noise * exp(-t * 130.0) * 0.6 + wet * exp(-t * 26.0) * 0.6 + edge
	return _wav(samples, false)


func _chime(notes: Array, length: float = 0.11) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * (length * notes.size() + 0.15)))
	for n in notes.size():
		var start := int(MIX * length * n)
		for i in range(start, samples.size()):
			var t := float(i - start) / MIX
			samples[i] += sin(t * float(notes[n]) * TAU) * exp(-t * 11.0) * minf(t / 0.004, 1.0) * 0.32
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
