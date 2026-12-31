extends RefCounted
## What the use key is for: the thing that the crosshair is on. One of these is a look through the
## candidates of one system, and the best of them is what was meant. A thing counts when the crosshair
## rests on it, when its aimed spot is within an arm's reach of the player from any side, and when no
## wall is in between. Where the player stands makes no other difference.
##
##     var look := Aim.new(player)
##     for crate in crates:
##         look.thing(crate, crate)
##     return look.take()
##
## Several systems may each find something. choose() asks them all and gives the key to whichever has
## its thing nearest along the line of sight.

const REACH := 2.4  # Metres from the middle of the body to the spot that is aimed at.
const SMALLEST := 0.17  # Nothing is a smaller target than this, from its middle to its side.
const HELP := 0.07  # So far beside a thing still counts, if the crosshair is on nothing else.
const PAD_HELP := 0.12  # And so much more with a controller.
const KEPT_HELP := 0.04  # What has the key already does not lose it to a shake of the hand,
const HELD_HELP := 0.3  # and even less while the key is held.
const SURROUNDS := 1.0  # Half the length across, in metres. Anything smaller is held up to the face, not stood in.
const UNDERFOOT := 0.75  # Metres on the level. What lies this near takes no more than a look down.
const SHOULDER := 0.8  # Metres that the line of sight may pass by it then, in third person.
const LOOKS_DOWN := -0.5
const BURIED := 0.3  # A thing may be this deep in whatever it is fixed to.
const BESIDE := 100.0  # Added to the score of what is only nearly under the crosshair,
const WITHIN := 50.0  # and of what the player stands in,
const SPENT := 300.0  # and of what only has to say that it is used up.
const LISTED := 1500  # Milliseconds that the parts of a thing are remembered.
const PARTS := &"aim_parts"

## Only what is better than this is found just now: the score of whoever has the key so far.
static var bar := INF
## The look that found what the last system asked for the key with, or null if it did not aim.
static var claimed: RefCounted = null
## The look that has the key, or null.
static var winner: RefCounted = null
## The score of the best thing that is no vehicle. Vehicles hear the key by themselves.
static var rival := INF
## The vehicle that the key gets the player into, or null.
static var ride: Node3D = null
static var _kept := Vector3.INF
static var _settled := -9

var later := 0.0  # Goes on the score of what is offered from now on. SPENT lets anything of use go first.
var exact := false  # What is offered from now on needs the crosshair on it. Standing close is not enough.
var best: Variant = null
var score := INF  # Metres along the line of sight, and more for what is large. Less is better.
var spot := Vector3.INF  # Where on it the crosshair rests, in the scene.
var frame := Transform3D.IDENTITY  # The box of the best, in the scene.
var box := AABB()
var node: Node3D = null
var lit := true  # Whether aim_glow.gd lights the best. Open water is no thing to light.

var _player: CharacterBody3D
var _from := Vector3.ZERO
var _ahead := Vector3.FORWARD
var _start := 0.0
static var _seen: Array = []  # The view of this frame.
var _eye := Vector3.ZERO
var _over_shoulder := false
var _help := HELP
var _held := false
var _works := false


func _init(player: CharacterBody3D) -> void:
	_player = player
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	# Dozens ask in one frame, and all of them from the same view.
	var now := Engine.get_process_frames()
	if _seen.is_empty() or _seen[0] != now or _seen[1] != player.get_instance_id():
		_seen = [now, player.get_instance_id()] + _view_of(player)
	if _seen.size() < 8:
		return
	_works = true
	_from = _seen[2]
	_ahead = _seen[3]
	_eye = _seen[4]
	_over_shoulder = _seen[5]
	_start = _seen[6]
	_help += _seen[7]
	_held = Input.is_action_pressed("interact")


## [camera, way it looks, eyes of the player, whether it looks over the shoulder, how far along the player is, extra help], or [].
static func _view_of(player: CharacterBody3D) -> Array:
	var camera := player.get_viewport().get_camera_3d()
	if camera == null:
		return []
	var from := camera.global_position
	var ahead := -camera.global_basis.z.normalized()
	var rig: Variant = player.get("camera_rig")
	var eye: Vector3 = rig._eye_point() if is_instance_valid(rig) else player.global_position + Vector3.UP * 1.55
	var shoulder: bool = is_instance_valid(rig) and not rig.in_eye_view()
	# What stands between the camera and the player is not in front of them.
	var start := maxf(0.0, (eye - from).dot(ahead) - 0.2) if shoulder else 0.0
	return [from, ahead, eye, shoulder, start, PAD_HELP if Controller.in_hand() else 0.0]


# The candidates

## Something with a body or a look of its own.
func thing(what: Variant, on: Node3D, reach := REACH) -> void:
	if not _works or not is_instance_valid(on) or on.global_position.distance_squared_to(_eye) > 400.0:
		return
	var shape := outline(on)
	if not shape.is_empty():
		area(what, shape[0], shape[1], reach, on)


## A ball round a place in the scene.
func place(what: Variant, at: Vector3, radius := SMALLEST, reach := REACH, on: Node3D = null) -> void:
	# Most are far away, which takes less to tell than area() does.
	if not _works or at.distance_to(_eye) > reach + radius * 1.74 + 1.8:
		return
	area(what, Transform3D(Basis.IDENTITY, at), AABB(Vector3.ONE * -radius, Vector3.ONE * radius * 2.0), reach, on)


## A box in a space of its own. `on` is what may stand in the way of it, being part of it.
func area(what: Variant, at: Transform3D, size: AABB, reach := REACH, on: Node3D = null) -> void:
	if not _works:
		return
	var scale := at.basis.get_scale()
	var half := size.size * scale * 0.5
	var middle := at * size.get_center()
	if middle.distance_to(_eye) > reach + half.length() + 1.8:
		return
	var into := at.affine_inverse()
	var from := into * _from
	var way := into.basis * _ahead
	# In metres along each of its own sides.
	var least := Vector3(maxf(SMALLEST - half.x, 0.0), maxf(SMALLEST - half.y, 0.0), maxf(SMALLEST - half.z, 0.0)) / scale
	var solid := AABB(size.position - least, size.size + least * 2.0)
	var far := _enter(solid, from, way)
	# What lies in or against something larger is seen all the same, so it goes first.
	var worth := far - _start + minf(half.length() * 0.5, 1.2)
	if far == INF:
		var help := _help
		if middle.distance_squared_to(_kept) < 0.3:
			help += HELD_HELP if _held else KEPT_HELP
		var more := Vector3.ONE * help / scale
		far = _enter(AABB(solid.position - more, solid.size + more * 2.0), from, way)
		if far == INF:
			if exact or not _underfoot(middle) and not _at_hand(middle):
				return
			_offer(what, BESIDE + 10.0 + middle.distance_to(_player.global_position), middle, at, size, reach, on)
			return
		var near := from + way * far
		worth = BESIDE + ((near.clamp(solid.position, solid.end) - near) * scale).length() * 10.0 + far * 0.01
	elif far <= _start and half.length() > SURROUNDS:
		worth = WITHIN + middle.distance_to(_eye)
	var aimed := at * (from + way * far).clamp(size.position, size.end)
	if worth >= WITHIN and worth < BESIDE:
		aimed = _eye
	_offer(what, worth, aimed, at, size, reach, on)


func _offer(what: Variant, worth: float, aimed: Vector3, at: Transform3D, size: AABB, reach: float, on: Node3D) -> void:
	worth += later
	if worth >= score or worth >= bar or _gap(aimed) > reach:
		return
	var into := at.affine_inverse()
	var room := size.grow(BURIED / maxf(at.basis.get_scale()[at.basis.get_scale().min_axis_index()], 0.01))
	if not _clear(_eye if _over_shoulder else _from + _ahead * _start, aimed, into, room, on):
		return
	# A corner beside them can hide from the camera what the player has right before them. It comes last then.
	if _over_shoulder and not _clear(_from + _ahead * _start, aimed, into, room, on):
		worth += BESIDE
		if worth >= score or worth >= bar:
			return
	best = what
	score = worth
	spot = aimed
	frame = at
	box = size
	node = on


## Whether a place is on the floor right in front of the player, who looks down.
func _underfoot(at: Vector3) -> bool:
	var out := at - _player.global_position
	var flat := Vector2(out.x, out.z)
	return _ahead.y < LOOKS_DOWN and flat.length() < UNDERFOOT and absf(out.y) < 0.7 and flat.dot(Vector2(_ahead.x, _ahead.z)) > -0.1


## Whether something touches the player and the crosshair is as good as on it. Over the shoulder the
## line of sight goes past their own body, so nothing that they stand against is ever quite under it.
func _at_hand(at: Vector3) -> bool:
	var out := at - _player.global_position
	var flat := Vector2(out.x, out.z)
	if not _over_shoulder or flat.length() >= UNDERFOOT or out.y < -0.3 or out.y > 1.9 or flat.dot(Vector2(_ahead.x, _ahead.z)) < -0.1:
		return false
	return (at - _from).cross(_ahead).length() < SHOULDER


## The best of them, or null. It then stands for the system that is asked just now.
func take() -> Variant:
	if best != null:
		claim(self)
	return best


## The aimed spot in some space.
func spot_in(space: Transform3D) -> Vector3:
	return space.affine_inverse() * spot


# Measuring

## How far along the line of sight it goes into a box, or INF. All in the space of the box.
func _enter(size: AABB, from: Vector3, way: Vector3) -> float:
	var near := _start
	var far := 60.0
	for i in 3:
		if absf(way[i]) < 0.000001:
			if from[i] < size.position[i] or from[i] > size.end[i]:
				return INF
			continue
		var a := (size.position[i] - from[i]) / way[i]
		var b := (size.end[i] - from[i]) / way[i]
		near = maxf(near, minf(a, b))
		far = minf(far, maxf(a, b))
	return near if near <= far else INF


## From the body, whatever its height: a hand gets to the floor as well as over the head.
func _gap(at: Vector3) -> float:
	var feet := _player.global_position
	return at.distance_to(Vector3(feet.x, clampf(at.y, feet.y + 0.3, maxf(_eye.y, feet.y + 0.3)), feet.z))


## `into` leads into the space of `room`, which is where a hit is no hindrance.
func _clear(from: Vector3, to: Vector3, into: Transform3D, room: AABB, on: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	var skip: Array[RID] = [_player.get_rid()]
	var space := _player.get_world_3d().direct_space_state
	for attempt in 6:
		ray.exclude = skip
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or room.has_point(into * (hit["position"] as Vector3)):
			return true
		var body: Variant = hit["collider"]
		if body is not CharacterBody3D or body.is_in_group("vehicles") or body.is_in_group("aircraft"):
			return on != null and body is Node and (body == on or on.is_ancestor_of(body))
		if body == on:
			return true
		skip.append(hit["rid"])
	return true


## [frame in the scene, box in it] round the bodies of a thing, or round what is drawn of it if it has none.
static func outline(on: Node3D) -> Array:
	var kept: Array = on.get_meta(PARTS, [])
	if kept.is_empty() or Time.get_ticks_msec() - int(kept[0]) > LISTED or (kept[1] as Array).any(func(part: Variant) -> bool: return not is_instance_valid(part)):
		kept = [Time.get_ticks_msec(), on.find_children("*", "CollisionShape3D", true, false), []]
		if kept[1].is_empty():
			kept[2] = on.find_children("*", "MeshInstance3D", true, false)
			if on is MeshInstance3D:
				kept[2].append(on)
		on.set_meta(PARTS, kept)
	var parts: Array = (kept[1] as Array).filter(func(part: CollisionShape3D) -> bool: return part.shape != null and not part.disabled)
	if parts.is_empty():
		if kept[2].is_empty():
			kept[2] = on.find_children("*", "MeshInstance3D", true, false)
		parts = (kept[2] as Array).filter(func(part: Variant) -> bool: return is_instance_valid(part) and part.mesh != null and part.is_visible_in_tree())
	if parts.is_empty():
		return []
	if parts.size() == 1:
		return [parts[0].global_transform, _size_of(parts[0])]
	var into := on.global_transform.affine_inverse()
	var whole := AABB()
	for i in parts.size():
		var part: AABB = (into * parts[i].global_transform) * _size_of(parts[i])
		whole = part if i == 0 else whole.merge(part)
	return [on.global_transform, whole]


static func _size_of(part: Node3D) -> AABB:
	if part is MeshInstance3D:
		return part.mesh.get_aabb()
	var shape: Shape3D = part.shape
	if shape is BoxShape3D:
		return AABB(shape.size * -0.5, shape.size)
	if shape is SphereShape3D:
		return AABB(Vector3.ONE * -shape.radius, Vector3.ONE * shape.radius * 2.0)
	if shape is CylinderShape3D or shape is CapsuleShape3D:
		return AABB(Vector3(-shape.radius, shape.height * -0.5, -shape.radius), Vector3(shape.radius * 2.0, shape.height, shape.radius * 2.0))
	return shape.get_debug_mesh().get_aabb()


# Who gets the key

## A part of a system that asks for the key separately.
class Asker extends RefCounted:
	var _tick: Callable
	var _offered: Callable

	func _init(ticks: Callable, offers: Callable) -> void:
		_tick = ticks
		_offered = offers

	func tick(free: bool, key: String, pressed: bool) -> void:
		_tick.call(free, key, pressed)

	func offered() -> String:
		return _offered.call()


## Ask everybody in turn, and let only the one keep its prompt whose thing is the one aimed at. A press
## goes to that one alone. What is asked for without aiming keeps the key if it comes before the others
## and gets it last if not. `taken` says that something outside of this list has it so far.
static func choose(askers: Array, free: bool, key: String, press: bool, taken := false) -> Object:
	var outside := bar
	var first: Object = null
	var look: RefCounted = null
	for each: Object in askers:
		claimed = null
		each.tick(free, key, false)
		var words: String = each.offered()
		# "[Space] Let Go", on a rope or a ladder, is another key's.
		if words == "" or claimed == null and words.begins_with("[") and not words.begins_with("[%s]" % key):
			continue
		if claimed == null and (first != null or taken):
			each.tick(false, key, false)
			continue
		# The one before may ask several itself, which clears what was just claimed.
		var found := claimed
		if first:
			first.tick(false, key, false)
		first = each
		look = found
		bar = look.score if look else -INF
	# The one that has the key has to find its own thing again.
	bar = outside
	if first and press:
		first.tick(free, key, true)
	claimed = look
	return first


## Once all have been asked. `look` is what has the key now, or null.
static func settle(look: RefCounted, vehicle: Node3D = null) -> void:
	winner = look
	ride = vehicle
	rival = look.score if look and vehicle == null else INF
	_kept = look.frame * (look.box as AABB).get_center() if look else Vector3.INF
	_settled = Engine.get_process_frames()
	bar = INF
	claimed = null


## The look at a vehicle, or null if it is not aimed at. Kept for the frame, because several ask.
static func at_craft(craft: Node3D, player: CharacterBody3D) -> RefCounted:
	if craft.global_position.distance_squared_to(player.global_position) > 600.0:
		return null
	var now := Engine.get_process_frames()
	var kept: Array = craft.get_meta(&"aimed", [])
	if kept.size() == 3 and kept[0] == now and kept[1] == player.get_instance_id():
		return kept[2]
	var before := bar
	bar = INF
	var look := new(player)
	look.thing(craft, craft)
	bar = before
	kept = [now, player.get_instance_id(), look if look.best != null else null]
	craft.set_meta(&"aimed", kept)
	return kept[2]


## Vehicles hear the key by themselves, so they ask here whether it is theirs. Where nobody settles
## that, it always is.
static func is_for(craft: Node3D, look: RefCounted) -> bool:
	if Engine.get_process_frames() - _settled > 40:
		return true
	return look.score < rival and (ride == null or ride == craft)


## Another system found this one, by itself.
static func claim(look: RefCounted) -> void:
	if claimed == null or look.score < claimed.score:
		claimed = look
