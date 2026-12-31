extends Node
## Carrying somebody who is down to where they can be helped up. Whoever carries has both hands full:
## they walk, and shooting, climbing or getting into anything puts the other down. The one who is
## carried bleeds at half the pace and goes where they are taken.
##
## Everybody's state says who they carry ("lf"), as it says who they help up. The dedicated server
## decides it there; on the relay the carrier's own game does. This also draws it for all of them.

const Burden := preload("res://scripts/coop/burden.gd")
const LiftPose := preload("res://scripts/coop/lift_pose.gd")
const WorldNet := preload("res://scripts/world_net.gd")

const PACE := 0.74
const PATIENCE := 1.2  # Seconds that the server has to agree.

var world: Node
var player: CharacterBody3D
var burden: Burden
var carrying := 0  # Who this player carries, or 0.

var _agreed := false
var _asked := 0.0
var _shown: Dictionary[int, Array] = {}  # Who is carried -> [the carrier's body, their body].


func setup(host: Node, who: CharacterBody3D) -> void:
	name = "Lift"
	world = host
	player = who
	process_priority = 100  # Once every body has been posed and put in its place.
	burden = Burden.new()
	burden.setup(who)
	burden.put_down.connect(put_down)
	add_child(burden)


## Who carries this one, or 0.
func carrier_of(id: int) -> int:
	if id == 0:
		return 0
	if carrying == id:
		return Net.local_id
	for other: int in world.remotes:
		if world.remotes[other].lifting() == id and not world.remotes[other].is_down():
			return other
	return 0


## The body that carries this player, or null.
func bearer() -> Node3D:
	return world.remotes.get(carrier_of(Net.local_id)) if player.dying else null


func can_lift() -> bool:
	return carrying == 0 and not player.hands_full and not player.dying and player.is_on_floor() and player.traversal == null and not is_instance_valid(player.ride_vehicle)


func lift(id: int) -> void:
	if not can_lift() or not world.remotes.has(id) or not is_instance_valid(world.remotes[id].humanoid):
		return
	var limp: Node3D = world.remotes[id].humanoid
	carrying = id
	_agreed = not Net.using_dedicated
	_asked = 0.0
	burden.take(limp, 0.0, PACE, Callable(), func(_body: Node3D) -> void: pass)
	WorldSfx.play_made(preload("res://scripts/poi_holdouts/holdout_sounds.gd").cue("lift"), player.global_position + Vector3.UP, -4.0, 20.0, 4.0)
	_tell()


func put_down() -> void:
	if carrying == 0:
		return
	carrying = 0
	burden.leave()
	_tell()


func _tell() -> void:
	if Net.using_dedicated:
		Net.send({"op": "lift", "id": carrying})


## What the server says this player carries.
func hear(id: int) -> void:
	if carrying == 0:
		return
	if id == carrying:
		_agreed = true
	elif _agreed or _asked > PATIENCE:
		carrying = 0
		burden.leave()


func _process(delta: float) -> void:
	_asked += delta
	if carrying != 0 and (not world.remotes.has(carrying) or not world.remotes[carrying].is_down()):
		put_down()  # They are up again, or gone.
	_show()
	player.carried_by = bearer()


func _show() -> void:
	var now: Dictionary[int, Array] = {}
	if carrying != 0 and is_instance_valid(player.humanoid):
		now[carrying] = [player.humanoid, world.remotes[carrying].humanoid]
	for id: int in world.remotes:
		var other: int = world.remotes[id].lifting()
		if other == 0 or now.has(other) or world.remotes[id].is_down():
			continue
		var limp: Node3D = player.humanoid if other == Net.local_id and player.dying else world.remotes[other].humanoid if world.remotes.has(other) and world.remotes[other].is_down() else null
		if is_instance_valid(limp) and is_instance_valid(world.remotes[id].humanoid):
			now[other] = [world.remotes[id].humanoid, limp]
	for id: int in _shown.keys():
		var was := _shown[id]
		if now.get(id, []) == was:
			continue
		if is_instance_valid(was[1]):
			LiftPose.take_over(was[1], false)
			was[1].show()
		_shown.erase(id)
	for id: int in now:
		if not _shown.has(id):
			_shown[id] = now[id]
			LiftPose.take_over(now[id][1], true)
		LiftPose.hold(now[id][0], now[id][1])
