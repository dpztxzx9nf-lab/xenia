extends Node

# Movement and combat cues. Footsteps, hits and menus are made here in code.
# Weapon sounds are files in res://audio/weapons, made for this game, one shot per weapon.

const MIX := 22050

const FOLDER := "res://audio/weapons/"
const VOICES := 18
const SAW_LEVEL := {"idle": 0.30, "rev": 0.62, "cut": 0.70}

## Set before adding to the scene for another player's weapon, so it is heard from where they are.
var spatial := false

var _voices: Array[Node] = []
var _next := 0
var _saw: Node
var _clips: Dictionary = {}
var _saw_state := ""
var _waiting: Array = []


func _ready() -> void:
	for i in VOICES:
		_voices.append(_new_voice())
	_saw = _new_voice()
	if spatial:
		return
	_clips["blast"] = _blast()
	_clips["landing"] = _landing_step()
	_clips["boot_left"] = _boot_step(53)
	_clips["boot_right"] = _boot_step(59)
	_clips["hit"] = _hit_tick()
	_clips["headshot"] = _crunch()
	_clips["kill"] = _thud(0.14, 120.0, 0.60, 26.0)
	_clips["buy"] = _chime([660.0, 990.0])
	_clips["deny"] = _chime([220.0, 175.0])
	_clips["round"] = _chime([196.0, 233.0, 294.0], 0.34)
	_clips["shutter"] = _mech(0.55, 130.0, 0.9)


func _new_voice() -> Node:
	var voice: Node = AudioStreamPlayer3D.new() if spatial else AudioStreamPlayer.new()
	if spatial:
		voice.unit_size = 14.0
		voice.max_distance = 220.0
		voice.attenuation_filter_cutoff_hz = 4200.0
	voice.bus = "Effects"
	add_child(voice)
	return voice


func _process(delta: float) -> void:
	for i in range(_waiting.size() - 1, -1, -1):
		_waiting[i][0] -= delta
		if _waiting[i][0] <= 0.0:
			_play(_waiting[i][1], 0.75, randf_range(0.97, 1.03))
			_waiting.remove_at(i)


## Load a weapon's sounds as it is picked up, so the first shot does not hitch.
func ready_weapon(kind: String) -> void:
	_waiting.clear()
	set_saw("")
	if kind == "" or not WeaponHandling.DEFS.has(kind):
		return
	if kind != "chainsaw":
		_clip("shot_" + kind)
	for cue in WeaponHandling.plan(kind, true)["cues"] + WeaponHandling.cycle_cues(kind):
		_clip(cue[1])
	_play("grab", 0.6, randf_range(0.95, 1.05))


## The shot, then the bolt or pump that follows it.
func play_shot(kind: String) -> void:
	_play("shot_" + kind, 0.85, randf_range(0.97, 1.03))
	for cue in WeaponHandling.cycle_cues(kind):
		_waiting.append([float(cue[0]), cue[1]])


## Play every contact the reload has passed since the last frame.
func follow_reload(kind: String, before: float, after: float, dry: bool) -> void:
	for cue in WeaponHandling.plan(kind, dry)["cues"]:
		if before < float(cue[0]) and after >= float(cue[0]):
			_play(cue[1], 0.8, randf_range(0.98, 1.02))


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


func play_cue(name: String) -> void:
	_play(name, {"hit": 0.68, "headshot": 0.85, "kill": 0.7, "round": 0.6}.get(name, 0.6), randf_range(0.96, 1.04))


func blast_clip() -> AudioStream:
	return _clips.get("blast")


func play_blast() -> void:
	_play("blast", 1.0, randf_range(0.94, 1.04))


## "" is off. idle ticks over, rev is the trigger held in the air, cut is the chain biting.
func set_saw(state: String) -> void:
	if state == _saw_state:
		return
	_saw_state = state
	if state == "":
		_saw.stop()
		return
	_saw.stream = _clip("saw_" + state)
	_saw.volume_db = linear_to_db(SAW_LEVEL[state])
	_saw.play()


func _clip(clip: String) -> AudioStream:
	if not _clips.has(clip):
		var stream := load(FOLDER + clip + ".wav") as AudioStreamWAV
		if stream and clip in ["saw_idle", "saw_rev", "saw_cut"]:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_end = int(stream.get_length() * stream.mix_rate)
		_clips[clip] = stream
	return _clips[clip]


func _play(clip: String, volume: float, pitch: float) -> void:
	var stream := _clip(clip)
	if stream == null or _voices.is_empty():
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = stream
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


# Short, dry transients cut through automatic fire. Leave the higher register for headshots.
func _hit_tick() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * 0.065))
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	for i in samples.size():
		var t := float(i) / MIX
		var snap := rng.randf_range(-1.0, 1.0) * exp(-260.0 * t) * 0.32
		var tick := sin(TAU * 1260.0 * t) * exp(-95.0 * t) * 0.30
		var body := sin(TAU * 365.0 * t) * exp(-80.0 * t) * 0.34
		samples[i] = snap + tick + body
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
