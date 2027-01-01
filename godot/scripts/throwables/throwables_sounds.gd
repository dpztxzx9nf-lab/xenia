extends RefCounted
## The sounds of the gadgets.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"pin": "pin",
	"clink": "clink",
	"tick": "tick",
	"bang": "bang",
	"boom": "boom",
	"glass": "glass",
	"ignite": "ignite",
	"stick": "stick",
	"beep": "beep",
	"click": "click",
	"plant": "plant",
	"snap": "snap",
	"pop": "flare_pop",
	"alarm": "alarm_beep",
	"smoke": "smoke_pop",
}
const LOOPS: Array[String] = ["crackle", "hiss"]
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {
	"pin": [-12.0, 16.0, 4.0], "clink": [-9.0, 34.0, 6.0], "tick": [-13.0, 20.0, 4.0], "bang": [3.0, 280.0, 24.0],
	"boom": [4.0, 320.0, 26.0], "glass": [-2.0, 80.0, 10.0], "ignite": [-2.0, 60.0, 10.0], "stick": [-9.0, 22.0, 5.0],
	"beep": [-20.0, 16.0, 3.5], "click": [-10.0, 16.0, 5.0], "plant": [-8.0, 26.0, 6.0], "snap": [-4.0, 60.0, 9.0], "pop": [0.0, 130.0, 14.0],
	"smoke": [-3.0, 70.0, 10.0],
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])


## Fuel burning, or the hiss of a flare.
static func loop(name: String) -> AudioStreamWAV:
	return Box.loop("flare_loop" if name == "hiss" else "fire_loop")


## A voice that keeps going for as long as something burns, or null where there is no sound.
static func burning(name: String, loud: float, reach: float) -> AudioStreamPlayer3D:
	if WorldSfx.silent:
		return null
	var voice := AudioStreamPlayer3D.new()
	voice.stream = loop(name)
	voice.bus = WorldSfx.effects_bus()
	voice.volume_db = loud
	voice.max_distance = reach
	voice.unit_size = 7.0
	voice.autoplay = true
	return voice
