extends RefCounted
## The land, the highway, the basalt cliffs, the forest and the sea.

const Kit := preload("res://scripts/regions/coastal_harbor/coastal_kit.gd")
const Props := preload("res://scripts/regions/coastal_harbor/coastal_props.gd")
const Layout := preload("res://scripts/regions/coastal_harbor/coastal_layout.gd")

const HERE := "res://scripts/regions/coastal_harbor/"
const ART := "res://mockup_assets/open_world/"
const PATCH := 24  # Ground cells along each side of one mesh.
const BASALT := Color("565b5f")
const EVERGREENS: Array[Color] = [Color("45583f"), Color("3c4f3d"), Color("4c5d3f"), Color("384a3c")]
const SCRUB: Array[Color] = [Color("5f6d42"), Color("6d7344"), Color("4f6241")]
const STRAW: Array[Color] = [Color("9a9a68"), Color("8a935c"), Color("a89f72")]

var kit: Kit
var props: Props
var land: Layout
var rails := 0
var trees := 0
var pillars := 0
var _patches := FastNoiseLite.new()


func _init(with: Props, layout: Layout) -> void:
	props = with
	kit = with.kit
	land = layout
	_patches.seed = 61
	_patches.frequency = 0.028


func build() -> void:
	_ground()
	for route in land.routes:
		_road(route)
		_guard(route)
	_lot(Layout.GATE_LOT, Layout.PORT)
	_lot(Layout.OVERLOOK_LOT, Layout.LOOKOUT)
	_lot(Layout.YARD_LOT, Layout.BLUFF)
	_columns()
	_sea_stacks()
	_boulders()
	_forest()
	_roadside()
	_overlook()
	if kit.drawing:
		_undergrowth()
		_sea()
		_mist()


# Ground

func _woods(x: float, z: float) -> float:
	return smoothstep(-0.25, 0.2, _patches.get_noise_2d(x * 0.55 + 300.0, z * 0.55))


func _ground() -> void:
	var skin: ShaderMaterial = null
	if kit.drawing:
		skin = ShaderMaterial.new()
		skin.shader = load(HERE + "ground.gdshader")
		for part: Array in [["soil_skin", "soil_albedo"], ["turf_skin", "grass_albedo"], ["rock_skin", "plaster_albedo"], ["rock_relief", "plaster_normal"], ["turf_relief", "soil_normal"]]:
			skin.set_shader_parameter(part[0], load(ART + part[1] + ".webp"))
	var wall := land.sea_wall()
	for top in range(0, land.rows - 1, PATCH):
		for left in range(0, land.columns - 1, PATCH):
			_patch(left, top, mini(left + PATCH, land.columns - 1), mini(top + PATCH, land.rows - 1), skin, wall)


func _patch(left: int, top: int, right: int, bottom: int, skin: Material, wall: PackedVector2Array) -> void:
	var wide := right - left + 1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var tints := PackedColorArray()
	if kit.drawing:
		for row in range(top, bottom + 1):
			for column in range(left, right + 1):
				var spot := land.point(column, row)
				points.append(spot)
				var west := land.point(maxi(column - 1, 0), row).y
				var east := land.point(mini(column + 1, land.columns - 1), row).y
				var north := land.point(column, maxi(row - 1, 0)).y
				var south := land.point(column, mini(row + 1, land.rows - 1)).y
				normals.append(Vector3(west - east, Layout.GRID * 2.0, north - south).normalized())
				tangents.append_array([1.0, 0.0, 0.0, 1.0])
				tints.append(_cover(spot, column + row * land.columns))
	var order := PackedInt32Array()
	var turf := PackedVector3Array()
	var shingle := PackedVector3Array()
	for row in range(top, bottom):
		var edge := _wall_at(wall, row * Layout.GRID - Layout.HALF)
		for column in range(left, right):
			var a := land.point(column, row)
			var b := land.point(column + 1, row)
			var c := land.point(column, row + 1)
			var d := land.point(column + 1, row + 1)
			if maxf(maxf(a.y, b.y), maxf(c.y, d.y)) > Layout.SEA - 5.0 and kit.drawing:
				var first := (row - top) * wide + column - left
				order.append_array([first, first + 1, first + wide, first + 1, first + wide + 1, first + wide])
			if b.x < edge - 6.0:
				continue
			a = land.footing(column, row)
			b = land.footing(column + 1, row)
			c = land.footing(column, row + 1)
			d = land.footing(column + 1, row + 1)
			if minf(a.y, d.y) < Layout.SEA + 2.4:
				shingle.append_array([a, b, c, b, d, c])
			else:
				turf.append_array([a, b, c, b, d, c])
	if order.size() > 0:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_INDEX] = order
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var piece := MeshInstance3D.new()
		piece.name = "Ground_%d_%d" % [left / PATCH, top / PATCH]
		piece.mesh = mesh
		piece.material_override = skin
		kit.root.add_child(piece)
	kit.also = "offroad"
	for part: Array in [["step_grass", turf], ["step_dirt", shingle]]:
		if part[1].size() == 0:
			continue
		kit.footing = part[0]
		var sheet := ConcavePolygonShape3D.new()
		sheet.set_faces(part[1])
		var shape := CollisionShape3D.new()
		shape.shape = sheet
		kit.body_for(land.point((left + right) / 2, (top + bottom) / 2)).add_child(shape)
	kit.also = ""


func _wall_at(wall: PackedVector2Array, z: float) -> float:
	var found := Layout.EAST
	for i in wall.size() - 1:
		if (wall[i].y <= z) != (wall[i + 1].y <= z):
			found = minf(found, lerpf(wall[i].x, wall[i + 1].x, inverse_lerp(wall[i].y, wall[i + 1].y, z)))
	return found if found < Layout.EAST else Layout.WEST


## What grows there: red is turf, green is wet, blue is shingle, alpha is woods.
func _cover(spot: Vector3, i: int) -> Color:
	var inland := land.inland[i]
	var gap := land.road_gap[i]
	var above := spot.y - Layout.SEA
	var woods := _woods(spot.x, spot.z) * smoothstep(9.0, 22.0, gap) * smoothstep(6.0, 20.0, inland)
	if Vector2(spot.x, spot.z).distance_to(Layout.LIGHTHOUSE) < 40.0:
		woods *= 0.2
	var turf := smoothstep(0.6, 4.5, gap) * 0.9 * smoothstep(1.4, 4.4, Layout.track_at(Vector2(spot.x, spot.z)).x)
	var stones := 1.0 - smoothstep(2.4, 5.2, above)
	return Color(turf * (1.0 - stones), 1.0 - smoothstep(0.35, 1.9, above), stones, woods)


# Roads

func _road_skin(route: Layout.Route) -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = load(HERE + "road.gdshader")
	skin.set_shader_parameter("skin", load(ART + "asphalt_albedo.webp"))
	skin.set_shader_parameter("relief", load(ART + "asphalt_normal.webp"))
	skin.set_shader_parameter("grime", load(ART + "soil_albedo.webp"))
	skin.set_shader_parameter("paved", route.half)
	skin.set_shader_parameter("edge", 3.75 if route == land.highway else 0.0)
	return skin


## Whether other paving takes over from this road's verge here.
func _joins(route: Layout.Route, spot: Vector3) -> bool:
	var flat := Vector2(spot.x, spot.z)
	if not is_nan(land.lot_at(flat)):
		return true
	var other := land.spur if route == land.highway else land.highway
	return absf(other.locate(flat, other.nearest(flat)).y) < other.half


func _road(route: Layout.Route) -> void:
	var rows: Array[PackedVector3Array] = []
	var normals := PackedVector3Array()
	var hidden := PackedByteArray()
	for i in route.points.size():
		var place := route.at(i * route.spacing())
		var row := PackedVector3Array()
		for side: float in [-1.0, 1.0]:
			var edge := place * Vector3(side * route.half, 0, 0)
			var open := not _joins(route, place * Vector3(side * (route.half + 0.7), 0, 0))
			var verge := place * Vector3(side * (route.half + (route.verge if open else 0.02)), -0.02 if open else 0.0, 0)
			var foot := place * Vector3(side * (route.half + (route.verge + 1.5 if open else 0.1)), -0.46, 0)
			row.append_array([foot, verge, edge] if side < 0.0 else [edge, verge, foot])
		rows.append(row)
		normals.append(place.basis.y)
		# The side road stops where it meets the highway or the yard.
		hidden.append(1 if route == land.spur and _joins(route, place.origin) and _joins(route, route.at(i * route.spacing() + (3.2 if i < 30 else -0.8)).origin) else 0)
	var skin := _road_skin(route) if kit.drawing else null
	var across := PackedFloat32Array([-route.half - route.verge - 1.5, -route.half - route.verge, -route.half, route.half, route.half + route.verge, route.half + route.verge + 1.5])
	const RUN := 40
	for start in range(0, rows.size() - 1, RUN):
		var points := PackedVector3Array()
		var up := PackedVector3Array()
		var uvs := PackedVector2Array()
		var tints := PackedColorArray()
		var tangents := PackedFloat32Array()
		var order := PackedInt32Array()
		var faces := PackedVector3Array()
		var last := mini(start + RUN, rows.size() - 1)
		for i in range(start, last + 1):
			var s := i * route.spacing()
			var bend := absf(route.ways[maxi(i - 8, 0)].angle_to(route.ways[mini(i + 8, rows.size() - 1)]))
			for k in 6:
				points.append(rows[i][k])
				up.append(normals[i] if k in [1, 2, 3, 4] else (normals[i] + route.at(s).basis.x * (0.35 if k > 2 else -0.35)).normalized())
				uvs.append(Vector2(across[k], s))
				tints.append(Color(1.0 if bend > 0.10 else 0.0, 0, 0))
				var x := route.at(s).basis.x
				tangents.append_array([x.x, x.y, x.z, 1.0])
			if i == last or hidden[i] or hidden[i + 1]:
				continue
			var first := (i - start) * 6
			for k in 5:
				var a := first + k
				# Clockwise from above, with travel running away from the viewer.
				for corner: int in [a, a + 6, a + 1, a + 1, a + 6, a + 7]:
					order.append(corner)
					faces.append(points[corner] if corner < points.size() else rows[i + 1][corner - first - 6])
		if faces.size() == 0:
			continue
		kit.footing = "paving"
		kit.surface_solid_at(faces, points[0])
		if not kit.drawing:
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = up
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_INDEX] = order
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var piece := MeshInstance3D.new()
		piece.name = "Road_%s_%d" % ["highway" if route == land.highway else "spur", start / RUN]
		piece.mesh = mesh
		piece.material_override = skin
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kit.root.add_child(piece)


## A paved lot, trimmed where it runs under the highway's edge.
func _lot(area: Rect2, height: float) -> void:
	var y := height + Layout.DECK - 0.01
	var ends := PackedVector2Array()
	for i in int(area.size.y / 2.0) + 1:
		var z := area.position.y + i * 2.0
		var spot := Vector2(area.end.x, z)
		var near := land.highway.nearest(spot)
		var off := land.highway.locate(spot, near).y
		var right := area.end.x
		if off < land.highway.half:
			right -= (land.highway.half - off) / absf(land.highway.ways[near].y) - 0.15
		ends.append(Vector2(right, z))
	kit.footing = "paving"
	kit.wear = 0.5
	var low := y - 0.7
	for i in ends.size() - 1:
		var a := ends[i]
		var b := ends[i + 1]
		var left := area.position.x
		kit.quad("asphalt", Vector3(left, y, b.y), Vector3(b.x, y, b.y), Vector3(a.x, y, a.y), Vector3(left, y, a.y), Color("50555b"))
		kit.quad("concrete", Vector3(left, low, a.y), Vector3(left, low, b.y), Vector3(left, y, b.y), Vector3(left, y, a.y), Props.CONCRETE)
	for z: float in [area.position.y, area.end.y]:
		var right := ends[0].x if z == area.position.y else ends[-1].x
		if z == area.position.y:
			kit.quad("concrete", Vector3(right, low, z), Vector3(area.position.x, low, z), Vector3(area.position.x, y, z), Vector3(right, y, z), Props.CONCRETE)
		else:
			kit.quad("concrete", Vector3(area.position.x, low, z), Vector3(right, low, z), Vector3(right, y, z), Vector3(area.position.x, y, z), Props.CONCRETE)
	var faces := PackedVector3Array()
	for i in ends.size() - 1:
		var a := Vector3(area.position.x, y, ends[i].y)
		var b := Vector3(ends[i].x, y, ends[i].y)
		var c := Vector3(area.position.x, y, ends[i + 1].y)
		var d := Vector3(ends[i + 1].x, y, ends[i + 1].y)
		faces.append_array([a, b, c, b, d, c])
	kit.surface_solid_at(faces, Vector3(area.get_center().x, y, area.get_center().y))


## Rails go wherever the ground falls away beside the road.
func _guard(route: Layout.Route) -> void:
	kit.footing = "step_metal"
	for side: float in [-1.0, 1.0]:
		var needs := PackedByteArray()
		var spots := PackedVector3Array()
		for i in range(0, route.points.size(), 2):
			var place := route.at(i * route.spacing())
			spots.append(place * Vector3(side * (route.half + 1.15), 0, 0))
			var drop := 0.0
			for out: float in [7.0, 10.0, 14.0]:
				var spot := place * Vector3(side * (route.half + out), 0, 0)
				drop = maxf(drop, place.origin.y - land.soil_at(spot.x, spot.z))
			var clear := true
			for ahead: float in [-4.0, 0.0, 4.0]:
				clear = clear and not _joins(route, route.at(i * route.spacing() + ahead) * Vector3(side * (route.half + 1.15), 0, 0))
			if route == land.highway and side > 0.0 and place.origin.z > Layout.BEACH_GAP.x and place.origin.z < Layout.BEACH_GAP.y:
				clear = false
			var ends_here := i * route.spacing() < 8.0 or i * route.spacing() > route.length - 8.0
			needs.append(1 if drop > 2.0 and clear and not (ends_here and route == land.spur) else (2 if not clear else 0))
		# A short break in a rail is worse than no break at all.
		for i in needs.size():
			if needs[i] == 0:
				var before := i
				while before > 0 and needs[before] == 0:
					before -= 1
				var after := i
				while after < needs.size() - 1 and needs[after] == 0:
					after += 1
				if needs[before] == 1 and needs[after] == 1 and after - before < 6:
					needs[i] = 1
		var line := PackedVector3Array()
		for i in spots.size() + 1:
			if i < spots.size() and needs[i] == 1:
				line.append(spots[i])
				continue
			if line.size() >= 4:
				if side > 0.0:
					line.reverse()
				props.guardrail(line)
				rails += line.size() - 1
			line = PackedVector3Array()


# Rock

## Six-sided basalt columns on the steep ground, packed like the real thing so that their broken
## tops climb the cliff in steps.
func _columns() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 5
	kit.footing = "step_dirt"
	for row in land.rows - 1:
		for column in land.columns - 1:
			var i := row * land.columns + column
			var a := land.heights[i]
			var b := land.heights[i + 1]
			var c := land.heights[i + land.columns]
			var slope := Vector2(b - a, c - a) / Layout.GRID
			var steep := slope.length()
			if steep < 1.0:
				continue
			var inland := land.inland[i]
			var gap := land.road_gap[i]
			var by_sea := inland > -4.0 and inland < 16.0
			var by_road := gap > 4.0 and gap < 14.0
			var corner := land.point(column, row)
			if by_road and not by_sea and steep < 1.35:
				continue
			if not (by_sea or by_road) or corner.x > 215.0 or _patches.get_noise_2d(corner.x, corner.z) < (-0.22 if by_road else -0.3):
				continue
			if absf(corner.z) > Layout.HALF - 10.0 and corner.x > 30.0:
				continue
			var across := 1.35 if by_road else 2.1
			var step := across * 0.88
			for v in ceili(Layout.GRID / (step * 0.87)):
				for u in ceili(Layout.GRID / step):
					var grid_z := floorf(corner.z / (step * 0.87)) + v
					var x := (floorf(corner.x / step) + u + 0.5 * posmod(int(grid_z), 2)) * step + luck.randf_range(-0.08, 0.08)
					var z := grid_z * step * 0.87
					if x < corner.x or z < corner.z or x >= corner.x + Layout.GRID or z >= corner.z + Layout.GRID:
						continue
					var level := land.soil_at(x, z)
					if level <= Layout.WADE + 0.01 or land.road_gap_at(x, z) < 4.6 or Layout.track_at(Vector2(x, z)).x < 4.6:
						continue
					var top := level + minf(steep, 3.5) * across * 0.42 + luck.randf_range(-0.3, 1.0)
					var foot := level - minf(steep, 3.5) * across * 0.8 - 0.8
					var tone := luck.randf_range(-0.09, 0.13)
					var tint := BASALT.lightened(tone) if tone > 0.0 else BASALT.darkened(-tone)
					if level < Layout.SEA + 1.4:
						tint = tint.darkened(0.3)
					elif luck.randf() < 0.16 and top > Layout.SEA + 6.0:
						tint = tint.lerp(Color("66704a"), 0.45)
					props.pillar(Vector3(x, foot, z), across, snappedf(top - foot, 0.5), 0.0, tint)
					pillars += 1


func _sea_stacks() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 77
	for stack in Layout.STACKS:
		var step := clampf(stack.z / 5.0, 1.5, 2.6)
		var reach := ceili(stack.z / step) + 1
		for v in range(-reach, reach + 1):
			for u in range(-reach, reach + 1):
				var x := (u + 0.5 * posmod(v, 2)) * step
				var z := v * step * 0.87
				var out := Vector2(x, z * 1.25).length() / stack.z
				var ragged := out + luck.randf_range(-0.12, 0.12)
				if ragged > 1.0:
					continue
				var tall := stack.w * (1.0 - pow(ragged, 2.6) * 0.8) + luck.randf_range(-1.0, 1.0)
				var tint := BASALT.darkened(luck.randf_range(0.0, 0.18))
				if ragged < 0.62 and stack.w > 14.0:
					tint = tint.lerp(Color("5f6b45"), 0.6)
				props.pillar(Vector3(stack.x + x, Layout.SEA - 3.0, stack.y + z), step * 1.14, tall + 3.0, 0.0, tint, false)
		if stack.w > 16.0:
			for i in int(stack.z * 0.6):
				var turn := luck.randf() * TAU
				var out := luck.randf() * stack.z * 0.5
				props.pine(Vector3(stack.x + sin(turn) * out, Layout.SEA + stack.w * 0.94, stack.y + cos(turn) * out), luck.randf() * TAU, luck.randf_range(6.0, 11.0), luck.randi() % 3, EVERGREENS[i % 4], false)
		for i in int(stack.z * 0.8):
			var turn := luck.randf() * TAU
			var size := luck.randf_range(1.5, 4.0)
			props.rock(Vector3(stack.x + sin(turn) * stack.z * 1.12, Layout.SEA, stack.y + cos(turn) * stack.z * 0.95), Vector3(luck.randf(), turn, luck.randf()), Vector3(size, size * 0.8, size * 1.2), i % 4, BASALT.darkened(0.3), false)


func _boulders() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 19
	kit.footing = "step_dirt"
	for i in range(0, land.shore.size(), 2):
		var way := (land.shore[mini(i + 1, land.shore.size() - 1)] - land.shore[maxi(i - 1, 0)]).normalized()
		var seaward := Vector2(-way.y, way.x)
		var spot := land.shore[i]
		if absf(spot.y) > Layout.HALF - 6.0:
			continue
		var cove := spot.y > 128.0 and spot.y < 226.0
		var port := spot.y > -78.0 and spot.y < 108.0
		for k in 3:
			var out := luck.randf_range(-3.0, 11.0) if not port else luck.randf_range(-2.0, 2.5)
			var size := luck.randf_range(0.7, 1.9) * (1.0 if luck.randf() < 0.8 else 2.1)
			var chance := luck.randf()
			var turn := Vector3(luck.randf_range(-0.4, 0.4), luck.randf() * TAU, luck.randf_range(-0.4, 0.4))
			var stretch := luck.randf_range(0.7, 1.3)
			var tone := luck.randf_range(0.0, 0.25)
			if cove and (chance > 0.14 or size > 1.6):
				continue
			if port and k > 0:
				continue
			var at := spot + seaward * out + way * luck.randf_range(-2.0, 2.0)
			if Rect2(Layout.PIER).grow(1.5).has_point(at) or Layout.track_at(at).x < 5.0:
				continue
			var y := maxf(land.soil_at(at.x, at.y), Layout.SEA - 0.9)
			if y > Layout.SEA + 4.0:
				continue
			var wet := 0.3 * (1.0 - smoothstep(0.2, 1.4, y - Layout.SEA))
			props.rock(Vector3(at.x, y + size * 0.12, at.y), turn, Vector3(size * stretch, size * 0.8, size / stretch), luck.randi() % 4, BASALT.darkened(tone * 0.6 + wet))
	if kit.drawing:
		luck.seed = 20
		# Loose stones on the beach and below the road cuts, too small to trip on.
		for i in 900:
			var from := land.shore[luck.randi_range(4, land.shore.size() - 5)] + Vector2(luck.randf_range(-4, 14), luck.randf_range(-3, 3))
			var y := land.soil_at(from.x, from.y)
			if absf(from.y) < Layout.HALF - 4.0 and y < Layout.SEA + 3.0 and y > Layout.SEA - 0.6:
				var size := luck.randf_range(0.15, 0.5)
				kit.stamp("pebble", props.meshes["rock0"], Transform3D(Basis(Vector3.UP, luck.randf() * TAU).scaled(Vector3(size, size * 0.6, size * 1.2)), Vector3(from.x, y, from.y)), BASALT.lightened(luck.randf_range(0.0, 0.25)), 110.0, null, false)
	for i in 9:
		var spot: Vector2 = [Vector2(86, 150), Vector2(92, 176), Vector2(84, 196), Vector2(74, 208), Vector2(97, 166), Vector2(78, 142), Vector2(60, 218), Vector2(88, 187), Vector2(70, 132)][i]
		props.driftwood(Vector3(spot.x, land.soil_at(spot.x, spot.y) - 0.05, spot.y), 20.0 + i * 47.0, 4.0 + i % 4 * 1.6, 0.2 + i % 3 * 0.08)


# Forest

func _forest() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 1971
	kit.footing = "step_dirt"
	kit.also = "region_trunks"
	var taken: Dictionary = {}
	for i in 9000:
		var x := luck.randf_range(-130.0, 294.0)
		var z := luck.randf_range(-496.0, 496.0)
		var tall := luck.randf_range(11.0, 21.0)
		var turn := luck.randf() * TAU
		var form := luck.randi() % 3
		var chance := luck.randf()
		var tone := luck.randf_range(-0.12, 0.12)
		var gap := land.road_gap_at(x, z)
		if gap < 8.5 or (absf(z) > 486.0 and absf(x - 60.0) < 22.0):
			continue
		var inland := land.shore_at(x, z)
		if inland < 7.0 or chance > _woods(x, z) * 0.9 + 0.06:
			continue
		var under := land.soil_plane(x, z)
		if under.normal.y < 0.72:
			continue
		var spot := Vector2(x, z)
		var y := Layout.on_plane(under, x, z)
		if y < Layout.PORT + 2.0 or spot.distance_to(Layout.LIGHTHOUSE) < 38.0 or not is_nan(land.lot_at(spot)) or Layout.track_at(spot).x < 5.0:
			continue
		if Layout.OVERLOOK_LOT.grow(5.0).has_point(spot) or Layout.YARD_LOT.grow(9.0).has_point(spot):
			continue
		# Nothing stands between the overlook and the sea, or the lighthouse and the ship.
		if (x < 0.0 and z < -300.0) or (x < 30.0 and z > 225.0 and z < 276.0):
			tall *= 0.5
			if chance > 0.12:
				continue
		var space := 4.6 if gap < 60.0 else 5.6
		var cell := Vector2i(floori(x / space), floori(z / space))
		var crowded := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var other: Variant = taken.get(cell + Vector2i(dx, dz))
				crowded = crowded or (other != null and spot.distance_to(other) < space)
		if crowded:
			continue
		taken[cell] = spot
		tall *= smoothstep(-6.0, 40.0, inland) * 0.35 + 0.72
		var tint := EVERGREENS[form]
		tint = tint.lightened(tone) if tone > 0.0 else tint.darkened(-tone)
		props.pine(Vector3(x, y - 0.15, z), turn, tall, form, tint)
		trees += 1
	kit.also = ""


func _undergrowth() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 404
	for i in 9000:
		var route := land.highway if luck.randf() < 0.8 else land.spur
		var place := route.at(luck.randf() * route.length)
		var spot := place * Vector3((1.0 if luck.randf() < 0.5 else -1.0) * (route.half + 2.6 + pow(luck.randf(), 1.7) * 34.0), 0, 0)
		var turn := luck.randf() * TAU
		var size := luck.randf_range(0.7, 1.3)
		var shrub := luck.randf() < 0.17
		if absf(spot.z) > Layout.HALF - 2.0:
			continue
		if land.on_deck(Vector2(spot.x, spot.z)) or Layout.PIER.grow(2.0).has_point(Vector2(spot.x, spot.z)) or land.road_gap_at(spot.x, spot.z) < 2.0 or Layout.track_at(Vector2(spot.x, spot.z)).x < 2.8:
			continue
		var under := land.soil_plane(spot.x, spot.z)
		spot.y = Layout.on_plane(under, spot.x, spot.z)
		if under.normal.y < 0.7 or spot.y < Layout.SEA + 4.0:
			continue
		if shrub:
			if land.road_gap_at(spot.x, spot.z) > 4.0:
				props.bush(spot - Vector3(0, 0.12, 0), turn, size * 1.3, i % 2, SCRUB[i % 3])
		else:
			props.tuft(spot - Vector3(0, 0.05, 0), turn, size * 0.9, STRAW[i % 3])
	for i in 700:
		var turn := luck.randf() * TAU
		var out := sqrt(luck.randf()) * 46.0
		var spot := Layout.LIGHTHOUSE + Vector2(sin(turn), cos(turn)) * out
		var size := luck.randf_range(0.6, 1.1)
		var under := land.soil_plane(spot.x, spot.y)
		if out < 7.0 or under.normal.y < 0.75 or land.on_deck(spot):
			continue
		props.tuft(Vector3(spot.x, Layout.on_plane(under, spot.x, spot.y) - 0.05, spot.y), turn, size * (0.6 if out < 22.0 else 1.0), STRAW[i % 3])


# Along the road

func _roadside() -> void:
	kit.footing = "step_dirt"
	kit.wear = 0.4
	# A pole line on the inland side.
	var tops := PackedVector3Array()
	var turns := PackedFloat32Array()
	for i in 26:
		var place := land.highway.at(14.0 + i * 40.0)
		var spot := place * Vector3(-(Layout.HIGHWAY + 2.9), 0, 0)
		var yaw := rad_to_deg(atan2(-place.basis.z.x, -place.basis.z.z))
		if land.road_gap_at(spot.x, spot.z) < 2.0:
			continue
		var foot := Vector3(spot.x, land.soil_at(spot.x, spot.z), spot.z)
		props.utility_pole(foot, yaw)
		tops.append(foot)
		turns.append(yaw)
	kit.shade = false
	for i in tops.size() - 1:
		for x: float in [-1.1, -0.45, 1.1]:
			var from := tops[i] + Basis(Vector3.UP, deg_to_rad(turns[i])) * Vector3(x, 9.9, 0.13)
			var to := tops[i + 1] + Basis(Vector3.UP, deg_to_rad(turns[i + 1])) * Vector3(x, 9.9, 0.13)
			kit.cable(from, to, 0.9, 0.014, Color("23272a"))
	kit.shade = true
	# Each sign faces the traffic that needs it: southbound keeps to the west, northbound east.
	for post: Array in [
		[30.0, 1.0, "WELCOME TO\nKELP BAY", 0.34], [100.0, 1.0, "SCENIC OVERLOOK\nNEXT RIGHT", 0.26], [345.0, 1.0, "PORT OF KELP BAY\nTRUCKS NEXT RIGHT", 0.26],
		[672.0, 1.0, "CLOSED BEACH\nSHIP AGROUND", 0.24], [745.0, 1.0, "KELP HEAD LIGHT\nNEXT RIGHT", 0.26],
		[1008.0, -1.0, "KELP HEAD LIGHT\nPORT OF KELP BAY", 0.26], [905.0, -1.0, "KELP HEAD LIGHT\nNEXT LEFT", 0.26], [650.0, -1.0, "PORT OF KELP BAY\nTRUCKS NEXT LEFT", 0.26], [250.0, -1.0, "SCENIC OVERLOOK\nNEXT LEFT", 0.26],
	]:
		var place := land.highway.at(post[0])
		var spot := place * Vector3(post[1] * (Layout.HIGHWAY + 2.6), 0, 0)
		var travel: Vector3 = -place.basis.z * post[1]
		var yaw := rad_to_deg(atan2(-travel.x, -travel.z))
		props.road_sign(Vector3(spot.x, minf(place.origin.y, land.soil_at(spot.x, spot.z) + 0.4), spot.z), yaw, post[2], Color("2f5d47"), 1.7, post[3])


func _overlook() -> void:
	var y := Layout.LOOKOUT + Layout.DECK - 0.01
	var area := Layout.OVERLOOK_LOT
	var west := area.position.x
	var north := area.position.y
	var south := area.end.y
	kit.footing = "step_dirt"
	kit.wear = 0.35
	# A basalt-block wall round the drop, low enough to see over.
	var spots := PackedVector3Array([Vector3(15, y, north + 0.5), Vector3(west + 0.4, y, north + 0.5), Vector3(west + 0.4, y, south - 0.5), Vector3(9, y, south - 0.5)])
	for i in 3:
		var from := spots[i]
		var to := spots[i + 1]
		var long := from.distance_to(to)
		var count := roundi(long / 1.1)
		var luck := RandomNumberGenerator.new()
		luck.seed = 8 + i
		var yaw := rad_to_deg(atan2(to.x - from.x, to.z - from.z))
		for k in count:
			for course in 2:
				var at := from.lerp(to, (k + 0.5 + 0.25 * (course * 2 - 1)) / count)
				kit.within(at + Vector3(0, 0.2 + course * 0.38, 0), yaw, kit.bevel.bind("rock", Vector3.ZERO, Vector3(0.52 + luck.randf() * 0.06, 0.39, 1.12), BASALT.lightened(luck.randf_range(0.0, 0.2)), 0.05))
		kit.within((from + to) * 0.5, yaw, func() -> void:
			kit.bevel("concrete", Vector3(0, 0.83, 0), Vector3(0.66, 0.12, long + 0.5), Props.CONCRETE, 0.03)
			kit.solid(Vector3(0, 0.6, 0), Vector3(0.6, 1.2, long + 0.5)))
	kit.reach = 160.0
	kit.shade = false
	for i in 11:
		kit.box("flat", Vector3(west + 4.6, y + 0.006, north + 6.5 + i * 3.6), Vector3(5.2, 0.004, 0.11), Color("cfcdc2"))
	for i in 4:
		props.bench(Vector3(west + 1.6, y, north + 8.3 + i * 10.8), -90.0)
	kit.shade = true
	kit.reach = 0.0
	for z: float in [north + 13.5, north + 35.0]:
		# Coin-operated binoculars.
		kit.within(Vector3(west + 1.3, y, z), 90.0, func() -> void:
			kit.lathe("steel", Vector3.ZERO, [Vector2(0.22, 0), Vector2(0.2, 0.05), Vector2(0.07, 0.12), Vector2(0.06, 1.15), Vector2(0.12, 1.2)], Color("4f6b73"), 10)
			kit.bevel("steel", Vector3(0, 1.4, 0), Vector3(0.34, 0.36, 0.3), Color("4f6b73"), 0.08)
			for x: float in [-0.09, 0.09]:
				kit.rod("steel", Vector3(x, 1.42, 0.12), Vector3(x, 1.42, -0.32), 0.075, 0.085, Props.GALVANISED, 10)
			kit.column(Vector3.ZERO, 0.2, 1.55))
	kit.within(Vector3(west + 1.8, y, north + 24.5), 90.0, func() -> void:
		for x: float in [-0.8, 0.8]:
			kit.box("boards", Vector3(x, 0.55, 0), Vector3(0.12, 1.1, 0.12), Props.CREOSOTE)
		kit.turned("boards", Vector3(0, 1.12, 0), Vector3(2.0, 0.08, 0.95), Vector3(28, 0, 0), Props.CREOSOTE)
		kit.turned("steel", Vector3(0, 1.17, 0.02), Vector3(1.86, 0.03, 0.82), Vector3(28, 0, 0), Color("33535c"))
		kit.words("KELP HEAD  •  EST. 1894", Vector3(0, 1.2, 0.05), 0.12, Props.CREAM, 0.0, -62.0, 25.0)
		kit.solid(Vector3(0, 0.6, 0), Vector3(1.9, 1.2, 0.5)))
	for i in 5:
		var spot := Vector3([-13.0, -15.0, 6.0, -4.0, 12.0][i], 0, [-318.0, -340.0, -361.0, -359.0, -295.0][i])
		spot.y = land.soil_at(spot.x, spot.z) - 0.2
		kit.also = "region_trunks"
		if land.soil_plane(spot.x, spot.z).normal.y > 0.8:
			props.pine(spot, i * 1.3, 6.5 + i % 3 * 1.6, i % 3, EVERGREENS[i % 4])
		kit.also = ""


# Water and air

func _sea() -> void:
	const STEP := 8.0
	var ship := Layout.ship_place()
	var bow := ship * Vector3(46, 0, 0)
	var stern := ship * Vector3(-46, 0, 0)
	var wide := int(360.0 / STEP) + 1
	var deep := int(Layout.HALF * 2.0 / STEP) + 1
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	for row in deep:
		for column in wide:
			var spot := Vector2(Layout.WEST + column * STEP, row * STEP - Layout.HALF)
			var soil := land.point(mini(column * 2, land.columns - 1), mini(row * 2, land.rows - 1)).y
			var off := maxf(-land.shore_at(spot.x, spot.y), 0.0)
			for stack in Layout.STACKS:
				off = minf(off, maxf(spot.distance_to(Vector2(stack.x, stack.y)) - stack.z, 0.0))
			var beside := Geometry2D.get_closest_point_to_segment(spot, Vector2(bow.x, bow.z), Vector2(stern.x, stern.z))
			off = minf(off, maxf(spot.distance_to(beside) - 8.0, 0.0))
			points.append(Vector3(spot.x, Layout.SEA, spot.y))
			tints.append(Color(clampf((Layout.SEA - soil) / 16.0, 0.0, 1.0), clampf(off / 30.0, 0.0, 1.0), 0.0))
	for row in deep - 1:
		for column in wide - 1:
			var a := row * wide + column
			var lowest := INF
			for corner: int in [0, 1, 2]:
				for other: int in [0, 1, 2]:
					lowest = minf(lowest, land.point(mini(column * 2 + corner, land.columns - 1), mini(row * 2 + other, land.rows - 1)).y)
			if lowest < Layout.SEA + 0.4:
				order.append_array([a, a + 1, a + wide, a + 1, a + wide + 1, a + wide])
	# Open water out to the horizon, and past both ends of the region.
	const FAR := 3600.0
	for area: Rect2 in [Rect2(-FAR, -FAR, FAR + Layout.WEST, FAR * 2.0), Rect2(Layout.WEST, -FAR, 242, FAR - Layout.HALF), Rect2(Layout.WEST, Layout.HALF, 242, FAR - Layout.HALF)]:
		var first := points.size()
		for corner: Vector2 in [area.position, Vector2(area.end.x, area.position.y), Vector2(area.position.x, area.end.y), area.end]:
			points.append(Vector3(corner.x, Layout.SEA, corner.y))
			tints.append(Color(1, 1, 0))
		order.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := MeshInstance3D.new()
	piece.name = "Ocean"
	piece.mesh = mesh
	var skin := ShaderMaterial.new()
	skin.shader = load(HERE + "ocean.gdshader")
	piece.material_override = skin
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.root.add_child(piece)


func _mist() -> void:
	var skin := ShaderMaterial.new()
	skin.shader = load(HERE + "sea_mist.gdshader")
	for bank: Array in [
		[Vector3(-70, -13, -300), 70.0, 190.0, 22.0], [Vector3(-130, -11, -390), 100.0, 220.0, 26.0], [Vector3(10, -12, -215), 60.0, 120.0, 18.0],
		[Vector3(-150, -12, 40), 90.0, 260.0, 22.0], [Vector3(-170, -11, 230), 60.0, 200.0, 24.0], [Vector3(-70, -12, 385), 120.0, 200.0, 22.0],
		[Vector3(205, 30, -330), 80.0, 240.0, 34.0], [Vector3(200, 26, -60), 90.0, 220.0, 32.0], [Vector3(215, 32, 200), 85.0, 240.0, 34.0], [Vector3(190, 30, 400), 95.0, 220.0, 34.0],
	]:
		var sheet := MeshInstance3D.new()
		sheet.name = "Mist"
		var mesh := QuadMesh.new()
		mesh.size = Vector2(bank[2], bank[3])
		sheet.mesh = mesh
		sheet.material_override = skin
		sheet.position = bank[0]
		sheet.rotation_degrees.y = bank[1]
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kit.root.add_child(sheet)
