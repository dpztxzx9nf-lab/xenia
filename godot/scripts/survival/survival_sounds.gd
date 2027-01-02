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


## A hard landing: a short grunt, made here so the world folder stays as it is.
static func land_hard() -> AudioStreamWAV:
	return _breath_clip(0.22, 0.55, 90.0)


## Catching breath after a run. Soft, and never the same length twice.
static func breath(spent: float) -> AudioStreamWAV:
	return _breath_clip(lerpf(0.28, 0.46, clampf(spent, 0.0, 1.0)), lerpf(0.22, 0.48, spent), 140.0)


static func _breath_clip(seconds: float, loud: float, tone: float) -> AudioStreamWAV:
	var mix := 22050
	var count := int(mix * seconds)
	var dice := RandomNumberGenerator.new()
	dice.seed = int(tone * 17.0 + seconds * 1000.0)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / mix
		var env := sin(PI * clampf(t / seconds, 0.0, 1.0))
		var noise := dice.randf_range(-1.0, 1.0)
		var value := (noise * 0.55 + sin(TAU * tone * t) * 0.18) * env * loud
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix
	wav.data = data
	return wav
