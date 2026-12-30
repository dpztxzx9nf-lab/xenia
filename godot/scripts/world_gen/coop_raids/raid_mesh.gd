extends RefCounted
## Raid breach terminal, lock strobe, vault door and reward cache.
## Flat saturated V1 colour, no outlines. Beacon, lock and crate glow sit above AgX.

const WorldTag := preload("res://scripts/hud/world_tag.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")

const OLIVE := Color("4A5538")
const OLIVE_DARK := Color("2E3624")
const STEEL := Color("8A939C")
const STEEL_DARK := Color("3A424C")
const CREAM := Color("E9E4D6")
const RUBBER := Color("1C1F24")
const IDLE := Color("3DCF7A")
const LIVE := Color("FFB03A")
const ALERT := Color("FF5A4A")
const LOCK := Color("5CE1FF")
const CASH := Color("3DDC97")
const WOOD := Color("8A5A32")
const WOOD_DARK := Color("5A3A20")
const LED_GLOW := 2.4
const STROBE_GLOW := 3.2
const CRATE_GLOW := 2.2


static func paint(tint: Color, glow := false, energy := LED_GLOW) -> StandardMaterial3D:
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = WorldGrade.hot(tint)
		skin.emission_energy_multiplier = energy
	return skin


static func box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false, energy := LED_GLOW) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow, energy)
	into.add_child(piece)
	return piece


static func drum(into: Node3D, at: Vector3, radius: float, tall: float, tint: Color, glow := false, energy := LED_GLOW) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = tall
	mesh.radial_segments = 12
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow, energy)
	into.add_child(piece)
	return piece


static func ball(into: Node3D, at: Vector3, radius: float, tint: Color, glow := false, energy := LED_GLOW) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow, energy)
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


static func tag(into: Node3D, at: Vector3, words: String, tint: Color) -> Label3D:
	return WorldTag.over(into, words, at, tint)


## Courtyard breach terminal and flare mast.
static func breach() -> Node3D:
	var root := Node3D.new()
	root.name = "Breach"
	box(root, Vector3(0, 0.06, 0), Vector3(1.55, 0.12, 1.35), STEEL_DARK)
	box(root, Vector3(0, 0.62, 0.08), Vector3(0.72, 1.04, 0.48), OLIVE)
	box(root, Vector3(0, 1.18, 0.08), Vector3(0.78, 0.1, 0.54), OLIVE_DARK)
	box(root, Vector3(0, 0.78, 0.33), Vector3(0.46, 0.28, 0.04), RUBBER)
	drum(root, Vector3(0.52, 2.15, -0.28), 0.045, 4.2, STEEL)
	drum(root, Vector3(0.52, 4.28, -0.28), 0.07, 0.12, STEEL_DARK)
	solid(root, Vector3(0, 0.55, 0.08), Vector3(0.78, 1.1, 0.54))
	solid(root, Vector3(0.52, 2.1, -0.28), Vector3(0.16, 4.2, 0.16))
	var leds := Node3D.new()
	leds.name = "Leds"
	root.add_child(leds)
	ball(leds, Vector3(-0.18, 1.28, 0.28), 0.055, IDLE, true).name = "Idle"
	ball(leds, Vector3(0.0, 1.28, 0.28), 0.055, LIVE, true).name = "Live"
	ball(leds, Vector3(0.18, 1.28, 0.28), 0.055, ALERT, true).name = "Alert"
	ball(leds, Vector3(0.52, 4.42, -0.28), 0.08, LIVE, true, STROBE_GLOW).name = "Mast"
	tag(root, Vector3(0, 1.72, 0.1), "RAID", IDLE).name = "Tag"
	set_breach(root, "idle")
	return root


## Vault lock terminal. The strobe lamp is the AgX tell while the hold runs.
static func lock() -> Node3D:
	var root := Node3D.new()
	root.name = "Lock"
	box(root, Vector3(0, 0.08, 0), Vector3(1.2, 0.16, 0.9), STEEL_DARK)
	box(root, Vector3(0, 0.72, 0), Vector3(0.86, 1.12, 0.42), STEEL)
	box(root, Vector3(0, 1.22, 0.18), Vector3(0.62, 0.28, 0.06), RUBBER)
	solid(root, Vector3(0, 0.7, 0), Vector3(0.9, 1.2, 0.48))
	ball(root, Vector3(0, 1.48, 0.12), 0.09, LOCK, true, STROBE_GLOW).name = "Strobe"
	tag(root, Vector3(0, 1.82, 0.08), "LOCK", LOCK).name = "Tag"
	return root


## Armory vault. The door slides once the lock finishes.
static func vault() -> Node3D:
	var root := Node3D.new()
	root.name = "Vault"
	box(root, Vector3(0, 1.15, 0), Vector3(2.4, 2.3, 1.6), STEEL_DARK)
	box(root, Vector3(0, 1.15, 0.82), Vector3(1.7, 2.05, 0.12), STEEL).name = "Door"
	box(root, Vector3(0.62, 1.15, 0.9), Vector3(0.12, 0.12, 0.08), LIVE, true)
	solid(root, Vector3(0, 1.15, 0), Vector3(2.4, 2.3, 1.6))
	tag(root, Vector3(0, 2.5, 0.2), "VAULT", CREAM).name = "Tag"
	return root


const LID_AT := Vector3(0, 0.6, 0)


## Physical high-tier reward cache.
static func cache() -> Node3D:
	var root := Node3D.new()
	root.name = "Cache"
	box(root, Vector3(0, 0.28, 0), Vector3(1.15, 0.56, 0.78), WOOD)
	box(root, Vector3(0, 0.562, 0), Vector3(1.03, 0.006, 0.66), Color("14110D"))
	box(root, LID_AT, Vector3(1.22, 0.08, 0.84), WOOD_DARK).name = "Lid"
	box(root, Vector3(0, 0.42, 0.4), Vector3(0.22, 0.16, 0.04), CASH, true, CRATE_GLOW).name = "Lamp"
	solid(root, Vector3(0, 0.3, 0), Vector3(1.15, 0.6, 0.78))
	tag(root, Vector3(0, 1.05, 0), "CACHE", CASH).name = "Tag"
	root.visible = false
	return root


## Shut, or with its lid leaning on the back of it.
static func open_cache(root: Node3D, open: bool) -> void:
	var lid := root.get_node(^"Lid") as Node3D
	lid.position = Vector3(0, 0.4, -0.58) if open else LID_AT
	lid.rotation.x = 1.25 if open else 0.0
	(root.get_node(^"Lamp") as Node3D).visible = not open
	(root.get_node(^"Tag") as Node3D).visible = not open


static func set_breach(root: Node3D, look: String) -> void:
	if root == null:
		return
	var tint := IDLE
	match look:
		"live":
			tint = LIVE
		"alert":
			tint = ALERT
		"cool":
			tint = STEEL
		_:
			tint = IDLE
	var tag_node := root.get_node_or_null(^"Tag") as Label3D
	if tag_node:
		tag_node.modulate = tint
	var leds := root.get_node_or_null(^"Leds") as Node3D
	if leds == null:
		return
	for child in leds.get_children():
		var lamp := child as MeshInstance3D
		if lamp == null:
			continue
		var on := look == "idle" and lamp.name == "Idle" or look == "live" and lamp.name in ["Live", "Mast"] or look == "alert" and lamp.name in ["Alert", "Mast"]
		lamp.visible = on or lamp.name == "Mast" and look != "cool"


static func strobe(root: Node3D, on: bool, beat: float) -> void:
	if root == null:
		return
	var lamp := root.get_node_or_null(^"Strobe") as MeshInstance3D
	if lamp == null:
		return
	var skin := lamp.material_override as StandardMaterial3D
	if skin == null:
		return
	skin.emission_energy_multiplier = STROBE_GLOW if on and fmod(beat, 0.36) < 0.18 else (1.4 if on else 0.4)
	lamp.visible = true


static func open_vault(root: Node3D, open: bool) -> void:
	if root == null:
		return
	var door := root.get_node_or_null(^"Door") as MeshInstance3D
	if door:
		door.position.x = 1.15 if open else 0.0
		door.visible = not open


static func led_energy(root: Node3D) -> float:
	if root == null:
		return LED_GLOW
	var mast := root.get_node_or_null(^"Leds/Mast") as MeshInstance3D
	if mast and mast.material_override is StandardMaterial3D:
		return (mast.material_override as StandardMaterial3D).emission_energy_multiplier
	return LED_GLOW


static func crate_energy(root: Node3D) -> float:
	if root == null:
		return CRATE_GLOW
	var lamp := root.get_node_or_null(^"Lamp") as MeshInstance3D
	if lamp and lamp.material_override is StandardMaterial3D:
		return (lamp.material_override as StandardMaterial3D).emission_energy_multiplier
	return CRATE_GLOW
