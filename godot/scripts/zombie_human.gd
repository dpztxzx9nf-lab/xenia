extends Node3D

# Zombie bodies. Each variant is one sculpted, skinned scene on the player's bone
# names. The shared animation library gives the stride, and each variant bends it into
# its own posture, gait, attack and fall. Everything heavy is loaded once and shared.

## A foot of a heavy body came down.
signal stomped
## The fists of a ground slam landed.
signal slammed

enum Look {
	SHAMBLER, RUNNER, BRUTE, BOSS, WOMAN, OFFICE, JOGGER,
	PENSIONER, MECHANIC, STUDENT, HUNTER, MOTHER, CLERK, CAMPER, DRIFTER,
}
## How a body moves and fights. Several people share one gait, in the order of Zombie.Kind.
enum Gait { SHAMBLER, RUNNER, BRUTE, BOSS }

const STIFF_AFTER := 8
const Gear := preload("res://scripts/zombie_gear.gd")
const Ragdoll := preload("res://scripts/zombie_ragdoll.gd")
const Eyes := preload("res://scripts/zombie_eyes.gd")
const FootPlant := preload("res://scripts/foot_plant.gd")
const Wounds := preload("res://scripts/zombie_wounds.gd")
const Limbs := preload("res://scripts/zombie_limbs.gd")
const Balance := preload("res://scripts/zombie_balance.gd")
const Nature := preload("res://scripts/zombie_nature.gd")
const LIBRARY := preload("res://mockup_assets/ual/AnimationLibrary_Godot_Standard.gltf")
const BODY_SHADER := preload("res://shaders/zombie_body.gdshader")
const BODIES := {
	Look.SHAMBLER: preload("res://mockup_assets/zombies/v1/shambler.scn"),
	Look.RUNNER: preload("res://mockup_assets/zombies/v1/runner.scn"),
	Look.BRUTE: preload("res://mockup_assets/zombies/v1/brute.scn"),
	Look.BOSS: preload("res://mockup_assets/zombies/v1/boss.scn"),
	Look.WOMAN: preload("res://mockup_assets/zombies/v1/woman.scn"),
	Look.OFFICE: preload("res://mockup_assets/zombies/v1/office.scn"),
	Look.JOGGER: preload("res://mockup_assets/zombies/v1/jogger.scn"),
	Look.PENSIONER: preload("res://mockup_assets/zombies/v1/pensioner.scn"),
	Look.MECHANIC: preload("res://mockup_assets/zombies/v1/mechanic.scn"),
	Look.STUDENT: preload("res://mockup_assets/zombies/v1/student.scn"),
	Look.HUNTER: preload("res://mockup_assets/zombies/v1/hunter.scn"),
	Look.MOTHER: preload("res://mockup_assets/zombies/v1/mother.scn"),
	Look.CLERK: preload("res://mockup_assets/zombies/v1/clerk.scn"),
	Look.CAMPER: preload("res://mockup_assets/zombies/v1/camper.scn"),
	Look.DRIFTER: preload("res://mockup_assets/zombies/v1/drifter.scn"),
}
const MAPS := {
	Look.SHAMBLER: [preload("res://mockup_assets/zombies/v1/shambler_paint.webp"), preload("res://mockup_assets/zombies/v1/shambler_relief.webp")],
	Look.RUNNER: [preload("res://mockup_assets/zombies/v1/runner_paint.webp"), preload("res://mockup_assets/zombies/v1/runner_relief.webp")],
	Look.BRUTE: [preload("res://mockup_assets/zombies/v1/brute_paint.webp"), preload("res://mockup_assets/zombies/v1/brute_relief.webp")],
	Look.BOSS: [preload("res://mockup_assets/zombies/v1/boss_paint.webp"), preload("res://mockup_assets/zombies/v1/boss_relief.webp")],
	Look.WOMAN: [preload("res://mockup_assets/zombies/v1/woman_paint.webp"), preload("res://mockup_assets/zombies/v1/woman_relief.webp")],
	Look.OFFICE: [preload("res://mockup_assets/zombies/v1/office_paint.webp"), preload("res://mockup_assets/zombies/v1/office_relief.webp")],
	Look.JOGGER: [preload("res://mockup_assets/zombies/v1/jogger_paint.webp"), preload("res://mockup_assets/zombies/v1/jogger_relief.webp")],
	Look.PENSIONER: [preload("res://mockup_assets/zombies/v1/pensioner_paint.webp"), preload("res://mockup_assets/zombies/v1/pensioner_relief.webp")],
	Look.MECHANIC: [preload("res://mockup_assets/zombies/v1/mechanic_paint.webp"), preload("res://mockup_assets/zombies/v1/mechanic_relief.webp")],
	Look.STUDENT: [preload("res://mockup_assets/zombies/v1/student_paint.webp"), preload("res://mockup_assets/zombies/v1/student_relief.webp")],
	Look.HUNTER: [preload("res://mockup_assets/zombies/v1/hunter_paint.webp"), preload("res://mockup_assets/zombies/v1/hunter_relief.webp")],
	Look.MOTHER: [preload("res://mockup_assets/zombies/v1/mother_paint.webp"), preload("res://mockup_assets/zombies/v1/mother_relief.webp")],
	Look.CLERK: [preload("res://mockup_assets/zombies/v1/clerk_paint.webp"), preload("res://mockup_assets/zombies/v1/clerk_relief.webp")],
	Look.CAMPER: [preload("res://mockup_assets/zombies/v1/camper_paint.webp"), preload("res://mockup_assets/zombies/v1/camper_relief.webp")],
	Look.DRIFTER: [preload("res://mockup_assets/zombies/v1/drifter_paint.webp"), preload("res://mockup_assets/zombies/v1/drifter_relief.webp")],
}
# Small shifts in color, so two zombies in the same clothes differ. Each multiplies the
# painted color: jackets, trousers, shirts, skin and hair are drawn from these apart.
const COAT_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(0.86, 0.91, 0.98), Color(1.06, 0.97, 0.87), Color(0.90, 0.95, 0.87),
	Color(1.05, 0.91, 0.87), Color(0.68, 0.68, 0.70), Color(1.24, 1.22, 1.18),
]
const PANTS_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(0.70, 0.71, 0.74), Color(1.14, 1.06, 0.94), Color(0.94, 0.97, 0.90), Color(1.20, 1.20, 1.20),
]
const SHIRT_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(0.86, 0.91, 0.97), Color(1.04, 0.96, 0.85), Color(0.74, 0.75, 0.75), Color(0.92, 0.95, 0.88),
]
const SKIN_TINTS: Array[Color] = [
	# Ashen, cold, sallow, livid and bloodless. None of them is green.
	Color(1.22, 1.19, 1.18), Color(1.08, 1.07, 1.12), Color(1.27, 1.18, 1.08), Color(1.04, 0.95, 0.97), Color(1.38, 1.34, 1.32),
]
const HAIR_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(0.62, 0.62, 0.64), Color(1.20, 1.12, 1.02), Color(1.40, 1.40, 1.40), Color(1.10, 1.0, 0.92),
]

# How long each attack plays, and when in it the blow lands.
const ATTACK_TIME := {Gait.SHAMBLER: 0.72, Gait.RUNNER: 0.78, Gait.BRUTE: 1.55, Gait.BOSS: 1.55}
const ATTACK_LANDS := {Gait.SHAMBLER: 0.34, Gait.RUNNER: 0.34, Gait.BRUTE: 0.85, Gait.BOSS: 0.85}
const BITE_TIME := 0.38
# How fast the ground passes under the planted foot of each clip at its normal rate.
const WALK_PACE := {Gait.SHAMBLER: 0.95, Gait.RUNNER: 1.0, Gait.BRUTE: 1.0, Gait.BOSS: 1.0}
const SPRINT_PACE := 4.6
const LONGEST_WALK := 1.5  # How far a stride may be stretched before the steps must hurry.
const LONGEST_RUN := 1.2
const BLEND_TIME := 0.20
const STRIDES: Array[String] = ["Walk_Loop", "Sprint_Loop"]
const CRAWL_TIME := 0.8  # From the feet to the belly.
# A pull along the ground: how far ahead of the shoulder a hand comes down, how far the
# body passes over it, and the share of each cycle that it holds on for.
const PULL_AHEAD := 0.36
const PULL := 0.46
const PULL_HOLDS := 0.56
const PULL_LIFT := 0.09
const WRIST_HEIGHT := 0.036
const LEAP_AT := 0.13  # Seconds into its attack a runner leaves the ground, and for how long.
const LEAP_TIME := 0.28
const LEAP_HEIGHT := 0.09
const HIP_SHOVE := 0.12  # Meters for each radian that the chest is thrown.
const STEP_SHOVE := 0.05
const MOST_SHOVE := 0.10
const STAGGER := 0.07  # How far to the side a badly hurt one reels with every stride.
const HOWL_TIME := 1.75
const HOWL_STARTS := 0.50  # The breath before it.
const TIP_PULL := 15.0  # Gravity over the length of a body, as fast as things fall here.
const TIP_DONE := 1.55  # Radians: flat on its back.
const STILL_AFTER := 2.4  # Seconds after death by when nothing moves any more.
const RISE_TIME := 0.95
const FELLED_TIME := 0.34  # Down, when it is knocked down.
const ROLL_TIME := 0.5  # From however it landed onto its belly, before it can get up.
const UP_FROM := 0.7  # How far into lying down it is then. It does not rest first.
const FALLS_MOST := 14  # More than this at once, and the rest just lie down.
const TIP_LEAN := 0.95  # Radians of lean for each metre that its weight is off its feet.
const TIP_HIPS := 0.34  # And how far the hips go along.
const ARM_SWAY := Vector2(62.0, 6.5)  # How a loose arm hangs: what pulls it back, and what slows it.
const ARM_MOST := 1.5
const SPRING_TIME := 0.42  # Up from a crouch.
const LYING_AT := 1.2  # How far into the fall a sleeper lies.

# Parents come before children. Fingers are posed once and then left alone.
const BONE_MAP := {
	"DEF-hips": "pelvis", "DEF-spine.001": "spine_01", "DEF-spine.002": "spine_02", "DEF-spine.003": "spine_03",
	"DEF-neck": "neck_01", "DEF-head": "Head",
	"DEF-shoulder.L": "clavicle_l", "DEF-upper_arm.L": "upperarm_l", "DEF-forearm.L": "lowerarm_l", "DEF-hand.L": "hand_l",
	"DEF-shoulder.R": "clavicle_r", "DEF-upper_arm.R": "upperarm_r", "DEF-forearm.R": "lowerarm_r", "DEF-hand.R": "hand_r",
	"DEF-thigh.L": "thigh_l", "DEF-shin.L": "calf_l", "DEF-foot.L": "foot_l", "DEF-toe.L": "ball_l",
	"DEF-thigh.R": "thigh_r", "DEF-shin.R": "calf_r", "DEF-foot.R": "foot_r", "DEF-toe.R": "ball_r",
}
const FINGERS := ["index", "middle", "ring", "pinky"]

static var _materials: Dictionary = {}
static var _clips: Dictionary[AnimationLibrary, AnimationLibrary] = {}  # as it came -> only what _apply_pose reads
static var _stump: ArrayMesh

var _camera_fade := false
var look := Look.SHAMBLER
var gait := Gait.SHAMBLER
## The tints this body was given, by shader parameter.
var tints := {}
var crawling := false
var dead := false
var _ragdoll: Node = null
## The catchlight in them, after dark.
var eyes: Eyes
var _src: Skeleton3D
var _dst: Skeleton3D
var _anim: AnimationPlayer
var _order: Array[String] = []
var _slot := {}  # bone name -> place in the arrays below
var _from := PackedInt32Array()
var _to := PackedInt32Array()
var _above := PackedInt32Array()  # place of the parent, or -1
var _fit: Array[Quaternion] = []  # turns a library pose into this body's pose
var _carry: Array[Quaternion] = []
var _final: Array[Quaternion] = []
var _turn: Array[Quaternion] = []
var _aim: Array[Vector3] = []
var _aim_weight := PackedFloat32Array()
var _hip_source := Vector3.ZERO
var _hip_rest := Transform3D.IDENTITY
var _hip_scale := 1.0
var _calf_l := -1
var _calf_r := -1
var _shin_rest := Quaternion.IDENTITY
var _knees := 0.0  # How much of what holds the knees stiff there is right now.
var _hair := -1  # Only long hair has a bone.
var _jaw := -1
var _jaw_rest := Quaternion.IDENTITY
var _head_rest := Quaternion.IDENTITY
var _back_rest := Quaternion.IDENTITY
var _clip := ""
var _attack_left := 0.0
## Where somebody stands whom it has hold of, or INF, and whether they are down on their knees.
var hold_at := Vector3.INF
var hold_low := false
var _hold := 0.0
var _hold_last := Vector3.ZERO
var _bite := 0.0
var _slam_due := false
var _jolt := Vector2.ZERO  # Where the last hit is still throwing the body: sideways and forwards.
var _jolt_speed := Vector2.ZERO
var _snap := Vector2.ZERO  # The same for the head alone, which is lighter and quicker.
var _snap_speed := Vector2.ZERO
var _lag := 0.0  # 1 when the chest was hit and the head is left behind for a moment.
var _hit_way := Vector2.ZERO  # Which way the last hit went, in the same terms.
var _buckle_way := Vector2.ZERO
var _stumble_way := Vector2.ZERO
var _twist := 0.0  # Turned by a hit to one side of the middle.
var _twist_speed := 0.0
var _buckle := 0.0  # 1 when a leg was just shot, back to 0 as it straightens.
var _buckle_side := 1.0
var _stumble := 0.0  # 1 as it is driven back a step.
var _stumble_side := 1.0
var _reels := 0.0  # Off balance to its left or right with every stride, from what it has taken.
var _speed := 0.0
var _moving := 0.0
var _gait := 0.0  # Place in the walk cycle, 0 to 1.
var _fall := -1.0  # Seconds since death.
var _fall_forward := false
var _fall_turn := 0.0
var _fall_rate := 1.0
var _toppling := false  # Thrown on its back, by its own weight and the blow.
var _tip := 0.0  # How far over it is, in radians, and how fast it goes.
var _tip_speed := 0.0
var _whip := 0.0  # What a headshot adds to that.
var _landed := false
var _thud := 0.0  # Limbs that bounce once when the body comes down.
var _thud_speed := 0.0
var _dead_for := 0.0
var _skin_mesh: MeshInstance3D
var _legs: Array = []
var _attack_side := 1.0
var _crawl := 0.0
var _crawl_phase := 0.0
var _feet: FootPlant
var _stride := 1.0
var _on_ground := true
var _hands_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # Where each hand last held the ground.
var _leap_from := 0.0
var _pulled_from := Vector3.ZERO
var _hands_down: Array[bool] = [false, false]
var _posture := 1.0
var _haste := 0.0
var _clock := 0.0
var _head_gone := false
## Protective gear, on those who wear any.
var gear: Gear
## Flat on its face and quite still, like any other body. Cleared, it scrambles up.
var lying := false
var huddled := false  # Lying down, this one crouches over its knees instead.
var feeding := false  # On its knees over something, with both hands in it.
var climbing := false  # Hauling itself over a wall.
var sneaking := false  # Low and side on, for one that keeps to cover.
var winded := false  # Doubled over and swaying.
var frantic := false
var gaping := 0.0  # How far the jaw always hangs.
var slope := Basis.IDENTITY  # The ground under a sleeper.
var _stiff := Basis.IDENTITY  # The slope it was last posed on,
var _stiff_for := 0  # and for how many poses nothing about it has moved.
var _down := 0.0
## It did not lie down by itself.
var felled := false
## The weight of it against its feet: to its left and ahead, in metres, from zombie_balance.gd.
var off_feet := Vector2.ZERO
var _off := Vector2.ZERO
## It goes backwards, and its legs with it.
var backs := false
var _rolls := 0.0
var _was: Array[Quaternion] = []  # How every bone lay when physics let go of it,
var _was_hips := Vector3.ZERO
var _since := 1.0  # and how far it has come from there, 0 to 1.
var _astray := Transform3D.IDENTITY  # Where its body lay, as seen from where the zombie is.
# Loose arms, left and right: how far each hangs off its usual place, sideways and ahead.
var _hang: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _hang_speed: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _went := Vector3.ZERO  # How fast it went when that was last asked.
var _sneak := 0.0
var _fed := 0.0
var _haul := 0.0  # How far it has taken hold of a wall,
var _hauled := 0.0  # and for how many seconds.
var _gasp := 0.0
var _howl := -1.0  # Seconds into a howl.
# How a variant carries itself, on top of its gait. See BEARING in zombie_variants.gd.
var _bear_back := 0.0
var _bear_neck := 0.0
var _bear_cock := 0.0
var _bear_list := 0.0
var _bear_shoulders := 0.0
var _bear_knees := 0.0
var _bear_sway := 0.0
var _bear_twitch := 0.0
var _limp := 0.22  # How much the good leg hurries and the lame one drags.
# The walk of its nature, see GAIT in zombie_nature.gd.
var _nature := Nature.Sort.WORN
var _hangs := 0.16  # How far a hanging arm swings.
var _set := Vector2.ZERO  # How little the left and the right knee bend.
var _drags := 0.34
var _rocks := 1.0
var _longest := 1.0
var _loll := 0.0
var _leans := 0.0
## What it looks at, or INF for nothing, and how far the head has come round to that.
var watch := Vector3.INF
var _look := Vector2.ZERO  # Sideways and down.
var _keen := 0.0  # 1 while something has its attention.
var _glance := 3.0
var _perk := 0.0  # 1 as it notices somebody.
# How this one was broken: which arm reaches, how the head hangs.
var _reach := Vector2(0.5, 0.5)
var _tilt := 0.0
var _stoop := 1.0
## What it has been shot in, and how it carries that. Heavy bodies shrug it off.
var wounds := Wounds.new()
## What came off it, or null while it is whole.
var limbs: Limbs
const LOOK_MOST := Vector2(1.25, 0.6)
const LOOKS_BACK := 2.5
const HOLES := 6  # As many as the shader can draw.
const HOLE_MOST := 0.055
var _holes: Array[Vector4] = []
var _hole_next := 0
var _leg_blood := 0.0
var _shot_surface := preload("res://scripts/zombie_shot_surface.gd").new()


## The last place where a line met the skin: `position` in the world, `rest` on the resting body and
## `along`, how far along each limb that is.
var last_met := {}


## Where a shot first touches the posed body the player sees, or empty for a miss.
func intersect_skin(from: Vector3, to: Vector3) -> Dictionary:
	var skin: Dictionary = _shot_surface.intersect(from, to)
	if not skin.is_empty():
		last_met = skin
	if gear == null:
		return skin
	var worn := gear.intersect(from, to if skin.is_empty() else skin["position"])
	return skin if worn.is_empty() else {"position": worn["position"], "surface": "Gear"}


## The piece of gear that stops a shot before it reaches skin or cloth, or -1.
func covered_by(from: Vector3, to: Vector3) -> int:
	if gear == null:
		return -1
	var skin: Dictionary = _shot_surface.intersect(from, to)
	var worn := gear.intersect(from, to if skin.is_empty() else skin["position"])
	return -1 if worn.is_empty() else int(worn["part"])


func wear(outfit: int) -> void:
	gear = Gear.new()
	gear.put_on(outfit, (Look.keys()[look] as String).to_lower(), _dst, _camera_fade)
	var under: Dictionary = Gear.UNDER[outfit]
	for part: String in under:
		tint(part, tints[part] * under[part])


func tint(part: String, value: Variant) -> void:
	tints[part] = value
	_skin_mesh.set_instance_shader_parameter(part, value)


## Blood soaked into the trousers of one whose legs are ruined.
func wound_legs(amount: float) -> void:
	_leg_blood = amount
	_skin_mesh.set_instance_shader_parameter("leg_wound", amount)


## Take on what is missing, see zombie_limbs.gd. `quietly` for one that only now comes into view.
func lose_limbs(bits: int, away: Vector3, quietly: bool, clean := false) -> void:
	if _dst == null or bits == lost():
		return
	var before := lost()
	if limbs == null:
		limbs = Limbs.new(self, _dst, person())
	limbs.show_lost(bits, away, quietly, clean)
	wounds.no_hand = [arm_gone(1.0) > 0, arm_gone(-1.0) > 0]
	if quietly:
		return
	set_process(true)
	if dead:
		return
	var local := global_basis.inverse() * away
	for side: float in [1.0, -1.0]:
		var limb := Limbs.ARM_L if side > 0.0 else Limbs.ARM_R
		if Limbs.depth_of(bits, limb) > Limbs.depth_of(before, limb):
			# It spins half round after its arm, and then grabs for what is left of it.
			_twist_speed = clampf(_twist_speed - side * (-local.z) * 8.0 * (0.4 if gait >= Gait.BRUTE else 1.0), -11.0, 11.0)
			if gait < Gait.BRUTE and not crawling and not lying:
				wounds.clutch(_dst, side)
				stumble()


func person() -> String:
	return (Look.keys()[look] as String).to_lower()


## The middle of a hand, a forearm, a foot or a shin.
func limb_place(limb: int, depth: int) -> Vector3:
	var chain: Array = Limbs.CHAINS[limb]
	var end := _dst.get_bone_global_pose(_dst.find_bone(chain[2]))
	var above := _dst.get_bone_global_pose(_dst.find_bone(chain[1])).origin
	return _dst.global_transform * (end.origin + (end.origin - above).normalized() * 0.07 if depth == 1 else above.lerp(end.origin, 0.6))


func lost() -> int:
	return limbs.lost if limbs else 0


## How much of an arm is missing: 1 for a hand, 2 for the forearm as well and 3 for all of it.
func arm_gone(side: float) -> int:
	return Limbs.depth_of(limbs.lost, Limbs.ARM_L if side > 0.0 else Limbs.ARM_R) if limbs else 0


## Called back by `limbs`: from now on everything ends where they do.
func limbs_changed() -> void:
	var ends := limbs.ends()
	_skin_mesh.set_instance_shader_parameter("ends", ends)
	_shot_surface.ends = ends
	if gear:
		gear.end_at(ends)
	var worn := _dst.get_node_or_null("Everyday") as MeshInstance3D
	if worn:
		worn.material_override = Limbs.rags(_camera_fade)
		worn.set_instance_shader_parameter("ends", ends)


## A severed piece looks as it did on the body.
func paint_piece(piece: MeshInstance3D) -> void:
	piece.set_surface_override_material(0, _material())
	for part: String in tints:
		piece.set_instance_shader_parameter(part, tints[part])
	piece.set_instance_shader_parameter("leg_wound", _leg_blood)
	_show_holes(piece)


## A hole where a shot met the skin. `rest` is that place on the resting body, from intersect_skin.
func open_wound(rest: Vector3, size: float) -> void:
	if size <= 0.0:
		return  # A kick leaves none, and the paint looks no further than an empty first one.
	for i in _holes.size():
		var old := _holes[i]
		if Vector3(old.x, old.y, old.z).distance_to(rest) < maxf(old.w, size) * 1.3:
			# Into the same place again.
			_holes[i].w = minf(maxf(old.w, size) * 1.18, HOLE_MOST)
			_show_holes(_skin_mesh)
			return
	var hole := Vector4(rest.x, rest.y, rest.z, size)
	if _holes.size() < HOLES:
		_holes.append(hole)
	else:
		_holes[_hole_next] = hole
		_hole_next = (_hole_next + 1) % HOLES
	_show_holes(_skin_mesh)


func _show_holes(on: MeshInstance3D) -> void:
	for i in _holes.size():
		on.set_instance_shader_parameter("wound_" + "abcdef"[i], _holes[i])


## `seed_value` is shared online. It alone decides the tints and habits of this body.
func setup(which: int, seed_value: int = 0, camera_fade: bool = false, moves_like: int = -1) -> void:
	_camera_fade = camera_fade
	look = which as Look
	# The first looks are named after their gait. Everyone else shambles unless told otherwise.
	gait = (moves_like if moves_like >= 0 else (which if which <= Look.BOSS else 0)) as Gait
	process_priority = 80
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(seed_value * 7919 + which)
	_clock = dice.randf() * 20.0
	_attack_side = -1.0 if dice.randf() < 0.5 else 1.0
	# A shambler leads with one arm and lets the other hang.
	_reach = Vector2(dice.randf_range(0.62, 1.0), dice.randf_range(0.08, 0.40))
	if dice.randf() < 0.5:
		_reach = Vector2(_reach.y, _reach.x)
	_tilt = dice.randf_range(0.10, 0.34) * (-1.0 if dice.randf() < 0.5 else 1.0)
	_stoop = dice.randf_range(0.85, 1.2)
	var library := LIBRARY.instantiate()
	add_child(library)
	for mesh in library.find_children("*", "MeshInstance3D", true, false):
		mesh.free()
	var body := (BODIES[look] as PackedScene).instantiate() as Node3D
	body.rotation.y = PI
	add_child(body)
	_src = library.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_anim = library.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_trim_clips()
	_dst = body.get_node("Skeleton") as Skeleton3D
	var mesh_node := _dst.get_node("Body") as MeshInstance3D
	mesh_node.set_surface_override_material(0, _material())
	_skin_mesh = mesh_node
	tints = tints_for(seed_value)
	for part: String in tints:
		mesh_node.set_instance_shader_parameter(part, tints[part])
	_shot_surface.setup(mesh_node, _dst)
	if Ragdoll.can_simulate():
		Gear.tailor(look, mesh_node, _dst)
	eyes = Eyes.new()
	eyes.setup(look)
	_dst.add_child(eyes)
	_link_bones()
	_pose_fingers()
	_play_clip("Idle_Loop")
	_anim.seek(dice.randf() * _anim.get_animation("Idle_Loop").length, true)
	_apply_pose(0.0)


## Take on the bearing of a variant. The sides it leans to are its own, from the shared number.
func carry_self(bearing: Dictionary) -> void:
	var side := signf(_tilt)
	_bear_back = bearing.get("back", 0.0)
	_bear_neck = bearing.get("neck", 0.0)
	_bear_cock = float(bearing.get("cock", 0.0)) * side
	_bear_list = float(bearing.get("list", 0.0)) * side
	_bear_shoulders = bearing.get("shoulders", 0.0)
	_bear_knees = bearing.get("knees", 0.0)
	_bear_sway = bearing.get("sway", 0.0)
	_bear_twitch = bearing.get("twitch", 0.0)
	_limp = bearing.get("limp", _limp)


## Take on how its nature stands and walks.
func take_nature(nature: Nature) -> void:
	_nature = nature.sort
	_glance = nature.glances
	var walk: Dictionary = Nature.GAIT[_nature]
	if gait >= Gait.BRUTE or walk.is_empty():
		return
	_stoop *= float(walk.get("stoop", 1.0))
	_tilt *= float(walk.get("tilt", 1.0))
	_hangs = walk.get("swing", _hangs)
	_drags = walk.get("drag", _drags)
	_rocks = walk.get("roll", 1.0)
	_longest = walk.get("step", 1.0)
	_loll = float(walk.get("loll", 0.0)) - float(walk.get("lift", 0.0))
	_leans = walk.get("lean", 0.0)
	_limp = walk.get("limp", _limp)
	var lame_left := _tilt > 0.0
	var arms: Vector2 = walk["reach"]
	# The arm over the good leg leads.
	_reach = arms if lame_left else Vector2(arms.y, arms.x)
	var knees: Vector2 = walk.get("stiff", Vector2.ZERO)
	_set = Vector2(knees.y, knees.x) if lame_left else knees


## It notices something: the head comes up and the back straightens a little.
func perk() -> void:
	if not dead and not lying:
		_perk = 1.0


## A foot catches on something, and the next one has to save it.
## How high it stands on somebody who lies there, in metres. The body follows in a step's time.
var on_top := 0.0
var _raised := 0.0


func _step_over(delta: float) -> void:
	if _raised == 0.0 and on_top == 0.0:
		return
	_raised = move_toward(_raised, on_top if not (dead or lying or is_falling()) else 0.0, delta * 1.3)
	if not dead and _astray == Transform3D.IDENTITY:
		position.y = _raised


func trip() -> void:
	if dead or crawling or lying or _stumble > 0.0:
		return
	_hit_way = Vector2(0.0, 1.0)
	stumble()
	_jolt_speed = (_jolt_speed + Vector2(0.0, 5.0)).limit_length(14.0)


## Shake from a hit. `away` is the direction in the world the hit pushes towards, and `at`
## where it struck. A head snaps, a leg buckles and a shoulder turns.
func react_hit(head: bool = false, away: Vector3 = Vector3.ZERO, power: float = 1.0, legs: bool = false, at: Vector3 = Vector3.ZERO) -> bool:
	if dead:
		return true
	var local := global_basis.inverse() * away if away != Vector3.ZERO else Vector3.BACK
	# The body faces -Z here and +Z inside the skeleton.
	var push := Vector2(-local.x, -local.z).normalized()
	var stout := 0.45 if gait >= Gait.BRUTE else 1.0
	var side := _side_of(at)
	_hit_way = push
	_lag = 0.0 if head or legs else 1.0
	# Part of it shows in the very first frame, so the body answers together with the sound.
	if head:
		_snap = (_snap + push * 0.16 * minf(power, 1.6) * stout).limit_length(0.8)
		_snap_speed = (_snap_speed + push * 27.0 * power * stout).limit_length(38.0)
	elif legs:
		_buckle = maxf(_buckle, minf(power, 1.2) * stout)
		_buckle_side = side
		_buckle_way = push
	else:
		_jolt = (_jolt + push * 0.05 * minf(power, 1.6) * stout).limit_length(0.5)
	# A push on the left shoulder from ahead turns it to the left, and so on.
	_twist_speed = clampf(_twist_speed - side * push.y * 5.0 * power * stout * (0.4 if head or legs else 1.0), -9.0, 9.0)
	var shove := push * (1.1 if head else (0.6 if legs else 1.0)) * power
	if gait >= Gait.BRUTE:
		shove *= 0.45
	_jolt_speed = (_jolt_speed + shove * (7.5 if head or legs else 10.5)).limit_length(14.0)
	if not legs and not crawling:
		# The arm on that side is flung after the shoulder.
		var arm := 0 if side > 0.0 else 1
		_hang_speed[arm] = (_hang_speed[arm] + push * (3.0 if head else 8.0) * power * stout).limit_length(13.0)
	if gait < Gait.BRUTE and _dst and not crawling and not lying:
		var struck := _dst.global_transform.affine_inverse() * (at if at != Vector3.ZERO else chest_position() - away * 0.15)
		wounds.take(_dst, struck, power, head, legs, side)
	return true


## Which side of the body a point is on: 1 for its left. Either one when nobody knows.
func _side_of(at: Vector3) -> float:
	var across := -(global_transform.affine_inverse() * at).x if at != Vector3.ZERO else 0.0
	return signf(across) if absf(across) > 0.03 else (1.0 if randf() < 0.5 else -1.0)


## An attack is under way, or has only just landed.
func is_attacking() -> bool:
	return _attack_left > 0.0


## Driven back: one foot catches the weight behind it.
func stumble() -> void:
	if not dead and _stumble < 0.3:
		_stumble = 1.0
		_stumble_way = _hit_way
		# The foot on the side it is thrown to is the one that catches it.
		_stumble_side = signf(_hit_way.x) if absf(_hit_way.x) > 0.5 else -_stumble_side


## Draw a breath, throw the head back and scream.
func howl() -> void:
	if not dead:
		_howl = 0.0


func hush() -> void:
	_howl = -1.0


## Take up the present posture at once, for a zombie that is only now coming into view.
func settle() -> void:
	_down = 1.0 if lying else 0.0
	_crawl = 1.0 if crawling else 0.0
	_sneak = 1.0 if sneaking else 0.0
	_fed = 1.0 if feeding else 0.0
	_gasp = 1.0 if winded else 0.0


func animate(delta: float, speed: float, sprinting: bool, on_floor: bool) -> void:
	if dead:
		return
	_on_ground = on_floor
	_speed = speed
	eyes.tick(delta, lying and not felled)
	_attack_left = maxf(_attack_left - delta, 0.0)
	_hold = move_toward(_hold, 1.0 if hold_at.is_finite() and not lying else 0.0, delta / 0.16)
	_bite = maxf(_bite - delta / BITE_TIME, 0.0)
	if _slam_due and ATTACK_TIME[gait] - _attack_left >= ATTACK_LANDS[gait]:
		_slam_due = false
		slammed.emit()
	_crawl = move_toward(_crawl, 1.0 if crawling else 0.0, delta / CRAWL_TIME)
	_rolls = maxf(_rolls - delta, 0.0)
	if _rolls <= 0.0 or lying:
		_down = move_toward(_down, 1.0 if lying else 0.0, delta / (FELLED_TIME if lying and felled else (SPRING_TIME if huddled else RISE_TIME)))
	_sneak = move_toward(_sneak, 1.0 if sneaking else 0.0, delta / 0.5)
	_fed = move_toward(_fed, 1.0 if feeding and not crawling else 0.0, delta / 0.8)
	_haul = move_toward(_haul, 1.0 if climbing else 0.0, delta / 0.3)
	_hauled = _hauled + delta if climbing else 0.0 if _haul <= 0.0 else _hauled
	_gasp = move_toward(_gasp, 1.0 if winded else 0.0, delta / 0.28)
	if _howl >= 0.0:
		_howl = _howl + delta if _howl < HOWL_TIME else -1.0
	_crawl_phase = fmod(_crawl_phase + delta * minf(0.6 + speed * TAU * PULL_HOLDS / PULL, 16.0), TAU)
	_moving = move_toward(_moving, 1.0 if speed > 0.15 else 0.0, delta / 0.25)
	var running := sprinting and speed > (2.4 if gait == Gait.RUNNER else 0.15) and gait < Gait.BRUTE
	_haste = move_toward(_haste, 1.0 if running else 0.0, delta / 0.22)
	var want := "Idle_Loop"
	var pace := 1.0
	if speed > 0.15 and not crawling:
		want = "Sprint_Loop" if running else "Walk_Loop"
		# Match the feet to the ground speed so faster zombies do not slide.
		pace = speed / (SPRINT_PACE if running else float(WALK_PACE[gait]))
		# Longer strides and quicker ones share the work.
		var stride := clampf(sqrt(pace), 0.7, LONGEST_RUN if running else LONGEST_WALK * _longest)
		_stride = lerpf(_stride, stride, 1.0 - exp(-10.0 * delta))
		pace = clampf(pace / stride, 0.3, 2.0)
		if gait == Gait.SHAMBLER and not running:
			# The good leg hurries and the lame one drags.
			pace *= 1.0 + _limp * sin(_gait * TAU + (0.0 if _tilt > 0.0 else PI))
	if want != _clip:
		_play_clip(want)
	# Whoever plays dead does not breathe.
	_anim.speed_scale = 0.0 if lying else (-pace if backs else pace)
	_follow_gait()


func _follow_gait() -> void:
	if not _anim.is_playing() or _anim.current_animation_length <= 0.0:
		return
	var before := _gait
	_gait = fposmod(_anim.current_animation_position / _anim.current_animation_length, 1.0)
	if gait >= Gait.BRUTE and _clip == "Walk_Loop" and _speed > 0.6 and not crawling:
		# The feet of the walk clip touch down here.
		for contact: float in [0.48, 0.98]:
			if before < contact and _gait >= contact and _gait - before < 0.5:
				stomped.emit()


## Whether it kneels with its face down, or is hardly up from there.
func bent_low() -> bool:
	return _fed > 0.5


func rise_time() -> float:
	return SPRING_TIME if huddled else (RISE_TIME * _down + _rolls if _rolls > 0.0 else RISE_TIME)


func attack() -> void:
	if dead:
		return
	_attack_left = ATTACK_TIME[gait]
	_attack_side = -_attack_side
	if arm_gone(_attack_side) > arm_gone(-_attack_side):
		_attack_side = -_attack_side  # With the arm it still has.
	_slam_due = gait >= Gait.BRUTE and not crawling


## Fall down and stay there. `away` is the direction in the world the last hit pushed.
## Crawlers simply go limp where they are.
## `force` is 1 for a rifle bullet, more for whatever hits harder. A shot to the head from
## ahead snaps it back, and one to the legs drops it on its knees.
func die(away: Vector3 = Vector3.ZERO, force: float = 1.0, head: bool = false, legs: bool = false, at: Vector3 = Vector3.ZERO) -> void:
	dead = true
	eyes.close()
	_slam_due = false
	_attack_left = 0.0
	_howl = -1.0
	if crawling:
		return
	if _down > 0.0:
		# Caught on the ground or half way up from it.
		_fall_forward = true
		_fall = _down * (0.34 if huddled else LYING_AT)
		_anim.speed_scale = 0.0
		return
	_fall = 0.0
	var local := global_basis.inverse() * away
	local.y = 0.0
	# Heavy bodies drop to their knees and pitch forwards. The rest fall the way they were hit.
	_fall_forward = gait >= Gait.BRUTE or legs or local.z < -0.2 * local.length()
	_fall_rate = clampf(0.85 + 0.25 * force, 1.0, 1.3) if gait < Gait.BRUTE else 1.0
	if legs and gait < Gait.BRUTE:
		# Down over the leg that gave way, whoever shot it.
		_fall_turn = 0.4 * _side_of(at)
	elif away != Vector3.ZERO and gait < Gait.BRUTE:
		var facing := Vector3.FORWARD if _fall_forward else Vector3.BACK
		_fall_turn = clampf(facing.signed_angle_to(local.normalized(), Vector3.UP), -1.2, 1.2)
	if _fall_forward:
		_anim.speed_scale = 0.0
	elif head or force > 1.2:
		_toppling = true
		_tip_speed = 1.1 + 1.1 * force
		_whip = 1.0 if head else 0.0
		_anim.speed_scale = 0.0
	else:
		_play_clip("Death01", false)
		_anim.speed_scale = (1.45 if gait == Gait.RUNNER else 1.2) * _fall_rate


## The dead lie along the ground they fell on. `normal` is which way it faces.
func lie_on(normal: Vector3, delta: float) -> void:
	# The skeleton is turned half way round from the body.
	var tilt := (global_basis.inverse() * normal).normalized()
	var flat := Basis(Quaternion(Vector3.UP, Vector3(-tilt.x, tilt.y, -tilt.z).normalized()))
	slope = slope.orthonormalized().slerp(flat, 1.0 - exp(-14.0 * delta))


func lose_head() -> void:
	if _head_gone or _dst == null:
		return
	_head_gone = true
	eyes.lose()
	if gear:
		gear.show_stage(Gear.Part.HELMET, Gear.Stage.GONE)
	var head := _dst.find_bone("Head")
	_dst.set_bone_pose_scale(head, Vector3.ONE * 0.001)
	# What is left of the neck.
	var mount := BoneAttachment3D.new()
	mount.bone_name = "neck_01"
	_dst.add_child(mount)
	var flesh := MeshInstance3D.new()
	flesh.mesh = _stump_mesh()
	flesh.position = _dst.get_bone_rest(head).origin
	flesh.scale = Vector3.ONE * (1.15 if gait >= Gait.BRUTE else 1.0)
	mount.add_child(flesh)


## Hand the body over to physics, as it is now. See zombie_ragdoll.gd.
func start_ragdoll(params: Dictionary) -> bool:
	if _dst == null or not Ragdoll.can_simulate():
		return false
	dead = true
	eyes.close()
	_slam_due = false
	_attack_left = 0.0
	_howl = -1.0
	if _anim != null:
		_anim.active = false
	var rag_params := params.duplicate()
	rag_params["head_gone"] = _head_gone
	rag_params["lost"] = lost()
	rag_params["heavy"] = gait >= Gait.BRUTE
	rag_params["low"] = crawling or _down > 0.3 or bent_low()
	rag_params["owner_root"] = get_parent()
	_since = 1.0
	_astray = Transform3D.IDENTITY
	if is_falling():
		if _ragdoll.is_simulating():
			_ragdoll.let_die(rag_params)
			return true
		_ragdoll.queue_free()
		rag_params["low"] = true
	_ragdoll = Ragdoll.activate(_dst, rag_params)
	return _ragdoll != null


## Knocked off its feet, and alive. It falls by physics and lies there, until get_back takes it up.
## False when it has to make do with lying down.
func start_fall(params: Dictionary) -> bool:
	if _dst == null or dead or has_ragdoll() or lying or climbing or pose_every > 1 or not Ragdoll.can_simulate() or Ragdoll.active_count() >= FALLS_MOST:
		return false
	_howl = -1.0
	_attack_left = 0.0
	_slam_due = false
	var all := params.duplicate()
	all["alive"] = true
	all["head_gone"] = false
	all["lost"] = lost()
	all["heavy"] = gait >= Gait.BRUTE
	all["low"] = false
	all["owner_root"] = get_parent()
	_ragdoll = Ragdoll.activate(_dst, all)
	if _ragdoll == null:
		return false
	_since = 1.0
	wounds.forget()
	set_process(true)
	return true


## On the ground or on the way there, and alive.
func is_falling() -> bool:
	return _ragdoll != null and is_instance_valid(_ragdoll) and _ragdoll.is_alive()


## How fast its weight still goes, whatever its arms and legs are up to.
func fall_pace() -> float:
	return _ragdoll.trunk_pace if is_falling() and _ragdoll.is_simulating() else 0.0


func tether_fall(at: Vector3) -> void:
	if is_falling():
		_ragdoll.tether = at


func jerk_fall(at: Vector3, speed: Vector3) -> void:
	if is_falling():
		_ragdoll.jerk(at, speed)


## Which way its head lies from its hips, along the ground.
func lies_along(up: Vector3) -> Vector3:
	var hips := _dst.global_transform * _dst.get_bone_global_pose(_to[0]).origin
	var along := (head_position() - hips).slide(up)
	return along.normalized() if along.length() > 0.05 else -global_basis.z.slide(up).normalized()


## Physics lets go of it and it has its muscles back: it rolls over and gets up from there, or crawls
## on. Call `between` to move the zombie to where its body lies, if this game runs it.
func get_back(between := Callable()) -> void:
	if not is_falling():
		return
	_ragdoll.freeze()
	var old := _dst.global_transform.orthonormalized()
	_was.clear()
	for bone in _to:
		_was.append(_dst.get_bone_pose_rotation(bone))
	_was_hips = _dst.get_bone_pose_position(_to[0])
	var up: Vector3 = get_parent_node_3d().global_basis.y.normalized()
	var along := lies_along(up)
	var hips := old * _dst.get_bone_global_pose(_to[0]).origin
	_ragdoll.queue_free()
	_ragdoll = null
	transform = Transform3D.IDENTITY
	if between.is_valid():
		between.call(hips, along)
	_dst.transform.basis = Basis.IDENTITY
	# Whoever only shows it finds the body a little off, and lets it drift back as it gets up.
	var root: Node3D = get_parent_node_3d()
	var spot := hips - up * (hips - root.global_position).dot(up)
	_astray = root.global_transform.affine_inverse() * Transform3D(Basis.looking_at(along, up), spot)
	_astray.origin = _astray.origin.limit_length(2.5)
	transform = _astray
	var turn := _dst.global_transform.orthonormalized().affine_inverse() * old
	_was[0] = (turn.basis.get_rotation_quaternion() * _was[0]).normalized()
	_was_hips = turn * _was_hips
	_since = 0.0
	for i in _to.size():
		_dst.set_bone_pose_rotation(_to[i], _was[i])
	_dst.set_bone_pose_position(_to[0], _was_hips)
	_rolls = ROLL_TIME
	_crawl = 1.0 if crawling else 0.0
	_down = 0.0 if crawling else UP_FROM
	_jolt = Vector2.ZERO
	_jolt_speed = Vector2.ZERO
	_snap = Vector2.ZERO
	_snap_speed = Vector2.ZERO
	_stumble = 0.0
	_buckle = 0.0
	if _feet:
		_feet.reset()
	set_process(true)


# From how it lay to how it means to be.
func _come_back(delta: float) -> void:
	if _since >= 1.0:
		return
	_since = minf(_since + delta / (ROLL_TIME * 1.15), 1.0)
	var on := smoothstep(0.0, 1.0, _since)
	for i in _to.size():
		# The hips turn over first and the limbs come after.
		var mine := on if i > 0 else smoothstep(0.0, 0.85, _since)
		_dst.set_bone_pose_rotation(_to[i], _was[i].slerp(_dst.get_bone_pose_rotation(_to[i]), mine))
	# Over its own side, which is thicker than it is flat.
	var lift := 0.13 * sin(on * PI)
	_dst.set_bone_pose_position(_to[0], _was_hips.lerp(_dst.get_bone_pose_position(_to[0]), on) + Vector3.UP * lift)


# The body goes back to where the zombie is, once it can take a step.
func _drift_home() -> void:
	if _astray == Transform3D.IDENTITY:
		return
	var left := clampf(_down / UP_FROM if not crawling else 1.0 - _since, 0.0, 1.0)
	left = smoothstep(0.0, 1.0, left)
	if left <= 0.0:
		_astray = Transform3D.IDENTITY
	transform = Transform3D.IDENTITY.interpolate_with(_astray, left)


## A blast on a body that is already down. One that has come to rest gets up its physics again,
## from the way it lies.
func shock_ragdoll(at: Vector3, radius: float, power: float) -> void:
	if not has_ragdoll():
		return
	if not _ragdoll.is_simulating():
		_ragdoll.clear_lump()
		var again: Node = Ragdoll.activate(_dst, {
			"head_gone": _head_gone, "lost": lost(), "heavy": gait >= Gait.BRUTE, "owner_root": get_parent(), "resting": true,
		})
		if again == null:
			return
		_ragdoll.queue_free()
		_ragdoll = again
	_ragdoll.shock(at, radius, power)


## It stops being something that others lie on.
func leave_pile() -> bool:
	return has_ragdoll() and _ragdoll.clear_lump()


func has_ragdoll() -> bool:
	return _ragdoll != null and is_instance_valid(_ragdoll)


func is_ragdoll_settled() -> bool:
	return not has_ragdoll() or _ragdoll.is_settled()


func freeze_ragdoll() -> void:
	if has_ragdoll():
		_ragdoll.freeze()


func ragdoll_ground_spot() -> Vector3:
	if has_ragdoll():
		var spot: Vector3 = _ragdoll.pelvis_world_position()
		if spot != Vector3.ZERO:
			return spot
	return global_position


func head_position() -> Vector3:
	if _dst == null:
		return global_position + global_basis.y * 1.6
	var idx := _dst.find_bone("Head")
	var pose := _dst.get_bone_global_pose(idx)
	return _dst.global_transform * (pose.origin + pose.basis.y.normalized() * 0.09)


func hips_position() -> Vector3:
	if is_falling():
		# Where physics has them. What is drawn of a fall is drawn between two steps.
		return _ragdoll.pelvis_world_position()
	return _dst.global_transform * _dst.get_bone_global_pose(_to[0]).origin


func chest_position() -> Vector3:
	var idx := _dst.find_bone("spine_03")
	var pose := _dst.get_bone_global_pose(idx)
	return _dst.global_transform * pose.origin


## Far away, a new pose every few frames looks the same and costs much less.
var pose_every := 1:
	set(value):
		pose_every = value
		_drive_clips()
## The most poses a second, or 0 for one in every frame. A game that runs slower than this skips none.
var pose_rate := 0.0:
	set(value):
		pose_rate = value
		_drive_clips()
var _unposed := 0.0
var _frame := randi() % 12
var _pose_wait := randf() * 0.03  # Not all of a crowd in the same frame.


## Whoever skips frames moves the clips on by itself.
func _drive_clips() -> void:
	var mode := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE if pose_every == 1 and pose_rate <= 0.0 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if _anim.callback_mode_process != mode:
		_anim.callback_mode_process = mode


## Only the turns of the bones in BONE_MAP and the way of the hips are ever read. The library also
## moves every finger, which cost more than all the rest.
func _trim_clips() -> void:
	var turns := {}
	for source: String in BONE_MAP:
		var bone := _src.find_bone(source)
		while bone >= 0:
			turns[_src.get_bone_name(bone)] = true
			bone = _src.get_bone_parent(bone)
	var ways := {}
	var hip := _src.find_bone("DEF-hips")
	while hip >= 0:
		ways[_src.get_bone_name(hip)] = true
		hip = _src.get_bone_parent(hip)
	for title in _anim.get_animation_library_list():
		var whole := _anim.get_animation_library(title)
		if not _clips.has(whole):
			var trimmed := AnimationLibrary.new()
			for clip in whole.get_animation_list():
				var copy: Animation = whole.get_animation(clip).duplicate()
				for track in range(copy.get_track_count() - 1, -1, -1):
					var bone := String(copy.track_get_path(track).get_concatenated_subnames())
					if not (ways if copy.track_get_type(track) == Animation.TYPE_POSITION_3D else turns).has(bone):
						copy.remove_track(track)
				trimmed.add_animation(clip, copy)
			_clips[whole] = trimmed
		_anim.remove_animation_library(title)
		_anim.add_animation_library(title, _clips[whole])


func _process(delta: float) -> void:
	var bleeds := limbs != null and limbs.bleeding(dead)
	if bleeds:
		limbs.tick(delta)
	if _ragdoll != null:
		if not bleeds:
			set_process(false)
		return
	if pose_every > 1 or pose_rate > 0.0:
		_unposed += delta
		_frame += 1
		_pose_wait -= delta
		if pose_every > 1 and _frame % pose_every != 0:
			return
		if pose_rate > 0.0 and not dead:
			if _pose_wait > 0.0:
				return
			_pose_wait = maxf(_pose_wait + 1.0 / pose_rate, 0.0)
		delta = _unposed
		_anim.advance(delta)
	_unposed = 0.0
	_drift_home()
	_step_over(delta)
	# One that plays dead does not stir at all, so it is posed until it lies as it will and then left alone.
	var stiff := lying and not dead and _down >= 1.0 and _posture >= 1.0 and _crawl <= 0.0 and _attack_left <= 0.0 and _howl < 0.0 and _buckle <= 0.0 and _stumble <= 0.0 and _at_rest()
	_stiff_for = _stiff_for + 1 if stiff and _stiff == slope else 0
	if _stiff_for > STIFF_AFTER:
		return
	if not lying:
		_clock += delta
	# A stiff, damped sway back to balance, in small steps so a slow frame cannot blow it up.
	# One that nothing has hit is at rest already.
	var left := minf(delta, 0.1) if dead or not _at_rest() else 0.0
	while left > 0.0:
		var step := minf(left, 0.02)
		_jolt_speed += (-_jolt * 150.0 - _jolt_speed * 15.0) * step
		_jolt += _jolt_speed * step
		_snap_speed += (-_snap * 330.0 - _snap_speed * 23.0) * step
		_snap += _snap_speed * step
		_twist_speed += (-_twist * 170.0 - _twist_speed * 17.0) * step
		_twist += _twist_speed * step
		if dead:
			_tick_fall(step)
		left -= step
	if crawling or lying:
		wounds.forget()
	elif not dead:
		wounds.tick(delta, _attack_left > 0.0 or _howl >= 0.0)
	_buckle = maxf(_buckle - delta / 0.40, 0.0)
	_stumble = maxf(_stumble - delta / 0.40, 0.0)
	if dead and crawling:
		_crawl = move_toward(_crawl, 1.0, delta / CRAWL_TIME)
	if _fall >= 0.0:
		var step := delta * _fall_rate
		rotation.y += _fall_turn * minf(step, maxf(0.35 - _fall, 0.0)) / 0.35
		_fall += step
	if not dead:
		_look_round(delta)
		_off = _off.lerp(off_feet, 1.0 - exp(-delta / 0.035))
		if pose_every == 1:
			_dangle(delta)
	_apply_pose(delta)
	_stiff = slope
	if dead:
		_dead_for += delta
		if _dead_for > STILL_AFTER and not bleeds:
			# Nothing about it moves now, so it costs nothing more than drawing it.
			_anim.active = false
			set_process(false)


## Whether the sway of the last hit has died away, to less than anyone could see.
func _at_rest() -> bool:
	return absf(_twist) + absf(_twist_speed) < 0.0001 and _jolt.length_squared() + _jolt_speed.length_squared() \
			+ _snap.length_squared() + _snap_speed.length_squared() < 0.00000001


# A body on its feet is a pole on its end: it goes over slowly, then ever faster, and the
# blow that killed it gives it a start.
func _tick_fall(step: float) -> void:
	_thud_speed += (-_thud * 300.0 - _thud_speed * 15.0) * step
	_thud += _thud_speed * step
	if _toppling:
		_tip_speed += TIP_PULL * sin(_tip + 0.12) * step
		_tip += _tip_speed * step
		if _tip >= TIP_DONE:
			_tip = TIP_DONE
			if not _landed:
				_landed = true
				_thud_speed = minf(_tip_speed, 7.0) * 0.75
			_tip_speed = -_tip_speed * 0.12 if _tip_speed > 1.5 else 0.0
	elif _fall_forward and not _landed and _fall > (0.80 * 1.35 if gait >= Gait.BRUTE else 0.80):
		_landed = true
		_thud_speed = 3.4 * _fall_rate


func _link_bones() -> void:
	for source: String in BONE_MAP:
		var bone: String = BONE_MAP[source]
		var s := _src.find_bone(source)
		var d := _dst.find_bone(bone)
		var place := _order.size()
		_slot[bone] = place
		_order.append(bone)
		_from.append(s)
		_to.append(d)
		var parent := _dst.get_bone_parent(d)
		_above.append(_slot[_dst.get_bone_name(parent)] if parent >= 0 else -1)
		var source_rest := _src.get_bone_global_rest(s).basis.get_rotation_quaternion()
		_fit.append(source_rest.inverse() * _dst.get_bone_global_rest(d).basis.get_rotation_quaternion())
		_carry.append(Quaternion.IDENTITY)
		_final.append(Quaternion.IDENTITY)
		_turn.append(Quaternion.IDENTITY)
		_aim.append(Vector3.ZERO)
	_aim_weight.resize(_order.size())
	_hip_source = _src.get_bone_global_rest(_from[0]).origin
	_hip_rest = _dst.get_bone_global_rest(_to[0])
	_hip_scale = _hip_rest.origin.y / maxf(_hip_source.y, 0.001)
	_calf_l = _slot["calf_l"]
	_calf_r = _slot["calf_r"]
	_shin_rest = _dst.get_bone_rest(_to[_calf_l]).basis.get_rotation_quaternion()
	_hair = _dst.find_bone("hair")
	_jaw = _dst.find_bone("jaw")
	_head_rest = _dst.get_bone_global_rest(_dst.find_bone("Head")).basis.get_rotation_quaternion()
	_back_rest = _dst.get_bone_global_rest(_dst.find_bone("spine_03")).basis.get_rotation_quaternion()
	_jaw_rest = _dst.get_bone_rest(_jaw).basis.get_rotation_quaternion()
	# Points that may not sink into the ground, and how far each stays above it.
	var wide := 1.12 if gait >= Gait.BRUTE else 1.0
	for row: Array in [["foot_l", 0.0], ["ball_l", 0.0], ["foot_r", 0.0], ["ball_r", 0.0], ["calf_l", 0.07], ["calf_r", 0.07],
			["pelvis", 0.13], ["spine_03", 0.15], ["Head", 0.10], ["hand_l", 0.035], ["hand_r", 0.035], ["lowerarm_l", 0.05], ["lowerarm_r", 0.05]]:
		var chain := PackedInt32Array()
		var offsets := PackedVector3Array()
		var bone: int = _slot[row[0]]
		while _above[bone] >= 0:
			chain.append(_above[bone])
			offsets.append(_dst.get_bone_rest(_to[bone]).origin)
			bone = _above[bone]
		var clear: float = row[1] * wide
		if row[1] == 0.0:
			clear = _dst.get_bone_global_rest(_dst.find_bone(row[0])).origin.y
		_legs.append([chain, offsets, clear])


# Stiff, half closed hands.
func _pose_fingers() -> void:
	for tag: String in ["_l", "_r"]:
		var hand := _dst.get_bone_global_rest(_dst.find_bone("hand" + tag))
		# Palms face down in the rest pose, so fingers close towards the floor.
		var axis := hand.basis.y.cross(Vector3.DOWN).normalized()
		for f in FINGERS.size():
			for joint in 3:
				var bone := _dst.find_bone("%s_0%d%s" % [FINGERS[f], joint + 1, tag])
				var rest := _dst.get_bone_global_rest(bone).basis.orthonormalized()
				var curl: float = [0.22, 0.52, 0.42][joint] * (0.8 + 0.18 * f + 0.25 * sin(_clock * 3.0 + f * 2.0))
				_dst.set_bone_pose_rotation(bone, _dst.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion((rest.inverse() * axis).normalized(), curl))


func _apply_pose(delta: float) -> void:
	if _src == null or _dst == null:
		return
	_posture = move_toward(_posture, 0.0 if dead else 1.0, delta / 0.25)
	_turn.fill(Quaternion.IDENTITY)
	_aim_weight.fill(0.0)
	if _crawl < 1.0:
		var w := _posture * (1.0 - _crawl)
		if w > 0.0:
			match gait:
				Gait.SHAMBLER:
					_shamble(w)
				Gait.RUNNER:
					_hunt(w)
				_:
					_lumber(w)
			_act_out(w)
			if _hold > 0.0 and not dead:
				_lean_in(w * _hold)
			if wounds.hurt > 0.0 and not dead:
				_suffer(w)
			if limbs:
				_do_without(w)
			_regard(w)
			_sway(w)
		if _fall_forward:
			_pitch_over(_fall)
			_flop()
		elif _toppling:
			_topple()
			_flop()
		elif _down > 0.0:
			_lie_down(smoothstep(0.0, 1.0 if huddled else 0.35, _down))
		elif _haul > 0.0 and not dead:
			_turn_into(_scale_wall, smoothstep(0.0, 1.0, _haul))
		elif _fed > 0.0 and not dead:
			_turn_into(_gorge, smoothstep(0.0, 1.0, _fed))
		elif _crawl > 0.0 and not dead:
			# The knees go first.
			_crouch(1.15 * sin(_crawl * PI), 0.0)
	if _crawl > 0.0:
		_drag(smoothstep(0.0, 1.0, _crawl))
	# A knee that has set gives way too when it is shot, but not all at once.
	var hold := 0.0 if _haul > 0.0 or _down > 0.0 or _fed > 0.0 or crawling else (1.0 - 0.75 * _haste) * (1.0 - 0.7 * clampf(_buckle + _stumble, 0.0, 1.0))
	_knees = move_toward(_knees, hold, delta / 0.3) if not dead else 0.0
	var falling := 1.0 - pow(_crawl, 4.0) if _crawl > 0.0 and delta > 0.0 and not dead else 0.0
	for i in _order.size():
		var base := _src.get_bone_global_pose(_from[i]).basis.get_rotation_quaternion() * _fit[i]
		var up := _above[i]
		var carried := _turn[i] if up < 0 else _turn[i] * _carry[up]
		var now := carried * base
		var set_in := (_set.x if i == _calf_l else _set.y) * _knees if i == _calf_l or i == _calf_r else 0.0
		if set_in > 0.0:
			# The joint has set, so the shin goes where the thigh does.
			var straight := _final[up] * _shin_rest
			now = now.slerp(straight, set_in).normalized()
			carried = now * base.inverse()
		if _aim_weight[i] > 0.0:
			var swing := Quaternion((now * Vector3.UP).normalized(), _aim[i].normalized())
			swing = Quaternion.IDENTITY.slerp(swing, _aim_weight[i])
			now = swing * now
			carried = swing * carried
		_final[i] = now
		_carry[i] = carried
		var local := (now if up < 0 else _final[up].inverse() * now).normalized()
		if falling > 0.0:
			# Every joint lags a little on the way down, so none of them flicks round.
			local = _dst.get_bone_pose_rotation(_to[i]).slerp(local, lerpf(1.0, 1.0 - exp(-delta / 0.05), falling))
		_dst.set_bone_pose_rotation(_to[i], local)
	var hips := _hip_rest.origin + (_src.get_bone_global_pose(_from[0]).origin - _hip_source) * _hip_scale
	if _crawl > 0.0:
		hips = _keep_grounded(hips).lerp(Vector3(0.0, 0.15, -0.55), smoothstep(0.0, 1.0, _crawl))
		if falling > 0.0:
			hips = _dst.get_bone_pose_position(_to[0]).lerp(hips, lerpf(1.0, 1.0 - exp(-delta / 0.14), falling))
	else:
		hips = _keep_grounded(hips)
	var lies := maxf(_down, smoothstep(0.25, 0.8, _dead_for))
	_dst.transform.basis = Basis.IDENTITY.slerp(slope, lies) if lies > 0.0 else Basis.IDENTITY
	# In the air the hips sail on at their own height, whatever the legs do under them.
	var leap := _leap()
	if leap <= 0.0:
		_leap_from = lerpf(_leap_from, hips.y, 1.0 - exp(-delta / 0.15)) if _leap_from > 0.0 else hips.y
	if not dead and _crawl <= 0.0 and _down <= 0.0 and _off != Vector2.ZERO:
		hips += Vector3(_off.x, 0.0, _off.y) * TIP_HIPS
	if not dead and _crawl <= 0.0 and _down <= 0.0:
		# The hips go with the blow while the feet still stand where they stood.
		var shove := (_jolt * HIP_SHOVE + _stumble_way * (sin(_stumble * PI) * STEP_SHOVE)).limit_length(MOST_SHOVE)
		hips += Vector3(shove.x + _reels * STAGGER, 0.0, shove.y)
	hips.y = lerpf(hips.y, _leap_from, smoothstep(0.0, 1.0, leap)) + leap * LEAP_HEIGHT
	_dst.set_bone_pose_position(_to[0], hips)
	_plant(delta)
	_come_back(delta)
	_clutch()
	if not dead and _crawl <= 0.0 and _fed <= 0.0 and pose_every == 1:
		wounds.hold(_dst, delta)
	if _hair >= 0:
		# Long hair falls half way between the head and the back it rests on.
		var head_turn: Quaternion = _final[_slot["Head"]] * _head_rest.inverse()
		var back_turn: Quaternion = _final[_slot["spine_03"]] * _back_rest.inverse()
		var hang := _head_rest.inverse() * head_turn.inverse() * head_turn.slerp(back_turn, 0.5) * _head_rest
		_dst.set_bone_pose_rotation(_hair, hang.normalized())
	# A slack jaw that works slowly, and gapes during a swing.
	var gape := -0.02 + 0.06 * sin(_clock * 1.7) + 0.03 * sin(_clock * 4.3)
	if dead:
		gape = 0.10
	elif _attack_left > 0.0:
		gape = 0.24 if arm_gone(1.0) == 0 or arm_gone(-1.0) == 0 else 0.50 - 0.30 * _blow(0.2, ATTACK_LANDS[gait], 0.9).y
	else:
		gape += gaping + 0.10 * _gasp * (1.0 + sin(_clock * 9.0))
	gape = lerpf(gape, 0.46, _shriek())
	gape = lerpf(gape, 0.10 + 0.22 * absf(sin(_clock * 4.6)), _fed * (1.0 - _keen))
	_dst.set_bone_pose_rotation(_jaw, _jaw_rest * Quaternion(Vector3.RIGHT, gape))


# How high a runner is in the dive of its attack, from 0 to 1.
func _leap() -> float:
	if gait != Gait.RUNNER or crawling or dead or _attack_left <= 0.0:
		return 0.0
	var through: float = (ATTACK_TIME[gait] - _attack_left - LEAP_AT) / LEAP_TIME
	return sin(through * PI) if through > 0.0 and through < 1.0 else 0.0


# Hold the feet, or the hands of one that crawls, where they came down.
func _plant(delta: float) -> void:
	# Far off nobody sees it, and those on the ground or thrown about have no footing.
	var walks := not dead and _crawl <= 0.0 and _down <= 0.25 and _fed <= 0.25 and _haul <= 0.0 and pose_every == 1 and delta > 0.0
	if walks:
		if _feet == null:
			_feet = FootPlant.new(_dst, self)
		_feet.grip = 1.0 - minf(_leap() * 2.5, 1.0)
		_feet.solve(delta, _speed, _on_ground and _leap() <= 0.0, _clip != "Idle_Loop", 0.0, lerpf(1.0, _stride, _moving), 0.6, _clip == "Sprint_Loop")
	elif _feet:
		_feet.reset()
	if _crawl > 0.0 and not dead and pose_every == 1:
		_pull_along(smoothstep(0.6, 1.0, _crawl), delta)
	else:
		_hands_down = [false, false]


# Hand over hand: each palm stays put while the body is hauled past it.
func _pull_along(weight: float, delta: float) -> void:
	var rig := _dst.global_transform
	var inverse := rig.affine_inverse()
	var up := global_basis.y.normalized()
	var ahead := -global_basis.z.normalized()
	var aside := global_basis.x.normalized()
	var carried := FootPlant.jump(global_position - _pulled_from, ahead, _speed, delta)
	_pulled_from = global_position
	for i in 2:
		var tag := "_r" if i == 0 else "_l"
		var side := 1.0 if i == 0 else -1.0
		if arm_gone(-side) >= 2:
			_hands_down[i] = false
			continue  # Nothing there to pull with.
		var shoulder := _dst.get_bone_global_pose(_to[_slot["upperarm" + tag]]).origin
		var over := rig * shoulder
		var front := over - up * ((over - global_position).dot(up) - WRIST_HEIGHT) + aside * side * 0.07 + ahead * PULL_AHEAD
		_hands_at[i] += carried
		var at := fposmod(_crawl_phase / TAU + 0.5 * i, 1.0)
		var goal := front
		if at < PULL_HOLDS:
			if not _hands_down[i] or _hands_at[i].distance_to(over) > 1.0:
				_hands_at[i] = front
			_hands_down[i] = true
			goal = _hands_at[i]
		else:
			_hands_down[i] = false
			var through := (at - PULL_HOLDS) / (1.0 - PULL_HOLDS)
			goal = _hands_at[i].lerp(front, smoothstep(0.0, 1.0, through)) + up * sin(through * PI) * PULL_LIFT
		# A hand that strikes lets go of the ground.
		var blow := _blow(0.16, ATTACK_LANDS[gait], 0.50)
		var hold := weight * (1.0 - clampf(blow.x + blow.y, 0.0, 1.0))
		var wrist := _dst.get_bone_global_pose(_to[_slot["hand" + tag]]).origin
		var above := _dst.get_bone_global_pose(_dst.get_bone_parent(_to[_slot["upperarm" + tag]])).basis.get_rotation_quaternion()
		FootPlant.bend(_dst, _to[_slot["upperarm" + tag]], _to[_slot["lowerarm" + tag]], _to[_slot["hand" + tag]], wrist.lerp(inverse * goal, hold), above,
				inverse.basis * (aside * side + up * 0.7 - ahead * 0.4), hold)


## Its teeth go in.
func bite() -> void:
	_bite = 1.0


# It hangs on somebody with its weight, and its mouth goes for the neck.
func _lean_in(w: float) -> void:
	var snap := sin(_bite * PI)
	var tug := 0.05 * sin(_clock * 7.0) + 0.03 * sin(_clock * 11.3)
	_bend("spine_02", Vector3(0.10 + 0.16 * snap, tug, 0.0), w)
	_bend("spine_03", Vector3(0.12 + 0.20 * snap, tug * 1.5, -_tilt * 0.1), w)
	_bend("neck_01", Vector3(0.10 + 0.30 * snap, 0.0, _tilt * 0.3), w)
	_bend("Head", Vector3(-0.50 - 0.25 * snap, tug, _tilt * 0.5 + 0.22 * snap), w)


# Both hands on whoever it has: on the shoulders, or round an ankle for one on the ground.
func _clutch() -> void:
	if _hold <= 0.0 or dead:
		return
	if hold_at.is_finite():
		_hold_last = hold_at
	var inverse := _dst.global_transform.affine_inverse()
	var up := global_basis.y.normalized()
	var gap := _hold_last - global_position
	var to := gap.slide(up).normalized()
	var aside := to.cross(up)
	var high := 0.16 if crawling else 0.92 if hold_low else 1.36
	for i in 2:
		var tag := "_r" if i == 0 else "_l"
		var side := 1.0 if i == 0 else -1.0
		if arm_gone(-side) > 0:
			continue
		var goal := _hold_last - to * 0.10 + up * (high + side * 0.03) + aside * side * (0.06 if crawling else 0.19)
		var above := _dst.get_bone_global_pose(_dst.get_bone_parent(_to[_slot["upperarm" + tag]])).basis.get_rotation_quaternion()
		FootPlant.bend(_dst, _to[_slot["upperarm" + tag]], _to[_slot["lowerarm" + tag]], _to[_slot["hand" + tag]], inverse * goal, above,
				inverse.basis * (aside * side * 0.8 - up * 0.6), smoothstep(0.0, 1.0, _hold))


# Raise or lower the hips so the lowest part of the body rests on the ground. Bent
# knees then sink the body instead of lifting the feet, and the dead lie on the floor.
func _keep_grounded(hips: Vector3) -> Vector3:
	var lowest := INF
	for i in (_legs.size() if _fall >= 0.0 or _down > 0.0 or _fed > 0.0 else 4):
		var row: Array = _legs[i]
		var chain: PackedInt32Array = row[0]
		var height := 0.0
		for n in chain.size():
			height += (_final[chain[n]] * (row[1] as PackedVector3Array)[n]).y
		lowest = minf(lowest, height - float(row[2]))
	var rest := -lowest
	# A sprint leaves the ground between strides.
	hips.y = rest + clampf(hips.y - rest, 0.0, 0.07) * _haste * (0.0 if dead else 1.0)
	return hips


# Skeleton space: +X is the zombie's left, +Y is up and +Z is where it faces.

# 0 to 1 while a blow is drawn back, then while it goes through, for a point in time.
func _blow(ready_at: float, lands_at: float, recovers_at: float) -> Vector2:
	if _attack_left <= 0.0:
		return Vector2.ZERO
	var t: float = ATTACK_TIME[gait] - _attack_left
	var through := smoothstep(lands_at - 0.11, lands_at, t)
	return Vector2(smoothstep(0.0, ready_at, t) * (1.0 - through), through * (1.0 - smoothstep(recovers_at, ATTACK_TIME[gait], t)))


# Hunched, lopsided and never in a hurry: one arm gropes ahead and one foot trails.
func _shamble(w: float) -> void:
	var blow := _blow(0.20, ATTACK_LANDS[gait], 0.46)
	var roll := sin(_gait * TAU) * 0.10 * _rocks * _moving * (1.0 - _haste)
	var lurch := sin(_clock * 1.3) * 0.05
	if _nature == Nature.Sort.SLACK:
		# Hardly upright: the weight goes round, and the rest is always late.
		lurch = sin(_clock * 0.9) * 0.13
		roll += sin(_clock * 0.7 + 1.0) * 0.07
	_bend("pelvis", Vector3(0.05 + _leans, _twist_of_step(), roll * 0.5), w)
	_bend("spine_01", Vector3(0.15 * _stoop + 0.06 * _haste, lurch, _tilt * 0.16 - roll), w)
	_bend("spine_02", Vector3(0.19 * _stoop + 0.04 * _haste, 0.0, -_tilt * 0.12 - roll * 0.6), w)
	_bend("spine_03", Vector3(0.21 * _stoop - 0.18 * blow.x + 0.26 * blow.y, -lurch + _attack_side * (0.30 * blow.x - 0.42 * blow.y), _tilt * 0.14), w)
	_bend("neck_01", Vector3(0.10, lurch, _tilt * 0.5), w)
	_bend("Head", Vector3(-0.52 * _stoop - 0.6 * _leans + _loll * (1.0 - 0.7 * _keen) - 0.10 * _haste + 0.04 * sin(_clock * 2.1), 0.0, _tilt * 0.7 + roll), w)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var reach := lerpf(_reach.x if side < 0.0 else _reach.y, 0.9, _haste)
		var wave := 0.07 * sin(_clock * 2.3 + side * 1.4)
		var swing := _hangs * sin(_gait * TAU + side * PI * 0.5) * _moving
		var upper := Vector3(side * 0.24, -1.0, 0.16 + swing).lerp(Vector3(side * 0.26, -0.42, 0.95), reach) + Vector3(0.0, wave, 0.0)
		var lower := Vector3(side * 0.04, -1.0, 0.46 + swing).lerp(Vector3(-side * 0.10, -0.06 + wave, 1.0), reach)
		var power := 1.0 if side == _attack_side else 0.45 * _arm_power(side)
		if _nature == Nature.Sort.CLOUDED:
			# It feels its way, one hand after the other.
			var sweep := sin(_clock * 1.15 + side * 1.3)
			upper += Vector3(0.16 * sweep, 0.12 * sin(_clock * 0.8 + side), 0.0)
			lower += Vector3(0.22 * sweep, 0.0, 0.0)
		elif _nature == Nature.Sort.GUTTED and side == _hurt_arm():
			var beat := 0.05 * sin(_gait * TAU) * _moving
			upper = Vector3(side * 0.34, -0.94, 0.12 + beat)
			lower = Vector3(-side * 0.74, 0.02 + beat, 0.62)
		if blow != Vector2.ZERO:
			var arc := _strikes(side)
			upper = upper.lerp(arc[0], blow.x * power).lerp(arc[2], blow.y * power)
			lower = lower.lerp(arc[1], blow.x * power).lerp(arc[3], blow.y * power)
		_arm(tag, upper, lower, lower + Vector3(0.0, -0.75 + 0.5 * reach, 0.0), lerpf(0.84, 0.95, blow.x + blow.y) * w)
	# The lame foot turns out and trails.
	var lame := "_l" if _tilt > 0.0 else "_r"
	var out := _drags if _tilt > 0.0 else -_drags
	_bend("thigh" + lame, Vector3(0.06, out * (1.0 - _haste), 0.0), w)
	_bend("foot" + lame, Vector3(0.0, out * 0.5 * (1.0 - _haste), 0.0), w)
	if _nature == Nature.Sort.LAME and _moving > 0.0:
		# It never swings through. The good leg steps, and this one is pulled up after it.
		_pull("thigh" + lame, Vector3(signf(out) * 0.24, -1.0, -0.16 + 0.16 * sin(_gait * TAU + (PI if out < 0.0 else 0.0))), 0.72 * _moving * (1.0 - _haste) * w)
	_crouch((0.10 * _stoop + 0.16 * blow.y) * w, 0.0)


# On stiff legs the hips swing round with every step.
func _twist_of_step() -> float:
	return -cos(_gait * TAU) * 0.13 * _moving * maxf(_set.x, _set.y)


# The arm that holds the belly shut: the one that does not reach.
func _hurt_arm() -> float:
	return -1.0 if _reach.x < _reach.y else 1.0


# How an arm goes back and then through: the upper and the lower part, twice.
func _strikes(side: float) -> Array[Vector3]:
	match _nature:
		Nature.Sort.SLACK, Nature.Sort.RIGID:
			# The whole arm comes round with the shoulders behind it.
			return [Vector3(side * 0.92, 0.10, -0.40), Vector3(side * 0.80, 0.20, 0.10), Vector3(-side * 0.42, -0.12, 0.95), Vector3(-side * 0.55, -0.20, 0.85)]
		Nature.Sort.STARVED, Nature.Sort.CLOUDED:
			# Both hands close on whoever is there and pull them in.
			return [Vector3(side * 0.62, -0.15, 0.55), Vector3(side * 0.25, 0.25, 0.95), Vector3(side * 0.12, -0.02, 1.0), Vector3(-side * 0.42, 0.05, 0.75)]
	# Rake down from above the shoulder.
	return [Vector3(side * 0.40, 0.62, 0.75), Vector3(side * 0.05, 0.95, 0.35), Vector3(-side * 0.25, -0.30, 1.0), Vector3(-side * 0.35, -0.55, 0.9)]


# The eyes are quicker than the feet: the head comes round to what it has noticed, and to
# nothing in particular while nothing is there.
func _look_round(delta: float) -> void:
	_perk = maxf(_perk - delta / 0.9, 0.0)
	var want := Vector2.ZERO
	var minds := watch.is_finite() and not lying
	if minds:
		var to := global_basis.inverse() * (watch - head_position())
		# The skeleton is turned half way round from the body.
		want = Vector2(atan2(-to.x, -to.z), -atan2(to.y, Vector2(to.x, to.z).length()))
		if absf(want.x) > LOOKS_BACK:
			want.x = signf(_look.x) * LOOK_MOST.x if absf(_look.x) > 0.1 else want.x  # Not over the other shoulder.
		if _nature == Nature.Sort.CLOUDED:
			want.x += signf(_tilt) * 0.42  # It turns an ear that way instead.
	elif not lying:
		var slow := _clock * (0.10 + 0.05 * _glance)
		want = Vector2(sin(slow) * smoothstep(0.25, 0.9, absf(sin(slow * 0.43 + 1.7))) * 0.8, 0.06 * sin(slow * 1.7)) * (0.35 + 0.65 * minf(_glance / 5.0, 1.0))
	want = want.clamp(-LOOK_MOST, LOOK_MOST)
	_keen = move_toward(_keen, 1.0 if minds else 0.0, delta / 0.5)
	_look = _look.lerp(want, 1.0 - exp(-delta * _glance * (1.0 if minds else 0.35)))


# Neck and shoulders share the turn. One that has set turns from the chest up.
func _regard(w: float) -> void:
	var up := _perk * (1.0 - _perk) * 4.0 * w
	if up > 0.0:
		_lean("spine_02", Vector3(-0.10, 0.0, 0.0), up)
		_lean("neck_01", Vector3(-0.08, 0.0, 0.0), up)
	var firm := 0.45 if _nature == Nature.Sort.RIGID else 0.22
	var on := w * (1.0 - _shriek())
	_lean("spine_03", Vector3(0.0, _look.x * firm, 0.0), on)
	_lean("neck_01", Vector3(_look.y * 0.35, _look.x * (0.9 - firm) * 0.45, 0.0), on)
	_lean("Head", Vector3(_look.y * 0.50, _look.x * (0.9 - firm) * 0.55, -_tilt * 0.45 * _keen), on)


# Low, lean and pitched far forward. The attack is a dive with both claws.
func _hunt(w: float) -> void:
	var blow := _blow(0.18, ATTACK_LANDS[gait], 0.48)
	var run := _haste * (1.0 - blow.x)
	# Not long ago it ran like anybody. The rest are doubled over.
	var tall := (1.5 if _nature == Nature.Sort.RECENT else 0.3) * run
	var twitch := sin(_clock * 11.0) * maxf(sin(_clock * 1.9), 0.0) * 0.10 * (1.0 - run)
	var beat := sin(_gait * TAU)
	_bend("pelvis", Vector3((0.10 + 0.14 * run) * (1.0 - tall) + 0.10 * blow.x + 0.34 * blow.y, 0.0, 0.0), w)
	_bend("spine_01", Vector3((0.14 + 0.07 * run) * (1.0 - tall) + 0.10 * blow.y, 0.0, 0.0), w)
	_bend("spine_02", Vector3(0.16 + 0.05 * run + 0.12 * blow.x, beat * 0.08 * run, 0.0), w)
	_bend("spine_03", Vector3(0.14 + 0.04 * run - 0.10 * blow.x, beat * 0.14 * run + twitch, 0.0), w)
	_bend("neck_01", Vector3(-0.12 - 0.12 * run - 0.12 * blow.y, twitch, 0.0), w)
	_bend("Head", Vector3((-0.32 - 0.22 * run) * (1.0 - tall * 0.5) - 0.26 * blow.y, twitch * 1.5, _tilt * 0.35 + twitch), w)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		# Claws carried low and wide at rest, and pumping ahead of the chest in a run.
		var pump := sin(_gait * TAU + (PI if side < 0.0 else 0.0))
		var upper := Vector3(side * 0.48, -0.86, 0.10 + 0.05 * sin(_clock * 3.1 + side)).lerp(Vector3(side * 0.40, -0.62 + 0.16 * pump, 0.34 + 0.62 * pump), run)
		var lower := Vector3(side * 0.10, -0.50, 0.90).lerp(Vector3(-side * 0.10, 0.20 + 0.30 * pump, 1.0), run)
		match _nature:
			Nature.Sort.RECENT:
				upper = upper.lerp(Vector3(side * 0.20, -0.86, 0.10 + 0.62 * pump), run * 0.8)
				lower = lower.lerp(Vector3(-side * 0.16, -0.05 + 0.30 * pump, 1.0), run * 0.8)
			Nature.Sort.STARVED:
				# One arm is always out for whoever is ahead.
				if side == _attack_side:
					upper = upper.lerp(Vector3(side * 0.24, -0.22 + 0.12 * pump, 1.0), run * 0.85)
					lower = lower.lerp(Vector3(-side * 0.06, 0.10 + 0.16 * pump, 1.0), run * 0.85)
			Nature.Sort.SLACK:
				# They trail behind it like a coat.
				upper = upper.lerp(Vector3(side * (0.38 + 0.12 * pump), -0.80, -0.42 + 0.22 * pump), run * 0.9)
				lower = lower.lerp(Vector3(side * 0.24, -0.80 + 0.14 * pump, -0.34 + 0.30 * pump), run * 0.9)
		var power := _arm_power(side)
		upper = upper.lerp(Vector3(side * 0.66, -0.25, -0.72), blow.x * power).lerp(Vector3(side * 0.20, 0.16, 1.0), blow.y * power)
		lower = lower.lerp(Vector3(side * 0.38, 0.30, 0.85), blow.x * power).lerp(Vector3(-side * 0.12, -0.10, 1.0), blow.y * power)
		_arm(tag, upper, lower, lower + Vector3(0.0, -0.45, 0.0), 0.92 * w)
	# At a run it only dips before the dive. Squatting right down would stop it dead.
	_crouch((0.34 * (1.0 - _haste) * (1.0 - blow.y) + lerpf(0.30, 0.18, _haste) * blow.x) * w, lerpf(0.55, 0.42, _haste) * blow.y * w)


# A slow, wide roll from foot to foot. The attack heaves both fists overhead, holds
# them there long enough to be read, and drives them into the ground.
func _lumber(w: float) -> void:
	var blow := _blow(0.42, ATTACK_LANDS[gait], 1.12)
	var roll := sin(_gait * TAU) * 0.13 * _moving
	var sink := absf(cos(_gait * TAU)) * _moving
	var breath := sin(_clock * 1.6) * 0.025
	_bend("pelvis", Vector3(0.04 - 0.10 * blow.x + 0.26 * blow.y, roll * 0.5, roll * 0.45), w)
	_bend("spine_01", Vector3(0.08 - 0.12 * blow.x + 0.30 * blow.y, 0.0, -roll * 0.8), w)
	_bend("spine_02", Vector3(0.11 + breath - 0.14 * blow.x + 0.30 * blow.y, -roll * 0.6, -roll * 0.5), w)
	_bend("spine_03", Vector3(0.16 + breath - 0.16 * blow.x + 0.24 * blow.y, -roll * 0.8, 0.0), w)
	_bend("neck_01", Vector3(0.08 - 0.20 * blow.y, 0.0, roll * 0.4), w)
	_bend("Head", Vector3(-0.34 + 0.12 * blow.x - 0.45 * blow.y, 0.0, roll * 0.5 + _tilt * 0.3), w)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var swing := 0.30 * sin(_gait * TAU + (PI if side < 0.0 else 0.0)) * _moving
		var upper := Vector3(side * 0.52, -0.88, 0.06 + swing)
		var lower := Vector3(side * 0.10, -0.86, 0.50 + swing)
		var power := _arm_power(side)
		upper = upper.lerp(Vector3(side * 0.42, 0.95, -0.02), blow.x * power).lerp(Vector3(side * 0.16, -0.62, 0.80), blow.y * power)
		lower = lower.lerp(Vector3(-side * 0.42, 0.80, -0.30), blow.x * power).lerp(Vector3(-side * 0.10, -0.95, 0.42), blow.y * power)
		_arm(tag, upper, lower, lower, lerpf(0.86, 0.98, blow.x + blow.y) * w)
		_bend("thigh" + tag, Vector3(0.0, side * 0.12, side * 0.07), w)
	_crouch((0.16 + 0.10 * sink + 0.10 * blow.x + 0.62 * blow.y) * w, 0.0)


# 0 to 1 while the scream itself lasts.
func _shriek() -> float:
	return smoothstep(HOWL_STARTS - 0.12, HOWL_STARTS + 0.06, _howl) * (1.0 - smoothstep(HOWL_TIME - 0.30, HOWL_TIME, _howl)) if _howl >= 0.0 else 0.0


# What a variant adds to the gait it was given.
func _act_out(w: float) -> void:
	_bear(w)
	if gear and gear.has(Gear.Part.HELMET):
		# Peering out from under the brim, which leaves the face open.
		_lean("Head", Vector3(-0.30, 0.0, -_tilt * 0.4), w)
	if _sneak > 0.0:
		# At a run it straightens up, so it still looks like someone running.
		var low := _sneak * w * (1.0 - 0.7 * float(_attack_left > 0.0)) * (1.0 - 0.85 * _haste)
		_lean("spine_01", Vector3(0.14, 0.0, 0.0), low)
		_lean("spine_03", Vector3(0.12, _attack_side * 0.10, 0.0), low)
		_lean("Head", Vector3(-0.22, -_attack_side * 0.12, 0.0), low)
		for side: float in [-1.0, 1.0]:
			# Hands held in, close to the chest.
			_pull("upperarm" + ("_r" if side < 0.0 else "_l"), Vector3(side * 0.34, -0.90, 0.12 + 0.10 * sin(_gait * TAU + side * PI * 0.5)), 0.75 * low)
			_pull("lowerarm" + ("_r" if side < 0.0 else "_l"), Vector3(-side * 0.18, 0.02, 1.0), 0.75 * low)
		_crouch(0.30 * low, 0.0)
	if frantic and _speed > 1.0:
		# The body runs faster than it can steer.
		var wild := w * _haste
		_lean("spine_02", Vector3(0.06 * sin(_clock * 13.0), 0.16 * sin(_clock * 7.3), 0.12 * sin(_clock * 5.1)), wild)
		_lean("Head", Vector3(0.10 * sin(_clock * 11.0), 0.0, 0.20 * sin(_clock * 6.7)), wild)
	if _gasp > 0.0:
		var out := _gasp * w
		var heave := sin(_clock * 9.0)
		_lean("pelvis", Vector3(0.20, 0.0, 0.09 * sin(_clock * 2.6)), out)
		_lean("spine_01", Vector3(0.24, 0.0, 0.0), out)
		_lean("spine_03", Vector3(0.20 + 0.06 * heave, 0.0, 0.10 * sin(_clock * 2.6 + 0.8)), out)
		_lean("Head", Vector3(0.10 - 0.05 * heave, 0.0, 0.12 * sin(_clock * 1.9)), out)
		for side: float in [-1.0, 1.0]:
			_pull("upperarm" + ("_r" if side < 0.0 else "_l"), Vector3(side * 0.30, -1.0, 0.30), out)
			_pull("lowerarm" + ("_r" if side < 0.0 else "_l"), Vector3(-side * 0.05, -1.0, 0.22 + 0.04 * heave), out)
		_crouch(0.26 * out, 0.0)
	if _howl >= 0.0:
		var breath := smoothstep(0.0, HOWL_STARTS - 0.1, _howl) * (1.0 - smoothstep(HOWL_STARTS - 0.1, HOWL_STARTS + 0.08, _howl)) * w
		var scream := _shriek() * w
		var shake := 0.03 * sin(_clock * 41.0)
		_lean("spine_01", Vector3(0.12 * breath - 0.14 * scream, 0.0, 0.0), 1.0)
		_lean("spine_02", Vector3(0.12 * breath - 0.20 * scream, 0.0, shake * scream), 1.0)
		_lean("spine_03", Vector3(0.10 * breath - 0.26 * scream, 0.0, 0.0), 1.0)
		_lean("neck_01", Vector3(-0.16 * scream, 0.0, 0.0), 1.0)
		_lean("Head", Vector3(0.20 * breath - 0.10 * scream, shake * 2.0 * scream, 0.0), 1.0)
		for side: float in [-1.0, 1.0]:
			_pull("upperarm" + ("_r" if side < 0.0 else "_l"), Vector3(side * 0.62, -0.78, -0.22), scream)
			_pull("lowerarm" + ("_r" if side < 0.0 else "_l"), Vector3(side * 0.18, -0.72, 0.62), scream)


# The habits of its variant: a stoop or a stiff back, a head that hangs to one side, shoulders
# drawn up. They give way to whatever it does with purpose.
func _bear(w: float) -> void:
	if _bear_back == 0.0 and _bear_cock == 0.0:
		return
	var calm := w * (1.0 - 0.6 * _haste) * (0.35 if _attack_left > 0.0 else 1.0) * (1.0 - _shriek())
	var sway := _bear_sway * sin(_gait * TAU) * _moving
	# A tic: still for a while, and then two or three quick jerks.
	var tic := _bear_twitch * sin(_clock * 17.0) * smoothstep(0.80, 0.95, sin(_clock * 0.9))
	_lean("pelvis", Vector3(0.0, 0.0, _bear_list * 0.4 + sway), calm)
	_lean("spine_01", Vector3(_bear_back * 0.4, 0.0, _bear_list * 0.6 - sway), calm)
	_lean("spine_02", Vector3(_bear_back * 0.6, 0.0, -sway * 0.7), calm)
	_lean("neck_01", Vector3(_bear_neck * 0.5, tic * 0.5, _bear_cock * 0.45), calm)
	_lean("Head", Vector3(_bear_neck * 0.5 - _bear_back * 0.6, tic, _bear_cock * 0.55), calm)
	if _bear_shoulders != 0.0:
		_lean("clavicle_l", Vector3(0.0, 0.0, _bear_shoulders), calm)
		_lean("clavicle_r", Vector3(0.0, 0.0, -_bear_shoulders), calm)
	if _bear_knees != 0.0:
		_crouch(_bear_knees * calm, 0.0)


func _lean(bone: String, angles: Vector3, weight: float) -> void:
	var i: int = _slot[bone]
	_turn[i] = Quaternion.from_euler(angles * weight) * _turn[i]


# Draw a limb away from where the gait holds it.
func _pull(bone: String, want: Vector3, weight: float) -> void:
	var i: int = _slot[bone]
	_aim[i] = _aim[i].normalized().lerp(want.normalized(), weight) if _aim_weight[i] > 0.0 else want
	_aim_weight[i] = maxf(_aim_weight[i], weight)


# An arm that ends in a stump hardly joins in.
func _arm_power(side: float) -> float:
	return 0.35 if arm_gone(side) > 0 else 1.0


# A stump is held in and carried low, the shoulder drops on that side, and one that has no hands
# left to strike with throws itself forward and bites.
func _do_without(w: float) -> void:
	var blow := _blow(ATTACK_LANDS[gait] * 0.55, ATTACK_LANDS[gait], ATTACK_LANDS[gait] + 0.14)
	var busy := clampf(blow.x + blow.y, 0.0, 1.0)
	var both := arm_gone(1.0) > 0 and arm_gone(-1.0) > 0
	for side: float in [-1.0, 1.0]:
		var gone := arm_gone(side)
		if gone == 0:
			continue
		var tag := "_r" if side < 0.0 else "_l"
		var beat := 0.10 * sin(_gait * TAU + side * PI * 0.5) * _moving
		var held := w * (0.85 - 0.5 * busy * float(not both))
		_pull("upperarm" + tag, Vector3(side * (0.34 if gone < 3 else 0.50), -0.94, 0.16 + beat), held)
		_pull("lowerarm" + tag, Vector3(-side * 0.05, -0.62 + beat, 0.78), held)
		_lean("spine_02", Vector3(0.0, 0.0, -side * 0.035 * gone), w)
		_lean("clavicle" + tag, Vector3(0.0, 0.0, -side * 0.05 * gone), w)
	if both and busy > 0.0:
		_lean("spine_01", Vector3(-0.10 * blow.x + 0.24 * blow.y, 0.0, 0.0), w)
		_lean("spine_03", Vector3(-0.12 * blow.x + 0.24 * blow.y, 0.0, 0.0), w)
		_lean("neck_01", Vector3(-0.16 * blow.x + 0.22 * blow.y, 0.0, 0.0), w)
		_lean("Head", Vector3(-0.22 * blow.x - 0.34 * blow.y, 0.0, _tilt * 0.4 * blow.y), w)


# Folded over the place that hurts, and reeling from one foot to the other.
func _suffer(w: float) -> void:
	var held := smoothstep(0.0, 1.0, wounds.grip) * w * (0.55 + 0.45 * wounds.hurt)
	var side := wounds.side
	match wounds.part:
		Wounds.Part.BELLY:
			_lean("spine_01", Vector3(0.20, 0.0, -side * 0.06), held)
			_lean("spine_02", Vector3(0.22, 0.0, -side * 0.06), held)
			_lean("Head", Vector3(0.12, 0.0, 0.0), held)
		Wounds.Part.CHEST:
			_lean("spine_02", Vector3(0.12, side * 0.08, -side * 0.06), held)
			_lean("spine_03", Vector3(0.14, side * 0.10, -side * 0.08), held)
		Wounds.Part.ARM:
			_lean("spine_02", Vector3(0.06, side * 0.10, -side * 0.08), held)
			_lean("spine_03", Vector3(0.06, side * 0.16, -side * 0.12), held)
			# The arm that was hit hangs.
			_pull("upperarm_l" if side > 0.0 else "upperarm_r", Vector3(side * 0.16, -1.0, 0.12), held)
			_pull("lowerarm_l" if side > 0.0 else "lowerarm_r", Vector3(side * 0.02, -1.0, 0.28), held)
		Wounds.Part.HEAD:
			_lean("neck_01", Vector3(0.06, 0.0, -side * 0.12), held)
			_lean("Head", Vector3(0.05, 0.0, -side * 0.16), held)
		Wounds.Part.LEG:
			_lean("spine_01", Vector3(0.18, 0.0, -side * 0.12), held)
			_lean("spine_02", Vector3(0.18, 0.0, -side * 0.08), held)
			_lean("Head", Vector3(-0.16, 0.0, 0.0), held)
	# It goes down on the hurt side at every step and only just catches itself.
	var bad := smoothstep(0.25, 1.0, wounds.hurt) * w * _moving * (1.0 - 0.6 * _haste) * (0.0 if _attack_left > 0.0 else 1.0)
	var beat := sin(_gait * TAU)
	_reels = (beat * 0.6 + maxf(beat * side, 0.0) * side * 0.8) * bad
	_crouch(0.13 * maxf(beat * side, 0.0) * bad, 0.0)
	_lean("spine_01", Vector3(0.08 * bad, 0.0, -_reels * 0.16), 1.0)
	_lean("Head", Vector3(0.0, 0.0, _reels * 0.12), 1.0)


# What hangs from the shoulders goes on when the body stops, and stays behind when it is thrown.
func _dangle(delta: float) -> void:
	var body := get_parent() as CharacterBody3D
	# A copy of one that runs elsewhere has no speed of its own, only what it is said to go at.
	var goes := body.velocity if body and not body.get(&"replica") else -global_basis.z * _speed
	var change := global_basis.inverse() * (goes - _went)
	_went = goes
	var loose := not crawling and not lying and _attack_left <= 0.0
	if change.length() > 0.02 and change.length() < 12.0 and loose:
		var kick := Vector2(change.x, change.z) * 1.15
		for i in 2:
			_hang_speed[i] = (_hang_speed[i] + kick * (1.0 if i == 0 else 0.8)).limit_length(13.0)
	for i in 2:
		if _hang[i] == Vector2.ZERO and _hang_speed[i] == Vector2.ZERO:
			continue
		var left := minf(delta, 0.1)
		while left > 0.0:
			var step := minf(left, 0.02)
			_hang_speed[i] += (-_hang[i] * ARM_SWAY.x - _hang_speed[i] * ARM_SWAY.y) * step
			_hang[i] = (_hang[i] + _hang_speed[i] * step).limit_length(ARM_MOST)
			left -= step
		if _hang[i].length_squared() + _hang_speed[i].length_squared() < 0.0004 or not loose:
			_hang[i] = Vector2.ZERO
			_hang_speed[i] = Vector2.ZERO


# Its weight is not over its feet: all of it leans that way, the head tries to stay up, and the arms
# go round for something to hold.
func _overbalance(w: float) -> void:
	for i in 2:
		if _hang[i] != Vector2.ZERO:
			var tag := "_l" if i == 0 else "_r"
			for row: Array in [["upperarm", 0.55], ["lowerarm", 0.85]]:
				var bone: int = _slot[row[0] + tag]
				if _aim_weight[bone] > 0.0:
					_aim[bone] = _aim[bone].normalized() + Vector3(_hang[i].x, 0.0, _hang[i].y) * float(row[1]) * w
	var far := _off.length()
	if far < 0.01:
		return
	var tip := Vector3(_off.y, 0.0, -_off.x) * TIP_LEAN
	_lean("pelvis", tip, 0.55 * w)
	_lean("spine_01", tip, 0.30 * w)
	_lean("spine_03", tip, 0.20 * w)
	_lean("Head", tip, -0.55 * w)
	var wild := smoothstep(0.10, 0.42, far) * w
	if wild <= 0.0 or _attack_left > 0.0:
		return
	_crouch(0.16 * wild, 0.0)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var round := _clock * 9.0 + side * 1.1
		_pull("upperarm" + tag, Vector3(side * 0.95, 0.10 + 0.45 * sin(round), 0.45 * cos(round) - _off.y * 1.2), 0.8 * wild)
		_pull("lowerarm" + tag, Vector3(side * 0.60, 0.25 + 0.4 * sin(round - 0.7), 0.55), 0.7 * wild)


# The last hit throws the chest and head, and the arms fly out for balance.
func _sway(w: float) -> void:
	_overbalance(w)
	if _buckle > 0.0:
		# In fast and out slowly.
		var give := smoothstep(0.0, 0.7, _buckle) * (1.0 - smoothstep(0.82, 1.0, _buckle)) * w
		var hurt := "_l" if _buckle_side > 0.0 else "_r"
		# From ahead the leg is knocked back from under it, from behind the knee folds forwards,
		# and either way the chest comes down over it.
		_crouch(0.26 * give, 0.0)
		_add_bend("thigh" + hurt, (-0.22 - 0.36 * _buckle_way.y) * give)
		_add_bend("calf" + hurt, 0.44 * give)
		_lean("thigh" + hurt, Vector3(0.0, 0.0, -0.22 * _buckle_way.x), give)
		_lean("pelvis", Vector3(0.14, 0.0, -0.18 * _buckle_side), give)
		_lean("spine_02", Vector3(0.24, 0.0, 0.10 * _buckle_side), give)
		_lean("Head", Vector3(0.12, 0.0, 0.0), give)
	if _stumble > 0.0:
		var back := sin(_stumble * PI) * w * (0.6 if _buckle > 0.0 else 1.0)
		_crouch(0.14 * back, 0.0)
		# One foot goes out the way the body is thrown, to get under it again.
		var under := "_l" if _stumble_side > 0.0 else "_r"
		_add_bend("thigh" + under, -0.44 * _stumble_way.y * back)
		_add_bend("calf" + under, (0.18 + 0.22 * maxf(_stumble_way.y, 0.0)) * back)
		_lean("thigh" + under, Vector3(0.0, 0.0, 0.30 * _stumble_way.x), back)
		_lean("spine_01", Vector3(_stumble_way.y, 0.0, -_stumble_way.x) * 0.12, back)
	if _snap.length_squared() > 0.0001:
		var whip := _snap.limit_length(0.85) * w
		_lean("spine_03", Vector3(whip.y, 0.0, -whip.x), 0.16)
		_lean("neck_01", Vector3(whip.y, 0.0, -whip.x), 0.42)
		_lean("Head", Vector3(whip.y, 0.0, -whip.x), 0.64)
	if absf(_twist) > 0.01:
		for row: Array in [["pelvis", 0.15], ["spine_01", 0.25], ["spine_03", 0.45]]:
			_lean(row[0], Vector3(0.0, _twist * float(row[1]), 0.0), w)
	if _jolt.length_squared() < 0.0001:
		return
	var push := _jolt * w
	# Hit in the chest, it folds round the blow: the chest goes, and the head stays where it was.
	for row: Array in [["pelvis", 0.25], ["spine_01", 0.35], ["spine_02", 0.45], ["spine_03", 0.55], ["Head", lerpf(0.75, -0.95, _lag)]]:
		var i: int = _slot[row[0]]
		_turn[i] = Quaternion.from_euler(Vector3(push.y, 0.0, -push.x) * float(row[1])) * _turn[i]
	var fling := clampf(push.length(), 0.0, 0.8)
	for side: float in [-1.0, 1.0]:
		var i: int = _slot["upperarm_r" if side < 0.0 else "upperarm_l"]
		_aim[i] = _aim[i].normalized().lerp(Vector3(side, 0.05, -push.y), fling)


# Knees give way, then the whole body tips onto its face.
func _pitch_over(t: float) -> void:
	var slow := 1.35 if gait >= Gait.BRUTE else 1.0
	var knees := smoothstep(0.0, 0.34 * slow, t)
	var tip := smoothstep(0.24 * slow, 0.80 * slow, t)
	tip *= tip
	var settle := smoothstep(0.85 * slow, 1.15 * slow, t)
	_turn[0] = Quaternion(Vector3.RIGHT, 0.12 * knees + 1.40 * tip)
	_bend("spine_01", Vector3(0.16 * knees * (1.0 - tip), 0.0, 0.0), 1.0)
	_bend("spine_03", Vector3(0.22 * knees * (1.0 - tip) - 0.05 * tip, 0.0, _tilt * 0.4 * knees), 1.0)
	_bend("Head", Vector3(0.35 * knees * (1.0 - tip) - 0.10 * tip, _tilt * 2.6 * tip, 0.0), 1.0)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var near := 1.0 if side == _attack_side else 0.0
		# Kneeling first, then the legs trail out behind.
		_point("thigh" + tag, Vector3(side * 0.16, -1.0, 0.24).lerp(Vector3(side * (0.14 + 0.14 * near), -0.10, -1.0), tip), knees)
		_point("calf" + tag, Vector3(side * 0.10, -0.30, -1.0).lerp(Vector3(side * 0.10, -0.04 + 0.05 * near, -1.0), tip), knees)
		_point("foot" + tag, Vector3(side * 0.20, -0.25, -1.0), knees)
		_point("upperarm" + tag, Vector3(side * 0.34, -0.95, 0.10).lerp(Vector3(side * 0.80, -0.10 - 0.04 * settle, 0.15 + 0.60 * near), tip), knees)
		_point("lowerarm" + tag, Vector3(side * 0.10, -0.90, 0.40).lerp(Vector3(side * (0.45 - 0.70 * near), -0.08, 0.80), tip), knees)
		_point("hand" + tag, Vector3(side * 0.05, -0.80, 0.40).lerp(Vector3(side * 0.20, -0.06, 0.90), tip), knees)


# Over backwards in one piece: the heels stay, the chest leads, and the head and arms come
# after it. `_tip` is worked out by _tick_fall, so a harder blow is a faster fall.
func _topple() -> void:
	var over := clampf(_tip / TIP_DONE, 0.0, 1.0)
	var on := smoothstep(0.0, 0.10, _dead_for)
	var air := sin(over * PI)  # Most in the middle of the fall.
	var lay := 0.08 * smoothstep(0.6, 1.0, over)  # The stoop goes out of the back.
	var snap := _whip * smoothstep(0.0, 0.07, _dead_for) * (1.0 - smoothstep(0.55, 1.0, over))
	_turn[0] = Quaternion(Vector3.RIGHT, -_tip)
	_bend("spine_01", Vector3(-lay - 0.10 * snap + 0.14 * air * (1.0 - _whip), 0.0, 0.0), on)
	_bend("spine_02", Vector3(-lay - 0.16 * snap + 0.18 * air * (1.0 - _whip), 0.10 * _attack_side * air, 0.0), on)
	_bend("spine_03", Vector3(-lay - 0.20 * snap + 0.12 * air * (1.0 - _whip), 0.12 * _attack_side * air, _tilt * 0.3 * over), on)
	_bend("neck_01", Vector3(-0.42 * snap + 0.20 * air * (1.0 - _whip), 0.0, 0.0), on)
	# At rest the head has rolled to one side.
	_bend("Head", Vector3(-0.62 * snap + 0.34 * air * (1.0 - _whip), _tilt * 2.4 * smoothstep(0.7, 1.0, over), 0.0), on)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var near := 1.0 if side == _attack_side else 0.0
		# The knees give a little, and one of them stays drawn up.
		var bent := 0.50 * air + 0.40 * near * over
		var thigh := _tip + bent * 0.9
		var calf := _tip - bent * 0.9
		_point("thigh" + tag, Vector3(side * (0.12 + 0.10 * over), -cos(thigh), sin(thigh)), on)
		_point("calf" + tag, Vector3(side * (0.06 + 0.10 * over), -cos(calf), sin(calf)), on)
		_point("foot" + tag, Vector3(side * 0.30, -cos(_tip + 1.0), sin(_tip + 1.0)), on)
		# Flung out ahead of the chest, then flat on the ground beside it.
		var flat := smoothstep(0.45, 1.0, over)
		_point("upperarm" + tag, Vector3(side * 0.50, -0.45, 0.80).lerp(Vector3(side * 0.90, -0.10, 0.30 - 0.75 * near), flat), on)
		_point("lowerarm" + tag, Vector3(side * 0.24, 0.05, 1.0).lerp(Vector3(side * 0.55, -0.06, 0.75 - 1.45 * near), flat), on)
		_point("hand" + tag, Vector3(side * 0.20, -0.20, 1.0).lerp(Vector3(side * 0.50, -0.05, 0.80 - 1.50 * near), flat), on)


# The loose ends bounce once when the rest has come down.
func _flop() -> void:
	if absf(_thud) < 0.002:
		return
	var hop := clampf(_thud, 0.0, 0.35)
	for side: String in ["_l", "_r"]:
		for part: Array in [["upperarm", 0.9], ["lowerarm", 1.3], ["hand", 1.6], ["calf", 0.5]]:
			var i: int = _slot[part[0] + side]
			if _aim_weight[i] > 0.0:
				_aim[i] = _aim[i].normalized() + Vector3.UP * hop * float(part[1])
	_lean("Head", Vector3(-hop * (0.8 if _fall_forward else -0.8), 0.0, 0.0), 1.0)


# Between lying flat and whatever the gait would have it do. Getting up is a fall backwards.
func _lie_down(flat: float) -> void:
	_turn_into(_huddle if huddled else _pitch_over.bind(_down * LYING_AT), flat)


# From whatever it was doing to this, as far as `flat` says.
func _turn_into(pose: Callable, flat: float) -> void:
	var turns := _turn.duplicate()
	var aims := _aim.duplicate()
	var weights := _aim_weight.duplicate()
	_turn.fill(Quaternion.IDENTITY)
	_aim_weight.fill(0.0)
	pose.call()
	if flat >= 1.0:
		return
	for i in _turn.size():
		_turn[i] = turns[i].slerp(_turn[i], flat)
		if weights[i] > 0.0:
			_aim[i] = aims[i].normalized().lerp(_aim[i].normalized(), flat) if _aim_weight[i] > 0.0 else aims[i]
			_aim_weight[i] = lerpf(weights[i], _aim_weight[i], flat)


# Down on its haunches, arms round its knees and face hidden, like someone left behind.
func _huddle() -> void:
	_bend("pelvis", Vector3(0.10, 0.0, 0.0), 1.0)
	_bend("spine_01", Vector3(0.30, 0.0, 0.0), 1.0)
	_bend("spine_02", Vector3(0.30, 0.0, _tilt * 0.15), 1.0)
	_bend("spine_03", Vector3(0.24, 0.0, 0.0), 1.0)
	_bend("neck_01", Vector3(0.20, 0.0, 0.0), 1.0)
	_bend("Head", Vector3(0.12, 0.0, _tilt * 0.6), 1.0)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		_point("thigh" + tag, Vector3(side * 0.24, 0.10, 1.0), 1.0)
		_point("calf" + tag, Vector3(-side * 0.02, -1.0, -0.40), 1.0)
		_point("foot" + tag, Vector3(side * 0.14, -0.50, 0.86), 1.0)
		_point("upperarm" + tag, Vector3(side * 0.42, -0.62, 0.66), 1.0)
		_point("lowerarm" + tag, Vector3(-side * 0.52, -0.42, 0.74), 1.0)
		_point("hand" + tag, Vector3(-side * 0.70, -0.55, 0.30), 1.0)


# On its knees and bent right over it. One hand digs while the other brings the last of it up,
# and now and then it pulls something loose with its teeth. It lifts its face for whoever it
# has noticed.
func _gorge() -> void:
	var up := _keen
	var beat := _clock * 2.1 + _tilt * 9.0
	var tug := maxf(0.0, sin(beat * 0.37)) * maxf(0.0, sin(beat * 3.1)) * (1.0 - up)
	_bend("pelvis", Vector3(0.74 - 0.20 * up, 0.05 * sin(beat * 0.5), 0.0), 1.0)
	_bend("spine_01", Vector3(0.34 - 0.16 * up - 0.05 * tug, 0.0, 0.0), 1.0)
	_bend("spine_02", Vector3(0.32 - 0.16 * up - 0.10 * tug, 0.06 * sin(beat), _tilt * 0.12), 1.0)
	_bend("spine_03", Vector3(0.26 - 0.18 * up, 0.08 * sin(beat), 0.0), 1.0)
	_bend("neck_01", Vector3(0.20 - 0.46 * up, _look.x * 0.4 * up, 0.0), 1.0)
	_bend("Head", Vector3(0.10 - 0.60 * up - 0.24 * tug, 0.10 * sin(beat * 2.3) * (1.0 - up) + _look.x * 0.5 * up, _tilt * 0.4 + 0.16 * tug), 1.0)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var fed := smoothstep(-0.2, 0.9, sin(beat + (0.0 if side < 0.0 else PI))) * (1.0 - up)
		_point("thigh" + tag, Vector3(side * 0.36, -0.44, 0.84), 1.0)
		_point("calf" + tag, Vector3(-side * 0.10, -0.16, -1.0), 1.0)
		_point("foot" + tag, Vector3(side * 0.10, -0.55, -0.84), 1.0)
		_point("upperarm" + tag, Vector3(side * lerpf(0.26, 0.44, fed), -0.92, lerpf(0.42, 0.10, fed)), 1.0)
		_point("lowerarm" + tag, Vector3(-side * lerpf(0.10, 0.44, fed), lerpf(-0.86, 0.38, fed), lerpf(0.50, 0.80, fed)), 1.0)
		_point("hand" + tag, Vector3(-side * lerpf(0.10, 0.60, fed), lerpf(-0.95, 0.30, fed), 0.35), 1.0)


## Up a wall on its arms, a leg at a time against the plate, until it lies over the edge and tips.
func _scale_wall() -> void:
	var beat := _hauled * 6.5
	var over := smoothstep(1.55, 2.0, _hauled)
	var falls := smoothstep(2.3, 2.6, _hauled)
	var bent := over * (1.0 - falls)
	_bend("pelvis", Vector3(0.10 + 0.95 * bent, 0.06 * sin(beat), 0.0), 1.0)
	_bend("spine_01", Vector3(0.06 + 0.24 * bent, 0.08 * sin(beat), 0.06 * sin(beat)), 1.0)
	_bend("spine_02", Vector3(0.04 + 0.22 * bent, 0.08 * sin(beat), 0.0), 1.0)
	_bend("spine_03", Vector3(-0.06 + 0.16 * bent, 0.10 * sin(beat), 0.0), 1.0)
	_bend("neck_01", Vector3(-0.18, 0.0, 0.0), 1.0)
	_bend("Head", Vector3(-0.38 - 0.25 * bent, 0.10 * sin(beat * 0.6), _tilt * 0.4), 1.0)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var pull := 0.5 + 0.5 * sin(beat + (0.0 if side < 0.0 else PI))
		var upper := Vector3(side * 0.26, lerpf(1.0, 0.45, pull), 0.42)
		var lower := Vector3(-side * 0.06, 1.0, lerpf(0.25, 0.10, pull))
		upper = upper.lerp(Vector3(side * 0.45, -0.35, 0.9), over)
		lower = lower.lerp(Vector3(-side * 0.10, -0.75, 0.6), over)
		_arm(tag, upper, lower, lower + Vector3(0, 0, 0.5), 1.0)
		var step := (1.0 - pull) * (1.0 - over)
		# Flat behind it on the edge, kicking, and then they come over after it.
		var kick := 0.18 * sin(beat * 1.4 + side) * bent
		_point("thigh" + tag, Vector3(side * 0.16, -1.0, 0.12 + 0.95 * step).lerp(Vector3(side * 0.22, -0.12 + kick, -1.0), bent), 1.0)
		_point("calf" + tag, Vector3(side * 0.06, -1.0, -0.25 - 0.75 * step).lerp(Vector3(side * 0.10, 0.10 - kick, -1.0), bent), 1.0)


func _arm(tag: String, upper: Vector3, lower: Vector3, hand: Vector3, weight: float) -> void:
	_point("upperarm" + tag, upper, weight)
	_point("lowerarm" + tag, lower, weight)
	_point("hand" + tag, hand, weight * 0.8)


# Bend both knees. `split` sends one leg ahead and the other behind, as in a lunge.
func _crouch(depth: float, split: float) -> void:
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var ahead := split * side * _attack_side
		_add_bend("thigh" + tag, -depth - ahead)
		_add_bend("calf" + tag, 2.0 * depth + absf(ahead) * (0.9 if ahead > 0.0 else 0.5))
		_add_bend("foot" + tag, -depth - (0.0 if ahead > 0.0 else 0.2 * ahead))


func _add_bend(bone: String, angle: float) -> void:
	var i: int = _slot[bone]
	_turn[i] = Quaternion(Vector3.RIGHT, angle) * _turn[i]


func _drag(w: float) -> void:
	# Face down with dead legs, dragging along on alternating arms.
	var sway := 0.0 if dead else sin(_crawl_phase)
	var flat := Quaternion(Vector3.UP, sway * 0.10) * Quaternion(Vector3.RIGHT, 1.45) * Quaternion(Vector3.UP, 0.0 if dead else _bear_list + _twist * 0.4)
	_turn[0] = Quaternion.IDENTITY.slerp(flat, w)
	var lift := 0.0 if dead else 0.32
	_point("spine_02", Vector3(0.0, lift * 0.55, 1.0), w)
	_point("spine_03", Vector3(0.0, lift, 1.0), w)
	_point("neck_01", Vector3(0.0, lift * 1.5, 1.0), w)
	# On the ground only the head and the shoulders have room to give.
	var struck := (_snap + _jolt * 0.6).limit_length(0.8)
	_point("Head", Vector3(_tilt * 0.6 + _bear_cock + struck.x + (0.0 if dead else sin(_look.x)), (0.12 if dead else 1.0) - struck.y * 1.2, 1.0), w)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var pull := 0.4 if dead else sin(_crawl_phase + (0.0 if side < 0.0 else PI))
		var strike := (_blow(0.16, ATTACK_LANDS[gait], 0.50).x + _blow(0.16, ATTACK_LANDS[gait], 0.50).y * 0.35) * (1.0 if side == _attack_side else 0.55)
		_point("upperarm" + tag, Vector3(side * lerpf(0.75, 0.28, pull * 0.5 + 0.5), -0.30 + strike * 1.0, lerpf(0.15, 1.0, pull * 0.5 + 0.5)), w)
		_point("lowerarm" + tag, Vector3(-side * 0.10, -0.17 + strike * 0.65, 1.0), w)
		_point("hand" + tag, Vector3(-side * 0.05, -0.02 + strike * 0.3, 1.0), w)
		_point("thigh" + tag, Vector3(side * 0.16 + sway * 0.05, -0.05, -1.0), w)
		_point("calf" + tag, Vector3(side * 0.05 - sway * 0.05, -0.02, -1.0), w)
		_point("foot" + tag, Vector3(side * 0.35, -0.12, -1.0), w)


func _bend(bone: String, angles: Vector3, weight: float) -> void:
	_turn[_slot[bone]] = Quaternion.from_euler(angles * weight)


func _point(bone: String, want: Vector3, weight: float) -> void:
	var i: int = _slot[bone]
	_aim[i] = want
	_aim_weight[i] = weight


func _play_clip(clip: String, loop: bool = true) -> void:
	if not _anim.has_animation(clip):
		return
	# From a walk into a run and back, the same foot stays in front.
	var phase := -1.0
	if clip in STRIDES and _clip in STRIDES:
		phase = _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01)
	_clip = clip
	_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	_anim.speed_scale = 1.0
	_anim.play(clip, BLEND_TIME)
	if phase >= 0.0:
		_anim.seek(phase * _anim.get_animation(clip).length)


## The same number gives the same colors on every machine.
static func tints_for(number: int) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(number * 6151 + 17)
	var made := {}
	for row: Array in [["coat_tint", COAT_TINTS], ["pants_tint", PANTS_TINTS], ["shirt_tint", SHIRT_TINTS], ["skin_tint", SKIN_TINTS], ["hair_tint", HAIR_TINTS]]:
		var choices: Array[Color] = row[1]
		var fade := dice.randf_range(0.93, 1.05)
		var pick := choices[dice.randi() % choices.size()]
		made[row[0]] = Vector3(pick.r, pick.g, pick.b) * fade
	made["grime"] = dice.randf_range(0.0, 0.30)
	made["bruise"] = dice.randf_range(0.25, 0.75)
	return made


func _material() -> ShaderMaterial:
	var key := [look, _camera_fade]
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = BODY_SHADER
		made.set_shader_parameter("camera_fade", _camera_fade)
		made.set_shader_parameter("paint_map", MAPS[look][0])
		made.set_shader_parameter("relief_map", MAPS[look][1])
		_materials[key] = made
	return _materials[key]


static func _stump_mesh() -> ArrayMesh:
	if _stump:
		return _stump
	var ragged := FastNoiseLite.new()
	ragged.frequency = 18.0
	var ball := SphereMesh.new()
	ball.radius = 0.056
	ball.height = 0.075
	ball.radial_segments = 24
	ball.rings = 12
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i] *= 1.0 + ragged.get_noise_3dv(points[i]) * 0.7
	arrays[Mesh.ARRAY_VERTEX] = points
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color("3A0E0B")
	wet.roughness = 0.35
	tool.set_material(wet)
	_stump = tool.commit()
	return _stump
