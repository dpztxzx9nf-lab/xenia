extends RefCounted
## The sounds of the storm drains, worked out from tones and noise as in prop_sounds.gd.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const CUES := {
	# A cast-iron grate dragged off its frame and dropped back into it.
	"grate": {"long": 1.0,
		"tones": [[0.0, 246.0, 240.0, 9.0, 0.3, 0.001], [0.0, 683.0, 679.0, 12.0, 0.24, 0.001], [0.0, 1432.0, 1425.0, 18.0, 0.16, 0.001], [0.0, 2675.0, 2660.0, 30.0, 0.08, 0.001],
			[0.36, 118.0, 74.0, 20.0, 0.7, 0.001], [0.36, 231.0, 226.0, 8.0, 0.34, 0.001], [0.36, 641.0, 637.0, 11.0, 0.24, 0.001], [0.36, 1370.0, 1364.0, 17.0, 0.14, 0.001]],
		"noises": [[0.0, 70.0, 0.6, 0.25, 0.0], [0.05, 9.0, 0.16, 0.35, 0.05], [0.36, 60.0, 0.8, 0.35, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if name == "glass":
		return Maker.cue("glass")
	if not _made.has(name):
		_made[name] = _trickle() if name == "trickle" else Maker._make(CUES[name])
	return _made[name]


## Shallow water running past, with drips in it. The end fades into the beginning.
static func _trickle() -> AudioStreamWAV:
	var rate := 22050
	var count := rate * 4
	var over := rate / 4
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	var wave := PackedFloat32Array()
	wave.resize(count + over)
	var slow := 0.0
	var dull := 0.0
	for i in wave.size():
		var hiss := dice.randf_range(-1.0, 1.0)
		dull = lerpf(dull, hiss, 0.12)
		slow = lerpf(slow, dull, 0.02)
		var t := float(i) / rate
		wave[i] = (dull - slow) * (0.2 + 0.05 * sin(t * 5.1) * sin(t * 2.3))
	for drip in 6:
		var first := dice.randi_range(over, count - rate / 2)
		var pitch := dice.randf_range(900.0, 1700.0)
		for i in rate / 5:
			var t := float(i) / rate
			wave[first + i] += sin(TAU * pitch * t * (1.0 + t * 1.8)) * exp(-t * 34.0) * 0.16
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var level := wave[i]
		if i < over:
			level = lerpf(wave[count + i], level, float(i) / over)
		data.encode_s16(i * 2, int(clampf(level, -1.0, 1.0) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = rate
	made.data = data
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_end = count
	return made
