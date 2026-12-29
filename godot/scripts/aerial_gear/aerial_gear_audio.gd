extends RefCounted
## Every sound of the drone and the parachute. The two that go on, the rotors and the wind, are
## worked out here as loops without a seam.

const Box := preload("res://scripts/audio/sound_box.gd")
const RATE := 22050

const CUES := {
	"deploy": "arm",
	"stow": "toolbox",
	"tag": "beep",
	"miss": "deny",
	"hit": "rim",
	"wreck": "car_crunch",
	"canopy": "canopy",
	"collapse": "collapse",
	"release": "release",
}

static var _loops: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])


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
