extends RefCounted
## Eating, cooking and wrapping a wound.

const Box := preload("res://scripts/audio/sound_box.gd")


static func eat() -> AudioStreamWAV:
	return Box.take("bite")


static func drink() -> AudioStreamWAV:
	return Box.take("drink")


static func cook() -> AudioStreamWAV:
	return Box.take("cook")


static func wrap() -> AudioStreamWAV:
	return Box.take("wrap")


static func wrap_done() -> AudioStreamWAV:
	return Box.take("wrap_done")


static func deny() -> AudioStreamWAV:
	return Box.take("deny")
