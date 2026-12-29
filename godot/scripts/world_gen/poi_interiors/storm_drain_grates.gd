extends Node3D
## Street-level iron storm-drain grates and concrete culvert mouths.
##
## Each one is a real solid: the grate is the lid of a catch basin, the culvert is a short
## walkable mouth in a grassy bank. [E] pulls the iron aside and climbs down into the tunnels of
## storm_drains.gd, which hears of it from here.

signal entered(body: StaticBody3D)

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier

const REACH := 2.0
const IRON := Color("4a525c")
const IRON_DARK := Color("2c3238")
const SHAFT := Color("0d1114")
const WET := Color("5d5b5c")
## The bank is the colour of the ground round it: grass, unless it stands somewhere dry.
const TURF := Color("86a52e")
const EARTH: Dictionary[StringName, Color] = {&"desert_rose_motel": Color("e07a45"), &"airfield": Color("c2946c"), &"kelp_bay_port": Color("c2946c")}
## The lid of a street grate turns on this, as far as OPEN.
const HINGE := Vector3(0, 0.135, -0.31)
const OPEN := deg_to_rad(-104.0)
## A culvert: half its opening, half its headwall and how tall that is, and where it stands.
const MOUTH := 1.07
const WALL := 2.15
const TALL := 2.75
const FRONT := 0.9
const CREST := 1.75  # Half the level top of the bank over it,
const FOOT := 4.5  # and how far out it meets the ground.

var grates: Array[StaticBody3D] = []
var culverts: Array[StaticBody3D] = []

var _grate: PoiBuilder
var _grate_lid: PoiBuilder
var _culverts: Dictionary[Color, PoiBuilder] = {}  # By the ground they stand in.
var _tiers := {}  # What is drawn of each, to be copied.


func build(lod: Lod) -> void:
	name = "StormDrains"
	for row in Sites.GRATES:
		var grate := _make_grate(row)
		add_child(grate)
		grates.append(grate)
		if lod:
			lod.watch_drain(grate)
	for row in Sites.CULVERTS:
		var mouth := _make_culvert(row)
		add_child(mouth)
		culverts.append(mouth)
		if lod:
			lod.watch_drain(mouth)


func all() -> Array[StaticBody3D]:
	var found: Array[StaticBody3D] = []
	found.append_array(grates)
	found.append_array(culverts)
	return found


func nearest(at: Vector3) -> StaticBody3D:
	var best: StaticBody3D = null
	var best_gap := REACH
	for body in all():
		var gap := Vector2(body.global_position.x - at.x, body.global_position.z - at.z).length()
		if gap < best_gap and absf(body.global_position.y - at.y) < 2.2:
			best_gap = gap
			best = body
	return best


func words_for(_body: StaticBody3D) -> String:
	return "Enter Storm Drain"


func use(body: StaticBody3D) -> void:
	body.set_meta(&"inspected", true)
	body.set_meta(&"rattles", int(body.get_meta(&"rattles", 0)) + 1)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, body.global_position, 14.0, body)
	var lid := body.get_node_or_null("Lid") as Node3D
	if lid:
		var swing := create_tween()
		swing.tween_property(lid, "rotation:x", OPEN, 0.24).set_trans(Tween.TRANS_CUBIC)
		swing.tween_interval(0.9)
		swing.tween_property(lid, "rotation:x", 0.0, 0.25).set_trans(Tween.TRANS_CUBIC)
	entered.emit(body)


func _make_grate(row: Array) -> StaticBody3D:
	var body := _stand(row, "StormGrate", &"grate", "metal")
	if _grate == null:
		_grate = _drawn_by(_draw_grate)
		_grate_lid = _drawn_by(_draw_lid)
	_put(body, _grate)
	# Hinged along its back edge.
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = HINGE
	body.add_child(lid)
	_put(lid, _grate_lid)
	_shape(body, Vector3(0, 0.0, 0), Vector3(1.5, 0.28, 1.12))
	return body


func _make_culvert(row: Array) -> StaticBody3D:
	var body := _stand(row, "CulvertMouth", &"culvert", "stone")
	var earth: Color = EARTH.get(row[0], TURF)
	if not _culverts.has(earth):
		_culverts[earth] = _drawn_by(_draw_culvert.bind(earth))
	_put(body, _culverts[earth])
	for piece in _culverts[earth].solids:
		var holder := CollisionShape3D.new()
		holder.shape = PoiStreamer.shape_of(piece)
		holder.transform = piece["xf"]
		body.add_child(holder)
	return body


func _stand(row: Array, named: String, kind: StringName, surface: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = named
	body.set_meta(&"kind", kind)
	body.set_meta(&"pad", row[0])
	body.set_meta(&"inspected", false)
	body.set_meta(&"surface", surface)
	body.collision_layer = 1
	body.position = Places.stand([row[0], row[1], row[2]])
	body.rotation.y = deg_to_rad(row[3])
	return body


## Every grate is the same casting, so it is drawn once and its meshes are shared.
func _drawn_by(draw: Callable) -> PoiBuilder:
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	draw.call(b)
	return b


func _put(into: Node3D, b: PoiBuilder) -> void:
	for part: int in [PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		if not _tiers.has(b):
			_tiers[b] = {}
		if not _tiers[b].has(part):
			_tiers[b][part] = PoiStreamer._make_tier(b, part)
		var shown: Node3D = _tiers[b][part].duplicate()
		for piece: Node in shown.get_children():
			piece.set_meta(&"lod", &"detail" if part == PoiBuilder.DRAW_DETAIL else &"shell")
		into.add_child(shown)


func _exit_tree() -> void:
	for tiers: Dictionary in _tiers.values():
		for shown: Node in tiers.values():
			shown.free()
	_tiers.clear()


## A catch basin: a cast collar that slopes to the ground, a rim let into it, and the dark shaft.
static func _draw_grate(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	var low := Vector2(0.86, 0.66)
	var high := Vector2(0.72, 0.52)
	var hole := Vector2(0.53, 0.33)
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		var across := k % 2 == 1
		var foot := Vector2(low.y, low.x) if across else low
		var top := Vector2(high.y, high.x) if across else high
		var lip := Vector2(hole.y, hole.x) if across else hole
		var ring := func(size: Vector2, y: float) -> Array: return [turn * Vector3(-size.x, y, size.y), turn * Vector3(size.x, y, size.y)]
		var rows := [ring.call(foot, -0.3), ring.call(foot, 0.03), ring.call(top, 0.14), ring.call(lip, 0.14)]
		for n in 3:
			b.face([rows[n][0], rows[n][1], rows[n + 1][1], rows[n + 1][0]], Vector3(0, -1.5, 0), P.CONCRETE if n == 2 else P.CONCRETE_DARK)
		b.face([rows[3][0], rows[3][1], turn * Vector3(lip.x, 0.04, lip.y), turn * Vector3(-lip.x, 0.04, lip.y)], turn * Vector3(0, 0.1, 4), IRON_DARK)
	b.box(Vector3(0, 0.035, 0), Vector3(1.06, 0.01, 0.66), SHAFT)
	b.use(Tier.DETAIL)
	# The top rungs of the ladder, and the iron rim that the lid lies in.
	for x: float in [-0.2, 0.2]:
		b.box(Vector3(x, 0.07, -0.24), Vector3(0.04, 0.06, 0.04), P.STEEL_DARK)
	b.box(Vector3(0, 0.085, -0.24), Vector3(0.4, 0.03, 0.03), P.STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0, 0.14, side * 0.345), Vector3(1.14, 0.024, 0.05), P.STEEL_DARK)
		b.box(Vector3(side * 0.545, 0.14, 0), Vector3(0.05, 0.024, 0.64), P.STEEL_DARK)
	# Two paint marks that say where it is, and the gravel that has washed up against it.
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.63, 0.141, 0), Vector3(0.07, 0.01, 0.9), P.MUSTARD)
	for k in 11:
		var turn := k * 2.4
		var far := 0.98 + 0.18 * absf(sin(k * 1.7))
		b.boulder(Vector3(cos(turn) * far, 0.02, sin(turn) * far * 0.8), Vector3(0.09, 0.05, 0.08) * (0.7 + 0.5 * absf(sin(k * 3.1))), P.STONE, P.STONE_LIGHT, k, 0)
	b.clad(was)


## The lid from its hinge: a frame, bars on edge between it, and a hole for the hook.
static func _draw_lid(b: PoiBuilder) -> void:
	b.use(Tier.DETAIL)
	b.push(0, 0, -HINGE.z)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0, 0, side * 0.29), Vector3(1.02, 0.05, 0.05), IRON)
		b.box(Vector3(side * 0.485, 0, 0), Vector3(0.05, 0.05, 0.54), IRON)
	b.box(Vector3.ZERO, Vector3(0.92, 0.036, 0.05), IRON)
	for k in 13:
		b.box(Vector3(-0.42 + k * 0.07, 0.002, 0), Vector3(0.026, 0.044, 0.54), IRON)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.34, 0, -0.32), Vector3(0.12, 0.05, 0.05), IRON_DARK)
	b.pop()


## The end of a storm drain where it comes out of a bank: an arched barrel with an iron gate a
## little way in, a headwall with two wings that hold the earth back, and a stone apron.
static func _draw_culvert(b: PoiBuilder, earth: Color) -> void:
	var spring := 1.3
	var arch: Array[Vector2] = [Vector2(-MOUTH, 0.12), Vector2(-MOUTH, spring)]
	for k in range(1, 10):
		var turn := PI * k / 10.0
		arch.append(Vector2(-cos(turn) * MOUTH, spring + sin(turn) * 0.76))
	arch.append_array([Vector2(MOUTH, spring), Vector2(MOUTH, 0.12)] as Array[Vector2])
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	# The barrel, seen from inside. Its walls are as thick as they always were.
	for k in arch.size() - 1:
		var from := arch[k]
		var to := arch[k + 1]
		var middle := (from + to) * 0.5
		var out := middle + (middle - Vector2(0, 1.0)).normalized()
		b.face([Vector3(from.x, from.y, FRONT), Vector3(to.x, to.y, FRONT), Vector3(to.x, to.y, -2.2), Vector3(from.x, from.y, -2.2)], Vector3(out.x, out.y, -0.7), P.CONCRETE_DARK)
		# The headwall over it.
		var wide := Vector2(WALL * signf(from.x) if absf(from.x) > 0.01 else 0.0, TALL)
		var edge := Vector2(WALL * signf(to.x) if absf(to.x) > 0.01 else 0.0, TALL)
		if k == 0 or k == arch.size() - 2:
			wide.y = from.y
			edge.y = to.y
		elif k == 1 or k == arch.size() - 3:
			# Its two upper corners.
			if k == 1:
				wide = Vector2(-WALL, from.y)
			else:
				edge = Vector2(WALL, to.y)
		b.face([Vector3(from.x, from.y, FRONT), Vector3(to.x, to.y, FRONT), Vector3(edge.x, edge.y, FRONT), Vector3(wide.x, wide.y, FRONT)], Vector3(0, 1, -3), P.CONCRETE)
		# A ring of cut stones round the mouth.
		if k > 0 and k < arch.size() - 2:
			var line := to - from
			b.box(Vector3(middle.x, middle.y, FRONT + 0.03) + Vector3((middle - Vector2(0, spring)).normalized().x, (middle - Vector2(0, spring)).normalized().y, 0) * 0.13, Vector3(line.length() + 0.05, 0.26, 0.1), P.STONE_LIGHT if k % 2 else P.STONE, Basis(Vector3.BACK, line.angle()))
	b.box(Vector3(0, -0.24, -0.65), Vector3(MOUTH * 2.0, 0.72, 3.1), P.CONCRETE_DARK)
	b.box(Vector3(0, 0.121, -0.65), Vector3(0.5, 0.004, 3.1), WET)
	b.box(Vector3(0, 1.05, -2.2), Vector3(2.2, 2.1, 0.12), SHAFT)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (MOUTH + WALL) * 0.5, -0.24, FRONT - 0.15), Vector3(WALL - MOUTH, 0.72, 0.3), P.CONCRETE)
		# The headwall's own end, seen where the bank falls away from it.
		b.box(Vector3(side * (WALL - 0.06), TALL * 0.5 - 0.3, FRONT - 0.17), Vector3(0.12, TALL + 0.6, 0.33), P.CONCRETE)
		b.box(Vector3(side * (MOUTH + 0.14), 0.7, FRONT + 0.03), Vector3(0.26, 1.2, 0.1), P.STONE_LIGHT)
		# A wing that falls away with the bank.
		var near := Vector3(side * (WALL - 0.1), 0, FRONT - 0.1)
		var far := Vector3(side * (WALL + 1.25), 0, FRONT + 1.0)
		var thick := Vector3(side * 0.16, 0, -0.18)
		b.hull([near + Vector3.DOWN * 0.6, far + Vector3.DOWN * 0.6, far + thick + Vector3.DOWN * 0.6, near + thick + Vector3.DOWN * 0.6,
			near + Vector3.UP * (TALL - 0.25), far + Vector3.UP * 0.5, far + thick + Vector3.UP * 0.5, near + thick + Vector3.UP * (TALL - 0.25)] as Array[Vector3], P.CONCRETE, true, P.STONE_LIGHT)
	b.box(Vector3(0, TALL + 0.07, FRONT - 0.14), Vector3(WALL * 2.0 + 0.2, 0.2, 0.5), P.STONE_LIGHT)
	b.clad(was)
	_bank(b, earth)
	# What stops a step.
	b.solid_box(Vector3(0, -0.24, -0.65), Vector3(2.6, 0.72, 3.1))
	for side: float in [-1.0, 1.0]:
		b.solid_box(Vector3(side * 1.2, 1.05, -0.7), Vector3(0.22, 2.1, 3.2))
		b.solid_box(Vector3(side * (MOUTH + WALL) * 0.5, TALL * 0.5, FRONT - 0.17), Vector3(WALL - MOUTH, TALL + 0.3, 0.34))
	b.solid_box(Vector3(0, 2.2, -0.7), Vector3(2.6, 0.3, 3.2))
	b.solid_box(Vector3(0, 1.05, -2.2), Vector3(2.2, 2.1, 0.18))
	b.use(Tier.DETAIL)
	# The gate, hung on one side.
	for k in 9:
		b.pipe(Vector3(-0.92 + k * 0.23, 0.14, -2.06), Vector3(-0.92 + k * 0.23, 2.02 - 0.5 * pow(absf(k - 4) / 4.0, 3.0), -2.06), 0.022, IRON, 6)
	for y: float in [0.3, 1.4]:
		b.box(Vector3(0, y, -2.04), Vector3(1.98, 0.07, 0.03), IRON)
	for y: float in [0.3, 1.4]:
		b.box(Vector3(-0.99, y, -2.02), Vector3(0.1, 0.14, 0.09), P.STEEL_DARK)
	b.box(Vector3(0.9, 0.95, -2.03), Vector3(0.14, 0.2, 0.06), P.RUST)
	# The apron: flat stones with a wet lane between them, then rubble against the wings.
	b.box(Vector3(0, 0.02, FRONT + 0.75), Vector3(0.5, 0.05, 1.5), WET)
	for k in 14:
		var side := -1.0 if k % 2 else 1.0
		var row := k / 2
		b.boulder(Vector3(side * (0.55 + 0.5 * (row % 2) + 0.1 * sin(k * 2.1)), 0.0, FRONT + 0.2 + row * 0.23), Vector3(0.3, 0.07, 0.24), P.STONE_LIGHT, P.STONE_LIGHT, k + 3, 0)
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var along := k / 4.0
			b.boulder(Vector3(side * (WALL + 0.25 + along * 1.25), 0.02, FRONT + 0.45 + along * 0.95), Vector3(0.3, 0.22, 0.27) * (1.0 + 0.4 * sin(k * 2.0 + side)), P.STONE, P.STONE_LIGHT, k * 3 + int(side) + 2, 0)
	b.letter("STORM DRAIN", Vector3(0, TALL - 0.19, FRONT + 0.004), 0.16, P.CHARCOAL)


## The earth over the barrel, grown over with grass. It is smooth to look at, and as solid as
## the plain shape it was rounded from.
static func _bank(b: PoiBuilder, earth: Color) -> void:
	var dry := earth != TURF
	var across := 14
	var deep := 9
	var back := FRONT - 0.3
	var height := func(x: float, z: float) -> float:
		var side := clampf((absf(x) - CREST) / (FOOT - CREST), 0.0, 1.0)
		var rear := clampf((-2.5 - z) / 3.4, 0.0, 1.0)
		var part := clampf(Vector2(side, rear).length(), 0.0, 1.0)
		return (TALL + 0.02) * (1.0 - lerpf(part, smoothstep(0.0, 1.0, part), 0.6)) - 0.5 * smoothstep(0.85, 1.0, part)
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	for j in deep + 1:
		for i in across + 1:
			var x := lerpf(-FOOT, FOOT, float(i) / across)
			var z := lerpf(back, -5.9, float(j) / deep)
			spots.append(Vector3(x, height.call(x, z), z))
			var e := 0.2
			normals.append(Vector3(height.call(x - e, z) - height.call(x + e, z), e * 2.0, height.call(x, z - e) - height.call(x, z + e)).normalized())
			var tint := earth.darkened(0.05 + 0.05 * sin(x * 2.1 + z * 1.3))
			tints.append(tint if dry else PlantShapes.leaf(tint))
	for j in deep:
		for i in across:
			var a := j * (across + 1) + i
			order.append_array([a, a + across + 1, a + 1, a + 1, a + across + 1, a + across + 2])
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = spots
	made[Mesh.ARRAY_NORMAL] = normals
	made[Mesh.ARRAY_COLOR] = tints
	made[Mesh.ARRAY_INDEX] = order
	b.add(made, Transform3D.IDENTITY)
	b._paint = P.SOIL
	# In two halves with the barrel between them, and what lies over and behind it.
	for x: float in [-1.0, 1.0]:
		b.solid_points(PackedVector3Array([Vector3(x * 1.3, TALL, back), Vector3(x * CREST, TALL, back), Vector3(x * CREST, TALL, -2.5), Vector3(x * 1.3, TALL, -2.5), Vector3(x * 1.3, -0.5, back), Vector3(x * FOOT, -0.1, back), Vector3(x * FOOT, -0.1, -2.6), Vector3(x * 1.3, -0.5, -2.6)]))
	b.solid_points(PackedVector3Array([Vector3(-1.3, 2.1, back), Vector3(1.3, 2.1, back), Vector3(-1.3, TALL, back), Vector3(1.3, TALL, back), Vector3(-1.3, 2.1, -2.5), Vector3(1.3, 2.1, -2.5), Vector3(-1.3, TALL, -2.5), Vector3(1.3, TALL, -2.5)]))
	b.solid_points(PackedVector3Array([Vector3(-CREST, TALL, -2.5), Vector3(CREST, TALL, -2.5), Vector3(-FOOT, -0.1, -2.5), Vector3(FOOT, -0.1, -2.5), Vector3(-CREST - 1.2, -0.1, -5.0), Vector3(CREST + 1.2, -0.1, -5.0), Vector3(-CREST * 0.6, -0.1, -5.9), Vector3(CREST * 0.6, -0.1, -5.9)]))
	for k in 9:
		var x := lerpf(-3.4, 3.4, fposmod(k * 0.381, 1.0))
		var z := lerpf(-0.2, -4.6, fposmod(k * 0.618, 1.0))
		b.grown((&"sage" if dry else &"bush") if k % 4 == 0 else &"tuft", k % 2, Vector3(x, height.call(x, z) - 0.05, z), k * 1.9, 0.55 if k % 4 == 0 else 1.0)


func _shape(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	holder.position = at
	body.add_child(holder)
