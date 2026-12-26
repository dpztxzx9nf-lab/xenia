class_name StormAudio
extends Node
## Plays the rain and the thunder of a WorldWeather. Only a game that draws and can be heard
## makes any sound here.

const Sounds := preload("res://scripts/world_gen/atmosphere/storm_sounds.gd")
const RAIN_DB := -17.0
const ROOF_DB := -7.0
const NEAR_DB := -3.0
const FAR_DB := -11.0
const CRACK_WITHIN := 1100.0

var _climate: WorldWeather
var _region: RegionalWeather
var _rain: AudioStreamPlayer
var _claps: Array[AudioStreamPlayer] = []
var _next := 0
var _task := -1


func _init(climate: WorldWeather, region: RegionalWeather) -> void:
	name = "StormAudio"
	_climate = climate
	_region = region


func _ready() -> void:
	set_process(not WorldSfx.silent)
	if WorldSfx.silent:
		return
	if not Sounds.ready():
		_task = WorkerThreadPool.add_task(Sounds.make_all, false, "Storm sounds")
	_rain = _voice("Rain", &"Ambient")
	for i in 2:
		_claps.append(_voice("Thunder%d" % i, WorldSfx.effects_bus()))
	_climate.thunder.connect(_on_thunder)


func _exit_tree() -> void:
	_finish()


func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _voice(title: String, bus: StringName) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.name = title
	voice.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	add_child(voice)
	return voice


func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_finish()
	var falls := _climate.rain_intensity * _region.open
	if falls < 0.02:
		if _rain.playing:
			_rain.stop()
		return
	_rain.volume_db = RAIN_DB + linear_to_db(sqrt(falls)) + ROOF_DB * _region.shelter()
	if not _rain.playing:
		_rain.stream = Sounds.cue("rain")
		_rain.play()


func _on_thunder(distance: float) -> void:
	if _task >= 0:
		return
	var far := smoothstep(WorldWeather.NEAREST, WorldWeather.FURTHEST, distance)
	_next = (_next + 1) % _claps.size()
	var voice := _claps[_next]
	voice.stream = Sounds.cue("near" if distance < CRACK_WITHIN else "far")
	voice.volume_db = lerpf(NEAR_DB, FAR_DB, far)
	voice.pitch_scale = lerpf(1.04, 0.86, far) * randf_range(0.96, 1.04)
	voice.play()
