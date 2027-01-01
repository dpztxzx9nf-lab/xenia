extends RefCounted
## Raid breach terminal, lock strobe, vault door and reward cache.
## Shapes come from machine_shapes.gd. Beacon, lock and crate glow sit above AgX.

const WorldTag := preload("res://scripts/hud/world_tag.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")
const Shapes := preload("res://scripts/world_gen/props/machine_shapes.gd")

const STEEL := Color("8A939C")
const CREAM := Color("E9E4D6")
const IDLE := Color("3DCF7A")
const LIVE := Color("FFB03A")
const ALERT := Color("FF5A4A")
const LOCK := Color("5CE1FF")
const LAMP := Color("3DDC97")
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
	root.add_child(Shapes.raid_set())
	solid(root, Vector3(0, 0.55, 0.08), Vector3(0.78, 1.1, 0.54))
	solid(root, Vector3(0.52, 2.1, -0.28), Vector3(0.16, 4.2, 0.16))
	var leds := Node3D.new()
	leds.name = "Leds"
	root.add_child(leds)
	ball(leds, Vector3(-0.18, 1.245, 0.28), 0.035, IDLE, true).name = "Idle"
	ball(leds, Vector3(0.0, 1.245, 0.28), 0.035, LIVE, true).name = "Live"
	ball(leds, Vector3(0.18, 1.245, 0.28), 0.035, ALERT, true).name = "Alert"
	ball(leds, Vector3(0.52, 4.38, -0.28), 0.06, LIVE, true, STROBE_GLOW).name = "Mast"
	tag(root, Vector3(0, 1.72, 0.1), "RAID", IDLE).name = "Tag"
	set_breach(root, "idle")
	return root


## Vault lock terminal. The strobe lamp is the AgX tell while the hold runs.
static func lock() -> Node3D:
	var root := Node3D.new()
	root.name = "Lock"
	root.add_child(Shapes.raid_lock())
	solid(root, Vector3(0, 0.7, 0), Vector3(0.9, 1.2, 0.48))
	ball(root, Vector3(0, 1.47, 0.12), 0.07, LOCK, true, STROBE_GLOW).name = "Strobe"
	tag(root, Vector3(0, 1.82, 0.08), "LOCK", LOCK).name = "Tag"
	return root


## Armory vault. The door slides once the lock finishes.
static func vault() -> Node3D:
	var root := Node3D.new()
	root.name = "Vault"
	root.add_child(Shapes.raid_vault())
	var door := Shapes.raid_vault_door()
	door.name = "Door"
	door.position = Vector3(0, 1.15, 0.82)
	root.add_child(door)
	box(root, Vector3(1.0, 1.6, 0.83), Vector3(0.09, 0.09, 0.04), LIVE, true)
	solid(root, Vector3(0, 1.15, 0), Vector3(2.4, 2.3, 1.6))
	tag(root, Vector3(0, 2.5, 0.2), "VAULT", CREAM).name = "Tag"
	return root


const LID_AT := Vector3(0, 0.58, 0)


## Physical high-tier reward cache.
static func cache() -> Node3D:
	var root := Node3D.new()
	root.name = "Cache"
	root.add_child(Shapes.raid_cache())
	var lid := Shapes.raid_cache_lid()
	lid.name = "Lid"
	lid.position = LID_AT
	root.add_child(lid)
	box(root, Vector3(0, 0.42, 0.405), Vector3(0.15, 0.09, 0.015), LAMP, true, CRATE_GLOW).name = "Lamp"
	solid(root, Vector3(0, 0.3, 0), Vector3(1.15, 0.6, 0.78))
	tag(root, Vector3(0, 1.05, 0), "CACHE", LAMP).name = "Tag"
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
