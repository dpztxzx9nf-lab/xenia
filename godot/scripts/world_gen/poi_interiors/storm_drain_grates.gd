extends Node3D
## Street-level iron storm-drain grates and concrete culvert mouths.
##
## Each one is a real solid: the grate sits in the paving, the culvert is a short
## walkable mouth. [E] rattles or inspects it. Wave 8 can open the tunnels behind
## these without replacing fake scenery.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/poi_interiors/poi_interior_sites.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")
const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Sounds := preload("res://scripts/world_gen/no_fake_props/break_sounds.gd")

const REACH := 2.0
const IRON := Color("4a525c")
const IRON_DARK := Color("2c3238")

var grates: Array[StaticBody3D] = []
var culverts: Array[StaticBody3D] = []

var _paint: StandardMaterial3D
var _voice: AudioStreamPlayer3D


func build(lod: Lod) -> void:
	name = "StormDrains"
	_paint = Kit.painted()
	_paint.roughness = 0.5
	_paint.metallic = 0.35
	for row in Sites.GRATES:
		var grate := _make_grate(row)
		add_child(grate)
		grates.append(grate)
		if lod:
			lod.watch_drain(grate)
	for row in Sites.CULVERTS:
		var mouth := _make_culvert(row)
		add_child(mouth)
		culverts.append(mouth)
		if lod:
			lod.watch_drain(mouth)
	if not WorldSfx.silent:
		Sounds.cue("knock")
		_voice = AudioStreamPlayer3D.new()
		_voice.bus = WorldSfx.effects_bus()
		_voice.max_distance = 28.0
		_voice.unit_size = 6.0
		add_child(_voice)


func all() -> Array[StaticBody3D]:
	var found: Array[StaticBody3D] = []
	found.append_array(grates)
	found.append_array(culverts)
	return found


func nearest(at: Vector3) -> StaticBody3D:
	var best: StaticBody3D = null
	var best_gap := REACH
	for body in all():
		var gap := Vector2(body.global_position.x - at.x, body.global_position.z - at.z).length()
		if gap < best_gap and absf(body.global_position.y - at.y) < 2.2:
			best_gap = gap
			best = body
	return best


func words_for(body: StaticBody3D) -> String:
	return "Inspect Culvert" if body.get_meta(&"kind", &"") == &"culvert" else "Rattle Grate"


func use(body: StaticBody3D) -> void:
	body.set_meta(&"inspected", true)
	body.set_meta(&"rattles", int(body.get_meta(&"rattles", 0)) + 1)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, body.global_position, 14.0, body)
	if _voice and not WorldSfx.silent:
		_voice.stream = Sounds.cue("knock")
		_voice.global_position = body.global_position
		_voice.play()
	var lid := body.get_node_or_null("Lid") as Node3D
	if lid:
		var swing := create_tween()
		swing.tween_property(lid, "rotation:z", 0.08, 0.06)
		swing.tween_property(lid, "rotation:z", -0.06, 0.08)
		swing.tween_property(lid, "rotation:z", 0.0, 0.08)


func _make_grate(row: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "StormGrate"
	body.set_meta(&"kind", &"grate")
	body.set_meta(&"pad", row[0])
	body.set_meta(&"inspected", false)
	body.set_meta(&"surface", "metal")
	body.collision_layer = 1
	var at: Vector3 = Places.stand([row[0], row[1], row[2]])
	body.position = at
	body.rotation.y = deg_to_rad(row[3])
	_box(body, Vector3(0, 0.03, 0), Vector3(1.15, 0.06, 0.72), P.CONCRETE_DARK, false)
	var lid := Node3D.new()
	lid.name = "Lid"
	body.add_child(lid)
	_box(lid, Vector3(0, 0.07, 0), Vector3(1.02, 0.05, 0.6), IRON, true)
	for i in 5:
		_box(lid, Vector3(-0.36 + i * 0.18, 0.1, 0), Vector3(0.05, 0.03, 0.52), IRON_DARK, true)
	_shape(body, Vector3(0, 0.06, 0), Vector3(1.15, 0.12, 0.72))
	return body


func _make_culvert(row: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "CulvertMouth"
	body.set_meta(&"kind", &"culvert")
	body.set_meta(&"pad", row[0])
	body.set_meta(&"inspected", false)
	body.set_meta(&"surface", "stone")
	body.collision_layer = 1
	var at: Vector3 = Places.stand([row[0], row[1], row[2]])
	body.position = at
	body.rotation.y = deg_to_rad(row[3])
	# Floor, cheeks and a lintel leave a walkable mouth facing +z.
	_box(body, Vector3(0, 0.06, -0.7), Vector3(2.6, 0.12, 3.2), P.CONCRETE, false)
	_box(body, Vector3(-1.2, 1.05, -0.7), Vector3(0.22, 2.1, 3.2), P.CONCRETE_DARK, false)
	_box(body, Vector3(1.2, 1.05, -0.7), Vector3(0.22, 2.1, 3.2), P.CONCRETE_DARK, false)
	_box(body, Vector3(0, 2.16, -0.7), Vector3(2.6, 0.22, 3.2), P.CONCRETE, false)
	_box(body, Vector3(0, 1.05, -2.2), Vector3(2.2, 2.1, 0.18), P.CHARCOAL, false)
	_shape(body, Vector3(0, 0.06, -0.7), Vector3(2.6, 0.12, 3.2))
	_shape(body, Vector3(-1.2, 1.05, -0.7), Vector3(0.22, 2.1, 3.2))
	_shape(body, Vector3(1.2, 1.05, -0.7), Vector3(0.22, 2.1, 3.2))
	_shape(body, Vector3(0, 2.16, -0.7), Vector3(2.6, 0.22, 3.2))
	_shape(body, Vector3(0, 1.05, -2.2), Vector3(2.2, 2.1, 0.18))
	return body


func _box(into: Node3D, at: Vector3, size: Vector3, tint: Color, detail: bool) -> void:
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	mesh.mesh = cube
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint
	coat.roughness = 0.55 if detail else 0.86
	coat.metallic = 0.4 if detail else 0.0
	mesh.material_override = coat
	mesh.position = at
	mesh.set_meta(&"lod", &"detail" if detail else &"shell")
	into.add_child(mesh)


func _shape(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	holder.shape = box
	holder.position = at
	body.add_child(holder)
