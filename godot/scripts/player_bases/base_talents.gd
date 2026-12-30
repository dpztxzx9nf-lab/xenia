extends RefCounted
## What the skill paths of the people who live in a base bring to it. Everybody brings one path,
## and the best of each path counts, so two who took different ones make the whole place stronger:
## a Gunsmith a tool wall, a Scavenger a supply shelf and a Fighter a training post.
##
## A base keeps it as {"who": {uid: [path, rank]}, "shelf": bundles}. `rank` is 1 to 3, see
## SkillTrees.rank().

const Kit := preload("res://scripts/map_kit.gd")
const Goods := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")

const PATHS: Array[String] = ["gunsmith", "scavenger", "fighter"]
const TITLES := {"gunsmith": "Tool Wall", "scavenger": "Supply Shelf", "fighter": "Training Post"}

## By rank, with what a base has without the path first.
const TURRETS: Array[float] = [1.0, 1.10, 1.20, 1.30]
const MENDING: Array[float] = [1.0, 0.85, 0.70, 0.55]
const BENCH: Array[float] = [1.0, 0.90, 0.80, 0.70]
const WALLS: Array[float] = [1.0, 1.10, 1.20, 1.30]
const SHELF: Array[int] = [0, 12, 24, 36]
const WORKOUT: Array[float] = [0.0, 600.0, 900.0, 1200.0]  # Seconds that it lasts.

## Where each stands, from the core, and which way it looks: round the core, where nothing else is.
const SPOTS := {
	"gunsmith": [Vector3(-3.6, 0, 0.4), PI * 0.5],
	"scavenger": [Vector3(3.6, 0, -0.5), -PI * 0.5],
	"fighter": [Vector3(0.7, 0, -4.0), 0.0],
}
const HALF := {"gunsmith": Vector2(1.0, 0.3), "scavenger": Vector2(0.95, 0.3), "fighter": Vector2(0.9, 0.5)}
const BOXES := {
	"gunsmith": AABB(Vector3(-1.0, 0.0, -0.25), Vector3(2.0, 2.1, 0.5)),
	"scavenger": AABB(Vector3(-0.95, 0.0, -0.28), Vector3(1.9, 1.9, 0.56)),
	"fighter": AABB(Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 2.0, 0.7)),
}
const BOARDS: Array[float] = [0.98, 0.5, 1.46]  # In the order they are filled.
const ON_BOARD := 12

const STEEL := Color("59636E")
const DARK := Color("333B44")
const WOOD := Color("9A6B3E")
const RED := Color("C8443A")
const HAZARD := Color("E8AE2C")
const CANVAS := Color("C9B98F")
const RUBBER := Color("23272C")


## What came from a save or from another game. Only the owner and the crew count.
static func clean(raw: Variant, owner: String, crew: Dictionary) -> Dictionary:
	var who := {}
	var shelf := 0
	if raw is Dictionary:
		if raw.get("who") is Dictionary:
			for uid: Variant in raw["who"]:
				var told := brought(raw["who"][uid])
				if uid is String and (uid == owner or crew.has(uid)) and not told.is_empty():
					who[uid] = told
		if ClanPass.number(raw.get("shelf")):
			shelf = clampi(int(raw["shelf"]), 0, SHELF[-1])
	return {"who": who, "shelf": shelf}


## [path, rank] as somebody says it, or [] for no path.
static func brought(told: Variant) -> Array:
	if told is not Array or (told as Array).size() != 2 or told[0] is not String or told[0] not in PATHS or not ClanPass.number(told[1]) or int(told[1]) < 1:
		return []
	return [told[0], clampi(int(told[1]), 1, 3)]


## The best rank of a path among those who live here. The crew only while the base is shared.
static func rank_of(kept: Dictionary, path: String, owner: String, shared: bool) -> int:
	var best := 0
	var who: Dictionary = kept.get("who", {})
	for uid: String in who:
		if who[uid][0] == path and (shared or uid == owner):
			best = maxi(best, int(who[uid][1]))
	return best


## What this player brings to where they live.
static func mine() -> Array:
	var skills := SkillTrees.live()
	var path := skills.path() if skills else ""
	return [path, skills.rank(path)] if path != "" else []


## What a rank of a path does here, in a line.
static func words(path: String, rank: int) -> String:
	match path:
		"gunsmith":
			return "Turrets hit %d%% harder. Parts and tuning cost %d%% less, repairs %d%%" % [roundi((TURRETS[rank] - 1.0) * 100.0), roundi((1.0 - BENCH[rank]) * 100.0), roundi((1.0 - MENDING[rank]) * 100.0)]
		"scavenger":
			return "Holds %d Supply Bundles for the whole clan" % SHELF[rank]
		"fighter":
			return "Walls hold %d%% more. A workout lasts %d minutes" % [roundi((WALLS[rank] - 1.0) * 100.0), int(WORKOUT[rank] / 60.0)]
	return ""


## Where a bundle lies on the shelf.
static func bundle_spot(i: int) -> Transform3D:
	var on := i % ON_BOARD
	var x := -0.7 + 0.28 * (on % 6)
	return Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.06 * sin(i * 7.0)), Vector3(x, BOARDS[i / ON_BOARD] + 0.02 + (0.0 if on < 6 else 0.19), 0.02 * sin(i * 3.0)))


# How they look. `paint` makes a color into paint on steel, or on wood with `true` after it.

static func draw(kit: Kit, path: String, rank: int, trim: Color, paint: Callable) -> void:
	match path:
		"gunsmith":
			_draw_tools(kit, rank, trim, paint)
		"scavenger":
			_draw_shelf(kit, rank, trim, paint)
		"fighter":
			_draw_post(kit, rank, trim, paint)


## A frame of posts with a perforated board on it, a narrow bench below and a small roof on top.
static func _draw_tools(kit: Kit, rank: int, trim: Color, paint: Callable) -> void:
	var dark: Color = paint.call(DARK)
	var steel: Color = paint.call(STEEL)
	var wood: Color = paint.call(WOOD, true)
	for x: float in [-0.96, 0.96]:
		kit.box(Vector3(x, 0.45, -0.18), Vector3(0.09, 3.3, 0.09), wood, Basis.IDENTITY, 0.01)
		kit.box(Vector3(x, 0.1, 0.16), Vector3(0.08, 1.5, 0.08), wood, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 0.86, 0.0), Vector3(2.06, 0.06, 0.48), wood, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.3, 0.0), Vector3(1.96, 0.04, 0.4), wood.darkened(0.12), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.46, -0.17), Vector3(1.84, 1.02, 0.03), paint.call(trim.lerp(STEEL, 0.55)), Basis.IDENTITY, 0.0)
	for y: float in [1.12, 1.32, 1.52, 1.72, 1.9]:
		for k in 11:
			kit.box(Vector3(-0.85 + k * 0.17, y, -0.153), Vector3(0.018, 0.018, 0.006), dark, Basis.IDENTITY, 0.0)
	var slope := Basis(Vector3.RIGHT, 0.16)
	kit.box(Vector3(0, 2.12, -0.04), Vector3(2.2, 0.035, 0.62), dark, slope, 0.0)
	# Spanners by size, two screwdrivers, a hammer and a saw. Each hangs from a hook.
	for k in 5:
		var x := -0.8 + k * 0.1
		var long := 0.34 - 0.035 * k
		kit.box(Vector3(x, 1.76 - long * 0.5, -0.14), Vector3(0.024, long, 0.014), steel, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(x, 1.76, -0.148), Vector3(x, 1.76, -0.13), 0.034, steel, 8)
		kit.tube(Vector3(x, 1.76 - long, -0.148), Vector3(x, 1.76 - long, -0.13), 0.028, steel, 8)
	kit.tube(Vector3(-0.12, 1.4, -0.12), Vector3(-0.12, 1.76, -0.12), 0.017, wood, 8, 0.013)
	kit.box(Vector3(-0.12, 1.78, -0.12), Vector3(0.16, 0.05, 0.045), dark, Basis.IDENTITY, 0.008)
	kit.box(Vector3(0.24, 1.66, -0.14), Vector3(0.42, 0.1, 0.008), dark, Basis(Vector3.BACK, -0.08), 0.0)
	kit.box(Vector3(0.5, 1.66, -0.14), Vector3(0.12, 0.13, 0.03), wood, Basis(Vector3.BACK, -0.08), 0.012)
	for k in 2:
		kit.tube(Vector3(0.74 + k * 0.1, 1.48, -0.13), Vector3(0.74 + k * 0.1, 1.64, -0.13), 0.007, steel, 6)
		kit.tube(Vector3(0.74 + k * 0.1, 1.64, -0.13), Vector3(0.74 + k * 0.1, 1.75, -0.13), 0.019, paint.call(RED if k else HAZARD), 8)
	# A vice on the bench, and a box of parts.
	kit.box(Vector3(-0.68, 0.94, 0.1), Vector3(0.16, 0.1, 0.18), dark, Basis.IDENTITY, 0.012)
	for z: float in [0.05, 0.15]:
		kit.box(Vector3(-0.68, 1.02, z), Vector3(0.18, 0.09, 0.035), steel, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.6, 0.95, 0.04), Vector3(0.42, 0.13, 0.22), paint.call(RED), Basis.IDENTITY, 0.012)
	kit.tube(Vector3(0.48, 1.04, 0.04), Vector3(0.72, 1.04, 0.04), 0.012, dark, 6)
	if rank > 1:
		# Bins of screws, and a case of dies under the bench.
		for k in 6:
			kit.box(Vector3(-0.1 + k * 0.17, 1.2, -0.09), Vector3(0.14, 0.09, 0.12), paint.call([RED, HAZARD, trim][k % 3]), Basis.IDENTITY, 0.008)
		kit.box(Vector3(-0.42, 0.42, 0.0), Vector3(0.6, 0.2, 0.32), paint.call(Color("66704A")), Basis.IDENTITY, 0.015)
		for x: float in [-0.58, -0.26]:
			kit.box(Vector3(x, 0.46, 0.168), Vector3(0.05, 0.06, 0.014), steel, Basis.IDENTITY, 0.0)
	if rank > 2:
		# A drill press, and barrels standing ready under the bench.
		kit.box(Vector3(0.12, 0.905, 0.04), Vector3(0.24, 0.03, 0.3), dark, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(0.12, 0.9, -0.06), Vector3(0.12, 1.42, -0.06), 0.024, steel, 10)
		kit.box(Vector3(0.12, 1.38, 0.03), Vector3(0.13, 0.15, 0.26), paint.call(Color("66704A")), Basis.IDENTITY, 0.02)
		kit.tube(Vector3(0.12, 1.12, 0.1), Vector3(0.12, 1.3, 0.1), 0.012, steel, 8, 0.02)
		kit.tube(Vector3(0.18, 1.36, 0.08), Vector3(0.32, 1.42, 0.12), 0.009, dark, 6)
		for k in 4:
			kit.tube(Vector3(0.36 + k * 0.13, 0.36, 0.02), Vector3(0.36 + k * 0.13, 0.36, 0.02) + Vector3(0.02, 0.44, -0.08), 0.019, dark, 8)


## A steel rack bolted to four posts, with a board for every dozen bundles.
static func _draw_shelf(kit: Kit, rank: int, trim: Color, paint: Callable) -> void:
	var steel: Color = paint.call(STEEL)
	var dark: Color = paint.call(DARK)
	for x: float in [-0.92, 0.92]:
		for z: float in [-0.23, 0.23]:
			kit.box(Vector3(x, 0.38, z), Vector3(0.05, 3.0, 0.05), steel, Basis.IDENTITY, 0.0)
		for y: float in [0.3, 1.2]:
			kit.tube(Vector3(x, y, -0.23), Vector3(x, y + 0.55, 0.23), 0.012, dark, 6)
	for k in 3:
		if k >= rank:
			break
		kit.box(Vector3(0, BOARDS[k], 0), Vector3(1.86, 0.035, 0.5), paint.call(WOOD, true), Basis.IDENTITY, 0.0)
		for z: float in [-0.25, 0.25]:
			kit.box(Vector3(0, BOARDS[k] - 0.01, z), Vector3(1.88, 0.07, 0.022), paint.call(trim), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.9, 0), Vector3(2.02, 0.03, 0.64), dark, Basis(Vector3.RIGHT, 0.08), 0.0)
	# A crate on the ground below, and a white board with a red cross, for whoever needs it in a hurry.
	kit.box(Vector3(-0.42, 0.17, 0), Vector3(0.62, 0.3, 0.38), paint.call(WOOD, true), Basis.IDENTITY, 0.01)
	for y: float in [0.08, 0.26]:
		kit.box(Vector3(-0.42, y, 0.195), Vector3(0.64, 0.07, 0.016), paint.call(WOOD.lightened(0.1), true), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.66, 1.76, 0.262), Vector3(0.26, 0.2, 0.014), paint.call(Color("F2EDE0")), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.66, 1.76, 0.271), Vector3(0.13, 0.04, 0.006), paint.call(RED), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.66, 1.76, 0.271), Vector3(0.04, 0.13, 0.006), paint.call(RED), Basis.IDENTITY, 0.0)


## A post sunk in the ground with padding laced round it, on boards that keep the mud off.
static func _draw_post(kit: Kit, rank: int, trim: Color, paint: Callable) -> void:
	var wood: Color = paint.call(WOOD, true)
	var dark: Color = paint.call(DARK)
	kit.box(Vector3(0, 0.45, 0), Vector3(0.2, 3.1, 0.2), wood, Basis.IDENTITY, 0.02)
	for k in 5:
		kit.box(Vector3(-0.56 + k * 0.28, 0.0, 0.34), Vector3(0.26, 0.12, 1.24), wood.darkened(0.06 * (k % 3)), Basis.IDENTITY, 0.01)
	# The padding, its straps and the target painted on it.
	kit.tube(Vector3(0, 0.62, 0), Vector3(0, 1.62, 0), 0.2, paint.call(CANVAS, true), 16)
	for y: float in [0.72, 1.12, 1.52]:
		kit.tube(Vector3(0, y - 0.025, 0), Vector3(0, y + 0.025, 0), 0.207, dark, 16)
	kit.box(Vector3(0, 1.32, 0.2), Vector3(0.16, 0.16, 0.012), paint.call(RED), Basis(Vector3.BACK, PI * 0.25), 0.0)
	kit.box(Vector3(0, 0.92, 0.2), Vector3(0.13, 0.13, 0.012), paint.call(RED), Basis(Vector3.BACK, PI * 0.25), 0.0)
	# Arms to train a guard on.
	for row: Array in [[1.74, 0.5], [1.46, -0.45]]:
		kit.tube(Vector3(0, row[0], 0.06), Vector3(row[1], row[0] + 0.03, 0.34), 0.034, wood.lightened(0.05), 8, 0.024)
	kit.box(Vector3(0, 2.03, 0), Vector3(0.24, 0.05, 0.24), paint.call(trim), Basis.IDENTITY, 0.0)
	if rank > 1:
		# Weights: two short bars and a plate.
		for k in 2:
			var at := Vector3(0.66, 0.13, 0.1 + k * 0.34)
			kit.tube(at - Vector3(0.14, 0, 0), at + Vector3(0.14, 0, 0), 0.014, paint.call(STEEL), 8)
			for x: float in [-0.13, 0.13]:
				kit.tube(at + Vector3(x - 0.03, 0, 0), at + Vector3(x + 0.03, 0, 0), 0.075 + 0.015 * k, dark, 12)
	if rank > 2:
		# Tires to step through, and a rope coiled on the post.
		for k in 3:
			var at := Vector3(-0.72, 0.1 + 0.19 * k, -0.02 + 0.02 * k)
			for i in 12:
				var a := TAU * i / 12.0
				var b := TAU * (i + 1) / 12.0
				kit.tube(at + Vector3(cos(a), 0, sin(a)) * 0.22, at + Vector3(cos(b), 0, sin(b)) * 0.22, 0.092, paint.call(RUBBER), 8)


## What cannot be walked through: [size, middle].
static func solids(path: String) -> Array:
	match path:
		"gunsmith":
			return [[Vector3(2.06, 0.95, 0.5), Vector3(0, 0.45, 0)], [Vector3(2.0, 1.2, 0.12), Vector3(0, 1.5, -0.18)]]
		"scavenger":
			return [[Vector3(1.94, 1.9, 0.54), Vector3(0, 0.95, 0)]]
	return [[Vector3(0.42, 2.0, 0.42), Vector3(0, 1.0, 0)]]
