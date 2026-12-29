class_name StormHazardAudio
extends Node
## The crackle in the air before a strike, and the clap of it close by. Fog makes no noise of its own.
## Headless games and silenced audio skip playback; the cues still exist for checks.

const Box := preload("res://scripts/audio/sound_box.gd")
const CUES := {"crackle": "arc", "thunder": "thunder_near"}

var last_cue := ""
var crackle_playing := false
var thunder_playing := false

var _crackle: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _silent := true


func _ready() -> void:
	name = "StormHazardAudio"
	_silent = WorldSfx.silent or DisplayServer.get_name() == "headless"
	if _silent:
		return
	_crackle = _voice("Crackle")
	_thunder = _voice("Thunder")


func cue(take: String) -> AudioStreamWAV:
	return Box.take(CUES[take]) if CUES.has(take) else null


func play_crackle() -> void:
	last_cue = "crackle"
	crackle_playing = true
	if _silent or _crackle == null:
		return
	_crackle.stream = cue("crackle")
	_crackle.volume_db = -8.0
	_crackle.play()


func play_thunder(distance: float) -> void:
	last_cue = "thunder"
	thunder_playing = true
	if _silent or _thunder == null:
		return
	var far := clampf(distance / 900.0, 0.0, 1.0)
	_thunder.stream = cue("thunder")
	_thunder.volume_db = lerpf(-2.0, -14.0, far)
	_thunder.pitch_scale = lerpf(1.02, 0.84, far)
	_thunder.play()



func stop_warning() -> void:
	crackle_playing = false
	if _crackle and _crackle.playing:
		_crackle.stop()


func _voice(title: String) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.name = title
	voice.bus = WorldSfx.effects_bus() if AudioServer.get_bus_index(WorldSfx.effects_bus()) >= 0 else &"Master"
	add_child(voice)
	return voice
