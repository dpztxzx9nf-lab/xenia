extends RefCounted
## Every sound of the drone and the parachute, worked out from tones and noise as in
## prop_sounds.gd. The two that go on, the rotors and the wind, are loops without a seam.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")
const RATE := 22050

const CUES := {
	"deploy": {"long": 0.55,
		"tones": [[0.0, 210.0, 620.0, 5.0, 0.24, 0.06], [0.0, 424.0, 1240.0, 6.0, 0.10, 0.06], [0.30, 1320.0, 1320.0, 22.0, 0.14, 0.0], [0.38, 1760.0, 1760.0, 20.0, 0.14, 0.0]],
		"noises": [[0.0, 26.0, 0.40, 0.5, 0.0]]},
	"stow": {"long": 0.5,
		"tones": [[0.0, 560.0, 170.0, 7.0, 0.22, 0.01], [0.26, 150.0, 90.0, 26.0, 0.42, 0.0]],
		"noises": [[0.26, 48.0, 0.45, 0.4, 0.0]]},
	"tag": {"long": 0.28,
		"tones": [[0.0, 1480.0, 1480.0, 34.0, 0.22, 0.0], [0.08, 2217.0, 2217.0, 22.0, 0.24, 0.0]], "noises": []},
	"miss": {"long": 0.16, "tones": [[0.0, 330.0, 250.0, 26.0, 0.24, 0.0]], "noises": []},
	"hit": {"long": 0.35,
		"tones": [[0.0, 690.0, 610.0, 22.0, 0.3, 0.0], [0.0, 1710.0, 1660.0, 30.0, 0.16, 0.0]], "noises": [[0.0, 60.0, 0.6, 0.15, 0.0]]},
	"wreck": {"long": 1.1,
		"tones": [[0.0, 150.0, 40.0, 5.0, 0.6, 0.0], [0.05, 880.0, 190.0, 6.0, 0.18, 0.01], [0.3, 520.0, 505.0, 16.0, 0.16, 0.0]],
		"noises": [[0.0, 9.0, 0.9, 0.5, 0.0], [0.28, 24.0, 0.3, 0.2, 0.0], [0.45, 26.0, 0.2, 0.2, 0.0]]},
	# The bag cracks open, and then the cloth fills.
	"canopy": {"long": 1.0,
		"tones": [[0.10, 96.0, 44.0, 9.0, 0.6, 0.01]],
		"noises": [[0.0, 40.0, 0.5, 0.2, 0.0], [0.09, 8.0, 1.5, 0.86, 0.02], [0.2, 5.0, 0.4, 0.55, 0.05]]},
	"collapse": {"long": 0.9, "tones": [], "noises": [[0.0, 5.0, 0.7, 0.72, 0.06], [0.22, 7.0, 0.5, 0.6, 0.05], [0.5, 30.0, 0.35, 0.35, 0.0]]},
	"release": {"long": 0.4, "tones": [[0.0, 940.0, 900.0, 30.0, 0.26, 0.0], [0.05, 1240.0, 1210.0, 34.0, 0.2, 0.0]], "noises": [[0.0, 60.0, 0.5, 0.2, 0.0], [0.05, 10.0, 0.5, 0.7, 0.03]]},
}

static var _loops: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	var key := "aerial_" + name
	if not Maker._made.has(key):
		Maker._made[key] = Maker._make(CUES[name])
	return Maker._made[key]


static func ready_all() -> void:
	if WorldSfx.silent:
		return
	for name: String in CUES:
		cue(name)
	rotor_loop()
	wind_loop()


static func play(name: String, at: Vector3, db := -8.0, far := 45.0) -> void:
	if not WorldSfx.silent:
		WorldSfx.play_made(cue(name), at, db, far, 6.0)


## Four small motors, not quite in tune. Whole cycles only, so the end meets the start.
static func rotor_loop() -> AudioStreamWAV:
	if not _loops.has("rotor"):
		var wave := PackedFloat32Array()
		wave.resize(RATE)
		for row: Array in [[172, 0.24], [176, 0.24], [181, 0.20], [344, 0.13], [353, 0.12], [516, 0.08], [689, 0.06], [1032, 0.035]]:
			var step := TAU * float(row[0]) / RATE
			for i in RATE:
				wave[i] += sin(step * i) * float(row[1])
		_loops["rotor"] = _loop(wave)
	return _loops["rotor"]


## Air rushing by. The tail is folded over the head.
static func wind_loop() -> AudioStreamWAV:
	if not _loops.has("wind"):
		var long := RATE * 2
		var fold := RATE / 4
		var dice := RandomNumberGenerator.new()
		dice.seed = 77
		var raw := PackedFloat32Array()
		raw.resize(long + fold)
		var slow := 0.0
		var quick := 0.0
		for i in raw.size():
			var hiss := dice.randf_range(-1.0, 1.0)
			slow = lerpf(hiss, slow, 0.965)
			quick = lerpf(hiss, quick, 0.72)
			raw[i] = slow * 2.6 + quick * 0.22
		var wave := raw.slice(0, long)
		for i in fold:
			var share := float(i) / fold
			wave[i] = raw[i] * sqrt(share) + raw[long + i] * sqrt(1.0 - share)
		_loops["wind"] = _loop(wave)
	return _loops["wind"]


static func _loop(wave: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(wave.size() * 2)
	for i in wave.size():
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * 28000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_end = wave.size()
	return made
