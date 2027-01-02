extends Node
## Snap-grid rooms: pieces, materials, stories, save, and the shared row.
## godot --headless --path godot res://tools/qa_base_frame.tscn -- --no-signin

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Frame := preload("res://scripts/player_bases/base_frame.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const SAVE := "user://qa_base_frame.json"
const SKILL_SAVE := "user://qa_base_frame_skills.json"

var fails := 0
var p: Node3D
var bases: Bases


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wipe() -> void:
	Save.path = SAVE
	SkillTrees.save_override = SKILL_SAVE
	for path: String in [SAVE, SKILL_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	ok("player bases boot", bases != null)
	if bases == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	var spot := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	ok("a surface takes a core", bases.plant_core(spot), bases.last_error)
	if p.trading:
		p.trading.add_hardware(4000, "QA")
		p.trading.add_scrap(800, "QA")
	ok("a camp has one story", Frame.stories(Tiers.CAMP) == 1)
	ok("a compound has two", Frame.stories(Tiers.COMPOUND) == 2)
	ok("a fortress has three", Frame.stories(Tiers.FORTRESS) == 3)
	ok("sheet metal waits for Outpost", not Frame.lets_mat(Tiers.CAMP, "sheet") and Frame.lets_mat(Tiers.OUTPOST, "sheet"))
	ok("concrete waits for Compound", not Frame.lets_mat(Tiers.OUTPOST, "concrete") and Frame.lets_mat(Tiers.COMPOUND, "concrete"))
	ok("concrete holds longer than wood", Frame.hp_of("wall", "concrete") > Frame.hp_of("wall", "wood"))
	ok("a floor snaps on the ground", bases.place_frame({"kind": "floor", "x": 1, "z": 1, "y": 0, "turn": 0, "mat": "wood"}), bases.last_error)
	ok("a wall snaps on an edge", bases.place_frame({"kind": "wall", "x": 1, "z": 1, "y": 0, "turn": 0, "mat": "wood"}), bases.last_error)
	ok("a doorway snaps beside it", bases.place_frame({"kind": "door", "x": 1, "z": 1, "y": 0, "turn": 1, "mat": "wood"}), bases.last_error)
	ok("a window snaps", bases.place_frame({"kind": "window", "x": 1, "z": 1, "y": 0, "turn": 2, "mat": "wood"}), bases.last_error)
	ok("the same edge refuses a second wall", not bases.place_frame({"kind": "wall", "x": 1, "z": 1, "y": 0, "turn": 0, "mat": "wood"}))
	bases.rank = Tiers.CAMP
	bases.frame_mat = "concrete"
	ok("a camp cannot raise concrete", not bases.place_frame({"kind": "wall", "x": 2, "z": 1, "y": 0, "turn": 0, "mat": "concrete"}), bases.last_error)
	ok("a camp cannot raise stairs", not Frame.lets_kind(Tiers.CAMP, "stair"))
	bases.rank = Tiers.OUTPOST
	ok("a gate snaps at Outpost", bases.place_frame({"kind": "gate", "x": 1, "z": 1, "y": 0, "turn": 3, "mat": "sheet"}), bases.last_error)
	ok("a firing port snaps", bases.place_frame({"kind": "port", "x": 2, "z": 1, "y": 0, "turn": 1, "mat": "sheet"}), bases.last_error)
	ok("a bed snaps on the floor", bases.place_frame({"kind": "bed", "x": 1, "z": 1, "y": 0, "turn": 0, "mat": "wood"}), bases.last_error)
	ok("a bed adds a place to sleep", bases.beds() >= 2, bases.beds())
	ok("storage snaps", bases.place_frame({"kind": "store", "x": 1, "z": 2, "y": 0, "turn": 0, "mat": "wood"}) or bases.place_frame({"kind": "floor", "x": 1, "z": 2, "y": 0, "turn": 0, "mat": "wood"}) and bases.place_frame({"kind": "store", "x": 1, "z": 2, "y": 0, "turn": 0, "mat": "wood"}), bases.last_error)
	bases.rank = Tiers.COMPOUND
	ok("an upper floor needs support", not bases.place_frame({"kind": "floor", "x": 3, "z": 3, "y": 1, "turn": 0, "mat": "concrete"}))
	ok("stairs snap on the ground floor", bases.place_frame({"kind": "stair", "x": 1, "z": 1, "y": 0, "turn": 0, "mat": "wood"}), bases.last_error)
	ok("an upper floor snaps over the stairs", bases.place_frame({"kind": "floor", "x": 1, "z": 1, "y": 1, "turn": 0, "mat": "concrete"}), bases.last_error)
	ok("a roof snaps on that floor", bases.place_frame({"kind": "roof", "x": 1, "z": 1, "y": 1, "turn": 0, "mat": "concrete"}), bases.last_error)
	ok("a generator goes in", bases.place_or_upgrade("generator", bases.snap_bay_for("generator")), bases.last_error)
	var bay := bases._bay_with("generator")
	ok("a station moves onto the grid", bases.place_frame({"kind": "bay", "x": 1, "z": 1, "y": 0, "turn": 0, "mat": "wood", "bay": bay}), bases.last_error)
	ok("the station stands on that cell", Frame.bay_spot(bases.frame, bay).is_finite())
	var wall := -1
	for i in bases.frame.size():
		if String(bases.frame[i]["kind"]) == "wall":
			wall = i
			break
	ok("a frame wall is a part that can wear", wall >= 0 and bases.part_hp("f%d" % wall) > 0.0)
	bases.suffer([["f%d" % wall, 40.0]])
	ok("a blow wears the wall", float(bases.wear.get("f%d" % wall, 0.0)) > 0.0, bases.wear.get("f%d" % wall, 0.0))
	var gate := -1
	for i in bases.frame.size():
		if String(bases.frame[i]["kind"]) == "gate":
			gate = i
			break
	ok("a shut gate bars the way", gate >= 0 and bases.yard_bars().any(func(bar: Array) -> bool: return String(bar[2]) == "f%d" % gate))
	bases.toggle_frame(gate)
	ok("an open gate is a gap", bases.gaps().size() > 0 and not bases.yard_bars().any(func(bar: Array) -> bool: return String(bar[2]) == "f%d" % gate))
	ok("the frame stands in the compound", bases._root != null and bases._root.get_node_or_null(^"Frame") != null)
	var packed := Rules.clean(bases.pack())
	ok("the shared row keeps the frame", packed.get("frame", []).size() == bases.frame.size(), packed.get("frame", []).size())
	bases.save_state()
	var kept := bases.frame.size()
	bases.frame.clear()
	bases.load_state()
	ok("the frame survives a save", bases.frame.size() == kept, bases.frame.size())
	bases.lift_frame(0)
	ok("a piece can be taken up", bases.frame.size() == kept - 1)
	if p:
		p.queue_free()
	await ticks(2)
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))
