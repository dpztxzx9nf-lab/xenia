extends RefCounted
## The sounds of a pick in a lock, worked out once in code: the tick over a pin, a fuller one near the
## spot, a pin that sets, a core that shakes, a pick that snaps, and a lock that opens.

const Water := preload("res://scripts/water/water_audio.gd")
const RATE := 22050
const LONG := {"tick": 0.05, "near": 0.09, "set": 0.20, "shake": 0.07, "snap": 0.26, "open": 0.42, "in": 0.16}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(id: String) -> AudioStreamWAV:
	if not _made.has(id):
		_made[id] = _draw(id)
	return _made[id]


static func play(id: String, at: Vector3, db := -12.0, pitch := 1.0, reach := 16.0) -> void:
	WorldSfx.play_made(cue(id), at, db, reach, 3.0, pitch)


static func _draw(id: String) -> AudioStreamWAV:
	var long: float = LONG[id]
	var count := int(long * RATE)
	var wave := Water._noise(count, 0.8, 70 + id.length() + id.unicode_at(0))
	for i in count:
		var t := float(i) / RATE
		var hiss := wave[i]
		match id:
			"tick":
				wave[i] = (hiss * 0.5 + 0.4 * sin(TAU * 3900.0 * t)) * exp(-t * 260.0)
			"near":
				wave[i] = (hiss * 0.35 + 0.5 * sin(TAU * 1750.0 * t) + 0.3 * sin(TAU * 2900.0 * t)) * exp(-t * 95.0)
			"set":
				var late := maxf(0.0, t - 0.035)
				wave[i] = (hiss * 0.6 + 0.5 * sin(TAU * 2300.0 * t)) * exp(-t * 130.0)
				if t > 0.035:
					wave[i] += (0.7 * sin(TAU * 980.0 * late) + 0.35 * sin(TAU * 2640.0 * late) + hiss * 0.3) * exp(-late * 48.0)
			"shake":
				wave[i] = (hiss * 0.5 + 0.35 * sin(TAU * 620.0 * t) + 0.25 * sin(TAU * 1430.0 * t)) * exp(-t * 70.0)
			"snap":
				wave[i] = hiss * exp(-t * 120.0) * 1.2 + 0.45 * sin(TAU * (3400.0 - 2600.0 * t) * t) * exp(-t * 20.0)
			"open":
				var fall := maxf(0.0, t - 0.09)
				wave[i] = (hiss * 0.8 + 0.5 * sin(TAU * 1500.0 * t)) * exp(-t * 80.0)
				if t > 0.09:
					wave[i] += (0.75 * sin(TAU * 420.0 * fall) + 0.4 * sin(TAU * 1180.0 * fall) + hiss * 0.5) * exp(-fall * 26.0)
			"in":
				wave[i] = hiss * 0.5 * pow(sin(PI * t / long), 2.0) * (0.6 + 0.4 * signf(sin(TAU * 70.0 * t)))
		wave[i] *= minf(i / 20.0, 1.0) * minf((count - i) / 200.0, 1.0)
	return Water._pack(wave)
