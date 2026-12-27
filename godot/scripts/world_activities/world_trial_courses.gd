extends RefCounted
## Builds the two courses that world_time_trial.gd keeps the time of, right in the open world:
## a loop over the containers and rooftops of a freight yard on the edge of Main Town, and a
## rally ring out along the Red Mesa highway and home over the dirt.
##
## Nothing here is a menu. Going through the painted start arch starts the clock, the waypoint
## that is due burns brighter than the rest, and the time is lettered on a board at the finish.

const Build := preload("res://scripts/world_activities/activity_build.gd")
const Kit := preload("res://scripts/map_kit.gd")
const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Route := preload("res://scripts/world_activities/rally_route.gd")

const DUE := 2.6
const QUIET := 1.3
const FAR := 170.0
const RING := 1.25
const LANE := 6.0


static func raise(trial: Node3D) -> void:
	trial.lit.assign([MeshKit.paint(trial.tint, true, DUE), MeshKit.paint(trial.tint.darkened(0.35), true, QUIET)])
	if trial.kind == trial.Kind.PARKOUR:
		_raise_sprint(trial)
	else:
		_raise_rally(trial)
	light(trial)


## The waypoint that is due burns bright, and the others stay quiet. At rest it is the start.
static func light(trial: Node3D) -> void:
	for i: int in trial._lamps.size():
		# The lamp of the ring's arch is in the list twice, as its start and as its finish.
		var due: bool = trial._lamps[i] == trial._lamps[trial.next_gate + 1 if trial.running() else 0]
		trial._lamps[i].material_override = trial.lit[0 if due else 1]


## A steel arch across the way, lettered for whoever comes towards it. Its lamp joins the others.
static func _arch(trial: Node3D, build: Build, at: Vector3, way: Vector3, half: float, tall: float, title: String, paint: Color, lamp := true) -> void:
	var turn := Basis(Vector3.UP, atan2(-way.x, -way.z))
	for side: float in [-1.0, 1.0]:
		var foot := at + turn.x * side * (half + 0.2)
		build.block(foot + Vector3.UP * (tall * 0.5 - 0.4), Vector3(0.36, tall + 0.8, 0.36), paint, true, turn)
		build.block(foot + Vector3.UP * 0.2, Vector3(0.8, 0.6, 0.8), MeshKit.CONCRETE_DARK, true, turn)
		for y: float in [1.1, 1.7]:
			build.block(foot + Vector3.UP * y, Vector3(0.39, 0.28, 0.39), MeshKit.CREAM, false, turn)
	var beam := at + Vector3.UP * (tall + 0.3)
	build.block(beam, Vector3(half * 2.0 + 0.9, 0.9, 0.34), paint, true, turn)
	build.block(beam + turn.z * 0.16, Vector3(half * 1.5, 0.66, 0.08), MeshKit.CHAR, false, turn)
	Build.lettering(trial, title, beam + turn.z * 0.215, turn, 0.5, MeshKit.WHITE, FAR)
	if lamp:
		var bar := MeshKit.box(trial, at + Vector3.UP * (tall - 0.22), Vector3(half * 2.0, 0.1, 0.16), trial.tint, true, DUE)
		bar.basis = turn
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trial._lamps.append(bar)


## The board at the finish that the times are lettered on.
static func _board(trial: Node3D, build: Build, at: Vector3, yaw: float, scale: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var middle := at + Vector3.UP * (1.0 + 0.95 * scale)
	for side: float in [-1.0, 1.0]:
		build.block(at + turn.x * side * 1.45 * scale + Vector3.UP * (0.5 + 0.9 * scale), Vector3(0.16, 1.8 + 1.8 * scale, 0.16), MeshKit.STEEL_DARK, true, turn)
	build.block(middle, Vector3(3.3 * scale, 1.9 * scale, 0.12), trial.tint, true, turn)
	build.block(middle + turn.z * 0.05, Vector3(3.12 * scale, 1.72 * scale, 0.08), MeshKit.CHAR, false, turn)
	trial._board = Build.lettering(trial, "", middle + turn.z * 0.1, turn, 0.165 * scale, MeshKit.CREAM, 60.0 * scale)
	trial._board.line_spacing = 34.0


static func _gate(trial: Node3D, at: Vector3, way: Vector3, half: float) -> void:
	trial.gates.append(at)
	trial.ways.append(way)
	trial.halves.append(half)


# The sprint

## A freight container or a flat roof to run over: ribbed sides and a dark rim.
static func _roof(build: Build, area: Rect2, top: float, tint: Color) -> void:
	var middle := area.get_center()
	build.block(Vector3(middle.x, top * 0.5 - 0.44, middle.y), Vector3(area.size.x, top + 0.76, area.size.y), tint, false)
	build.block(Vector3(middle.x, top - 0.08, middle.y), Vector3(area.size.x + 0.12, 0.16, area.size.y + 0.12), MeshKit.STEEL_DARK, false)
	build.wall(Vector3(middle.x, top * 0.5 - 0.4, middle.y), Vector3(area.size.x + 0.12, top + 0.8, area.size.y + 0.12))
	for i in int(area.size.x / 1.1):
		build.block(Vector3(area.position.x + 0.55 + i * 1.1, top * 0.5, middle.y), Vector3(0.22, top - 0.3, area.size.y + 0.08), tint.darkened(0.14), false)
	for i in int(area.size.y / 1.1):
		build.block(Vector3(middle.x, top * 0.5, area.position.y + 0.55 + i * 1.1), Vector3(area.size.x + 0.08, top - 0.3, 0.22), tint.darkened(0.14), false)


## Waist high, to be vaulted without slowing down.
static func _hurdle(build: Build, at: Vector3, across: Vector3) -> void:
	build.block(at + Vector3.UP * 0.45, across * (LANE - 0.4) + (Vector3.ONE - across) * Vector3(0.36, 0.9, 0.36), MeshKit.CONCRETE_DARK)
	build.block(at + Vector3.UP * 0.93, across * (LANE - 0.4) + (Vector3.ONE - across) * Vector3(0.42, 0.08, 0.42), MeshKit.AMBER)


## A duct across the lane with just room for a slide under it.
static func _duct(build: Build, at: Vector3, across: Vector3) -> void:
	var along := Vector3(across.z, 0, across.x)
	build.block(at + Vector3.UP * 1.85, across * LANE + along * 1.1 + Vector3.UP * 1.1, MeshKit.STEEL)
	build.block(at + Vector3.UP * 1.34, across * LANE + along * 1.18 + Vector3.UP * 0.1, MeshKit.AMBER, false)
	for side: float in [-1.0, 1.0]:
		build.block(at + across * side * (LANE * 0.5 - 0.12) + Vector3.UP * 0.65, Vector3(0.24, 1.3, 0.24), MeshKit.STEEL_DARK)


static func _hoop(trial: Node3D, at: Vector3, way: Vector3) -> void:
	var hoop := MeshKit.ring(trial, at, trial.tint, RING)
	hoop.rotation.y = atan2(way.x, way.z)
	var glow := hoop.get_child(0) as MeshInstance3D
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trial._lamps.append(glow)
	_gate(trial, at, way, 0.0)


## North through the yard, east over the roofs, up the stack, down the slide and west to the finish.
static func _raise_sprint(trial: Node3D) -> void:
	var build := Build.new()
	var north := Vector3.FORWARD
	var east := Vector3.RIGHT
	trial._kiosk_at = Vector3(-4.6, 0, 1.6)
	trial.start_at = Vector3.ZERO
	trial.start_way = north
	trial.start_half = 2.8
	for lane: Rect2 in [Rect2(-3, -44, 6, 46), Rect2(28, -21.6, 6, 11.6), Rect2(7, -10, 27, 6)]:
		var middle := lane.get_center()
		build.block(Vector3(middle.x, -0.05, middle.y), Vector3(lane.size.x, 0.2, lane.size.y), MeshKit.CONCRETE)
	_arch(trial, build, Vector3.ZERO, north, 2.8, 3.3, "START", MeshKit.TEAL)

	_hurdle(build, Vector3(0, 0.05, -6.5), east)
	_duct(build, Vector3(0, 0.05, -12.5), east)
	_hoop(trial, Vector3(0, 1.35, -15.5), north)
	_hurdle(build, Vector3(0, 0.05, -19.5), east)
	_duct(build, Vector3(0, 0.05, -25.5), east)
	_hoop(trial, Vector3(0, 1.35, -28.5), north)
	_hurdle(build, Vector3(0, 0.05, -34.5), east)
	# Two mantles up, or one pull of the grapple to the amber lip.
	build.block(Vector3(0, 0.55, -45.2), Vector3(4.4, 1.1, 2.6), MeshKit.RUST)
	_roof(build, Rect2(-3.5, -53, 7, 6.5), 3.1, MeshKit.NAVY)
	build.block(Vector3(0, 3.0, -46.42), Vector3(4.0, 0.22, 0.12), MeshKit.AMBER, false)
	_hoop(trial, Vector3(0, 4.4, -49.5), east)
	_roof(build, Rect2(6.4, -53, 7.2, 7), 3.1, MeshKit.RUST)
	build.block(Vector3(10.2, 3.55, -49.5), Vector3(0.9, 0.9, 5.2), MeshKit.CONCRETE)
	build.block(Vector3(10.2, 4.02, -49.5), Vector3(0.96, 0.08, 5.26), MeshKit.AMBER, false)
	_roof(build, Rect2(16.6, -53, 6.6, 7), 3.5, MeshKit.SAND)
	_hoop(trial, Vector3(20, 4.8, -49.5), east)
	_roof(build, Rect2(26.6, -53, 8.4, 7), 2.6, MeshKit.TEAL.darkened(0.2))
	_roof(build, Rect2(28, -45.9, 6, 2.9), 4.2, MeshKit.RUST)
	_roof(build, Rect2(27.8, -42.9, 6.4, 6.9), 5.8, MeshKit.NAVY)
	build.block(Vector3(31, 5.7, -42.98), Vector3(4.0, 0.22, 0.12), MeshKit.AMBER, false)
	_hoop(trial, Vector3(31, 7.1, -39.5), -north)
	# The slide, from the edge of the high roof to the ground.
	var fall := atan2(5.85, 14.0)
	var slope := Basis(Vector3.RIGHT, fall)
	build.block(Vector3(31, 2.9, -29) - slope.y * 0.2, Vector3(4.6, 0.4, 15.2), MeshKit.STEEL, true, slope)
	for side: float in [-1.0, 1.0]:
		build.block(Vector3(31 + side * 2.3, 3.02, -29), Vector3(0.14, 0.3, 15.2), MeshKit.AMBER, true, slope)
		for z: float in [-33.0, -28.0]:
			var under := (-22.0 - z) / 14.0 * 5.85 - 0.4
			build.block(Vector3(31 + side * 1.9, under * 0.5, z), Vector3(0.24, under, 0.24), MeshKit.STEEL_DARK)
	_hurdle(build, Vector3(31, 0.05, -15.5), east)
	_hoop(trial, Vector3(30.5, 1.4, -7), -east)
	_duct(build, Vector3(24.5, 0.05, -7), Vector3.BACK)
	_hurdle(build, Vector3(18.5, 0.05, -7), Vector3.BACK)
	_arch(trial, build, Vector3(11, 0, -7), -east, 2.8, 3.3, "FINISH", MeshKit.GREEN.darkened(0.25))
	_gate(trial, Vector3(11, 0, -7), -east, 2.8)
	_board(trial, build, Vector3(6.6, 0, -11.4), PI * 0.3, 1.0)
	build.commit(trial, "concrete")


# The rally

static func _raise_rally(trial: Node3D) -> void:
	var field := Places.field()
	var build := Build.new()
	var path := Route.gates(field)
	trial._kiosk_at = Vector3(-5.0, 0, 1.0)
	for i in path.size():
		var at: Vector3 = _local(trial, path[i]["at"])
		var flat: Vector2 = path[i]["way"]
		var way := Vector3(flat.x, 0, flat.y).rotated(Vector3.UP, -trial.yaw)
		var half: float = path[i]["half"]
		if i == 0:
			trial.start_at = at
			trial.start_way = way
			trial.start_half = half
			_arch(trial, build, at, way, half, 5.4, "RALLY START / FINISH", MeshKit.ORANGE)
			_board(trial, build, at + way * 12.0 + Vector3(way.z, 0, -way.x) * -11.0, atan2(-way.x, -way.z), 1.7)
			continue
		_gate(trial, at, way, half)
		if i < path.size() - 1:
			_arch(trial, build, at, way, half, 4.6, "CHECKPOINT %d" % i, MeshKit.ORANGE)
	# The last checkpoint is the arch the lap began at.
	trial._lamps.append(trial._lamps[0])
	build.commit(trial, "steel")
	_stake_out(trial, field)


## Where a world spot is, seen from the trial, standing on the ground.
static func _local(trial: Node3D, at: Vector2) -> Vector3:
	return (Vector3(at.x, Places.height_at(at.x, at.y), at.y) - trial.site).rotated(Vector3.UP, -trial.yaw)


## Painted stakes down both sides of the dirt lane, all of them in one draw. A car runs over them.
static func _stake_out(trial: Node3D, field: WorldField) -> void:
	var line := Route.lane(field)
	var stands: Array[Transform3D] = []
	for i in range(1, line.size() - 1):
		if i % 2 == 1 and i > 8 and i < line.size() - 9:
			continue
		var on := (line[i + 1] - line[i - 1]).normalized()
		for side: float in [-1.0, 1.0]:
			var at := line[i] + Vector2(-on.y, on.x) * side * Route.DIRT_HALF
			if field.roads.gap_at(at.x, at.y) > 1.5:
				stands.append(Transform3D(Basis.IDENTITY, _local(trial, at)))
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, 0.45, 0), Vector3(0.12, 1.1, 0.12), MeshKit.CREAM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.86, 0), Vector3(0.16, 0.3, 0.16), MeshKit.ORANGE, Basis.IDENTITY, 0.0)
	var pattern := Node3D.new()
	var stake: MeshInstance3D = kit.commit(pattern, Kit.painted())["main"]
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = stake.mesh
	many.instance_count = stands.size()
	for i in stands.size():
		many.set_instance_transform(i, stands[i])
	var shown := MultiMeshInstance3D.new()
	shown.name = "LaneStakes"
	shown.multimesh = many
	shown.material_override = stake.material_override
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trial.add_child(shown)
	pattern.free()
