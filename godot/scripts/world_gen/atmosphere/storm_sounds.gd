extends RefCounted
## Thunder and rain, worked out from tones and noise as prop_sounds.gd does for everything
## smaller. It takes a moment, so storm_audio.gd asks for them away from the main thread.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

## Written as in prop_sounds.gd. Air dulls what comes from far away, so there the crack is gone
## and only the roll is left.
const THUNDER := {
	"near": {"long": 5.6,
		"tones": [[0.0, 74.0, 31.0, 1.7, 0.42, 0.004], [0.55, 52.0, 27.0, 1.1, 0.34, 0.15], [1.7, 44.0, 25.0, 0.9, 0.26, 0.3]],
		"noises": [[0.0, 26.0, 1.0, 0.2, 0.001], [0.07, 19.0, 0.7, 0.45, 0.002], [0.16, 13.0, 0.8, 0.6, 0.004], [0.0, 1.9, 5.2, 0.972, 0.01],
			[0.6, 1.5, 5.0, 0.982, 0.18], [1.5, 1.3, 4.6, 0.986, 0.3], [2.7, 1.3, 3.4, 0.988, 0.4]]},
	"far": {"long": 6.4,
		"tones": [[0.0, 46.0, 28.0, 0.9, 0.24, 0.3], [1.2, 39.0, 25.0, 0.8, 0.26, 0.35]],
		"noises": [[0.0, 1.6, 4.2, 0.982, 0.22], [0.8, 1.4, 6.0, 0.988, 0.3], [1.9, 1.2, 5.6, 0.99, 0.35], [3.2, 1.1, 4.2, 0.991, 0.5]]},
}
const RAIN_LONG := 3.0
const RAIN_SEAM := 0.35

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func ready() -> bool:
	return _made.size() == THUNDER.size() + 1


## Make all of them. Safe on another thread: nobody reads them before ready().
static func make_all() -> void:
	if ready():
		return
	var fresh: Dictionary[String, AudioStreamWAV] = {"rain": _rain()}
	for take: String in THUNDER:
		fresh[take] = Maker._make(THUNDER[take])
	_made = fresh


static func cue(take: String) -> AudioStreamWAV:
	return _made.get(take)


## A steady downpour that loops without a seam: a hiss, a duller patter and a few near drops.
static func _rain() -> AudioStreamWAV:
	var rate := Maker.RATE
	var count := int(RAIN_LONG * rate)
	var seam := int(RAIN_SEAM * rate)
	var dice := RandomNumberGenerator.new()
	dice.seed = 57
	var wave := PackedFloat32Array()
	wave.resize(count + seam)
	var hiss := 0.0
	var patter := 0.0
	var drop := 0.0
	for i in count + seam:
		var raw := dice.randf_range(-1.0, 1.0)
		hiss = lerpf(raw, hiss, 0.35)
		patter = lerpf(raw, patter, 0.9)
		if dice.randf() < 0.0022:
			drop = dice.randf_range(0.2, 0.7)
		drop *= 0.985
		wave[i] = hiss * 0.28 + patter * 0.9 + raw * drop * 0.35
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var value := wave[i]
		if i < seam:
			# The start fades in over what would have followed the end.
			var share := i / float(seam)
			value = value * sqrt(share) + wave[count + i] * sqrt(1.0 - share)
		bytes.encode_s16(i * 2, int(tanh(value) * 26000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = rate
	made.data = bytes
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_end = count
	return made
