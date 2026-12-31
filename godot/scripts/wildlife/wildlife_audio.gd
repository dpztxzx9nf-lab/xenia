extends RefCounted
## The voices of the animals, worked out when the world loads: a buzzing source with some breath
## in it, sent through the two loudest resonances of a throat. Nothing is recorded or loaded.

const Box := preload("res://scripts/audio/sound_box.gd")
const RATE := 22050

## `pitch` is [second, hertz] along the call, `loud` is [second, 0 to 1]. `throat` holds two
## resonances as [hertz, how narrow], `breath` is the share of noise and `rough` how unsteady it is.
const CUES := {
	"bark": {"long": 0.30, "pitch": [[0.0, 260.0], [0.035, 440.0], [0.12, 330.0], [0.30, 170.0]], "loud": [[0.0, 0.0], [0.012, 1.0], [0.10, 0.8], [0.20, 0.16], [0.30, 0.0]],
		"throat": [[720.0, 3.2], [1650.0, 4.0]], "breath": 0.34, "rough": 0.10},
	"bay": {"long": 1.15, "pitch": [[0.0, 210.0], [0.10, 345.0], [0.30, 330.0], [0.80, 300.0], [1.15, 205.0]], "loud": [[0.0, 0.0], [0.03, 1.0], [0.55, 0.85], [0.90, 0.40], [1.15, 0.0]],
		"throat": [[560.0, 3.0], [1250.0, 3.8]], "breath": 0.16, "rough": 0.07},
	"paws": {"long": 0.07, "pitch": [[0.0, 90.0], [0.07, 60.0]], "loud": [[0.0, 0.0], [0.006, 1.0], [0.03, 0.25], [0.07, 0.0]],
		"throat": [[260.0, 1.2], [1500.0, 1.2]], "breath": 0.92, "rough": 0.0},
	"whistle": {"long": 0.42, "pitch": [[0.0, 1500.0], [0.09, 2350.0], [0.17, 2300.0], [0.20, 1750.0], [0.42, 2650.0]], "loud": [[0.0, 0.0], [0.03, 0.8], [0.16, 0.8], [0.19, 0.12], [0.23, 0.8], [0.36, 0.7], [0.42, 0.0]],
		"throat": [[1900.0, 2.2], [2500.0, 2.6]], "breath": 0.10, "rough": 0.006},
	"growl": {"long": 1.0, "pitch": [[0.0, 74.0], [0.5, 88.0], [1.0, 70.0]], "loud": [[0.0, 0.0], [0.15, 0.7], [0.8, 0.8], [1.0, 0.0]],
		"throat": [[340.0, 2.4], [980.0, 3.0]], "breath": 0.42, "rough": 0.30},
	"whine": {"long": 0.62, "pitch": [[0.0, 640.0], [0.22, 900.0], [0.62, 560.0]], "loud": [[0.0, 0.0], [0.08, 0.5], [0.4, 0.42], [0.62, 0.0]],
		"throat": [[900.0, 3.0], [1900.0, 5.0]], "breath": 0.10, "rough": 0.02},
	"pant": {"long": 0.72, "pitch": [[0.0, 90.0], [0.72, 90.0]], "loud": [[0.0, 0.0], [0.09, 0.6], [0.24, 0.05], [0.38, 0.0], [0.47, 0.5], [0.62, 0.05], [0.72, 0.0]],
		"throat": [[1250.0, 1.6], [2600.0, 2.0]], "breath": 0.97, "rough": 0.0},
	"howl": {"long": 2.6, "pitch": [[0.0, 260.0], [0.45, 430.0], [1.6, 415.0], [2.6, 290.0]], "loud": [[0.0, 0.0], [0.35, 0.75], [1.7, 0.7], [2.6, 0.0]],
		"throat": [[520.0, 3.4], [1100.0, 4.0]], "breath": 0.05, "rough": 0.012},
	"snarl": {"long": 0.46, "pitch": [[0.0, 120.0], [0.1, 170.0], [0.46, 90.0]], "loud": [[0.0, 0.0], [0.03, 1.0], [0.3, 0.6], [0.46, 0.0]],
		"throat": [[620.0, 2.4], [1500.0, 3.0]], "breath": 0.52, "rough": 0.30},
	"snort": {"long": 0.34, "pitch": [[0.0, 150.0], [0.34, 110.0]], "loud": [[0.0, 0.0], [0.015, 1.0], [0.12, 0.4], [0.34, 0.0]],
		"throat": [[1500.0, 1.4], [2900.0, 1.8]], "breath": 0.96, "rough": 0.0},
	"huff": {"long": 0.55, "pitch": [[0.0, 62.0], [0.55, 48.0]], "loud": [[0.0, 0.0], [0.03, 1.0], [0.20, 0.35], [0.27, 0.7], [0.55, 0.0]],
		"throat": [[430.0, 1.4], [1150.0, 1.8]], "breath": 0.86, "rough": 0.12},
	"roar": {"long": 1.15, "pitch": [[0.0, 82.0], [0.2, 118.0], [0.7, 96.0], [1.15, 60.0]], "loud": [[0.0, 0.0], [0.06, 1.0], [0.7, 0.75], [1.15, 0.0]],
		"throat": [[410.0, 2.0], [930.0, 2.4]], "breath": 0.44, "rough": 0.34},
	"grunt": {"long": 0.34, "pitch": [[0.0, 96.0], [0.12, 78.0], [0.34, 66.0]], "loud": [[0.0, 0.0], [0.02, 1.0], [0.13, 0.4], [0.18, 0.7], [0.34, 0.0]],
		"throat": [[380.0, 2.2], [1250.0, 2.6]], "breath": 0.40, "rough": 0.26},
	"squeal": {"long": 0.62, "pitch": [[0.0, 420.0], [0.12, 780.0], [0.40, 690.0], [0.62, 380.0]], "loud": [[0.0, 0.0], [0.03, 0.9], [0.42, 0.7], [0.62, 0.0]],
		"throat": [[1100.0, 2.6], [2300.0, 3.4]], "breath": 0.24, "rough": 0.20},
	"caw": {"long": 0.40, "pitch": [[0.0, 500.0], [0.06, 590.0], [0.26, 545.0], [0.40, 430.0]], "loud": [[0.0, 0.0], [0.02, 0.9], [0.26, 0.75], [0.40, 0.0]],
		"throat": [[1250.0, 3.6], [2150.0, 4.6]], "breath": 0.26, "rough": 0.20},
	"bugle": {"long": 2.7, "pitch": [[0.0, 210.0], [0.35, 520.0], [0.75, 1080.0], [1.9, 1140.0], [2.15, 620.0], [2.7, 240.0]], "loud": [[0.0, 0.0], [0.2, 0.4], [0.7, 0.9], [1.9, 0.85], [2.2, 0.35], [2.7, 0.0]],
		"throat": [[1050.0, 4.0], [2150.0, 5.0]], "breath": 0.10, "rough": 0.015},
	"mew": {"long": 0.8, "pitch": [[0.0, 520.0], [0.2, 820.0], [0.8, 430.0]], "loud": [[0.0, 0.0], [0.08, 0.7], [0.5, 0.5], [0.8, 0.0]],
		"throat": [[850.0, 3.2], [1800.0, 4.2]], "breath": 0.12, "rough": 0.03},
	"bleat": {"long": 0.72, "pitch": [[0.0, 300.0], [0.1, 345.0], [0.72, 290.0]], "loud": [[0.0, 0.0], [0.04, 0.9], [0.5, 0.65], [0.72, 0.0]],
		"throat": [[700.0, 3.0], [1500.0, 3.6]], "breath": 0.20, "rough": 0.30},
	"whinny": {"long": 1.7, "pitch": [[0.0, 520.0], [0.15, 980.0], [0.35, 820.0], [0.5, 940.0], [0.7, 700.0], [0.85, 800.0], [1.1, 520.0], [1.7, 230.0]], "loud": [[0.0, 0.0], [0.08, 0.95], [0.7, 0.8], [1.2, 0.45], [1.7, 0.0]],
		"throat": [[900.0, 2.6], [1850.0, 3.4]], "breath": 0.24, "rough": 0.24},
	"nicker": {"long": 0.8, "pitch": [[0.0, 120.0], [0.3, 160.0], [0.8, 105.0]], "loud": [[0.0, 0.0], [0.06, 0.6], [0.14, 0.2], [0.22, 0.65], [0.31, 0.2], [0.40, 0.6], [0.5, 0.15], [0.6, 0.4], [0.8, 0.0]],
		"throat": [[420.0, 2.2], [1200.0, 2.6]], "breath": 0.40, "rough": 0.18},
	"moo": {"long": 1.9, "pitch": [[0.0, 118.0], [0.4, 150.0], [1.2, 172.0], [1.9, 128.0]], "loud": [[0.0, 0.0], [0.25, 0.75], [1.3, 0.9], [1.9, 0.0]],
		"throat": [[330.0, 3.0], [820.0, 3.4]], "breath": 0.10, "rough": 0.04},
	"yip": {"long": 1.6, "pitch": [[0.0, 620.0], [0.09, 980.0], [0.2, 700.0], [0.32, 1100.0], [0.45, 760.0], [0.6, 1250.0], [1.1, 1180.0], [1.6, 640.0]], "loud": [[0.0, 0.0], [0.03, 0.9], [0.16, 0.1], [0.24, 0.9], [0.4, 0.12], [0.5, 0.85], [1.1, 0.7], [1.6, 0.0]],
		"throat": [[980.0, 3.2], [2100.0, 4.0]], "breath": 0.10, "rough": 0.06},
	"yelp": {"long": 0.42, "pitch": [[0.0, 700.0], [0.08, 1150.0], [0.42, 520.0]], "loud": [[0.0, 0.0], [0.02, 0.9], [0.2, 0.5], [0.42, 0.0]],
		"throat": [[1200.0, 2.8], [2500.0, 3.4]], "breath": 0.30, "rough": 0.22},
	"scream": {"long": 1.5, "pitch": [[0.0, 480.0], [0.2, 860.0], [0.9, 940.0], [1.5, 420.0]], "loud": [[0.0, 0.0], [0.12, 0.9], [0.9, 1.0], [1.5, 0.0]],
		"throat": [[1150.0, 2.4], [2250.0, 3.0]], "breath": 0.34, "rough": 0.34},
	"gnaw": {"long": 0.5, "pitch": [[0.0, 70.0], [0.5, 60.0]], "loud": [[0.0, 0.0], [0.03, 0.8], [0.09, 0.1], [0.2, 0.7], [0.27, 0.05], [0.38, 0.6], [0.5, 0.0]],
		"throat": [[900.0, 1.3], [2300.0, 1.5]], "breath": 0.94, "rough": 0.2},
	"gobble": {"long": 0.95, "pitch": [[0.0, 620.0], [0.08, 900.0], [0.18, 560.0], [0.28, 860.0], [0.38, 520.0], [0.48, 800.0], [0.60, 480.0], [0.72, 700.0], [0.95, 380.0]], "loud": [[0.0, 0.0], [0.03, 0.9], [0.12, 0.35], [0.22, 0.95], [0.32, 0.3], [0.42, 0.9], [0.54, 0.25], [0.66, 0.7], [0.95, 0.0]],
		"throat": [[1000.0, 2.6], [1900.0, 3.2]], "breath": 0.16, "rough": 0.16},
	"cluck": {"long": 0.16, "pitch": [[0.0, 620.0], [0.05, 760.0], [0.16, 480.0]], "loud": [[0.0, 0.0], [0.01, 0.8], [0.07, 0.3], [0.16, 0.0]],
		"throat": [[1100.0, 3.0], [2100.0, 3.6]], "breath": 0.20, "rough": 0.10},
	"quail": {"long": 0.95, "pitch": [[0.0, 980.0], [0.12, 1350.0], [0.2, 1000.0], [0.34, 1650.0], [0.5, 1500.0], [0.62, 1050.0], [0.95, 900.0]], "loud": [[0.0, 0.0], [0.05, 0.6], [0.17, 0.05], [0.26, 0.9], [0.48, 0.6], [0.58, 0.05], [0.68, 0.5], [0.95, 0.0]],
		"throat": [[1500.0, 3.2], [2700.0, 4.0]], "breath": 0.12, "rough": 0.03},
	"crow_cock": {"long": 0.62, "pitch": [[0.0, 700.0], [0.05, 1100.0], [0.2, 820.0], [0.27, 1150.0], [0.62, 620.0]], "loud": [[0.0, 0.0], [0.02, 1.0], [0.16, 0.5], [0.22, 0.02], [0.27, 0.9], [0.62, 0.0]],
		"throat": [[1300.0, 2.4], [2500.0, 2.8]], "breath": 0.32, "rough": 0.30},
	"quack": {"long": 0.95, "pitch": [[0.0, 420.0], [0.04, 520.0], [0.22, 380.0], [0.34, 500.0], [0.52, 370.0], [0.62, 470.0], [0.95, 330.0]], "loud": [[0.0, 0.0], [0.02, 0.95], [0.18, 0.5], [0.27, 0.02], [0.34, 0.85], [0.48, 0.4], [0.56, 0.02], [0.62, 0.7], [0.95, 0.0]],
		"throat": [[1150.0, 3.4], [2300.0, 3.8]], "breath": 0.22, "rough": 0.14},
	"honk": {"long": 0.62, "pitch": [[0.0, 330.0], [0.12, 370.0], [0.18, 590.0], [0.45, 560.0], [0.62, 420.0]], "loud": [[0.0, 0.0], [0.03, 0.8], [0.40, 0.9], [0.62, 0.0]],
		"throat": [[750.0, 3.4], [1650.0, 4.0]], "breath": 0.14, "rough": 0.08},
	"mewl": {"long": 0.85, "pitch": [[0.0, 900.0], [0.12, 1350.0], [0.5, 1150.0], [0.85, 780.0]], "loud": [[0.0, 0.0], [0.05, 0.8], [0.5, 0.6], [0.85, 0.0]],
		"throat": [[1300.0, 3.2], [2400.0, 4.0]], "breath": 0.14, "rough": 0.06},
	"hawk": {"long": 1.5, "pitch": [[0.0, 1900.0], [0.12, 2650.0], [0.5, 2450.0], [1.5, 1650.0]], "loud": [[0.0, 0.0], [0.05, 0.8], [0.6, 0.7], [1.5, 0.0]],
		"throat": [[2500.0, 4.0], [3900.0, 4.0]], "breath": 0.42, "rough": 0.05},
	"flap": {"long": 0.62, "pitch": [[0.0, 60.0], [0.62, 60.0]], "loud": [[0.0, 0.0], [0.02, 0.9], [0.09, 0.05], [0.13, 0.8], [0.21, 0.05], [0.25, 0.65], [0.33, 0.04], [0.38, 0.45], [0.48, 0.03], [0.62, 0.0]],
		"throat": [[420.0, 1.2], [1100.0, 1.3]], "breath": 0.98, "rough": 0.0},
}
## Loudness in dB, how far it carries in metres, and how large it sounds.
const VOLUMES := {
	"bark": [-3.0, 60.0, 9.0], "bay": [-2.0, 120.0, 14.0], "paws": [-24.0, 13.0, 2.5], "growl": [-9.0, 26.0, 5.0], "whine": [-12.0, 22.0, 5.0], "pant": [-20.0, 9.0, 3.0],
	"huff": [-7.0, 40.0, 8.0], "roar": [-1.0, 110.0, 16.0], "grunt": [-10.0, 34.0, 6.0], "squeal": [-6.0, 70.0, 9.0],
	"whistle": [-15.0, 60.0, 8.0], "howl": [-5.0, 190.0, 26.0], "snarl": [-5.0, 42.0, 7.0], "snort": [-8.0, 48.0, 7.0], "caw": [-8.0, 85.0, 11.0], "flap": [-12.0, 34.0, 6.0],
	"bugle": [-4.0, 230.0, 30.0], "mew": [-11.0, 60.0, 9.0], "bleat": [-9.0, 65.0, 9.0], "whinny": [-4.0, 130.0, 16.0], "nicker": [-13.0, 30.0, 6.0], "moo": [-6.0, 120.0, 15.0], "yip": [-5.0, 180.0, 22.0], "yelp": [-7.0, 60.0, 9.0],
	"scream": [-3.0, 160.0, 20.0], "gnaw": [-17.0, 14.0, 3.0], "gobble": [-5.0, 120.0, 14.0], "cluck": [-16.0, 24.0, 5.0], "quail": [-10.0, 60.0, 9.0], "crow_cock": [-6.0, 90.0, 12.0], "quack": [-8.0, 70.0, 10.0], "honk": [-4.0, 130.0, 17.0],
	"mewl": [-10.0, 100.0, 14.0], "hawk": [-9.0, 170.0, 24.0],
}
## Every call, in an order that other games know them by. New ones go last.
const NAMES: Array[String] = ["bark", "bay", "paws", "growl", "whine", "pant", "howl", "snarl", "snort", "huff", "roar", "grunt", "squeal", "caw", "flap", "bugle", "mew", "bleat", "whinny", "nicker", "moo", "yip", "yelp", "scream", "gnaw",
	"gobble", "cluck", "quail", "crow_cock", "quack", "honk", "mewl", "hawk"]

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func warm() -> void:
	if WorldSfx.silent:
		return
	for name: String in CUES:
		cue(name)


static func clear() -> void:
	_made.clear()


## One of the takes in audio/world, or, where there is none, the call worked out from CUES.
static func cue(name: String) -> AudioStreamWAV:
	var made := Box.take("animal_" + name)
	if made:
		return made
	if not _made.has(name):
		_made[name] = _make(CUES[name])
	return _made[name]


## At a place in the scene. `voice` is how high this one speaks: 1 is a middling dog.
static func play(name: String, at: Vector3, voice := 1.0) -> void:
	if WorldSfx.silent:
		return
	var how: Array = VOLUMES[name]
	var said: AudioStream = null
	if name == "paws":
		# Claws click on a road or a floor and are hardly there on grass or earth.
		said = Box.take("animal_paws_hard" if WorldSfx.ground_at(at) in ["concrete", "wood", "metal"] else "animal_paws_soft")
	WorldSfx.play_made(said if said else cue(name), at, how[0], how[1], how[2], voice)


static func _along(line: Array, at: float) -> float:
	for i in range(1, line.size()):
		if at <= line[i][0]:
			return lerpf(line[i - 1][1], line[i][1], (at - line[i - 1][0]) / (line[i][0] - line[i - 1][0]))
	return line[-1][1]


static func _make(plan: Dictionary) -> AudioStreamWAV:
	var count := int(float(plan["long"]) * RATE)
	var wave := PackedFloat32Array()
	wave.resize(count)
	var dice := RandomNumberGenerator.new()
	dice.seed = 67
	var breath: float = plan["breath"]
	var rough: float = plan["rough"]
	# Two resonators, each remembering its last two values.
	var bend := PackedFloat32Array()
	var keep := PackedFloat32Array()
	for hollow: Array in plan["throat"]:
		var held := exp(-PI * (hollow[0] / hollow[1]) / RATE)
		keep.append(held)
		bend.append(2.0 * held * cos(TAU * hollow[0] / RATE))
	var a1 := 0.0
	var a2 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var turn := 0.0
	var wobble := 0.0
	var pitch := 0.0
	var loud := 0.0
	var top := 0.0001
	for i in count:
		if i % 32 == 0:
			pitch = _along(plan["pitch"], float(i) / RATE)
			loud = _along(plan["loud"], float(i) / RATE)
			wobble = lerpf(wobble, dice.randf_range(-1.0, 1.0), 0.5)
		turn = fposmod(turn + pitch * (1.0 + wobble * rough) / RATE, 1.0)
		var buzz := (1.0 - 2.0 * turn) * (1.0 + wobble * rough * 1.5)
		var source := (buzz * (1.0 - breath) + dice.randf_range(-1.0, 1.0) * breath) * loud
		var a := source * (1.0 - keep[0]) + bend[0] * a1 - keep[0] * keep[0] * a2
		a2 = a1
		a1 = a
		var b := source * (1.0 - keep[1]) + bend[1] * b1 - keep[1] * keep[1] * b2
		b2 = b1
		b1 = b
		wave[i] = a + b * 0.6 + source * 0.10
		top = maxf(top, absf(wave[i]))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(wave[i] / top * 27000.0 * minf((count - i) / 220.0, 1.0)))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
