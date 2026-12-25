extends Node3D
## What the dead leave behind: four sculpted pickups that turn above the floor, blink, and go.
## The host decides where they are. Guests are told and only draw them.

const Kit := preload("res://scripts/map_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

## The order is sent to other players, so only ever add to the end.
enum Kind { AMMO, DOUBLE, INSTA, PLATE }

const LIFETIME := 24.0
const BLINK_FROM := 7.0
const REACH := 1.9
const MOST := 4
const HOVER := 0.72
const DOUBLE_TIME := 30.0
const INSTA_TIME := 20.0
const TITLES := ["MAX AMMO", "DOUBLE POINTS", "INSTA-KILL", "ARMOR PLATE"]
const TINTS := [Color("3FBF6C"), Color("FFC23D"), Color("EE3B4B"), Color("3D7BFF")]

const INK := Color("1B2130")
const CREAM := Color("FFF1D0")
const GOLD := Color("FFC23D")
const BRASS := Color("F0A92E")
const GREEN := Color("2F9E57")
const CRIMSON := Color("D1203A")
const COBALT := Color("2456D6")

var _live := {}  # id -> {"kind", "left", "node", "model", "age"}
var _next_id := 1

static var _meshes := {}
static var _glows := {}


func count() -> int:
	return _live.size()


## Leave one on the floor here. `at` is in the world.
func drop(kind: int, at: Vector3) -> int:
	var id := _next_id
	_next_id += 1
	_place(id, kind, at, LIFETIME)
	return id


func clear() -> void:
	for id in _live.keys():
		_remove(id)


## The first one within reach of someone standing here, taken off the floor. -1 for none.
func take(at: Vector3) -> int:
	for id in _live:
		var gap: Vector3 = at - _live[id]["node"].global_position
		if absf(gap.y) < 1.5 and Vector2(gap.x, gap.z).length() < REACH:
			var kind: int = _live[id]["kind"]
			_remove(id)
			return kind
	return -1


func pack() -> Array:
	var rows := []
	for id in _live:
		var at: Vector3 = _live[id]["node"].position
		rows.append([id, _live[id]["kind"], snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(_live[id]["left"], 0.1)])
	return rows


func apply(rows: Array) -> void:
	var seen := {}
	for row: Array in rows:
		var id := int(row[0])
		seen[id] = true
		if _live.has(id):
			_live[id]["left"] = float(row[5])
		elif int(row[1]) >= 0 and int(row[1]) < TITLES.size() and _live.size() < MOST * 2:
			_place(id, int(row[1]), to_global(Vector3(row[2], row[3], row[4])), float(row[5]))
	for id in _live.keys():
		if not seen.has(id):
			_remove(id)


func _process(delta: float) -> void:
	for id in _live.keys():
		var it: Dictionary = _live[id]
		it["left"] -= delta
		it["age"] += delta
		if it["left"] <= 0.0:
			_remove(id)
			continue
		var model: Node3D = it["model"]
		var age: float = it["age"]
		model.position.y = HOVER + 0.07 * sin(age * 2.4)
		model.rotation.y = age * 1.5
		var size := 1.0 - pow(1.0 - minf(age / 0.35, 1.0), 3.0)
		var left: float = it["left"]
		if left < BLINK_FROM:
			if HUD_PREFS.reduced_flashes():
				size *= lerpf(0.45, 1.0, left / BLINK_FROM)  # It shrinks instead.
			else:
				model.visible = fposmod(left * lerpf(5.0, 1.8, left / BLINK_FROM), 1.0) > 0.35
		model.scale = Vector3.ONE * maxf(size, 0.01)


func _remove(id: int) -> void:
	_live[id]["node"].queue_free()
	_live.erase(id)


func _place(id: int, kind: int, at: Vector3, left: float) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = at
	var model := MeshInstance3D.new()
	model.mesh = _mesh(kind)
	model.material_override = _paint(kind)
	model.position.y = HOVER
	node.add_child(model)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(1.7, 1.7)
	var pool := MeshInstance3D.new()
	pool.mesh = sheet
	pool.material_override = _pool(kind)
	pool.position.y = 0.04
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(pool)
	_live[id] = {"kind": kind, "left": left, "node": node, "model": model, "age": 0.0}


# --- Models. Each is about half a meter across, centered, and reads the same from behind. ----

static func _mesh(kind: int) -> Mesh:
	if not _meshes.has(kind):
		var kit := Kit.new()
		kit.ground_shade = false
		match kind:
			Kind.AMMO: _crate(kit)
			Kind.DOUBLE: _badge(kit)
			Kind.INSTA: _skull(kit)
			Kind.PLATE: _plate(kit)
		var holder := Node3D.new()
		_meshes[kind] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[kind]


# Lit from within a little, so it stands out in a dark corner.
static func _paint(kind: int) -> StandardMaterial3D:
	var key := ["paint", kind]
	if not _glows.has(key):
		var paint := Kit.painted()
		paint.emission_enabled = true
		paint.emission = TINTS[kind]
		paint.emission_energy_multiplier = 0.22
		_glows[key] = paint
	return _glows[key]


static func _pool(kind: int) -> StandardMaterial3D:
	var key := ["pool", kind]
	if not _glows.has(key):
		var tint: Color = TINTS[kind]
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.55, 0.66, 0.72, 0.78, 1.0])
		fade.colors = PackedColorArray([Color(tint, 0.42), Color(tint, 0.20), Color(tint, 0.85), Color(tint, 0.85), Color(tint, 0.12), Color(tint, 0.0)])
		var spread := GradientTexture2D.new()
		spread.width = 128
		spread.height = 128
		spread.gradient = fade
		spread.fill = GradientTexture2D.FILL_RADIAL
		spread.fill_from = Vector2(0.5, 0.5)
		spread.fill_to = Vector2(1.0, 0.5)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_texture = spread
		_glows[key] = glow
	return _glows[key]


static func _crate(kit: Kit) -> void:
	kit.box(Vector3(0, -0.04, 0), Vector3(0.62, 0.32, 0.38), GREEN, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.15, 0), Vector3(0.66, 0.08, 0.42), GREEN.lightened(0.14), Basis.IDENTITY, 0.025)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.21, -0.02, 0), Vector3(0.06, 0.4, 0.44), INK, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 0.335, 0.0, 0), Vector3(0.04, 0.05, 0.18), CREAM, Basis.IDENTITY, 0.0)
		# Three cartridges in relief on the front and the back.
		for i in 3:
			var foot := Vector3(-0.1 + i * 0.1, -0.13, side * 0.2)
			kit.tube(foot, foot + Vector3(0, 0.15, 0), 0.032, BRASS, 10)
			kit.tube(foot + Vector3(0, 0.15, 0), foot + Vector3(0, 0.225, 0), 0.028, CREAM, 10, 0.006)
	kit.box(Vector3(0, 0.215, 0), Vector3(0.2, 0.05, 0.06), INK, Basis.IDENTITY, 0.0)


static func _badge(kit: Kit) -> void:
	kit.tube(Vector3(0, 0, -0.04), Vector3(0, 0, 0.04), 0.3, GOLD, 32)
	_ring(kit, 0.295, Vector3(0.062, 0.05, 0.13), Color("E08A12"))
	for way: float in [0.0, PI]:
		kit.frame = Transform3D(Basis(Vector3.UP, way), Vector3.ZERO)
		var z := 0.055
		for bar: Array in [[Vector3(-0.1, 0.125, z), Vector3(0.15, 0.05, 0.05)], [Vector3(-0.05, 0.065, z), Vector3(0.05, 0.13, 0.05)],
				[Vector3(-0.1, 0.0, z), Vector3(0.15, 0.05, 0.05)], [Vector3(-0.15, -0.065, z), Vector3(0.05, 0.13, 0.05)],
				[Vector3(-0.1, -0.125, z), Vector3(0.15, 0.05, 0.05)]]:
			kit.box(bar[0], bar[1], INK, Basis.IDENTITY, 0.0)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(0.105, -0.02, z), Vector3(0.05, 0.27, 0.05), INK, Basis(Vector3.BACK, side * 0.62), 0.0)
	kit.frame = Transform3D.IDENTITY


static func _skull(kit: Kit) -> void:
	kit.tube(Vector3(0, 0, -0.035), Vector3(0, 0, 0.035), 0.27, CRIMSON, 32)
	_ring(kit, 0.29, Vector3(0.06, 0.045, 0.11), CRIMSON.darkened(0.35))
	for i in 4:
		var turn := Basis(Vector3.BACK, PI * 0.5 * i)
		kit.box(turn * Vector3(0, 0.32, 0), Vector3(0.05, 0.13, 0.09), CREAM, turn, 0.0)
	for way: float in [0.0, PI]:
		kit.frame = Transform3D(Basis(Vector3.UP, way), Vector3.ZERO)
		kit.box(Vector3(0, 0.055, 0.06), Vector3(0.27, 0.21, 0.13), CREAM, Basis.IDENTITY, 0.055)
		kit.box(Vector3(0, -0.075, 0.055), Vector3(0.17, 0.12, 0.1), CREAM, Basis.IDENTITY, 0.02)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.062, 0.03, 0.122), Vector3(0.076, 0.07, 0.02), INK, Basis(Vector3.BACK, side * -0.22), 0.0)
			kit.box(Vector3(side * 0.028, -0.1, 0.106), Vector3(0.012, 0.07, 0.01), INK, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, -0.035, 0.122), Vector3(0.026, 0.04, 0.02), INK, Basis(Vector3.BACK, PI * 0.25), 0.0)
	kit.frame = Transform3D.IDENTITY


# A rifle plate with its corners cut for the shoulders, in a cobalt cover.
static func _plate(kit: Kit) -> void:
	var cut := PackedVector2Array([Vector2(-0.22, 0.3), Vector2(0.22, 0.3), Vector2(0.24, 0.27), Vector2(0.24, -0.12), Vector2(0.13, -0.32), Vector2(-0.13, -0.32), Vector2(-0.24, -0.12), Vector2(-0.24, 0.27)])
	for way: float in [0.0, PI]:
		# plate() draws lying down. Stood up, its top faces forward and -z becomes up.
		kit.frame = Transform3D(Basis(Vector3.UP, way) * Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		kit.plate(cut, 0.0, 0.05, COBALT.darkened(0.45))
		var inner := PackedVector2Array()
		for p in cut:
			inner.append(p * 0.86)
		kit.plate(inner, 0.05, 0.085, COBALT)
		kit.frame = Transform3D(Basis(Vector3.UP, way), Vector3.ZERO)
		for i in 3:
			kit.box(Vector3(0, -0.02 - i * 0.075, 0.09), Vector3(0.32 - i * 0.03, 0.03, 0.025), COBALT.lightened(0.3), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 0.115, 0.092), Vector3(0.2, 0.09, 0.025), CREAM, Basis.IDENTITY, 0.0)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.045, 0.115, 0.108), Vector3(0.09, 0.022, 0.012), COBALT, Basis(Vector3.BACK, side * -0.5), 0.0)
	kit.frame = Transform3D.IDENTITY


static func _ring(kit: Kit, radius: float, bar: Vector3, tint: Color) -> void:
	for i in 32:
		var turn := Basis(Vector3.BACK, TAU * i / 32.0)
		kit.box(turn * Vector3(0, radius, 0), bar, tint, turn, 0.0)
