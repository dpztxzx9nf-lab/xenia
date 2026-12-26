extends Node3D
## The tunnels as they stand in the world, over the middle of the hub in vault_sites.gd: signs,
## lamps, the transit terminals and the hatches that swing. A server gets the solid parts alone.

const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Build := preload("res://scripts/world_gen/tunnel_vaults/vault_build.gd")
const Kit := preload("res://scripts/map_kit.gd")

const INK := Color("FFF4D6")
const BOARD := Color("11181F")
const AMBER := Color("FFB347")
const SCREEN := Color("7FE0E6")
const OPEN := deg_to_rad(108.0)
const SWING := 0.45
const HELD := 2.2  # Seconds that a hatch stays open behind somebody.

var inner: Node3D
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
	Build.new(true).commit(inner)
	_hang_lamps()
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


# For whoever stands down here. The walls work out the strip lights by themselves.
func _hang_lamps() -> void:
	for z: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		_shine(Vector3(0, 5.6, z), 13.0, 2.4, Build.LAMP)
	for i in Sites.STATIONS.size():
		_shine(Sites.gate_of(i) * Vector3(0, 3.1, 8.2), 8.5, 2.0, Build.WARM)


func _shine(at: Vector3, reach: float, power: float, tint: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_energy = power
	lamp.light_color = tint
	lamp.shadow_enabled = false
	inner.add_child(lamp)


# Signs

func _hang_signs() -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	kit.batch = "boards"
	for i in Sites.STATIONS.size():
		var row := Sites.STATIONS[i]
		var tint := Sites.tint_of(i)
		var gate := Sites.gate_of(i)
		var titled := String(row["name"]).to_upper()
		kit.frame = gate
		# Over the mouth, for those who stand before it.
		kit.box(Vector3(0, 4.03, -0.12), Vector3(4.6, 0.56, 0.14), BOARD, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 3.78, -0.2), Vector3(4.6, 0.06, 0.04), tint, Basis.IDENTITY, 0.0)
		_write(titled, gate * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 4.05, -0.2)), 76, INK)
		# Over the hatch.
		var end := Sites.GATE_LONG
		kit.box(Vector3(0, 2.68, end - 0.08), Vector3(2.7, 0.62, 0.08), BOARD, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 2.35, end - 0.12), Vector3(2.7, 0.06, 0.04), tint, Basis.IDENTITY, 0.0)
		_write("UP TO %s" % titled, gate * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 2.78, end - 0.13)), 44, INK)
		_write("SURFACE HATCH %02d" % (i + 1), gate * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 2.52, end - 0.13)), 30, tint)
	# Across the hub at each pair of gates, for those who come along it.
	kit.frame = Transform3D.IDENTITY
	for z: float in [-18.0, 0.0, 18.0]:
		kit.box(Vector3(0, 5.2, z), Vector3(5.4, 0.66, 0.12), BOARD, Basis.IDENTITY, 0.0)
		for x: float in [-2.2, 2.2]:
			kit.tube(Vector3(x, 5.5, z), Vector3(x, 6.4, z), 0.025, Build.STEEL, 6)
		for i in Sites.STATIONS.size():
			if float(Sites.STATIONS[i]["gate"]) != z:
				continue
			var side: float = Sites.STATIONS[i]["side"]
			kit.box(Vector3(side * 1.36, 4.9, z), Vector3(2.6, 0.06, 0.15), Sites.tint_of(i), Basis.IDENTITY, 0.0)
			var titled := String(Sites.STATIONS[i]["name"]).to_upper()
			for face: float in [-1.0, 1.0]:
				# Which hand it is on depends on where they come from.
				var spin := Basis.IDENTITY if face > 0.0 else Basis(Vector3.UP, PI)
				var label := _write(titled, Transform3D(spin, Vector3(side * 1.2, 5.22, z + face * 0.07)), 46, INK)
				label.width = 1.9 / label.pixel_size
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				label.line_spacing = -10.0
				_arrow(kit, Vector3(side * 2.45, 5.22, z + face * 0.08), side, Sites.tint_of(i))
	_board(kit)
	kit.commit(inner, _matte(0.8), ["boards"])


# The two halves of a small arrow that points out to one side.
func _arrow(kit: Kit, at: Vector3, side: float, tint: Color) -> void:
	for turn: float in [-1.0, 1.0]:
		kit.box(at + Vector3(0, turn * 0.07, 0), Vector3(0.24, 0.07, 0.03), tint, Basis(Vector3.BACK, -side * turn * PI * 0.25), 0.0)


# The map of the network on the south wall: the hub as a thick line, and a stop for each hatch.
func _board(kit: Kit) -> void:
	var wall := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 2.75, Sites.LONG - 0.1))
	kit.frame = wall
	kit.box(Vector3.ZERO, Vector3(6.6, 3.3, 0.12), BOARD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.62, 0.04), Vector3(6.6, 0.08, 0.1), AMBER, Basis.IDENTITY, 0.0)
	_write("XENIA TUNNEL NETWORK", wall * Transform3D(Basis.IDENTITY, Vector3(0, 1.28, 0.08)), 80, INK)
	_write("Walk to a gate. Climb out at its hatch.", wall * Transform3D(Basis.IDENTITY, Vector3(0, 0.93, 0.08)), 38, Color("AEB9BF"))
	kit.box(Vector3(0, -0.4, 0.07), Vector3(0.16, 2.1, 0.03), INK, Basis.IDENTITY, 0.0)
	for i in Sites.STATIONS.size():
		var row := Sites.STATIONS[i]
		var tint := Sites.tint_of(i)
		# North at the top. Somebody who reads this looks south, so west is on their right.
		var x: float = -float(row["side"]) * 0.9
		var y: float = -0.4 - float(row["gate"]) / 18.0 * 0.78
		kit.box(Vector3(x * 0.5, y, 0.075), Vector3(absf(x), 0.1, 0.03), tint, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(x, y, 0.06), Vector3(x, y, 0.11), 0.13, tint, 16)
		var label := _write(String(row["name"]).to_upper(), wall * Transform3D(Basis.IDENTITY, Vector3(x + signf(x) * 0.26, y, 0.09)), 46, INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if x > 0.0 else HORIZONTAL_ALIGNMENT_RIGHT


func _write(words: String, at: Transform3D, size: int, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = size
	label.pixel_size = 0.0045
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.visibility_range_end = 70.0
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
