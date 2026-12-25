extends Node3D
## The sound of the helicopter: a turbine whine, the thump of the blades and the rush of air.
## The three loops are worked out once, in code, and shared. After that only their pitch and
## loudness change, so a frame costs next to nothing.

const RATE := 22050
const BEATS := 13  # Blade passes a second at flying speed.
const QUIET := -60.0

static var _made: Dictionary = {}

## Without a screen there is no one to hear it, and no sound device to play it on.
var silent: bool = WorldSfx.silent or DisplayServer.get_name() == "headless"
var _voices: Dictionary = {}
var _rpm := 0.0
var _load := 0.0


func _ready() -> void:
	if silent or not _voices.is_empty():
		return
	if _made.is_empty():
		_made = synth()
	for title: String in _made:
		var voice := AudioStreamPlayer3D.new()
		voice.stream = _made[title]
		voice.volume_db = QUIET
		voice.unit_size = 13.0
		voice.max_distance = 420.0 if title == "blades" else 200.0
		voice.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		add_child(voice)
		_voices[title] = voice


## One second of each, made of whole cycles so the end meets the beginning.
static func synth() -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = 407
	var hiss := PackedFloat32Array()
	hiss.resize(RATE)
	var low := 0.0
	for i in RATE:
		hiss[i] = dice.randf_range(-1.0, 1.0)
	var soft := PackedFloat32Array()
	soft.resize(RATE)
	# Twice round, so the filter has forgotten where it started.
	for pass_no in 2:
		for i in RATE:
			low += (hiss[i] - low) * 0.16
			soft[i] = low
	var turbine := PackedByteArray()
	var blades := PackedByteArray()
	var wash := PackedByteArray()
	for made: PackedByteArray in [turbine, blades, wash]:
		made.resize(RATE * 2)
	for i in RATE:
		var t := float(i) / RATE
		var turn := TAU * t
		var whine := 0.34 * sin(turn * 1240.0 + 0.6 * sin(turn * 7.0)) + 0.20 * sin(turn * 1247.0) + 0.14 * sin(turn * 2480.0) + 0.07 * sin(turn * 3730.0)
		whine += 0.12 * sin(turn * 310.0) + 0.10 * hiss[i]
		var beat := fposmod(t * BEATS, 1.0)
		var since := beat / BEATS
		# A push of air, then the slap of the blade meeting the last one's wake.
		var thump := sin(TAU * 58.0 * since) * exp(-since * 26.0) * minf(since * 400.0, 1.0)
		thump += 0.55 * sin(TAU * 116.0 * since) * exp(-since * 44.0) + 0.9 * soft[i] * exp(-since * 34.0)
		var rush := soft[i] * (0.65 + 0.35 * cos(TAU * beat))
		turbine.encode_s16(i * 2, int(clampf(whine * 0.75, -1.0, 1.0) * 32000.0))
		blades.encode_s16(i * 2, int(clampf(thump * 0.7, -1.0, 1.0) * 32000.0))
		wash.encode_s16(i * 2, int(clampf(rush * 1.6, -1.0, 1.0) * 32000.0))
	return {"turbine": _loop(turbine), "blades": _loop(blades), "wash": _loop(wash)}


static func _loop(data: PackedByteArray) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = RATE
	return sound


## rpm and load both run from 0 to 1; speed is in metres a second.
func follow(rpm: float, load_share: float, speed: float, delta: float) -> void:
	if silent:
		return
	_rpm = lerpf(_rpm, rpm, 1.0 - exp(-delta * 10.0))
	_load = lerpf(_load, clampf(load_share, 0.0, 1.0), 1.0 - exp(-delta * 7.0))
	_level("turbine", 0.30 * pow(_rpm, 1.3) * (0.8 + 0.3 * _load), 0.22 + 0.80 * _rpm + 0.03 * _load)
	_level("blades", _rpm * _rpm * (0.45 + 0.75 * _load), 0.25 + 0.75 * _rpm - 0.04 * _load)
	_level("wash", 0.30 * _rpm * _rpm + 0.30 * clampf(speed / 55.0, 0.0, 1.0), 0.6 + 0.4 * _rpm + clampf(speed / 160.0, 0.0, 0.35))


func _level(title: String, loud: float, pitch: float) -> void:
	var voice: AudioStreamPlayer3D = _voices[title]
	voice.volume_db = linear_to_db(maxf(loud, 0.001))
	voice.pitch_scale = maxf(pitch, 0.05)
	if loud > 0.003 and not voice.playing:
		voice.play()
	elif loud <= 0.003 and voice.playing:
		voice.stop()
