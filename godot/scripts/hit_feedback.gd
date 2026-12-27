extends RefCounted
## What a player's own shot did, in one place: the kinds of hit there are, how each is tinted
## and which cue it has. player.gd reports one with report_hit(); combat_hud.gd and
## dynamic_reticle.gd draw it, and gun_audio.gd plays it.

const Zombie := preload("res://scripts/zombie.gd")

enum Kind {
	BODY,  ## A plain hit.
	HEAD,  ## A headshot or another weak spot.
	ARMOR,  ## A plate, helmet or shield took it.
	CRACK,  ## A plate, helmet or shield gave way.
	KILL,
}

const TINTS := {
	Kind.BODY: Color.WHITE,
	Kind.HEAD: Color("FFC23D"),
	Kind.ARMOR: Color("4CCBFF"),
	Kind.CRACK: Color("4CCBFF"),
	Kind.KILL: Color("F0402E"),
}
## Each is one of WorldSfx.MARKS.
const CUES := {
	Kind.BODY: "hit",
	Kind.HEAD: "headshot",
	Kind.ARMOR: "armor",
	Kind.CRACK: "crack",
	Kind.KILL: "kill",
}
## Seconds that the reticle keeps the tint.
const HOLD := {
	Kind.BODY: 0.12,
	Kind.HEAD: 0.13,
	Kind.ARMOR: 0.14,
	Kind.CRACK: 0.20,
	Kind.KILL: 0.24,
}
## Extra pixels the reticle arms grow on the confirm pop. Kept small so the cross stays readable.
const POP := {
	Kind.BODY: 1.8,
	Kind.HEAD: 2.7,
	Kind.ARMOR: 1.9,
	Kind.CRACK: 2.5,
	Kind.KILL: 2.8,
}

const MIX := 22050
## Crisp procedural confirms, distinct from the recorded marks. Tests compare the streams.
const CONFIRMS := {
	Kind.BODY: {"long": 0.048, "tones": [[0.0, 980.0, 680.0, 56.0, 0.46, 0.0]], "noises": [[0.0, 100.0, 0.30, 0.28, 0.0]]},
	Kind.HEAD: {"long": 0.078, "tones": [[0.0, 1680.0, 1320.0, 34.0, 0.44, 0.0], [0.010, 2480.0, 2140.0, 42.0, 0.26, 0.0]], "noises": [[0.0, 130.0, 0.24, 0.10, 0.0]]},
	Kind.ARMOR: {"long": 0.080, "tones": [[0.0, 1760.0, 1740.0, 22.0, 0.28, 0.0], [0.0, 3120.0, 3090.0, 30.0, 0.16, 0.0], [0.0, 240.0, 140.0, 40.0, 0.30, 0.0]], "noises": [[0.0, 120.0, 0.34, 0.08, 0.0]]},
	Kind.CRACK: {"long": 0.110, "tones": [[0.0, 980.0, 620.0, 18.0, 0.34, 0.0], [0.018, 1640.0, 1210.0, 24.0, 0.22, 0.0]], "noises": [[0.0, 70.0, 0.40, 0.18, 0.0], [0.02, 55.0, 0.22, 0.30, 0.0]]},
	Kind.KILL: {"long": 0.160, "tones": [[0.0, 520.0, 390.0, 16.0, 0.36, 0.0], [0.055, 780.0, 620.0, 18.0, 0.32, 0.0]], "noises": [[0.0, 60.0, 0.20, 0.40, 0.0]]},
}

static var _clips: Dictionary = {}


## The kind of a hit on this part of a body. `stopped` when gear or a shield took it.
static func of(zone: int, stopped: bool) -> Kind:
	if zone == Zombie.Zone.HEAD:
		return Kind.HEAD
	return Kind.ARMOR if stopped else Kind.BODY


## Body, armor, headshot or kill, in that order of override. Used by the HUD path and by tests.
static func classify(zone: int, stopped: bool, killed: bool) -> Kind:
	return Kind.KILL if killed else of(zone, stopped)


static func cue_of(kind: Kind) -> String:
	return String(CUES[kind])


static func pop_of(kind: Kind) -> float:
	return float(POP[kind])


static func kind_of_cue(cue: String) -> Kind:
	for kind: Kind in CUES:
		if CUES[kind] == cue:
			return kind
	return Kind.BODY


## One short confirm, made once. Headless checks still build the stream.
static func confirm_clip(kind: Kind) -> AudioStreamWAV:
	if not _clips.has(kind):
		_clips[kind] = _make(CONFIRMS[kind])
	return _clips[kind]


static func _make(plan: Dictionary) -> AudioStreamWAV:
	var count := int(float(plan["long"]) * MIX)
	var wave := PackedFloat32Array()
	wave.resize(count)
	for tone: Array in plan["tones"]:
		var first := int(float(tone[0]) * MIX)
		var fade := exp(-float(tone[3]) / MIX)
		var loud: float = tone[4]
		var swell := maxf(float(tone[5]) * MIX, 8.0)
		var pitch: float = tone[1]
		var slide := exp(-8.0 / MIX)
		var turn := 0.0
		for i in range(first, count):
			wave[i] += sin(turn) * loud * minf((i - first) / swell, 1.0)
			turn += TAU * pitch / MIX
			pitch = lerpf(float(tone[2]), pitch, slide)
			loud *= fade
			if loud < 0.0004:
				break
	var dice := RandomNumberGenerator.new()
	dice.seed = 17 + count
	for noise: Array in plan["noises"]:
		var first := int(float(noise[0]) * MIX)
		var fade := exp(-float(noise[1]) / MIX)
		var loud: float = noise[2]
		var swell := maxf(float(noise[4]) * MIX, 1.0)
		var held := 0.0
		for i in range(first, count):
			held = lerpf(dice.randf_range(-1.0, 1.0), held, float(noise[3]))
			wave[i] += held * loud * minf((i - first) / swell, 1.0)
			loud *= fade
			if loud < 0.0004:
				break
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * minf((count - i) / 80.0, 1.0) * 28000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = MIX
	made.data = bytes
	return made
