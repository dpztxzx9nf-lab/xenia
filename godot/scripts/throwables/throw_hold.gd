extends Node3D
## A throw from the moment the key goes down until the thing has left the hand. While the key is held
## the arm stays drawn back and the way it will fly is drawn. A tap throws as soon as the arm is there.
## The bodies ask this how far the arm is: the whole body through anim_action_mocap.gd, and the
## player's own hands through first_person_preview.gd.

const Actions := preload("res://scripts/anim_action_mocap.gd")
const ThrownBody := preload("res://scripts/throwables/thrown_body.gd")

const DRAWN := Actions.DRAWN  # Seconds until the arm is all the way back.
const GONE := Actions.RELEASED  # ...and until the hand is empty, counted without the time it was held.
const FOLLOW := 0.40  # When the hand is out of the view again.
const REACH_UP := 1.60  # Where it leaves the hand, from the feet...
const REACH_ASIDE := 0.20  # ...and to the side.
const ARC_AFTER := 0.16  # Held this long, the way it will fly is drawn. A tap never shows it.
const ARC_STEPS := 150  # Physics steps that the arc looks ahead.
const ARC_STRIDE := 5  # Steps between two looks at what is in the way.
const ARC_GAP := 0.42  # Metres between two dots.
const ARC_FROM := 1.3  # Metres from the hand that stay clear.
const DOT := 0.0042  # Half a dot's width, for each metre it is away.
const RING := 0.34
const TINT := Color(1.0, 0.98, 0.92, 0.75)

var player: CharacterBody3D
## Asked in scene coordinates for the height of the ground there. Optional.
var ground: Callable
## What is in the hand, for whoever draws the hand. Null when nothing is.
var mesh: Mesh
var coat: Material
var age := -1.0  # Seconds into the throw, standing still while it is held. Below zero, there is none.
var held := 0.0  # Seconds the key has been down.
var landing := Vector3.INF  # Where the arc ends, while it shows.

var _down := false
var _speed := 0.0
var _lift := 0.0
var _go: Callable
var _shown := false  # The body took the throw up.
var _arc: MeshInstance3D
var _held_up: MeshInstance3D  # In the hand of the whole body.
var _lines := ImmediateMesh.new()
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	name = "ThrowHold"
	_ray.collision_mask = 1 | 2


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_arc = MeshInstance3D.new()
	_arc.mesh = _lines
	_arc.material_override = arc_coat()
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.hide()
	add_child(_arc)
	_held_up = MeshInstance3D.new()
	_held_up.hide()
	add_child(_held_up)
	process_priority = 90  # Once the body has been posed.


static var _coat: StandardMaterial3D

static func arc_coat() -> StandardMaterial3D:
	if _coat == null:
		_coat = StandardMaterial3D.new()
		_coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_coat.vertex_color_use_as_albedo = true
		_coat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_coat.disable_receive_shadows = true
		_coat.disable_fog = true
	return _coat


## Draws the arm back. `go` is called once the hand comes forward, with where from and how fast.
func begin(shown: Mesh, paint: Material, speed: float, lift: float, go: Callable) -> bool:
	if busy() or player == null:
		return false
	mesh = shown
	coat = paint
	_speed = speed
	_lift = lift
	_go = go
	age = 0.0
	held = 0.0
	_down = true
	_shown = player.act("throw")
	if _shown:
		player.humanoid.actions.holding = true
	return true


## One quick throw with no arc, so that what flies leaves with the hand. False while the arm is busy.
func quick(shown: Mesh, paint: Material, go: Callable) -> bool:
	if not begin(shown, paint, 0.0, 0.0, go):
		return false
	let_go()
	return true


## The key is up. It flies as soon as the arm has come forward.
func let_go() -> void:
	_down = false
	if _shown and player.humanoid.actions:
		player.humanoid.actions.holding = false


## Back into the pouch: they fired, reloaded, fell or opened a menu instead.
func drop() -> void:
	if not busy():
		return
	let_go()
	if _shown and age < GONE and player.humanoid.actions:
		player.humanoid.actions.cancel("throw")
	_end()


## From the key going down until the thing has left the hand.
func busy() -> bool:
	return age >= 0.0 and age < GONE


func is_held() -> bool:
	return busy() and _down


## Whether the arc is on the screen.
func shows_arc() -> bool:
	return _arc != null and _arc.visible


## In metres a second, with what the thrower's own legs add.
func push(aim: Vector3) -> Vector3:
	return aim.normalized() * _speed + Vector3.UP * _lift + player.velocity * 0.5


## Beside the head, or in front of the chest where a wall is in the way.
func hand_at() -> Vector3:
	var feet := player.global_position
	var chest := feet + Vector3.UP * (0.45 if player.get("net_prone") == true else 1.45)
	if player.get("net_prone") == true:
		return chest
	var aim := aim_now()
	var side := aim.cross(Vector3.UP)
	# In the view of their own eyes the left hand throws, and the right one keeps the gun.
	var hand := feet + Vector3.UP * REACH_UP + side.normalized() * REACH_ASIDE * (-1.0 if in_eyes() else 1.0)
	_ray.exclude = [player.get_rid()]
	_ray.from = chest
	_ray.to = hand + (hand - chest).normalized() * 0.1
	return hand if get_world_3d().direct_space_state.intersect_ray(_ray).is_empty() else chest


func aim_now() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return -(camera.global_basis if camera else player.global_basis).z


func _end() -> void:
	age = -1.0
	mesh = null
	coat = null
	_down = false
	_go = Callable()
	landing = Vector3.INF
	if _arc:
		_arc.hide()


func _physics_process(delta: float) -> void:
	if age < 0.0:
		return
	if busy() and _shown and not _still_shown():
		drop()
		return
	if _down:
		held += delta
		age = minf(age + delta, DRAWN)
		return
	var before := age
	age += delta
	if before < GONE and age >= GONE:
		mesh = null
		landing = Vector3.INF
		_arc.hide()
		var go := _go
		_go = Callable()
		if go.is_valid():
			go.call()
	if age >= FOLLOW:
		_end()


## The body gave the throw up for a shot, a reload or a blow.
func _still_shown() -> bool:
	var actions: Actions = player.humanoid.actions if player.humanoid else null
	return actions != null and (actions.kind == "throw" and not actions.is_leaving() or actions.waits_for("throw"))


func _process(_delta: float) -> void:
	_fill_hand()
	if not is_held() or held < ARC_AFTER or _speed <= 0.0:
		if _arc.visible:
			_arc.hide()
			landing = Vector3.INF
		return
	_draw_arc()


func in_eyes() -> bool:
	return player.camera_rig != null and player.camera_rig.has_method("in_eye_view") and player.camera_rig.in_eye_view()


func _fill_hand() -> void:
	_held_up.visible = mesh != null and _shown and not in_eyes()
	if not _held_up.visible:
		return
	_held_up.mesh = mesh
	_held_up.material_override = coat
	var wrist: Vector3 = player.humanoid._bone_pos("hand_r")
	var along := (wrist - (player.humanoid._bone_pos("lowerarm_r") as Vector3)).normalized()
	_held_up.global_transform = Transform3D(player.humanoid._bone_xf_world("hand_r").basis.orthonormalized(), wrist + along * 0.10) * Transform3D(Basis(), -mesh.get_aabb().get_center())


## Flies ahead of it the way thrown_body.gd does, and dots the way.
func _draw_arc() -> void:
	var step := Engine.time_scale / Engine.physics_ticks_per_second
	var space := get_world_3d().direct_space_state
	var start := hand_at()
	var at := start
	var pace := push(aim_now())
	var from := at
	var normal := Vector3.UP
	var points: PackedVector3Array = [at]
	landing = Vector3.INF
	_ray.exclude = [player.get_rid()]
	for i in range(1, ARC_STEPS + 1):
		pace += Vector3.DOWN * ThrownBody.GRAVITY * step
		at += pace * step
		points.append(at)
		if i % ARC_STRIDE != 0:
			continue
		_ray.from = from
		_ray.to = at
		var hit := space.intersect_ray(_ray)
		if hit.is_empty() and ground.is_valid() and pace.y < 0.0:
			var floor_y := float(ground.call(at))
			if at.y < floor_y:
				# Between the last look and this one, by how deep it went.
				var share := clampf((from.y - floor_y) / maxf(from.y - at.y, 0.001), 0.0, 1.0)
				hit = {"position": from.lerp(at, share), "normal": Vector3.UP}
		if not hit.is_empty() and (hit["normal"] as Vector3).length() > 0.5:
			landing = hit["position"]
			normal = hit["normal"]
			break
		from = at
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	global_position = start  # The dots are told from here, so they stay exact far from the origin.
	_lines.clear_surfaces()
	_lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := camera.global_basis.x
	var top := camera.global_basis.y
	var gone := 0.0
	var next := ARC_FROM
	var most := start.distance_to(landing) if landing.is_finite() else INF
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var long := a.distance_to(b)
		while long > 0.0 and next <= gone + long:
			var dot := a.lerp(b, (next - gone) / long)
			next += ARC_GAP
			if landing.is_finite() and start.distance_to(dot) > most - 0.1 and dot.distance_to(landing) < 0.6 + ARC_GAP * 4.0:
				continue
			var tint := TINT
			tint.a *= smoothstep(ARC_FROM - 0.1, ARC_FROM + 2.0, next)
			_quad(dot - start, side * DOT * dot.distance_to(eye), top * DOT * dot.distance_to(eye), tint)
		gone += long
	if landing.is_finite():
		_ring(landing + normal * 0.03 - start, normal, landing.distance_to(eye))
	_lines.surface_end()
	_arc.show()


func _quad(at: Vector3, side: Vector3, top: Vector3, tint: Color) -> void:
	for corner: Vector3 in [at - side - top, at + side - top, at + side + top, at - side - top, at + side + top, at - side + top]:
		_lines.surface_set_color(tint)
		_lines.surface_add_vertex(corner)


func _ring(at: Vector3, normal: Vector3, away: float) -> void:
	var one := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.8 else Vector3.UP).normalized()
	var two := normal.cross(one)
	var thick := maxf(0.016, away * 0.0036)
	for i in 28:
		var a := one * cos(TAU * i / 28.0) + two * sin(TAU * i / 28.0)
		var b := one * cos(TAU * (i + 1) / 28.0) + two * sin(TAU * (i + 1) / 28.0)
		for corner: Vector3 in [a * RING, b * RING, b * (RING + thick), a * RING, b * (RING + thick), a * (RING + thick)]:
			_lines.surface_set_color(TINT)
			_lines.surface_add_vertex(at + corner)
