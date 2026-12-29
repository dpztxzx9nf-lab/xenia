extends Node3D
## The power line beside every highway: wooden poles with two crossarms and insulators, wires that
## sag between them, and a streetlamp on every other pole out in the country.
##
## Poles are drawn in crowds of a few hundred metres, and wires as one mesh for each crowd. Every
## pole is solid. A lamp breaks to any shot and is mended after a while, as in town; only the few
## nearest really light the ground.
##
## Each pole has health and a state: damage_pole() wears it, knock_pole() topples it, snaps the
## wires and cuts power to the lamps further along that feeder, and mend_pole() stands it up again.
##
## This node lies over the zone, so a place in here is a place in world metres.

signal pole_damaged(index: int, health: float)
signal pole_changed(index: int, state: State)
signal lamp_shattered(index: int)

const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Lamp := preload("res://scripts/world_gen/density/pole_lamp.gd")
const Rail := preload("res://scripts/world_gen/density/rail_loop_builder.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Tier := PoiBuilder.Tier

enum State { STANDING, LEANING }

const HEALTH := 100.0
const TALL := 9.4
const CROWD := 12  # Poles in one crowd.
const SEEN_FROM := 900.0
const TRIM_SEEN := 220.0
const WIRES_SEEN := 520.0
const LEAN := deg_to_rad(13.0)
const TOPPLE := deg_to_rad(78.0)
const TOPPLE_TIME := 0.48
const LOOK_EVERY := 0.25
const REAL_LIGHTS := 3
const REAL_REACH := 70.0
const SHOT_REACH := 220.0
const LAMPS_SEEN := 700.0
const WIRE := Color("2c2f36")
const TAR := Color("7c5a43")  # Old creosote.
const ARM := Color("94765a")
const FOOT := Color("665446")
## Where the wires are tied, in a pole's own space: +x is towards the road.
const TIES: Array[Vector3] = [Vector3(-1.1, 9.06, 0), Vector3(0.45, 9.06, 0), Vector3(1.1, 9.06, 0), Vector3(-0.75, 7.9, 0), Vector3(0.75, 7.9, 0)]
const SAG := 1.15  # For a span of fifty metres.
const LENGTHS := 8

var plan: Plan
## {index, at, frame, body, state, health, lamp, crowd, slot, powered, fall, fallen}
var poles: Array[Dictionary] = []
var leaning := 0  # How many of them are down now.
var lamps: Array[Lamp] = []
var wires: Array[MeshInstance3D] = []

var _zone: Node3D
var _player: Node3D
var _crowds: Array[Array] = []  # The MultiMeshInstance3Ds that share a crowd's transforms.
var _since := 0.0  # Since the broken lamps were last looked at.
var _wait := 0.0


func setup(zone: Node3D, player: Node3D, layout: Plan) -> void:
	name = "PowerPoles"
	_zone = zone
	_player = player
	plan = layout


func _ready() -> void:
	for i in plan.poles.size():
		_plant(i)
	var pole := _draw_pole(false)
	var trim := _draw_pole(true)
	for from in range(0, poles.size(), CROWD):
		_crowd(from, mini(from + CROWD, poles.size()), pole, trim)
	for from in range(0, plan.spans.size(), CROWD):
		_string(plan.spans.slice(from, from + CROWD))


func _process(delta: float) -> void:
	if leaning > 0:
		for pole in poles:
			if pole["state"] == State.LEANING and float(pole["fall"]) < 1.0:
				pole["fall"] = minf(float(pole["fall"]) + delta / TOPPLE_TIME, 1.0)
				_tilt(pole["index"], lerpf(LEAN, TOPPLE, float(pole["fall"])))
	_since += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		for lamp in lamps:
			if lamp.broken:
				lamp.left -= _since
				if lamp.left <= 0.0 and poles[lamp.get_meta(&"pole")]["state"] == State.STANDING and poles[lamp.get_meta(&"pole")]["powered"]:
					lamp.mend()
		_since = 0.0
		refresh_lamps()


func force_update() -> void:
	for pole in poles:
		(pole["body"] as Node3D).force_update_transform()
	for lamp in lamps:
		lamp.force_update_transform()


# Putting it up

func _plant(i: int) -> void:
	var row := plan.poles[i]
	var out: Vector3 = row["out"]
	var frame := Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), row["at"])
	var body := StaticBody3D.new()
	body.name = "Pole%d" % i
	body.set_meta(&"surface", "wood")
	body.set_meta(&"pole", i)
	body.transform = frame
	var holder := CollisionShape3D.new()
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.18
	trunk.height = TALL + 0.6
	holder.shape = trunk
	holder.position.y = TALL * 0.5 - 0.3
	body.add_child(holder)
	add_child(body)
	var lamp: Lamp = null
	if row["lamp"]:
		lamp = Lamp.new()
		lamp.hang(row["at"], out)
		lamp.set_meta(&"pole", i)
		add_child(lamp)
		lamp.ground(lamp.spot, Vector3.UP)
		lamp.shattered.connect(func(_which: Node3D, _at: Vector3, _down: Vector3) -> void: lamp_shattered.emit(i))
		lamps.append(lamp)
	poles.append({"index": i, "at": row["at"], "frame": frame, "body": body, "state": State.STANDING, "health": HEALTH, "lamp": lamp, "crowd": i / CROWD, "slot": i % CROWD, "powered": true, "fall": 0.0, "fallen": Vector3.ZERO})


func _crowd(from: int, to: int, pole: Mesh, trim: Mesh) -> void:
	var middle := Vector3.ZERO
	for i in range(from, to):
		middle += poles[i]["at"] / (to - from)
	var sheets: Array = []
	for part: Array in [[pole, SEEN_FROM, "Poles"], [trim, TRIM_SEEN, "Trim"]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = part[0]
		many.instance_count = to - from
		for i in range(from, to):
			var frame: Transform3D = poles[i]["frame"]
			many.set_instance_transform(i - from, Transform3D(frame.basis, frame.origin - middle))
		var shown := MultiMeshInstance3D.new()
		shown.name = "%s%d" % [part[2], from / CROWD]
		shown.multimesh = many
		shown.position = middle
		# Counted from the middle of the crowd, so its far half needs the rest.
		shown.visibility_range_end = part[1] + CROWD * 24.0
		if part[0] == trim:
			shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shown)
		sheets.append(shown)
	_crowds.append(sheets)


## A tarred trunk with its crossarms. The trim is what only shows close by.
func _draw_pole(trim: bool) -> Mesh:
	var b := PoiBuilder.new(_zone.field, {"x": 0.0, "z": 0.0, "height": 0.0})
	b.use(Tier.DETAIL)
	if not trim:
		var was := b.clad(Surface.Kind.WOOD)
		b.turned([Vector2(0.2, -1.2), Vector2(0.19, 0.9), Vector2(0.135, TALL), Vector2(0, TALL + 0.05)], 10, [FOOT, TAR, TAR])
		b.box(Vector3(0, 8.8, 0.16), Vector3(2.6, 0.17, 0.13), ARM)
		b.box(Vector3(0, 7.64, 0.16), Vector3(1.9, 0.17, 0.13), ARM)
		b.clad(was)
		for tie in TIES:
			b.box(tie + Vector3(0, -0.1, 0.16), Vector3(0.05, 0.2, 0.05), P.STEEL_DARK)
		return Rail._mesh_of(b)
	for row: Array in [[8.8, 0.95, 8.15], [7.64, 0.7, 7.05]]:
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(way * row[1], row[0] - 0.06, 0.24), Vector3(way * 0.08, row[2], 0.18), 0.05, 0.03, P.STEEL_DARK)
		# The bolt through the trunk, and iron ends on the arm.
		b.box(Vector3(0, row[0], 0.24), Vector3(0.09, 0.09, 0.05), P.STEEL_DARK)
	for tie in TIES:
		b.turned([Vector2(0.1, -0.16), Vector2(0.05, -0.1), Vector2(0.09, -0.05), Vector2(0.04, 0.02), Vector2(0, 0.04)], 10, [P.TEAL], tie + Vector3(0, 0.02, 0.16))
	# A number plate, a band of tin against squirrels, and the pegs that linemen climb.
	b.box(Vector3(0.2, 1.75, 0), Vector3(0.03, 0.32, 0.2), P.MUSTARD)
	b.turned([Vector2(0.185, 2.3), Vector2(0.182, 2.75)], 10, [P.STEEL])
	b.turned([Vector2(0.16, TALL - 0.06), Vector2(0.16, TALL + 0.05), Vector2(0, TALL + 0.1)], 10, [P.STEEL_DARK])
	# A strip over the wire that runs to earth.
	b.bar(Vector3(-0.19, 0, 0.04), Vector3(-0.15, 7.4, 0.04), 0.05, 0.04, ARM)
	for k in 8:
		var way := 1.0 if k % 2 else -1.0
		b.bar(Vector3(0, 3.2 + k * 0.5, way * 0.1), Vector3(0, 3.2 + k * 0.5, way * 0.34), 0.03, 0.03, P.STEEL_DARK)
	return Rail._mesh_of(b)


## Wires for a run of spans in one mesh. Each is a strip on edge crossed with a flat one, so it
## shows from the road and from below.
func _string(spans: Array[Vector2i]) -> void:
	if spans.is_empty():
		return
	var middle: Vector3 = poles[spans[spans.size() / 2].x]["at"]
	var shown := MeshInstance3D.new()
	shown.name = "Wires%d" % wires.size()
	shown.position = middle
	shown.set_meta(&"spans", spans)
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.visibility_range_end = WIRES_SEEN + CROWD * 24.0
	add_child(shown)
	wires.append(shown)
	_draw_wires(shown)


func _draw_wires(shown: MeshInstance3D) -> void:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	var spans: Array[Vector2i] = shown.get_meta(&"spans")
	for span in spans:
		for tie in TIES:
			var hold := tie + Vector3(0, 0.06, 0.16)
			var from := _tied(span.x, hold)
			var to := _tied(span.y, hold)
			var snapped: bool = poles[span.x]["state"] == State.LEANING or poles[span.y]["state"] == State.LEANING
			if snapped:
				# The span parts: each standing end hangs a stub, and the live wire lies by the fallen pole.
				if poles[span.x]["state"] == State.STANDING:
					_ribbon(spots, normals, order, from, from + Vector3.DOWN * 2.4 + (to - from).slide(Vector3.UP).normalized() * 1.1, shown.position, 0.55)
				if poles[span.y]["state"] == State.STANDING:
					_ribbon(spots, normals, order, to, to + Vector3.DOWN * 2.4 + (from - to).slide(Vector3.UP).normalized() * 1.1, shown.position, 0.55)
				var fallen: Vector3 = poles[span.x]["at"] if poles[span.x]["state"] == State.LEANING else poles[span.y]["at"]
				_ribbon(spots, normals, order, fallen + Vector3.UP * 0.18, fallen + Vector3.UP * 0.12 + (to - from).slide(Vector3.UP).normalized() * 3.4, shown.position, 0.08)
				continue
			_ribbon(spots, normals, order, from, to, shown.position, SAG * pow(from.distance_to(to) / 50.0, 2.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _wire_paint())
	shown.mesh = mesh


static var _paint: StandardMaterial3D


static func _wire_paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.albedo_color = WIRE
		_paint.roughness = 1.0
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _paint


func _ribbon(spots: PackedVector3Array, normals: PackedVector3Array, order: PackedInt32Array, from: Vector3, to: Vector3, origin: Vector3, sag: float) -> void:
	var wide := (to - from).cross(Vector3.UP)
	wide = wide.normalized() * 0.022 if wide.length() > 0.001 else Vector3.RIGHT * 0.022
	for thick: Vector3 in [Vector3.UP * 0.022, wide]:
		var first := spots.size()
		for k in LENGTHS + 1:
			var part := float(k) / LENGTHS
			var at := from.lerp(to, part) + Vector3.DOWN * sag * 4.0 * part * (1.0 - part) - origin
			spots.append(at - thick)
			spots.append(at + thick)
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
		for k in LENGTHS:
			var a := first + k * 2
			order.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


func _tied(i: int, hold: Vector3) -> Vector3:
	return (poles[i]["frame"] as Transform3D) * hold


# After dark

## Bring every lamp up to the hour, and give real light to the few nearest.
func refresh_lamps() -> void:
	var power: float = _zone.atmosphere.get_light_trigger_factor()
	Lamp.shine(power)
	var here := to_local(_player.global_position)
	var near: Array[Lamp] = []
	for lamp in lamps:
		var gap := lamp.position.distance_to(here)
		lamp.reachable(gap < SHOT_REACH)
		if gap < REAL_REACH and not lamp.broken and poles[lamp.get_meta(&"pole")]["powered"]:
			near.append(lamp)
	near.sort_custom(func(a: Lamp, b: Lamp) -> bool: return a.position.distance_squared_to(here) < b.position.distance_squared_to(here))
	near.resize(mini(near.size(), REAL_LIGHTS))
	for lamp in lamps:
		var gap := lamp.position.distance_to(here)
		if gap >= LAMPS_SEEN and not lamp.visible:
			continue  # It is brought up to the hour when it comes back in sight.
		lamp.visible = gap < LAMPS_SEEN
		var live: bool = poles[lamp.get_meta(&"pole")]["powered"]
		lamp.glow(power if live else 0.0, live and lamp in near, 1.0 - smoothstep(REAL_REACH * 0.7, REAL_REACH, gap))


# What may happen to a pole

## The pole nearest a place in here, or -1 if none is within `reach`.
func pole_near(at: Vector3, reach := 3.0) -> int:
	var best := -1
	for pole in poles:
		var gap := Vector2(pole["at"].x - at.x, pole["at"].z - at.z).length()
		if gap < reach:
			reach = gap
			best = pole["index"]
	return best


## Wear a pole down. It goes over when nothing is left of it. True if this was the end of it.
func damage_pole(i: int, amount: float, way := Vector3.ZERO) -> bool:
	if i < 0 or i >= poles.size() or poles[i]["state"] != State.STANDING or not is_finite(amount) or amount <= 0.0:
		return false
	poles[i]["health"] = maxf(poles[i]["health"] - amount, 0.0)
	pole_damaged.emit(i, poles[i]["health"])
	if poles[i]["health"] > 0.0:
		return false
	return knock_pole(i, way)


## Lean a pole over, away from the blow, then topple it. Its lamp goes out and the feeder
## downstream of it loses power.
func knock_pole(i: int, way := Vector3.ZERO) -> bool:
	if i < 0 or i >= poles.size() or poles[i]["state"] != State.STANDING:
		return false
	var pole := poles[i]
	var flat := way.slide(Vector3.UP)
	flat = flat.normalized() if flat.length() > 0.05 else -(plan.poles[i]["out"] as Vector3)
	pole["state"] = State.LEANING
	leaning += 1
	pole["health"] = 0.0
	pole["fall"] = 0.0
	pole["fallen"] = flat
	_tilt(i, LEAN)
	var lamp: Lamp = pole["lamp"]
	if lamp:
		if not lamp.broken:
			lamp.take_hit(1.0)
		lamp.left = INF
	_cut_feeder(i)
	pole_changed.emit(i, State.LEANING)
	return true


func mend_pole(i: int) -> void:
	if i < 0 or i >= poles.size():
		return
	var pole := poles[i]
	pole["health"] = HEALTH
	if pole["state"] == State.STANDING:
		_restore_feeders()
		return
	pole["state"] = State.STANDING
	leaning -= 1
	pole["fall"] = 0.0
	pole["fallen"] = Vector3.ZERO
	var out: Vector3 = plan.poles[i]["out"]
	_place(i, Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), pole["at"]))
	if pole["lamp"]:
		(pole["lamp"] as Lamp).mend()
	_restore_feeders()
	pole_changed.emit(i, State.STANDING)


## True while this pole's lamp still has a live feeder.
func lamp_powered(i: int) -> bool:
	return i >= 0 and i < poles.size() and bool(poles[i]["powered"])


## Poles further along the same highway feeder, until a gap in the wires.
func downstream(i: int) -> Array[int]:
	var found: Array[int] = []
	if i < 0 or i >= poles.size():
		return found
	var road: StringName = plan.poles[i]["road"]
	var prev := i
	for j in range(i + 1, poles.size()):
		if plan.poles[j]["road"] != road:
			break
		if not _joined(prev, j):
			break
		found.append(j)
		prev = j
	return found


func _joined(a: int, b: int) -> bool:
	for span in plan.spans:
		if (span.x == a and span.y == b) or (span.x == b and span.y == a):
			return true
	return false


func _cut_feeder(i: int) -> void:
	poles[i]["powered"] = false
	for j in downstream(i):
		poles[j]["powered"] = false
	_wait = 0.0


func _restore_feeders() -> void:
	for pole in poles:
		pole["powered"] = pole["state"] == State.STANDING
	for pole in poles:
		if pole["state"] != State.STANDING:
			for j in downstream(pole["index"]):
				poles[j]["powered"] = false
	_wait = 0.0


func _tilt(i: int, angle: float) -> void:
	var pole := poles[i]
	var flat: Vector3 = pole["fallen"]
	if flat.length() < 0.05:
		flat = -(plan.poles[i]["out"] as Vector3)
	var out: Vector3 = plan.poles[i]["out"]
	var upright := Basis(out, Vector3.UP, out.cross(Vector3.UP))
	_place(i, Transform3D(Basis(Vector3.UP.cross(flat).normalized(), angle) * upright, pole["at"]))


func _place(i: int, frame: Transform3D) -> void:
	var pole := poles[i]
	var was: Transform3D = pole["frame"]
	pole["frame"] = frame
	(pole["body"] as Node3D).transform = frame
	for shown: MultiMeshInstance3D in _crowds[pole["crowd"]]:
		shown.multimesh.set_instance_transform(pole["slot"], Transform3D(frame.basis, frame.origin - shown.position))
	if pole["lamp"]:
		var lamp: Lamp = pole["lamp"]
		lamp.transform = frame * was.affine_inverse() * lamp.transform
	for shown in wires:
		var spans: Array[Vector2i] = shown.get_meta(&"spans")
		if spans.any(func(span: Vector2i) -> bool: return span.x == i or span.y == i):
			_draw_wires(shown)
