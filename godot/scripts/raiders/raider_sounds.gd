extends RefCounted
## What raiders say and the radio noise around it. The words are short callouts over the speaker's
## head, with a voice behind them that cannot be made out. A squad says one thing at a time and then
## keeps quiet for a while.

const Box := preload("res://scripts/audio/sound_box.gd")

enum Bark { SPOTTED, HEARD, INFECTED, RELOAD, PUSH, FLANK, FALL_BACK, MAN_DOWN, LOST, INSPECT, MOVE_IN, CHARGE_SET, PULLED, GOT_IT, BAG_DOWN, CALL_OFF }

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
	Bark.MOVE_IN: ["Spread out. Charge on the wall.", "In and out. Watch the walls."],
	Bark.CHARGE_SET: ["Charge set! Get back!", "It's burning! Clear the wall!"],
	Bark.PULLED: ["They pulled the charge!", "Charge is dead! Set another!"],
	Bark.GOT_IT: ["Got the bag! To the truck!", "That's all of it! Go!"],
	Bark.BAG_DOWN: ["The bag! Get the bag!", "Somebody grab that bag!"],
	Bark.CALL_OFF: ["Not worth it! Truck, now!", "Forget it! We're leaving!"],
}
## These matter enough to be said while others are only waiting their turn.
const URGENT: Array[int] = [Bark.SPOTTED, Bark.INFECTED, Bark.FALL_BACK, Bark.MAN_DOWN, Bark.CHARGE_SET, Bark.PULLED, Bark.GOT_IT, Bark.BAG_DOWN, Bark.CALL_OFF]

const CUES := {
	"radio": "radio_talk",
	"shout": "shout",
	"search": "search",
}
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {"radio": [-13.0, 34.0, 6.0], "shout": [-7.0, 70.0, 9.0], "search": [-8.0, 20.0, 5.0]}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])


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
