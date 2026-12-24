extends Node3D
## Engine, tyres, wind, radio and knocks. The sounds are made by audio/make_audio.py.

const FOLDER := "res://scripts/vehicles/audio/"
const LOOPS: Array[String] = ["engine", "skid", "wind", "radio"]
const QUIET := -60.0
const HORN_TIME := 0.42
const HORN_RATE := 22050
const NEAR := 5.0  # Closer than this, sounds stop getting louder.

var _loops: Dictionary = {}
var _once := AudioStreamPlayer3D.new()
var _knock := AudioStreamPlayer3D.new()
var _crank: AudioStream
var _horn := AudioStreamPlayer3D.new()


func _ready() -> void:
	for title in LOOPS:
		var voice := AudioStreamPlayer3D.new()
		var sound := load(FOLDER + title + ".wav") as AudioStreamWAV
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = int(sound.get_length() * sound.mix_rate)
		voice.stream = sound
		voice.volume_db = QUIET
		voice.unit_size = NEAR
		voice.max_distance = 30.0 if title == "radio" else 90.0
		voice.bus = _bus("Music" if title == "radio" else "Effects")
		add_child(voice)
		_loops[title] = voice
	_crank = load(FOLDER + "starter.wav")
	for voice: AudioStreamPlayer3D in [_once, _knock, _horn]:
		voice.unit_size = NEAR
		voice.max_distance = 60.0
		voice.bus = _bus("Effects")
		add_child(voice)
	_knock.stream = load("res://audio/sfx/impact_steel.wav")


func follow(buggy: Node3D) -> void:
	var share: float = buggy.rpm / float(buggy.profile["redline"])
	var running: bool = buggy.engine == 3
	var push := 1.0 if buggy.boosting else 0.0
	_level("engine", lerpf(-20.0, -13.0, share) + 3.0 * buggy.throttle + 3.0 * push + float(buggy.profile["engine_db"]) if running else QUIET, (0.55 + 1.45 * share + 0.18 * push) * float(buggy.profile["engine_pitch"]))
	var slide := smoothstep(1.8, 7.0, absf(buggy.slip)) if buggy.grounded() else 0.0
	if buggy.grounded() and buggy.handbrake and absf(buggy.speed) > 3.0:
		slide = maxf(slide, 0.6)
	_level("skid", linear_to_db(maxf(slide * (0.45 if buggy.paved else 0.2), 0.001)), 0.9 + 0.2 * slide if buggy.paved else 0.6)
	var pace: float = buggy.top_speed_share()
	_level("wind", linear_to_db(maxf(pace * pace * 0.4, 0.001)), 0.8 + 0.5 * pace)
	_level("radio", -12.0 if buggy.radio_on else QUIET, 1.0)


func crank() -> void:
	_once.stream = _crank
	_once.volume_db = _from_here(-8.0)
	_once.pitch_scale = 1.0
	_once.play()


func honk() -> void:
	if _horn.stream == null:
		_horn.stream = _make_horn()
		_horn.max_distance = 120.0
	_horn.volume_db = _from_here(-7.0)
	_horn.play()


## Two brassy notes a third apart, as on an old car.
static func _make_horn() -> AudioStreamWAV:
	var count := int(HORN_TIME * HORN_RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var t := float(i) / HORN_RATE
		var sum := 0.0
		for note: float in [349.0, 440.0]:
			for k in range(1, 6):
				sum += sin(TAU * note * k * t) / k
		var edge := minf(1.0, t / 0.012) * minf(1.0, (HORN_TIME - t) / 0.06)
		bytes.encode_s16(i * 2, int(tanh(sum * 0.9) * edge * 21000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = HORN_RATE
	made.data = bytes
	return made


func click() -> void:
	WorldSfx.play_3d("ui_click", global_position, -12.0, 14.0)


func latch() -> void:
	WorldSfx.play_3d("gunsmith_snap", global_position, -10.0, 20.0)


func crash(speed: float) -> void:
	_knock.volume_db = _from_here(lerpf(-14.0, 0.0, clampf(speed / 22.0, 0.0, 1.0)))
	_knock.pitch_scale = randf_range(0.5, 0.65)
	_knock.play()


func _level(title: String, db: float, pitch: float) -> void:
	var voice: AudioStreamPlayer3D = _loops[title]
	var heard := db > QUIET + 1.0
	if heard != voice.playing:
		if heard:
			voice.play()
		else:
			voice.stop()
	voice.volume_db = _from_here(db)
	voice.pitch_scale = pitch


## Someone sitting in the buggy is so close that every sound would play at full volume.
func _from_here(db: float) -> float:
	var ear := get_viewport().get_camera_3d()
	var away := ear.global_position.distance_to(global_position) if ear else NEAR
	return db - linear_to_db(NEAR / clampf(away, 0.2, NEAR))


static func _bus(title: String) -> String:
	return title if AudioServer.get_bus_index(title) >= 0 else "Master"
