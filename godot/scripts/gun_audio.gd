extends Node

# Movement and combat cues. Footsteps, hits and menus are made here in code.
# Weapon sounds are files in res://audio/weapons, made for this game, one shot per weapon.

const MIX := 22050

const FOLDER := "res://audio/weapons/"
const VOICES := 18
const SAW_LEVEL := {"idle": 0.30, "rev": 0.62, "cut": 0.70}

## Set before adding to the scene for another player's weapon, so it is heard from where they are.
var spatial := false
var spatial_movement := false
var _movement_voices: Array[Node] = []
var _movement_next := 0
var _step_variant := [0, 0]
var _confirmation_voices: Dictionary = {}
static var _shared_movement: Dictionary = {}
static var _shared_confirmations: Dictionary = {}

var _voices: Array[Node] = []
var _next := 0
var _saw: Node
var _clips: Dictionary = {}
var _saw_state := ""
var _waiting: Array = []


func _ready() -> void:
	_ensure_effects_headroom()
	for i in VOICES:
		_voices.append(_new_voice())
	_saw = _new_voice()
	if not spatial or spatial_movement:
		_prepare_movement()
		for i in 3:
			var step_voice: Node = AudioStreamPlayer3D.new() if spatial else AudioStreamPlayer.new()
			if spatial:
				step_voice.unit_size = 3.3
				step_voice.max_distance = 20.0
				step_voice.attenuation_filter_cutoff_hz = 3500.0
			step_voice.bus = "Effects"
			add_child(step_voice)
			_movement_voices.append(step_voice)
	if spatial:
		return
	_clips["blast"] = _blast()
	if _shared_confirmations.is_empty():
		_shared_confirmations["hit"] = _hit_tick()
		_shared_confirmations["headshot"] = _confirmation("headshot")
		_shared_confirmations["kill"] = _confirmation("kill")
		_shared_confirmations["round"] = _chime([196.0, 233.0, 294.0], 0.34)
	for cue in _shared_confirmations:
		_clips[cue] = _shared_confirmations[cue]
		# Confirmations cannot be stolen by a full-auto or reload voice.
		_confirmation_voices[cue] = _new_voice()
	_clips["buy"] = _chime([660.0, 990.0])
	_clips["deny"] = _chime([220.0, 175.0])
	_clips["shutter"] = _mech(0.55, 130.0, 0.9)


func _prepare_movement() -> void:
	if _shared_movement.is_empty():
		_shared_movement["landing"] = _landing_step()
		for i in 4:
			var suffix := "" if i == 0 else "_" + str(i)
			_shared_movement["boot_left" + suffix] = _boot_step(53 + i * 31)
			_shared_movement["boot_right" + suffix] = _boot_step(59 + i * 37)
	for clip in _shared_movement:
		_clips[clip] = _shared_movement[clip]


func _ensure_effects_headroom() -> void:
	var bus := AudioServer.get_bus_index("Effects")
	if bus < 0 or not ClassDB.class_exists("AudioEffectHardLimiter"):
		return
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i).resource_name == "Xenia Effects Safety":
			return
	# A final peak ceiling protects the mix during crowded fights without
	# changing the user's existing effects slider or night-mix compressor.
	var limiter: AudioEffect = ClassDB.instantiate("AudioEffectHardLimiter")
	limiter.resource_name = "Xenia Effects Safety"
	limiter.set("ceiling_db", -1.5)
	AudioServer.add_bus_effect(bus, limiter)


## Sounds only the open world uses.
func ready_world() -> void:
	_clips["run_start"] = _chime([392.0, 523.0, 659.0], 0.15)
	_clips["pickup"] = _chime([523.0, 784.0], 0.08)
	_clips["put_down"] = _thud(0.12, 150.0, 0.55, 30.0)
	_clips["ally_down"] = _chime([330.0, 247.0], 0.17)
	_clips["revive"] = _chime([440.0, 554.0, 659.0], 0.1)
	_clips["extract"] = _chime([523.0, 659.0, 784.0, 1047.0], 0.13)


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
func play_shot(kind: String, suppressed: bool = false) -> void:
	var gain := (0.67 if spatial else 0.82) * randf_range(0.96, 1.0)
	var pitch := randf_range(0.975, 1.025)
	if suppressed:
		gain *= 0.40
		pitch *= 0.76
	_play("shot_" + kind, gain, pitch)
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
	var side := 0 if left else 1
	var variation: int = _step_variant[side]
	_step_variant[side] = (variation + 1) % 4
	var name := ("boot_left" if left else "boot_right") + ("" if variation == 0 else "_" + str(variation))
	var pitch := lerpf(0.94, 1.06, smoothstep(0.8, 10.0, pace)) * randf_range(0.97, 1.03)
	_play(name, gain, pitch)


func play_landing(weight: float) -> void:
	_play("landing", lerpf(0.22, 0.46, weight), lerpf(1.08, 0.96, weight))


func play_dry() -> void:
	_play("dry", 0.85, randf_range(0.94, 1.06))


func play_cue(name: String) -> void:
	_play(name, {"hit": 0.68, "headshot": 0.72, "kill": 0.74, "round": 0.6}.get(name, 0.6), randf_range(0.96, 1.04))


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
	var voice:Node
	if _confirmation_voices.has(clip):
		voice = _confirmation_voices[clip]
	elif (clip.begins_with("boot_") or clip == "landing") and not _movement_voices.is_empty():
		voice = _movement_voices[_movement_next]
		_movement_next = (_movement_next + 1) % _movement_voices.size()
	else:
		voice=_voices[_next]
		_next=(_next+1)%_voices.size()
	voice.stream = stream
	voice.volume_db = linear_to_db(clampf(volume, 0.05, 1.0))
	voice.pitch_scale = pitch
	voice.play()


func _boot_step(seed_value: int) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * 0.145))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var body := 0.0
	var texture := 0.0
	var heel_hz := rng.randf_range(91.0, 117.0)
	var toe_delay := rng.randf_range(0.026, 0.041)
	for i in samples.size():
		var t := float(i) / MIX
		var noise := rng.randf_range(-1.0, 1.0)
		body = lerpf(body, noise, 0.085)
		texture = lerpf(texture, noise, 0.30)
		var heel := (sin(t * heel_hz * TAU) * 0.26 + body * 0.85) * exp(-t * 55.0)
		var sole := (texture - body) * 0.46 * exp(-t * 72.0)
		var toe_t := maxf(t - toe_delay, 0.0)
		var toe := (texture * 0.55 + body * 0.35) * smoothstep(0.0, 0.008, toe_t) * exp(-toe_t * 49.0)
		var scuff := (noise - texture) * 0.1 * smoothstep(0.012, 0.033, t) * exp(-t * 32.0)
		samples[i] = (heel + sole + toe + scuff) * smoothstep(0.0, 0.002, t) * (1.0 - smoothstep(0.12, 0.145, t))
	return _wav(samples, false)


func _landing_step() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * 0.23))
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var body := 0.0
	var texture := 0.0
	for i in samples.size():
		var t := float(i) / MIX
		var noise := rng.randf_range(-1.0, 1.0)
		body = lerpf(body, noise, 0.09)
		texture = lerpf(texture, noise, 0.27)
		var first := (sin(t * 83.0 * TAU) * 0.37 + body * 0.78) * exp(-t * 32.0)
		var second_t := maxf(t - 0.035, 0.0)
		var second := (sin(second_t * 107.0 * TAU) * 0.15 + texture * 0.45) * smoothstep(0.0, 0.004, second_t) * exp(-second_t * 39.0)
		var scuff := (noise - body) * 0.14 * exp(-t * 36.0)
		samples[i] = (first + second + scuff) * smoothstep(0.0, 0.003, t) * (1.0 - smoothstep(0.19, 0.23, t))
	return _wav(samples, false)


# Stylized UI feedback, not a simulation of physical impacts. Each cue has
# a different shape and register and a short fade to keep bursts readable.
func _confirmation(kind: String) -> AudioStreamWAV:
	var length := 0.09 if kind == "hit" else (0.15 if kind == "headshot" else 0.24)
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * length))
	var rng := RandomNumberGenerator.new()
	rng.seed = 113 if kind == "hit" else (127 if kind == "headshot" else 149)
	var body := 0.0
	for i in samples.size():
		var t := float(i) / MIX
		var noise := rng.randf_range(-1.0, 1.0)
		body = lerpf(body, noise, 0.19)
		var sample := 0.0
		if kind == "hit":
			sample = (sin(t * 510.0 * TAU) * 0.42 * exp(-t * 43.0)
				+ (noise - body) * 0.32 * exp(-t * 95.0) + body * 0.28 * exp(-t * 56.0))
		elif kind == "headshot":
			sample = (sin(t * 1430.0 * TAU) * 0.38 + sin(t * 2180.0 * TAU) * 0.20) * exp(-t * 30.0)
			sample += (noise - body) * 0.28 * exp(-t * 120.0)
		else:
			var resolve := maxf(t - 0.065, 0.0)
			sample = (sin(t * 294.0 * TAU) * 0.32 + sin(t * 588.0 * TAU) * 0.18) * exp(-t * 24.0)
			sample += (sin(resolve * 784.0 * TAU) * 0.31 + sin(resolve * 1176.0 * TAU) * 0.12) * smoothstep(0.0, 0.005, resolve) * exp(-resolve * 18.0)
			sample += body * 0.25 * exp(-t * 56.0)
		samples[i] = sample * smoothstep(0.0, 0.002, t) * (1.0 - smoothstep(length - 0.02, length, t))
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
