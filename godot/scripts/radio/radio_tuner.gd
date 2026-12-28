extends Node3D
## One radio that can be heard: a car's, or the handheld. It follows the schedule of its station,
## so switching it on lands in the middle of whatever is on.

const Stations := preload("res://scripts/radio/radio_stations.gd")
const Schedule := preload("res://scripts/radio/radio_schedule.gd")
const Songs := preload("res://scripts/radio/radio_songs.gd")
const Voices := preload("res://scripts/radio/radio_voices.gd")
const Library := preload("res://scripts/radio/radio_library.gd")

const QUIET := -60.0
const DUCK := -9.0  # The music, while the host talks over it.
const BED := -15.0  # The music under the host between songs.
const HISS := -22.0
const TUNING := 0.4  # Seconds of noise when the dial turns.
const SLIP := 0.7  # Further out of step than this, a song is moved along.
const SOON := 45.0

## What it is like out there, for the hosts: a call that returns {hour, weather, news, place, drop}.
static var world: Callable
static var _noise: AudioStreamWAV

signal changed

var station := -1
var level := 0.0  # In dB.
var spatial := false
var bus := &"Music"
## The key of the song that is on, or "" while the host talks or nothing has arrived yet.
var song := ""

var _library: Node
var _music: Node
var _voice: Node
var _bed: Node
var _hiss: Node
var _slot := {}
var _lines: Array[Array] = []  # [clip, starts, ends], in UTC.
var _line := ""
var _noisy := 0.0
var _check := 0.0
var _duck := 0.0


func _ready() -> void:
	_library = Library.of(get_tree())
	_music = _player()
	_voice = _player()
	_bed = _player()
	_hiss = _player()
	_hiss.stream = _static_noise()
	for player: Node in [_music, _voice, _bed, _hiss]:
		player.volume_db = QUIET
	set_process(station >= 0)


func _player() -> Node:
	var player: Node = AudioStreamPlayer3D.new() if spatial else AudioStreamPlayer.new()
	player.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	if spatial:
		player.unit_size = 5.0
		player.max_distance = 38.0
		player.panning_strength = 0.5
		player.attenuation_filter_cutoff_hz = 9000.0
	add_child(player)
	return player


func tune(which: int) -> void:
	which = which if Stations.known(which) else -1
	if which == station:
		return
	station = which
	_silence()
	_noisy = TUNING
	if is_node_ready():
		set_process(station >= 0)
	changed.emit()


func is_on() -> bool:
	return station >= 0


## The song and who made it, or the station's own words while its host talks.
func now_playing() -> Array[String]:
	if station < 0:
		return ["", ""]
	if song != "":
		return [String(Songs.ALL[song][0]), String(Songs.ALL[song][1])]
	var host: String = Stations.LIST[station]["host"]
	return [Stations.LIST[station]["name"], "On air: " + host if host != "" else "On air"]


func _silence() -> void:
	_slot = {}
	_lines.clear()
	_line = ""
	song = ""
	_duck = 0.0
	if _music == null:
		return
	for player: Node in [_music, _voice, _bed, _hiss]:
		player.stop()
	_music.stream = null
	_voice.stream = null
	_bed.stream = null


func _process(delta: float) -> void:
	var now: float = _library.now()
	if _slot.is_empty() or now >= _slot["until"] or now < _slot["from"]:
		_next_slot(now)
	_noisy = maxf(0.0, _noisy - delta)
	if _slot["talking"]:
		_library.song(_slot["song"])  # So it is here when the host is done.
		_play_bed(now)
	else:
		_play_song(now, delta)
	_speak(now)
	var talking := _line != ""
	_duck = move_toward(_duck, DUCK if talking and not _slot["talking"] else 0.0, delta * 24.0)
	_music.volume_db = level + _duck
	_voice.volume_db = level
	_bed.volume_db = level + (BED if talking else BED + 5.0)
	var heard: bool = _music.playing or _bed.playing or talking
	var hiss := _noisy > 0.0 or not heard
	if hiss and not _hiss.playing:
		_hiss.play()
	elif not hiss and _hiss.playing:
		_hiss.stop()
	_hiss.volume_db = level + HISS


func _next_slot(now: float) -> void:
	var before := song
	_slot = Schedule.now_on(station, now)
	song = "" if _slot["talking"] else String(_slot["song"])
	# The last words of a break run on into the song.
	_lines = _lines.filter(func(line: Array) -> bool: return line[2] > now)
	if _slot["talking"]:
		_music.stop()
		_lines.clear()
		var there: Dictionary = world.call() if world.is_valid() else {}
		for item in Schedule.talk(station, _slot["turn"], _slot["at"], there):
			var start: float = _slot["from"] + item[1]
			_lines.append([item[0], start, start + float(Voices.CLIPS[_id()][item[0]][1])])
	else:
		_bed.stop()
		_music.stop()
		_music.stream = null
	if song != before:
		changed.emit()


func _id() -> String:
	return Stations.LIST[station]["id"]


func _play_song(now: float, delta: float) -> void:
	var into: float = now - _slot["from"]
	_check -= delta
	if _slot["until"] - now < SOON:
		_library.song(Schedule.after(station, _slot["turn"], _slot["at"]))
	if _music.stream == null:
		var stream: AudioStream = _library.song(_slot["song"])
		if stream == null and _library.has_failed(_slot["song"]):
			# Without a connection, one that is already here will do.
			var other: String = _library.kept(Schedule.songs(station), _slot["at"])
			stream = _library.song(other) if other != "" else null
			if stream:
				song = other
				changed.emit()
		if stream == null:
			return
		_music.stream = stream
		_music.play(fposmod(into, stream.get_length()))
		_check = 2.0
	elif _check <= 0.0:
		_check = 4.0
		var length: float = _music.stream.get_length()
		var place := fposmod(into, length)
		if absf(_music.get_playback_position() - place) > SLIP and place < length - 1.0:
			_music.play(place)


func _play_bed(now: float) -> void:
	if _bed.playing or not Voices.CLIPS[_id()].has("bed_0"):
		return
	var voices: AudioStream = _library.voices(_id())
	if voices == null:
		return
	var clip: Array = Voices.CLIPS[_id()]["bed_0"]
	var into := maxf(0.0, now - float(_slot["from"]))
	if into < float(clip[1]):
		_bed.stream = voices
		_bed.play(float(clip[0]) + into)


func _speak(now: float) -> void:
	var wanted: Array = []
	for line in _lines:
		if now >= line[1] and now < line[2]:
			wanted = line
	if wanted.is_empty():
		if _line != "":
			_voice.stop()
			_line = ""
		return
	if wanted[0] == _line:
		return
	var voices: AudioStream = _library.voices(_id())
	if voices == null:
		return
	_voice.stream = voices
	_voice.play(float(Voices.CLIPS[_id()][wanted[0]][0]) + now - wanted[1])
	_line = wanted[0]


static func _static_noise() -> AudioStreamWAV:
	if _noise:
		return _noise
	var mix := 22050
	var count := mix * 2
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	var data := PackedByteArray()
	data.resize(count * 2)
	var slow := 0.0
	for i in count:
		slow = lerpf(slow, dice.randf_range(-1.0, 1.0), 0.45)
		var crackle := dice.randf_range(-0.8, 0.8) if dice.randf() < 0.0012 else 0.0
		data.encode_s16(i * 2, int(clampf(slow * 0.8 + crackle, -1.0, 1.0) * 32000.0))
	_noise = AudioStreamWAV.new()
	_noise.format = AudioStreamWAV.FORMAT_16_BITS
	_noise.mix_rate = mix
	_noise.data = data
	_noise.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_noise.loop_end = count
	return _noise
