extends Node3D
## The tunnel round the pod that this player rides in. It lies where transit_route.gd has it and does
## not move: the pod drives through it from the one bay to the other. Only the part near the pod is
## there at any time, built piece by piece ahead of it and let go of behind it.
##
## The rings that are always there reach 60 m in from either bay. From there on the lining is
## smooth, with lit hoops that come at an even beat however fast the pod is, so that nothing
## flickers: at most two or three in a second.

const Build := preload("res://scripts/tunnel_transit/transit_build.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const PIECE := 64.0
const AHEAD := 640.0
const BEHIND := 130.0
const BEAT := 0.42  # Seconds from hoop to hoop,
const HOOPS := 36.0  # but at least so many metres,
const DASH := 0.24  # and as a share of that from one stretch of strip light to the next.
const LAMPS := 3

## From the bay's rings on, by metres from the middle of the pod at rest.
const FROM := Build.FIRST + 60.0 - Sites.POD

var i := -1
var out := true  # In the tunnel that leads away from the hub.

var _long := 0.0
var _pieces: Dictionary[int, Node3D] = {}
var _hoops: PackedFloat32Array = []
var _dashes: Array[Vector2] = []
var _lamps: Array[OmniLight3D] = []
var _ends: Array[MeshInstance3D] = []
var _tint := Color.WHITE


func _init() -> void:
	name = "TransitRide"


## The tunnel for a stop, before the pod leaves.
func lay(stop: int, away: bool, tint: Color) -> void:
	i = stop
	out = away
	_tint = tint
	_long = Route.length_of(i)
	_plan()
	for k in LAMPS:
		var lamp := OmniLight3D.new()
		# Only the tunnel moves for whoever wants no flashes.
		lamp.light_energy = 0.0 if bool(Settings.get_value("reduced_flashes")) else 0.5
		lamp.light_color = tint.lerp(Color("D8F2F5"), 0.6)
		lamp.omni_range = 13.0
		lamp.shadow_enabled = false
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)
	for k in 2:
		var end := MeshInstance3D.new()
		var sheet := QuadMesh.new()
		sheet.size = Vector2.ONE * Sites.TUBE * 2.1
		end.mesh = sheet
		var coat := Boot.unshaded(Color("0A1115"))
		coat.cull_mode = BaseMaterial3D.CULL_DISABLED
		end.material_override = coat
		add_child(end)
		_ends.append(end)
	follow(0.0)


# Where the hoops and the strips are: the same from either end.
func _plan() -> void:
	var half: Array[float] = []
	var at := FROM + 14.0
	var age := 0.0
	var each := Route.time_of(i) / 600.0
	while at < _long * 0.5:
		half.append(at)
		while Route.gone(i, age) < at and age < Route.time_of(i):
			age += each
		at += maxf(HOOPS, Route.speed_at(i, age) * BEAT)
	for spot in half:
		_hoops.append(spot)
	for k in range(half.size() - 1, -1, -1):
		if _long - half[k] - _hoops[-1] > HOOPS * 0.7:
			_hoops.append(_long - half[k])
	for k in _hoops.size() - 1:
		var gap := _hoops[k + 1] - _hoops[k]
		var count := maxi(roundi(1.0 / DASH), 1)
		for n in count:
			_dashes.append(Vector2(_hoops[k] + gap * (n + 0.12) / count, _hoops[k] + gap * (n + 0.88) / count))


## The pod has come this far.
func follow(metres: float) -> void:
	var first := maxi(floori((metres - BEHIND - FROM) / PIECE), 0)
	var last := mini(floori((metres + AHEAD - FROM) / PIECE), floori((_long - FROM * 2.0) / PIECE))
	for k: int in _pieces.keys():
		if k < first or k > last:
			_pieces[k].queue_free()
			_pieces.erase(k)
	# The nearest first, and no more than a few in one step.
	var room := 4
	for k in range(maxi(floori((metres - FROM) / PIECE) - 1, first), last + 1):
		if not _pieces.has(k) and room > 0:
			room -= 1
			_pieces[k] = _make(k)
	var ready := first
	for k in range(maxi(floori((metres - FROM) / PIECE), first), last + 1):
		if not _pieces.has(k):
			break
		ready = k + 1
	var goals: Array[float] = [FROM + first * PIECE, FROM + ready * PIECE]
	for k in 2:
		# Where the tunnel is joined to a bay there is no dark to end it.
		_ends[k].visible = goals[k] > FROM + 1.0 and goals[k] < _long - FROM - 1.0
		_ends[k].transform = _frame(clampf(goals[k], 0.0, _long)).translated_local(Vector3(0, Sites.TUBE_RISE, 0))
	var near := _hoops.bsearch(metres)
	for k in LAMPS:
		var n := near + k - 1
		_lamps[k].visible = n >= 0 and n < _hoops.size()
		if _lamps[k].visible:
			_lamps[k].position = _frame(_hoops[n]) * Vector3(0, Sites.TUBE_RISE + 1.4, 0)


func _frame(metres: float) -> Transform3D:
	return Route.at(i, out, metres)


# One piece of it, in its own space so that far from the middle of the world it is as fine.
func _make(k: int) -> Node3D:
	var from := FROM + k * PIECE
	var to := minf(from + PIECE, _long - FROM)
	var holder := Node3D.new()
	var middle := _frame((from + to) * 0.5)
	holder.position = middle.origin
	var shift := Transform3D(Basis.IDENTITY, -middle.origin)
	var rows: Array[Transform3D] = []
	var count := maxi(ceili((to - from) / Route.STEP), 1)
	for n in count + 1:
		rows.append(shift * _frame(lerpf(from, to, float(n) / count)))
	if not out:
		rows.reverse()  # The way back faces the other way too, and a wall shows from one side only.
	_sweep(holder, rows, Build.profile(), Surface.painted())
	for dash in _dashes:
		if dash.y > from and dash.x < to:
			var a := maxf(dash.x, from)
			var b := minf(dash.y, to)
			var some: Array[Transform3D] = []
			var steps := maxi(ceili((b - a) / Route.STEP), 1)
			for n in steps + 1:
				some.append(shift * _frame(lerpf(a, b, float(n) / steps)))
			if not out:
				some.reverse()
			_sweep(holder, some, Build.strip_profile(), Build.lit())
	for hoop in _hoops:
		if hoop >= from and hoop < to:
			Build.hoop(holder, shift * _frame(hoop), _tint)
	add_child(holder)
	return holder


# Draw a cross-section along the rows: {spots, normals, tints}, two for each of its lines.
static func _sweep(on: Node3D, rows: Array[Transform3D], shape: Dictionary, coat: Material) -> void:
	var spots: PackedVector2Array = shape["spots"]
	var normals: PackedVector2Array = shape["normals"]
	var tints: PackedColorArray = shape["tints"]
	var wide := spots.size()
	var verts := PackedVector3Array()
	var looks := PackedVector3Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for row in rows:
		for k in wide:
			verts.append(row * Vector3(spots[k].x, spots[k].y, 0))
			looks.append(row.basis * Vector3(normals[k].x, normals[k].y, 0))
		colors.append_array(tints)
	for n in rows.size() - 1:
		for k in range(0, wide, 2):
			var a := n * wide + k
			var b := a + wide
			order.append_array([a, b + 1, a + 1, a, b, b + 1])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = looks
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(piece)
