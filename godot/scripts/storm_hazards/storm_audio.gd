class_name StormHazardAudio
extends Node
## Ozone crackle, the close thunderclap of a physical strike, and a low foghorn bed.
## Headless games and silenced audio skip playback; the cues still exist for checks.

const RATE := 22050

var last_cue := ""
var crackle_playing := false
var thunder_playing := false

var _crackle: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _fog: AudioStreamPlayer
var _made: Dictionary[String, AudioStreamWAV] = {}
var _silent := true


func _ready() -> void:
	name = "StormHazardAudio"
	_silent = WorldSfx.silent or DisplayServer.get_name() == "headless"
	_ensure()
	if _silent:
		return
	_crackle = _voice("Crackle")
	_thunder = _voice("Thunder")
	_fog = _voice("FogBed")


func cue(take: String) -> AudioStreamWAV:
	_ensure()
	return _made.get(take)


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


func set_fog_bed(amount: float) -> void:
	if _silent or _fog == null:
		return
	if amount < 0.08:
		if _fog.playing:
			_fog.stop()
		return
	_fog.volume_db = -22.0 + linear_to_db(sqrt(clampf(amount, 0.0, 1.0)))
	if not _fog.playing:
		_fog.stream = cue("fog")
		_fog.play()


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


func _ensure() -> void:
	if _made.size() == 3:
		return
	_made = {
		"crackle": _tone_burst(1.15, 2800.0, 0.22, true),
		"thunder": _thunderclap(),
		"fog": _fog_bed(),
	}


func _tone_burst(seconds: float, pitch: float, loud: float, crackle: bool) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9041
	for i in count:
		var t := float(i) / float(RATE)
		var env := (1.0 - t / seconds) * (0.35 + 0.65 * sin(t * 38.0) * sin(t * 38.0))
		var sample := sin(t * pitch * TAU) * 0.18
		if crackle:
			sample += (rng.randf() * 2.0 - 1.0) * (0.55 if rng.randf() > 0.82 else 0.08)
			sample += sin(t * 190.0 * TAU) * 0.12
		var v := int(clampf(sample * env * loud, -0.95, 0.95) * 32767.0)
		data.encode_s16(i * 2, v)
	return _wav(data, false)


func _thunderclap() -> AudioStreamWAV:
	var seconds := 3.4
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4419
	var dull := 0.0
	for i in count:
		var t := float(i) / float(RATE)
		var crack := exp(-t * 18.0) * (rng.randf() * 2.0 - 1.0)
		dull = lerpf(dull, rng.randf() * 2.0 - 1.0, 0.08)
		var roll := dull * exp(-t * 0.85) * 0.85
		var boom := sin(t * lerpf(72.0, 28.0, t / seconds) * TAU) * exp(-t * 1.6) * 0.7
		var v := int(clampf(crack * 0.7 + roll + boom, -0.95, 0.95) * 32767.0)
		data.encode_s16(i * 2, v)
	return _wav(data, false)


func _fog_bed() -> AudioStreamWAV:
	var seconds := 2.4
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var dull := 0.0
	for i in count:
		dull = lerpf(dull, rng.randf() * 2.0 - 1.0, 0.04)
		var fade := 0.5 - 0.5 * cos(float(i) / float(count) * TAU)
		var v := int(clampf(dull * 0.22 * fade, -0.9, 0.9) * 32767.0)
		data.encode_s16(i * 2, v)
	return _wav(data, true)


func _wav(data: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = data.size() / 2
	return wav
