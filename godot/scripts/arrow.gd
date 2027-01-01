extends "res://scripts/crossbow_bolt.gd"

## An arrow from the bow. It flies like a crossbow bolt, slower the less the bow was drawn. It stays
## where it went in, a body included, and whoever shot it can pull it out and shoot it again.

const SHAFT := Vector3(0.690, 0.060, 0.0)  # Middle of the arrow in the bow's own space.
const SHAFT_HALF := 0.393
const SLOW := 24.0  # Metres a second from a bow that is barely drawn,
const FAST := 62.0  # and from one at full draw.
const KEPT := 24  # So many wait to be picked up. The oldest goes first.
const KEPT_FOR := 300.0
const FRIENDS_FOR := 20.0
const IN_BODY := 0.20  # How deep the point goes into a body.

## The arrows that this player can get back.
static var lying: Array[Node3D] = []

var _mine := false
var _held := false  # By a body. What is freed counts as null, so it needs saying.
var _bones: Skeleton3D
var _bone := -1
var _on: Node3D
var _hold := Transform3D.IDENTITY


func _init() -> void:
	kind = "bow"
	middle = SHAFT
	half = SHAFT_HALF


func _paint() -> Material:
	return load("res://scripts/rifle_mockup.gd").material_for("bow")


func _shape() -> Mesh:
	return load("res://mockup_assets/weapons/bow_round.res")


## `drawn` is how far the bow was drawn, from 0 to 1.
func loose(drawn: float) -> void:
	speed = lerpf(SLOW, FAST, drawn)
	power = lerpf(0.30, 1.0, drawn)


func launch(shooter: CharacterBody3D, from: Vector3, dir: Vector3, tip: Vector3, reach: float) -> void:
	_mine = true
	super(shooter, from, dir, tip, reach)


func _process(_delta: float) -> void:
	if not _held:
		return
	if is_instance_valid(_bones) and _bones.is_inside_tree():
		global_transform = (_bones.global_transform * _bones.get_bone_global_pose(_bone) * _hold).orthonormalized()
	elif is_instance_valid(_on) and _on.is_inside_tree() and _bone < 0:
		global_transform = (_on.global_transform * _hold).orthonormalized()
	else:
		_drop()


## What it was in is gone, so it lies on the ground below.
func _drop() -> void:
	_held = false
	_on = null
	_bones = null
	for i in 2:  # Until then the ray would still meet the body that has just gone.
		await get_tree().physics_frame
	var down := -_up
	var ray := PhysicsRayQueryParameters3D.create(global_position - down * 0.6, global_position + down * 6.0, 1)
	var ground := get_world_3d().direct_space_state.intersect_ray(ray)
	if ground.is_empty():
		queue_free()
		return
	var normal: Vector3 = ground["normal"]
	var along := global_basis.x.slide(normal)
	along = along.normalized() if along.length() > 0.01 else normal.cross(Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(along, normal, along.cross(normal)), ground["position"] + normal * 0.012)


func _land(hit: Dictionary, dir: Vector3) -> void:
	set_physics_process(false)
	_aside = Vector3.ZERO
	var target := hit.get("target") as Node3D
	_draw_at(hit["position"] - dir * (half - (SINK if target == null else IN_BODY)), dir)
	_streak.hide()
	if target:
		_hold_on(target, hit["position"])
	elif not hit.get("sticks", false):
		queue_free()
		return
	_stay()


func _stay() -> void:
	if _mine:
		lying = lying.filter(is_instance_valid)
		lying.append(self)
		if lying.size() > KEPT:
			(lying.pop_front() as Node3D).queue_free()
	get_tree().create_timer(KEPT_FOR if _mine else FRIENDS_FOR, false).timeout.connect(queue_free)


## It goes where the nearest bone goes.
func _hold_on(target: Node3D, at: Vector3) -> void:
	_held = true
	_on = target
	_hold = target.global_transform.affine_inverse() * global_transform
	var found := target.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var bones := found[0] as Skeleton3D
	var least := INF
	for i in bones.get_bone_count():
		var apart := (bones.global_transform * bones.get_bone_global_pose(i).origin).distance_squared_to(at)
		if apart < least:
			least = apart
			_bone = i
	if _bone >= 0:
		_bones = bones
		_hold = (bones.global_transform * bones.get_bone_global_pose(_bone)).affine_inverse() * global_transform


## Pulled out by the player, who can shoot it again.
func pull(player: CharacterBody3D) -> void:
	lying.erase(self)
	player.add_rounds("bow", 1)
	queue_free()
