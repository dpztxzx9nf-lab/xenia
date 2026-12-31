extends RefCounted
## The sounds of a rod, worked out once in code: a cast through the air, the clicks of a reel, the
## drag that sings when a fish takes line, small and large plops, a fish on the bank and a line that
## breaks. Splashes come from water_audio.gd.

const Water := preload("res://scripts/water/water_audio.gd")
const RATE := 22050

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(id: String) -> AudioStreamWAV:
	if id == "splash" or id == "stroke":
		return Water.cue(id)
	if not _made.has(id):
		_made[id] = _loop(id) if id in ["reel", "drag"] else _once(id)
	return _made[id]


static func play(id: String, at: Vector3, db := -10.0, pitch := 1.0, reach := 40.0) -> void:
	WorldSfx.play_made(cue(id), at, db, reach, 6.0, pitch)


## A sound that goes on, to be switched on and off by who made it.
static func voice(into: Node3D, id: String) -> AudioStreamPlayer3D:
	var made := AudioStreamPlayer3D.new()
	made.name = id.capitalize()
	made.stream = cue(id)
	made.bus = WorldSfx.effects_bus()
	made.unit_size = 5.0
	made.max_distance = 26.0
	into.add_child(made)
	return made


## Clicks of a ratchet, a whole number of them in half a second.
static func _loop(id: String) -> AudioStreamWAV:
	var count := RATE / 2
	var clicks := 9 if id == "reel" else 31
	var hiss := Water._noise(count, 0.75, 5)
	var wave := PackedFloat32Array()
	wave.resize(count)
	for i in count:
		var in_click := fmod(float(i) * clicks / count, 1.0) * count / clicks / RATE
		var ring := sin(TAU * (2100.0 if id == "reel" else 3100.0) * in_click) + 0.6 * sin(TAU * (3350.0 if id == "reel" else 4700.0) * in_click)
		wave[i] = (ring * 0.30 + hiss[i] * 1.1) * exp(-in_click * (210.0 if id == "reel" else 320.0)) * 0.8
	var sound := Water._pack(wave)
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = count
	return sound


static func _once(id: String) -> AudioStreamWAV:
	var long: float = {"cast": 0.42, "plop": 0.34, "peck": 0.14, "snap": 0.30, "slap": 0.16, "hook": 0.24, "creak": 0.5}[id]
	var count := int(long * RATE)
	var wave := Water._noise(count, {"cast": 0.32, "plop": 0.25, "peck": 0.3, "snap": 0.9, "slap": 0.4, "hook": 0.6, "creak": 0.8}[id], 40 + id.length())
	for i in count:
		var t := float(i) / RATE
		var part := t / long
		var hiss := wave[i]
		match id:
			"cast":
				wave[i] = hiss * 2.4 * pow(sin(PI * pow(part, 0.7)), 2.0)
			"plop":
				wave[i] = (0.6 * sin(TAU * (240.0 + 520.0 * part) * t) * exp(-t * 15.0) + hiss * 1.2 * exp(-t * 11.0)) * 0.9
			"peck":
				wave[i] = (0.5 * sin(TAU * (420.0 + 900.0 * part) * t) + hiss * 0.4) * exp(-t * 34.0)
			"snap":
				wave[i] = hiss * exp(-t * 90.0) * 1.3 + 0.5 * sin(TAU * (900.0 - 700.0 * part) * t) * exp(-t * 16.0)
			"slap":
				wave[i] = (hiss * 2.0 + 0.6 * sin(TAU * 130.0 * t)) * exp(-t * 32.0)
			"hook":
				wave[i] = hiss * 1.6 * exp(-t * 16.0) + 0.35 * sin(TAU * (520.0 + 420.0 * part) * t) * exp(-t * 14.0)
			"creak":
				wave[i] = signf(sin(TAU * (62.0 + 26.0 * part) * t)) * 0.16 * pow(sin(PI * part), 2.0) + hiss * 0.08
		wave[i] *= minf(i / 60.0, 1.0) * minf((count - i) / 300.0, 1.0)
	return Water._pack(wave)
