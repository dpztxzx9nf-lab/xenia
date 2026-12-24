class_name WorldHorizon
extends RefCounted
## Big simple shapes that tell you where you are from one or two kilometres away. They
## stand in the real world, so walking towards one brings you to it.

const STONE := Color("7F8794")
const STONE_DARK := Color("68707E")
const SNOW := Color("F1F6FA")
const TANK := Color("E9E2CF")
const CORAL := Color("E8453C")
const STEEL := Color("5C6163")
const CRANE := Color("F56B1A")
const GLASS := Color("FFD35A")

## Peaks and buttes past the edge of the core world: [x, z, radius, height, seed].
const PEAKS: Array[Array] = [
	[-1500, -3050, 760, 720, 3], [-620, -3300, 820, 900, 5], [260, -3420, 900, 1040, 8],
	[1130, -3200, 800, 820, 13], [1960, -2950, 720, 660, 21],
]
const BUTTES: Array[Array] = [
	[2950, -900, 330, 250, 2], [3180, -120, 420, 310, 4], [2900, 620, 260, 215, 6], [3350, 1180, 380, 270, 9],
]


## Every landmark as {"name", "mesh", "place"}.
static func build(field: WorldField) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var peaks := WorldMeshBrush.new()
	for peak in PEAKS:
		_peak(peaks, Vector3(peak[0], 0, peak[1]), peak[2], peak[3], peak[4])
	out.append({"name": "AlpinePeaks", "mesh": peaks.commit(), "place": Transform3D()})
	var buttes := WorldMeshBrush.new()
	for butte in BUTTES:
		_butte(buttes, Vector3(butte[0], 0, butte[1]), butte[2], butte[3], butte[4])
	out.append({"name": "MesaButtes", "mesh": buttes.commit(), "place": Transform3D()})
	# Beside its place rather than on it, so the place itself stays free to build on.
	for item: Array in [["WaterTower", &"main_street", 0.72, Vector2(0.8, -0.6), _water_tower()],
			["Lighthouse", &"lighthouse", 0.35, Vector2(0.3, 0.95), _lighthouse()],
			["PortCranes", &"kelp_bay_port", 0.8, Vector2(0.25, 0.97), _cranes()]]:
		var stamp := field.poi_stamp(item[1])
		if stamp.is_empty():
			continue
		var at: Vector2 = stamp["center"] + item[3].normalized() * stamp["radius"] * item[2]
		out.append({"name": item[0], "mesh": item[4], "place": Transform3D(Basis(), Vector3(at.x, field.height_at(at.x, at.y), at.y))})
	return out


static func _wobble(number: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.frequency = 0.55
	noise.fractal_octaves = 2
	return noise


## Rings of a rough cone. `profile` holds [height, radius, colour above] from 0 to 1.
static func _stack(brush: WorldMeshBrush, foot: Vector3, radius: float, tall: float, number: int, sides: int, rough: float, profile: Array) -> void:
	var noise := _wobble(number)
	var rings: Array[PackedVector3Array] = []
	for level: Array in profile:
		var ring := PackedVector3Array()
		for i in sides + 1:
			var angle := TAU * (i % sides) / sides
			var way := Vector3(cos(angle), 0, sin(angle))
			var out: float = level[1] * (1.0 + rough * noise.get_noise_3d(way.x * 2.2, level[0] * 3.0, way.z * 2.2))
			var up: float = level[0] * (1.0 + rough * 0.35 * noise.get_noise_3d(way.x * 3.0 + 9.0, level[0], way.z * 3.0))
			ring.append(foot + way * out * radius + Vector3(0, up * tall, 0))
		rings.append(ring)
	for r in rings.size() - 1:
		for i in sides:
			var color: Color = profile[r][2]
			if i % 3 == 0:
				color = color.darkened(0.06)
			brush.quad(rings[r][i], rings[r + 1][i], rings[r + 1][i + 1], rings[r][i + 1], color)
	var top := Vector3.ZERO
	for i in sides:
		top += rings[-1][i] / sides
	for i in sides:
		brush.tri(top, rings[-1][i + 1], rings[-1][i], profile[-1][2])


static func _peak(brush: WorldMeshBrush, foot: Vector3, radius: float, tall: float, number: int) -> void:
	_stack(brush, foot - Vector3(0, 40, 0), radius, tall, number, 17, 0.62, [
		[0.0, 1.0, Color("4C7A50")], [0.22, 0.7, STONE_DARK], [0.42, 0.47, STONE], [0.62, 0.29, SNOW], [0.84, 0.14, SNOW], [1.0, 0.035, SNOW]])


static func _butte(brush: WorldMeshBrush, foot: Vector3, radius: float, tall: float, number: int) -> void:
	_stack(brush, foot - Vector3(0, 10, 0), radius, tall, number, 16, 0.3, [
		[0.0, 1.35, Color("D08A52")], [0.36, 0.84, Color("B5472B")], [0.55, 0.79, Color("DD8248")], [0.63, 0.77, Color("A23C28")],
		[0.84, 0.74, Color("CF6236")], [0.93, 0.72, Color("BF5230")], [1.0, 0.7, Color("DB9558")]])


## Bigger than life, to be made out from the other side of the bay.
static func _grown(brush: WorldMeshBrush, by: float) -> ArrayMesh:
	for i in brush.vertices.size():
		brush.vertices[i] *= by
	return brush.commit()


static func _water_tower() -> ArrayMesh:
	var brush := WorldMeshBrush.new()
	for i in 6:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6)
		var next := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 6)
		brush.beam(way * 8.0 - Vector3(0, 1, 0), way * 5.6 + Vector3(0, 27, 0), 0.8, 0.8, STEEL)
		for up: float in [9.0, 18.0]:
			var wide := lerpf(8.0, 5.6, (up + 1.0) / 28.0)
			brush.beam(way * wide + Vector3(0, up, 0), next * wide + Vector3(0, up, 0), 0.4, 0.4, STEEL)
	brush.cone(Transform3D(), 1.1, 1.1, 27.0, 8, STEEL.lightened(0.15))
	brush.cone(Transform3D(Basis(), Vector3(0, 25.5, 0)), 3.0, 8.0, 3.0, 16, TANK.darkened(0.1))
	brush.cone(Transform3D(Basis(), Vector3(0, 28.5, 0)), 8.0, 8.0, 3.2, 16, TANK)
	brush.cone(Transform3D(Basis(), Vector3(0, 31.7, 0)), 8.05, 8.05, 2.8, 16, CORAL)
	brush.cone(Transform3D(Basis(), Vector3(0, 34.5, 0)), 8.0, 8.0, 2.0, 16, TANK)
	brush.cone(Transform3D(Basis(), Vector3(0, 36.5, 0)), 8.6, 0.5, 5.0, 16, CORAL.darkened(0.12))
	return brush.commit()


static func _lighthouse() -> ArrayMesh:
	var brush := WorldMeshBrush.new()
	brush.cone(Transform3D(Basis(), Vector3(0, -1.5, 0)), 6.6, 6.2, 3.0, 12, Color("A7A39A"))
	for i in 5:
		var low := lerpf(4.6, 3.0, i / 5.0)
		brush.cone(Transform3D(Basis(), Vector3(0, 1.5 + i * 6.0, 0)), low, lerpf(4.6, 3.0, (i + 1) / 5.0), 6.0, 14, CORAL if i % 2 else Color("F4F1E6"))
	brush.cone(Transform3D(Basis(), Vector3(0, 31.5, 0)), 4.3, 4.3, 0.7, 14, Color("2B3038"))
	brush.cone(Transform3D(Basis(), Vector3(0, 32.2, 0)), 2.3, 2.3, 3.6, 10, GLASS)
	brush.cone(Transform3D(Basis(), Vector3(0, 35.8, 0)), 3.0, 0.2, 2.8, 12, CORAL)
	return _grown(brush, 1.45)


## Two container cranes reaching out over the bay, which is towards +z.
static func _cranes() -> ArrayMesh:
	var brush := WorldMeshBrush.new()
	for x: float in [-26.0, 24.0]:
		var o := Vector3(x, 0, 0)
		for sx: float in [-7.0, 7.0]:
			for sz: float in [-9.0, 9.0]:
				brush.beam(o + Vector3(sx, -2, sz), o + Vector3(sx, 34, sz), 1.5, 1.5, CRANE)
			brush.beam(o + Vector3(sx, 13, -9), o + Vector3(sx, 13, 9), 1.2, 1.2, CRANE)
			brush.beam(o + Vector3(sx, 13, -9), o + Vector3(sx, 33, 9), 0.8, 0.8, CRANE)
			brush.beam(o + Vector3(sx * 0.35, 35, -22), o + Vector3(sx * 0.35, 35, 44), 1.3, 2.0, CRANE)
			brush.beam(o + Vector3(sx, 34, 9), o + Vector3(sx * 0.3, 52, 5), 1.2, 1.2, CRANE)
			brush.beam(o + Vector3(sx * 0.3, 52, 5), o + Vector3(sx * 0.35, 36, 40), 0.6, 0.6, STEEL)
			brush.beam(o + Vector3(sx * 0.3, 52, 5), o + Vector3(sx * 0.35, 36, -20), 0.6, 0.6, STEEL)
		for sz: float in [-9.0, 9.0]:
			brush.beam(o + Vector3(-7, 33, sz), o + Vector3(7, 33, sz), 1.3, 1.6, CRANE)
			brush.beam(o + Vector3(-7, 13, sz), o + Vector3(7, 13, sz), 1.2, 1.2, CRANE)
		brush.box(Transform3D(Basis(), o + Vector3(0, 37.5, -14)), Vector3(7, 5, 11), Color("F4F1E6"))
		brush.box(Transform3D(Basis(), o + Vector3(0, 32.5, 26)), Vector3(3.4, 3, 4), Color("2B3038"))
	return brush.commit()
