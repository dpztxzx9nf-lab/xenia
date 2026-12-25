extends RefCounted
## Diesel rumble, air horn, brake screech and a crossing bell, made from tones and noise
## when the train is raised. Same plan as prop_sounds.gd.

const RATE := 22050

## Tones are [start, pitch, end pitch, how fast it fades, loudness, seconds to swell].
## Noises are [start, how fast it fades, loudness, how dull from 0 to 1, seconds to swell].
const CUES := {
	"horn": {"long": 1.35,
		"tones": [[0.0, 311.0, 292.0, 0.55, 0.42, 0.04], [0.0, 415.0, 392.0, 0.55, 0.28, 0.04],
			[0.0, 622.0, 590.0, 0.7, 0.12, 0.05], [0.08, 156.0, 148.0, 0.8, 0.18, 0.06]],
		"noises": [[0.0, 3.4, 0.18, 0.35, 0.03]]},
	"brake": {"long": 1.15,
		"tones": [[0.0, 1840.0, 920.0, 2.4, 0.16, 0.02], [0.0, 2460.0, 1100.0, 2.8, 0.1, 0.02]],
		"noises": [[0.0, 2.1, 0.55, 0.18, 0.01], [0.05, 3.6, 0.28, 0.08, 0.0]]},
	"bell": {"long": 0.55,
		"tones": [[0.0, 784.0, 776.0, 7.5, 0.28, 0.002], [0.0, 1568.0, 1550.0, 11.0, 0.1, 0.002],
			[0.0, 196.0, 190.0, 9.0, 0.12, 0.004]],
		"noises": [[0.0, 40.0, 0.18, 0.2, 0.0]]},
	"clack": {"long": 0.22,
		"tones": [[0.0, 180.0, 90.0, 28.0, 0.4, 0.0], [0.0, 740.0, 420.0, 36.0, 0.16, 0.0]],
		"noises": [[0.0, 70.0, 0.45, 0.25, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}
static var _rumble: AudioStreamWAV


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = _make(CUES[name], false)
	return _made[name]


## A looping diesel idle that the manager pitches with speed.
static func rumble() -> AudioStreamWAV:
	if _rumble == null:
		_rumble = _diesel()
	return _rumble


static func _diesel() -> AudioStreamWAV:
	var seconds := 0.48
	var count := int(seconds * RATE)
	var wave := PackedFloat32Array()
	wave.resize(count)
	var dice := RandomNumberGenerator.new()
	dice.seed = 19
	var held := 0.0
	for i in count:
		var t := float(i) / RATE
		held = lerpf(dice.randf_range(-1.0, 1.0), held, 0.82)
		var beat := 0.55 + 0.45 * sin(TAU * 18.0 * t)
		wave[i] = sin(TAU * 42.0 * t) * 0.38 * beat + sin(TAU * 84.0 * t) * 0.16 + sin(TAU * 21.0 * t) * 0.22
		wave[i] += held * 0.2
		wave[i] += sin(TAU * 126.0 * t) * 0.06 * beat
	return _pack(wave, true)


static func _make(plan: Dictionary, loop: bool) -> AudioStreamWAV:
	var count := int(float(plan["long"]) * RATE)
	var wave := PackedFloat32Array()
	wave.resize(count)
	for tone: Array in plan["tones"]:
		var first := int(tone[0] * RATE)
		var fade := exp(-float(tone[3]) / RATE)
		var loud: float = tone[4]
		var swell := maxf(float(tone[5]) * RATE, 12.0)
		var pitch: float = tone[1]
		var slide := exp(-7.0 / RATE)
		var turn := 0.0
		for i in range(first, count):
			wave[i] += sin(turn) * loud * minf((i - first) / swell, 1.0)
			turn += TAU * pitch / RATE
			pitch = lerpf(tone[2], pitch, slide)
			loud *= fade
			if loud < 0.0004:
				break
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	for noise: Array in plan["noises"]:
		var first := int(noise[0] * RATE)
		var fade := exp(-float(noise[1]) / RATE)
		var loud: float = noise[2]
		var swell := maxf(float(noise[4]) * RATE, 1.0)
		var held := 0.0
		for i in range(first, count):
			held = lerpf(dice.randf_range(-1.0, 1.0), held, noise[3])
			wave[i] += held * loud * minf((i - first) / swell, 1.0)
			loud *= fade
			if loud < 0.0004:
				break
	return _pack(wave, loop)


static func _pack(wave: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var count := wave.size()
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var fade := 1.0 if loop else minf((count - i) / 220.0, 1.0)
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * fade * 31000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	if loop:
		made.loop_mode = AudioStreamWAV.LOOP_FORWARD
		made.loop_begin = 0
		made.loop_end = count
	return made
