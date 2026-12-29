extends Node3D
## The railway: one closed loop of ballast, sleepers and two steel rails round the island, timber
## trestles where the land drops away under it, and a level crossing wherever it meets a road.
##
## density_plan.gd says where it runs. Here it is cut into stretches that are worked out on a
## worker thread, raised around whoever is playing and struck behind them. The crossings are few
## and always stand.
##
## For whatever runs on it one day: `plan.rail_transform(metres)` is a place on the track, and
## set_active() works the lights of one crossing.
##
## This node lies over the zone, so a place in here is a place in world metres.

## The lights of a crossing were switched on or off.
signal crossing_changed(index: int, active: bool)

const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Tier := PoiBuilder.Tier

const STRETCH := 32  # points
const SLEEPER_EVERY := 0.75
const SLEEPER := Vector3(2.5, 0.17, 0.26)
const GAUGE := 0.75  # From the middle to either rail.
const RAIL_TALL := 0.17
const RAIL_PROUD := 0.055  # Over the paving at a crossing.
const BANK := 1.5  # Run over rise of the ballast.
const RAISE := 1300.0
const STRIKE := 1650.0
const SOLID := 260.0
const SOLID_KEEP := 340.0
const SEEN_FROM := 1600.0
const SLEEPERS_SEEN := 230.0
const CROSSING_SEEN := 700.0
const LOOK_EVERY := 0.25
const FLASH_EVERY := 0.55
const BALLAST := Color("8d8578")
const BALLAST_DARK := Color("716a60")
const RAIL := Color("aab4bc")
const RAIL_WEB := Color("7a4a34")
const HAZARD := Color("b80000")  # Deep, so the tone map keeps it red when it is bright.
const GLARE := Color("ff2a18")
## emission_energy_multiplier of a crossing light that is on, by day and by night.
const LIT := 1.45
const LIT_NIGHT := 2.6
const UNLIT := 0.04


## One stretch, near or far.
class Stretch:
	extends RefCounted
	var first := 0
	var last := 0  # The point after its last step.
	var middle := Vector3.ZERO
	var task := -1
	var built: PoiBuilder
	var faces := PackedVector3Array()
	var sleepers: Array[Transform3D] = []
	var node: Node3D
	var body: StaticBody3D


var plan: Plan
var stretches: Array[Stretch] = []
## {index, at, road, kind, node, active, lamps}
var crossings: Array[Dictionary] = []

var _zone: Node3D
var _focus: Callable  # The places in here that need the track, the camera's own first.
var _wait := 0.0
var _seconds := 0.0
var _sleeper: Mesh
var _on: StandardMaterial3D
var _off: StandardMaterial3D
var _other: StandardMaterial3D


func setup(zone: Node3D, layout: Plan, focus: Callable) -> void:
	name = "RailLoop"
	_zone = zone
	plan = layout
	_focus = focus


func _ready() -> void:
	plan.survey()
	_sleeper = _sleeper_mesh()
	# Two lamps that take turns, and one that is out.
	_on = _lens()
	_other = _lens()
	_off = _lens()
	_off.emission_energy_multiplier = UNLIT
	var count := plan.rail_count()
	for k in ceili(float(count) / STRETCH):
		var piece := Stretch.new()
		piece.first = k * STRETCH
		piece.last = mini(piece.first + STRETCH, count)
		piece.middle = plan.rail_point((piece.first + piece.last) / 2)
		stretches.append(piece)
	for row in plan.crossings:
		crossings.append(_raise_crossing(row))


func _exit_tree() -> void:
	for piece in stretches:
		if piece.task >= 0:
			WorkerThreadPool.wait_for_task_completion(piece.task)
			piece.task = -1


func _process(delta: float) -> void:
	_seconds += delta
	_flash()
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		_look(1)


## Everything near now: an arrival, a long jump or a check.
func flush() -> void:
	_look(stretches.size())
	for piece in stretches:
		if piece.task >= 0:
			WorkerThreadPool.wait_for_task_completion(piece.task)
			_raise(piece)
	_look(0)


func force_update() -> void:
	for piece in stretches:
		if piece.body:
			piece.body.force_update_transform()
	for crossing in crossings:
		for body: Node in crossing["node"].find_children("*", "StaticBody3D", true, false):
			(body as Node3D).force_update_transform()


# Stretches

func _look(most: int) -> void:
	var spots: Array[Vector3] = _focus.call()
	if spots.is_empty():
		return
	var busy := 0
	var raised := false
	for piece in stretches:
		if piece.task >= 0:
			busy += 1
			if not raised and WorkerThreadPool.is_task_completed(piece.task):
				WorkerThreadPool.wait_for_task_completion(piece.task)
				_raise(piece)
				raised = true
				busy -= 1
	var wanted: Array[Stretch] = []
	for piece in stretches:
		# Only what this game looks at is drawn; bodies are for everyone it moves.
		var gap := _level_gap(piece.middle, spots[0])
		var near := gap
		for k in range(1, spots.size()):
			near = minf(near, _level_gap(piece.middle, spots[k]))
		if piece.node == null:
			if piece.task < 0 and (gap < RAISE or near < SOLID):
				wanted.append(piece)
			continue
		if gap > STRIKE and near > SOLID_KEEP:
			piece.node.queue_free()
			piece.node = null
			piece.body = null
			continue
		if near < SOLID and piece.body == null:
			_make_solid(piece)
		elif near > SOLID_KEEP and piece.body:
			piece.body.queue_free()
			piece.body = null
	wanted.sort_custom(func(a: Stretch, b: Stretch) -> bool: return _level_gap(a.middle, spots[0]) < _level_gap(b.middle, spots[0]))
	for piece in wanted.slice(0, maxi(most * 2 - busy, 0)):
		piece.task = WorkerThreadPool.add_task(_work.bind(piece), false, "Railway")


static func _level_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _raise(piece: Stretch) -> void:
	piece.task = -1
	piece.node = Node3D.new()
	piece.node.name = "Stretch%d" % (piece.first / STRETCH)
	piece.node.position = piece.middle
	for part: int in [PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		var tier := PoiStreamer._make_tier(piece.built, part)
		for shown: Node in tier.get_children():
			if shown is GeometryInstance3D:
				shown.visibility_range_end = SEEN_FROM if part == PoiBuilder.DRAW_SHELL else SLEEPERS_SEEN * 1.6
		piece.node.add_child(tier)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _sleeper
	many.instance_count = piece.sleepers.size()
	for k in piece.sleepers.size():
		many.set_instance_transform(k, piece.sleepers[k])
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "Sleepers"
	crowd.multimesh = many
	crowd.visibility_range_end = SLEEPERS_SEEN
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.node.add_child(crowd)
	add_child(piece.node)
	piece.built = null


func _make_solid(piece: Stretch) -> void:
	piece.body = StaticBody3D.new()
	piece.body.name = "Track"
	piece.body.add_to_group("step_dirt")
	var holder := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(piece.faces)
	holder.shape = shape
	piece.body.add_child(holder)
	piece.node.add_child(piece.body)


## How far the ballast's foot is from the middle, and how high the ground is there.
func _toe(field: WorldField, at: Vector3, out: Vector3) -> Vector2:
	var off := Plan.HALF_BED + 0.4
	var ground := 0.0
	for turn in 3:
		ground = field.height_at(at.x + out.x * off, at.z + out.z * off)
		off = Plan.HALF_BED + clampf((at.y - ground) * BANK, 0.25, 6.0)
	return Vector2(off, minf(ground, at.y) - 0.35)


## Off the main thread: touches only this stretch and the field.
func _work(piece: Stretch) -> void:
	var field: WorldField = _zone.field
	var pad := {"x": piece.middle.x, "z": piece.middle.z, "height": piece.middle.y}
	var b := PoiBuilder.new(field, pad)
	piece.faces = PackedVector3Array()
	piece.sleepers.clear()
	for i in range(piece.first, piece.last):
		_step(b, field, piece, i)
	piece.built = b


func _step(b: PoiBuilder, field: WorldField, piece: Stretch, i: int) -> void:
	var ends: Array[Vector3] = [plan.rail_point(i), plan.rail_point(i + 1)]
	var outs: Array[Vector3] = [plan.rail_side(i), plan.rail_side(i + 1)]
	var bridged := minf(plan.fill(i), plan.fill(i + 1)) > Plan.TRESTLE_FROM
	var lift := Vector3.DOWN * (SLEEPER.y * 0.45)  # Ballast lies between the sleepers, not over them.
	var top: Array[Vector3] = []
	var toes: Array[Vector3] = []
	for k in 2:
		for way: float in [-1.0, 1.0]:
			top.append(ends[k] + outs[k] * way * Plan.HALF_BED - piece.middle)
			if bridged:
				toes.append(top[-1] + Vector3.DOWN * 0.42)
			else:
				var toe := _toe(field, ends[k], outs[k] * way)
				toes.append(Vector3(ends[k].x, toe.y, ends[k].z) + outs[k] * way * toe.x - piece.middle)
	var heart := (top[0] + top[1] + top[2] + top[3]) * 0.25 + Vector3.DOWN * 2.0
	# Left near, right near, left far, right far.
	b.use(Tier.SHELL)
	var was := b.clad(PoiBuilder.GUESS if bridged else Surface.Kind.ASPHALT)  # The grain of loose stone.
	b.face([top[0] + lift, top[1] + lift, top[3] + lift, top[2] + lift], heart, P.TIMBER_DARK if bridged else BALLAST)
	for side: int in [0, 1]:
		b.face([top[side] + lift, top[side + 2] + lift, toes[side + 2], toes[side]], heart, P.TIMBER if bridged else BALLAST_DARK)
	b.clad(was)
	_solid(piece, [top[0], top[1], top[3], top[2]])
	for side: int in [0, 1]:
		_solid(piece, [top[side], top[side + 2], toes[side + 2], toes[side]])
	if bridged:
		b.face([toes[0], toes[1], toes[3], toes[2]], heart + Vector3.UP * 9.0, P.TIMBER_DARK)
		_solid(piece, [toes[0], toes[1], toes[3], toes[2]])
		_bent(b, field, piece, i, ends[0], outs[0])
	for near: int in [i - 1, i + 1]:
		# A stone face where a trestle meets the bank.
		var other := minf(plan.fill(near), plan.fill(near + 1)) > Plan.TRESTLE_FROM
		if other and not bridged:
			var k := 0 if near < i else 1
			_abutment(b, field, piece, ends[k], outs[k])
	_rails(b, field, piece, ends, outs)
	var along := ends[1] - ends[0]
	var count := roundi(along.length() / SLEEPER_EVERY)
	for k in count:
		var part := (k + 0.5) / count
		var spot := ends[0].lerp(ends[1], part)
		var out := outs[0].lerp(outs[1], part).normalized()
		var up := along.normalized().cross(out) * -1.0
		piece.sleepers.append(Transform3D(Basis(out, up, out.cross(up)), spot - piece.middle - up * SLEEPER.y * 0.5))


## Two triangles that carry.
static func _solid(piece: Stretch, corners: Array[Vector3]) -> void:
	piece.faces.append_array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]])


func _rails(b: PoiBuilder, field: WorldField, piece: Stretch, ends: Array[Vector3], outs: Array[Vector3]) -> void:
	for way: float in [-1.0, 1.0]:
		var heads: Array[Vector3] = []
		for k in 2:
			var spot := ends[k] + outs[k] * way * GAUGE + Vector3.UP * RAIL_TALL
			if field.roads.gap_at(spot.x, spot.z) < 0.4:
				spot.y = field.height_at(spot.x, spot.z) + WorldRoadSplines.DROP * smoothstep(0.0, WorldRoadSplines.SHOULDER, field.roads.gap_at(spot.x, spot.z)) + RAIL_PROUD
			heads.append(spot - piece.middle)
		# Each length runs a little into the next, so bends show no gap.
		var over := (heads[1] - heads[0]).normalized() * 0.02
		b.bar(heads[0] - over + Vector3.DOWN * 0.025, heads[1] + over + Vector3.DOWN * 0.025, 0.09, 0.05, RAIL)
		b.bar(heads[0] - over + Vector3.DOWN * 0.11, heads[1] + over + Vector3.DOWN * 0.11, 0.045, 0.13, RAIL_WEB)


## A trestle bent: two upright and two raking posts, braced, under a cap.
func _bent(b: PoiBuilder, field: WorldField, piece: Stretch, i: int, at: Vector3, out: Vector3) -> void:
	var head := at - piece.middle + Vector3.DOWN * 0.42
	b.bar(head - out * 1.9 + Vector3.DOWN * 0.18, head + out * 1.9 + Vector3.DOWN * 0.18, 0.4, 0.36, P.TIMBER_LIGHT)
	var tall := plan.fill(i)
	var feet: Array[Vector3] = []
	for row: Array in [[-1.5, 0.16], [-0.55, 0.03], [0.55, 0.03], [1.5, 0.16]]:
		var foot: Vector3 = at + out * (row[0] + signf(row[0]) * row[1] * tall)
		foot.y = field.height_at(foot.x, foot.z) - 0.7
		var from: Vector3 = head + out * row[0] + Vector3.DOWN * 0.3
		var to := foot - piece.middle
		feet.append(to)
		b.bar(from, to, 0.32, 0.32, P.TIMBER)
		_post_solid(piece, from, to, out)
	b.use(Tier.DETAIL)
	var low := maxf(feet[0].y, feet[3].y) + 0.9
	var high := head.y - 0.5
	var decks := maxi(roundi((high - low) / 4.2), 1)
	for k in decks:
		var y0 := lerpf(low, high, float(k) / decks)
		var y1 := lerpf(low, high, float(k + 1) / decks)
		var reach := func(y: float) -> float: return 1.5 + 0.16 * (head.y - y)
		var middle := Vector3(head.x, 0, head.z)
		for way: float in [-1.0, 1.0]:
			b.bar(middle - out * way * reach.call(y0) + Vector3.UP * y0, middle + out * way * reach.call(y1) + Vector3.UP * y1, 0.09, 0.24, P.TIMBER_DARK)
		b.bar(middle - out * reach.call(y0) + Vector3.UP * y0, middle + out * reach.call(y0) + Vector3.UP * y0, 0.12, 0.26, P.TIMBER_DARK)
	b.use(Tier.SHELL)


static func _post_solid(piece: Stretch, from: Vector3, to: Vector3, out: Vector3) -> void:
	var along := out.cross(Vector3.UP) * 0.17
	var wide := out * 0.17
	var ring: Array[Vector3] = [along + wide, along - wide, -along - wide, -along + wide]
	for k in 4:
		_solid(piece, [from + ring[k], from + ring[(k + 1) % 4], to + ring[(k + 1) % 4], to + ring[k]])


func _abutment(b: PoiBuilder, field: WorldField, piece: Stretch, at: Vector3, out: Vector3) -> void:
	var low := INF
	for way: float in [-1.0, 0.0, 1.0]:
		low = minf(low, field.height_at(at.x + out.x * way * 2.4, at.z + out.z * way * 2.4))
	var turn := Basis(out, Vector3.UP, out.cross(Vector3.UP))
	var tall := at.y - 0.4 - low + 0.8
	var middle := Vector3(at.x, at.y - 0.4 - tall * 0.5, at.z) - piece.middle
	b.box(middle, Vector3(5.4, tall, 1.0), P.STONE, turn)
	b.box(middle + Vector3.UP * tall * 0.5, Vector3(5.7, 0.2, 1.25), P.STONE_LIGHT, turn)


static func _mesh_of(b: PoiBuilder, tier := Tier.DETAIL) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.bins[tier * 4 + PoiMaterials.Coat.MATTE].arrays())
	mesh.surface_set_material(0, PoiMaterials.coat(PoiMaterials.Coat.MATTE))
	return mesh


func _sleeper_mesh() -> Mesh:
	var b := PoiBuilder.new(_zone.field, {"x": 0.0, "z": 0.0, "height": 0.0})
	b.use(Tier.DETAIL)
	b.box(Vector3.ZERO, SLEEPER, P.TIMBER_DARK)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * GAUGE, SLEEPER.y * 0.5 + 0.01, 0), Vector3(0.3, 0.03, 0.2), RAIL_WEB)
	return _mesh_of(b)


# Crossings

static func _lens() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("5a0f0a")
	paint.roughness = 0.6
	paint.emission_enabled = true
	paint.emission = HAZARD
	paint.emission_energy_multiplier = LIT
	return paint


func _raise_crossing(row: Dictionary) -> Dictionary:
	var field: WorldField = _zone.field
	var at: Vector3 = row["at"]
	var way: Vector3 = row["way"]
	var rail_way: Vector3 = row["rail_way"]
	var right := Vector3(-way.z, 0, way.x)  # Of somebody going the way the road is counted.
	var sine := maxf(absf(way.cross(rail_way).y), 0.3)
	var node := Node3D.new()
	node.name = "Crossing%d" % row["index"]
	node.position = at
	add_child(node)
	var b := PoiBuilder.new(field, {"x": at.x, "z": at.z, "height": at.y})
	b.group(&"Signals")
	_deck(b, field, row)
	var lamps: Array[MeshInstance3D] = []
	for turn: float in [-1.0, 1.0]:
		# On the right of whoever is coming, and clear of the ballast.
		var beside: float = row["half"] + 2.1
		var back := (3.6 + beside * sqrt(1.0 - sine * sine)) / sine
		var spot: Vector3 = at - way * turn * back + right * turn * beside
		_mast(b, node, lamps, spot - at + Vector3.UP * (field.height_at(spot.x, spot.z) - at.y), Basis(right * turn, Vector3.UP, -way * turn))
		# The line to stop at.
		if row["kind"] == WorldRoadSplines.Kind.HIGHWAY:
			var line: Vector3 = at - way * turn * (back + 1.2) + right * turn * row["half"] * 0.5
			var rise := field.height_at(line.x + way.x, line.z + way.z) - field.height_at(line.x - way.x, line.z - way.z)
			var along := (way * 2.0 + Vector3.UP * rise).normalized()
			b.use(Tier.DETAIL)
			b.box(line - at + Vector3.UP * (field.height_at(line.x, line.z) - at.y + 0.025), Vector3(row["half"] - 0.5, 0.05, 0.5), P.WHITE, Basis(right, right.cross(along), -along).orthonormalized())
	for part: int in [PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		var tier := PoiStreamer._make_tier(b, part)
		for shown: Node in tier.get_children():
			if shown is GeometryInstance3D:
				shown.visibility_range_end = CROSSING_SEEN
		node.add_child(tier)
	var solids := PoiStreamer._make_solids(b)
	for body: Node in solids.get_children():
		body.set_meta(&"surface", "metal")
	node.add_child(solids)
	var light := OmniLight3D.new()
	light.name = "Glare"
	light.light_color = GLARE
	light.omni_range = 11.0
	light.position = Vector3.UP * 3.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 55.0
	light.distance_fade_length = 20.0
	light.visible = false
	node.add_child(light)
	return {"index": row["index"], "at": at, "road": row["road"], "kind": row["kind"], "node": node, "lamps": lamps, "light": light, "active": true}


## Timbers between and beside the rails, level with the paving.
func _deck(b: PoiBuilder, field: WorldField, row: Dictionary) -> void:
	b.use(Tier.DETAIL)
	var at: Vector3 = row["at"]
	var i: int = row["i"]
	for k in range(i - 6, i + 8):
		for part in 4:
			var a := plan.rail_point(k).lerp(plan.rail_point(k + 1), part / 4.0)
			var c := plan.rail_point(k).lerp(plan.rail_point(k + 1), (part + 1) / 4.0)
			var out := plan.rail_side(k)
			for off: Array in [[-1.12, 0.6], [-0.34, 0.6], [0.34, 0.6], [1.12, 0.6]]:
				var spots: Array[Vector3] = []
				for end: Vector3 in [a, c]:
					var spot: Vector3 = end + out * off[0]
					if field.roads.gap_at(spot.x, spot.z) > 0.3:
						break
					spot.y = at.y + 0.0
					var gap := field.roads.gap_at(spot.x, spot.z)
					spot.y = field.height_at(spot.x, spot.z) + WorldRoadSplines.DROP * smoothstep(0.0, WorldRoadSplines.SHOULDER, gap) + 0.015
					spots.append(spot - at)
				if spots.size() == 2:
					b.bar(spots[0], spots[1], off[1], 0.05, P.TIMBER if part % 2 == 0 else P.TIMBER_LIGHT)


## A striped mast with a crossbuck, and two hooded red lamps that face the traffic (+z).
func _mast(b: PoiBuilder, node: Node3D, lamps: Array[MeshInstance3D], foot: Vector3, turn: Basis) -> void:
	var was := b.at
	b.at = was * Transform3D(turn, foot)
	b.use(Tier.SHELL)
	b.block(Vector3(0, 0.1, 0), Vector3(0.9, 0.5, 0.9), P.CONCRETE)
	for k in 7:
		b.box(Vector3(0, 0.35 + 0.55 * k + 0.275, 0), Vector3(0.16, 0.55, 0.16), P.WHITE if k % 2 else P.RED)
	b.solid_box(Vector3(0, 2.2, 0), Vector3(0.22, 3.9, 0.22))
	# The crossbuck: white boards with red ends, one just in front of the other.
	for side: float in [-1.0, 1.0]:
		var lean := Basis(Vector3.BACK, side * PI * 0.25)
		var z := 0.13 + 0.03 * side
		b.box(Vector3(0, 3.55, z), Vector3(1.9, 0.27, 0.05), P.WHITE, lean)
		for end: float in [-1.0, 1.0]:
			b.box(Vector3(0, 3.55, z) + lean * Vector3(end * 0.83, 0, 0.005), Vector3(0.26, 0.275, 0.05), P.RED, lean)
			b.box(Vector3(0, 3.55, z) + lean * Vector3(end * 0.42, 0, 0.005), Vector3(0.13, 0.275, 0.05), P.RED, lean)
	b.box(Vector3(0, 2.45, 0.08), Vector3(1.35, 0.1, 0.1), P.CHARCOAL)
	b.box(Vector3(0, 1.75, 0.12), Vector3(0.8, 0.42, 0.05), P.WHITE)
	b.letter("TRAIN", Vector3(0, 1.75, 0.15), 0.2, P.CHARCOAL)
	b.turned([Vector2(0.18, 0), Vector2(0.16, 0.12), Vector2(0, 0.2)], 10, [P.STEEL], Vector3(0, 4.2, 0))
	var facing := Basis(Vector3.RIGHT, PI * 0.5)
	for side: float in [-1.0, 1.0]:
		var spot := Vector3(side * 0.5, 2.45, 0.14)
		b.turned([Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.03), Vector2(0, 0.03)], 16, [P.CHARCOAL], spot, facing)
		for k in 5:
			var round_it := Basis(Vector3.BACK, (k - 2) * 0.5)
			b.box(spot + round_it * Vector3(0, 0.21, 0.14), Vector3(0.12, 0.02, 0.24), P.CHARCOAL, round_it)
		var lens := MeshInstance3D.new()
		lens.name = "Lens%d" % lamps.size()
		var glass := SphereMesh.new()
		glass.radius = 0.15
		glass.height = 0.16
		glass.radial_segments = 14
		glass.rings = 6
		lens.mesh = glass
		lens.transform = b.at * Transform3D(facing, spot + Vector3(0, 0, 0.04))
		lens.material_override = _on if side < 0.0 else _other
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.visibility_range_end = CROSSING_SEEN
		node.add_child(lens)
		lamps.append(lens)
	b.at = was


## The lights of one crossing, on until something that runs on the rails says otherwise.
func set_active(index: int, active: bool) -> void:
	if index < 0 or index >= crossings.size() or crossings[index]["active"] == active:
		return
	var crossing := crossings[index]
	crossing["active"] = active
	for k in crossing["lamps"].size():
		(crossing["lamps"][k] as MeshInstance3D).material_override = (_on if k % 2 == 0 else _other) if active else _off
	crossing_changed.emit(index, active)


func is_active(index: int) -> bool:
	return index >= 0 and index < crossings.size() and crossings[index]["active"]


func _flash() -> void:
	var steady := Prefs.reduced_flashes()
	var first := fposmod(_seconds, FLASH_EVERY * 2.0) < FLASH_EVERY
	var dark: float = _zone.atmosphere.get_light_trigger_factor()
	var lit := lerpf(LIT, LIT_NIGHT, dark)
	_on.emission_energy_multiplier = lit if steady or first else UNLIT
	_other.emission_energy_multiplier = lit if steady or not first else UNLIT
	for crossing in crossings:
		var light: OmniLight3D = crossing["light"]
		light.visible = crossing["active"] and dark > 0.05
		light.light_energy = 1.4 * dark
