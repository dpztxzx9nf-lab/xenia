extends RefCounted
## Grounded extraction beacon: a radio mast, a field terminal and status LEDs.
## LED emission sits above WorldGrade.GLOW_FROM so AgX glow catches them.

const WorldGrade := preload("res://scripts/world_grade.gd")

const OLIVE := Color("4A5538")
const OLIVE_DARK := Color("2E3624")
const STEEL := Color("8A939C")
const STEEL_DARK := Color("3A424C")
const CREAM := Color("E9E4D6")
const RUBBER := Color("1C1F24")
const IDLE := Color("3DCF7A")
const LIVE := Color("FFB03A")
const COOL := Color("6A7380")
const ALERT := Color("FF5A4A")
const LED_GLOW := 2.4


static func paint(tint: Color, glow := false) -> StandardMaterial3D:
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = WorldGrade.hot(tint)
		skin.emission_energy_multiplier = LED_GLOW
	return skin


## Paint a lamp only when its colour changes: these are asked every frame.
static func repaint(lamp: MeshInstance3D, tint: Color, glow := false) -> void:
	var want := [tint, glow]
	if lamp and lamp.get_meta(&"painted", []) != want:
		lamp.set_meta(&"painted", want)
		lamp.material_override = paint(tint, glow)


static func box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow)
	into.add_child(piece)
	return piece


static func drum(into: Node3D, at: Vector3, radius: float, tall: float, tint: Color, glow := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = tall
	mesh.radial_segments = 12
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow)
	into.add_child(piece)
	return piece


static func ball(into: Node3D, at: Vector3, radius: float, tint: Color, glow := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow)
	into.add_child(piece)
	return piece


static func solid(into: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position = at
	body.add_child(shape)
	into.add_child(body)


## The terminal, mast and pad. Status LEDs live under "Leds".
static func beacon() -> Node3D:
	var root := Node3D.new()
	root.name = "Beacon"
	box(root, Vector3(0, 0.06, 0), Vector3(1.55, 0.12, 1.35), STEEL_DARK)
	box(root, Vector3(0, 0.62, 0.08), Vector3(0.72, 1.04, 0.48), OLIVE)
	box(root, Vector3(0, 1.18, 0.08), Vector3(0.78, 0.1, 0.54), OLIVE_DARK)
	box(root, Vector3(0, 0.78, 0.33), Vector3(0.46, 0.28, 0.04), RUBBER)
	box(root, Vector3(-0.22, 0.42, 0.33), Vector3(0.12, 0.08, 0.05), STEEL)
	drum(root, Vector3(0.52, 2.15, -0.28), 0.045, 4.2, STEEL)
	drum(root, Vector3(0.52, 4.28, -0.28), 0.07, 0.12, STEEL_DARK)
	box(root, Vector3(0.52, 3.55, -0.28), Vector3(0.9, 0.04, 0.04), STEEL)
	box(root, Vector3(0.52, 3.15, -0.28), Vector3(0.62, 0.035, 0.035), STEEL)
	solid(root, Vector3(0, 0.55, 0.08), Vector3(0.78, 1.1, 0.54))
	solid(root, Vector3(0.52, 2.1, -0.28), Vector3(0.16, 4.2, 0.16))
	var leds := Node3D.new()
	leds.name = "Leds"
	root.add_child(leds)
	ball(leds, Vector3(-0.18, 1.28, 0.28), 0.055, IDLE, true).name = "Idle"
	ball(leds, Vector3(0.0, 1.28, 0.28), 0.055, LIVE, true).name = "Live"
	ball(leds, Vector3(0.18, 1.28, 0.28), 0.055, ALERT, true).name = "Alert"
	ball(leds, Vector3(0.52, 4.42, -0.28), 0.08, LIVE, true).name = "Mast"
	var ring := MeshInstance3D.new()
	ring.name = "Zone"
	var torus := TorusMesh.new()
	torus.inner_radius = 8.55
	torus.outer_radius = 8.95
	torus.rings = 36
	torus.ring_segments = 8
	ring.mesh = torus
	ring.position = Vector3(0, 0.05, 0)
	ring.scale.y = 0.12
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = paint(IDLE, true)
	root.add_child(ring)
	var tag := Label3D.new()
	tag.name = "Tag"
	tag.position = Vector3(0, 1.72, 0.1)
	tag.text = "EXTRACT"
	tag.font_size = 42
	tag.pixel_size = 0.004
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = IDLE
	tag.outline_size = 8
	tag.outline_modulate = Color("17262B")
	root.add_child(tag)
	set_status(root, "idle")
	return root


static func set_status(root: Node3D, kind: String) -> void:
	if root == null:
		return
	var leds := root.get_node_or_null(^"Leds") as Node3D
	var idle_on := kind == "idle"
	var live_on := kind in ["live", "paused"]
	var alert_on := kind in ["live", "paused", "abort"]
	_led(leds, ^"Idle", IDLE if idle_on else COOL, idle_on)
	_led(leds, ^"Live", LIVE if live_on else COOL, live_on)
	_led(leds, ^"Alert", ALERT if alert_on else COOL, alert_on)
	_led(leds, ^"Mast", LIVE if live_on else (IDLE if idle_on else COOL), idle_on or live_on)
	var ring := root.get_node_or_null(^"Zone") as MeshInstance3D
	if ring:
		var tint := LIVE if live_on else (ALERT if kind == "abort" else IDLE)
		repaint(ring, tint, live_on or idle_on)
		ring.visible = kind != "cool"
	var tag := root.get_node_or_null(^"Tag") as Label3D
	if tag:
		match kind:
			"live":
				tag.text = "AIRLIFT INBOUND"
				tag.modulate = LIVE
			"paused":
				tag.text = "RETURN TO ZONE"
				tag.modulate = ALERT
			"cool":
				tag.text = "BEACON COOLING"
				tag.modulate = COOL
			"abort":
				tag.text = "EXTRACT ABORTED"
				tag.modulate = ALERT
			_:
				tag.text = "EXTRACT"
				tag.modulate = IDLE


static func led_energy(root: Node3D) -> float:
	if root == null:
		return 0.0
	var mast := root.get_node_or_null(^"Leds/Mast") as MeshInstance3D
	if mast == null or mast.material_override == null:
		return 0.0
	return (mast.material_override as StandardMaterial3D).emission_energy_multiplier


static func _led(leds: Node3D, path: NodePath, tint: Color, on: bool) -> void:
	if leds == null:
		return
	var lamp := leds.get_node_or_null(path) as MeshInstance3D
	if lamp:
		repaint(lamp, tint, on)
