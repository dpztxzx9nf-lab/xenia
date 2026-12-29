extends Node
## Bases that were saved where the map has grown since: each one moves to open ground nearby with
## everything in it, one beside the change is set on the ground again, and all others stay put.

const NewGround := preload("res://scripts/player_bases/new_ground.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const SAVE := "user://qa_new_ground.json"

var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	var moved := _all_over()
	await _loaded(moved)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Every place where a base could have stood, a step of 40 metres apart. Gives the new ones.
func _all_over() -> Array[Vector3]:
	var pad := Places.field().poi(&"kelp_bay_city")
	var moved: Array[Vector3] = []
	var bad: Array = []
	var farthest := 0.0
	for i in range(-14, 15):
		for k in range(-14, 15):
			var at := Vector3(pad["x"] + i * 40.0, 0, pad["z"] + k * 40.0)
			at.y = Places.field().height_at(at.x, at.z)
			var now := NewGround.fit(at, i * 0.4)
			var to: Vector3 = now["at"]
			var gap := Vector2(to.x - at.x, to.z - at.z).length()
			if now["moved"]:
				moved.append(to)
				farthest = maxf(farthest, gap)
			elif gap > 0.0:
				bad.append(at)
			if Vector2(to.x - pad["x"], to.z - pad["z"]).length() < 190.0 or absf(to.y - Places.height_at(to.x, to.z)) > 0.02:
				bad.append(to)
	ok("no base is left in the city, and all stand on the ground", bad.is_empty() and moved.size() > 60, [moved.size(), bad.slice(0, 5)])
	ok("each goes no farther than it must", farthest < 330.0, farthest)
	var roads := Places.field().roads
	var on_road := 0
	for id in NewGround.ROADS:
		var line := roads.line(id)
		for i in range(line["first"], line["first"] + line["count"], 9):
			var now := NewGround.fit(roads.point(i), 0.3)
			var to: Vector3 = now["at"]
			if not now["moved"] or roads.gap_at(to.x, to.z) < 10.0:
				on_road += 1
			moved.append(to)
	ok("and none on a new road", on_road == 0, on_road)
	var far := Vector3(-28.0, 7.0, 40.0)
	ok("a base far from anything new is not touched", NewGround.fit(far, 1.0) == {"at": far, "moved": false})
	return moved


## The whole game with such a base on the disk.
func _loaded(moved: Array[Vector3]) -> void:
	var pad := Places.field().poi(&"kelp_bay_city")
	Save.path = SAVE
	var was := Vector3(pad["x"] - 43.0, 30.0, pad["z"] - 61.0)  # Under the hospital.
	Save.write({"owner": "local", "planted": true, "at": Save.pack_vec(was), "yaw": 0.7, "walls": 2, "stash_cash": 321, "stash_scrap": 45,
		"bays": {"0": {"kind": "vault", "tier": 2}, "1": {"kind": "generator", "tier": 1}}})
	var p: Node = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	var bases: Node = p.player_bases
	ok("a base saved under the hospital stands in the open", bases.planted() and bases._at.distance_to(was) > 100.0, bases._at)
	ok("with all that was in it", bases.stash_cash == 321 and bases.stash_scrap == 45 and bases.walls_tier == 2 and bases._bays.size() == 2 and bases._yaw == 0.7, bases._bays)
	ok("its owner is told", Array(bases.prompt.toasts()).any(func(line: String) -> bool: return "moved" in line), bases.prompt.toasts())
	ok("and it is saved there", Save.unpack_vec(Save.read()["at"]).distance_to(bases._at) < 0.1)
	# What stands in the world and the WorldField does not know of.
	var hit: Array = []
	var tried := {}
	for to in moved:
		if tried.has(to.snappedf(30.0)) or tried.size() >= 16:
			continue
		tried[to.snappedf(30.0)] = true
		p._open_ground(to)
		for i in 2:
			await get_tree().physics_frame
		var why: String = bases._measure_site(to, 0.0)
		if why == "Something already stands here":
			hit.append(to)
	ok("nothing else stands where they go", hit.is_empty(), [tried.size(), hit])
	p.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
