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
	var moved: Array[Vector3] = []
	var bad: Array = []
	var farthest := 0.0
	var spots: Array[Array] = []
	for id in NewGround.PLACES:
		for i in range(-14, 15):
			for k in range(-14, 15):
				spots.append([id, i, k])
	for spot in spots:
		var pad := Places.field().poi(spot[0])
		var i: int = spot[1]
		var at := Vector3(pad["x"] + i * 40.0, 0, pad["z"] + int(spot[2]) * 40.0)
		at.y = Places.field().height_at(at.x, at.z)
		var now := NewGround.fit(at, i * 0.4)
		var to: Vector3 = now["at"]
		var gap := Vector2(to.x - at.x, to.z - at.z).length()
		if now["moved"]:
			moved.append(to)
			farthest = maxf(farthest, gap)
		elif gap > 0.0:
			bad.append(at)
		if NewGround.PLACES.keys().any(func(id: StringName) -> bool: return Vector2(to.x - Places.field().poi(id)["x"], to.z - Places.field().poi(id)["z"]).length() < NewGround.PLACES[id] + 12.0) or absf(to.y - Places.height_at(to.x, to.z)) > 0.02:
			bad.append(to)
	ok("no base is left in a new place, and all stand on the ground", bad.is_empty() and moved.size() > 60, [moved.size(), bad.slice(0, 5)])
	ok("each goes no farther than it must", farthest < 420.0, farthest)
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


## The world server's own list of bases, from before the city and again after it.
func _book(was: Vector3, row: Dictionary) -> void:
	var Book: GDScript = load("res://scripts/coop/base_book.gd")
	var file := "user://qa_new_ground_book.json"
	row = row.merged({"at": WorldNet.pack_vec3(was), "yaw": 0.7}, true)
	var out := FileAccess.open(file, FileAccess.WRITE)
	out.store_string(JSON.stringify({"v": 1, "bases": [{"row": row, "seen": 1000, "away": {}}]}))
	out.close()
	var spots: Array = []
	for time in 2:
		var book: RefCounted = Book.new()
		book.path = file
		book.load_all(1000)
		for uid: String in book.rows:
			spots.append(WorldNet.vec3(book.rows[uid]["row"]["at"]))
		book.save()
	ok("the server moves it to the same place, once", spots.size() == 2 and spots[0].distance_to(NewGround.fit(was, 0.7)["at"]) < 0.2 and spots[0] == spots[1], spots)
	ok("and writes down that it did", JSON.parse_string(FileAccess.get_file_as_string(file)).get("ground") == NewGround.NOW)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


## The whole game with such a base on the disk.
func _loaded(moved: Array[Vector3]) -> void:
	var pad := Places.field().poi(&"kelp_bay_city")
	Save.path = SAVE
	var was := Vector3(pad["x"] - 43.0, 30.0, pad["z"] - 61.0)  # Under the hospital.
	Save.write({"owner": "local", "planted": true, "at": Save.pack_vec(was), "yaw": 0.7, "walls": 2, "stash_hardware": 321, "stash_scrap": 45,
		"bays": {"0": {"kind": "vault", "tier": 2}, "1": {"kind": "generator", "tier": 1}}})
	var p: Node = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	var bases: Node = p.player_bases
	ok("a base saved under the hospital stands in the open", bases.planted() and bases._at.distance_to(was) > 100.0, bases._at)
	ok("with all that was in it", bases.stash_hardware == 321 and bases.stash_scrap == 45 and bases.walls_tier == 2 and bases._bays.size() == 2 and bases._yaw == 0.7, bases._bays)
	ok("its owner is told", Array(bases.prompt.toasts()).any(func(line: String) -> bool: return "moved" in line), bases.prompt.toasts())
	ok("and it is saved there", Save.unpack_vec(Save.read()["at"]).distance_to(bases._at) < 0.1)
	# One that was built beside the city since then stays where its owner put it.
	var beside := Vector3(pad["x"] - 190.0, 0.0, pad["z"])
	beside.y = Places.height_at(beside.x, beside.z)
	ok("a place that an old base would be moved from", NewGround.fit(beside, 0.0)["moved"])
	bases._at = beside
	bases.save_state()
	bases.load_state()
	var by_homes := Vector3(Places.field().poi(&"maple_heights")["x"] - 214.0, 0.0, Places.field().poi(&"maple_heights")["z"] + 60.0)
	ok("one from before the suburb but after the city is held against the suburb alone", NewGround.fit(by_homes, 0.0, 1)["moved"] and NewGround.fit(beside, 0.0, 1)["at"] == beside)
	ok("a base built there since is not moved", bases._map_known == NewGround.NOW and bases._at.distance_to(beside) < 0.1, bases._map_known)
	var lid := _by_a_lid()
	ok("one that stood on a way underground from before moves off it, one built since is left", lid.is_finite() and NewGround.fit(lid, 0.0, 6)["moved"] and not NewGround.fit(lid, 0.0, 7)["moved"], lid)
	ok("and none can be planted there", bases.valid_surface(lid).get("why", "") == "Too close to a way underground", bases.valid_surface(lid))
	_book(was, bases.pack())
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


## Where a base could stand if there were no way underground beside it.
func _by_a_lid() -> Vector3:
	for way in NewGround.Drains.ways():
		var street: Vector3 = way["street"].origin
		for turn in 8:
			var spot := street + Vector3(16, 0, 0).rotated(Vector3.UP, TAU * turn / 8.0)
			spot.y = Places.height_at(spot.x, spot.z)
			if NewGround.stands(spot, 0.0, 7) and not NewGround.stands(spot, 0.0, 6):
				return spot
	return Vector3.INF
