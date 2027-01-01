extends Node3D
## Rope work on the outside of the two-storey buildings. Every steel ring on a parapet has a
## bracket over the edge, and from it a player can rope down the wall, or up it from below.
##
## While it has hold of a player (`player.traversal`) it moves them itself, once a physics step,
## as a ladder does. Forward and back go up and down, left and right swing, sprint hurries and
## jump lets go. At the top they step over the parapet. Beside an upper window the same key
## kicks in the glass, and then climbs through.
##
## Places are kept in the building's own space, so a move of the world's origin changes nothing.

const Aim := preload("res://scripts/aim_use.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")

const Climb := preload("res://scripts/anim_climb.gd")
const GROUP := &"rappels"
const RINGS: Array[float] = [-3.2, 3.2]  # Where multi_story_building.gd bolts them on.
const HALF := Building.DEEP * 0.5
const STAND_OFF := 0.56
const REACH := 1.5
const UP_SPEED := 2.4
const DOWN_SPEED := 4.0
const FAST := 1.5
const SWING := 1.25
const SWING_SPEED := 2.2
const SETTLE_TIME := 0.25
const OVER_TIME := 0.8
const WINDOW_TIME := 0.75
const WINDOW_SIDE := 0.95
const DUCK := 0.65
const MOVED_BY_OTHERS := 1.5
const HANDS := 1.45
const PUSH_OFF := Vector3(0, 1.5, 4.0)
const SOUND_EVERY := 0.9  # Metres.

enum Phase { IDLE, SETTLE, HANG, PATH }
enum End { NONE, ROOF, WINDOW, GROUND, LET_GO, LOST }

var anchors: Array[Dictionary] = []  # {building, x, side}
var phase := Phase.IDLE
var last_end := End.NONE
var climbed := 0.0
var swing := 0.0
var rope: MeshInstance3D
var tail: MeshInstance3D
var _friends := {}  # The ropes of others: [anchor, rope, tail, lowest point] by who it is.

var _world: Node
var _player: CharacterBody3D
var _anchor: Dictionary = {}
var _low := 0.0
var _from := Vector3.ZERO
var _part := 0.0
var _path: Array[Vector3] = []
var _path_time := 1.0
var _path_end := End.NONE  # NONE leads back onto the rope.
var _left_at := Vector3.ZERO
var _heard_at := 0.0


func setup(world: Node, buildings: Array) -> void:
	name = "RappelController"
	add_to_group(GROUP)
	_world = world
	process_priority = 20  # Before the climber's body is posed.
	var weave := _nylon()
	rope = _strand(weave)
	tail = _strand(weave.duplicate())
	var arm := Boot.matte(Parts.STEEL)
	var eye := Boot.matte(Parts.ORANGE)
	for building: Building in buildings:
		for side: float in [1.0, -1.0]:
			for x in RINGS:
				var anchor := {"building": building, "x": x, "side": side}
				anchors.append(anchor)
				var tip := tip_of(anchor)
				Parts.box(building, Vector3(x, tip.y, side * (HALF + STAND_OFF * 0.5)), Vector3(0.07, 0.07, STAND_OFF + 0.1), arm)
				Parts.box(building, tip, Vector3(0.12, 0.14, 0.08), eye)
	set_process(false)


## Orange and black kernmantle, woven once and repeated down its length.
static func _nylon() -> StandardMaterial3D:
	var weave := Image.create_empty(8, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		for x in 8:
			weave.set_pixel(x, y, Parts.INK if (x + y) % 8 < 2 else Parts.ORANGE)
	var coat := Boot.matte(Color.WHITE)
	coat.albedo_texture = ImageTexture.create_from_image(weave)
	coat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return coat


func _strand(coat: StandardMaterial3D) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.019
	tube.bottom_radius = 0.019
	tube.height = 1.0
	tube.radial_segments = 8
	tube.rings = 1
	shown.mesh = tube
	shown.material_override = coat
	shown.visible = false
	add_child(shown)
	return shown


# Places, all in the building's own space

## Where the rope hangs from.
static func tip_of(anchor: Dictionary) -> Vector3:
	return Vector3(anchor["x"], roof_y() + Building.PARAPET + 0.08, anchor["side"] * (HALF + STAND_OFF))


static func roof_y() -> float:
	return Building.STOREY * 2.0 + Building.FLOOR


static func top_y() -> float:
	return roof_y() + Building.PARAPET - 0.55  # The hands are at the bracket by then.


static func roof_spot(anchor: Dictionary) -> Vector3:
	return Vector3(anchor["x"], roof_y(), anchor["side"] * (HALF - 0.85))


static func _on_rope(anchor: Dictionary, height: float, off := 0.0) -> Vector3:
	return Vector3(anchor["x"] + off, height, anchor["side"] * (HALF + STAND_OFF))


## The anchor whose rope this player could take, from the roof beside it or from the ground
## under it, or {}.
func in_reach(player: Node3D) -> Dictionary:
	var best := {}
	var gap := REACH
	for anchor in anchors:
		if not is_instance_valid(anchor["building"]):
			continue
		var building: Node3D = anchor["building"]
		if building.global_position.distance_squared_to(player.global_position) > 400.0:
			continue
		var spot := building.to_local(player.global_position)
		var goal := roof_spot(anchor) if spot.y > roof_y() - 0.5 else _on_rope(anchor, spot.y)
		if spot.y > roof_y() - 0.5 and absf(spot.y - goal.y) > 0.8 or spot.y < -1.5 or spot.y > 1.2 and spot.y < roof_y() - 0.5:
			continue
		var far := Vector2(spot.x - goal.x, spot.z - goal.z).length()
		if far < gap:
			gap = far
			best = anchor
	return best


## The ropes that this player could take, by the bracket or by the line that they hang on.
func weigh(look: Aim, player: Node3D) -> void:
	for anchor in anchors:
		var building: Node3D = anchor["building"] if is_instance_valid(anchor["building"]) else null
		if building == null or building.global_position.distance_squared_to(player.global_position) > 400.0:
			continue
		var height := building.to_local(player.global_position).y
		if height > roof_y() - 0.5 and absf(height - roof_y()) > 0.8 or height < -1.5 or height > 1.2 and height < roof_y() - 0.5:
			continue
		var tip := tip_of(anchor)
		var near := minf(anchor["side"] * HALF, tip.z)
		look.area(anchor, building.global_transform, AABB(Vector3(tip.x - 0.3, 0.0, near - 0.1), Vector3(0.6, tip.y + 0.15, STAND_OFF + 0.2)), Aim.REACH, building)


func holds(player: Node3D) -> bool:
	return phase != Phase.IDLE and player == _player and player.traversal == self


func attach(player: CharacterBody3D, anchor: Dictionary) -> bool:
	if anchor.is_empty() or phase != Phase.IDLE or not player.hold_to(self):
		return false
	_player = player
	_anchor = anchor
	_part = 0.0
	swing = 0.0
	last_end = End.NONE
	var building: Node3D = anchor["building"]
	_from = building.to_local(player.global_position)
	_low = _floor_y(_on_rope(anchor, 1.5), 4.0, 0.0)
	if _from.y > roof_y() - 0.5:
		climbed = top_y()
		var over := roof_y() + Building.PARAPET + 0.12
		var out := _on_rope(anchor, over)
		_follow([_from, Vector3(_from.x, over, _from.z), out, _on_rope(anchor, climbed)], OVER_TIME, End.NONE)
	else:
		climbed = maxf(_from.y, _low)
		phase = Phase.SETTLE
	_heard_at = climbed
	_left_at = player.global_position - building.global_position
	_show_rope()
	set_process(true)
	Parts.play("rope", building.to_global(tip_of(anchor)))
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, player.global_position, 8.0, self)
	return true


## The floor under a place, or `otherwise` where there is none within `deep` metres.
func _floor_y(from: Vector3, deep: float, otherwise: float) -> float:
	var building: Node3D = _anchor["building"]
	var ray := PhysicsRayQueryParameters3D.create(building.to_global(from), building.to_global(from + Vector3.DOWN * deep), 1, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return building.to_local(hit["position"]).y if not hit.is_empty() else otherwise


# Every physics step, from the player

## Move whoever is held. Returns the way they face.
func carry(delta: float) -> Vector3:
	var building: Node3D = _anchor["building"]
	var facing := building.global_basis * Vector3(0, 0, -float(_anchor["side"]))
	# A server's correction, a fast travel or a respawn: they are no longer here.
	if (_player.global_position - building.global_position).distance_to(_left_at) > MOVED_BY_OTHERS:
		_finish(Vector3.ZERO, End.LOST)
		return facing
	var before := _player.global_position
	var free: bool = not _player.chat_controls_locked and not _player.overlay_locked
	if free and phase != Phase.PATH and Input.is_action_just_pressed("jump") and not _player._modal_held_actions.has(&"jump"):
		var push := PUSH_OFF
		push.z *= float(_anchor["side"])
		WorldSfx.play_jump(before)
		_finish(building.global_basis * push, End.LET_GO)
		return facing
	match phase:
		Phase.SETTLE:
			_part = minf(_part + delta / SETTLE_TIME, 1.0)
			_put(_from.lerp(_on_rope(_anchor, climbed), smoothstep(0.0, 1.0, _part)))
			if _part >= 1.0:
				phase = Phase.HANG
		Phase.HANG:
			_hang(delta, Input.get_axis("move_back", "move_forward") if free else 0.0, Input.get_axis("move_left", "move_right") if free else 0.0)
		Phase.PATH:
			_walk_path(delta)
	if phase != Phase.IDLE:
		_player.velocity = (_player.global_position - before) / maxf(delta, 0.0001)
		_left_at = _player.global_position - building.global_position
	return facing


func _put(spot: Vector3) -> void:
	_player.global_position = (_anchor["building"] as Node3D).to_global(spot)


func _hang(delta: float, push: float, across: float) -> void:
	if absf(push) > 0.1:
		var speed := push * (UP_SPEED if push > 0.0 else DOWN_SPEED)
		climbed += speed * (FAST if Input.is_action_pressed("sprint") else 1.0) * delta
	# Facing the wall, right is +x on the front and -x on the back.
	swing = move_toward(swing, across * SWING * float(_anchor["side"]), SWING_SPEED * delta)
	if climbed >= top_y() and push > 0.1:
		climbed = top_y()
		var over := roof_y() + Building.PARAPET + 0.12
		var here := _on_rope(_anchor, climbed, swing)
		_follow([here, _on_rope(_anchor, over), Vector3(_anchor["x"], over, roof_spot(_anchor).z), roof_spot(_anchor) + Vector3.UP * 0.03], OVER_TIME, End.ROOF)
		return
	climbed = minf(climbed, top_y())
	if climbed <= _low:
		climbed = _low
		_put(_on_rope(_anchor, climbed, swing) + Vector3.UP * 0.03)
		if push < -0.1:
			_finish(Vector3.ZERO, End.GROUND)
		return
	_put(_on_rope(_anchor, climbed, swing))
	if absf(climbed - _heard_at) > SOUND_EVERY:
		_heard_at = climbed
		Parts.play("rope", _player.global_position)


## Along four places: up, across and down.
func _follow(spots: Array[Vector3], seconds: float, end: End) -> void:
	_path = spots
	_path_time = seconds
	_path_end = end
	_part = 0.0
	phase = Phase.PATH


func _walk_path(delta: float) -> void:
	_part = minf(_part + delta / _path_time, 1.0)
	if _part < 0.25:
		_put(_path[0].lerp(_path[1], _part / 0.25))
	elif _part < 0.75:
		_put(_path[1].lerp(_path[2], (_part - 0.25) / 0.5))
	else:
		_put(_path[2].lerp(_path[3], (_part - 0.75) / 0.25))
	if _path_end == End.WINDOW and is_instance_valid(_player.camera_rig):
		# Head down, under the lintel. player.gd puts this back as soon as it walks again.
		_player.camera_rig.set_move_tech(DUCK * sin(PI * _part), 0.0)
	if _part < 1.0:
		return
	if _path_end == End.NONE:
		phase = Phase.HANG
	else:
		_finish(Vector3.ZERO, _path_end)


func _finish(push: Vector3, how: End) -> void:
	phase = Phase.IDLE
	last_end = how
	rope.visible = false
	tail.visible = false
	set_process(false)
	if _player and _player.traversal == self:
		_player.let_go(push)
	_player = null


# Windows

## The upper window the climber hangs beside, or null.
func window() -> Pane:
	if phase != Phase.HANG:
		return null
	var here := _on_rope(_anchor, climbed, swing)
	for pane: Pane in (_anchor["building"] as Building).panes:
		var at := pane.position
		if at.y > Building.STOREY and at.z * float(_anchor["side"]) > HALF - 0.3 \
				and absf(at.x - here.x) < WINDOW_SIDE and here.y > at.y - 1.2 and here.y < at.y + 0.5:
			return pane
	return null


## What the key does here, or "".
func offer() -> String:
	var pane := window()
	if pane == null:
		return ""
	return "Climb Through Window" if pane.broken else "Kick Window In"


## Kick the glass in, or climb through where it was.
func use() -> bool:
	var pane := window()
	if pane == null:
		return false
	var building: Node3D = _anchor["building"]
	var inward := building.global_basis * Vector3(0, 0, -float(_anchor["side"]))
	if not pane.broken:
		var at := pane.aim_center()
		pane.strike(at, inward, 5.0, &"melee")  # The interiors see to the shards and the sound.
		return true
	var lands := _inside(pane)
	if not lands.is_finite():
		return false
	var side := float(_anchor["side"])
	var sill := pane.position.y - 0.1
	_follow([_on_rope(_anchor, climbed, swing), Vector3(lands.x, sill, side * (HALF + 0.42)), Vector3(lands.x, sill, side * (HALF - 0.42)), lands], WINDOW_TIME, End.WINDOW)
	return true


## A clear place to stand behind a window, or INF: furniture, a stairwell or fresh planks may be
## in the way.
func _inside(pane: Pane) -> Vector3:
	var building: Node3D = _anchor["building"]
	var side := float(_anchor["side"])
	var space := get_world_3d().direct_space_state
	var stand := CapsuleShape3D.new()
	stand.radius = 0.28
	stand.height = 1.7
	var level := Building.STOREY + Building.FLOOR
	for off: float in [0.0, 0.3, -0.3, 0.5, -0.5]:
		var x := pane.position.x + off
		var chest := pane.position.y + 0.65
		var through := PhysicsRayQueryParameters3D.create(building.to_global(Vector3(x, chest, side * (HALF + 0.5))), building.to_global(Vector3(x, chest, side * (HALF - 0.9))), 1, [_player.get_rid()])
		if not space.intersect_ray(through).is_empty():
			continue
		var y := _floor_y(Vector3(x, chest, side * (HALF - 0.9)), 2.2, -INF)
		if absf(y - level) > 0.3:
			continue
		var spot := Vector3(x, y + 0.03, side * (HALF - 0.9))
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = stand
		room.collision_mask = 1
		room.exclude = [_player.get_rid()]
		room.transform = Transform3D(Basis.IDENTITY, building.to_global(spot + Vector3.UP * 0.92))
		if space.intersect_shape(room, 1).is_empty():
			return spot
	return Vector3.INF


# The rope, and the climber's own hands and feet

func footed() -> bool:
	return true


func _process(_delta: float) -> void:
	if not is_instance_valid(_player) or _player.traversal != self or not is_instance_valid(_anchor["building"]):
		# They went down, or something else took them.
		phase = Phase.IDLE
		_player = null
		rope.visible = false
		tail.visible = false
		set_process(false)
		return
	_show_rope()
	if phase == Phase.PATH or _player.humanoid == null:
		return
	# Where the body is drawn, which is between two steps of the physics.
	var at := (_anchor["building"] as Node3D).to_local(_player.get_global_transform_interpolated().origin).y
	_player.humanoid.hold_on("rope", fposmod(at * Climb.ROPE_CLIMB, 1.0))


## What other players' games need to show the same hold.
func net_pose() -> Dictionary:
	return {"mt": "rope", "mw": 1.0, "mp": snappedf(fposmod(climbed * Climb.ROPE_CLIMB, 1.0), 0.01)} if phase == Phase.HANG else {}


## Where the climber has hold of the rope, between them and the wall.
func _hands() -> Vector3:
	var building: Node3D = _anchor["building"]
	return building.to_local(_player.global_position) + Vector3(0, HANDS, -float(_anchor["side"]) * 0.26)


## Taut from the bracket to the hands, and hanging free from there to the ground.
func _show_rope() -> void:
	var building: Node3D = _anchor["building"]
	var hands := building.to_global(_hands())
	var foot := _hands()
	foot.y = minf(_low + 0.02, foot.y - 0.05)
	_stretch(rope, building.to_global(tip_of(_anchor)), hands)
	_stretch(tail, hands, building.to_global(foot))


## The rope of somebody who plays elsewhere. Their game says only that they are on one, and every
## game has the same brackets. `friend` is drawn there already.
func show_friend(friend: Node3D) -> void:
	var held: Array = _friends.get(friend.get_instance_id(), [])
	if held.is_empty() or not is_instance_valid(held[0]["building"]):
		drop_friend(friend)
		var anchor := _anchor_over(friend.global_position)
		if anchor.is_empty():
			return
		var weave := _nylon()
		held = [anchor, _strand(weave), _strand(weave.duplicate()), 0.0]
		for strand: Node3D in [held[1], held[2]]:
			strand.reparent(friend)  # It goes when they do.
			strand.top_level = true
		var under: Vector3 = anchor["building"].to_global(_on_rope(anchor, 1.5))
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(under, under + Vector3.DOWN * 4.0, 1))
		if not hit.is_empty():
			held[3] = anchor["building"].to_local(hit["position"]).y
		_friends[friend.get_instance_id()] = held
	var building: Node3D = held[0]["building"]
	var hands := building.to_local(friend.global_position) + Vector3(0, HANDS, -float(held[0]["side"]) * 0.26)
	_stretch(held[1], building.to_global(tip_of(held[0])), building.to_global(hands))
	_stretch(held[2], building.to_global(hands), building.to_global(Vector3(hands.x, minf(held[3] + 0.02, hands.y - 0.05), hands.z)))


func drop_friend(friend: Node3D) -> void:
	var held: Array = _friends.get(friend.get_instance_id(), [])
	_friends.erase(friend.get_instance_id())
	for strand: Variant in held.slice(1, 3):
		if is_instance_valid(strand):
			strand.queue_free()


func _anchor_over(at: Vector3) -> Dictionary:
	for anchor in anchors:
		if not is_instance_valid(anchor["building"]):
			continue
		var spot: Vector3 = anchor["building"].to_local(at)
		if absf(spot.x - anchor["x"]) < SWING + 0.3 and absf(spot.z - anchor["side"] * (HALF + STAND_OFF)) < 0.6 and spot.y > -2.0 and spot.y < roof_y() + 1.0:
			return anchor
	return {}


static func _stretch(strand: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var line := to - from
	var long := line.length()
	strand.visible = long > 0.02
	if not strand.visible:
		return
	var up := line / long
	var right := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	strand.global_transform = Transform3D(Basis(right, up * long, right.cross(up)), (from + to) * 0.5)
	(strand.material_override as StandardMaterial3D).uv1_scale = Vector3(1.0, long * 6.0, 1.0)
