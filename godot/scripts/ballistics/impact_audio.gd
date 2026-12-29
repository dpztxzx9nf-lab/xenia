class_name ImpactAudio
extends Node
## Material hits: glass shatter, wood splinter, metal ping or ricochet, concrete
## or asphalt chip, dirt or grass thud. Voices are pooled and a short gap keeps shotguns
## and SMGs from stacking into a clip.

const Box := preload("res://scripts/audio/sound_box.gd")
const GAP_MS := 28
const VOICES := 6
const REACH := 56.0

const Surface := MaterialClassifier.Surface

const CUES := {
	"glass": "hit_glass",
	"wood": "hit_wood",
	"drywall": "hit_drywall",
	"metal": "hit_metal",
	"ricochet": "ricochet",
	"concrete": "hit_concrete",
	"asphalt": "hit_asphalt",
	"dirt": "hit_dirt",
	"grass": "hit_grass",
	"flesh": "hit_flesh",
}

var played := 0
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _last_ms := -10000


func _init() -> void:
	name = "ImpactAudio"


func _ready() -> void:
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.max_distance = REACH
		voice.unit_size = 8.0
		voice.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		add_child(voice)
		_voices.append(voice)
	_warm()


func play_named(cue: String, at: Vector3, ricochet: bool = false) -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_ms < GAP_MS:
		return false
	_last_ms = now
	if _voices.is_empty():
		_ready()
	if ricochet:
		cue = "ricochet"
	if not CUES.has(cue):
		cue = "concrete"
	var voice := _idle_voice()
	voice.stream = _stream(cue)
	if is_inside_tree():
		voice.global_position = at
	voice.volume_db = -6.0 if ricochet else -8.5
	voice.pitch_scale = randf_range(0.93, 1.07)
	voice.play()
	played += 1
	if ricochet:
		WorldStimuli.crash(at, 22.0)
	return true


func play(surface: int, at: Vector3, ricochet: bool = false) -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_ms < GAP_MS:
		return false
	_last_ms = now
	if _voices.is_empty():
		_ready()
	var cue := _cue_name(surface, ricochet)
	var voice := _idle_voice()
	voice.stream = _stream(cue)
	if is_inside_tree():
		voice.global_position = at
	voice.volume_db = -6.0 if ricochet else -8.5
	voice.pitch_scale = randf_range(0.93, 1.07)
	voice.play()
	played += 1
	if ricochet:
		WorldStimuli.crash(at, 22.0)
	return true


func cue_for(surface: int, ricochet: bool = false) -> String:
	return _cue_name(surface, ricochet)


func clip_of(cue: String) -> AudioStreamWAV:
	return _stream(cue)


func voice_count() -> int:
	return _voices.size()


func _cue_name(surface: int, ricochet: bool) -> String:
	if ricochet:
		return "ricochet"
	match surface:
		Surface.GLASS:
			return "glass"
		Surface.WOOD:
			return "wood"
		Surface.DRYWALL:
			return "drywall"
		Surface.SHEET_METAL, Surface.REINFORCED_STEEL:
			return "metal"
		Surface.CONCRETE:
			return "concrete"
		Surface.DIRT:
			return "dirt"
		Surface.FLESH:
			return "flesh"
		_:
			return "concrete"


func _idle_voice() -> AudioStreamPlayer3D:
	for i in _voices.size():
		var index := (_next + i) % _voices.size()
		if not _voices[index].playing:
			_next = (index + 1) % _voices.size()
			return _voices[index]
	var stolen := _voices[_next]
	_next = (_next + 1) % _voices.size()
	stolen.stop()
	return stolen


func _warm() -> void:
	for key in CUES:
		Box.takes(CUES[key])


func _stream(cue: String) -> AudioStreamWAV:
	return Box.take(CUES[cue])
