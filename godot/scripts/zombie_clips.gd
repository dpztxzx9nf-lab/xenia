extends RefCounted
## Plays the clips that an infected body starts from: standing, walking, running and one way to fall.
## All bodies read the same table, made once: how the 22 bones of BONE_MAP stand 60 times a second.
## An AnimationPlayer and a skeleton of its own for each body cost more than half as much as its whole
## pose, and could not be read by several cores at once. Speaks like an AnimationPlayer.

const LIBRARY := preload("res://mockup_assets/ual/AnimationLibrary_Godot_Standard.gltf")
const CLIPS: Array[String] = ["Idle_Loop", "Walk_Loop", "Sprint_Loop", "Death01"]
const ROUND: Array[bool] = [true, true, true, false]
const RATE := 60.0

## Bone by bone, one moment after the other, turned to fit the bodies.
static var turns: Array[Quaternion] = []
## How far the hips are from where they rest, in the size of the library.
static var ways: Array[Vector3] = []
## How high they rest there.
static var hips_rest := 0.0
static var _bones := 0
static var _first := PackedInt32Array()  # Where each clip begins, in moments.
static var _moments := PackedInt32Array()  # How many steps it has.
static var _long := PackedFloat32Array()

var speed_scale := 1.0
var active := true
var current_animation_position := 0.0
var current_animation_length := 0.0
## What to read for now: two moments, where their bones begin in the table, and how far it is from the first to the second.
var from := 0
var to := 0
var part := 0.0
## Clips it is still on the way out of.
var fading: Array[Fading] = []
var _clip := -1
var _ended := false
var _fresh := false  # The first frame shows where a clip begins.


class Fading:
	var clip := 0
	var at := 0.0
	var left := 1.0
	var lasts := 0.2
	var from := 0
	var to := 0
	var part := 0.0
	var share := 0.0  # Of it and all that is mixed before it.


## `sources` are its bones and `rests` how those of the bodies rest, in the order of BONE_MAP.
static func learn(sources: Array, rests: Array[Quaternion]) -> void:
	if not turns.is_empty():
		return
	var library := LIBRARY.instantiate()
	var rig := library.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player := library.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var bones := PackedInt32Array()
	var fit: Array[Quaternion] = []
	for i in sources.size():
		bones.append(rig.find_bone(sources[i]))
		fit.append(rig.get_bone_global_rest(bones[i]).basis.get_rotation_quaternion().inverse() * rests[i])
	_bones = bones.size()
	var hips := rig.get_bone_global_rest(bones[0]).origin
	hips_rest = hips.y
	# Only what turns these or moves the hips. The rest of it is fingers.
	var turn := {}
	for bone in bones:
		while bone >= 0:
			turn[bone] = true
			bone = rig.get_bone_parent(bone)
	var way := {}
	var above := bones[0]
	while above >= 0:
		way[above] = true
		above = rig.get_bone_parent(above)
	for c in CLIPS.size():
		var clip := player.get_animation(CLIPS[c]).duplicate() as Animation
		clip.loop_mode = Animation.LOOP_LINEAR if ROUND[c] else Animation.LOOP_NONE
		var tracks: Array[Vector2i] = []
		for track in clip.get_track_count():
			var bone := rig.find_bone(String(clip.track_get_path(track).get_concatenated_subnames()))
			var kind := clip.track_get_type(track)
			if kind == Animation.TYPE_ROTATION_3D and turn.has(bone) or kind == Animation.TYPE_POSITION_3D and way.has(bone):
				tracks.append(Vector2i(track, bone))
		rig.reset_bone_poses()
		var steps := maxi(roundi(clip.length * RATE), 1)
		_first.append(ways.size())
		_moments.append(steps)
		_long.append(clip.length)
		for k in steps + 1:
			var at := clip.length * k / steps
			for track in tracks:
				if clip.track_get_type(track.x) == Animation.TYPE_ROTATION_3D:
					rig.set_bone_pose_rotation(track.y, clip.rotation_track_interpolate(track.x, at))
				else:
					rig.set_bone_pose_position(track.y, clip.position_track_interpolate(track.x, at))
			for i in _bones:
				turns.append((_stands(rig, bones[i]).basis.get_rotation_quaternion() * fit[i]).normalized())
			ways.append(_stands(rig, bones[0]).origin - hips)
	library.free()


# The skeleton itself does not keep count while it is in no tree.
static func _stands(rig: Skeleton3D, bone: int) -> Transform3D:
	var at := rig.get_bone_pose(bone)
	while rig.get_bone_parent(bone) >= 0:
		bone = rig.get_bone_parent(bone)
		at = rig.get_bone_pose(bone) * at
	return at


func is_playing() -> bool:
	return _clip >= 0 and not _ended


static func length_of(clip: String) -> float:
	return _long[CLIPS.find(clip)]


func play(clip: String, blend := 0.0) -> void:
	var next := CLIPS.find(clip)
	if next == _clip and not _ended:
		return
	if _clip >= 0 and blend > 0.0:
		var old := Fading.new()
		old.clip = _clip
		old.at = current_animation_position
		old.lasts = blend
		for other in fading:
			old.left -= other.left
		fading.append(old)
	_clip = next
	_ended = false
	_fresh = true
	current_animation_position = 0.0
	current_animation_length = _long[next]
	_look()


func seek(at: float) -> void:
	current_animation_position = at
	_fresh = false
	_look()


func advance(delta: float) -> void:
	if _clip < 0 or not active:
		return
	var by := delta * speed_scale
	if not _ended:
		var at := current_animation_position + (0.0 if _fresh else by)
		_fresh = false
		if ROUND[_clip]:
			at = fposmod(at, current_animation_length)
		elif at >= current_animation_length:
			at = current_animation_length
			_ended = true
			fading.clear()
		current_animation_position = maxf(at, 0.0)
	_look()
	if fading.is_empty():
		return
	for i in range(fading.size() - 1, -1, -1):
		var old := fading[i]
		old.left -= absf(by) / old.lasts
		if old.left <= 0.0:
			fading.remove_at(i)
			continue
		var long := _long[old.clip]
		old.at = fposmod(old.at + by, long) if ROUND[old.clip] else clampf(old.at + by, 0.0, long)
		var spot := old.at / long * _moments[old.clip]
		var step := mini(int(spot), _moments[old.clip] - 1)
		old.from = _first[old.clip] + step
		old.to = old.from + 1
		old.part = spot - step
	# What is not on its way out is all the newest clip's.
	var mixed := 1.0
	for old in fading:
		mixed -= old.left
	for old in fading:
		mixed += old.left
		old.share = old.left / mixed


func _look() -> void:
	var spot := current_animation_position / current_animation_length * _moments[_clip]
	var step := mini(int(spot), _moments[_clip] - 1)
	from = _first[_clip] + step
	to = from + 1
	part = spot - step


## How a bone stands, with what is left of the clips before.
func fade(bone: int, turn: Quaternion) -> Quaternion:
	for old in fading:
		turn = turn.slerp(turns[old.from * _bones + bone].slerp(turns[old.to * _bones + bone], old.part), old.share)
	return turn


func way() -> Vector3:
	var now := ways[from].lerp(ways[to], part)
	for old in fading:
		now = now.lerp(ways[old.from].lerp(ways[old.to], old.part), old.share)
	return now
