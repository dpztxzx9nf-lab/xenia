class_name WorldWilderness
extends RefCounted
## What grows and lies on the land. Every plant belongs to a cell of a world-wide grid and
## is decided by that cell alone, so it is the same for everyone and in every tile.
##
## Near tiles draw all of it. The next ring draws the larger trees among the same ones
## with a simpler mesh, so a forest does not end 300 m away.

const Density := preload("res://scripts/world_gen/density/density_plan.gd")
const CELL := 8.0
const FAR_CELL := 24.0  # a whole number of cells
const SEED := 77003
## Steeper than this is bare cliff.
const TREE_SLOPE := 0.72
const PLANT_SLOPE := 0.9
const ROAD_CLEAR := 7.0
## What reaches out past the level ground of its place: its area from the middle of the pad.
const YARDS: Dictionary[StringName, Rect2] = {&"gull_cove": Rect2(-34, 90, 148, 146)}


## Transforms by mesh name, relative to the middle of the tile. Safe on a worker thread.
static func scatter(field: WorldField, x: float, z: float, size: float, ground: Callable, far: bool) -> Dictionary[StringName, Array]:
	var found: Dictionary[StringName, Array] = {}
	var cell := FAR_CELL if far else CELL
	var count := roundi(size / cell)
	var middle := Vector2(x + size * 0.5, z + size * 0.5)
	for j in count:
		for i in count:
			# The far ring looks at one cell in nine, by the same numbering.
			var cx := roundi(x / CELL) + i * roundi(cell / CELL)
			var cz := roundi(z / CELL) + j * roundi(cell / CELL)
			var dice := hash(Vector3i(cx, cz, SEED))
			var px := (cx + 0.1 + 0.8 * _part(dice, 0)) * CELL
			var pz := (cz + 0.1 + 0.8 * _part(dice, 6)) * CELL
			var pick := _pick(field, px, pz, _part(dice, 12), _part(dice, 18), ground, far)
			if pick.is_empty():
				continue
			var tall: float = pick[1] * lerpf(0.75, 1.3, _part(dice, 24)) * (1.35 if far else 1.0)
			var stout := tall * (1.35 if far else 1.0)
			var turned := Basis(Vector3.UP, TAU * _part(dice, 9)).scaled(Vector3(stout, tall, stout))
			if not found.has(pick[0]):
				found[pick[0]] = []
			found[pick[0]].append(Transform3D(turned, Vector3(px - middle.x, pick[2], pz - middle.y)))
	return found


static func _part(dice: int, shift: int) -> float:
	return ((dice >> shift) & 63) / 63.0


## [mesh, size, height] for one cell, or nothing.
static func _pick(field: WorldField, x: float, z: float, luck: float, which: float, ground: Callable, far: bool) -> Array:
	var under: Vector2 = ground.call(x, z)  # height, slope
	var h := under.x
	var slope := under.y
	if h < 2.2 or slope > PLANT_SLOPE:
		return []
	for pad in field.pads:
		if Vector2(x - pad["x"], z - pad["z"]).length_squared() < pow(pad["inner"] + 14.0, 2.0):
			return []
	for id in YARDS:
		if YARDS[id].has_point(Vector2(x - field.poi(id).get("x", INF), z - field.poi(id).get("z", INF))):
			return []
	if field.roads and field.roads.gap_at(x, z) < ROAD_CLEAR:
		return []
	if Density.clears(field, x, z, 2.0):
		return []
	if WorldField.has_river(z) and absf(x) < 1000.0 and absf(x - field.river_x(z)) < 32.0:
		return []
	var weights := field.biome_weights(x, z)
	var damp := field.moisture_from(x, z, weights)
	var trees_grow := slope < TREE_SLOPE
	match weights.max_axis_index():
		WorldField.Biome.ALPINE:
			var line := WorldField.TREELINE + (which - 0.5) * 60.0
			if trees_grow and h < line and luck < 0.16 + damp * 0.62 - slope * 0.25:
				return [&"pine_far" if far else &"pine", lerpf(1.25, 0.7, smoothstep(180.0, WorldField.TREELINE, h)), h]
			if not far and luck > 0.93:
				return [&"rock", 1.1, h]
		WorldField.Biome.DESERT:
			if far:
				return []
			if slope < 0.3 and luck < 0.05:
				return [&"cactus", 1.1, h]
			if slope < 0.5 and luck < 0.2:
				return [&"sage", 1.0, h]
			if luck > 0.95:
				return [&"red_rock", 0.9 + slope, h]
		WorldField.Biome.COAST:
			if trees_grow and h > 9.0 and luck < damp * 0.34:
				return [&"pine_far" if far else &"pine", 0.8, h]
			if not far and h > 5.0 and luck > 0.82:
				return [&"tuft" if which < 0.6 else &"bush", 1.0, h]
			if not far and luck < 0.03:
				return [&"rock", 1.0, h]
		_:
			# Woods where it is damp or hilly, open country between them.
			var wood := smoothstep(0.56, 0.78, damp + slope * 0.5)
			if trees_grow and luck < 0.012 + wood * 0.42:
				var pine := which < 0.35 + smoothstep(60.0, 120.0, h) * 0.5
				if far:
					return [&"pine_far" if pine else &"oak_far", 1.0, h]
				return [&"pine" if pine else &"oak", 1.0, h]
			if not far and luck > 0.7:
				if luck > 0.985:
					return [&"rock", 0.7, h]
				return [&"tuft" if which < 0.8 else &"bush", 1.0, h]
	return []
