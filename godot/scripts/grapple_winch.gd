extends Node3D
## A hand winch: a steel hook on a cable, fired with 5 at something solid, which then reels the
## player in to it. Add it to the player and set `enabled`.
##
## The cable holds on to the thing it hit, so it goes along when the world's origin moves. While
## it pulls, it is the player's `traversal`, as a ladder or a zipline is: the weapon is away, and
## player.gd asks `carry` for every step. Jump or 5 lets go early.
##
## Q swaps shoulders and N is the radio. On a controller it is the share button, the touchpad or the first paddle,
## the only ones with nothing else on them.

enum Phase { IDLE, FLYING, PULLING }

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const GearPills := preload("res://scripts/hud/gear_pills.gd")
const CAMERA_LAYER := 1 << 7  # Only the camera stops at it.
const FOOTING_LAYER := 1 << 5  # The aim in orbit_camera.gd leaves this one out as well.
const WINCH_KEY := KEY_U  # 1 to 6 are the hotbar's.
const WINCH_PADS: Array[int] = [JOY_BUTTON_MISC1, JOY_BUTTON_TOUCHPAD, JOY_BUTTON_PADDLE1]
const REACH := 30.0
const NEAREST := 4.0
const RECHARGE := 7.0
const RECHARGE_MISSED := 1.5  # Called back before it pulled.
const COST := 35.0  # Of the stamina in melee_combat.gd.
const HOOK_SPEED := 75.0
const TOP_SPEED := 13.5
const PICK_UP := 36.0
const BRAKE := 17.0
const END_SPEED := 4.0
const HOP := 2.8
const ARRIVED := 0.4
const STALLED := 0.4
const HAND_OVER := 1.35  # How far off a ledge may be when the cable has done its part.
const HANG := 1.7  # From the hook down to the feet.
const LIP_HANG := 1.6  # From the edge above it, when there is one to climb.
const LIP_UP := 2.4
const LET_GO_FLAT := 7.0
const LET_GO_UP := 3.2
const LET_GO_DOWN := 6.0
const DROP_IDLE := 3.4  # A drop with no input stays a settle, not a catapult.
const DROP_MOVE := 6.4  # Holding a direction carries a run off the cable.
const DROP_SPRINT := 7.8
const LOOK_EVERY := 0.08
const RATE := 22050
const STEEL := Color("8b97a3")
const DARK := Color("343b45")
const INK := Color("FFF4D6")
const MUTED := Color("AEBBC9")
const GOLD := Color("F7B317")
const PLATE := Color(0.11, 0.102, 0.133, 0.62)  # As in hud/glass.gd.
const PILL := Vector2(168.0, 30.0)
## What can never hold a hook, whatever it is made of.
const NO_HOLD: Array[StringName] = [&"zombies", &"vehicles", &"aircraft", &"barrels", &"loot", &"breakable", &"region_bounds", &"water"]

var enabled := false
var phase := Phase.IDLE
var wait := 0.0
## How the last pull ended: "mantle", "drop", "cancel", "lost" or "".
var last_end := ""
## Why the last try was refused: "sky", "range", "close", "living", "vehicle", "water", "loose", "blocked", "smooth" or "".
var refused := ""
## What the middle of the screen is on, looked at a few times a second. {} when it will not hold.
var target := {}

var player: CharacterBody3D
var _on: Node3D  # What the hook is in,
var _on_at := Vector3.ZERO  # and where, in its own space.
var _goal := Vector3.ZERO  # Where the feet are going, from the hook.
var _into := Vector3.FORWARD
var _flown := 0.0
var _held := 0.0
var _best := INF
var _stall := 0.0
var _look_wait := 0.0
var _cable: MeshInstance3D
var _hook: Node3D
var _winch: Node3D
var _voice: AudioStreamPlayer3D
var _bite: AudioStreamPlayer3D
var _motor: AudioStreamPlayer3D
var _layer := CanvasLayer.new()
var _pill := Control.new()
var _mark := Control.new()
var _group: Control
var _drawn := ""
static var _waves: Dictionary = {}


func setup(who: CharacterBody3D) -> void:
	name = "GrappleWinch"
	player = who
	process_priority = 85  # After mockup_human.gd has posed the body.


func _ready() -> void:
	_build_gear()
	_build_hud()
	if WorldSfx.silent:
		return
	if _waves.is_empty():
		for kind: String in ["launch", "bite", "motor", "deny", "release"]:
			_waves[kind] = make_wave(kind)
	_voice = _speaker(self, -5.0)
	_motor = _speaker(self, -9.0)
	_motor.stream = _waves["motor"]
	_bite = _speaker(_hook, -3.0)
	_bite.stream = _waves["bite"]


func _speaker(on: Node3D, db: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = WorldSfx.effects_bus()
	voice.volume_db = db
	voice.max_distance = 60.0
	voice.unit_size = 9.0
	on.add_child(voice)
	return voice


# Using it

func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
		if event.physical_keycode != WINCH_KEY or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
			return
	elif event is not InputEventJoypadButton or event.button_index not in WINCH_PADS:
		return
	if _is_bound(event) or not can_use():
		return
	press()
	get_viewport().set_input_as_handled()


# Someone who has put one of their own controls on it keeps it.
func _is_bound(event: InputEvent) -> bool:
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and event.is_action(action):
			return true
	return false


func press() -> void:
	if phase != Phase.IDLE:
		cancel()
	else:
		fire()


## On their own feet, not down and not in a vehicle. Its driver does no physics, and its
## passengers have it as their `ride_vehicle`.
func is_carried() -> bool:
	return enabled and player != null and not player.in_match and player.is_physics_processing() and not player.dying and player.health > 0.0 \
			and not is_instance_valid(player.ride_vehicle)


func can_use() -> bool:
	return is_carried() and not Boot.map_open and not player.chat_controls_locked and not player.match_controls_locked \
			and not player.overlay_locked and not player.fortify_lock and (player.traversal == null or player.traversal == self)


func is_ready() -> bool:
	return phase == Phase.IDLE and wait <= 0.0 and not is_winded()


func is_winded() -> bool:
	return player.brawl.stamina < COST


func active() -> bool:
	return phase != Phase.IDLE


## Sends the hook to what the player looks at. A bad target or an empty winch only clicks.
func fire() -> bool:
	if phase != Phase.IDLE or not can_use() or player.traversal or player.movement_tech.state_name() not in ["none", "slide"]:
		return false
	if not is_ready():
		if is_winded():
			player.brawl.refused_ago = 0.0  # The stamina bar says so.
		_say("deny")
		return false
	var found := find_target()
	if found.is_empty():
		_say("deny")
		return false
	player.brawl.spend(COST)
	wait = RECHARGE
	last_end = ""
	_on = found["on"]
	_on_at = _on.to_local(found["at"])
	_goal = found["goal"]
	_into = found["into"]
	_flown = 0.0
	_held = 0.0
	phase = Phase.FLYING
	_say("launch")
	return true


## Let go, with no more speed than a good jump has.
func cancel() -> void:
	_finish("cancel")


## Put it all away at once.
func stow() -> void:
	if phase != Phase.IDLE:
		_finish("lost")


func anchor() -> Vector3:
	return _on.to_global(_on_at) if _anchored() else _hook.global_position


func _anchored() -> bool:
	return is_instance_valid(_on) and _on.is_inside_tree() and (_on is not CollisionObject3D or (_on as CollisionObject3D).collision_layer != 0)


# Aiming

## Where the hook would hold, or {} with the reason in `refused`.
func find_target() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	var up := player.up_direction
	var chest := player.global_position + up * 1.4
	var from := camera.global_position if camera else chest
	var ahead := -camera.global_basis.z if camera else -player.global_basis.z
	# Nothing between a camera at the shoulder and the player counts.
	from += ahead * maxf(0.0, (chest - from).dot(ahead))
	return target_along(from, ahead)


func target_along(from: Vector3, ahead: Vector3) -> Dictionary:
	refused = ""
	var up := player.up_direction
	var chest := player.global_position + up * 1.4
	var hit := _ray(from, from + ahead * (REACH + 40.0))
	var gap := chest.distance_to(hit["position"]) if not hit.is_empty() else REACH
	if _someone_along(from, ahead, minf(gap, REACH)):
		return _refuse("living")
	if hit.is_empty():
		return _refuse("sky")
	var on: Object = hit["collider"]
	var why := _why_not(on)
	if why != "":
		return _refuse(why)
	if gap > REACH:
		return _refuse("range")
	if gap < NEAREST:
		return _refuse("close")
	var at: Vector3 = hit["position"]
	if _under_water(at):
		return _refuse("water")
	var normal: Vector3 = hit["normal"]
	var flat := normal.slide(up)
	var into := -flat.normalized()
	var lip := Vector3.INF
	if normal.dot(up) > 0.7:
		# On a roof or a shelf. It holds at the edge on this side, and open ground has none.
		into = (at - chest).slide(up).normalized()
		lip = _edge_before(at, into, up)
		if not lip.is_finite():
			return _refuse("smooth")
	elif normal.dot(up) < -0.7:
		into = (at - chest).slide(up).normalized()
	else:
		var over := at + into * 0.22
		var top := _ray(over + up * LIP_UP, over)
		if not top.is_empty() and (top["normal"] as Vector3).dot(up) > 0.62 and _why_not(top["collider"]) == "":
			lip = at + up * ((top["position"] as Vector3) - at).dot(up)
	if into.is_zero_approx():
		into = (-player.global_basis.z).slide(up).normalized()
	var holds := lip if normal.dot(up) > 0.7 else at
	var reach := _ray(chest, holds + (chest - holds).normalized() * 0.05 + up * 0.05)
	if not reach.is_empty() and (reach["position"] as Vector3).distance_to(holds) > 0.7:
		return _refuse("blocked")
	var feet := (lip - up * LIP_HANG if lip.is_finite() else at - up * HANG) - into * 0.48
	# Low on a wall, the ground comes first.
	var start := feet + up * HANG
	var ground := _ray(start, feet - up * 0.05)
	if not ground.is_empty() and (ground["normal"] as Vector3).dot(up) > 0.5:
		feet = ground["position"] + up * 0.08
	return {"on": on, "at": at, "normal": normal, "gap": gap, "into": into, "goal": feet - at, "lip": lip.is_finite()}


func _refuse(why: String) -> Dictionary:
	refused = why
	return {}


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF & ~(FOOTING_LAYER | CAMERA_LAYER), [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


## "" for something that will hold: fixed, solid and not alive.
static func _why_not(what: Object) -> String:
	if not is_instance_valid(what) or what is not Node3D:
		return "loose"
	if what is CharacterBody3D:
		return "vehicle" if what.is_in_group("vehicles") or what.is_in_group("aircraft") else "living"
	var node := what as Node
	for step in 4:
		if node == null or node is Window:
			break
		for group in NO_HOLD:
			if node.is_in_group(group):
				return {&"zombies": "living", &"vehicles": "vehicle", &"aircraft": "vehicle", &"water": "water"}.get(group, "loose")
		node = node.get_parent()
	# Doors, platforms and anything else that moves are left out too.
	return "" if what is StaticBody3D and what is not AnimatableBody3D else "loose"


## Zombies run by someone else's game and other players have nothing for a ray to hit.
func _someone_along(from: Vector3, ahead: Vector3, far: float) -> bool:
	var up := player.up_direction
	var bodies: Array = get_tree().get_nodes_in_group("zombies")
	var friends: Variant = player.get_parent().get("remotes") if player.get_parent() else null
	if friends is Dictionary:
		bodies.append_array(friends.values())
	for body: Variant in bodies:
		if not is_instance_valid(body) or body is not Node3D or body.get("dead") == true:
			continue
		var feet: Vector3 = body.global_position
		var near := Geometry3D.get_closest_points_between_segments(from, from + ahead * far, feet + up * 0.3, feet + up * 1.6)
		if near[0].distance_to(near[1]) < 0.42:
			return true
	return false


## The sea and the river are only drawn, so ask the map how high they stand.
func _under_water(at: Vector3) -> bool:
	var zone: Variant = player.get_parent().get("zone") if player.get_parent() else null
	if zone is not Node3D or zone.get("field") == null:
		return false
	var spot: Vector3 = zone.to_local(at)
	if spot.y < WorldField.SEA:
		return true
	var field: WorldField = zone.field
	return WorldField.has_river(spot.z) and absf(spot.x - field.river_x(spot.z)) < 24.0 and spot.y < field.river_level(spot.z)


## Back from a point on top of something towards the player, to where it drops away.
func _edge_before(at: Vector3, into: Vector3, up: Vector3) -> Vector3:
	var edge := at
	for i in range(1, 25):
		var spot := edge - into * 0.25
		var under := _ray(spot + up * 0.4, spot - up * 0.9)
		if under.is_empty():
			# To within a few centimetres.
			var back := 0.25
			for half in 4:
				back *= 0.5
				var closer := _ray(edge - into * back + up * 0.4, edge - into * back - up * 0.9)
				if not closer.is_empty():
					edge -= into * back
			return edge
		if (under["normal"] as Vector3).dot(up) < 0.6:
			return Vector3.INF
		edge = under["position"]
	return Vector3.INF


# Every physics step

func _physics_process(delta: float) -> void:
	if not enabled or player == null:
		return
	if phase == Phase.IDLE:
		wait = maxf(0.0, wait - delta)
	elif not is_carried() or (phase == Phase.PULLING and player.traversal != self):
		_finish("lost")
	elif phase == Phase.FLYING:
		_fly(delta)
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		target = find_target() if is_ready() and can_use() and player.traversal == null else {}


func _fly(delta: float) -> void:
	if not _anchored() or anchor().distance_to(player.global_position) > REACH + 6.0:
		_finish("lost")
		return
	_flown += HOOK_SPEED * delta
	if _flown < _hand().distance_to(anchor()):
		return
	if _held == 0.0 and _bite:
		_bite.play()
	_held += delta
	# A vault under way is finished first.
	if player.movement_tech.climbing() or player.traversal:
		if _held > 0.9:
			_finish("lost")
		return
	player.movement_tech.reset()
	var standing := player.is_on_floor()
	var speed := player.velocity.limit_length(8.0)
	if not player.hold_to(self):
		_finish("lost")
		return
	player.velocity = speed + player.up_direction * (HOP if standing else 0.0)
	phase = Phase.PULLING
	_held = 0.0
	_best = INF
	_stall = 0.0
	if _motor:
		_motor.play()


## Asked by the player while this has hold of them. Returns the way they face.
func carry(delta: float) -> Vector3:
	var up := player.up_direction
	if not _anchored() or player.global_position.distance_to(anchor()) > REACH + 8.0:
		_finish("lost")
		return _into
	if not player.chat_controls_locked and not player.overlay_locked and Input.is_action_just_pressed("jump") and not player._modal_held_actions.has(&"jump"):
		cancel()
		return _into
	_held += delta
	var off := anchor() + _goal - player.global_position
	var left := off.length()
	_stall = 0.0 if left < _best - 0.03 else _stall + delta
	_best = minf(_best, left)
	if left < ARRIVED or _stall > STALLED or _held > REACH / 6.0:
		_arrive()
		return _into
	# Up a little ahead of the straight line, so the way there is a shallow arc over the ground.
	var way := (off + up * minf(off.slide(up).length() * 0.10, 1.6)).normalized()
	var speed := minf(TOP_SPEED, sqrt(END_SPEED * END_SPEED + 2.0 * BRAKE * left))
	player.velocity = player.velocity.move_toward(way * speed, PICK_UP * delta).limit_length(TOP_SPEED)
	player.move_and_slide()
	var facing := off.slide(up)
	return facing.normalized() if facing.length() > 0.6 else _into


func footed() -> bool:
	return false


func _arrive() -> void:
	var ledge: Dictionary = player.movement_tech.probe_ledge(player.up_direction, _into, HAND_OVER)
	_finish("drop" if ledge.is_empty() else "mantle")
	if not ledge.is_empty():
		player.movement_tech.begin_climb(ledge)


func _finish(how: String) -> void:
	var pulling := phase == Phase.PULLING
	if not pulling:
		wait = minf(wait, RECHARGE_MISSED)
	phase = Phase.IDLE
	last_end = how
	_on = null
	target = {}
	if _motor:
		_motor.stop()
	if pulling and player.traversal == self:
		var push := Vector3.ZERO
		if how == "cancel":
			push = _hand_off(player.velocity, LET_GO_FLAT, false)
		elif how == "drop":
			push = _drop_hand_off()
		player.let_go(push)
		_say("release")


## Carry the pull into a sprint, a jump or a short drop. Never faster than a run or a jump.
func _drop_hand_off() -> Vector3:
	var sprinting := Input.is_action_pressed("sprint")
	var moving := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.15
	var cap := DROP_IDLE
	if sprinting:
		cap = float(player.TAC_SPRINT_SPEED) if player.get("tactical") == true else DROP_SPRINT
	elif moving:
		cap = DROP_MOVE
	var hopped: bool = Input.is_action_pressed("jump") and not player._modal_held_actions.has(&"jump")
	return _hand_off(player.velocity, cap, hopped)


func _hand_off(velocity: Vector3, flat_most: float, hopped: bool) -> Vector3:
	var up := player.up_direction
	var planar: Vector3 = velocity.slide(up)
	var wish := _wish_flat(up)
	if wish.length() > 0.15 and planar.length() > 0.4:
		planar = planar.lerp(wish.normalized() * planar.length(), 0.35)
	planar = planar.limit_length(flat_most)
	var radial: float = clampf(velocity.dot(up), -LET_GO_DOWN, LET_GO_UP)
	if hopped:
		radial = maxf(radial, minf(float(player.JUMP_VELOCITY) * 0.55, LET_GO_UP))
	return planar + up * radial


func _wish_flat(up: Vector3) -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input.length() < 0.12:
		return Vector3.ZERO
	var forward: Vector3 = player.cam_forward.slide(up)
	if forward.length() < 0.001:
		forward = (-player.global_basis.z).slide(up)
	forward = forward.normalized()
	var right := forward.cross(up).normalized()
	var wish := right * input.x + forward * (-input.y)
	return wish.normalized() if wish.length() > 1.0 else wish


# What it looks like

func _build_gear() -> void:
	var steel := _paint(STEEL, 0.75)
	var dark := _paint(DARK, 0.5)
	_cable = _part(self, _tube(0.018, 1.0), dark)
	_cable.name = "Cable"
	_cable.top_level = true
	_hook = Node3D.new()
	_hook.name = "Hook"
	_hook.top_level = true
	add_child(_hook)
	# Points along -z: a shank, an eye for the cable and three bent claws.
	_part(_hook, _tube(0.022, 0.24), steel, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.10)))
	var eye := TorusMesh.new()
	eye.inner_radius = 0.018
	eye.outer_radius = 0.036
	eye.rings = 10
	eye.ring_segments = 6
	_part(_hook, eye, steel, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0, 0.24)))
	for i in 3:
		var turn := Basis(Vector3.BACK, TAU * i / 3.0)
		_part(_hook, _tube(0.014, 0.17), steel, Transform3D(turn * Basis(Vector3.RIGHT, deg_to_rad(52.0)), turn * Vector3(0, 0.066, 0.03)))
		_part(_hook, _tube(0.011, 0.10), steel, Transform3D(turn * Basis(Vector3.RIGHT, deg_to_rad(118.0)), turn * Vector3(0, 0.112, 0.115)))
	_winch = Node3D.new()
	_winch.name = "Winch"
	_winch.top_level = true
	add_child(_winch)
	var frame := BoxMesh.new()
	frame.size = Vector3(0.07, 0.09, 0.15)
	_part(_winch, frame, dark, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.05)))
	_part(_winch, _tube(0.045, 0.10), steel, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.03, 0.05)))
	_part(_winch, _tube(0.020, 0.10), steel, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.06)))
	_show_gear(false)


static func _paint(tint: Color, metal: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.metallic = metal
	paint.roughness = 0.42
	return paint


static func _tube(radius: float, long: float) -> CylinderMesh:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = long
	tube.radial_segments = 8
	tube.rings = 1
	return tube


static func _part(on: Node3D, mesh: Mesh, paint: Material, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	part.transform = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(part)
	return part


func _show_gear(shown: bool) -> void:
	for part: Node3D in [_cable, _hook, _winch]:
		part.visible = shown


## True while the cable can be seen going from the hand to the hook.
func cable_shown() -> bool:
	return _cable.is_visible_in_tree() and _hook.is_visible_in_tree()


## How thick it is drawn, across its thinner side.
func cable_width() -> float:
	var axes := _cable.global_basis
	return (_cable.mesh as CylinderMesh).top_radius * 2.0 * absf(axes.determinant()) / maxf(axes.y.length(), 0.001)


## Both ends of the drawn cable.
func cable_ends() -> PackedVector3Array:
	var half := _cable.global_basis.y * 0.5
	return [_cable.global_position - half, _cable.global_position + half]


func _in_eyes() -> bool:
	return player.camera_rig != null and player.camera_rig.in_eye_view()


## The winch is in the left hand. From the eyes, it is held up into view.
func _hand() -> Vector3:
	var up := player.up_direction
	if _in_eyes():
		var camera: Camera3D = player.camera_rig.camera
		return camera.global_transform * Vector3(-0.20, -0.16, -0.48)
	var rig: Node3D = player.humanoid
	var bones: Variant = rig.get("_dst") if rig else null
	if bones is Skeleton3D:
		var hand := (bones as Skeleton3D).find_bone("hand_l")
		if hand >= 0:
			return bones.global_transform * bones.get_bone_global_pose(hand).origin
	return player.global_position + up * 1.35 - player.global_basis.x * 0.3


func _process(delta: float) -> void:
	_refresh_hud()
	var shown := phase != Phase.IDLE
	if not shown:
		if _hook.visible:
			_show_gear(false)
		return
	var stopped: bool = Boot.map_open or player.match_controls_locked
	if _motor:
		_motor.stream_paused = stopped
		var fast := clampf(player.velocity.length() / TOP_SPEED, 0.0, 1.0)
		_motor.pitch_scale = lerpf(_motor.pitch_scale, lerpf(0.75, 1.3, fast), 1.0 - exp(-9.0 * delta))
	if _anchored():
		_draw_cable()


func _draw_cable() -> void:
	var up := player.up_direction
	var end := anchor()
	var rig: Node3D = player.humanoid
	if rig and rig.visible and rig.has_method("_reach_arm") and rig.get("_dst"):
		var shoulder := player.global_position + up * 1.42
		var out := (end - shoulder).normalized()
		rig._reach_arm("upperarm_l", "lowerarm_l", "hand_l", shoulder + out * 0.62 - player.global_basis.x * 0.12, shoulder - player.global_basis.x * 0.6 - up * 0.5)
	var hand := _hand()
	var line := end - hand
	var far := maxf(line.length(), 0.05)
	var way := line / far
	if phase == Phase.FLYING:
		far = clampf(_flown, 0.05, far)
	var tip := hand + way * far
	var side := up if absf(way.dot(up)) < 0.98 else player.global_basis.z
	var looking := Basis.looking_at(way, side)
	# Held up to the eye it would fill a corner of the view, so there it is drawn smaller.
	var small := 0.42 if _in_eyes() else 1.0
	_winch.global_transform = Transform3D(looking.scaled(Vector3.ONE * small), hand)
	_hook.global_transform = Transform3D(looking, tip)
	# A cylinder stands along y.
	_cable.global_transform = Transform3D(Basis(looking.x * small, way * far, -looking.y * small), hand + way * far * 0.5)
	_show_gear(true)


# The HUD

func _build_hud() -> void:
	_layer.layer = 3
	add_child(_layer)
	_group = HUD_PREFS.anchored_group(_layer, Control.PRESET_BOTTOM_LEFT, Vector2(42, 0))
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.position = Vector2(0, GearPills.LOWEST)
	_pill.size = PILL
	_pill.draw.connect(_draw_pill)
	_group.add_child(_pill)
	_pill.add_to_group(&"above_health")  # The squad plates start over it.
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_mark.draw.connect(_draw_mark)
	_layer.add_child(_mark)
	_apply_settings()
	Settings.changed.connect(_apply_settings)
	_layer.visible = false


func _apply_settings() -> void:
	_group.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_mark.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_mark.queue_redraw()


static func key_name() -> String:
	return OS.get_keycode_string(WINCH_KEY)


## What the pill says after its key.
func status() -> String:
	if phase != Phase.IDLE:
		return "Let go"
	if wait > 0.0:
		return "%.1f s" % wait
	return "Winded" if is_winded() else "Grapple"


func hud_shown() -> bool:
	return _layer.visible


func _refresh_hud() -> void:
	_layer.visible = is_carried() and not Boot.map_open
	# Nothing to say while it hangs ready on the belt.
	GearPills.present(_pill, 1, _layer.visible and (phase != Phase.IDLE or wait > 0.0))
	if not _layer.visible:
		return
	var aimed: bool = phase == Phase.IDLE and not target.is_empty() and not player.is_aiming()
	var now := "%s %s" % [status(), "%d" % roundi(target["gap"]) if aimed else ""]
	if now == _drawn:
		return
	_drawn = now
	_mark.visible = aimed
	_mark.queue_redraw()
	_pill.queue_redraw()


func _draw_pill() -> void:
	var font := _pill.get_theme_default_font()
	var lit := is_ready() or phase != Phase.IDLE
	var back := StyleBoxFlat.new()
	back.bg_color = PLATE
	back.set_corner_radius_all(15)
	_pill.draw_style_box(back, Rect2(Vector2.ZERO, PILL))
	var cap := StyleBoxFlat.new()
	cap.bg_color = Color(INK, 0.14)
	cap.set_corner_radius_all(4)
	_pill.draw_style_box(cap, Rect2(12, 6, 18, 18))
	var wide := font.get_string_size(key_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_pill.draw_string(font, Vector2(21 - wide * 0.5, 20), key_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	_pill.draw_string(font, Vector2(37, 20), status(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK if lit else MUTED)
	# The spring winding up again.
	var bar := Rect2(100, 12, 54, 6)
	_pill.draw_rect(bar, Color(INK, 0.14))
	_pill.draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 - wait / RECHARGE), bar.size.y)), GOLD if lit else MUTED)


## Two small claws around the reticle and the distance, only while the hook would hold.
func _draw_mark() -> void:
	if target.is_empty():
		return
	for side: float in [-1.0, 1.0]:
		var claw := PackedVector2Array([Vector2(side * 25, -9), Vector2(side * 31, 0), Vector2(side * 25, 9)])
		_mark.draw_polyline(claw, Color(0.03, 0.04, 0.06, 0.7), 4.0, true)
		_mark.draw_polyline(claw, Color(GOLD, 0.9), 2.0, true)
	var font := _mark.get_theme_default_font()
	var text := "%s  %d m" % [key_name(), roundi(target["gap"])]
	_mark.draw_string_outline(font, Vector2(38, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color("16141A"))
	_mark.draw_string(font, Vector2(38, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)


# What it sounds like

func _say(kind: String) -> void:
	if _voice == null:
		return
	_voice.stream = _waves[kind]
	_voice.pitch_scale = randf_range(0.96, 1.04)
	_voice.play()


## launch: a spring and a breath of gas. bite: steel on stone. motor: a second of geared winch
## that joins its own beginning. deny: a dry catch. release: the pawl dropping out.
static func make_wave(kind: String) -> AudioStreamWAV:
	var seconds: float = {"launch": 0.42, "bite": 0.36, "motor": 1.0, "deny": 0.09, "release": 0.16}[kind]
	var count := int(RATE * seconds)
	var loops := kind == "motor"
	var blend := RATE / 10 if loops else 0
	var dice := RandomNumberGenerator.new()
	dice.seed = 41 + kind.length()
	var wave := PackedFloat32Array()
	wave.resize(count + blend)
	var soft := 0.0
	for i in count + blend:
		var t := float(i) / RATE
		var hiss := dice.randf_range(-1.0, 1.0)
		soft = lerpf(hiss, soft, 0.6)
		var value := 0.0
		var level := 0.62 if kind in ["launch", "bite"] else 1.0
		match kind:
			"launch":
				value = sin(TAU * (150.0 * t - 130.0 * t * t)) * 0.75 * exp(-t * 26.0) + hiss * 0.5 * exp(-t * 90.0)
				value += soft * 0.42 * exp(-t * 8.0) * smoothstep(0.0, 0.02, t)
				value += sin(TAU * 1850.0 * t) * 0.10 * exp(-t * 30.0)
			"bite":
				value = hiss * 0.7 * exp(-t * 120.0) + sin(TAU * 170.0 * t) * 0.4 * exp(-t * 40.0)
				for ring: Array in [[1310.0, 0.26, 15.0], [2270.0, 0.18, 21.0], [3480.0, 0.10, 30.0]]:
					value += sin(TAU * ring[0] * t) * ring[1] * exp(-t * ring[2])
			"motor":
				# Whole turns in each second, so the tones meet at the seam by themselves.
				var tooth := pow(0.5 + 0.5 * sin(TAU * 34.0 * t), 6.0)
				value = sin(TAU * 118.0 * t) * 0.20 + sin(TAU * 236.0 * t + sin(TAU * 34.0 * t) * 0.8) * 0.13
				value += sin(TAU * 944.0 * t) * 0.05 + soft * (0.07 + 0.34 * tooth)
			"deny":
				value = (hiss * 0.4 + sin(TAU * 820.0 * t) * 0.4) * exp(-t * 95.0)
			"release":
				value = (hiss * 0.45 + sin(TAU * 1240.0 * t) * 0.3) * exp(-t * 80.0)
				if t > 0.05:
					value += (hiss * 0.3 + sin(TAU * 540.0 * t) * 0.35) * exp(-(t - 0.05) * 60.0)
		wave[i] = value * level
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var sample := wave[i]
		if i < blend:
			sample = lerpf(wave[count + i], sample, float(i) / blend)
		bytes.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	if loops:
		made.loop_mode = AudioStreamWAV.LOOP_FORWARD
		made.loop_end = count
	made.data = bytes
	return made
