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
	Kind.BODY: 0.14,
	Kind.HEAD: 0.14,
	Kind.ARMOR: 0.14,
	Kind.CRACK: 0.20,
	Kind.KILL: 0.24,
}


## The kind of a hit on this part of a body. `stopped` when gear or a shield took it.
static func of(zone: int, stopped: bool) -> Kind:
	if zone == Zombie.Zone.HEAD:
		return Kind.HEAD
	return Kind.ARMOR if stopped else Kind.BODY
