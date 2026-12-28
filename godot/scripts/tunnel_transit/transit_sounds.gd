extends RefCounted
## Hum, whoosh and door cues for the pod, made from tones when the world loads.

const RATE := 22050

const CUES := {
	"hum": {"long": 7.4,
		"tones": [[0.0, 48.0, 68.0, 0.09, 0.2, 1.6], [0.0, 96.0, 132.0, 0.1, 0.09, 1.8], [0.0, 190.0, 244.0, 0.14, 0.035, 2.0]],
		"noises": [[0.0, 0.12, 0.09, 0.86, 1.8]]},
	"whoosh": {"long": 1.15,
		"tones": [[0.0, 180.0, 90.0, 2.4, 0.08, 0.02], [0.04, 920.0, 240.0, 3.2, 0.05, 0.01]],
		"noises": [[0.0, 2.8, 0.42, 0.35, 0.02], [0.08, 4.6, 0.22, 0.55, 0.0]]},
	"door": {"long": 0.55,
		"tones": [[0.0, 140.0, 90.0, 8.0, 0.28, 0.004], [0.02, 420.0, 310.0, 12.0, 0.12, 0.002]],
		"noises": [[0.0, 18.0, 0.28, 0.25, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = _make(CUES[name])
	return _made[name]


static func ready_all() -> void:
	for name: String in CUES:
		cue(name)


static func _make(plan: Dictionary) -> AudioStreamWAV:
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
	dice.seed = 19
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
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * minf((count - i) / (RATE * 0.9 if plan["long"] > 3.0 else 220.0), 1.0) * 31000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
