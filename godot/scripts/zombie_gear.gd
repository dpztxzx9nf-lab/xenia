extends RefCounted
## Protective gear some zombies still wear. Each piece is skinned to the same bones as the
## body, was tailored to one of the sculpted people, and is hit-tested with the triangles
## that are drawn, so what looks covered is covered. See tools/make_zombie_gear.py.

const Surface := preload("res://scripts/zombie_shot_surface.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const GEAR_SHADER := preload("res://shaders/zombie_gear.gdshader")
const VISOR_SHADER := preload("res://shaders/zombie_visor.gdshader")
const FOLDER := "res://mockup_assets/zombies/gear/"

# HIVIS and RANGER are only clothes: shots pass through them to the body underneath.
enum Outfit { NONE, POLICE, RIOT, FIRE, HIVIS, RANGER }
enum Part { VEST, HELMET }
enum Stage { WHOLE, CRACKED, GONE }

# How much gets through each piece, and how much it takes before it comes off. A plain
# walker can take 3.0 and a rifle round deals about 1.0. A helmet rings and breaks, but
# whoever aims at the head is never robbed of the shot.
const THROUGH := {
	Outfit.POLICE: [0.35, 1.0], Outfit.RIOT: [0.30, 1.0], Outfit.FIRE: [0.40, 1.0],
}
const HOLDS := {
	Outfit.POLICE: [3.8, 0.0], Outfit.RIOT: [4.7, 2.8], Outfit.FIRE: [3.6, 2.4],
}
# Vests stop bullets better than they stop a bat or a blast.
const BLUNT_THROUGH := 0.70
const BLAST_THROUGH := 0.60
## What no vest stops, by the classes in combat_fx.gd: long rifles and shotguns.
const PIERCING: Array[String] = ["marksman", "shotgun"]
## Work clothes have been out in the weather for as long as whoever wears them.
const WEATHERED := {Outfit.HIVIS: 1.12, Outfit.RANGER: 0.42, Outfit.FIRE: 0.62}
const DAYPACKS: Array[Color] = [Color("31332D"), Color("302D27"), Color("382F29"), Color("2D2D2F")]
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
	Outfit.RANGER: {"coat_tint": Vector3(0.90, 0.84, 0.72), "pants_tint": Vector3(0.70, 0.64, 0.54)},
}
const SHREDS := {Outfit.POLICE: Color("1D2128"), Outfit.RIOT: Color("1B1D20"), Outfit.FIRE: Color("4E412B")}
const DEBRIS_TIME := 7.0
## The everyday things each variant still has on, by who wears them. They are cut from the body's
## own surface and share its skin, so they bend with it. All of one person's pieces are one mesh.
const EVERYDAY := {
	Variants.ARMORED: {"shambler": ["kneepads"], "office": ["kneepads", "boots"], "runner": ["kneepads", "boots"]},
	Variants.CRAWLER: {"shambler": ["work_vest"], "office": ["work_vest", "one_boot"], "woman": ["work_vest", "one_boot"], "jogger": ["work_vest", "one_boot"],
			"pensioner": ["work_vest"],
			"student": ["work_vest"],
			"mother": ["work_vest"],
			"clerk": ["work_vest"],
			"camper": ["work_vest"],
			"drifter": ["work_vest"],
			"mechanic": ["one_boot"],
			"hunter": ["one_boot"],
	},
	Variants.LURKER: {"shambler": ["shawl", "collar"], "office": ["shawl", "collar", "boots"], "woman": ["shawl", "collar", "boots"], "jogger": ["shawl", "boots"],
			"pensioner": ["shawl"],
			"mechanic": ["shawl"],
			"student": ["shawl"],
			"hunter": ["shawl"],
			"mother": ["shawl"],
			"clerk": ["shawl"],
			"camper": ["shawl"],
			"drifter": ["shawl"],
	},
	Variants.HOWLER: {"shambler": ["thigh_pouch"], "office": ["thigh_pouch", "boots"], "woman": ["thigh_pouch", "boots"], "jogger": ["thigh_pouch", "boots"]},
	Variants.FLANKER: {"jogger": ["satchel"], "runner": ["satchel"]},
	Variants.FRESH: {"office": ["collar"], "woman": ["collar"], "jogger": ["belt"], "runner": ["belt"],
			"pensioner": ["collar"],
			"mechanic": ["collar"],
			"student": ["belt"],
			"hunter": ["belt"],
			"mother": ["belt"],
			"clerk": ["collar"],
			"camper": ["belt"],
			"drifter": ["collar"],
	},
}
const EVERYDAY_SEEN := 45.0  # Meters. Beyond that the body alone looks the same.
const LEATHER := Color("30261E")
const RUBBER := Color("171615")
const CANVAS := Color("37342A")
const BLANKET := Color("332E29")
const WEBBING := Color("25231F")
const DENIM := Color("2A2D32")
const STRAP_AT := 0.105  # How far each strap of a day pack is from the middle.

static var _materials := {}
static var _daypacks := {}
static var _cuts := {}  # look -> {"task": id, "made": {variant: arrays, later the mesh}, "waiting": [...]}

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
		if part != "visor":
			piece.set_instance_shader_parameter("grime", WEATHERED.get(which, 0.0))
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


## Whether one of the freshly turned still has the bag they fled with. Two in three do.
static func carries_pack(number: int) -> bool:
	return posmod(hash(number * 3307 + 11), 3) > 0


## A small day pack on the back, with its straps over the shoulders. It is luggage and stops
## nothing, so shots are still judged by the body alone.
static func strap_pack(skeleton: Skeleton3D, number: int, camera_fade: bool) -> void:
	var at := skeleton.find_bone("spine_03")
	var mount := BoneAttachment3D.new()
	mount.name = "Daypack"
	mount.bone_name = "spine_03"
	skeleton.add_child(mount)
	var rest := skeleton.get_bone_global_rest(at)
	var bag := MeshInstance3D.new()
	bag.mesh = _daypack_mesh(skeleton.get_node("Body").mesh, rest.origin, DAYPACKS[posmod(number, DAYPACKS.size())])
	bag.material_override = _daypack_paint(camera_fade)
	# Built upright around the bone, in the directions of the skeleton.
	bag.transform = Transform3D(rest.basis.inverse(), Vector3.ZERO)
	mount.add_child(bag)


static func _daypack_paint(camera_fade: bool) -> StandardMaterial3D:
	if not _daypacks.has(camera_fade):
		var paint := Kit.painted()
		if camera_fade:
			paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
			paint.distance_fade_min_distance = 0.26
			paint.distance_fade_max_distance = 0.96
		_daypacks[camera_fade] = paint
	return _daypacks[camera_fade]


# Made to measure: the straps follow the coat of this body, and the bag rests on its back.
# `chest` is where the bone sits, and everything is measured from there.
static func _daypack_mesh(body: Mesh, chest: Vector3, cloth: Color) -> Mesh:
	var key := [body, cloth]
	if _daypacks.has(key):
		return _daypacks[key]
	if not _daypacks.has(body):
		_daypacks[body] = _measure(body.generate_triangle_mesh(), chest)
	var strap := cloth.darkened(0.35)
	var kit := Kit.new()
	kit.ground_shade = false
	kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, _daypacks[body]["back"]))
	Tailor._sack(kit, Vector3(0, -0.030, -0.062), Vector3(0.29, 0.34, 0.17), cloth, Basis.IDENTITY)
	Tailor._sack(kit, Vector3(0, 0.100, -0.068), Vector3(0.265, 0.11, 0.185), cloth.darkened(0.14), Basis(Vector3.RIGHT, -0.12))
	Tailor._sack(kit, Vector3(0, -0.085, -0.142), Vector3(0.21, 0.15, 0.07), cloth.darkened(0.14), Basis.IDENTITY)
	kit.box(Vector3(0, -0.025, -0.176), Vector3(0.17, 0.012, 0.006), strap, Basis.IDENTITY, 0.0)
	for x: float in [-0.075, 0.075]:
		kit.box(Vector3(x, 0.040, -0.150), Vector3(0.020, 0.12, 0.012), strap, Basis(Vector3.RIGHT, 0.06), 0.0)
	# A blanket rolled up and strapped on top, and a bottle in the side pocket.
	var roll := Color("38342D")
	kit.tube(Vector3(-0.19, 0.196, -0.085), Vector3(0.19, 0.196, -0.085), 0.048, roll, 12)
	for x: float in [-0.10, 0.10]:
		kit.tube(Vector3(x - 0.012, 0.196, -0.085), Vector3(x + 0.012, 0.196, -0.085), 0.052, strap, 12)
	kit.tube(Vector3(0.150, -0.115, -0.055), Vector3(0.150, 0.030, -0.055), 0.030, Color("33393A"), 10)
	kit.tube(Vector3(0.150, 0.030, -0.055), Vector3(0.150, 0.055, -0.055), 0.014, RUBBER, 8)
	kit.frame = Transform3D.IDENTITY
	for loop: Array in _daypacks[body]["straps"]:
		for i in loop.size() - 1:
			var a: Vector3 = loop[i][0]
			var b: Vector3 = loop[i + 1][0]
			var along := (b - a).normalized()
			var out: Vector3 = (loop[i][1] + loop[i + 1][1]).slide(along).normalized()
			kit.box((a + b) * 0.5, Vector3(0.042, a.distance_to(b) + 0.014, 0.014), strap, Basis(along.cross(out), along, out), 0.0)
	var holder := Node3D.new()
	_daypacks[key] = kit.commit(holder, null)["main"].mesh
	holder.free()
	return _daypacks[key]


# Where the back is, and the way of each strap over the shoulder, down the chest and back under
# the arm, as places on the coat and which way is out from there.
static func _measure(coat: TriangleMesh, chest: Vector3) -> Dictionary:
	var back := 0.0
	for y: float in [-0.18, -0.10, 0.0, 0.10]:
		var hit := coat.intersect_segment(chest + Vector3(0, y, -0.5), chest + Vector3(0, y, 0.0))
		if not hit.is_empty():
			back = minf(back, hit["position"].z - chest.z)
	var straps := []
	for side: float in [-1.0, 1.0]:
		var rays: Array[Array] = []
		for turn: float in [165, 140, 115, 90, 65, 40, 15, -10, -30]:  # From behind, over the top, to the front.
			rays.append([Vector3(side * STRAP_AT, 0.04, 0.05), Vector3(0, sin(deg_to_rad(turn)), cos(deg_to_rad(turn))), 0.34])
		for turn: float in [25, 50, 75, 100, 125, 150]:  # And round the ribs.
			rays.append([Vector3(side * 0.03, -0.12, 0.05), Vector3(side * sin(deg_to_rad(turn)), 0, cos(deg_to_rad(turn))), 0.24])
		var loop := []
		for ray: Array in rays:
			var middle: Vector3 = chest + ray[0]
			var hit := coat.intersect_segment(middle + ray[1] * ray[2], middle)
			if not hit.is_empty():
				loop.append([hit["position"] - chest + ray[1] * 0.006, ray[1]])
		straps.append(loop)
	return {"back": back, "straps": straps}


## Start cutting whatever this person may be seen in, in the background and once for all.
static func tailor(look: int, part: MeshInstance3D, skeleton: Skeleton3D) -> void:
	if _cuts.has(look):
		return
	var person := _person(look)
	var orders := {}
	for sort: int in EVERYDAY:
		if EVERYDAY[sort].has(person):
			orders[sort] = EVERYDAY[sort][person]
	var cut := {"made": {}, "task": -1, "waiting": []}
	_cuts[look] = cut
	if orders.is_empty():
		return
	if Kit._bevel_signs.is_empty():
		Kit._make_template()  # Not from two threads at once.
	var bench := Tailor.new(part, skeleton)
	cut["task"] = WorkerThreadPool.add_task(func() -> void:
		for sort: int in orders:
			cut["made"][sort] = bench.make(orders[sort], look * 31 + sort)
		_hand_out.call_deferred(look), false, "Zombie clothes")


## The game closes: a job that nobody waited for would keep it from doing so.
static func finish() -> void:
	for cut: Dictionary in _cuts.values():
		if cut["task"] >= 0:
			WorkerThreadPool.wait_for_task_completion(cut["task"])
			cut["task"] = -1


# The clothes of this person are cut. Whoever came in before that gets theirs now.
static func _hand_out(look: int) -> void:
	var cut: Dictionary = _cuts[look]
	if cut["task"] >= 0:
		WorkerThreadPool.wait_for_task_completion(cut["task"])
		cut["task"] = -1
	for order: Array in cut["waiting"]:
		if is_instance_valid(order[0]):
			(order[0] as MeshInstance3D).mesh = _cloth(cut, order[1])
	cut["waiting"].clear()


static func _cloth(cut: Dictionary, sort: int) -> Mesh:
	var made: Variant = cut["made"][sort]
	if made is Array:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		cut["made"][sort] = mesh
		return mesh
	return made


static func _person(look: int) -> String:
	return ["shambler", "runner", "brute", "boss", "woman", "office", "jogger",
			"pensioner", "mechanic", "student", "hunter", "mother", "clerk", "camper", "drifter"][look]


## Put on what this variant has left of an ordinary life. It stops nothing: shots are judged by the
## body and its armor alone. The first of each person to come in gets it a moment later, once it is
## cut, so nothing ever waits for it.
static func wear_and_tear(skeleton: Skeleton3D, look: int, sort: int, camera_fade: bool) -> MeshInstance3D:
	var body := skeleton.get_node("Body") as MeshInstance3D
	tailor(look, body, skeleton)
	if not EVERYDAY.get(sort, {}).has(_person(look)):
		return null
	var cut: Dictionary = _cuts[look]
	var worn_out := MeshInstance3D.new()
	worn_out.name = "Everyday"
	if cut["task"] == -1:
		worn_out.mesh = _cloth(cut, sort)
	else:
		cut["waiting"].append([worn_out, sort])
	worn_out.skin = body.skin
	worn_out.material_override = _daypack_paint(camera_fade)
	# The body's own shadow covers it.
	worn_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	worn_out.visibility_range_end = EVERYDAY_SEEN
	skeleton.add_child(worn_out)
	worn_out.skeleton = worn_out.get_path_to(skeleton)
	return worn_out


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


## Sleeves end where the arms do.
func end_at(ends: Vector4) -> void:
	var vest := worn[Part.VEST]
	if vest:
		vest.set_instance_shader_parameter("ends", ends)
	if _surfaces[Part.VEST]:
		_surfaces[Part.VEST].ends = ends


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


## Cuts clothes to the measure of one sculpted body, away from the main thread. Everything is in
## the space of the skeleton at rest: arms out, +X its left, +Z ahead.
class Tailor extends RefCounted:
	const RIM := 0.004  # How deep the edge of a cloth goes back under itself.

	var points: PackedVector3Array
	var ways := PackedVector3Array()  # Outward, the same on both sides of a seam.
	var bones: PackedInt32Array
	var weights: PackedFloat32Array
	var order: PackedInt32Array
	var marks: PackedByteArray  # How far along each limb a point lies, see bake_zombie_limbs.gd.
	var arms := PackedFloat32Array()  # The share of each point that moves with an arm...
	var loose := PackedFloat32Array()  # ...and with the head or long hair.
	var at := {}  # bone -> where it is
	var slot := {}  # bone -> its number in the skin
	var grain := FastNoiseLite.new()
	var _normals: PackedVector3Array

	var _v := PackedVector3Array()
	var _n := PackedVector3Array()
	var _c := PackedColorArray()
	var _b := PackedInt32Array()
	var _w := PackedFloat32Array()
	var _i := PackedInt32Array()
	var _m := PackedByteArray()


	func _init(part: MeshInstance3D, skeleton: Skeleton3D) -> void:
		var data := part.mesh.surface_get_arrays(0)
		points = data[Mesh.ARRAY_VERTEX]
		_normals = data[Mesh.ARRAY_NORMAL]
		bones = data[Mesh.ARRAY_BONES]
		weights = data[Mesh.ARRAY_WEIGHTS]
		order = data[Mesh.ARRAY_INDEX]
		marks = data[Mesh.ARRAY_CUSTOM1]
		for i in part.skin.get_bind_count():
			var title := String(part.skin.get_bind_name(i))
			slot[title] = i
			at[title] = skeleton.get_bone_global_rest(skeleton.find_bone(title)).origin
		grain.frequency = 1.0
		grain.fractal_octaves = 2


	func make(pieces: Array, number: int) -> Array:
		if ways.is_empty():
			_study()
		grain.seed = number
		for list: Variant in [_v, _n, _c, _b, _w, _i, _m]:
			list.clear()
		for piece: String in pieces:
			call("_" + piece)
		var made := []
		made.resize(Mesh.ARRAY_MAX)
		made[Mesh.ARRAY_VERTEX] = _v.duplicate()
		made[Mesh.ARRAY_NORMAL] = _n.duplicate()
		made[Mesh.ARRAY_COLOR] = _c.duplicate()
		made[Mesh.ARRAY_BONES] = _b.duplicate()
		made[Mesh.ARRAY_WEIGHTS] = _w.duplicate()
		made[Mesh.ARRAY_INDEX] = _i.duplicate()
		made[Mesh.ARRAY_CUSTOM1] = _m.duplicate()
		return made


	func _study() -> void:
		var arm := {}
		var high := {}
		for title: String in slot:
			if title.begins_with("upperarm") or title.begins_with("lowerarm") or title.begins_with("hand") or title.contains("_0"):
				arm[slot[title]] = not title.begins_with("spine") and not title.begins_with("neck")
			if title in ["Head", "hair", "jaw"]:
				high[slot[title]] = true
		var seams := {}
		for i in points.size():
			seams[points[i]] = seams.get(points[i], Vector3.ZERO) + _normals[i]
			var on_arm := 0.0
			var on_head := 0.0
			for k in 4:
				var bone := bones[i * 4 + k]
				if arm.get(bone, false):
					on_arm += weights[i * 4 + k]
				elif high.has(bone):
					on_head += weights[i * 4 + k]
			arms.append(on_arm)
			loose.append(on_head)
		for i in points.size():
			ways.append((seams[points[i]] as Vector3).normalized())


	# A layer of cloth over the part of the body where `inside` is above 0, which is a distance in
	# meters from its edge. `lift` is how far it stands off and `paint` its color there. Both are
	# given the place and that distance.
	func _shell(low: float, high: float, inside: Callable, lift: Callable, paint: Callable) -> void:
		var depth := PackedFloat32Array()
		depth.resize(points.size())
		for i in points.size():
			var y := points[i].y
			depth[i] = inside.call(points[i], i) if y > low and y < high else -1.0
		var placed := {}
		for t in range(0, order.size(), 3):
			var most := maxf(depth[order[t]], maxf(depth[order[t + 1]], depth[order[t + 2]]))
			if most <= 0.0:
				continue
			var ring := PackedInt32Array()
			var edge := PackedInt32Array()  # Where the cut goes in and out, and the skin under it.
			for k in 3:
				var a := order[t + k]
				var b := order[t + (k + 1) % 3]
				if depth[a] > 0.0:
					if not placed.has(a):
						placed[a] = _lay(points[a], ways[a], a, depth[a], lift, paint)
					ring.append(placed[a])
				if (depth[a] > 0.0) != (depth[b] > 0.0):
					# Always from the same end, so two neighbors cut their shared edge in one place.
					var first := mini(a, b)
					var last := maxi(a, b)
					var share := depth[first] / (depth[first] - depth[last])
					var spot := points[first].lerp(points[last], share)
					var way := ways[first].lerp(ways[last], share).normalized()
					var owner := a if depth[a] > 0.0 else b
					var top := _lay(spot, way, owner, 0.0, lift, paint)
					ring.append(top)
					edge.append(top)
					edge.append(_point(spot - way * RIM, way, _c[top].darkened(0.45), owner))
			for k in range(1, ring.size() - 1):
				for n: int in [ring[0], ring[k], ring[k + 1]]:
					_i.append(n)
			if edge.size() == 4:
				# The thickness of the cloth, seen from either side.
				for n: int in [0, 1, 2, 1, 3, 2, 0, 2, 1, 1, 2, 3]:
					_i.append(edge[n])


	func _lay(spot: Vector3, way: Vector3, like: int, deep: float, lift: Callable, paint: Callable) -> int:
		return _point(spot + way * float(lift.call(spot, deep)), way, paint.call(spot, deep), like)


	func _point(spot: Vector3, way: Vector3, color: Color, like: int) -> int:
		_v.append(spot)
		_n.append(way)
		_c.append(color)
		for k in 4:
			_b.append(bones[like * 4 + k])
			_w.append(weights[like * 4 + k])
			_m.append(marks[like * 4 + k])
		return _v.size() - 1


	func _held(spot: Vector3, way: Vector3, color: Color, first: String, second := "", share := 0.0) -> int:
		_v.append(spot)
		_n.append(way)
		_c.append(color)
		_b.append_array(PackedInt32Array([slot[first], slot[second] if second else 0, 0, 0]))
		_w.append_array(PackedFloat32Array([1.0 - share, share, 0.0, 0.0]))
		_m.append_array(PackedByteArray([0, 0, 0, 0]))
		return _v.size() - 1


	# What a kit has drawn, fixed to one bone.
	func _pin(kit: Kit, bone: String) -> void:
		for batch: String in kit._verts:
			for i in kit._verts[batch].size():
				_i.append(_held(kit._verts[batch][i], kit._normals[batch][i], _worn(kit._colors[batch][i], kit._verts[batch][i]), bone))


	func _kit() -> Kit:
		var kit := Kit.new()
		kit.ground_shade = false
		return kit


	# Faded and dirty in patches, finer than the folds.
	func _worn(color: Color, spot: Vector3) -> Color:
		var wide := grain.get_noise_3dv(spot * 9.0)
		var fine := grain.get_noise_3dv(spot * 46.0)
		var worn_by := wide * 0.6 + fine * 0.4
		var made := color.lightened(minf(worn_by * 0.10, 0.10)) if worn_by > 0.0 else color.darkened(minf(-worn_by * 0.55, 0.4))
		return made.lerp(Color("2A241D"), clampf(0.30 - spot.y * 0.8, 0.0, 0.30))


	# A frayed edge: up to this many meters in or out.
	func _frayed(spot: Vector3, by: float) -> float:
		return grain.get_noise_3dv(spot * 17.0) * by + grain.get_noise_3dv(spot * 55.0) * by * 0.5


	# How far the coat reaches from `middle` along `out`, near that line.
	func _reach(middle: Vector3, out: Vector3, slack := 0.03) -> float:
		var most := 0.0
		for i in points.size():
			var gap := points[i] - middle
			var far := gap.dot(out)
			if far > most and arms[i] < 0.3 and loose[i] < 0.3 and (gap - out * far).length_squared() < slack * slack:
				most = far
		return most


	func _boots() -> void:
		_boot(0.0)


	# The other one was lost along the way.
	func _one_boot() -> void:
		_boot(1.0)


	func _boot(only: float) -> void:
		var top := lerpf(at["foot_l"].y, at["calf_l"].y, 0.27)
		var heel: Vector3 = at["foot_l"]
		var toe: Vector3 = at["ball_l"]
		_shell(-1.0, top + 0.05, func(p: Vector3, _i: int) -> float:
			if only != 0.0 and p.x * only < 0.0:
				return -1.0
			return top + _frayed(p, 0.010) - p.y,
		func(p: Vector3, deep: float) -> float:
			if p.y < 0.024:
				return 0.007
			# A padded cuff at the top, and a round toe.
			return 0.004 + 0.006 * smoothstep(0.030, 0.012, deep) + 0.002 * smoothstep(toe.z - 0.02, toe.z + 0.04, p.z),
		func(p: Vector3, deep: float) -> Color:
			if p.y < 0.026:
				return RUBBER
			var laced := absf(absf(p.x) - absf(heel.x)) < 0.020 and p.z > heel.z + 0.03 and p.z < toe.z + 0.02 and p.y > 0.06
			if laced:
				return _worn(LEATHER.darkened(0.45) if fposmod(p.y - p.z, 0.022) < 0.012 else LEATHER.lightened(0.22), p)
			return _worn(LEATHER.darkened(0.25 if deep < 0.016 else 0.0), p))


	func _kneepads() -> void:
		for side: String in ["_l", "_r"]:
			var knee: Vector3 = at["calf" + side]
			_shell(knee.y - 0.12, knee.y + 0.12, func(p: Vector3, _i: int) -> float:
				if p.x * knee.x < 0.0:
					return -1.0
				var pad := 0.0
				if p.z > knee.z:
					pad = (1.0 - Vector2((p.x - knee.x) / 0.066, (p.y - knee.y) / 0.088).length()) * 0.066
				var strap := 0.013 - minf(absf(p.y - knee.y - 0.045), absf(p.y - knee.y + 0.045))
				return maxf(pad, strap),
			func(p: Vector3, deep: float) -> float:
				return 0.006 + 0.016 * smoothstep(0.010, 0.030, deep),
			func(p: Vector3, deep: float) -> Color:
				return _worn(RUBBER.lightened(0.05) if deep > 0.012 else WEBBING, p))


	# A canvas work vest that hangs open, torn at the hem and through in places.
	func _work_vest() -> void:
		var hem: float = at["spine_01"].y - 0.07
		var neck: Vector3 = at["neck_01"]
		var shoulder: float = absf(at["upperarm_l"].x)
		_shell(hem - 0.08, neck.y + 0.06, func(p: Vector3, i: int) -> float:
			var edge := minf(p.y - hem - absf(_frayed(p, 0.10)), (0.42 - arms[i]) * 0.10)
			edge = minf(edge, shoulder * 0.98 - absf(p.x))
			edge = minf(edge, Vector2(p.x, p.z - neck.z).length() - 0.078 if p.y > neck.y - 0.09 else 1.0)
			if p.z > neck.z + 0.03:
				edge = minf(edge, absf(p.x) - 0.045 - 0.02 * absf(_frayed(p, 1.0)))
			# Worn through.
			edge = minf(edge, (0.46 - grain.get_noise_3dv(p * 7.0 + Vector3.ONE * 5.0)) * 0.12)
			return edge if loose[i] < 0.3 else -1.0,
		func(p: Vector3, deep: float) -> float:
			return 0.013 + 0.004 * grain.get_noise_3dv(p * 24.0),
		func(p: Vector3, deep: float) -> Color:
			var seam := deep < 0.012 or absf(p.y - (hem + neck.y) * 0.5) < 0.006
			return _worn(CANVAS.darkened(0.40) if seam else CANVAS, p))


	# An old blanket round the shoulders, hanging in rags.
	func _shawl() -> void:
		var chest: Vector3 = at["spine_03"]
		var neck: Vector3 = at["neck_01"]
		var shoulder: Vector3 = at["upperarm_l"]
		var hem := lerpf(neck.y, at["pelvis"].y, 0.66)
		var sleeve := shoulder.x + 0.13
		_shell(hem - 0.05, neck.y + 0.08, func(p: Vector3, i: int) -> float:
			var rag := absf(_frayed(p * 0.7, 0.15))
			var edge := minf(p.y - hem - rag, sleeve - absf(p.x) - rag * 0.6)
			edge = minf(edge, Vector2(p.x, p.z - neck.z).length() - 0.070 if p.y > neck.y - 0.06 else 1.0)
			if p.z > neck.z + 0.02:
				# It gapes at the front, further down more so.
				edge = minf(edge, absf(p.x) - 0.02 - 0.35 * maxf(neck.y - 0.12 - p.y, 0.0))
			return edge if loose[i] < 0.3 else -1.0,
		func(p: Vector3, deep: float) -> float:
			# Folds run down from the shoulders.
			var fold := sin(p.x * 46.0 + grain.get_noise_3dv(p * 4.0) * 2.0)
			return 0.015 + 0.005 * fold * smoothstep(0.0, 0.05, neck.y - p.y),
		func(p: Vector3, deep: float) -> Color:
			var band := fposmod(p.y + 0.3 * absf(p.x), 0.115) < 0.018
			return _worn(BLANKET.darkened(0.45) if deep < 0.008 else (BLANKET.lightened(0.14) if band else BLANKET), p))


	# The collar of a jacket, turned up and torn at the rim. It stands round the neck and leaves the
	# throat open.
	func _collar() -> void:
		const STEPS := 26
		var neck: Vector3 = at["neck_01"]
		var base := neck.y - 0.035
		var middle := Vector3(0.0, base, neck.z + 0.012)
		var far := PackedFloat32Array()
		far.resize(STEPS + 1)
		for i in points.size():
			var gap := points[i] - middle
			if absf(gap.y) > 0.022 or arms[i] > 0.2 or loose[i] > 0.3:
				continue
			var step := roundi((atan2(gap.x, -gap.z) / 2.45 * 0.5 + 0.5) * STEPS)  # 0 behind the neck.
			if step >= 0 and step <= STEPS:
				far[step] = maxf(far[step], minf(Vector2(gap.x, gap.z).length(), 0.105))
		var rows: Array[PackedInt32Array] = []
		for inner: bool in [false, true]:
			for up in 4:
				var row := PackedInt32Array()
				for k in STEPS + 1:
					var turn := (float(k) / STEPS - 0.5) * 2.0 * 2.45
					var round_ := 0.0
					for n in [-2, -1, 0, 1, 2]:
						round_ += maxf(far[clampi(k + n, 0, STEPS)], 0.066) / 5.0
					var out := Vector3(sin(turn), 0.0, -cos(turn))
					var tall := (0.088 - 0.030 * absf(turn) / 2.45) * (1.0 - 0.30 * maxf(grain.get_noise_2d(turn * 9.0, 3.0), 0.0) - 0.12 * absf(grain.get_noise_2d(turn * 40.0, 8.0)))
					var share := up / 3.0
					var wide := round_ + 0.008 + 0.016 * share * share - (0.007 if inner else 0.0)
					var spot := middle + out * wide + Vector3.UP * (tall * share - 0.012)
					var shade := DENIM if not inner else DENIM.darkened(0.35)
					row.append(_held(spot, (out * (-1.0 if inner else 1.0) + Vector3.UP * 0.15).normalized(), _worn(shade.darkened(0.35) if up == 3 else shade, spot), "spine_03", "neck_01", 0.45 * share))
				rows.append(row)
		for side in 2:
			for up in 3:
				_weave(rows[side * 4 + up], rows[side * 4 + up + 1], side == 1)
		_weave(rows[3], rows[7], false)
		for k: int in [0, STEPS]:
			_weave(PackedInt32Array([rows[0][k], rows[1][k], rows[2][k], rows[3][k]]), PackedInt32Array([rows[4][k], rows[5][k], rows[6][k], rows[7][k]]), k == 0)


	# Joins two rows of points. Godot draws clockwise triangles.
	func _weave(low: PackedInt32Array, high: PackedInt32Array, flip: bool) -> void:
		for k in low.size() - 1:
			var quad := [low[k], low[k + 1], high[k + 1], low[k], high[k + 1], high[k]]
			if flip:
				quad.reverse()
			for n: int in quad:
				_i.append(n)


	func _belt() -> void:
		var hips: float = at["pelvis"].y + 0.035
		_band(hips, 0.019)
		var middle := Vector3(0.0, hips, at["pelvis"].z)
		for row: Array in [[Vector3(-0.92, 0, -0.38), Vector3(0.10, 0.12, 0.05)], [Vector3(-0.35, 0, -0.94), Vector3(0.08, 0.10, 0.045)]]:
			_pouch(middle + Vector3.DOWN * 0.03, (row[0] as Vector3).normalized(), row[1], "pelvis")


	func _band(height: float, half: float) -> void:
		_shell(height - 0.05, height + 0.05, func(p: Vector3, i: int) -> float:
			return half - absf(p.y - height) if arms[i] < 0.3 else -1.0,
		func(_p: Vector3, _deep: float) -> float: return 0.008,
		func(p: Vector3, _deep: float) -> Color: return _worn(WEBBING, p))


	func _pouch(middle: Vector3, out: Vector3, size: Vector3, bone: String) -> void:
		var kit := _kit()
		var turn := Basis(Vector3.UP.cross(out), Vector3.UP, out)
		var spot := middle + out * (_reach(middle, out) + size.z * 0.5 - 0.006)
		_sack(kit, spot, size * Vector3(1.0, 1.0, 1.25), CANVAS.darkened(0.10), turn)
		_sack(kit, spot + turn * Vector3(0, size.y * 0.27, 0.006), Vector3(size.x * 1.06, size.y * 0.50, size.z * 1.32), CANVAS.darkened(0.30), turn)
		_pin(kit, bone)


	# A tool pouch on the thigh, with a strap round the leg and a screwdriver left in it.
	func _thigh_pouch() -> void:
		var hip: Vector3 = at["thigh_l"]
		var knee: Vector3 = at["calf_l"]
		var middle := hip.lerp(knee, 0.40)
		_shell(middle.y - 0.05, middle.y + 0.05, func(p: Vector3, i: int) -> float:
			return 0.013 - absf(p.y - middle.y) if p.x > 0.0 and arms[i] < 0.3 else -1.0,
		func(_p: Vector3, _deep: float) -> float: return 0.007,
		func(p: Vector3, _deep: float) -> Color: return _worn(WEBBING, p))
		_pouch(middle, Vector3(0.97, 0, -0.24).normalized(), Vector3(0.115, 0.17, 0.05), "thigh_l")
		var kit := _kit()
		var out := Vector3(0.97, 0, -0.24).normalized()
		var top := middle + out * (_reach(middle, out) + 0.022) + Vector3.UP * 0.08
		kit.tube(top, top + Vector3(0.0, 0.075, 0.008), 0.011, Color("40231A"), 8)
		_pin(kit, "thigh_l")


	# A satchel at the small of the back, on a strap across the chest.
	func _satchel() -> void:
		var neck: Vector3 = at["neck_01"]
		var hips: Vector3 = at["pelvis"]
		var from := Vector2(0.105, neck.y)
		var to := Vector2(-0.150, hips.y + 0.02)
		var across := (to - from).orthogonal().normalized()
		_shell(hips.y - 0.02, neck.y + 0.10, func(p: Vector3, i: int) -> float:
			var off := absf((Vector2(p.x, p.y) - from).dot(across))
			return 0.021 - off if arms[i] < 0.5 and loose[i] < 0.3 else -1.0,
		func(_p: Vector3, _deep: float) -> float: return 0.010,
		func(p: Vector3, deep: float) -> Color: return _worn(WEBBING.darkened(0.3) if deep < 0.005 else WEBBING, p))
		var middle := Vector3(-0.055, hips.y + 0.11, hips.z)
		var out := Vector3(-0.30, 0, -0.95).normalized()
		var turn := Basis(Vector3.UP.cross(out), Vector3.UP, out) * Basis(Vector3.BACK, 0.14)
		var spot := middle + out * (_reach(middle, out, 0.06) + 0.028)
		var kit := _kit()
		var cloth := CANVAS.darkened(0.08)
		_sack(kit, spot, Vector3(0.29, 0.21, 0.115), cloth, turn)
		_sack(kit, spot + turn * Vector3(0, 0.038, 0.010), Vector3(0.30, 0.15, 0.120), cloth.darkened(0.22), turn)
		for x: float in [-0.08, 0.08]:
			kit.box(spot + turn * Vector3(x, -0.030, 0.066), Vector3(0.020, 0.080, 0.010), LEATHER, turn, 0.0)
		_pin(kit, "spine_01")


	# A stuffed bag: a box gone round at every edge.
	static func _sack(kit: Kit, at: Vector3, size: Vector3, color: Color, turn: Basis) -> void:
		const ROUND := 14
		const TALL := 9
		const FULL := 0.42  # 1 would be an egg and 0 a crate.
		var rows: Array[Array] = []
		for i in TALL + 1:
			var up := (float(i) / TALL - 0.5) * PI
			var row := []
			for k in ROUND + 1:
				var way := TAU * k / ROUND
				var spot := Vector3(_full(cos(up), FULL) * _full(sin(way), FULL), _full(sin(up), FULL), _full(cos(up), FULL) * _full(cos(way), FULL))
				var out := Vector3(_full(cos(up), 2.0 - FULL) * _full(sin(way), 2.0 - FULL) / size.x, _full(sin(up), 2.0 - FULL) / size.y, _full(cos(up), 2.0 - FULL) * _full(cos(way), 2.0 - FULL) / size.z)
				row.append([at + turn * (spot * size * 0.5), turn * out.normalized()])
			rows.append(row)
		for i in TALL:
			for k in ROUND:
				for corner: Array in [rows[i][k], rows[i + 1][k + 1], rows[i][k + 1], rows[i][k], rows[i + 1][k], rows[i + 1][k + 1]]:
					kit._point(corner[0], corner[1], color)


	static func _full(value: float, power: float) -> float:
		return signf(value) * pow(absf(value), power)
