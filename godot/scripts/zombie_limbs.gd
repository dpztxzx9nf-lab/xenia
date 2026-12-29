extends RefCounted
## Hands, arms, feet and legs that come off a zombie: how much each can take, which gun or blade
## takes how much, and what is seen when one goes. What is missing is one number, sent along with
## everything else about a zombie, so every player sees the same body.
##
## Limbs count left arm, right arm, left leg, right leg. Each comes off at three depths: 1 for the
## hand or foot, 2 for the forearm or shin, 3 for the whole arm or leg. zombie.gd decides what a
## missing limb means for a fight.

const LimbSet := preload("res://scripts/zombie_limb_set.gd")
const Melee := preload("res://scripts/melee.gd")
const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")
const FX := preload("res://scripts/combat_fx.gd")
const GORE := preload("res://shaders/zombie_gore.gdshader")
const RAGS := preload("res://shaders/zombie_rags.gdshader")

enum { ARM_L, ARM_R, LEG_L, LEG_R }
const CHAINS := LimbSet.CHAINS
const PLACES := LimbSet.PLACES
## Two bits for each limb.
const EACH := 3
const ALL := 0xFF

## What it takes to bring each depth off a walker, for arms and for legs. A rifle round is worth
## about 0.9 of this, so a hand goes with the first and a forearm with the second.
const NEED: Array[Array] = [[0.75, 1.30, 2.20], [0.85, 1.30, 2.80]]
const STOUT := [1.0, 1.0, 2.6, 4.0]  # By kind: brutes and bosses are thick in the bone.
## How well each class of gun tears a limb off, times its damage. A blast from a shotgun up close
## adds up all of its pellets.
const TEARS := {"light": 0.60, "rifle": 0.90, "marksman": 1.60, "shotgun": 1.05}
const SAW := 1.6
const BOLT := 0.9
## The same for hand weapons. An edge takes off what a club only breaks.
const EDGES := {"combat_knife": 0.50, "camp_hatchet": 1.25, "machete": 1.45, "fire_axe": 1.60, "crowbar": 0.55, "baseball_bat": 0.45, "iron_club": 0.50}
const CLEAN: Array[String] = ["combat_knife", "camp_hatchet", "machete", "fire_axe"]
const SMASHES := 1.35
## The killing hit takes a limb that has had this much of what it needs.
const LAST_STRAW := 0.55
const NEAR_AIM := 0.16  # Metres from the middle of the aim to a limb that a blade then meets,
const SWEEPS := 0.45  # and that one swung wide still catches.

const CLOSE_TO := 0.035  # A share of the limb: just above a cut counts as that cut.

const PIECES_MOST := 14
const PIECE_TIME := 14.0
const SPURTS_FOR := 3.2
const BEAT := 0.42
const DRIPS_FOR := 9.0
const TRAIL_EVERY := 0.34
const TRAIL_FOR := 14.0
const SEEN_WITHIN := 45.0  # Blood further from the camera than this is not worth drawing.

const CUES := {
	# A crack, then a wet tear.
	"limb_off": {"long": 0.55, "db": -1.5, "reach": 40.0,
		"tones": [[0.0, 176.0, 58.0, 24.0, 0.9, 0.0], [0.002, 620.0, 240.0, 60.0, 0.32, 0.0], [0.03, 96.0, 44.0, 14.0, 0.6, 0.004]],
		"noises": [[0.0, 95.0, 1.2, 0.16, 0.0], [0.016, 60.0, 0.9, 0.40, 0.0], [0.045, 22.0, 0.75, 0.70, 0.012], [0.10, 15.0, 0.40, 0.55, 0.03]]},
	"limb_lands": {"long": 0.26, "db": -9.0, "reach": 18.0,
		"tones": [[0.0, 120.0, 60.0, 30.0, 0.7, 0.001]],
		"noises": [[0.0, 48.0, 0.8, 0.72, 0.0], [0.02, 36.0, 0.35, 0.5, 0.004]]},
}

static var _sets := {}
static var _sounds := {}
static var _paint: ShaderMaterial
static var _rags := {}
static var _loose: Array[RigidBody3D] = []  # Severed pieces lying about, oldest first.
## How many pieces were ever thrown. Tests read it.
static var thrown := 0

## What is missing, two bits for each limb.
var lost := 0
var _body: Node3D  # The zombie_human.
var _skeleton: Skeleton3D
var _set: LimbSet
var _stumps := {}  # limb -> the attachment its stump hangs on
var _bleeding: Array[Dictionary] = []
var _trail_from := Vector3.INF
var _trail_left := 0.0


# Numbers

static func depth_of(bits: int, limb: int) -> int:
	return (bits >> limb * 2) & EACH


static func with(bits: int, limb: int, depth: int) -> int:
	return bits & ~(EACH << limb * 2) | depth << limb * 2


static func is_arm(limb: int) -> bool:
	return limb <= ARM_R


## What is missing in either of the two.
static func joined(a: int, b: int) -> int:
	var made := 0
	for limb in 4:
		made = with(made, limb, maxi(depth_of(a, limb), depth_of(b, limb)))
	return made


## A place that was hit, as it is sent: 0 for none, or 1 + limb * 3 + depth - 1.
static func word(limb: int, depth: int) -> int:
	return limb * 3 + depth


static func limb_in(said: int) -> int:
	return (said - 1) / 3


static func depth_in(said: int) -> int:
	return (said - 1) % 3 + 1


## How it was struck and which limb, in the one number a hit has room for. With a limb it is below 0:
## a game from before this takes that for an ordinary swing.
static func packed(how: int, limb: int) -> int:
	return how if limb == 0 else -(how | limb << 2)


static func how_in(said: int) -> int:
	return said if said >= 0 else -said & 3


static func limb_said(said: int) -> int:
	return 0 if said >= 0 else clampi(-said >> 2, 0, 12)


## What this hit is worth against a limb. A boot and a wall break nothing off.
static func tear(amount: float, weapon: String, how: int) -> float:
	if how == Melee.How.KICK or how == Melee.How.SLAM:
		return 0.0
	if EDGES.has(weapon):
		return amount * EDGES[weapon] * (SMASHES if how == Melee.How.SMASH else 1.0)
	var gun := Weapons.spec(weapon)
	if gun.is_empty():
		return 0.0
	match String(gun["mode"]):
		"saw":
			return amount * SAW
		"crossbow":
			return amount * BOLT
		"rocket":
			return 0.0
	return amount * TEARS[FX.tracer_class(weapon)]


## Which limb a place on the skin belongs to, as `word`. The chest, the hips and the head are none.
static func at(title: String, along: Vector4) -> int:
	var cuts := set_of(title).at
	for limb in 4:
		if along[limb] <= 0.02:
			continue
		for depth in range(1, 4):
			if along[limb] >= cuts[limb * 3 + depth - 1] - CLOSE_TO:
				return word(limb, depth)
	return 0


static func need(kind: int, limb: int, depth: int) -> float:
	return NEED[limb / 2][depth - 1] * STOUT[kind]


## What a blast takes from a body it kills. It follows from the shared number, so it is the same
## for everybody.
static func blown_off(number: int, already: int) -> int:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(number * 5501 + 3)
	var bits := already
	for n in 1 + dice.randi() % 3:
		var limb := dice.randi() % 4
		bits = with(bits, limb, maxi(depth_of(bits, limb), 1 + dice.randi() % 3))
	return bits


# The body

static func set_of(title: String) -> LimbSet:
	if not _sets.has(title):
		_sets[title] = load("res://mockup_assets/zombies/v1/%s_limbs.res" % title)
	return _sets[title]


func _init(body: Node3D, skeleton: Skeleton3D, title: String) -> void:
	_body = body
	_skeleton = skeleton
	_set = set_of(title)


## Where each limb ends now, for the shaders and for the shot test. Beyond 1 it is whole.
func ends() -> Vector4:
	var made := Vector4.ONE * 9.0
	for limb in 4:
		var depth := depth_of(lost, limb)
		if depth > 0:
			made[limb] = _set.at[limb * 3 + depth - 1]
	return made


## Take on what is missing. `quietly` for one that only now comes into view: nothing flies off and
## the stumps have long stopped bleeding.
func show_lost(bits: int, away: Vector3, quietly: bool, clean := false) -> void:
	var before := lost
	if bits == before:
		return
	lost = bits
	for limb in 4:
		var depth := depth_of(bits, limb)
		if depth == depth_of(before, limb):
			continue
		if _stumps.has(limb):
			_stumps[limb].queue_free()
			_stumps.erase(limb)
		_bleeding = _bleeding.filter(func(row: Dictionary) -> bool: return row["limb"] != limb)
		if depth == 0:
			continue
		var cut := limb * 3 + depth - 1
		var stump := _hang_stump(limb, cut)
		if quietly:
			continue
		_burst(cut, away, clean)
		_throw(cut, away, before, clean)
		_bleeding.append({"limb": limb, "at": stump, "age": 0.0, "beat": 0.0, "drip": 0.0, "cut": cut})
		if not is_arm(limb):
			_trail_left = TRAIL_FOR
	_body.limbs_changed()


func _hang_stump(limb: int, cut: int) -> BoneAttachment3D:
	var mount := BoneAttachment3D.new()
	mount.name = "Stump%d" % limb
	mount.bone_name = _set.stump_bones[cut]
	_skeleton.add_child(mount)
	var meat := MeshInstance3D.new()
	meat.mesh = _set.stumps[cut]
	meat.material_override = _wet()
	meat.visibility_range_end = 60.0
	meat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mount.add_child(meat)
	_stumps[limb] = mount
	return mount


static func _wet() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = GORE
	return _paint


## Boots and kneepads are a mesh of their own, painted by its points. This paint can leave out what
## was on the missing limb.
static func rags(camera_fade: bool) -> ShaderMaterial:
	if not _rags.has(camera_fade):
		var made := ShaderMaterial.new()
		made.shader = RAGS
		made.set_shader_parameter("camera_fade", camera_fade)
		_rags[camera_fade] = made
	return _rags[camera_fade]


## Where the mouth of a cut is now and which way it faces.
func _mouth(cut: int) -> Array[Vector3]:
	var place := _bone_place(_set.piece_bones[cut])
	# The piece's side faces back up the limb, so the stump faces the other way.
	return [place * _set.mouths[cut], -(place.basis * _set.mouth_ways[cut]).normalized()]


func _bone_place(bone: String) -> Transform3D:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(bone))


func _seen(at: Vector3) -> bool:
	if not _body.is_inside_tree() or DisplayServer.get_name() == "headless":
		return false
	var camera := _body.get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_squared_to(at) < SEEN_WITHIN * SEEN_WITHIN


func _burst(cut: int, away: Vector3, clean: bool) -> void:
	var mouth := _mouth(cut)
	play("limb_off", mouth[0])
	if _seen(mouth[0]):
		FX.limb_burst(_host(), mouth[0], (away * 0.9 + mouth[1] * 0.6 + _up() * 0.35).normalized(), 0.6 if clean else 1.0)
		FX.splatter(_host(), mouth[0], away - _up() * 0.25, 3.2, 1.5)
		FX.splatter(_host(), mouth[0], -_up() + away * 0.3, 2.4, 1.1)


## What comes off at this cut, in the colors of this body.
func severed(cut: int) -> MeshInstance3D:
	var look := MeshInstance3D.new()
	look.mesh = _set.pieces[cut]
	_body.paint_piece(look)
	look.set_surface_override_material(1, _wet())
	var keeps := Vector4.ONE * 9.0
	keeps[cut / EACH] = -_set.at[cut]
	look.set_instance_shader_parameter("ends", keeps)
	return look


# The piece itself, thrown the way of the hit. What was already gone from it stays gone.
func _throw(cut: int, away: Vector3, before: int, clean: bool) -> void:
	if DisplayServer.get_name() == "headless" and not _body.has_meta(&"throws"):
		return
	var limb := cut / 3
	_loose = _loose.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	while _loose.size() >= PIECES_MOST:
		_loose.pop_front().queue_free()
	var place := _bone_place(_set.piece_bones[cut]).orthonormalized()
	var middle := _set.middles[cut]
	var half := _set.halves[cut]
	var piece := RigidBody3D.new()
	piece.name = "SeveredLimb"
	piece.collision_layer = 0
	piece.collision_mask = 1
	piece.mass = 2.0
	piece.angular_damp = 1.8
	piece.linear_damp = 0.1
	piece.continuous_cd = true
	var hull := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	var long := half.max_axis_index()
	var thick := (half.x + half.y + half.z - half[long]) * 0.5
	shape.radius = clampf(thick * 0.62, 0.028, half[long])
	shape.height = maxf(half[long] * 1.9, shape.radius * 2.0)
	hull.shape = shape
	hull.basis = [Basis(Vector3.BACK, PI * 0.5), Basis.IDENTITY, Basis(Vector3.RIGHT, PI * 0.5)][long]
	piece.add_child(hull)
	var look := severed(cut)
	look.position = -middle
	piece.add_child(look)
	var gone := depth_of(before, limb)
	if gone > 0:
		# The hand had gone before the arm did: the shader leaves out everything past that as well.
		look.set_instance_shader_parameter("tip", _set.at[limb * 3 + gone - 1])
	_host().add_child(piece)
	piece.global_transform = Transform3D(place.basis, place * middle)
	var up := _up()
	var side := up.cross(away).normalized()
	var fling := 1.7 if clean else 3.4
	piece.linear_velocity = away * fling * randf_range(0.7, 1.3) + up * randf_range(1.3, 2.9) + side * randf_range(-1.2, 1.2)
	piece.angular_velocity = (side * randf_range(4.0, 11.0) + up * randf_range(-7.0, 7.0)) * (0.7 if clean else 1.0)
	piece.contact_monitor = true
	piece.max_contacts_reported = 1
	var host := _host()
	piece.body_entered.connect(func(_met: Node) -> void:
		play("limb_lands", piece.global_position)
		FX.splatter(host, piece.global_position + up * 0.1, -up, 0.8, 0.8)
		piece.set_deferred("contact_monitor", false), CONNECT_ONE_SHOT)
	_loose.append(piece)
	thrown += 1
	var end := piece.create_tween()
	end.tween_interval(PIECE_TIME)
	end.tween_callback(func() -> void: piece.freeze = true)
	end.tween_property(piece, "position", -up * 0.35, 1.6).as_relative()
	end.tween_callback(piece.queue_free)


func _host() -> Node:
	return _body.get_parent().get_parent()


func _up() -> Vector3:
	return _body.global_basis.y.normalized()


## Stumps pump for a few seconds, then drip, and one that crawls leaves a trail.
func tick(delta: float) -> void:
	for i in range(_bleeding.size() - 1, -1, -1):
		var row := _bleeding[i]
		row["age"] += delta
		if row["age"] > DRIPS_FOR:
			_bleeding.remove_at(i)
			continue
		var stump: BoneAttachment3D = row["at"]
		var cut: int = row["cut"]
		var mouth := _set_mouth(stump, cut)
		if row["age"] < SPURTS_FOR:
			row["beat"] -= delta
			if row["beat"] <= 0.0:
				row["beat"] = BEAT * lerpf(1.0, 1.9, row["age"] / SPURTS_FOR)
				if _seen(mouth[0]):
					FX.spurt(_host(), mouth[0], (mouth[1] + _up() * 0.25).normalized(), 1.0 - row["age"] / SPURTS_FOR)
					if randf() < 0.35:
						FX.splatter(_host(), mouth[0], mouth[1] * 0.35 - _up(), 2.4, 0.5)
		else:
			row["drip"] -= delta
			if row["drip"] <= 0.0:
				row["drip"] = randf_range(0.25, 0.6)
				if _seen(mouth[0]):
					FX.drip(_host(), mouth[0])
	if _trail_left > 0.0 and not _body.dead:
		_trail_left -= delta
		var hips := _bone_place("thigh_l").origin.lerp(_bone_place("thigh_r").origin, 0.5)
		if _trail_from == Vector3.INF or _trail_from.distance_to(hips) > 6.0:
			_trail_from = hips
		elif _trail_from.distance_to(hips) > TRAIL_EVERY:
			var way := (hips - _trail_from).normalized()
			_trail_from = hips
			if _seen(hips):
				FX.smear(_host(), hips, way, 0.6 + 0.4 * _trail_left / TRAIL_FOR)


func bleeding(dead: bool) -> bool:
	return not _bleeding.is_empty() or _trail_left > 0.0 and not dead


# The middle of a stump and which way it faces, by the bone it hangs on, for the dead as well.
func _set_mouth(stump: BoneAttachment3D, cut: int) -> Array[Vector3]:
	var bone := _set.stump_bones[cut]
	var chain: Array = CHAINS[cut / 3]
	var from := _bone_place(bone).origin
	var next := _bone_place(chain[chain.find(bone) + 1]).origin
	var place: Array = PLACES[cut / 6][cut % 3]
	return [from.lerp(next, place[1]), (next - from).normalized()]


static func play(cue: String, at: Vector3) -> void:
	if WorldSfx.silent:
		return
	if not _sounds.has(cue):
		_sounds[cue] = Maker._make(CUES[cue])
	WorldSfx.play_made(_sounds[cue], at, CUES[cue]["db"], CUES[cue]["reach"], 7.0)
