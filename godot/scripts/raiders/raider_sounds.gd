extends RefCounted
## What raiders say and the radio noise around it. The words are short callouts over the speaker's
## head; the sounds are worked out from tones and noise, as in prop_sounds.gd. A squad says one
## thing at a time and then keeps quiet for a while.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

enum Bark { SPOTTED, HEARD, INFECTED, RELOAD, PUSH, FLANK, FALL_BACK, MAN_DOWN, LOST, INSPECT }

const LINES := {
	Bark.SPOTTED: ["Contact! Up ahead!", "Eyes on a survivor!", "There! Light them up!"],
	Bark.HEARD: ["You hear that?", "Shots close by. Check it.", "Something over there. Move."],
	Bark.INFECTED: ["Infected! Drop them!", "Dead ones coming in!", "They heard us! Hold them off!"],
	Bark.RELOAD: ["Reloading!", "Changing mags!", "Cover me!"],
	Bark.PUSH: ["Pushing up!", "Moving in!"],
	Bark.FLANK: ["Going around!", "On their side!"],
	Bark.FALL_BACK: ["Too many! Fall back!", "Back up, back up!"],
	Bark.MAN_DOWN: ["Man down!", "We lost one!"],
	Bark.LOST: ["Lost them. Back on the road.", "Nothing. Keep moving."],
	Bark.INSPECT: ["Check that one for parts.", "Hold here. Look it over."],
}
## These matter enough to be said while others are only waiting their turn.
const URGENT: Array[int] = [Bark.SPOTTED, Bark.INFECTED, Bark.FALL_BACK, Bark.MAN_DOWN]

const CUES := {
	# The set opens, somebody talks low into it, and it closes.
	"radio": {"long": 0.62,
		"tones": [[0.0, 1650.0, 1500.0, 60.0, 0.16, 0.0], [0.07, 168.0, 132.0, 9.0, 0.20, 0.02], [0.20, 196.0, 150.0, 10.0, 0.20, 0.02], [0.34, 158.0, 118.0, 9.0, 0.20, 0.02], [0.52, 1180.0, 1080.0, 60.0, 0.14, 0.0]],
		"noises": [[0.0, 7.0, 0.34, 0.25, 0.004], [0.07, 11.0, 0.42, 0.78, 0.02], [0.20, 12.0, 0.42, 0.72, 0.02], [0.34, 11.0, 0.42, 0.8, 0.02], [0.51, 26.0, 0.32, 0.2, 0.0]]},
	"shout": {"long": 0.46,
		"tones": [[0.0, 236.0, 172.0, 8.0, 0.34, 0.02], [0.0, 472.0, 344.0, 10.0, 0.14, 0.02], [0.18, 268.0, 158.0, 8.5, 0.34, 0.02], [0.18, 536.0, 316.0, 11.0, 0.13, 0.02]],
		"noises": [[0.0, 10.0, 0.42, 0.66, 0.02], [0.18, 10.0, 0.42, 0.7, 0.02]]},
	"search": {"long": 0.7,
		"tones": [[0.05, 310.0, 210.0, 30.0, 0.16, 0.0], [0.38, 1450.0, 1400.0, 46.0, 0.10, 0.0]],
		"noises": [[0.0, 9.0, 0.5, 0.45, 0.04], [0.16, 11.0, 0.45, 0.3, 0.03], [0.38, 40.0, 0.4, 0.2, 0.0]]},
}
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {"radio": [-13.0, 34.0, 6.0], "shout": [-7.0, 70.0, 9.0], "search": [-8.0, 20.0, 5.0]}


static func cue(name: String) -> AudioStreamWAV:
	var key := "raider_" + name
	if not Maker._made.has(key):
		Maker._made[key] = Maker._make(CUES[name])
	return Maker._made[key]


static func ready_all() -> void:
	if not WorldSfx.silent:
		for name: String in CUES:
			cue(name)


static func play(name: String, at: Vector3) -> void:
	if WorldSfx.silent:
		return
	var plan: Array = VOLUMES[name]
	WorldSfx.play_made(cue(name), at, plan[0], plan[1], plan[2])


## The sound that goes with a line: a shout in a fight, and otherwise the radio.
static func voice_of(bark: int) -> String:
	return "radio" if bark in [Bark.HEARD, Bark.LOST, Bark.INSPECT] else "shout"
