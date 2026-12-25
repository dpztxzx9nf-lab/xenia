extends RefCounted
## The small sounds of a settlement: the shortwave set, tools at work, coins and a call for help.
## All worked out from tones and noise, as in prop_sounds.gd. Guns use the game's own shots.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

## A tone is [start, from Hz, to Hz, fade, loudness, swell]; a noise [start, fade, loudness, dullness, swell].
const CUES := {
	"on_air": {"long": 0.9,
		"tones": [[0.0, 740.0, 742.0, 9.0, 0.2, 0.01], [0.18, 988.0, 990.0, 8.0, 0.2, 0.01], [0.36, 1318.0, 1320.0, 5.0, 0.22, 0.01]],
		"noises": [[0.0, 3.0, 0.22, 0.45, 0.05]]},
	"off_air": {"long": 0.6,
		"tones": [[0.0, 620.0, 210.0, 7.0, 0.24, 0.0]],
		"noises": [[0.0, 9.0, 0.35, 0.5, 0.0], [0.3, 40.0, 0.4, 0.3, 0.0]]},
	"carrier": {"long": 0.75,
		"tones": [[0.05, 1180.0, 1176.0, 30.0, 0.14, 0.0], [0.17, 1180.0, 1176.0, 30.0, 0.14, 0.0], [0.29, 1180.0, 1176.0, 14.0, 0.14, 0.0]],
		"noises": [[0.0, 4.0, 0.2, 0.5, 0.08]]},
	"water": {"long": 0.9,
		"tones": [[0.1, 520.0, 380.0, 12.0, 0.05, 0.02], [0.35, 610.0, 430.0, 13.0, 0.05, 0.02]],
		"noises": [[0.0, 2.6, 0.32, 0.35, 0.12], [0.3, 4.0, 0.2, 0.25, 0.06]]},
	"harvest": {"long": 0.45,
		"tones": [[0.0, 210.0, 150.0, 24.0, 0.12, 0.0]],
		"noises": [[0.0, 15.0, 0.5, 0.3, 0.01], [0.16, 13.0, 0.4, 0.35, 0.01]]},
	"hammer": {"long": 0.5,
		"tones": [[0.0, 1960.0, 1940.0, 13.0, 0.26, 0.0], [0.0, 3130.0, 3110.0, 18.0, 0.14, 0.0], [0.0, 240.0, 150.0, 26.0, 0.4, 0.0]],
		"noises": [[0.0, 55.0, 0.6, 0.2, 0.0]]},
	"ratchet": {"long": 0.55,
		"tones": [[0.0, 2300.0, 2280.0, 70.0, 0.14, 0.0], [0.07, 2300.0, 2280.0, 70.0, 0.14, 0.0], [0.14, 2300.0, 2280.0, 70.0, 0.14, 0.0], [0.21, 2300.0, 2280.0, 70.0, 0.14, 0.0], [0.34, 900.0, 860.0, 30.0, 0.16, 0.0]],
		"noises": [[0.0, 70.0, 0.4, 0.15, 0.0], [0.07, 70.0, 0.4, 0.15, 0.0], [0.14, 70.0, 0.4, 0.15, 0.0], [0.21, 70.0, 0.4, 0.15, 0.0]]},
	"coins": {"long": 0.6,
		"tones": [[0.0, 3520.0, 3515.0, 16.0, 0.16, 0.0], [0.06, 4186.0, 4180.0, 14.0, 0.15, 0.0], [0.14, 3136.0, 3130.0, 13.0, 0.13, 0.0], [0.22, 4698.0, 4690.0, 13.0, 0.1, 0.0]],
		"noises": [[0.0, 60.0, 0.2, 0.1, 0.0]]},
	"call": {"long": 0.62,
		"tones": [[0.0, 300.0, 420.0, 5.0, 0.3, 0.03], [0.0, 600.0, 840.0, 7.0, 0.12, 0.03], [0.26, 420.0, 280.0, 6.0, 0.3, 0.02]],
		"noises": [[0.0, 7.0, 0.2, 0.7, 0.03]]},
	"bandage": {"long": 0.7,
		"tones": [[0.4, 180.0, 130.0, 20.0, 0.1, 0.0]],
		"noises": [[0.0, 6.0, 0.4, 0.2, 0.05], [0.3, 9.0, 0.45, 0.25, 0.03]]},
	"join": {"long": 0.8,
		"tones": [[0.0, 523.0, 523.0, 5.0, 0.2, 0.01], [0.12, 659.0, 659.0, 5.0, 0.2, 0.01], [0.24, 784.0, 784.0, 4.0, 0.22, 0.01]],
		"noises": []},
}
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {
	"on_air": [-9.0, 30.0, 5.0], "off_air": [-9.0, 30.0, 5.0], "carrier": [-19.0, 16.0, 3.0], "water": [-12.0, 20.0, 4.0],
	"harvest": [-11.0, 18.0, 4.0], "hammer": [-9.0, 34.0, 6.0], "ratchet": [-11.0, 26.0, 5.0], "coins": [-12.0, 18.0, 4.0],
	"call": [-6.0, 80.0, 10.0], "bandage": [-9.0, 16.0, 4.0], "join": [-9.0, 30.0, 6.0],
}


static func cue(name: String) -> AudioStreamWAV:
	var key := "settle_" + name
	if not Maker._made.has(key):
		Maker._made[key] = Maker._make(CUES[name])
	return Maker._made[key]


static func play(name: String, at: Vector3) -> void:
	if WorldSfx.silent or not CUES.has(name):
		return
	var plan: Array = VOLUMES[name]
	WorldSfx.play_made(cue(name), at, plan[0], plan[1], plan[2])
