extends Resource
## Where the limbs of one sculpted zombie come off, and what is left on both sides. Made by
## tools/bake_zombie_limbs.gd and never changed by the game.
##
## Limbs count left arm, right arm, left leg, right leg. Each comes off at three depths: hand,
## forearm and arm, or foot, shin and leg. A cut is `limb * 3 + depth - 1`.

const CHAINS: Array[Array] = [
	["upperarm_l", "lowerarm_l", "hand_l"], ["upperarm_r", "lowerarm_r", "hand_r"],
	["thigh_l", "calf_l", "foot_l"], ["thigh_r", "calf_r", "foot_r"],
]
## Where arms and legs come apart, by depth: [segment of the chain, share of it].
const PLACES: Array[Array] = [[[1, 0.80], [0, 0.84], [0, 0.40]], [[1, 0.70], [1, 0.13], [0, 0.52]]]

## Where each cut lies, as the share of its limb that is painted into the body's CUSTOM1.
@export var at := PackedFloat32Array()
## The bone that each stump hangs on.
@export var stump_bones := PackedStringArray()
@export var stumps: Array[ArrayMesh] = []
## The bone that each severed piece is modelled around.
@export var piece_bones := PackedStringArray()
@export var pieces: Array[ArrayMesh] = []
## The middle of each piece and half its size, in the space of that bone.
@export var middles := PackedVector3Array()
@export var halves := PackedVector3Array()
## Middle of the cut and which way it faces, in the space of the piece's bone.
@export var mouths := PackedVector3Array()
@export var mouth_ways := PackedVector3Array()
