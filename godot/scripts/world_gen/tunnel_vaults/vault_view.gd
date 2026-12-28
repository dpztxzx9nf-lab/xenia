extends Node3D
## The tunnels as they stand in the world, over the middle of the hub in vault_sites.gd: signs,
## lamps, the transit terminals and the hatches that swing. A server gets the solid parts alone.

const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Build := preload("res://scripts/world_gen/tunnel_vaults/vault_build.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Lights := preload("res://scripts/world_gen/tunnel_vaults/vault_lights.gd")

const INK := Color("FFF4D6")
const BOARD := Color("11181F")
const AMBER := Color("FFB347")
const SCREEN := Color("7FE0E6")
const SOFT := Color("AEB9BF")
const LETTER := 0.0045  # Metres to one step of a sign's letter size.
const DRAWN := 64  # Every sign shares the letters of this one size, so there is one page of them.
const OPEN := deg_to_rad(108.0)
const SWING := 0.45
const HELD := 2.2  # Seconds that a hatch stays open behind somebody.

static var _face: Font

var inner: Node3D
var lights: Lights
## Every sign with the name of a place on it: {label, far, station}.
var signs: Array[Dictionary] = []
var _hatches: Array[Node3D] = []
var _swings: Dictionary[int, Tween] = {}


func setup(with_looks: bool) -> void:
	name = "Tunnels"
	position = Sites.HUB
	add_child(Build.new(false).body())
	if not with_looks:
		return
	inner = Node3D.new()
	inner.name = "Inside"
	add_child(inner)
	var build := Build.new(true)
	build.commit(inner)
	lights = Lights.new()
	lights.setup(build.coats)
	add_child(lights)
	_hang_signs()
	_hang_hatches()
	for z in Sites.TERMINALS:
		_terminal(z)


func present(inside: bool) -> void:
	visible = inside


## Open the hatch of a station, and let it fall shut again a little later.
func swing(i: int) -> void:
	_turn(_hatches[i], i, OPEN, _swings)


## Shared with the headhouses above.
func _turn(leaf: Node3D, i: int, to: float, kept: Dictionary[int, Tween]) -> void:
	if kept.has(i) and kept[i].is_valid():
		kept[i].kill()
	var move := create_tween()
	kept[i] = move
	move.tween_property(leaf, "rotation:y", to, SWING).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	move.tween_interval(HELD)
	move.tween_property(leaf, "rotation:y", 0.0, SWING * 1.6).set_trans(Tween.TRANS_SINE)


func swung(i: int) -> float:
	return absf(_hatches[i].rotation.y)


# Signs

func _hang_signs() -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	kit.batch = "boards"
	for i in Sites.STATIONS.size():
		_gate_sign(kit, i)
	# Across the hub at each pair of gates, for those who come along it. Clear of the trays.
	kit.frame = Transform3D.IDENTITY
	for z: float in [-18.0, 0.0, 18.0]:
		kit.box(Vector3(0, 4.86, z), Vector3(6.0, 0.8, 0.14), BOARD, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 5.28, z), Vector3(6.06, 0.05, 0.2), Build.FRAME, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 4.88, z), Vector3(0.05, 0.76, 0.16), Build.FRAME, Basis.IDENTITY, 0.0)
		for x: float in [-2.2, 2.2]:
			kit.tube(Vector3(x, 5.28, z), Vector3(x, 6.4, z), 0.025, Build.STEEL, 6)
		for i in Sites.STATIONS.size():
			if float(Sites.STATIONS[i]["gate"]) != z:
				continue
			var side: float = Sites.STATIONS[i]["side"]
			kit.box(Vector3(side * 1.52, 4.47, z), Vector3(2.96, 0.06, 0.18), Sites.tint_of(i), Basis.IDENTITY, 0.0)
			for face: float in [-1.0, 1.0]:
				# Which hand it is on depends on where they come from.
				var spin := Basis.IDENTITY if face > 0.0 else Basis(Vector3.UP, PI)
				var at := Vector3(side * 1.32, 4.99, z + face * 0.08)
				var name_of := _write(_title(i), Transform3D(spin, at), 60, INK, 2.3)
				var far := _write("GATE %02d  ·  %s" % [i + 1, Sites.far_words(i)], Transform3D(spin, at + Vector3.DOWN * 0.29), 34, Sites.tint_of(i).lightened(0.25), 2.3)
				signs.append({"label": name_of, "far": far, "station": i})
				_arrow(kit, Vector3(side * 2.76, 4.88, z + face * 0.085), side, Sites.tint_of(i))
	for row in Sites.BOARDS:
		_board(kit, Sites.stood(row[0], row[1]), row[0].z)
	_labels(kit)
	kit.commit(inner, _matte(0.8), ["boards"])


static func _title(i: int) -> String:
	return String(Sites.STATIONS[i]["name"]).to_upper()


static func _switch_plate(circuit: StringName) -> String:
	match circuit:
		&"bunks":
			return "BUNK\nLIGHTS"
		&"chamber":
			return "CHAMBER\nLIGHTS"
		&"exits":
			return "EXIT\nLIGHTS"
		_:
			return "WARNING\nLAMPS"


# A lit box over the mouth of a gate, and a plate over the hatch at the end of it.
func _gate_sign(kit: Kit, i: int) -> void:
	var tint := Sites.tint_of(i)
	var gate := Sites.gate_of(i)
	var turned := Basis(Vector3.UP, PI)
	kit.frame = gate
	kit.box(Vector3(0, 4.33, -0.17), Vector3(4.8, 0.84, 0.34), Build.FRAME, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 4.34, -0.345), Vector3(4.7, 0.74, 0.02), BOARD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 3.98, -0.36), Vector3(4.7, 0.06, 0.02), tint, Basis.IDENTITY, 0.0)
	kit.box(Vector3(1.95, 4.36, -0.36), Vector3(0.7, 0.62, 0.02), tint, Basis.IDENTITY, 0.0)
	_write("%02d" % (i + 1), gate * Transform3D(turned, Vector3(1.95, 4.36, -0.375)), 112, BOARD, 0.6)
	var name_of := _write(_title(i), gate * Transform3D(turned, Vector3(-0.36, 4.46, -0.36)), 80, INK, 3.7)
	var far := _write("SURFACE EXIT  ·  %s" % Sites.far_words(i), gate * Transform3D(turned, Vector3(-0.36, 4.15, -0.36)), 44, tint.lightened(0.25), 3.7)
	signs.append({"label": name_of, "far": far, "station": i})
	# Over the hatch.
	var end := Sites.GATE_LONG
	kit.box(Vector3(0, 2.68, end - 0.08), Vector3(2.7, 0.62, 0.08), BOARD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.35, end - 0.12), Vector3(2.7, 0.06, 0.04), tint, Basis.IDENTITY, 0.0)
	_write("UP TO %s" % _title(i), gate * Transform3D(turned, Vector3(0, 2.78, end - 0.13)), 44, INK, 2.5)
	_write("SURFACE HATCH %02d" % (i + 1), gate * Transform3D(turned, Vector3(0, 2.52, end - 0.13)), 30, tint, 2.5)
	# On the floor before the mouth, for those who look where they walk.
	var flat := gate * Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(1.0, 0.012, -0.85))
	lights.stencil(_write("GATE %02d" % (i + 1), flat, 90, tint, 1.4))


# The words on the fittings: vault_build.gd made the steel behind them.
func _labels(kit: Kit) -> void:
	var rack := Sites.stood(Sites.RACK, Sites.RACK_YAW)
	kit.frame = rack
	kit.box(Vector3(0, Sites.RACK_TOP + 0.2, 0.14), Vector3(Sites.RACK_WIDE, 0.34, 0.12), BOARD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, Sites.RACK_TOP + 0.02, 0.16), Vector3(Sites.RACK_WIDE, 0.04, 0.12), AMBER, Basis.IDENTITY, 0.0)
	_write("STARTER GEAR", rack * Transform3D(Basis.IDENTITY, Vector3(0, Sites.RACK_TOP + 0.21, 0.205)), 46, INK)
	for k in Sites.RACK_GUNS.size():
		var x := Sites.rack_x(k)
		kit.box(Vector3(x, Sites.RACK_SHELF - 0.02, 0.485), Vector3(0.5, 0.09, 0.01), BOARD, Basis.IDENTITY, 0.0)
		_write(String(Weapons.spec(Sites.RACK_GUNS[k])["label"]), rack * Transform3D(Basis.IDENTITY, Vector3(x, Sites.RACK_SHELF - 0.02, 0.495)), 16, INK)
	for row in Sites.SWITCHES:
		var box := Sites.stood(row[1], row[2])
		kit.frame = box
		var up := Sites.SWITCH_SIZE.y * 0.5 + 0.16
		kit.box(Vector3(0, up, 0.04), Vector3(0.62, 0.24, 0.03), BOARD, Basis.IDENTITY, 0.0)
		_write(_switch_plate(row[0]), box * Transform3D(Basis.IDENTITY, Vector3(0, up, 0.06)), 22, INK).line_spacing = -12.0
	# Stencilled on the lining.
	for row: Array in [[Vector3(-4.5, 2.45, -11.9), 90.0, "VAULT HUB", 190], [Vector3(-4.5, 1.75, -11.9), 90.0, "LEVEL  -40 M   ·   SAFE ZONE", 62],
			[Vector3(-4.5, 2.45, 8.0), 90.0, "VAULT HUB", 190], [Vector3(-4.5, 1.75, 8.0), 90.0, "SIX GATES   ·   SIX WAYS UP", 62],
			[Vector3(4.5, 2.3, 9.0), -90.0, "KEEP THE GATES CLEAR", 84]]:
		lights.stencil(_write(row[2], Sites.stood(row[0], row[1]), row[3], Color("E8E0C8")))


# The two halves of a small arrow that points out to one side.
func _arrow(kit: Kit, at: Vector3, side: float, tint: Color) -> void:
	for turn: float in [-1.0, 1.0]:
		kit.box(at + Vector3(0, turn * 0.07, 0), Vector3(0.24, 0.07, 0.03), tint, Basis(Vector3.BACK, -side * turn * PI * 0.25), 0.0)


# A map of the network: the hub as a thick line with north at the top, a stop for each hatch, and
# where the reader stands. `along` is where the board hangs in the hub.
func _board(kit: Kit, wall: Transform3D, along: float) -> void:
	kit.frame = wall
	var half := Sites.BOARD * 0.5
	kit.box(Vector3(0, 0, 0.03), Vector3(Sites.BOARD.x, Sites.BOARD.y, 0.12), BOARD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, half.y - 0.27, 0.095), Vector3(Sites.BOARD.x, 0.54, 0.01), Color("1E2C36"), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, half.y - 0.55, 0.1), Vector3(Sites.BOARD.x, 0.035, 0.02), AMBER, Basis.IDENTITY, 0.0)
	var on := func(x: float, y: float) -> Transform3D: return wall * Transform3D(Basis.IDENTITY, Vector3(x, y, 0.135))
	_left(_write("TUNNEL TRANSIT MAP", on.call(-half.x + 0.18, half.y - 0.2), 58, INK), true)
	_left(_write("Walk to a gate, climb out at its hatch", on.call(-half.x + 0.18, half.y - 0.42), 27, SOFT), true)
	# Which way is north.
	var rose := Vector3(half.x - 0.3, half.y - 0.27, 0.11)
	kit.box(rose + Vector3(0, -0.06, 0), Vector3(0.035, 0.26, 0.02), AMBER, Basis.IDENTITY, 0.0)
	for turn: float in [-1.0, 1.0]:
		kit.box(rose + Vector3(turn * 0.042, 0.03, 0), Vector3(0.035, 0.13, 0.02), AMBER, Basis(Vector3.BACK, turn * PI * 0.25), 0.0)
	_write("N", on.call(rose.x, rose.y + 0.17), 32, INK)
	var row_of := func(z: float) -> float: return -0.36 - z / 18.0 * 0.62
	kit.box(Vector3(0, row_of.call(0.0), 0.1), Vector3(0.17, 1.6, 0.02), INK, Basis.IDENTITY, 0.0)
	for i in Sites.STATIONS.size():
		var tint := Sites.tint_of(i)
		var side: float = Sites.STATIONS[i]["side"]
		var x := side * 0.72
		var y: float = row_of.call(float(Sites.STATIONS[i]["gate"]))
		kit.box(Vector3(x * 0.5, y, 0.106), Vector3(absf(x), 0.1, 0.02), tint, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(x, y, 0.09), Vector3(x, y, 0.118), 0.19, INK, 24)
		kit.tube(Vector3(x, y, 0.09), Vector3(x, y, 0.126), 0.155, tint, 24)
		_write("%d" % (i + 1), on.call(x, y), 50, BOARD)
		var name_of := _write(_title(i), on.call(x + side * 0.26, y + 0.075), 44, INK, half.x - 1.1)
		var far := _write(Sites.far_words(i), on.call(x + side * 0.26, y - 0.115), 32, tint.lightened(0.25))
		_left(name_of, side > 0.0)
		_left(far, side > 0.0)
		signs.append({"label": name_of, "far": far, "station": i})
	# Here.
	var spot: float = row_of.call(clampf(along, -21.0, 23.5))
	kit.tube(Vector3(0, spot, 0.1), Vector3(0, spot, 0.125), 0.105, BOARD, 20)
	kit.tube(Vector3(0, spot, 0.1), Vector3(0, spot, 0.13), 0.075, AMBER, 20)
	var key := Vector2(0.72, half.y - 0.27)
	kit.tube(Vector3(key.x, key.y, 0.1), Vector3(key.x, key.y, 0.13), 0.075, AMBER, 20)
	_left(_write("YOU ARE HERE", on.call(key.x + 0.15, key.y), 34, AMBER), true)


static func _left(label: Label3D, on_the_left: bool) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if on_the_left else HORIZONTAL_ALIGNMENT_RIGHT


## The game's own letters with smaller copies of themselves, so far signs do not shimmer.
static func face() -> Font:
	if _face == null:
		_face = ThemeDB.fallback_font
		if _face is FontFile:
			_face = _face.duplicate()
			(_face as FontFile).generate_mipmaps = true
	return _face


static func clear() -> void:
	_face = null


## `most` is how many metres wide it may get before the letters are made smaller.
func _write(words: String, at: Transform3D, size: float, tint: Color, most := 0.0) -> Label3D:
	if most > 0.0:
		var long := face().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, DRAWN).x * LETTER * size / DRAWN
		size *= minf(most / long, 1.0)
	var label := Label3D.new()
	label.text = words
	label.font = face()
	label.font_size = DRAWN
	label.pixel_size = LETTER * size / DRAWN
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.visibility_range_end = clampf(size * 0.55, 9.0, 70.0)  # Until it is too small to be read.
	label.transform = at
	inner.add_child(label)
	return label


## Painted, and with a little light of its own, as the lamps that shine on it are only few.
static func _matte(own: float) -> StandardMaterial3D:
	var coat := Kit.painted()
	coat.emission_enabled = true
	coat.emission = Color.WHITE
	coat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	coat.emission_energy_multiplier = own
	return coat


# Terminals and hatches

func _terminal(z: float) -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	kit.batch = "stand"
	kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
	kit.box(Vector3(0, 0.05, 0), Vector3(0.9, 0.1, 0.66), Build.STEEL_DARK)
	kit.box(Vector3(0, 0.6, 0), Vector3(0.5, 1.05, 0.3), Build.STEEL)
	kit.box(Vector3(0, 1.32, 0), Vector3(0.84, 0.56, 0.2), BOARD)
	kit.box(Vector3(0, 1.63, 0), Vector3(0.84, 0.06, 0.24), AMBER)
	kit.commit(inner, _matte(0.55))
	for face: float in [0.0, PI]:
		var pane := MeshInstance3D.new()
		var sheet := QuadMesh.new()
		sheet.size = Vector2(0.74, 0.46)
		pane.mesh = sheet
		pane.material_override = Boot.unshaded(Color("123B44"))
		var at := Transform3D(Basis(Vector3.UP, face), Vector3(0, 1.32, z)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.106))
		pane.transform = at
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inner.add_child(pane)
		_write("TRANSIT MAP", at * Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0.004)), 20, SCREEN)
		_write("%d hatches open" % Sites.STATIONS.size(), at * Transform3D(Basis.IDENTITY, Vector3(0, -0.06, 0.004)), 15, INK)


func _hang_hatches() -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	kit.batch = "door"
	var far := Build.DOOR
	# The hinge is the middle of this, at the left edge of the hole.
	var middle := Vector3(far, 0, 0)
	kit.tube(middle + Vector3(0, 0, -0.09), middle + Vector3(0, 0, 0.09), far - 0.015, Build.STEEL, 28)
	kit.tube(middle + Vector3(0, 0, -0.12), middle + Vector3(0, 0, -0.09), far - 0.16, Build.STEEL_DARK, 28)
	for k in 8:
		var way := Vector3(cos(TAU * k / 8.0), sin(TAU * k / 8.0), 0)
		kit.tube(middle + way * (far - 0.09) + Vector3(0, 0, -0.13), middle + way * (far - 0.09) + Vector3(0, 0, -0.09), 0.035, Build.HAZARD, 8)
	# The wheel that draws the bolts.
	for k in 16:
		var a := TAU * k / 16.0
		var b := TAU * (k + 1) / 16.0
		kit.tube(middle + Vector3(cos(a) * 0.3, sin(a) * 0.3, -0.24), middle + Vector3(cos(b) * 0.3, sin(b) * 0.3, -0.24), 0.025, Build.HAZARD, 6)
	for k in 3:
		var way := Vector3(cos(PI * k / 3.0), sin(PI * k / 3.0), 0) * 0.3
		kit.tube(middle - way + Vector3(0, 0, -0.24), middle + way + Vector3(0, 0, -0.24), 0.018, Build.HAZARD, 6)
	kit.tube(middle + Vector3(0, 0, -0.25), middle + Vector3(0, 0, -0.1), 0.05, Build.STEEL, 8)
	var made := Node3D.new()
	var door: MeshInstance3D = kit.commit(made, _matte(0.45))["door"]
	for i in Sites.STATIONS.size():
		var hinge := Node3D.new()
		hinge.name = "Hatch%d" % i
		var frame := Node3D.new()
		frame.transform = Sites.gate_of(i) * Transform3D(Basis.IDENTITY, Vector3(-far, Sites.GATE_RISE, Sites.GATE_LONG - 0.02))
		inner.add_child(frame)
		frame.add_child(hinge)
		hinge.add_child(door.duplicate())
		_hatches.append(hinge)
	made.free()
