extends RefCounted
## A snap grid for the rooms a player raises themselves: walls, floors, doorways, windows,
## stairs, roofs, gates and firing ports, and the furniture that stands on those floors.
## Old saves have no frame, and keep the ring they already had.
##
## Cells are two metres. A wall sits on an edge. Turn 0 is the south edge of the cell,
## 1 the east, 2 the north, 3 the west. Story 0 is the ground.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")

const CELL := 2.0
const HALF := 8  # Cells each way from the core. The footprint can reach 16 m.
const STORY := 2.6
const MOST := 180
const WALL_TALL := 2.45
const WALL_THICK := 0.16
const FLOOR_TOP := 0.12  # Walking surface of a floor panel.
const STEPS := 10  # Risers a player can step, from one floor to the next.

const SHELL: Array[String] = ["wall", "floor", "door", "window", "stair", "roof", "gate", "port"]
const INSIDE: Array[String] = ["store", "bench", "bed", "lamp", "bay"]
const KINDS: Array[String] = ["wall", "floor", "door", "window", "stair", "roof", "gate", "port", "store", "bench", "bed", "lamp", "bay"]
const EDGES: Array[String] = ["wall", "door", "window", "gate", "port"]
const BARS: Array[String] = ["wall", "window", "gate", "port"]  # What infected have to go round or break.
const OPENINGS: Array[String] = ["door", "gate"]  # What a body can walk through when it is open or a doorway.
const MATS: Array[String] = ["wood", "sheet", "concrete"]

const SPECS := {
	"wall": {"short": "Wall", "title": "WALL", "blurb": "A wall on the snap grid. Wood, sheet metal or concrete, by rank.", "hardware": 2, "scrap": 6},
	"floor": {"short": "Floor", "title": "FLOOR", "blurb": "A floor panel. Upper floors need a floor or a stair under them.", "hardware": 2, "scrap": 5},
	"door": {"short": "Doorway", "title": "DOORWAY", "blurb": "A doorway in a wall. People walk through. So can infected, unless you close the room another way.", "hardware": 3, "scrap": 8},
	"window": {"short": "Window", "title": "WINDOW", "blurb": "A window with a sill. You can see and shoot out. Infected cannot climb in unless the wall breaks.", "hardware": 3, "scrap": 7},
	"stair": {"short": "Stairs", "title": "STAIRS", "blurb": "Stairs up one story. They open with a second floor.", "hardware": 4, "scrap": 10},
	"roof": {"short": "Roof", "title": "ROOF", "blurb": "A roof panel over a room.", "hardware": 2, "scrap": 6},
	"gate": {"short": "Gate", "title": "GATE", "blurb": "A gate you can shut. Shut, it holds. Open, it is a way in.", "hardware": 5, "scrap": 12},
	"port": {"short": "Firing port", "title": "FIRING PORT", "blurb": "A slit at shoulder height. You shoot out. Nothing walks through it.", "hardware": 3, "scrap": 8},
	"store": {"short": "Storage", "title": "STORAGE", "blurb": "Shelves on a floor. They open the vault.", "hardware": 2, "scrap": 6},
	"bench": {"short": "Workbench", "title": "WORKBENCH", "blurb": "A bench on a floor. It opens the gunsmith.", "hardware": 3, "scrap": 8},
	"bed": {"short": "Bed", "title": "BED", "blurb": "A bed on a floor. One more person can sleep here.", "hardware": 2, "scrap": 6},
	"lamp": {"short": "Light", "title": "LIGHT", "blurb": "A lamp on a floor. It needs the generator.", "hardware": 2, "scrap": 5},
	"bay": {"short": "Bay", "title": "BAY", "blurb": "Move a station onto this floor.", "hardware": 1, "scrap": 2},
}

## Hit points of one piece, by material. Concrete holds longest.
const HP := {"wood": 140.0, "sheet": 260.0, "concrete": 480.0}
const MAT_RANK := {"wood": Tiers.CAMP, "sheet": Tiers.OUTPOST, "concrete": Tiers.COMPOUND}
const MAT_NAME := {"wood": "Wood", "sheet": "Sheet metal", "concrete": "Concrete"}
## What the piece is made of, once the shared materials table is in the game.
const BILL := {
	"wood": {"planks": 4, "nails": 6},
	"sheet": {"sheet_metal": 2, "nails": 8, "pipe": 1},
	"concrete": {"concrete": 3, "pipe": 2, "nails": 4},
}


static func spec(kind: String) -> Dictionary:
	return SPECS.get(kind, {})


static func known(kind: String) -> bool:
	return kind in KINDS


static func is_edge(kind: String) -> bool:
	return kind in EDGES


static func is_part(told: Variant) -> bool:
	if told is not String or not (told as String).begins_with("f") or not (told as String).substr(1).is_valid_int():
		return false
	var i := int((told as String).substr(1))
	return told == "f%d" % i and i >= 0 and i < MOST


static func part_of(i: int) -> String:
	return "f%d" % i


static func stories(rank: int) -> int:
	var now := Tiers.clamp_rank(rank)
	if now >= Tiers.FORTRESS:
		return 3
	if now >= Tiers.COMPOUND:
		return 2
	return 1


static func lets_mat(rank: int, mat: String) -> bool:
	return mat in MATS and Tiers.clamp_rank(rank) >= int(MAT_RANK[mat])


static func lets_kind(rank: int, kind: String) -> bool:
	if not known(kind):
		return false
	if kind in ["stair", "roof"] and stories(rank) < 2:
		return false
	if kind == "port" and Tiers.clamp_rank(rank) < Tiers.OUTPOST:
		return false
	if kind == "gate" and Tiers.clamp_rank(rank) < Tiers.OUTPOST:
		return false
	return true


static func hp_of(kind: String, mat: String) -> float:
	if kind in INSIDE:
		return 50.0
	return float(HP.get(mat, HP["wood"]))


static func cost(kind: String, mat: String) -> Vector2i:
	var row: Dictionary = spec(kind)
	var hardware := int(row.get("hardware", 1))
	var scrap := int(row.get("scrap", 2))
	if kind in SHELL:
		match mat:
			"sheet":
				hardware += 1
				scrap += 3
			"concrete":
				hardware += 3
				scrap += 6
	return Vector2i(hardware, scrap)


## The bill in named materials. Payment still uses hardware and scrap until that table lands.
static func bill(kind: String, mat: String) -> Dictionary:
	var row: Dictionary = BILL.get(mat, BILL["wood"]).duplicate()
	if kind in ["door", "window", "gate", "port"]:
		row["nails"] = int(row.get("nails", 0)) + 2
	if kind in INSIDE:
		return {"planks": 2, "nails": 4}
	return row


static func cell_ok(x: int, z: int, y: int, rank: int) -> bool:
	return x >= -HALF and x < HALF and z >= -HALF and z < HALF and y >= 0 and y < stories(rank)


## One key for a physical edge. Opposite cells name the same wall line.
## Axis 0 is a line of constant z. Axis 1 is a line of constant x.
static func edge_of(row: Dictionary) -> Array:
	var x := int(row.get("x", 0))
	var z := int(row.get("z", 0))
	var y := int(row.get("y", 0))
	match int(row.get("turn", 0)):
		0:
			return [x, z + 1, y, 0]
		1:
			return [z, x + 1, y, 1]
		2:
			return [x, z, y, 0]
		_:
			return [z, x, y, 1]


static func key_of(row: Dictionary) -> String:
	var kind := String(row.get("kind", ""))
	if is_edge(kind):
		var edge: Array = edge_of(row)
		return "e:%d:%d:%d:%d" % [int(edge[0]), int(edge[1]), int(edge[2]), int(edge[3])]
	return "c:%s:%d:%d:%d" % [kind if kind != "bay" else "bay%d" % int(row.get("bay", -1)), int(row["x"]), int(row["z"]), int(row["y"])]


## Middle of the piece, in the base's own space, and which way a wall faces.
static func spot_of(row: Dictionary) -> Array:
	var x := int(row.get("x", 0))
	var z := int(row.get("z", 0))
	var y := int(row.get("y", 0))
	var turn := int(row.get("turn", 0))
	var kind := String(row.get("kind", ""))
	var up := float(y) * STORY
	if is_edge(kind):
		var at := Vector3((float(x) + 0.5) * CELL, up, (float(z) + 0.5) * CELL)
		match turn:
			0:
				at.z = float(z + 1) * CELL
			1:
				at.x = float(x + 1) * CELL
			2:
				at.z = float(z) * CELL
			_:
				at.x = float(x) * CELL
		return [at, float(turn) * PI * 0.5]
	return [Vector3((float(x) + 0.5) * CELL, up, (float(z) + 0.5) * CELL), float(turn) * PI * 0.5]


static func taken(frame: Array) -> Dictionary:
	var found := {}
	for row: Dictionary in frame:
		found[key_of(row)] = true
	return found


static func has_floor(frame: Array, x: int, z: int, y: int) -> bool:
	for row: Dictionary in frame:
		if String(row.get("kind", "")) == "floor" and int(row["x"]) == x and int(row["z"]) == z and int(row["y"]) == y:
			return true
	return false


static func has_stair(frame: Array, x: int, z: int, y: int) -> bool:
	for row: Dictionary in frame:
		if String(row.get("kind", "")) == "stair" and int(row["x"]) == x and int(row["z"]) == z and int(row["y"]) == y:
			return true
	return false


## Why this piece cannot go here, or nothing.
static func refuse(frame: Array, row: Dictionary, rank: int) -> String:
	var kind := String(row.get("kind", ""))
	var mat := String(row.get("mat", "wood"))
	var x := int(row.get("x", 0))
	var z := int(row.get("z", 0))
	var y := int(row.get("y", 0))
	if not lets_kind(rank, kind):
		if kind in ["stair", "roof"]:
			return "Stairs and roofs open at Compound"
		if kind in ["gate", "port"]:
			return "Gates and firing ports open at Outpost"
		return "That piece is not open yet"
	if kind in SHELL and not lets_mat(rank, mat):
		return "%s opens at %s" % [MAT_NAME.get(mat, mat), Tiers.name_of(int(MAT_RANK.get(mat, Tiers.CAMP)))]
	if not cell_ok(x, z, y, rank):
		return "That is outside the grid, or above this rank"
	if frame.size() >= MOST:
		return "No room for another piece"
	if taken(frame).has(key_of(row)):
		return "Something already stands there"
	if kind == "floor" and y > 0 and not has_floor(frame, x, z, y - 1) and not has_stair(frame, x, z, y - 1):
		return "An upper floor needs a floor or stairs under it"
	if kind in EDGES and y > 0 and not has_floor(frame, x, z, y) and not _edge_held(frame, row):
		return "A wall up here needs a floor under it"
	if kind in ["roof", "stair"] and not has_floor(frame, x, z, y):
		return "That needs a floor on this story"
	if kind in INSIDE and y > 0 and not has_floor(frame, x, z, y):
		return "Put a floor down first"
	if kind == "stair" and y + 1 >= stories(rank):
		return "This rank has no story above"
	if kind == "bay":
		var bay := int(row.get("bay", -1))
		if bay < 0 or bay >= Catalog.BAYS:
			return "Pick a station to move"
		for had: Dictionary in frame:
			if String(had.get("kind", "")) == "bay" and int(had.get("bay", -1)) == bay:
				return "That station is already on the grid"
	return ""


static func _edge_held(frame: Array, row: Dictionary) -> bool:
	# A wall on the edge of a neighbouring floor still stands.
	var x := int(row["x"])
	var z := int(row["z"])
	var y := int(row["y"])
	var turn := int(row["turn"])
	var nx := x + (1 if turn == 1 else -1 if turn == 3 else 0)
	var nz := z + (1 if turn == 0 else -1 if turn == 2 else 0)
	return has_floor(frame, x, z, y) or has_floor(frame, nx, nz, y)


## Nearest snap for this kind, from a point in the base's own space. Empty if none is free.
static func nearest(off: Vector3, kind: String, frame: Array, rank: int, story: int) -> Dictionary:
	var y := clampi(story, 0, stories(rank) - 1)
	var used := taken(frame)
	var best := {}
	var least := 2.4
	if is_edge(kind):
		for x in range(-HALF, HALF):
			for z in range(-HALF, HALF):
				for turn in 4:
					var row := {"kind": kind, "x": x, "z": z, "y": y, "turn": turn, "mat": "wood"}
					if used.has(key_of(row)) or not cell_ok(x, z, y, rank):
						continue
					var gap := off.distance_to(spot_of(row)[0])
					if gap < least:
						least = gap
						best = row
	else:
		for x in range(-HALF, HALF):
			for z in range(-HALF, HALF):
				var row := {"kind": kind, "x": x, "z": z, "y": y, "turn": 0, "mat": "wood"}
				if used.has(key_of(row)) or not cell_ok(x, z, y, rank):
					continue
				var gap := off.distance_to(spot_of(row)[0])
				if gap < least:
					least = gap
					best = row
	return best


static func bay_spot(frame: Array, bay: int) -> Vector3:
	for row: Dictionary in frame:
		if String(row.get("kind", "")) == "bay" and int(row.get("bay", -1)) == bay:
			return spot_of(row)[0]
	return Vector3.INF


static func beds_of(frame: Array) -> int:
	var n := 0
	for row: Dictionary in frame:
		if String(row.get("kind", "")) == "bed":
			n += 1
	return n


static func clean(raw: Variant, rank := Tiers.LAST) -> Array:
	return sift(raw, rank)["frame"]


## Pieces that survive cleaning, in the order they were saved, and the saved index of each.
## Wear keys are `fN` for that saved index, so a caller remaps them with `kept`.
static func sift(raw: Variant, rank := Tiers.LAST) -> Dictionary:
	var pending: Array = []
	if raw is Array:
		var at := 0
		for each: Variant in raw:
			var index := at
			at += 1
			if pending.size() >= MOST or each is not Dictionary:
				continue
			var kind := String(each.get("kind", ""))
			var mat := String(each.get("mat", "wood"))
			if mat not in MATS:
				mat = "wood"
			var row := {
				"kind": kind,
				"x": int(each["x"]) if ClanPass.number(each.get("x")) else 99,
				"z": int(each["z"]) if ClanPass.number(each.get("z")) else 99,
				"y": int(each["y"]) if ClanPass.number(each.get("y")) else 0,
				"turn": clampi(int(each["turn"]) if ClanPass.number(each.get("turn")) else 0, 0, 3),
				"mat": mat,
				"on": each.get("on") != false,
			}
			if kind == "bay":
				row["bay"] = int(each["bay"]) if ClanPass.number(each.get("bay")) else -1
			pending.append({"row": row, "at": index})
	# Keep saved order. Accept a piece once its support is already kept, and repeat
	# so an upper room written before its floor is not dropped.
	var ok: Array = []
	ok.resize(pending.size())
	ok.fill(false)
	var grew := true
	while grew:
		grew = false
		var have: Array = []
		for i in pending.size():
			if ok[i]:
				have.append(pending[i]["row"])
		for i in pending.size():
			if ok[i]:
				continue
			if refuse(have, pending[i]["row"], rank) == "":
				ok[i] = true
				grew = true
				have.append(pending[i]["row"])
	var found: Array = []
	var kept: Array = []
	for i in pending.size():
		if ok[i]:
			found.append(pending[i]["row"])
			kept.append(int(pending[i]["at"]))
	return {"frame": found, "kept": kept}


## Move `fN` wear onto the pieces that cleaning kept. Other parts stay as they are.
static func remap_wear(wear: Dictionary, kept: Array) -> Dictionary:
	var out := {}
	for part: Variant in wear:
		var key := String(part)
		if is_part(key):
			var neu := kept.find(int(key.substr(1)))
			if neu >= 0:
				out[part_of(neu)] = wear[part]
		else:
			out[key] = wear[part]
	return out
