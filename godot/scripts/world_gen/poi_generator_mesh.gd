extends RefCounted
## Bold V1 industrial diesel generators, floodlight towers and field resupply benches.
## Flat colour, no outlines. The live world asks this only for the look.

const YELLOW := Color("E2B02A")
const SLATE := Color("4B5868")
const SLATE_DARK := Color("353C48")
const STEEL := Color("AAB4BC")
const RUBBER := Color("2A2D33")
const CREAM := Color("E9E4D6")
const RED := Color("D93A2F")
const GREEN := Color("2FBF6A")
const WARM := Color("FFE3A3")
const AMMO := Color("4B6B3C")
const MEDS := Color("E9E4D6")
const CROSS := Color("D93A2F")
const TIMBER := Color("A8713F")
const TIMBER_DARK := Color("714A2E")


static func paint(tint: Color, glow := false) -> StandardMaterial3D:
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = tint
		skin.emission_energy_multiplier = 1.4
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


static func words(into: Node3D, text: String, at: Vector3, tint: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 42
	label.pixel_size = 0.007
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = tint
	label.outline_size = 0
	label.visibility_range_end = 42.0
	into.add_child(label)


## A grounded diesel set: yellow housing, slate skids, exhaust, fuel bar, beacon.
static func generator() -> Node3D:
	var root := Node3D.new()
	root.name = "Generator"
	box(root, Vector3(0, 0.08, 0), Vector3(1.72, 0.16, 1.08), SLATE_DARK)
	box(root, Vector3(0, 0.62, 0), Vector3(1.58, 0.92, 0.96), YELLOW)
	box(root, Vector3(0, 1.12, 0), Vector3(1.64, 0.1, 1.02), SLATE)
	box(root, Vector3(-0.52, 0.62, 0.49), Vector3(0.42, 0.62, 0.04), SLATE_DARK)
	box(root, Vector3(0.18, 0.7, 0.49), Vector3(0.7, 0.38, 0.04), SLATE)
	var fuel := box(root, Vector3(0.18, 0.7, 0.52), Vector3(0.62, 0.22, 0.03), GREEN)
	fuel.name = "FuelBar"
	drum(root, Vector3(0.58, 1.42, -0.22), 0.09, 0.62, STEEL)
	drum(root, Vector3(0.58, 1.76, -0.22), 0.12, 0.08, SLATE_DARK)
	var fly := Node3D.new()
	fly.name = "Flywheel"
	fly.position = Vector3(-0.78, 0.62, 0.0)
	root.add_child(fly)
	var wheel := drum(fly, Vector3.ZERO, 0.22, 0.08, STEEL)
	wheel.rotation_degrees = Vector3(0, 0, 90)
	drum(fly, Vector3(0.02, 0, 0), 0.06, 0.12, SLATE_DARK).rotation_degrees = Vector3(0, 0, 90)
	var beacon := ball(root, Vector3(-0.58, 1.28, 0.28), 0.09, RED, true)
	beacon.name = "Beacon"
	box(root, Vector3(-0.58, 1.16, 0.28), Vector3(0.16, 0.08, 0.16), SLATE_DARK)
	for x: float in [-0.62, 0.62]:
		drum(root, Vector3(x, 0.16, 0.42), 0.12, 0.18, RUBBER)
		drum(root, Vector3(x, 0.16, -0.42), 0.12, 0.18, RUBBER)
	var puff := Node3D.new()
	puff.name = "Exhaust"
	puff.position = Vector3(0.58, 1.84, -0.22)
	for i in 3:
		var bit := ball(puff, Vector3(0, 0.12 * i, 0), 0.07 + 0.02 * i, Color("C5C8C4"))
		bit.name = "Puff%d" % i
		bit.visible = false
	root.add_child(puff)
	solid(root, Vector3(0, 0.62, 0), Vector3(1.7, 1.24, 1.08))
	words(root, "GENERATOR", Vector3(0, 1.72, 0), CREAM)
	return root


## A tall yard lamp that stays dark until the POI generator is running.
static func flood_tower() -> Node3D:
	var root := Node3D.new()
	root.name = "FloodTower"
	box(root, Vector3(0, 0.08, 0), Vector3(0.7, 0.16, 0.7), SLATE_DARK)
	box(root, Vector3(0, 3.2, 0), Vector3(0.18, 6.3, 0.18), SLATE)
	box(root, Vector3(0, 6.42, 0.18), Vector3(0.72, 0.16, 0.5), YELLOW)
	var lamp := box(root, Vector3(0, 6.28, 0.38), Vector3(0.58, 0.22, 0.12), Color("3A3324"), true)
	lamp.name = "Lamp"
	var beam := SpotLight3D.new()
	beam.name = "Beam"
	beam.light_color = WARM
	beam.spot_range = 22.0
	beam.spot_angle = 48.0
	beam.light_energy = 0.0
	beam.shadow_enabled = false
	beam.position = Vector3(0, 6.2, 0.2)
	beam.rotation_degrees = Vector3(-62, 0, 0)
	beam.visible = false
	root.add_child(beam)
	solid(root, Vector3(0, 3.2, 0), Vector3(0.28, 6.4, 0.28))
	return root


## Ammo and meds, dark until the outpost has power.
static func bench() -> Node3D:
	var root := Node3D.new()
	root.name = "Bench"
	box(root, Vector3(0, 0.82, 0), Vector3(2.1, 0.1, 0.88), TIMBER)
	for x: float in [-0.9, 0.9]:
		box(root, Vector3(x, 0.4, 0), Vector3(0.12, 0.8, 0.74), TIMBER_DARK)
	box(root, Vector3(-0.48, 1.04, 0), Vector3(0.52, 0.32, 0.54), AMMO)
	box(root, Vector3(0.5, 1.04, 0), Vector3(0.54, 0.32, 0.46), MEDS)
	box(root, Vector3(0.5, 1.04, 0), Vector3(0.1, 0.22, 0.48), CROSS)
	box(root, Vector3(0.5, 1.04, 0), Vector3(0.26, 0.08, 0.48), CROSS)
	var lamp := ball(root, Vector3(0, 1.42, 0.28), 0.06, RED, true)
	lamp.name = "BenchLamp"
	solid(root, Vector3(0, 0.6, 0), Vector3(2.1, 1.2, 0.88))
	words(root, "FIELD RESUPPLY", Vector3(0, 1.78, 0), CREAM)
	return root


## A landmark's main breaker: a grey roadside cabinet with a big red handle on its face and a
## lamp over it, green while the breaker is in.
static func breaker_box() -> Node3D:
	var root := Node3D.new()
	root.name = "BreakerBox"
	box(root, Vector3(0, 0.08, 0), Vector3(1.06, 0.16, 0.56), Color("7f7e79"))
	box(root, Vector3(0, 0.86, 0), Vector3(0.92, 1.42, 0.42), SLATE)
	box(root, Vector3(0, 1.61, 0.02), Vector3(1.02, 0.08, 0.54), SLATE_DARK)
	box(root, Vector3(0, 0.86, 0.22), Vector3(0.80, 1.28, 0.03), STEEL)
	box(root, Vector3(0, 0.36, 0.24), Vector3(0.70, 0.12, 0.02), YELLOW)
	for x: float in [-0.21, 0.0, 0.21]:
		box(root, Vector3(x, 0.36, 0.252), Vector3(0.09, 0.12, 0.01), RUBBER)
	box(root, Vector3(0, 0.98, 0.25), Vector3(0.30, 0.62, 0.04), SLATE_DARK)
	drum(root, Vector3(0.40, 2.0, -0.12), 0.04, 0.72, STEEL)
	var lever := Node3D.new()
	lever.name = "Lever"
	lever.position = Vector3(0, 0.98, 0.29)
	root.add_child(lever)
	box(lever, Vector3(0, 0.0, 0.0), Vector3(0.20, 0.09, 0.07), STEEL)
	box(lever, Vector3(0, 0.14, 0.05), Vector3(0.07, 0.30, 0.05), STEEL)
	box(lever, Vector3(0, 0.29, 0.07), Vector3(0.24, 0.08, 0.09), RED)
	var pip := ball(root, Vector3(0, 1.44, 0.25), 0.05, GREEN, true)
	pip.name = "Pip"
	solid(root, Vector3(0, 0.82, 0), Vector3(1.02, 1.64, 0.52))
	words(root, "MAIN BREAKER", Vector3(0, 1.92, 0), CREAM)
	set_breaker(root, true, INF)
	return root


## The handle swings over quickly: up is in, down is out.
static func set_breaker(root: Node3D, closed: bool, delta: float) -> void:
	var lever := root.get_node(^"Lever") as Node3D
	var rest := 0.0 if closed else 2.5
	if not is_equal_approx(lever.rotation.x, rest):
		lever.rotation.x = move_toward(lever.rotation.x, rest, 16.0 * delta)
	repaint(root.get_node(^"Pip") as MeshInstance3D, GREEN if closed else RED, true)


static func set_beacon(root: Node3D, on: bool) -> void:
	var beacon := root.get_node_or_null(^"Beacon") as MeshInstance3D
	if beacon:
		repaint(beacon, GREEN if on else RED, true)
		var skin := beacon.material_override as StandardMaterial3D
		if skin:
			skin.emission = WARM if on else RED
			skin.emission_energy_multiplier = 1.8 if on else 1.4


static func set_fuel(root: Node3D, share: float) -> void:
	var bar := root.get_node_or_null(^"FuelBar") as MeshInstance3D
	if bar == null:
		return
	var fill := clampf(share, 0.04, 1.0)
	if not is_equal_approx(bar.scale.x, fill):
		bar.scale.x = fill
		bar.position.x = 0.18 - 0.31 * (1.0 - fill)
	repaint(bar, GREEN if share > 0.18 else RED)


static func set_exhaust(root: Node3D, on: bool, t: float) -> void:
	var puff := root.get_node_or_null(^"Exhaust") as Node3D
	if puff == null:
		return
	for i in puff.get_child_count():
		var bit := puff.get_child(i) as MeshInstance3D
		if bit == null:
			continue
		bit.visible = on
		if on:
			var rise := fposmod(t * 0.55 + float(i) * 0.28, 0.9)
			bit.position = Vector3(sin(t * 2.1 + i) * 0.04, 0.08 + rise, cos(t * 1.7 + i) * 0.04)
			bit.scale = Vector3.ONE * (0.7 + rise * 0.8)
			repaint(bit, WARM.lerp(Color("C5C8C4"), rise), true)
		else:
			repaint(bit, Color("C5C8C4"), false)


## Flywheel spin and a small housing shake while the set is running. Rest pose when it stops.
static func set_motion(root: Node3D, on: bool, t: float) -> void:
	var fly := root.get_node_or_null(^"Flywheel") as Node3D
	if fly:
		fly.rotation.x = t * 14.0 if on else 0.0
	if on:
		root.position = Vector3(sin(t * 71.0) * 0.007, absf(sin(t * 53.0)) * 0.006, cos(t * 63.0) * 0.005)
	elif root.position != Vector3.ZERO:
		root.position = Vector3.ZERO
	var beacon := root.get_node_or_null(^"Beacon") as MeshInstance3D
	if beacon and on:
		var skin := beacon.material_override as StandardMaterial3D
		if skin:
			skin.emission_energy_multiplier = 1.4 + 0.5 * (0.5 + 0.5 * sin(t * 6.0))


## `glow` is how much light it gives just now, while it strikes or dies away.
static func set_flood(root: Node3D, on: bool, night: float, near: bool, glow := 1.0) -> void:
	var lamp := root.get_node_or_null(^"Lamp") as MeshInstance3D
	if lamp:
		repaint(lamp, WARM if on else Color("3A3324"), on)
		var glass := lamp.material_override as StandardMaterial3D
		if on and glass and not is_equal_approx(float(lamp.get_meta(&"glow", 1.0)), glow):
			lamp.set_meta(&"glow", glow)
			glass.albedo_color = WARM.darkened(0.75 * (1.0 - glow))
			glass.emission_energy_multiplier = 1.4 * glow
		elif not on:
			lamp.set_meta(&"glow", 1.0)
	var beam := root.get_node_or_null(^"Beam") as SpotLight3D
	if beam:
		beam.visible = glow > 0.01 and near
		beam.light_energy = (2.4 + 3.2 * night) * glow if near else 0.0


static func set_bench(root: Node3D, on: bool) -> void:
	var lamp := root.get_node_or_null(^"BenchLamp") as MeshInstance3D
	if lamp:
		repaint(lamp, GREEN if on else RED, true)
