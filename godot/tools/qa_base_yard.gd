extends Node
## Yard snaps, traps, lights, gate side, wall shape, paint, and the trophy wall.
## godot --headless --path godot res://tools/qa_base_yard.tscn -- --no-signin

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Yard := preload("res://scripts/player_bases/base_yard.gd")
const Trophy := preload("res://scripts/player_bases/base_trophy.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const SAVE := "user://qa_base_yard.json"
const SKILL_SAVE := "user://qa_base_yard_skills.json"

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
	var spot := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	ok("a surface takes a core", bases.plant_core(spot), bases.last_error)
	if p.trading:
		p.trading.add_hardware(4000, "QA")
		p.trading.add_scrap(800, "QA")
	ok("walls go up", bases.place_or_upgrade("walls", -1), bases.last_error)
	ok("a generator goes in", bases.place_or_upgrade("generator", bases.snap_bay_for("generator")), bases.last_error)
	ok("a spike strip snaps to a perimeter post", bases.place_yard("spikes", 1), bases.last_error)
	ok("barbed wire snaps beside it", bases.place_yard("wire", 2), bases.last_error)
	ok("a propane trap snaps", bases.place_yard("propane", 8), bases.last_error)
	ok("a floodlight snaps", bases.place_yard("flood", 10), bases.last_error)
	ok("a wall panel snaps", bases.place_yard("wall", 14), bases.last_error)
	ok("a bench snaps in the yard", bases.place_yard("bench", 25), bases.last_error)
	ok("a crate snaps in a bay", bases.place_yard("crate", 32), bases.last_error)
	ok("a lamp snaps", bases.place_yard("lamp", 26), bases.last_error)
	ok("furniture does not snap to a wall post", not Yard.fits("bench", 1))
	ok("a turret does not snap in a bay", not Yard.fits("turret", 32))
	bases.toggle_yard_piece(3)
	ok("a floodlight switches", bases.yard[3]["on"] == false)
	bases.toggle_yard_piece(3)
	ok("and switches back on", bases.yard[3]["on"] != false)
	bases.cycle_gate_side()
	ok("the gate moves to another side", bases.gate_side == 1 and bases.gate_at() == 10, [bases.gate_side, bases.gate_at()])
	var gate := bases._root.get_node_or_null(^"Perimeter/Gate") as Node3D
	ok("the gate mesh stands on the new side", gate != null and gate.position.x > 10.0, gate.position if gate else "none")
	bases.shut_down = true
	bases._glow()
	var flood := bases._root.get_node_or_null(^"YardKit/Flood/Lamp") as Light3D
	ok("a yard flood goes out with the generator", flood != null and flood.visible == false)
	bases.shut_down = false
	bases._glow()
	ok("and comes back when it runs again", flood != null and flood.visible)
	bases.suffer([["y4", 400.0]])
	bases.suffer([["y4", 400.0]])
	ok("a broken wall panel no longer bars the way", bases.stage_of("y4") == 2 and bases.yard_bars().is_empty(), [bases.stage_of("y4"), bases.yard_bars()])
	bases.cycle_wall_shape()
	ok("the wall shape changes", bases.wall_shape == 1, bases.wall_shape)
	bases.cycle_paint()
	ok("paint cycles", bases.paint_i == 1)
	bases.cycle_sign()
	ok("a yard sign can be written", bases.sign_text != "")
	bases.note_pelt("bear_pelt")
	bases.note_pelt("deer_hide")
	bases.note_pelt("wolf_pelt")
	bases.note_pelt("boar_hide")
	bases.note_pelt("feathers")
	bases.note_find("Trophy Pike")
	bases.note_tier("Walls tier 1")
	ok("the trophy wall fills", bases.trophies.size() >= 7, bases.trophies)
	ok("hunt hides hang on the wall", bases.trophies.any(func(row: Dictionary) -> bool: return String(row.get("title", "")) == "Deer Hide")
		and bases.trophies.any(func(row: Dictionary) -> bool: return String(row.get("title", "")) == "Wolf Pelt")
		and bases.trophies.any(func(row: Dictionary) -> bool: return String(row.get("title", "")) == "Boar Hide")
		and bases.trophies.any(func(row: Dictionary) -> bool: return String(row.get("title", "")) == "Bundle of Feathers"), bases.trophies)
	ok("named infected get a name", Trophy.named_kill(_fake()) != "")
	var packed := Rules.clean(bases.pack())
	ok("the shared row keeps the yard", packed.get("yard", []).size() == bases.yard.size(), packed.get("yard"))
	ok("the shared row keeps the gate side", int(packed.get("gate_side", -1)) == bases.gate_side)
	ok("the shared row keeps trophies", packed.get("trophies", []).size() == bases.trophies.size())
	bases.save_state()
	var kept := bases.yard.size()
	bases.yard.clear()
	bases.trophies.clear()
	bases.gate_side = 0
	bases.load_state()
	ok("the yard survives a save", bases.yard.size() == kept, bases.yard.size())
	ok("trophies survive a save", bases.trophies.size() >= 3)
	ok("the gate side survives a save", bases.gate_side == 1)
	var attacks = bases.watch.attacks
	var spike := -1
	for i in bases.yard.size():
		if String(bases.yard[i].get("kind", "")) == "spikes":
			spike = int(bases.yard[i]["slot"])
			break
	var trap: Vector3 = bases.core_at() + (Yard.slot_at(spike)[0] as Vector3).rotated(Vector3.UP, bases._yaw)
	var out := (trap - bases.core_at()).slide(Vector3.UP).normalized()
	var way: Vector3 = attacks._trap_way(bases, trap + out * 4.0, bases.core_at())
	var beside: Vector3 = p.zone.to_local(way) if way.is_finite() else Vector3.INF
	ok("infected step round spikes on the way in", spike >= 0 and way.is_finite() and attacks._flat(beside, trap) > 1.2 and attacks._flat(beside, trap) < 5.0, [spike, beside, trap])
	bases.lift_yard(0)
	ok("a piece can be taken up", bases.yard.size() == kept - 1)
	if p:
		p.queue_free()
	await ticks(2)
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _fake() -> Node:
	var n := Node.new()
	n.set_meta("kind", 2)
	n.set_meta("variant", 0)
	n.set_meta("arena_id", 7)
	return n
