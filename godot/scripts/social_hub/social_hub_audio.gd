extends RefCounted
## Job-board clicks, hangout hits and three short boombox loops, made from tones when needed.

const RATE := 22050

const CUES := {
	"pin": {"long": 0.18, "tones": [[0.0, 1480.0, 1320.0, 28.0, 0.22, 0.0], [0.03, 620.0, 480.0, 22.0, 0.16, 0.0]], "noises": [[0.0, 70.0, 0.28, 0.3, 0.0]]},
	"cash": {"long": 0.32, "tones": [[0.0, 1860.0, 1840.0, 24.0, 0.2, 0.0], [0.06, 2480.0, 2460.0, 28.0, 0.14, 0.0], [0.12, 420.0, 280.0, 16.0, 0.22, 0.0]], "noises": [[0.0, 60.0, 0.3, 0.28, 0.0]]},
	"accept": {"long": 0.28, "tones": [[0.0, 520.0, 780.0, 10.0, 0.2, 0.01], [0.1, 980.0, 1180.0, 12.0, 0.16, 0.0]], "noises": []},
	"complete": {"long": 0.46, "tones": [[0.0, 660.0, 660.0, 8.0, 0.18, 0.0], [0.12, 880.0, 880.0, 8.0, 0.18, 0.0], [0.24, 1320.0, 1320.0, 7.0, 0.2, 0.0]], "noises": []},
	"bounce": {"long": 0.22, "tones": [[0.0, 180.0, 90.0, 18.0, 0.34, 0.0], [0.0, 420.0, 260.0, 22.0, 0.12, 0.0]], "noises": [[0.0, 50.0, 0.4, 0.2, 0.0]]},
	"swish": {"long": 0.34, "tones": [[0.0, 2400.0, 1800.0, 14.0, 0.08, 0.0]], "noises": [[0.0, 8.0, 0.42, 0.15, 0.0], [0.08, 12.0, 0.22, 0.35, 0.0]]},
	"dart": {"long": 0.16, "tones": [[0.0, 2100.0, 1600.0, 32.0, 0.16, 0.0], [0.02, 340.0, 220.0, 24.0, 0.2, 0.0]], "noises": [[0.0, 80.0, 0.3, 0.18, 0.0]]},
	"bull": {"long": 0.3, "tones": [[0.0, 980.0, 980.0, 10.0, 0.18, 0.0], [0.08, 1470.0, 1470.0, 9.0, 0.16, 0.0]], "noises": []},
	"click": {"long": 0.12, "tones": [[0.0, 740.0, 520.0, 30.0, 0.2, 0.0]], "noises": [[0.0, 90.0, 0.22, 0.25, 0.0]]},
	"sit": {"long": 0.24, "tones": [[0.0, 160.0, 110.0, 14.0, 0.22, 0.0]], "noises": [[0.0, 18.0, 0.28, 0.55, 0.0]]},
	"pour": {"long": 0.55, "tones": [[0.0, 420.0, 280.0, 4.0, 0.08, 0.04]], "noises": [[0.0, 3.4, 0.32, 0.22, 0.05]]},
	"steam": {"long": 0.7, "tones": [], "noises": [[0.0, 2.2, 0.2, 0.12, 0.08]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}
static var _loops: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = _make(CUES[name], false)
	return _made[name]


static func loop(name: String) -> AudioStreamWAV:
	if not _loops.has(name):
		_loops[name] = _make_loop(name)
	return _loops[name]


static func play(host: Node, name: String, at: Vector3) -> void:
	if host == null or not CUES.has(name):
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = cue(name)
	voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	voice.max_distance = 28.0
	host.add_child(voice)
	voice.global_position = at
	voice.finished.connect(voice.queue_free)
	voice.play()


static func _make_loop(name: String) -> AudioStreamWAV:
	var plan := {"long": 1.6, "tones": [], "noises": []}
	match name:
		"campfire":
			plan = {"long": 1.8,
				"tones": [[0.0, 196.0, 196.0, 0.4, 0.12, 0.08], [0.0, 247.0, 246.0, 0.35, 0.08, 0.1], [0.6, 220.0, 196.0, 0.5, 0.1, 0.06], [1.1, 165.0, 147.0, 0.45, 0.11, 0.05]],
				"noises": [[0.0, 1.4, 0.16, 0.55, 0.1], [0.4, 6.0, 0.08, 0.3, 0.0]]}
		"synth":
			plan = {"long": 1.6,
				"tones": [[0.0, 110.0, 110.0, 0.2, 0.14, 0.02], [0.0, 220.0, 220.0, 0.25, 0.08, 0.02], [0.4, 165.0, 165.0, 0.3, 0.1, 0.02], [0.8, 196.0, 247.0, 0.28, 0.09, 0.02], [1.2, 131.0, 110.0, 0.3, 0.1, 0.02]],
				"noises": []}
		"static":
			plan = {"long": 1.4,
				"tones": [[0.0, 880.0, 420.0, 1.2, 0.04, 0.02], [0.5, 1400.0, 900.0, 2.0, 0.03, 0.0]],
				"noises": [[0.0, 0.8, 0.28, 0.08, 0.0], [0.3, 4.0, 0.12, 0.2, 0.0]]}
		_:
			plan = {"long": 1.0, "tones": [[0.0, 220.0, 220.0, 0.4, 0.08, 0.04]], "noises": []}
	return _make(plan, true)


static func _make(plan: Dictionary, looping: bool) -> AudioStreamWAV:
	var count := int(float(plan["long"]) * RATE)
	var wave := PackedFloat32Array()
	wave.resize(count)
	for tone: Array in plan["tones"]:
		var first := int(float(tone[0]) * RATE)
		var fade := exp(-float(tone[3]) / RATE)
		var loud: float = tone[4]
		var swell := maxf(float(tone[5]) * RATE, 12.0)
		var pitch: float = tone[1]
		var slide := exp(-7.0 / RATE)
		var turn := 0.0
		for i in range(first, count):
			var env := minf(1.0, float(i - first) / swell) * loud
			wave[i] += sin(turn) * env
			turn += TAU * pitch / RATE
			pitch = lerpf(float(tone[2]), pitch, slide)
			loud *= fade
	for noise: Array in plan["noises"]:
		var first_n := int(float(noise[0]) * RATE)
		var fade_n := exp(-float(noise[1]) / RATE)
		var loud_n: float = noise[2]
		var dull := float(noise[3])
		var swell_n := maxf(float(noise[4]) * RATE, 8.0)
		var hold := 0.0
		var rng := RandomNumberGenerator.new()
		rng.seed = 17 + first_n
		for i in range(first_n, count):
			hold = lerpf(rng.randf_range(-1.0, 1.0), hold, dull)
			var env_n := minf(1.0, float(i - first_n) / swell_n) * loud_n
			wave[i] += hold * env_n
			loud_n *= fade_n
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var sample := int(clampf(wave[i], -1.0, 1.0) * 32767.0)
		pcm[i * 2] = sample & 0xFF
		pcm[i * 2 + 1] = (sample >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = pcm
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = count
	return stream
