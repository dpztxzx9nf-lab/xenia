extends Node

## The Gunsmith's exploded view. It pulls a weapon's pieces apart along its own axes and puts
## them back. The body of each weapon is one mesh, so it is cut into receiver, barrel, stock
## and so on the first time it is opened. While the weapon is closed the uncut mesh shows.

signal closed

const Sockets := preload("res://scripts/weapon_sockets.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")

const SECONDS := 0.55
const KEEP := 12
const FAR := 9.0

## Where each body comes apart, as X positions: behind `stock`, ahead of `front`, and ahead
## of `muzzle`. A "_box" key is an exact box instead, for a piece that is not a clean slice,
## and "keep_box" holds a pistol grip on the receiver where it leans back under the stock.
const SPLITS := {
	"m4": {"stock": -0.0615, "front": 0.1950, "muzzle": 0.5970},
	"ak": {"keep_box": AABB(Vector3(-0.0950, -1.0, -1.0), Vector3(0.2, 0.9950, 2.0)), "stock": -0.0795, "front": 0.1970, "muzzle": 0.5660},
	"scar": {"keep_box": AABB(Vector3(-0.0700, -1.0, -1.0), Vector3(0.2, 1.1000, 2.0)), "stock": -0.0415, "front": 0.2250, "muzzle": 0.6095},
	"rattler": {"stock": -0.0540, "front": 0.2220, "muzzle": 0.3895},
	"mpx": {"stock": -0.0620, "front": 0.2460, "muzzle": 0.3920},
	"mp5": {"stock": -0.1125, "front": 0.1940, "muzzle": 0.3795},
	"aug": {"front": 0.2101, "muzzle": 0.3560},
	"tavor": {"front": 0.1365, "muzzle": 0.4158},
	"mp7": {"stock": -0.1275, "front": 0.2105, "muzzle": 0.2322},
	"m18": {"front_box": AABB(Vector3(0.050, 0.1555, -1.0), Vector3(2.0, 1.0, 2.0))},
	"spas12": {"stock": 0.0400, "front": 0.2955},
	"ruger22": {"stock_box": AABB(Vector3(-1.0, -1.0, -1.0), Vector3(1.4120, 1.0430, 2.0)), "front": 0.2070},
	"mini14": {"stock_box": AABB(Vector3(-1.0, -1.0, -1.0), Vector3(1.4130, 1.0420, 2.0)), "front": 0.2070, "muzzle": 0.5978},
	"lever3030": {"stock": 0.0155, "front": 0.1725},
	"m1911": {"front_box": AABB(Vector3(0.050, 0.1565, -1.0), Vector3(2.0, 1.0, 2.0))},
	"honeybadger": {"stock": -0.0580, "front": 0.1930, "muzzle": 0.3530},
	"galil": {"stock": -0.0850, "front": 0.2000, "muzzle": 0.5075},
	"mp9": {"stock": -0.0860, "front": 0.1735, "muzzle": 0.2135},
	"staccato": {"front_box": AABB(Vector3(0.050, 0.1560, -1.0), Vector3(2.0, 1.0, 2.0))},
	"mcx_spear": {"stock": -0.0745, "front": 0.1930, "muzzle": 0.5590},
	"vss": {"stock": -0.0480, "front": 0.1775, "muzzle": 0.3050},
	"ksg": {"front": 0.1565},
	"uzi": {"stock_box": AABB(Vector3(-1.0, -1.0, -1.0), Vector3(0.9155, 1.0985, 2.0)), "front": 0.3050},
	"glock": {"front_box": AABB(Vector3(0.050, 0.1590, -1.0), Vector3(2.0, 1.0, 2.0))},
	"deagle": {"front_box": AABB(Vector3(0.050, 0.1580, -1.0), Vector3(2.0, 1.0, 2.0))},
	"revolver": {"front": 0.0930, "stock_box": AABB(Vector3(-1.0, -1.0, -1.0), Vector3(1.0170, 1.0500, 2.0))},
	"mossberg": {"stock": -0.0460, "front": 0.2000},
	"mac1014": {"stock": 0.0420, "front": 0.2900},
	"sawed_off": {"stock": 0.0760, "front": 0.3050, "muzzle": 0.6640},
	"svch": {"stock": -0.0450, "front": 0.1680, "muzzle": 0.7270},
	# The wooden stock runs under the whole action, so the action lifts out of it.
	"bolt": {"stock_box": AABB(Vector3(-1.0, -1.0, -1.0), Vector3(1.4600, 1.0490, 2.0)), "front": 0.2200, "muzzle": 0.6995},
	"cal50": {"stock": -0.0450, "front": 0.2320, "muzzle": 0.8310},
	"lmg_tan": {"stock": -0.0620, "front": 0.3350, "muzzle": 0.7575},
	"crossbow": {"stock": -0.0720, "front": 0.1400, "muzzle": 0.4150},
}

## How far each group travels, in metres on a weapon of ordinary length.
const TRAVEL := {
	"stock": Vector3(-0.110, 0.0, 0.0), "front": Vector3(0.085, 0.0, 0.0), "muzzle": Vector3(0.175, 0.0, 0.0),
	"optic": Vector3(0.0, 0.095, 0.0), "mag": Vector3(0.0, -0.110, 0.0), "under": Vector3(0.085, -0.085, 0.0),
	"side": Vector3(0.085, 0.0, 0.090), "action": Vector3.ZERO, "handle": Vector3(-0.045, 0.045, 0.0),
	"pump": Vector3(0.085, -0.075, 0.0), "cover": Vector3(0.0, 0.060, 0.0),
}
## Weapons whose pieces come away in their own directions.
const OWN := {
	"glock": {"front": Vector3(0.030, 0.060, 0.0), "action": Vector3(0.0, 0.135, 0.0), "muzzle": Vector3(0.120, 0.060, 0.0), "side": Vector3(0.060, -0.070, 0.0), "mag": Vector3(-0.048, -0.165, 0.0)},
	"m18": {"front": Vector3(0.030, 0.060, 0.0), "action": Vector3(0.0, 0.135, 0.0), "muzzle": Vector3(0.120, 0.060, 0.0), "side": Vector3(0.060, -0.070, 0.0), "mag": Vector3(-0.040, -0.165, 0.0)},
	"deagle": {"front": Vector3(0.060, 0.060, 0.0), "action": Vector3(-0.020, 0.140, 0.0), "muzzle": Vector3(0.150, 0.060, 0.0), "side": Vector3(0.060, -0.040, 0.0), "optic": Vector3(0.060, 0.150, 0.0), "mag": Vector3(-0.020, -0.165, 0.0)},
	"revolver": {"front": Vector3(0.075, 0.0, 0.0), "stock": Vector3(-0.020, -0.055, 0.0), "muzzle": Vector3(0.120, 0.0, 0.0), "side": Vector3(0.075, -0.045, 0.0), "optic": Vector3(0.0, 0.060, 0.0)},
	"uzi": {"front": Vector3(0.090, 0.0, 0.0), "mag": Vector3(0.0, -0.165, 0.0), "stock": Vector3(-0.080, -0.050, 0.0), "under": Vector3(0.0, -0.075, 0.0), "side": Vector3(0.0, 0.0, 0.080), "muzzle": Vector3(0.170, 0.0, 0.0)},
	"ruger22": {"stock": Vector3(0.0, -0.085, 0.0), "mag": Vector3(0.0, -0.165, 0.0), "under": Vector3(0.0, -0.150, 0.0)},
	"mini14": {"stock": Vector3(0.0, -0.085, 0.0), "mag": Vector3(0.0, -0.165, 0.0), "under": Vector3(0.0, -0.150, 0.0)},
	"lever3030": {"lever": Vector3(-0.030, -0.095, 0.0), "hammer": Vector3(-0.055, 0.060, 0.0)},
	"m1911": {"front": Vector3(0.030, 0.060, 0.0), "action": Vector3(0.0, 0.135, 0.0), "muzzle": Vector3(0.120, 0.060, 0.0), "side": Vector3(0.060, -0.070, 0.0), "mag": Vector3(-0.044, -0.165, 0.0)},
	"staccato": {"front": Vector3(0.030, 0.060, 0.0), "action": Vector3(0.0, 0.135, 0.0), "muzzle": Vector3(0.120, 0.060, 0.0), "side": Vector3(0.060, -0.070, 0.0), "mag": Vector3(-0.037, -0.165, 0.0)},
	"bolt": {"stock": Vector3(0.0, -0.085, 0.0), "mag": Vector3(0.0, -0.165, 0.0), "under": Vector3(0.0, -0.150, 0.0)},
	"crossbow": {"round": Vector3(0.0, 0.060, 0.0)},
}
## Pieces of the revolver and the crossbow that no other weapon has.
const LOOSE := {
	"cylinder": Vector3(0.0, 0.0, 0.085), "cases": Vector3(-0.075, 0.0, 0.085), "crane": Vector3(0.030, 0.0, 0.045), "hammer": Vector3(-0.030, 0.030, 0.0),
	"limb_r": Vector3(0.175, 0.0, 0.0), "limb_l": Vector3(0.175, 0.0, 0.0), "cord_r": Vector3(0.175, 0.0, 0.0), "cord_l": Vector3(0.175, 0.0, 0.0),
}
const ON_OPTIC := ["Optic", "Glass", "RearSight", "FrontSight", "Deck", "Folded", "MagnifierMount"]

static var _cut := {}
static var _order: Array[String] = []
static var _lined := {}

var open := false
## From 0 (closed) to 1 (fully apart), before easing.
var progress := 0.0

var _rifle: Node3D
var _kind := ""
var _build := {}
## Pieces to move: [node, travel, resting place, whether the weapon poses it every frame, group].
var _movers: Array[Array] = []
## The uncut meshes, and the cut pieces that stand in for them.
var _whole: Array[MeshInstance3D] = []
var _pieces: Array[MeshInstance3D] = []
## What everything else comes away from. It stays where it is.
var _core: Array[MeshInstance3D] = []


## Take hold of a weapon that has just been built. It keeps the view it was in.
func attach(rifle: Node3D, kind: String, build: Dictionary) -> void:
	_rifle = rifle
	_kind = kind
	_build = build
	_movers.clear()
	_whole.clear()
	_pieces.clear()
	_core.clear()
	var model := rifle.get_node("Model") as Node3D
	var parts: Dictionary = rifle.get("_parts")
	for title: String in parts:
		var way: Vector3 = LOOSE[title] if LOOSE.has(title) else travel(title)
		if way != Vector3.ZERO:
			_movers.append([parts[title], way, Vector3.ZERO, true, title])
	for node: Node in model.get_children() + model.get_node("Attachments").get_children():
		var group := _group_of(node)
		if group != "":
			_movers.append([node, travel(group), (node as Node3D).position, false, group])
	if progress > 0.0:
		_split()


func toggle() -> void:
	open = not open
	if open:
		_split()


## The eased share of the way apart.
func amount() -> float:
	return 4.0 * progress ** 3 if progress < 0.5 else 1.0 - (2.0 - 2.0 * progress) ** 3 * 0.5


func travel(group: String) -> Vector3:
	return (OWN.get(_kind, {}) as Dictionary).get(group, TRAVEL.get(group, Vector3.ZERO))


## The nodes of every piece the weapon is in, by group.
func groups() -> Dictionary:
	var made := {}
	if not _core.is_empty():
		made["receiver"] = _core.duplicate()
	for mover in _movers:
		if not made.has(mover[4]):
			made[mover[4]] = []
		(made[mover[4]] as Array).append(mover[0])
	return made


## Run after the weapon has posed its own moving parts for this frame.
func tick(delta: float) -> void:
	var before := progress
	progress = move_toward(progress, 1.0 if open else 0.0, delta / SECONDS)
	place(amount())
	if before > 0.0 and progress == 0.0:
		closed.emit()


func place(share: float) -> void:
	for mover in _movers:
		var node := mover[0] as Node3D
		if mover[3]:
			node.position += (mover[1] as Vector3) * share
		else:
			node.position = (mover[2] as Vector3) + (mover[1] as Vector3) * share
	for piece in _pieces:
		piece.visible = share > 0.0
	for mesh in _whole:
		mesh.visible = share == 0.0


## Put the pieces at this share of the way for a measurement. The weapon poses its own moving
## parts first, so nothing is moved twice.
func pose(share: float) -> void:
	if share > 0.0:
		_split()
	_rifle.call("animate", 0.0, -1.0)
	place(share)


func _group_of(node: Node) -> String:
	var title := String(node.name).rstrip("0123456789")
	if title in ON_OPTIC:
		return "optic"
	match title:
		"SculptMuzzle", "Suppressor", "Compensator":
			return "muzzle"
		"SculptStock", "Stock":
			return "stock"
		"SculptMag", "Extension":
			return "mag"  # only here when the weapon has no loose magazine for them to ride on
		"VerticalGrip", "AngledGrip", "Bipod":
			return "under"
		"LaserModule", "LightModule", "SideBand", "Slot":
			return "side"
	return ""


# --- Cutting the body -------------------------------------------------------

func _split() -> void:
	if not _pieces.is_empty() or _rifle == null:
		return
	var model := _rifle.get_node("Model") as Node3D
	for title: String in ["Body", "SculptBody"]:
		var source := model.get_node_or_null(title) as MeshInstance3D
		if source == null:
			continue
		var made := _cut_mesh(source.mesh)
		_whole.append(source)
		for group: String in made:
			var piece := MeshInstance3D.new()
			piece.name = title + group.capitalize() + "Piece"
			piece.mesh = made[group]
			piece.material_override = _solid(source.material_override)
			piece.visible = false
			model.add_child(piece)
			# A skin is set on each mesh, so a cut piece takes over the one its body wears.
			piece.set_instance_shader_parameter("skin", source.get_instance_shader_parameter("skin"))
			_pieces.append(piece)
			if group == "receiver":
				_core.append(piece)
			else:
				_movers.append([piece, travel(group), Vector3.ZERO, false, group])


## The boxes that take pieces out of the body, in the order they are cut.
func _regions() -> Array[Array]:
	var made: Array[Array] = []
	var split: Dictionary = SPLITS.get(_kind, {})
	if String(_build["optic"]) in Attachments.BUILT_IN:
		# Sights that are part of the model lift off it like a fitted one.
		for box: AABB in Sockets.of(_kind)["cuts"].get("optic", []):
			made.append(["optic", box])
	if split.has("keep_box"):
		made.append(["receiver", split["keep_box"]])
	for group: String in ["stock", "muzzle", "front"]:
		if split.has(group + "_box"):
			made.append([group, split[group + "_box"]])
		elif split.has(group):
			var x := float(split[group])
			made.append([group, AABB(Vector3(-FAR if group == "stock" else x, -FAR, -FAR), Vector3(FAR + x if group == "stock" else FAR, FAR * 2.0, FAR * 2.0))])
	return made


func _cut_mesh(source: Mesh) -> Dictionary:
	var regions := _regions()
	var key := "%d|%s" % [source.get_instance_id(), regions]
	if _cut.has(key):
		return _cut[key][1]
	var made := Cutter.new(source).cut(regions)
	# The source is kept with its pieces, so its id cannot be handed to another mesh.
	_cut[key] = [source, made]
	_order.append(key)
	if _order.size() > KEEP:
		_cut.erase(_order.pop_front())
	return made


## The weapon's material, with dark insides where a cut leaves a piece open.
static func _solid(source: Material) -> Material:
	if not _lined.has(source):
		var inside := StandardMaterial3D.new()
		inside.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		inside.cull_mode = BaseMaterial3D.CULL_FRONT
		inside.albedo_color = Color("0B0D10")
		var made := source.duplicate() as Material
		made.next_pass = inside
		_lined[source] = made
	return _lined[source]


## Sorts a mesh's triangles into boxes, cutting the ones that cross an edge.
class Cutter:
	var _arrays: Array
	var _points: PackedVector3Array
	var _normals: PackedVector3Array
	var _colors: PackedColorArray
	var _wear: PackedVector2Array
	var _detail: PackedVector2Array

	func _init(source: Mesh) -> void:
		_arrays = source.surface_get_arrays(0)
		_points = _arrays[Mesh.ARRAY_VERTEX]
		_normals = _arrays[Mesh.ARRAY_NORMAL]
		_colors = _arrays[Mesh.ARRAY_COLOR]
		_wear = _arrays[Mesh.ARRAY_TEX_UV]
		_detail = _arrays[Mesh.ARRAY_TEX_UV2]

	func cut(regions: Array[Array]) -> Dictionary:
		var made := {}
		var left := PackedInt32Array()
		if _arrays[Mesh.ARRAY_INDEX] == null:
			left.resize(_points.size())
			for i in left.size():
				left[i] = i
		else:
			left = _arrays[Mesh.ARRAY_INDEX]
		var groups := {}
		for region in regions:
			var sorted := _sort(left, region[1])
			left = sorted[1]
			if not groups.has(region[0]):
				groups[region[0]] = PackedInt32Array()
			groups[region[0]] += sorted[0]
		groups["receiver"] = left + (groups.get("receiver", PackedInt32Array()) as PackedInt32Array)
		for group: String in groups:
			if not (groups[group] as PackedInt32Array).is_empty():
				made[group] = _mesh(groups[group])
		return made

	## [triangles inside the box, triangles outside it]
	func _sort(index: PackedInt32Array, box: AABB) -> Array[PackedInt32Array]:
		var inside := PackedInt32Array()
		var outside := PackedInt32Array()
		var low := box.position
		var high := box.end
		var beyond := PackedByteArray()
		beyond.resize(_points.size())
		for i in _points.size():
			var at := _points[i]
			beyond[i] = int(at.x < low.x) | int(at.x > high.x) << 1 | int(at.y < low.y) << 2 | int(at.y > high.y) << 3 | int(at.z < low.z) << 4 | int(at.z > high.z) << 5
		for i in range(0, index.size(), 3):
			var a := index[i]
			var b := index[i + 1]
			var c := index[i + 2]
			if beyond[a] | beyond[b] | beyond[c] == 0:
				inside.append(a)
				inside.append(b)
				inside.append(c)
			elif beyond[a] & beyond[b] & beyond[c] != 0:
				outside.append(a)
				outside.append(b)
				outside.append(c)
			else:
				var shape := PackedInt32Array([a, b, c])
				for axis in 3:
					shape = _slice(shape, axis, low[axis], 1.0, outside)
					shape = _slice(shape, axis, high[axis], -1.0, outside)
				_fan(shape, inside)
		return [inside, outside]

	## Keep the part of a polygon on one side of a plane, and put the rest in `off`.
	func _slice(shape: PackedInt32Array, axis: int, at: float, way: float, off: PackedInt32Array) -> PackedInt32Array:
		var kept := PackedInt32Array()
		var lost := PackedInt32Array()
		var n := shape.size()
		for i in n:
			var a := shape[i]
			var b := shape[(i + 1) % n]
			var da := (_points[a][axis] - at) * way
			var db := (_points[b][axis] - at) * way
			if da >= 0.0:
				kept.append(a)
			if da <= 0.0:
				lost.append(a)
			if da * db < 0.0:
				var middle := _between(a, b, da / (da - db))
				kept.append(middle)
				lost.append(middle)
		_fan(lost, off)
		return kept

	func _fan(shape: PackedInt32Array, into: PackedInt32Array) -> void:
		for i in range(1, shape.size() - 1):
			into.append(shape[0])
			into.append(shape[i])
			into.append(shape[i + 1])

	func _between(a: int, b: int, t: float) -> int:
		_points.append(_points[a].lerp(_points[b], t))
		_normals.append(_normals[a].lerp(_normals[b], t).normalized())
		# The alpha is the kind of surface, so it is never mixed.
		var ink := _colors[a].lerp(_colors[b], t)
		ink.a = _colors[a].a
		_colors.append(ink)
		_wear.append(_wear[a].lerp(_wear[b], t))
		_detail.append(_detail[a].lerp(_detail[b], t))
		return _points.size() - 1

	## Only the corners this piece uses, so its bounds are its own.
	func _mesh(index: PackedInt32Array) -> ArrayMesh:
		var place := PackedInt32Array()
		place.resize(_points.size())
		place.fill(-1)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var wear := PackedVector2Array()
		var detail := PackedVector2Array()
		var order := PackedInt32Array()
		order.resize(index.size())
		for i in index.size():
			var v := index[i]
			if place[v] < 0:
				place[v] = points.size()
				points.append(_points[v])
				normals.append(_normals[v])
				colors.append(_colors[v])
				wear.append(_wear[v])
				detail.append(_detail[v])
			order[i] = place[v]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = wear
		arrays[Mesh.ARRAY_TEX_UV2] = detail
		arrays[Mesh.ARRAY_INDEX] = order
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
