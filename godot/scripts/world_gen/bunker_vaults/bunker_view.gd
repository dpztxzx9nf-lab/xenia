extends Node3D
## One bunker as it stands in the world: the concrete, the blast doors, the breakers, the
## lamps, the alarm and the vault door. It only shows what bunker_rules.gd says.
##
## A server gets the solid parts alone, and there the doors move too.

const Sites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Rules := preload("res://scripts/world_gen/bunker_vaults/bunker_rules.gd")
const Build := preload("res://scripts/world_gen/bunker_vaults/bunker_build.gd")
const Generator := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const HATCH_SHUT := 0.775
const HATCH_OPEN := 2.35
const HATCH_SPEED := 2.0
const DOOR_OPEN := -2.95
const DOOR_SPEED := 1.15
const D := Sites.DEPTH
const ROOF := Build.ROOF
const EMERGENCY := Color("FF3A24")
const AMBER := Color("FFA431")
const VAULT_WHITE := Color("FFE2B0")
const GREEN := Color("4DF07A")
const STEEL := Color("66727D")
const STEEL_DARK := Color("363E46")
const HAZARD := Color("E2A92A")
const LEVER_OFF := deg_to_rad(52.0)
const LEVER_ON := deg_to_rad(-52.0)
## [place, group, reach, strength]. Group 0 and up wait for that breaker, VAULT for the door.
const VAULT := 9
const LAMPS: Array[Array] = [
	[Vector3(0.0, ROOF - 0.18, 14.2), 0, 8.0, 1.25], [Vector3(0.0, ROOF - 0.18, 23.3), 0, 8.0, 1.25], [Vector3(3.6, ROOF - 0.18, 18.4), 0, 6.0, 1.1],
	[Vector3(-2.7, ROOF - 0.18, 30.4), 1, 8.0, 1.4], [Vector3(2.7, ROOF - 0.18, 30.4), 2, 8.0, 1.4],
	[Vector3(-2.4, ROOF - 0.22, 38.9), VAULT, 9.0, 2.2], [Vector3(2.4, ROOF - 0.22, 41.4), VAULT, 9.0, 2.2],
]

var index := 0
var rules: Rules
var shown := false
var inner: Node3D
var generator: Node3D

var _leaves: Array[AnimatableBody3D] = []
var _door: AnimatableBody3D
var _wheel: Node3D
var _bolts: Array[Node3D] = []
var _levers: Array[Node3D] = []
var _pilots: Array[MeshInstance3D] = []
var _lamps: Array[Dictionary] = []
var _screen: MeshInstance3D
var _readout: Label3D
var _sign: Label3D
var _sign_lamp: MeshInstance3D
var _beacon: Node3D
var _beacon_light: SpotLight3D
var _beacon_fill: OmniLight3D
var _dome: MeshInstance3D
var _age := 0.0

static var _glows: Dictionary[Color, StandardMaterial3D] = {}
static var _paints: Dictionary[Color, StandardMaterial3D] = {}


func setup(i: int, the_rules: Rules, with_looks: bool) -> void:
	index = i
	rules = the_rules
	shown = with_looks
	name = "Bunker_%s" % Sites.SITES[i]["id"]
	transform = Sites.frame_of(i)
	add_child(Build.solid())
	inner = Node3D.new()
	inner.name = "Inside"
	add_child(inner)
	if shown:
		var shell := Build.shown()
		add_child(shell)
		for part in shell.get_children():
			if part.name != "Merged_hood":
				shell.remove_child(part)
				inner.add_child(part)
	_raise_hatch()
	_raise_door()
	generator = Generator.generator()
	generator.position = Vector3(4.35, -D, 19.4)
	generator.rotation.y = deg_to_rad(-90.0)
	inner.add_child(generator)
	# Its floating name is made for a yard, and would fill this alcove.
	for label in generator.find_children("*", "Label3D", true, false):
		label.free()
	if shown:
		_raise_breakers()
		_raise_lamps()
		_raise_panel()
		_raise_beacon()
		_raise_sign()
		_furnish()
	settle()


## A colour that glows, well over WorldGrade.GLOW_FROM.
static func glow(tint: Color) -> StandardMaterial3D:
	if not _glows.has(tint):
		var light := StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.albedo_color = WorldGrade.hot(tint, 1.7)
		_glows[tint] = light
	return _glows[tint]


static func paint(tint: Color) -> StandardMaterial3D:
	if not _paints.has(tint):
		var coat := StandardMaterial3D.new()
		coat.albedo_color = tint
		coat.roughness = 0.62
		coat.metallic_specular = 0.4
		_paints[tint] = coat
	return _paints[tint]


static func clear() -> void:
	_glows.clear()
	_paints.clear()


func _piece(into: Node3D, mesh: Mesh, at: Vector3, coat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	piece.position = at
	into.add_child(piece)
	return piece


func _box(into: Node3D, at: Vector3, size: Vector3, coat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _piece(into, mesh, at, coat)


func _rod(into: Node3D, at: Vector3, radius: float, long: float, coat: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = long
	mesh.radial_segments = 16
	mesh.rings = 1
	var rod := _piece(into, mesh, at, coat)
	rod.rotation = turn
	return rod


func _ball(into: Node3D, at: Vector3, radius: float, coat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	return _piece(into, mesh, at, coat)


func _words(into: Node3D, text: String, at: Vector3, tint: Color, size := 40, turn := PI) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.004
	label.position = at
	label.rotation.y = turn
	label.modulate = tint
	label.outline_size = 0
	label.visibility_range_end = 45.0
	into.add_child(label)
	return label


func _slider(size: Vector3, at: Vector3, named: String) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = named
	body.sync_to_physics = false
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	var block := BoxShape3D.new()
	block.size = size
	var shape := CollisionShape3D.new()
	shape.shape = block
	body.add_child(shape)
	return body


func _raise_hatch() -> void:
	var size := Vector3(1.55, 2.6, 0.14)
	for side: float in [-1.0, 1.0]:
		var leaf := _slider(size, Vector3(side * HATCH_SHUT, 1.34, -0.45), "steel_blast_door_%s" % ("l" if side < 0.0 else "r"))
		add_child(leaf)
		_leaves.append(leaf)
		if not shown:
			continue
		_box(leaf, Vector3.ZERO, size, paint(STEEL))
		for face: float in [-1.0, 1.0]:
			_box(leaf, Vector3(0, 0.86, face * 0.08), Vector3(1.3, 0.1, 0.03), paint(STEEL_DARK))
			_box(leaf, Vector3(0, -0.86, face * 0.08), Vector3(1.3, 0.1, 0.03), paint(STEEL_DARK))
			_box(leaf, Vector3(0, 0, face * 0.075), Vector3(1.35, 0.34, 0.02), paint(HAZARD))
			for k in 4:
				var slash := _box(leaf, Vector3(-0.5 + k * 0.34, 0, face * 0.079), Vector3(0.12, 0.38, 0.02), paint(Color("23272C")))
				slash.rotation.z = 0.5 * face
			_box(leaf, Vector3(-side * 0.6, -0.36, face * 0.11), Vector3(0.06, 0.34, 0.08), paint(STEEL_DARK))


func _raise_door() -> void:
	var size := Vector3(2.9, 2.74, 0.36)
	_door = _slider(size, Vector3(0, -D + 1.38, 34.75), "steel_vault_door")
	add_child(_door)
	if not shown:
		return
	_box(_door, Vector3.ZERO, size, paint(STEEL))
	_box(_door, Vector3(0, 0, -0.2), Vector3(2.4, 2.24, 0.06), paint(STEEL_DARK))
	_box(_door, Vector3(0, 0, -0.23), Vector3(2.1, 1.94, 0.04), paint(STEEL.lightened(0.08)))
	for x: float in [-1.3, 1.3]:
		for k in 5:
			_rod(_door, Vector3(x, -1.1 + k * 0.55, -0.19), 0.05, 0.05, paint(STEEL_DARK), Vector3(PI * 0.5, 0, 0))
	for y: float in [-0.72, 0.0, 0.72]:
		var bolt := Node3D.new()
		bolt.position = Vector3(1.05, y, -0.26)
		_door.add_child(bolt)
		_rod(bolt, Vector3.ZERO, 0.075, 0.9, paint(Color("AEB8C0")), Vector3(0, 0, PI * 0.5))
		_box(_door, Vector3(0.95, y, -0.26), Vector3(0.2, 0.26, 0.2), paint(STEEL_DARK))
		_bolts.append(bolt)
	_wheel = Node3D.new()
	_wheel.position = Vector3(-0.2, 0.05, -0.36)
	_door.add_child(_wheel)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.36
	ring.outer_radius = 0.43
	_piece(_wheel, ring, Vector3.ZERO, paint(HAZARD)).rotation.x = PI * 0.5
	for k in 3:
		_rod(_wheel, Vector3.ZERO, 0.026, 0.8, paint(HAZARD), Vector3(0, 0, PI * k / 3.0))
	_rod(_door, Vector3(-0.2, 0.05, -0.3), 0.09, 0.2, paint(STEEL_DARK), Vector3(PI * 0.5, 0, 0))


func _raise_breakers() -> void:
	for b in Rules.breaker_count(index):
		var way: Vector3 = Rules.BREAKERS[b][1]
		var box := Node3D.new()
		box.name = "Breaker%d" % (b + 1)
		box.position = Rules.BREAKERS[b][0]
		box.rotation.y = atan2(way.x, way.z)
		inner.add_child(box)
		_box(box, Vector3(0, 0, 0.09), Vector3(0.56, 0.92, 0.18), paint(STEEL))
		_box(box, Vector3(0, 0.02, 0.185), Vector3(0.46, 0.78, 0.02), paint(STEEL_DARK))
		_box(box, Vector3(-0.17, 0.02, 0.2), Vector3(0.05, 0.7, 0.012), paint(HAZARD))
		_box(box, Vector3(0.03, -0.02, 0.2), Vector3(0.09, 0.5, 0.02), paint(Color("15181B")))
		_words(box, "BREAKER %d" % (b + 1), Vector3(0, 0.55, 0.19), Color("FFF4D6"), 28, 0.0)
		var lever := Node3D.new()
		lever.name = "Lever"
		lever.position = Vector3(0.03, -0.02, 0.17)
		box.add_child(lever)
		_box(lever, Vector3(0, 0, 0.15), Vector3(0.05, 0.05, 0.3), paint(Color("C9D0D6")))
		_rod(lever, Vector3(0, 0, 0.31), 0.04, 0.24, paint(Color("D6402F")), Vector3(0, 0, PI * 0.5))
		_levers.append(lever)
		_pilots.append(_ball(box, Vector3(0.17, 0.33, 0.2), 0.035, glow(EMERGENCY)))


func _raise_lamps() -> void:
	for row in LAMPS:
		var cage := Node3D.new()
		cage.position = row[0]
		inner.add_child(cage)
		_box(cage, Vector3(0, 0.1, 0), Vector3(0.62, 0.08, 0.22), paint(STEEL_DARK))
		var tube := _rod(cage, Vector3(0, 0.02, 0), 0.055, 0.5, paint(Color("4A3A38")), Vector3(0, 0, PI * 0.5))
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var light := OmniLight3D.new()
		light.position.y = -0.25
		light.omni_range = row[2]
		light.omni_attenuation = 1.1
		light.shadow_enabled = false
		light.light_energy = 0.0
		light.visible = false
		cage.add_child(light)
		_lamps.append({"group": row[1], "full": row[3], "tube": tube, "light": light, "tint": Color.BLACK, "age": 0.0})


func _raise_panel() -> void:
	var stand := Node3D.new()
	stand.name = "VaultPanel"
	stand.position = Rules.PANEL
	stand.rotation.y = PI
	inner.add_child(stand)
	_box(stand, Vector3(0, 0, -0.03), Vector3(0.74, 0.62, 0.16), paint(STEEL))
	_box(stand, Vector3(0, 0.08, 0.055), Vector3(0.62, 0.34, 0.02), paint(Color("0D1412")))
	_box(stand, Vector3(0, -0.62, -0.06), Vector3(0.16, 0.7, 0.1), paint(STEEL_DARK))
	_screen = _box(stand, Vector3(-0.2, -0.2, 0.06), Vector3(0.12, 0.08, 0.03), glow(EMERGENCY))
	_box(stand, Vector3(0.08, -0.2, 0.06), Vector3(0.3, 0.08, 0.03), paint(STEEL_DARK))
	_readout = _words(stand, "", Vector3(0, 0.08, 0.072), Color("FF8A6B"), 26, 0.0)
	_readout.shaded = false


func _raise_beacon() -> void:
	_beacon = Node3D.new()
	_beacon.name = "Beacon"
	_beacon.position = Vector3(0, ROOF - 0.14, 33.6)
	inner.add_child(_beacon)
	_rod(_beacon, Vector3(0, 0.08, 0), 0.15, 0.1, paint(STEEL_DARK))
	_dome = _ball(_beacon, Vector3.ZERO, 0.12, paint(Color("6B4A1E")))
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon_light = SpotLight3D.new()
	_beacon_light.light_color = AMBER
	_beacon_light.spot_range = 15.0
	_beacon_light.spot_angle = 38.0
	_beacon_light.light_energy = 0.0
	_beacon_light.shadow_enabled = false
	_beacon.add_child(_beacon_light)
	_beacon_fill = OmniLight3D.new()
	_beacon_fill.light_color = AMBER
	_beacon_fill.omni_range = 9.0
	_beacon_fill.shadow_enabled = false
	_beacon_fill.position.y = -0.3
	_beacon.add_child(_beacon_fill)


func _raise_sign() -> void:
	_box(self, Vector3(0, 3.74, -0.52), Vector3(3.5, 0.62, 0.08), paint(Color("1F262C")))
	var title := _words(self, String(Sites.SITES[index]["name"]).to_upper(), Vector3(0, 3.86, -0.57), Color("FFF4D6"), 56)
	title.visibility_range_end = 90.0
	_sign = _words(self, "", Vector3(0, 3.6, -0.57), Color("F2776B"), 40)
	_sign.visibility_range_end = 70.0
	_sign_lamp = _ball(self, Vector3(1.55, 3.74, -0.58), 0.07, glow(EMERGENCY))


# The armory's own fittings. What can be taken from it comes with the opening.
func _furnish() -> void:
	for side: float in [-1.0, 1.0]:
		var rack := Node3D.new()
		rack.position = Vector3(side * 4.82, -D, 43.0)
		inner.add_child(rack)
		_box(rack, Vector3(0, 1.1, 0), Vector3(0.14, 2.2, 1.7), paint(STEEL_DARK))
	_words(inner, "ARMORY", Vector3(0, -D + 3.03, 34.98), Color("FFF4D6"), 56)
	_words(inner, "VAULT", Vector3(-1.45, -D + 1.9, 26.68), HAZARD, 44)


## What is solid in here has to be ready before anyone can come, so this waits for nothing.
func settle() -> void:
	_place_doors(1000.0)
	if not shown:
		return
	for b in _levers.size():
		_levers[b].rotation.x = LEVER_ON if rules.flipped(index, b) else LEVER_OFF
	refresh()


# The doors

func hatch_gap() -> float:
	return clampf(inverse_lerp(HATCH_SHUT, HATCH_OPEN, _leaves[1].position.x), 0.0, 1.0)


func door_gap() -> float:
	return clampf(_door.position.x / DOOR_OPEN, 0.0, 1.0)


func door() -> AnimatableBody3D:
	return _door


func lever_angle(b: int) -> float:
	return _levers[b].rotation.x


func lamp_light(group: int) -> float:
	var most := 0.0
	for lamp in _lamps:
		if lamp["group"] == group:
			most = maxf(most, lamp["light"].light_energy)
	return most


func lamp_glow(group: int) -> Color:
	for lamp in _lamps:
		if lamp["group"] == group:
			return (lamp["tube"].material_override as StandardMaterial3D).albedo_color
	return Color.BLACK


func pilot_glow(b: int) -> Color:
	return (_pilots[b].material_override as StandardMaterial3D).albedo_color


func beacon_energy() -> float:
	return maxf(_beacon_light.light_energy, _beacon_fill.light_energy)


func _place_doors(delta: float) -> void:
	var gap := HATCH_OPEN if rules.hatch_open(index) else HATCH_SHUT
	for k in 2:
		var side := k * 2.0 - 1.0
		var x := move_toward(absf(_leaves[k].position.x), gap, HATCH_SPEED * delta)
		if not is_equal_approx(x, absf(_leaves[k].position.x)):
			_leaves[k].position.x = side * x
	var aside := DOOR_OPEN if int(rules.rows[index]["phase"]) == Rules.Phase.OPEN else 0.0
	if not is_equal_approx(_door.position.x, aside):
		_door.position.x = move_toward(_door.position.x, aside, DOOR_SPEED * delta)


func _physics_process(delta: float) -> void:
	_place_doors(delta)


# What it looks like

## The paint of whatever has two looks. Called when something changes.
func refresh() -> void:
	if not shown:
		return
	var phase := int(rules.rows[index]["phase"])
	var on := rules.powered(index)
	for b in _pilots.size():
		_pilots[b].material_override = glow(GREEN if rules.flipped(index, b) and phase != Rules.Phase.COOLDOWN else EMERGENCY)
	for lamp in _lamps:
		var group: int = lamp["group"]
		var lit := false
		var tint := AMBER if on else EMERGENCY
		if group == VAULT:
			lit = phase == Rules.Phase.OPEN
			tint = VAULT_WHITE
		elif phase != Rules.Phase.COOLDOWN:
			# With only two breakers the second one lights both sides of the room.
			lit = rules.flipped(index, mini(group, Rules.breaker_count(index) - 1))
		lamp["tint"] = tint if lit else Color.BLACK
		lamp["tube"].material_override = glow(tint) if lit else paint(Color("4A3A38"))
		(lamp["light"] as OmniLight3D).light_color = tint.lerp(Color.WHITE, 0.12)
	var tint := rules.tint(index)
	_sign_lamp.material_override = glow(tint)
	_screen.material_override = glow(tint)
	_sign.modulate = tint
	_readout.modulate = tint
	Generator.set_beacon(generator, on or rules.flipped(index, 0) and phase == Rules.Phase.DARK)
	present(0.0, Vector3.INF)


## Every frame. `here` is where the player is in this bunker's space.
func present(delta: float, here: Vector3) -> void:
	if not shown:
		return
	_age += delta
	var phase := int(rules.rows[index]["phase"])
	# From up here there is nothing to see of it but down the stairs, and only past an open hatch.
	inner.visible = not here.is_finite() or here.y < -1.0 or hatch_gap() > 0.0 and Vector2(here.x, here.z).length() < 24.0
	var near := here.is_finite() and inner.visible
	for b in _levers.size():
		var goal := LEVER_ON if rules.flipped(index, b) and phase != Rules.Phase.COOLDOWN else LEVER_OFF
		_levers[b].rotation.x = move_toward(_levers[b].rotation.x, goal, delta * 11.0)
	for lamp in _lamps:
		var light: OmniLight3D = lamp["light"]
		var goal: float = lamp["full"] if lamp["tint"] != Color.BLACK else 0.0
		lamp["age"] = lamp["age"] + delta if goal > 0.0 else 0.0
		# Old tubes catch unevenly.
		if lamp["age"] < 0.7 and not HUD_PREFS.reduced_flashes():
			goal *= 0.3 + 0.7 * float(fmod(lamp["age"] * 5.0, 1.0) > 0.45)
		light.light_energy = move_toward(light.light_energy, goal, delta * 9.0)
		light.visible = near and light.light_energy > 0.01
	var alarm := phase == Rules.Phase.BREACHING
	var beat := 1.0 if HUD_PREFS.reduced_flashes() else 0.55 + 0.45 * sin(_age * 7.0)
	_dome.material_override = glow(AMBER) if alarm and beat > 0.5 else paint(Color("6B4A1E"))
	_beacon_light.visible = alarm and near and not HUD_PREFS.reduced_flashes()
	_beacon_light.light_energy = 6.0 if alarm else 0.0
	_beacon_light.rotation = Vector3(-0.32, _age * 4.4, 0)
	_beacon_fill.visible = alarm and near
	_beacon_fill.light_energy = 1.8 * beat if alarm else 0.0
	if _wheel:
		if alarm:
			_wheel.rotation.z += delta * 1.5
		var through := 1.0 if phase == Rules.Phase.OPEN else (1.0 - float(rules.rows[index]["left"]) / maxf(rules.breach_time, 0.1) if alarm else 0.0)
		for k in _bolts.size():
			# One bolt after another, over the whole of the breach.
			_bolts[k].position.x = move_toward(_bolts[k].position.x, 1.05 - 0.42 * clampf(through * 3.0 - k, 0.0, 1.0), maxf(delta, 0.0) * 0.8)
	var said := rules.status(index)
	if _sign.text != said:
		_sign.text = said
		_readout.text = said.replace(" ", "\n") if said.length() > 12 else said
	Generator.set_exhaust(generator, near and rules.flipped(index, 0) and phase != Rules.Phase.COOLDOWN, _age)
