extends "res://scripts/zombie.gd"
## A zombie in Zombie Rounds. The six variants keep their open-world tactics here, and a
## howl drives on the ones around the howler. Every fifth round one of them is the Armored
## Riot Commander: a person of ordinary size in full riot gear, whose plates hold far longer.

const Kit := preload("res://scripts/map_kit.gd")

const RALLY_TIME := 8.0
const RALLY_RANGE := 16.0
const RALLY_PACE := 1.3
# What the Commander's vest and helmet hold the first time, and how much more each time after.
const COMMAND_HOLDS := [28.0, 14.0]
const COMMAND_MORE := [16.0, 8.0]
const COMMAND_THROUGH := [0.22, 0.20]  # His own plates, and nothing goes clean through them.
const COMMAND_HEALTH := 0.7  # The plates are the rest of it.
const SHIN_PADS := 0.7  # What gets through them.
const PAD_INK := Color("20242E")
const PAD_FACE := Color("37415A")
const PAD_STRIPE := Color("C8283A")

var _rally_left := 0.0
var _holds: Array[float] = [0.0, 0.0]  # What the Commander's gear could take when whole.

static var _pads := {}


func is_commander() -> bool:
	return kind == Kind.BOSS and variant == Variants.ARMORED


func _dress(number: int) -> void:
	super._dress(number)
	if not is_commander():
		return
	fit_command(1)
	for side: String in ["l", "r"]:
		_strap_on("upperarm_" + side, true)
		_strap_on("calf_" + side, false)


## Plates for this visit, counted from 1.
func fit_command(visit: int) -> void:
	for part in 2:
		_holds[part] = COMMAND_HOLDS[part] + COMMAND_MORE[part] * (visit - 1)
		_armor[part] = _holds[part]


## What is left of all its plates together, from 0 to 1.
func armor_share() -> float:
	return (_armor[0] + _armor[1]) / maxf(_holds[0] + _holds[1], 0.01)


## A guest is told by the host.
func show_armor_share(share: float) -> void:
	for part in 2:
		_armor[part] = _holds[part] * clampf(share, 0.0, 1.0) if armor_stage[part] < Gear.Stage.GONE else 0.0


func _pierced(zone: int) -> bool:
	return not is_commander() and super._pierced(zone)


func _cleft() -> bool:
	return not is_commander() and super._cleft()


func _through(part: int) -> float:
	return COMMAND_THROUGH[part] if is_commander() else super._through(part)


func after_armor(amount: float, zone: int) -> float:
	return super.after_armor(amount, zone) * (SHIN_PADS if zone == Zone.LEGS and is_commander() else 1.0)


func _wear_down(amount: float, zone: int) -> float:
	if not is_commander():
		return super._wear_down(amount, zone)
	var left := after_armor(amount, zone)
	var part := _covering(zone)
	if part < 0:
		return left
	_armor[part] = maxf(0.0, _armor[part] - amount)
	var stage := Gear.Stage.WHOLE
	if _armor[part] <= 0.0:
		stage = Gear.Stage.GONE
	elif _armor[part] <= _holds[part] * 0.5:
		stage = Gear.Stage.CRACKED
	if stage > armor_stage[part]:
		_set_armor_stage(part, stage, false)
	return left


# Hard pads on the shoulders and shins, strapped to the bones they cover.
func _strap_on(bone: String, shoulder: bool) -> void:
	var skeleton: Skeleton3D = humanoid._dst
	var at := skeleton.find_bone(bone)
	if at < 0:
		return
	var mount := BoneAttachment3D.new()
	mount.bone_name = bone
	skeleton.add_child(mount)
	var pad := MeshInstance3D.new()
	pad.mesh = _pad_mesh(shoulder)
	pad.material_override = _pad_paint()
	mount.add_child(pad)
	# Up the pad runs along the bone. Its face looks outwards on an arm and ahead on a leg.
	var rest := skeleton.get_bone_global_rest(at).basis.orthonormalized()
	var along := rest.y
	var face := (Vector3(signf(skeleton.get_bone_global_rest(at).origin.x), 0.7, 0.0) if shoulder else Vector3.BACK).slide(along).normalized()
	pad.transform = Transform3D(rest.inverse() * Basis(along.cross(face), along, face), Vector3.ZERO)


static func _pad_paint() -> StandardMaterial3D:
	if not _pads.has("paint"):
		_pads["paint"] = Kit.painted()
	return _pads["paint"]


static func _pad_mesh(shoulder: bool) -> Mesh:
	if _pads.has(shoulder):
		return _pads[shoulder]
	var kit := Kit.new()
	kit.ground_shade = false
	if shoulder:
		# Three plates that overlap down the arm like shingles.
		for i in 3:
			var wide := 0.15 - i * 0.012
			kit.box(Vector3(0, 0.015 + i * 0.062, 0.066 - i * 0.004), Vector3(wide, 0.082, 0.036), PAD_FACE if i != 1 else PAD_FACE.lightened(0.08), Basis(Vector3.RIGHT, 0.14), 0.012)
			for side: float in [-1.0, 1.0]:
				kit.box(Vector3(side * wide * 0.52, 0.015 + i * 0.062, 0.038), Vector3(0.03, 0.078, 0.06), PAD_INK, Basis(Vector3.UP, side * 0.35), 0.0)
		kit.box(Vector3(0, 0.077, 0.084), Vector3(0.10, 0.022, 0.012), PAD_STRIPE, Basis(Vector3.RIGHT, 0.14), 0.0)
	else:
		# A knee cup, a ridged shin plate and two straps.
		kit.box(Vector3(0, 0.0, 0.074), Vector3(0.115, 0.12, 0.045), PAD_FACE.lightened(0.08), Basis.IDENTITY, 0.02)
		kit.box(Vector3(0, 0.19, 0.062), Vector3(0.105, 0.25, 0.036), PAD_FACE, Basis.IDENTITY, 0.015)
		kit.box(Vector3(0, 0.19, 0.084), Vector3(0.03, 0.22, 0.014), PAD_INK, Basis.IDENTITY, 0.0)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.058, 0.17, 0.03), Vector3(0.022, 0.28, 0.07), PAD_INK, Basis(Vector3.UP, side * 0.3), 0.0)
		kit.box(Vector3(0, 0.012, 0.1), Vector3(0.07, 0.02, 0.01), PAD_STRIPE, Basis.IDENTITY, 0.0)
	var holder := Node3D.new()
	_pads[shoulder] = kit.commit(holder, null)["main"].mesh
	holder.free()
	return _pads[shoulder]


func _in_open_world() -> bool:
	return variant != Variants.PLAIN or super._in_open_world()


func rallied() -> bool:
	return _rally_left > 0.0


func hear_howl(by: Node3D) -> void:
	super.hear_howl(by)
	for other in get_tree().get_nodes_in_group("zombies"):
		if other != self and other.variant == Variants.HOWLER and other._howl_left > 0.0 and other.global_position.distance_to(global_position) <= RALLY_RANGE:
			_rally_left = RALLY_TIME
			return


func _physics_process(delta: float) -> void:
	var usual := arena_speed
	if _rally_left > 0.0:
		_rally_left -= delta
		arena_speed *= RALLY_PACE
	super._physics_process(delta)
	arena_speed = usual
