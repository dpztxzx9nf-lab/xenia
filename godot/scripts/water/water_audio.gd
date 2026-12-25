extends RefCounted
## The sounds of the water, worked out once in code: an outboard and the rush along a hull as loops,
## and single splashes, strokes and creaks.

const RATE := 22050

static var _made: Dictionary = {}


static func cue(id: String) -> AudioStreamWAV:
	if not _made.has(id):
		_made[id] = _loop(id) if id in ["outboard", "rush"] else _once(id)
	return _made[id]


static func voice(into: Node3D, id: String, size: float, reach: float) -> AudioStreamPlayer3D:
	var made := AudioStreamPlayer3D.new()
	made.stream = cue(id)
	made.bus = WorldSfx.effects_bus()
	made.unit_size = size
	made.max_distance = reach
	into.add_child(made)
	return made


## Whole numbers of turns in one second, so the end meets the beginning.
static func _loop(id: String) -> AudioStreamWAV:
	var wave := _noise(RATE, 0.14 if id == "rush" else 0.5, 71)
	for i in RATE:
		var turn := TAU * i / RATE
		if id == "outboard":
			var beat := 0.5 + 0.5 * sin(turn * 46.0)
			wave[i] = 0.42 * sin(turn * 92.0 + 0.8 * sin(turn * 46.0)) + 0.24 * sin(turn * 184.0) + 0.13 * sin(turn * 276.0) \
				+ 0.08 * sin(turn * 552.0) * beat + wave[i] * 0.16 * beat
		else:
			wave[i] *= 1.9 + 0.5 * sin(turn * 3.0)
	# The noise does not repeat by itself, so its end is faded into its start.
	for i in 900:
		var share := i / 900.0
		wave[RATE - 900 + i] = lerpf(wave[RATE - 900 + i], wave[0], share * share)
	var sound := _pack(wave)
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = RATE
	return sound


static func _once(id: String) -> AudioStreamWAV:
	# Seconds, softness of the noise, how fast it fades, the pitch of the bubbles and their loudness.
	var plan: Array = {"splash": [0.95, 0.34, 4.2, 190.0, 0.30], "stroke": [0.42, 0.62, 8.5, 260.0, 0.10],
		"creak": [0.60, 0.80, 7.0, 148.0, 0.36], "pump": [0.90, 0.70, 3.0, 96.0, 0.30]}[id]
	var count := int(float(plan[0]) * RATE)
	var wave := _noise(count, plan[1], 23)
	for i in count:
		var t := float(i) / RATE
		var body := sin(TAU * float(plan[3]) * t * (1.0 + 0.5 * sin(t * 31.0) * t)) * float(plan[4])
		wave[i] = (wave[i] * 1.5 + body) * exp(-t * float(plan[2])) * minf(i / 160.0, 1.0) * minf((count - i) / 400.0, 1.0)
	return _pack(wave)


static func _noise(count: int, soft: float, start: int) -> PackedFloat32Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = start
	var wave := PackedFloat32Array()
	wave.resize(count)
	var held := 0.0
	for i in count:
		held = lerpf(dice.randf_range(-1.0, 1.0), held, 1.0 - soft)
		wave[i] = held
	return wave


static func _pack(wave: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(wave.size() * 2)
	for i in wave.size():
		bytes.encode_s16(i * 2, int(clampf(wave[i], -1.0, 1.0) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
