extends RefCounted
## How a dog holds itself, by name, for the dogs of this game and for those of friends, whose
## game sends the name alone.

enum Pose { STAND, GO, SIT, LIE, SLEEP, BOW, POINT, TRACK, SCRATCH, HOWL, GUARD, COWER, EAT, HURT, HAPPY, BEG, LEAN, BELLY, CHEW, BESIDE }

## Everything that is not named is at rest.
const REST := {"sit": 0.0, "lie": 0.0, "curl": 0.0, "bow": 0.0, "point": 0.0, "nosing": 0.0, "scratch": 0.0, "crouch": 0.0, "flat": 0.0, "neck": 0.05, "head": 0.0, "ears": 0.3, "tail": 0.25, "wag": 0.05, "jaw": 0.0, "belly": 0.0, "leans": 0.0}
const HOLDS := {
	Pose.STAND: {},
	Pose.GO: {"neck": -0.16},
	Pose.SIT: {"sit": 1.0},
	Pose.LIE: {"lie": 1.0, "ears": 0.1, "tail": 0.0},
	Pose.SLEEP: {"lie": 1.0, "curl": 1.0, "ears": -0.15, "tail": 0.0, "wag": 0.0},
	Pose.BOW: {"bow": 1.0, "tail": 0.7, "wag": 1.0, "ears": 0.4, "jaw": 0.12},
	Pose.POINT: {"point": 1.0, "tail": 0.35, "ears": 0.9, "wag": 0.0, "neck": -0.05},
	Pose.TRACK: {"nosing": 1.0, "tail": 0.45, "wag": 0.25},
	Pose.SCRATCH: {"sit": 1.0, "scratch": 1.0, "ears": -0.2},
	Pose.HOWL: {"sit": 1.0, "neck": 0.55, "head": 0.50, "jaw": 0.26, "ears": -0.6, "wag": 0.0},
	Pose.GUARD: {"crouch": 0.35, "neck": -0.02, "ears": 1.0, "tail": 0.75, "wag": 0.0},
	Pose.COWER: {"crouch": 0.9, "neck": -0.35, "ears": -1.0, "tail": -1.0, "wag": 0.0},
	Pose.EAT: {"neck": -1.25, "head": -0.35, "ears": 0.0, "jaw": 0.12, "wag": 0.2},
	Pose.HURT: {"flat": 1.0, "neck": -0.15, "ears": -0.6, "tail": 0.0, "wag": 0.12},
	Pose.HAPPY: {"neck": 0.28, "ears": -0.35, "tail": 0.6, "wag": 1.0, "jaw": 0.12},
	Pose.BEG: {"sit": 1.0, "neck": 0.30, "ears": 0.5, "wag": 0.5},
	# Sitting against a hand or a leg, ears soft.
	Pose.LEAN: {"sit": 1.0, "leans": 1.0, "neck": 0.24, "head": 0.12, "ears": -0.5, "tail": 0.2, "wag": 0.55, "jaw": 0.07},
	Pose.BELLY: {"belly": 1.0, "neck": -0.10, "head": 0.25, "ears": -0.3, "tail": 0.1, "wag": 0.8, "jaw": 0.12},
	# Down with something between its paws.
	Pose.CHEW: {"lie": 1.0, "neck": -0.42, "ears": 0.1, "wag": 0.25, "jaw": 0.14},
	# Down against somebody, with its chin low.
	Pose.BESIDE: {"lie": 1.0, "leans": 0.7, "neck": -0.30, "head": -0.1, "ears": -0.2, "tail": 0.0, "wag": 0.12},
}


static func hold(rig: Node3D, pose: Pose) -> void:
	var held: Dictionary = HOLDS[pose]
	for key: String in REST:
		rig.set(key, held.get(key, REST[key]))
