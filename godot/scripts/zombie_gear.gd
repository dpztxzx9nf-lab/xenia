extends RefCounted
## Protective gear some zombies still wear. Each piece is skinned to the same bones as the
## body, was tailored to one of the sculpted people, and is hit-tested with the triangles
## that are drawn, so what looks covered is covered. See tools/make_zombie_gear.py.

const Surface := preload("res://scripts/zombie_shot_surface.gd")
const GEAR_SHADER := preload("res://shaders/zombie_gear.gdshader")
const VISOR_SHADER := preload("res://shaders/zombie_visor.gdshader")
const FOLDER := "res://mockup_assets/zombies/gear/"

# HIVIS and RANGER are only clothes: shots pass through them to the body underneath.
enum Outfit { NONE, POLICE, RIOT, FIRE, HIVIS, RANGER }
enum Part { VEST, HELMET }
enum Stage { WHOLE, CRACKED, GONE }

# How much gets through each piece, and how much it takes before it comes off. A plain
# walker can take 3.0 and a rifle round deals about 1.0.
const THROUGH := {
	Outfit.POLICE: [0.30, 1.0], Outfit.RIOT: [0.22, 0.20], Outfit.FIRE: [0.50, 0.40],
}
const HOLDS := {
	Outfit.POLICE: [3.8, 0.0], Outfit.RIOT: [4.7, 2.8], Outfit.FIRE: [3.6, 2.4],
}
# Vests stop bullets better than they stop a bat or a blast.
const BLUNT_THROUGH := 0.70
const BLAST_THROUGH := 0.60
const LOOKS := {Outfit.POLICE: ["office", "shambler"], Outfit.RIOT: ["runner"], Outfit.FIRE: ["shambler"]}
const CLOTHES := {Outfit.HIVIS: ["shambler", "jogger"], Outfit.RANGER: ["office", "woman"]}
const TITLES := {
	Outfit.POLICE: "police", Outfit.RIOT: "riot", Outfit.FIRE: "fire",
	Outfit.HIVIS: "hivis", Outfit.RANGER: "ranger",
}
const PIECES := {
	"police_office_vest": preload("res://mockup_assets/zombies/gear/police_office_vest.scn"),
	"police_shambler_vest": preload("res://mockup_assets/zombies/gear/police_shambler_vest.scn"),
	"riot_runner_vest": preload("res://mockup_assets/zombies/gear/riot_runner_vest.scn"),
	"riot_runner_helmet": preload("res://mockup_assets/zombies/gear/riot_runner_helmet.scn"),
	"riot_runner_visor": preload("res://mockup_assets/zombies/gear/riot_runner_visor.scn"),
	"fire_shambler_vest": preload("res://mockup_assets/zombies/gear/fire_shambler_vest.scn"),
	"fire_shambler_helmet": preload("res://mockup_assets/zombies/gear/fire_shambler_helmet.scn"),
	"hivis_shambler_vest": preload("res://mockup_assets/zombies/gear/hivis_shambler_vest.scn"),
	"hivis_jogger_vest": preload("res://mockup_assets/zombies/gear/hivis_jogger_vest.scn"),
	"ranger_office_vest": preload("res://mockup_assets/zombies/gear/ranger_office_vest.scn"),
	"ranger_office_helmet": preload("res://mockup_assets/zombies/gear/ranger_office_helmet.scn"),
	"ranger_woman_vest": preload("res://mockup_assets/zombies/gear/ranger_woman_vest.scn"),
	"ranger_woman_helmet": preload("res://mockup_assets/zombies/gear/ranger_woman_helmet.scn"),
}
const MAPS := {
	"police": [preload("res://mockup_assets/zombies/gear/police_paint.webp"), preload("res://mockup_assets/zombies/gear/police_relief.webp")],
	"riot": [preload("res://mockup_assets/zombies/gear/riot_paint.webp"), preload("res://mockup_assets/zombies/gear/riot_relief.webp")],
	"fire": [preload("res://mockup_assets/zombies/gear/fire_paint.webp"), preload("res://mockup_assets/zombies/gear/fire_relief.webp")],
	"hivis": [preload("res://mockup_assets/zombies/gear/hivis_paint.webp"), preload("res://mockup_assets/zombies/gear/hivis_relief.webp")],
	"ranger": [preload("res://mockup_assets/zombies/gear/ranger_paint.webp"), preload("res://mockup_assets/zombies/gear/ranger_relief.webp")],
	"visor": [preload("res://mockup_assets/zombies/gear/visor_paint.webp")],
}
# What they wore underneath, as tints of the clothes the body already has.
const UNDER := {
	Outfit.POLICE: {"coat_tint": Vector3(0.36, 0.40, 0.50), "pants_tint": Vector3(0.40, 0.42, 0.50)},
	Outfit.RIOT: {"coat_tint": Vector3(0.62, 0.64, 0.68), "pants_tint": Vector3(0.62, 0.64, 0.68)},
	Outfit.FIRE: {"pants_tint": Vector3(0.55, 0.50, 0.42)},
	Outfit.HIVIS: {},
	Outfit.RANGER: {"coat_tint": Vector3(1.06, 0.98, 0.80), "pants_tint": Vector3(1.16, 0.96, 0.68)},
}
const SHREDS := {Outfit.POLICE: Color("1D2128"), Outfit.RIOT: Color("1B1D20"), Outfit.FIRE: Color("4E412B")}
const DEBRIS_TIME := 7.0

static var _materials := {}

var outfit := Outfit.NONE
var worn: Array[MeshInstance3D] = [null, null]
var _visor: MeshInstance3D
var _surfaces: Array = [null, null]
var _skeleton: Skeleton3D
var _camera_fade := false


## Which outfit an armored zombie wears. Like its body, it follows from the shared number.
static func outfit_for(number: int) -> int:
	return [Outfit.POLICE, Outfit.FIRE, Outfit.RIOT, Outfit.POLICE][posmod(hash(number * 4421 + 29), 4)]


## The body under it, by its file name. Two officers in a row need not be the same person.
static func wearer(number: int) -> String:
	var people: Array = LOOKS[outfit_for(number)]
	return people[posmod(number, people.size())]


## The same for howlers, who worked outdoors: road crews and park rangers.
static func clothes_for(number: int) -> int:
	return [Outfit.HIVIS, Outfit.RANGER][posmod(number, 2)]


static func clothed(number: int) -> String:
	var people: Array = CLOTHES[clothes_for(number)]
	return people[posmod(number / 2, people.size())]


func put_on(which: int, person: String, skeleton: Skeleton3D, camera_fade: bool) -> void:
	outfit = which as Outfit
	_skeleton = skeleton
	_camera_fade = camera_fade
	var title: String = TITLES[which]
	for part: String in ["vest", "helmet", "visor"]:
		var key := "%s_%s_%s" % [title, person, part]
		if not PIECES.has(key):
			continue
		var piece := (PIECES[key] as PackedScene).instantiate() as MeshInstance3D
		piece.name = part.capitalize()
		skeleton.add_child(piece)
		piece.material_override = _material(title if part != "visor" else "visor", camera_fade)
		if part == "visor":
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_visor = piece
			continue
		var slot := Part.VEST if part == "vest" else Part.HELMET
		worn[slot] = piece
		if CLOTHES.has(which):
			continue
		_surfaces[slot] = Surface.new()
		_surfaces[slot].setup(piece, skeleton)


func has(part: int) -> bool:
	return worn[part] != null and worn[part].visible


## The nearest piece a shot along this line meets: {"position", "part"}, or empty.
func intersect(from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	for part in 2:
		if not has(part) or _surfaces[part] == null:
			continue
		var hit: Dictionary = _surfaces[part].intersect(from, to)
		if not hit.is_empty():
			to = hit["position"]
			best = {"position": to, "part": part}
	return best


func set_flash(value: float) -> void:
	for piece in worn:
		if piece and piece.visible:
			piece.set_instance_shader_parameter("flash", value)


func show_stage(part: int, stage: int) -> void:
	var piece := worn[part]
	if piece == null:
		return
	piece.visible = stage < Stage.GONE
	piece.set_instance_shader_parameter("damage", 0.66 if stage == Stage.CRACKED else 0.0)
	if part == Part.HELMET and _visor:
		_visor.visible = piece.visible


## Throw the piece off the body. Call before it is hidden.
func shed(host: Node, part: int, away: Vector3) -> void:
	if host == null or worn[part] == null or DisplayServer.get_name() == "headless":
		return
	var tint: Color = SHREDS[outfit]
	var spot := _bone_place("Head" if part == Part.HELMET else "spine_03")
	if part == Part.HELMET:
		# The helmet is rigid, so the real one can roll away.
		var piece := worn[part]
		var at := -1
		for i in piece.skin.get_bind_count():
			if piece.skin.get_bind_name(i) == "Head":
				at = i
		var place := spot * piece.skin.get_bind_pose(at)
		var middle := piece.mesh.get_aabb().get_center()
		var bodies: Array[MeshInstance3D] = [piece]
		if _visor:
			bodies.append(_visor)
		var shape := SphereShape3D.new()
		shape.radius = 0.11
		var loose := _loose(host, shape, Transform3D(place.basis.orthonormalized(), place * middle), away * 1.6 + Vector3.UP * 2.6)
		for source in bodies:
			var copy := MeshInstance3D.new()
			copy.mesh = source.mesh
			copy.material_override = source.material_override
			copy.position = -middle
			loose.add_child(copy)
			copy.set_instance_shader_parameter("damage", 0.66)
		return
	for i in (6 if outfit == Outfit.FIRE else 4):
		_scrap(host, spot.origin, Vector3(randf_range(0.07, 0.15), 0.008, randf_range(0.08, 0.18)), Boot.matte(tint.lightened(randf() * 0.10)), away)
	if outfit != Outfit.FIRE:
		# The plates inside: pale ceramic, front and back.
		for i in 2:
			_scrap(host, spot.origin, Vector3(0.21, 0.018, 0.26), Boot.matte(Color("5C584D").darkened(randf() * 0.2)), away)


func _bone_place(bone: String) -> Transform3D:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(bone))


static func _scrap(host: Node, at: Vector3, size: Vector3, look: Material, away: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size.max(Vector3.ONE * 0.03)
	var turn := Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
	var fling := away * randf_range(0.4, 1.8) + Vector3(randf_range(-1, 1), randf_range(0.6, 2.2), randf_range(-1, 1))
	var loose := _loose(host, shape, Transform3D(turn, at + Vector3(randf_range(-0.15, 0.15), randf_range(-0.15, 0.1), randf_range(-0.15, 0.15))), fling)
	var piece := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	piece.mesh = box
	piece.material_override = look
	loose.add_child(piece)


static func _loose(host: Node, shape: Shape3D, place: Transform3D, fling: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 1.2
	body.angular_damp = 1.6
	body.linear_damp = 0.2
	var hull := CollisionShape3D.new()
	hull.shape = shape
	body.add_child(hull)
	host.add_child(body)
	body.global_transform = place
	body.linear_velocity = fling
	body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	body.get_tree().create_timer(DEBRIS_TIME).timeout.connect(body.queue_free)
	return body


static func _material(title: String, camera_fade: bool) -> ShaderMaterial:
	var key := [title, camera_fade]
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = VISOR_SHADER if title == "visor" else GEAR_SHADER
		made.set_shader_parameter("camera_fade", camera_fade)
		made.set_shader_parameter("paint_map", MAPS[title][0])
		if title != "visor":
			made.set_shader_parameter("relief_map", MAPS[title][1])
		_materials[key] = made
	return _materials[key]
