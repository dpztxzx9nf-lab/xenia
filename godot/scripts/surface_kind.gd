extends RefCounted
## What a shot struck: "metal", "wood", "concrete", "dirt", "grass" or "flesh". Most level
## geometry says nothing about itself, so this asks in order: metadata, groups, the physics
## material, names, the drawn material, and last of all which way the face points.

const KINDS: Array[String] = ["metal", "wood", "concrete", "dirt", "grass", "flesh"]
## What a bullet's burst and its impact cue follow. Stone is concrete; dirt and grass share earth.
const FAMILIES := {
	"metal": "metal", "wood": "wood", "concrete": "concrete", "flesh": "flesh",
	"dirt": "dirt", "grass": "dirt",
}
const MIX := 22050
const IMPACTS := {
	"metal": {"long": 0.14, "db": -8.0, "reach": 52.0,
		"tones": [[0.0, 2140.0, 2080.0, 18.0, 0.30, 0.0], [0.0, 3680.0, 3610.0, 26.0, 0.16, 0.0], [0.0, 180.0, 90.0, 36.0, 0.28, 0.0]],
		"noises": [[0.0, 130.0, 0.42, 0.06, 0.0]]},
	"wood": {"long": 0.12, "db": -9.5, "reach": 36.0,
		"tones": [[0.0, 168.0, 92.0, 22.0, 0.55, 0.0], [0.008, 410.0, 240.0, 34.0, 0.18, 0.0]],
		"noises": [[0.0, 70.0, 0.55, 0.42, 0.0], [0.012, 48.0, 0.28, 0.28, 0.0]]},
	"concrete": {"long": 0.11, "db": -10.0, "reach": 38.0,
		"tones": [[0.0, 210.0, 110.0, 28.0, 0.32, 0.0]],
		"noises": [[0.0, 85.0, 0.62, 0.22, 0.0], [0.01, 55.0, 0.30, 0.50, 0.0]]},
	"flesh": {"long": 0.10, "db": -11.0, "reach": 32.0,
		"tones": [[0.0, 128.0, 62.0, 24.0, 0.48, 0.0]],
		"noises": [[0.0, 64.0, 0.50, 0.55, 0.0], [0.008, 90.0, 0.22, 0.20, 0.0]]},
	"dirt": {"long": 0.10, "db": -12.0, "reach": 30.0,
		"tones": [[0.0, 96.0, 48.0, 26.0, 0.36, 0.0]],
		"noises": [[0.0, 50.0, 0.58, 0.62, 0.0]]},
}

static var _impacts: Dictionary = {}
const META: Array[StringName] = [&"surface", &"surface_type", &"surface_material"]
const GROUPS := {
	&"step_metal": "metal", &"step_wood": "wood", &"step_dirt": "dirt", &"step_grass": "grass",
	&"range_targets": "metal", &"barrels": "metal", &"zone_trunks": "wood", &"zombies": "flesh",
}
## Whole words only: "environment" is not iron.
const WORDS := {
	"metal": "metal", "steel": "metal", "iron": "metal", "armor": "metal", "armour": "metal",
	"rail": "metal", "railing": "metal", "pipe": "metal", "tin": "metal", "barrel": "metal",
	"drum": "metal", "container": "metal", "girder": "metal", "gong": "metal", "plate": "metal",
	"vehicle": "metal", "car": "metal", "truck": "metal", "buggy": "metal", "locker": "metal",
	"wood": "wood", "wooden": "wood", "timber": "wood", "plank": "wood", "crate": "wood",
	"pallet": "wood", "tree": "wood", "trunk": "wood", "log": "wood", "fence": "wood",
	"concrete": "concrete", "stone": "concrete", "brick": "concrete", "rock": "concrete",
	"cement": "concrete", "plaster": "concrete", "marble": "concrete", "tile": "concrete", "asphalt": "concrete",
	"dirt": "dirt", "soil": "dirt", "earth": "dirt", "sand": "dirt", "mud": "dirt", "gravel": "dirt",
	"rangefloor": "dirt", "ground": "dirt", "terrain": "dirt",
	"grass": "grass", "turf": "grass", "lawn": "grass", "hedge": "grass",
	"flesh": "flesh", "zombie": "flesh",
}


static func read(collider: Object, normal: Vector3 = Vector3.ZERO, up: Vector3 = Vector3.UP) -> String:
	if is_instance_valid(collider) and collider is Node:
		var node := collider as Node
		# The body and what holds it. Further out is the map, whose name covers everything.
		for step in 2:
			var found := _declared(node)
			if found == "":
				found = _word(String(node.name))
			if found != "":
				return found
			node = node.get_parent()
			if node == null or node is Window:
				break
		var drawn := _drawn(collider as Node)
		if drawn != "":
			return drawn
	return "dirt" if normal.dot(up) > 0.72 else "concrete"


## The burst family for a surface name. Unknown names fall through to dirt.
static func family(kind: String) -> String:
	return String(FAMILIES.get(kind, "dirt"))


## Procedural impact for that family: ping, thud, chip, flesh or earth.
static func impact_clip(kind: String) -> AudioStreamWAV:
	var look := family(kind)
	if not _impacts.has(look):
		_impacts[look] = _make(IMPACTS[look])
	return _impacts[look]


static func impact_db(kind: String) -> float:
	return float(IMPACTS[family(kind)]["db"])


static func impact_reach(kind: String) -> float:
	return float(IMPACTS[family(kind)]["reach"])


static func _declared(node: Node) -> String:
	for key in META:
		if node.has_meta(key):
			var said := String(str(node.get_meta(key))).to_lower()
			var found: String = said if said in KINDS else _word(said)
			if found != "":
				return found
	for group: StringName in GROUPS:
		if node.is_in_group(group):
			return GROUPS[group]
	var feel: Variant = node.get("physics_material_override")
	if feel is PhysicsMaterial:
		return _resource_word(feel)
	return ""


static func _drawn(body: Node) -> String:
	for child in body.get_children():
		if not child is MeshInstance3D:
			continue
		var skin: Material = child.material_override
		if skin == null and child.mesh and child.mesh.get_surface_count() > 0:
			skin = child.get_active_material(0)
		if skin == null:
			continue
		var found := _resource_word(skin)
		if found != "":
			return found
		if skin is BaseMaterial3D and skin.metallic >= 0.5:
			return "metal"
	return ""


static func _resource_word(from: Resource) -> String:
	var found := _word(from.resource_name)
	return found if found != "" else _word(from.resource_path.get_file().get_basename())


static func _word(text: String) -> String:
	if text.is_empty() or text.begins_with("@"):
		return ""
	for part in text.to_snake_case().replace("-", "_").replace(" ", "_").split("_", false):
		var word := part.rstrip("0123456789")
		if WORDS.has(word):
			return WORDS[word]
		if WORDS.has(word.trim_suffix("s")):
			return WORDS[word.trim_suffix("s")]
	return ""


static func _make(plan: Dictionary) -> AudioStreamWAV:
	var count := int(float(plan["long"]) * MIX)
	var wave := PackedFloat32Array()
	wave.resize(count)
	for tone: Array in plan["tones"]:
		var first := int(float(tone[0]) * MIX)
		var fade := exp(-float(tone[3]) / MIX)
		var loud: float = tone[4]
		var swell := maxf(float(tone[5]) * MIX, 8.0)
		var pitch: float = tone[1]
		var slide := exp(-8.0 / MIX)
		var turn := 0.0
		for i in range(first, count):
			wave[i] += sin(turn) * loud * minf((i - first) / swell, 1.0)
			turn += TAU * pitch / MIX
			pitch = lerpf(float(tone[2]), pitch, slide)
			loud *= fade
			if loud < 0.0004:
				break
	var dice := RandomNumberGenerator.new()
	dice.seed = 29 + count
	for noise: Array in plan["noises"]:
		var first := int(float(noise[0]) * MIX)
		var fade := exp(-float(noise[1]) / MIX)
		var loud: float = noise[2]
		var swell := maxf(float(noise[4]) * MIX, 1.0)
		var held := 0.0
		for i in range(first, count):
			held = lerpf(dice.randf_range(-1.0, 1.0), held, float(noise[3]))
			wave[i] += held * loud * minf((i - first) / swell, 1.0)
			loud *= fade
			if loud < 0.0004:
				break
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * minf((count - i) / 90.0, 1.0) * 28000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = MIX
	made.data = bytes
	return made

