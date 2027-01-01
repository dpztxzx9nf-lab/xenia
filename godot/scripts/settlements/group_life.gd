extends Node3D
## The people of one settlement, as everybody near it sees them. What each of them is about follows
## from who they are and the clock of the world, so every game shows much the same without a word
## being sent. They stay in their room: in the barn they work, sit, sleep and stand watch.
##
## It lies over the zone, so a place in here is a place in world metres.

const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Rules := preload("res://scripts/settlements/settlement_rules.gd")
const Folk := preload("res://scripts/survivors/folk_body.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")

const SPELL := 70.0
const PACE := 1.25
const HURRY := 3.6
const LYING := "LayToIdle"
const ON_BED := Vector3(-0.16, 0.13, 0)
const GUN := "bolt"
const SHOT_EVERY := Vector2(2.4, 3.6)
const MISSES := 0.25
const TALKS := 5.0
const COMES_OVER := 9.0  # Somebody who is this near the table is seen to.

const HUB := Vector3(0.75, 0, 1.0)  # The open middle that every way goes through.
const BEDS: Array[Vector3] = [Vector3(-1.3, 0, -2.8), Vector3(0.15, 0, -2.85), Vector3(1.55, 0, -2.75)]
const ROUND := Vector3(-1.4, 0, 0.5)
## [where they stand, what they look at, what they do]
const SPOTS := {
	"table": [Vector3(2.5, 0, 1.45), Vector3(2.6, 0, 9.0), ""],
	"behind": [Vector3(3.3, 0, 1.3), Vector3(2.2, 0, 9.0), "Idle_FoldArms_Loop"],
	"bench": [Vector3(4.55, 0, 1.3), Vector3(-4.0, 0, 1.3), "Sitting_Idle_Loop"],
	"wheel": [Vector3(-3.35, 0, 1.45), Vector3(-3.5, 0, 2.6), "Fixing_Kneeling"],
	"post0": [Vector3(-2.2, 0, 4.1), Vector3(-2.2, 0, 40.0), "Idle_FoldArms_Loop"],
	"post1": [Vector3(-0.2, 0, 4.1), Vector3(-0.2, 0, 40.0), "Idle_FoldArms_Loop"],
	"low": [Vector3(3.1, 0, 1.45), Vector3(2.6, 0, 9.0), "Crouch_Idle_Loop"],
}
const ON_BENCH := Vector3(4.95, 0, 1.3)


class Person extends RefCounted:
	var number := 0
	var folk := Folk.new()
	var spot := ""
	var way: Array[Vector3] = []
	var there := false
	var talks := 0.0
	var shot := 1.5
	var looks := 0.0
	var foe: Node3D
	var wary := false
	var said := 0


var index := 0
var town: Node3D  # settlements.gd
var people: Array[Person] = []
var alarm := false
var frame := Transform3D.IDENTITY
var _turn := 0.0


func setup(i: int, host: Node3D) -> void:
	index = i
	town = host
	name = "Life%d" % i
	frame = Town.frame_of(i)
	_turn = frame.basis.get_euler().y


func _ready() -> void:
	for bed: Vector3 in BEDS + [Town.GROUPS[index]["guest"]]:
		var roll := Look.raise_bedroll()
		roll.position = frame * bed
		roll.rotation.y = _turn + PI * 0.5
		add_child(roll)
	for who: int in Town.GROUPS[index]["people"]:
		var each := Person.new()
		each.number = who
		each.folk.setup(who)
		add_child(each.folk)
		each.folk.add_to_group(&"settlers")
		people.append(each)


func find(who: int) -> Person:
	for each in people:
		if each.number == who:
			return each
	return null


## Whoever of them is best placed to say something says it.
func says(what: String, who := 0) -> void:
	var by := find(who)
	if by == null or by.folk.down:
		by = null
		for each in people:
			if not each.folk.down and each.spot != "bed" and (by == null or each.folk.position.distance_to(town.here()) < by.folk.position.distance_to(town.here())):
				by = each
	if by:
		by.folk.says(what)
		by.talks = maxf(by.talks, TALKS)


func is_asleep(k: int) -> bool:
	return people[k].spot == "bed" and people[k].there


# What they do

## `downs` is who of them has been shot, and `hostile` whether they want this player gone.
func tick(delta: float, downs: Array, foes: Array, hostile: bool, wary: bool) -> void:
	alarm = not foes.is_empty()
	for k in people.size():
		var each := people[k]
		var folk := each.folk
		each.talks = maxf(0.0, each.talks - delta)
		folk.thin_out(folk.position.distance_to(town.here()))
		var hurt: bool = k < downs.size() and int(downs[k]) > 0
		if folk.down != hurt:
			if hurt:
				folk.arm("")
			folk.set_down(hurt)
			each.spot = "?"
		if hurt:
			if folk.position == Vector3.ZERO:
				folk.position = frame * (SPOTS["table"][0] as Vector3)
			folk.hold(delta, 0.0, false)
			continue
		_choose(k, each, hostile or wary)
		_go(delta, each)
		if each.there:
			_be(delta, k, each, foes, hostile or wary)


func _choose(k: int, each: Person, on_guard: bool) -> void:
	var want := _wish(k, on_guard)
	if want == each.spot:
		return
	var goal := frame * stand_of(k, want)
	var fresh := each.spot == ""
	var from := each.folk.position
	var was := each.spot
	each.there = false
	each.spot = want
	each.way.clear()
	if fresh:
		each.folk.position = goal
		each.folk.rotation.y = _turn + PI
		return
	if from.distance_to(goal) > 1.6:
		if was == "bed":
			each.way.append_array([frame * stand_of(k, was)] + _round(k, was))
		each.way.append(frame * HUB)
		each.way.append_array(_round(k, want))
	each.way.append(goal)


static func stand_of(k: int, spot: String) -> Vector3:
	return BEDS[k % BEDS.size()] + Vector3(0.15, 0, 1.4) if spot == "bed" else SPOTS[spot][0]


## The first bed is on the other side of a post.
func _round(k: int, spot: String) -> Array[Vector3]:
	return [frame * ROUND] as Array[Vector3] if spot == "bed" and k == 0 else [] as Array[Vector3]


## June keeps the table, Cole the watch and Wren what is broken.
func _wish(k: int, on_guard: bool) -> String:
	var hour: float = town.hour()
	var gun := (Town.GROUPS[index]["guns"] as Array).find(people[k].number)
	if alarm:
		return "low" if gun < 0 else "post%d" % gun
	var seen_to: bool = town.here().distance_to(Town.spot(index, "table")) < COMES_OVER
	if k == 0 and (hour < 22.0 and hour > 5.5) and seen_to:
		return "table"
	if k == 1 and on_guard:
		return "post0"
	if [hour > 22.0 or hour < 5.5, hour > 7.0 and hour < 12.0, hour > 0.5 and hour < 6.8][k % 3] and not on_guard:
		return "bed"
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([people[k].number, floori((town.clock() + k * 23.0) / SPELL)])
	var luck := dice.randf()
	match k:
		0:
			return "table" if luck < 0.7 else "bench"
		1:
			return "post0" if luck < 0.8 else "post1"
	return "wheel" if luck < 0.5 else "behind" if luck < 0.7 else "bench" if luck < 0.85 and not people[0].spot == "bench" else "wheel"


func _go(delta: float, each: Person) -> void:
	var folk := each.folk
	if each.there:
		return
	if each.talks > 0.0 and not alarm and each.way.size() > 0:
		_face(folk, town.here() - folk.position, delta)
		folk.hold(delta, 0.0, false, true, "Idle_Talking_Loop")
		return
	folk.arm("")
	while not each.way.is_empty() and _flat(each.way[0], folk.position) < 0.15:
		each.way.pop_front()
	if each.way.is_empty():
		each.there = true
		return
	var out := (each.way[0] - folk.position).slide(Vector3.UP)
	var pace := HURRY if alarm else PACE
	folk.position += out.limit_length(pace * delta)
	folk.position.y = each.way[0].y
	_face(folk, out, delta)
	folk.hold(delta, pace, false)


func _be(delta: float, k: int, each: Person, foes: Array, on_guard: bool) -> void:
	var folk := each.folk
	if each.spot.begins_with("post") and (alarm or on_guard and k == 1):
		_hold_post(delta, each, foes)
		return
	folk.arm("")
	if each.spot == "bed":
		folk.position = folk.position.lerp(frame * (BEDS[k % BEDS.size()] + ON_BED.rotated(Vector3.UP, PI * 0.5)), 1.0 - exp(-5.0 * delta))
		folk.rotation.y = lerp_angle(folk.rotation.y, _turn + PI, 1.0 - exp(-6.0 * delta))
		folk.hold(delta, 0.0, false, true, LYING, true, 0.0)
		return
	var clip: String = SPOTS[each.spot][2]
	if clip == "Sitting_Idle_Loop":
		folk.position = folk.position.lerp(frame * ON_BENCH, 1.0 - exp(-5.0 * delta))
		_face(folk, frame * (SPOTS[each.spot][1] as Vector3) - folk.position, delta)
		folk.hold(delta, 0.0, false, true, clip)
		return
	if each.talks > 0.0 or each.spot in ["table", "behind"] and town.here().distance_to(folk.position) < 5.0:
		_face(folk, town.here() - folk.position, delta)
		folk.hold(delta, 0.0, false, true, "Idle_Talking_Loop" if each.talks > 0.0 else clip)
		return
	_face(folk, frame * (SPOTS[each.spot][1] as Vector3) - folk.position, delta)
	folk.hold(delta, 0.0, clip == "Crouch_Idle_Loop", true, clip)


## At the gap with a rifle, at the infected or at a player who has a gun out. Every game sees its own
## shots. What they do to the infected is up to the rules.
func _hold_post(delta: float, each: Person, foes: Array) -> void:
	var folk := each.folk
	folk.arm(GUN)
	var eye := folk.global_position + Vector3.UP * 1.5
	each.looks -= delta
	if each.looks <= 0.0:
		each.looks = 0.4
		each.foe = Rules.in_sight(town.zone, folk.global_position, foes)
	each.shot -= delta
	var goal := to_global(frame * (SPOTS[each.spot][1] as Vector3)) + Vector3.UP * 1.0
	var at_foe: bool = is_instance_valid(each.foe) and not each.foe.dead
	if at_foe:
		goal = Rules.chest(each.foe)
	elif not alarm:
		goal = town.player.global_position + Vector3.UP * 1.2
	var out := goal - eye
	_face(folk, out, delta)
	folk.aim(delta, atan2(out.y, Vector2(out.x, out.z).length()))
	if at_foe and each.shot <= 0.0:
		each.shot = randf_range(SHOT_EVERY.x, SHOT_EVERY.y)
		folk.shoot(goal if randf() > MISSES else goal + Vector3(randf_range(-0.6, 0.6), -0.9, randf_range(-0.6, 0.6)))


func _face(folk: Node3D, out: Vector3, delta: float) -> void:
	if Vector2(out.x, out.z).length() > 0.05:
		folk.rotation.y = lerp_angle(folk.rotation.y, atan2(-out.x, -out.z), 1.0 - exp(-7.0 * delta))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# Shots at them

## The parts of a body that stop a shot, as the animation holds them: from bone, to bone, how thick.
const PARTS: Array[Array] = [
	["Head", "neck_01", 0.13], ["neck_01", "spine_02", 0.17], ["spine_02", "pelvis", 0.17],
	["upperarm_l", "lowerarm_l", 0.08], ["lowerarm_l", "hand_l", 0.08], ["upperarm_r", "lowerarm_r", 0.08], ["lowerarm_r", "hand_r", 0.08],
	["thigh_l", "calf_l", 0.11], ["calf_l", "foot_l", 0.09], ["thigh_r", "calf_r", 0.11], ["calf_r", "foot_r", 0.09],
]
const REACH := 1.5  # Nobody's body is further than this from where they stand.

## Who of them a shot from there to there went through, both in the scene, or -1.
func struck(from: Vector3, to: Vector3) -> int:
	var best := -1
	var least := INF
	for k in people.size():
		var folk := people[k].folk
		var far := through(folk, from, to) if not folk.down else INF
		if far < least:
			least = far
			best = k
	return best


## Where a shot of this player comes from by the crosshair, which in third person is not where the
## barrel is: who stands close is passed by the one line and hit by the other.
static func sight(player: Node3D, end: Vector3, from: Vector3) -> Vector3:
	var rig: Node3D = player.camera_rig
	if is_instance_valid(player.gun_post) or not is_instance_valid(rig) or not is_instance_valid(rig.camera):
		return from
	var eye: Vector3 = rig.camera.global_position
	var way := eye.direction_to(end)
	return eye + way * maxf(0.0, (player.global_position - eye).dot(way))


## How far along that shot goes into somebody's body, or INF.
static func through(folk: Folk, from: Vector3, to: Vector3) -> float:
	var least := INF
	if folk.humanoid == null:
		return least
	var mid := folk.global_position + Vector3.UP * 0.9
	if Geometry3D.get_closest_point_to_segment(mid, from, to).distance_to(mid) > REACH:
		return least
	var bones: Skeleton3D = folk.humanoid._dst
	for part in PARTS:
		var pair := Geometry3D.get_closest_points_between_segments(from, to, joint(bones, part[0]), joint(bones, part[1]))
		if pair[0].distance_to(pair[1]) < part[2]:
			least = minf(least, from.distance_to(pair[0]))
	return least


static func joint(bones: Skeleton3D, title: String) -> Vector3:
	return bones.global_transform * bones.get_bone_global_pose(bones.find_bone(title)).origin
