extends Node3D
## Engine, tyres, brakes, wind, radio, horn and knocks. The sounds are made by audio/make_audio.py.

const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const FOLDER := "res://scripts/vehicles/audio/"
const LOOPS: Array[String] = ["engine_0", "engine_1", "engine_2", "roll_asphalt", "roll_gravel", "brake", "skid", "wind"]
const Tuner := preload("res://scripts/radio/radio_tuner.gd")
const RADIO_REACH := 42.0
const RADIO_DB := -7.0
const QUIET := -60.0
const NEAR := 5.0  # Closer than this, sounds stop getting louder.
## The rpm each class's three engine loops were made at, the same as in make_audio.py.
const ENGINE_RPM := {
	"dune_buggy": [1100.0, 3000.0, 5600.0], "pickup_truck": [850.0, 2100.0, 4000.0],
	"muscle_car": [950.0, 2900.0, 5500.0], "dirt_bike": [1700.0, 4300.0, 7500.0],
}
## How heavily each class sits on the ground: loudness of its tyres in dB, and their pitch.
const TYRES := {
	"dune_buggy": [-1.0, 1.06], "pickup_truck": [2.0, 0.84], "muscle_car": [1.0, 0.96], "dirt_bike": [-5.0, 1.32],
}

## Without a screen there is no one to hear the engine, the tyres or the wind.
var silent: bool = WorldSfx.silent
## The vehicle's radio.
var radio := Tuner.new()
var _loops: Dictionary = {}
var _once := AudioStreamPlayer3D.new()
var _knock := AudioStreamPlayer3D.new()
var _thud := AudioStreamPlayer3D.new()
var _crank: AudioStream
var _horn := AudioStreamPlayer3D.new()
var _kind := ""
var _rpm := 0.0
var _load := 0.0
var _hush := 1.0
var _loose := 0.0  # 0 on asphalt, 1 on gravel, in between as the wheels cross the edge.
var _rub := 0.0


func _ready() -> void:
	radio.spatial = true
	add_child(radio)
	for title in LOOPS:
		var voice := AudioStreamPlayer3D.new()
		if not title.begins_with("engine"):
			voice.stream = _looped(title)
		voice.volume_db = QUIET
		voice.unit_size = NEAR
		voice.max_distance = 45.0 if title.begins_with("roll") or title == "brake" else 90.0
		voice.bus = _bus("Effects")
		add_child(voice)
		_loops[title] = voice
	_crank = load(FOLDER + "starter.wav")
	for voice: AudioStreamPlayer3D in [_once, _knock, _thud, _horn]:
		voice.unit_size = NEAR
		voice.max_distance = 60.0
		voice.bus = _bus("Effects")
		add_child(voice)
	_horn.max_distance = 120.0
	_knock.stream = load("res://audio/sfx/impact_steel.wav")
	_thud.stream = load("res://audio/sfx/impact_dirt.wav")
	_set_kind(Profiles.DEFAULT)


static func _looped(title: String) -> AudioStreamWAV:
	var sound := load(FOLDER + title + ".wav") as AudioStreamWAV
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = int(sound.get_length() * sound.mix_rate)
	return sound


func _set_kind(kind: String) -> void:
	if kind == _kind or not ENGINE_RPM.has(kind):
		return
	_kind = kind
	for i in 3:
		_loops["engine_%d" % i].stream = _looped("engine_%s_%d" % [kind, i])
	_horn.stream = load(FOLDER + "horn_%s.wav" % kind)


func follow(buggy: Node3D) -> void:
	_set_kind(buggy.vehicle_class)
	var delta := get_process_delta_time()
	_engine(buggy, delta)
	_tyres(buggy, delta)
	var pace: float = buggy.top_speed_share()
	_level("wind", linear_to_db(maxf(pace * pace * 0.4, 0.001)), 0.8 + 0.5 * pace)
	_play_radio(buggy)


## Only a radio near enough to hear is worth fetching songs for.
func _play_radio(buggy: Node3D) -> void:
	var ear := get_viewport().get_camera_3d()
	var near: bool = ear != null and ear.global_position.distance_to(global_position) < (RADIO_REACH if radio.is_on() else RADIO_REACH - 4.0)
	radio.tune(buggy.station if buggy.radio_on and (near or buggy.local_seat() >= 0) else -1)
	radio.level = _from_here(RADIO_DB)


## Three loops of the same engine, made idling, pulling and near its limit. Each is played at the speed
## the engine is really turning, so they stay in step while one fades into the next.
func _engine(buggy: Node3D, delta: float) -> void:
	var running: bool = buggy.engine == 3
	var push := 1.0 if buggy.boosting else 0.0
	# A gear change or a late state from another game moves the needle at once. An engine has weight.
	_rpm = lerpf(_rpm, buggy.rpm, 1.0 - exp(-delta * 16.0)) if running and _rpm > 0.0 else (float(buggy.rpm) if running else 0.0)
	_load = lerpf(_load, clampf(buggy.throttle, 0.0, 1.0) * buggy.condition.power(), 1.0 - exp(-delta * (9.0 if buggy.condition.missing <= 0.0 else 30.0)))
	var made: Array = ENGINE_RPM[_kind]
	var turning := maxf(_rpm, float(buggy.profile["idle"]) * 0.6) * (1.0 + 0.05 * push)
	var place := 0.0
	if turning > made[1]:
		place = 1.0 + clampf(log(turning / made[1]) / log(made[2] / made[1]), 0.0, 1.0)
	elif turning > made[0]:
		place = log(turning / made[0]) / log(made[1] / made[0])
	var share := clampf(_rpm / float(buggy.profile["redline"]), 0.0, 1.0)
	var level := lerpf(-17.0, -11.0, share) + 4.0 * _load + 2.0 * push + float(buggy.profile["engine_db"])
	for i in 3:
		var part := maxf(0.0, 1.0 - absf(place - i))
		# Equal power, so the middle of a change is as loud as its ends.
		_level("engine_%d" % i, level + linear_to_db(maxf(sin(part * PI * 0.5), 0.001)) if running else QUIET, turning / float(made[i]))


func _tyres(buggy: Node3D, delta: float) -> void:
	var down: bool = buggy.grounded()
	var speed := absf(buggy.speed)
	var slide := maxf(smoothstep(1.8, 7.0, absf(buggy.slip)), (0.6 * float(buggy.body.skid) if not buggy.body.two_wheeled else 0.0)) if down else 0.0
	if down and buggy.handbrake and speed > 3.0:
		slide = maxf(slide, 0.6)
	_loose = move_toward(_loose, 0.0 if buggy.paved else 1.0, delta * 5.0)
	_level("skid", linear_to_db(maxf(slide * lerpf(0.45, 0.12, _loose) * (1.0 - 0.6 * float(buggy.body.wet)), 0.001)), lerpf(0.9 + 0.2 * slide, 0.6, _loose))
	var rolling := smoothstep(0.4, 24.0, speed) if down else 0.0
	var weight: Array = TYRES[_kind]
	var pitch := lerpf(0.72, 1.28, clampf(speed / 32.0, 0.0, 1.0)) * float(weight[1])
	var heavy := db_to_linear(float(weight[0]))
	# Snow swallows most of it.
	_hush = move_toward(_hush, 0.35 if buggy.body.surface in ["snow", "packed"] else 1.0, delta * 3.0)
	heavy *= _hush
	_level("roll_asphalt", linear_to_db(maxf(rolling * 0.20 * heavy * (1.0 - _loose), 0.001)), pitch)
	# Sliding wheels throw more stones than rolling ones.
	_level("roll_gravel", linear_to_db(maxf((rolling * 0.10 + slide * 0.12) * heavy * _loose, 0.001)), pitch)
	# The pads bite hardest just before a stop, and are drowned out at speed.
	var pressing: float = clampf(buggy.brake, 0.0, 1.0) if down and not buggy.handbrake else 0.0
	_rub = move_toward(_rub, pressing * smoothstep(0.4, 2.5, speed) * lerpf(1.0, 0.35, smoothstep(6.0, 26.0, speed)), delta * 6.0)
	_level("brake", linear_to_db(maxf(_rub * 0.16, 0.001)), lerpf(0.86, 1.1, clampf(speed / 20.0, 0.0, 1.0)) * float(weight[1]))


func crank() -> void:
	_once.stream = _crank
	_once.volume_db = _from_here(-8.0)
	_once.pitch_scale = 1.0
	_once.play()


func honk() -> void:
	_horn.volume_db = _from_here(-9.0)
	_horn.play()
	WorldStimuli.horn(global_position, self)  # Here, so it counts in every game that hears it.


func click() -> void:
	WorldSfx.play_3d("ui_click", global_position, -12.0, 14.0)


func latch() -> void:
	WorldSfx.play_3d("latch", global_position, -8.0, 20.0)


func crash(speed: float) -> void:
	_knock.volume_db = _from_here(lerpf(-14.0, 0.0, clampf(speed / 22.0, 0.0, 1.0)))
	_knock.pitch_scale = randf_range(0.5, 0.65) * (1.35 if _kind == "dirt_bike" else 1.0)
	_knock.play()


## A body against the bumper: the same knock, low and dull, so it is felt more than heard.
func thud(speed: float) -> void:
	_thud.volume_db = _from_here(lerpf(-10.0, 1.0, clampf(speed / 18.0, 0.0, 1.0)))
	_thud.pitch_scale = randf_range(0.52, 0.64) * (1.25 if _kind == "dirt_bike" else 1.0)
	_thud.play()


## Tyres and springs taking the weight again after a jump.
func land(speed: float) -> void:
	_thud.volume_db = _from_here(lerpf(-15.0, -3.0, clampf((speed - 2.0) / 9.0, 0.0, 1.0)))
	_thud.pitch_scale = randf_range(0.78, 0.92)
	_thud.play()


func _level(title: String, db: float, pitch: float) -> void:
	var voice: AudioStreamPlayer3D = _loops[title]
	var heard := db > QUIET + 1.0 and not silent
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
