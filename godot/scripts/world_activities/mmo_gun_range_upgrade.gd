extends Node3D
## What the Red Mesa gun range has besides its falling steel: a silhouette that runs on a rail
## for practising lead, a lever at the firing line that stands everything up again, and a board
## beside the bays that reads out the shooting. The board is a thing in the world: there is
## nothing on the screen, and it clears itself once the shooter has gone.

const Build := preload("res://scripts/world_activities/activity_build.gd")
const Kit := preload("res://scripts/map_kit.gd")
const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")
const Sounds := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const RAIL_AT := Vector3(0, 0, -25.0)
const RAIL_HIGH := 0.34
const SPAN := 6.0
const SPEED := 3.2
const TURN := 0.97  # Steady along the track, and eased round at both ends.
const HEAD_FROM := 0.42

const LEVER_AT := Vector3(4.0, 0, 0.6)
const LEVER_REACH := 1.7
const BOARD_AT := Vector3(7.1, 2.95, -1.5)
const BAY := Rect2(-9.0, -1.0, 18.0, 5.6)  # x and z of where the shooting is read out.
const BURST_GAP := 2.0
const FORGET := 20.0
## These do not strike the steel where they are aimed, or have no shots to count.
const UNREAD: Array[String] = ["rocket", "saw", "melee", "flame"]

var gun_range: Node3D
var player: Node3D
## The numbers on the board.
var distance := 0.0
var streak := 0
var shots := 0
var hits := 0
var heads := 0
var dps := 0.0
var live := false
var rail_rings := 0
var last_ding := false

var _clock := 0.0
var _rail: AnimatableBody3D
var _hinge: Node3D
var _voice: AudioStreamPlayer3D
var _kick: Tween
var _rang := -1
var _lever: Node3D
var _lever_voice: AudioStreamPlayer3D
var _head_times := 2.0
var _weapon := ""
var _burst_from := 0.0
var _burst_total := 0.0
var _last_hit := -100.0
var _hold := BURST_GAP
var _gone := 0.0
var _header: Label3D
var _values: Label3D
var _shown := ""


func setup(steel_range: Node3D, who: Node3D) -> void:
	name = "GunRangeUpgrade"
	gun_range = steel_range
	player = who
	if who and who.get_script():
		_head_times = float((who.get_script() as Script).get_script_constant_map().get("HEADSHOT", 2.0))


func _ready() -> void:
	var build := Build.new()
	_build_rail(build)
	_build_lever(build)
	_build_board(build)
	build.commit(self, "steel")
	gun_range.other_steel = _struck
	gun_range.shot_judged.connect(_on_shot)
	_move_rail()
	_paint()


func _physics_process(delta: float) -> void:
	if not gun_range.in_earshot():
		if shots > 0:
			clear()
		return
	_clock += delta
	_move_rail()
	if in_bay():
		_gone = 0.0
	elif shots > 0:
		_gone += delta
		if _gone > FORGET:
			clear()
	if live and _clock - _last_hit > _hold:
		live = false
	_paint()


func in_bay() -> bool:
	if player == null:
		return false
	var here: Vector3 = gun_range.to_local(player.global_position)
	return BAY.has_point(Vector2(here.x, here.z)) and here.y > -1.0 and here.y < 3.0


# The rail

func rail_body() -> AnimatableBody3D:
	return _rail


## How far along the track it is at a time, in metres from the middle.
static func rail_place(time: float) -> float:
	return SPAN * asin(TURN * sin(time * PI * SPEED / (2.0 * SPAN))) / asin(TURN)


func _move_rail() -> void:
	_rail.position = RAIL_AT + Vector3(rail_place(_clock), RAIL_HIGH + 0.72, 0)


func _build_rail(build: Build) -> void:
	var reach := SPAN + 0.7
	for z: float in [-0.13, 0.13]:
		build.block(RAIL_AT + Vector3(0, RAIL_HIGH - 0.02, z), Vector3(reach * 2.0, 0.1, 0.06), MeshKit.STEEL, false)
	for i in 6:
		build.block(RAIL_AT + Vector3(lerpf(-reach + 0.2, reach - 0.2, i / 5.0), RAIL_HIGH * 0.5, 0), Vector3(0.14, RAIL_HIGH - 0.06, 0.5), MeshKit.STEEL_DARK, false)
	for side: float in [-1.0, 1.0]:
		build.block(RAIL_AT + Vector3(side * reach, RAIL_HIGH + 0.06, 0), Vector3(0.16, 0.36, 0.5), MeshKit.RED, false)
	build.wall(RAIL_AT + Vector3(0, RAIL_HIGH * 0.5, 0), Vector3(reach * 2.0 + 0.16, RAIL_HIGH, 0.5))
	_rail = AnimatableBody3D.new()
	_rail.name = "RailSteel"
	_rail.sync_to_physics = false
	_rail.collision_layer = 1
	_rail.collision_mask = 0
	_rail.set_meta(&"surface_material", "reinforced_steel")
	add_child(_rail)
	var shape := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size = Vector3(0.56, 1.05, 0.12)
	shape.shape = hull
	shape.position.y = 0.18
	_rail.add_child(shape)
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, -0.6, 0), Vector3(0.7, 0.14, 0.44), MeshKit.RED, Basis.IDENTITY, 0.02)
	kit.commit(_rail, Kit.painted())
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position.y = -0.5
	_rail.add_child(_hinge)
	kit.box(Vector3(0, 0.14, 0), Vector3(0.1, 0.28, 0.05), MeshKit.STEEL_DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.62, 0), Vector3(0.52, 0.72, 0.06), MeshKit.CREAM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.66, 0.02), Vector3(0.24, 0.3, 0.05), MeshKit.RED, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.08, 0), Vector3(0.28, 0.28, 0.06), MeshKit.GOLD, Basis.IDENTITY, 0.0)
	kit.commit(_hinge, Kit.painted())
	_voice = _speaker(_rail, 24.0, 150.0)


func _speaker(into: Node3D, size: float, far: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = "Effects"
	voice.unit_size = size
	voice.max_distance = far
	into.add_child(voice)
	return voice


## Asked by the range about an impact on none of its own steel.
func _struck(at: Vector3, collider: Object) -> Dictionary:
	var local := _rail.to_local(at)
	# It may have run on a little since the round left.
	if collider != _rail and (absf(local.x) > 0.36 or local.y < -0.4 or local.y > 0.78 or absf(local.z) > 0.16):
		return {}
	var head := local.y > HEAD_FROM
	if _rang != Engine.get_physics_frames():  # Once for all the pellets of a shell.
		_rang = Engine.get_physics_frames()
		_ring(head)
	return {"head": head, "body": _rail}


## It rocks back on its spring and rides on.
func _ring(head: bool) -> void:
	rail_rings += 1
	last_ding = head
	_voice.stream = Sounds.cue("steel_ding" if head else "steel_ring")
	_voice.play()
	if _kick:
		_kick.kill()
	_kick = create_tween()
	_kick.tween_property(_hinge, "rotation:x", deg_to_rad(-34.0 if head else -24.0), 0.06)
	_kick.tween_property(_hinge, "rotation:x", 0.0, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)


# The lever

func lever_at() -> Vector3:
	return gun_range.site + LEVER_AT.rotated(Vector3.UP, gun_range.yaw)


func offer(here: Vector3) -> Dictionary:
	var at := lever_at()
	if Vector2(here.x - at.x, here.z - at.z).length() > LEVER_REACH or absf(here.y - at.y) > 2.6:
		return {}
	if gun_range.mode == gun_range.Mode.LIVE or gun_range.mode == gun_range.Mode.COUNT:
		return {}
	return {"text": "Reset Targets", "act": "reset"}


func pull() -> bool:
	if not gun_range.reset_targets():
		return false
	clear()
	_lever_voice.play()
	var swing := create_tween()
	swing.tween_property(_lever, "rotation:x", deg_to_rad(38.0), 0.14)
	swing.tween_property(_lever, "rotation:x", deg_to_rad(-32.0), 0.35)
	return true


func _build_lever(build: Build) -> void:
	build.block(LEVER_AT + Vector3.UP * 0.5, Vector3(0.34, 0.9, 0.34), MeshKit.STEEL_DARK)
	build.block(LEVER_AT + Vector3(0, 0.7, 0.18), Vector3(0.24, 0.24, 0.03), MeshKit.AMBER, false)
	_lever = Node3D.new()
	_lever.name = "Lever"
	_lever.position = LEVER_AT + Vector3.UP * 0.95
	_lever.rotation.x = deg_to_rad(-32.0)
	add_child(_lever)
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, 0.22, 0), Vector3(0.05, 0.48, 0.05), MeshKit.STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.5, 0), Vector3(0.2, 0.1, 0.1), MeshKit.RED, Basis.IDENTITY, 0.02)
	kit.commit(_lever, Kit.painted(), ["main"])
	_lever_voice = _speaker(_lever, 6.0, 40.0)
	_lever_voice.stream = Sounds.cue("clank")


# The board

func clear() -> void:
	distance = 0.0
	streak = 0
	shots = 0
	hits = 0
	heads = 0
	dps = 0.0
	live = false
	_gone = 0.0
	_burst_total = 0.0
	_last_hit = -100.0
	_paint()


func headshot_share() -> int:
	return roundi(100.0 * heads / maxf(hits, 1.0))


## One round or shell. Only what is fired from the bays is read out.
func _on_shot(landed: Array[Dictionary]) -> void:
	if not in_bay():
		return
	var weapon := String(player.get("weapon"))
	var gun := Weapons.spec(weapon)
	if String(gun.get("mode", "")) in UNREAD:
		return
	shots += 1
	if landed.is_empty():
		streak = 0
		_paint()
		return
	var each := float(gun.get("damage", 1.0))
	var amount := 0.0
	var head := false
	for row in landed:
		amount += each * int(row["pellets"]) * (_head_times if row["head"] else 1.0)
		head = head or row["head"]
		distance = row["away"]
	hits += 1
	streak += 1
	heads += int(head)
	# A lone hit has an honest rate too: what the gun would do at its own pace.
	var cycle := Weapons.cycle_time(weapon)
	_hold = maxf(BURST_GAP, cycle * 1.6)
	if weapon != _weapon or _clock - _last_hit > _hold:
		_burst_from = _clock
		_burst_total = 0.0
	_weapon = weapon
	_last_hit = _clock
	_burst_total += amount
	dps = _burst_total / maxf(_clock - _burst_from + cycle, 0.01)
	live = true
	_paint()


func _build_board(build: Build) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(-20.0))
	build.block(Vector3(8.55, 1.95, -1.95), Vector3(0.18, 3.9, 0.18), MeshKit.STEEL_DARK)
	build.block(BOARD_AT, Vector3(3.0, 1.9, 0.12), MeshKit.STEEL, true, turn)
	build.block(BOARD_AT + turn.z * 0.05, Vector3(2.84, 1.74, 0.08), MeshKit.CHAR, false, turn)
	build.block(BOARD_AT + turn * Vector3(0, 0.5, 0.1), Vector3(2.64, 0.03, 0.02), MeshKit.AMBER, false, turn)
	_header = Build.lettering(self, "", BOARD_AT + turn * Vector3(0, 0.68, 0.1), turn, 0.2, MeshKit.AMBER, 32.0)
	var names := Build.lettering(self, "LAST SHOT\nHIT STREAK\nHEADSHOTS\nLIVE DPS", BOARD_AT + turn * Vector3(-1.3, -0.18, 0.1), turn, 0.22, MeshKit.CREAM, 32.0)
	names.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_values = Build.lettering(self, "", BOARD_AT + turn * Vector3(1.3, -0.18, 0.1), turn, 0.22, MeshKit.LED, 32.0)
	_values.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func board_text() -> String:
	return _values.text


## Lettered anew only when it says something else.
func _paint() -> void:
	var said := "--\n--\n--\n--"
	if shots > 0:
		said = "%s\n%d\n%s\n%s" % ["%.1f m" % distance if hits > 0 else "--", streak, "%d%%" % headshot_share() if hits > 0 else "--", "%.1f" % dps if hits > 0 else "--"]
	var status: String = gun_range.status()
	if said + status + str(live) == _shown:
		return
	_shown = said + status + str(live)
	_values.text = said
	_values.modulate = MeshKit.LED if live or shots == 0 else MeshKit.CREAM
	_header.text = status
