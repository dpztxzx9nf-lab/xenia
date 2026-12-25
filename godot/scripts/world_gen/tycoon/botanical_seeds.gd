extends Node3D
## Wild plants to forage: patches of the four botanicals at the farms, up in the hills, round the
## airfield and along the coast. The key picks a patch over for its seeds, which leaves stubble
## until it has grown back.
##
## As with the crates and the barrels, each player's own game keeps its own patches. This node
## lies over the zone, so a place in here is a place in world metres.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")
const Look := preload("res://scripts/world_gen/tycoon/botanical_mesh.gd")

const REACH := 2.0
const REGROW := 480.0
const SEEN_FROM := 170.0

## [plant, pad, x, z]. All of it open, level ground off the roads; tools/qa_base_greenhouse.gd checks.
const SPOTS: Array[Array] = [
	["med_herb", &"main_street", -118.0, -34.0],
	["med_herb", &"main_street", 96.0, 128.0],
	["med_herb", &"camp", -46.0, -18.0],
	["med_herb", &"camp", 36.0, 50.0],
	["med_herb", &"timber_lodge", -70.0, 52.0],
	["med_herb", &"kelp_bay_port", -92.0, 28.0],
	["med_herb", &"desert_rose_motel", -47.0, -29.0],
	["stamina_root", &"timber_lodge", 58.0, -24.0],
	["stamina_root", &"timber_lodge", -84.0, 6.0],
	["stamina_root", &"fire_lookout", 27.0, 26.0],
	["stamina_root", &"camp", -44.0, 38.0],
	["stamina_root", &"airfield", 66.0, -34.0],
	["stamina_root", &"main_street", 140.0, -20.0],
	["sun_hemp", &"main_street", 138.0, 92.0],
	["sun_hemp", &"main_street", -112.0, 76.0],
	["sun_hemp", &"main_street", 88.0, 104.0],
	["sun_hemp", &"airfield", 74.0, 6.0],
	["sun_hemp", &"desert_rose_motel", 44.0, -48.0],
	["sun_hemp", &"camp", 52.0, -30.0],
	["golden_blossom", &"lighthouse", 72.0, 48.0],
	["golden_blossom", &"lighthouse", -44.0, 58.0],
	["golden_blossom", &"lighthouse", 20.0, -60.0],
	["golden_blossom", &"kelp_bay_port", -88.0, -60.0],
	["golden_blossom", &"kelp_bay_port", 84.0, 96.0],
]

## Somebody picked this many seeds of this plant.
signal foraged(crop: String, seeds: int, at: Vector3)

var patches: Array[Dictionary] = []  # {crop, spot, node, due}; due is 0 while it can be picked.
var dice := RandomNumberGenerator.new()

var _wait := 0.0


func _ready() -> void:
	name = "BotanicalSeeds"
	dice.randomize()
	for i in SPOTS.size():
		var row := SPOTS[i]
		var node := MeshInstance3D.new()
		node.name = "Wild%d" % i
		node.position = Places.stand([row[1], row[2], row[3]])
		node.rotation.y = i * 2.4
		node.material_override = Look.foliage()
		node.visibility_range_end = SEEN_FROM
		add_child(node)
		patches.append({"crop": row[0], "spot": node.position, "node": node, "due": 0.0})
		_show(i)


## The clock of the patches goes on between sessions.
static func now() -> float:
	return Time.get_unix_time_from_system()


func picked(i: int) -> bool:
	return patches[i]["due"] > now()


## The patch within reach of a place in here, or -1.
func near(here: Vector3) -> int:
	var best := -1
	var gap := REACH
	for i in patches.size():
		var out: Vector3 = patches[i]["spot"] - here
		var far := Vector2(out.x, out.z).length()
		if far < gap and absf(out.y) < 1.8:
			gap = far
			best = i
	return best


## Pick a patch over. Says how many seeds there were.
func forage(i: int) -> int:
	if i < 0 or i >= patches.size() or picked(i):
		return 0
	var crop: String = patches[i]["crop"]
	var span: Vector2i = Crops.CROPS[crop]["wild"]
	var found := dice.randi_range(span.x, span.y)
	patches[i]["due"] = now() + REGROW
	_show(i)
	foraged.emit(crop, found, patches[i]["spot"])
	return found


func present(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 1.0
	for i in patches.size():
		if patches[i]["due"] > 0.0 and not picked(i):
			patches[i]["due"] = 0.0
			_show(i)


func _show(i: int) -> void:
	(patches[i]["node"] as MeshInstance3D).mesh = Look.wild(patches[i]["crop"], picked(i))


## Only the patches that are still growing back.
func pack_state() -> Dictionary:
	var rows := {}
	for i in patches.size():
		if picked(i):
			rows[str(i)] = roundf(patches[i]["due"])
	return rows


func load_state(data: Variant) -> void:
	var rows: Dictionary = data if data is Dictionary else {}
	for i in patches.size():
		# A clock that was set back must not lock a patch for good.
		patches[i]["due"] = Crops.number(rows.get(str(i)), 0.0, 0.0, now() + REGROW)
		_show(i)
