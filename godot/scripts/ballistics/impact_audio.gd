class_name ImpactAudio
extends Node
## Procedural material hits: glass shatter, wood splinter, metal ping or ricochet, concrete
## or asphalt chip, dirt or grass thud. Voices are pooled and a short gap keeps shotguns
## and SMGs from stacking into a clip.

const RATE := 22050
const GAP_MS := 28
const VOICES := 6
const REACH := 56.0

const Surface := MaterialClassifier.Surface

## Tones: start, pitch, end pitch, fade, loudness, swell. Noises: start, fade, loudness, dull, swell.
const CUES := {
	"glass": {"long": 0.32,
		"tones": [[0.0, 3480.0, 2920.0, 18.0, 0.22, 0.0], [0.018, 4620.0, 3880.0, 16.0, 0.16, 0.0], [0.05, 2680.0, 2140.0, 14.0, 0.12, 0.0], [0.09, 5120.0, 2400.0, 20.0, 0.08, 0.0]],
		"noises": [[0.0, 42.0, 0.62, 0.04, 0.0], [0.04, 26.0, 0.28, 0.06, 0.0], [0.11, 22.0, 0.16, 0.10, 0.0]]},
	"wood": {"long": 0.24,
		"tones": [[0.0, 176.0, 82.0, 16.0, 0.50, 0.0], [0.0, 390.0, 210.0, 22.0, 0.16, 0.0], [0.012, 980.0, 420.0, 40.0, 0.06, 0.0]],
		"noises": [[0.0, 48.0, 0.54, 0.42, 0.0], [0.01, 34.0, 0.26, 0.28, 0.0]]},
	"drywall": {"long": 0.20,
		"tones": [[0.0, 140.0, 80.0, 20.0, 0.28, 0.0]],
		"noises": [[0.0, 42.0, 0.52, 0.55, 0.0]]},
	"metal": {"long": 0.36,
		"tones": [[0.0, 2140.0, 1880.0, 11.0, 0.36, 0.0], [0.0, 3680.0, 3220.0, 14.0, 0.22, 0.0], [0.0, 4920.0, 4100.0, 18.0, 0.10, 0.0], [0.0, 260.0, 150.0, 20.0, 0.18, 0.0]],
		"noises": [[0.0, 90.0, 0.22, 0.06, 0.0]]},
	"ricochet": {"long": 0.40,
		"tones": [[0.0, 2620.0, 860.0, 8.0, 0.38, 0.0], [0.0, 3920.0, 1540.0, 11.0, 0.20, 0.0], [0.02, 680.0, 260.0, 14.0, 0.18, 0.0]],
		"noises": [[0.0, 64.0, 0.30, 0.06, 0.0]]},
	"concrete": {"long": 0.22,
		"tones": [[0.0, 240.0, 96.0, 18.0, 0.34, 0.0], [0.0, 1420.0, 520.0, 32.0, 0.16, 0.0]],
		"noises": [[0.0, 58.0, 0.64, 0.18, 0.0], [0.008, 40.0, 0.28, 0.34, 0.0]]},
	"asphalt": {"long": 0.20,
		"tones": [[0.0, 280.0, 120.0, 20.0, 0.28, 0.0], [0.0, 1680.0, 640.0, 36.0, 0.18, 0.0]],
		"noises": [[0.0, 64.0, 0.66, 0.14, 0.0], [0.006, 46.0, 0.24, 0.28, 0.0]]},
	"dirt": {"long": 0.20,
		"tones": [[0.0, 90.0, 48.0, 18.0, 0.34, 0.0]],
		"noises": [[0.0, 38.0, 0.62, 0.72, 0.0]]},
	"grass": {"long": 0.18,
		"tones": [[0.0, 78.0, 42.0, 20.0, 0.26, 0.0]],
		"noises": [[0.0, 34.0, 0.58, 0.78, 0.0], [0.01, 28.0, 0.22, 0.55, 0.0]]},
	"flesh": {"long": 0.16,
		"tones": [[0.0, 120.0, 70.0, 22.0, 0.22, 0.0]],
		"noises": [[0.0, 60.0, 0.40, 0.48, 0.0]]},
}

var played := 0
var _made: Dictionary[String, AudioStreamWAV] = {}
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
		_stream(key)


func _stream(cue: String) -> AudioStreamWAV:
	if not _made.has(cue):
		_made[cue] = _make(CUES[cue])
	return _made[cue]


func _make(plan: Dictionary) -> AudioStreamWAV:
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
			wave[i] += sin(turn) * loud * minf((i - first) / swell, 1.0)
			turn += TAU * pitch / RATE
			pitch = lerpf(float(tone[2]), pitch, slide)
			loud *= fade
			if loud < 0.0004:
				break
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	for noise: Array in plan["noises"]:
		var first := int(float(noise[0]) * RATE)
		var fade := exp(-float(noise[1]) / RATE)
		var loud: float = noise[2]
		var swell := maxf(float(noise[4]) * RATE, 1.0)
		var held := 0.0
		for i in range(first, count):
			held = lerpf(dice.randf_range(-1.0, 1.0), held, float(noise[3]))
			wave[i] += held * loud * minf((i - first) / swell, 1.0)
			loud *= fade
			if loud < 0.0004:
				break
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * minf((count - i) / 220.0, 1.0) * 28000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
