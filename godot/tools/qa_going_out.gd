extends "res://tools/qa_open_world.gd"
## What makes it worth going out: holdout sites rest once they have paid, and the rig of a base
## stops when it is full and has to be emptied at home. The supply run has qa_supply_run.gd.
## godot --headless --path godot res://tools/qa_going_out.tscn -- --no-signin

const Holdouts := preload("res://scripts/poi_holdouts/poi_holdouts_manager.gd")
const Rest := preload("res://scripts/poi_holdouts/holdout_rest.gd")
const Loot := preload("res://scripts/poi_holdouts/holdout_loot.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")

const RESTS := "user://qa_going_out_rests.json"
const BASE := "user://qa_going_out_base.json"

var hold: Holdouts
var bases: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(23)
	WorldStimuli.reset()
	Career.use_qa_account("qa_going_out")
	Rest.path = RESTS
	BaseSave.path = BASE
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	hold = p.get_node("PoiHoldouts")
	bases = p.player_bases
	hold.fast = true
	await _check_rest()
	_check_base()
	await _check_rig()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	for path: String in [RESTS, BASE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _stand_at(i: int) -> void:
	var at := hold.generator_at(i)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.4, 0.12, 1.2))
	await ticks(16)


## Fights until `waves` of them are over.
func _fight(waves: int) -> void:
	while hold.running() and (hold.wave < waves or hold.phase == Holdouts.Phase.LIVE):
		hold.clear_wave()
		await ticks(6)


func _check_rest() -> void:
	await _stand_at(0)
	var before: int = p.trading.hardware
	ok("a holdout starts", hold.start(0, here()))
	await _fight(2)
	var two := Loot.wave_pay(1) + Loot.wave_pay(2)
	ok("two waves pay", p.trading.hardware - before == two, p.trading.hardware - before)
	hold.reset()
	await ticks(4)
	ok("a holdout that was not finished can be tried again at once", hold.start(0, here()))
	await _fight(2)
	ok("but the waves already paid pay nothing", p.trading.hardware - before == two and "Already paid" in hold.hud._small.text, [p.trading.hardware - before, hold.hud._small.text])
	await _fight(4)
	var all := two + Loot.wave_pay(3) + Loot.wave_pay(4) + Loot.FINISH_PAY
	ok("the rest pays as ever", hold.phase == Holdouts.Phase.DONE and p.trading.hardware - before == all, [hold.phase, p.trading.hardware - before, all])
	ok("with a crate", hold.open_crate(hold.crate_at()))
	await ticks(70)
	ok("then the site rests", not hold.start(0, here()) and hold.phase == Holdouts.Phase.IDLE)
	await look_for("READY AGAIN IN 20 MIN")
	ok("and says for how long, and where to go", "READY AGAIN IN 20 MIN" in hold.offered() and "Next ready:" in hold.hud.prompt.offered_detail(), [hold.offered(), hold.hud.prompt.offered_detail()])
	ok("so does its sign", "Ready in 20 min" in hold.views[0].get_node("Title").text, hold.views[0].get_node("Title").text)
	before = p.trading.hardware
	hold._start_alone(0)  # As if somebody else had.
	await _fight(4)
	ok("a friend's holdout here pays nothing yet, and leaves no crate", p.trading.hardware == before and hold.phase == Holdouts.Phase.IDLE and not hold.crate_at().is_finite(), [p.trading.hardware - before, hold.phase])
	var again := Rest.new()
	ok("leaving the game does not end the rest", again.left(&"main_street") > Rest.REST - 120 and again.left(&"camp") == 0, again.left(&"main_street"))
	await _stand_at(1)
	await look_for("START HOLDOUT GENERATOR")
	ok("another site is ready", hold.offered().ends_with("START HOLDOUT GENERATOR"), hold.offered())
	hold.rest.ahead = Rest.REST + 1
	await _stand_at(0)
	await look_for("START HOLDOUT GENERATOR")
	ok("twenty minutes later the first one is too", hold.offered().ends_with("START HOLDOUT GENERATOR") and hold.start(0, here()), hold.offered())
	hold.reset()


func _check_base() -> void:
	# As a base from before this is saved.
	BaseSave.write({"owner": "local", "planted": true, "at": BaseSave.pack_vec(Places.stand([&"camp", 48.0, 36.0])), "walls": 2, "stash_hardware": 75, "stash_scrap": 22,
		"bays": {"0": {"kind": "generator", "tier": 2}, "3": {"kind": "vault", "tier": 1}}})
	bases.load_state()
	bases._raise()
	ok("an old base keeps its stations and its vault", bases.tier_of("generator") == 2 and bases.walls_tier == 2 and bases.stash_hardware == 75 and bases.stash_scrap == 22)
	ok("its rig starts empty", bases.rig_hardware == 0.0 and bases.rig_scrap == 0.0)


func _check_rig() -> void:
	var purse := Vector2i(p.trading.hardware, p.trading.scrap)
	bases._run_rig(60.0)
	ok("the rig fills while its owner is away", absf(bases.rig_hardware - 2.0) < 0.01 and absf(bases.rig_scrap - 6.0) < 0.01, [bases.rig_hardware, bases.rig_scrap])
	ok("and pays nothing by itself", Vector2i(p.trading.hardware, p.trading.scrap) == purse)
	for i in 30:
		bases._run_rig(60.0)
	ok("it stops when it is full", bases.rig_full() and bases.rig_room() == Vector2i(30, 90) and is_equal_approx(bases.rig_hardware, 30.0) and is_equal_approx(bases.rig_scrap, 90.0), [bases.rig_hardware, bases.rig_scrap])
	ok("and says so once", Array(bases.prompt.toasts()).filter(func(line: String) -> bool: return "rig is full" in line).size() == 1, bases.prompt.toasts())
	bases.save_state()
	bases.rig_hardware = 0.0
	bases.load_state()
	ok("what is in it is saved", is_equal_approx(bases.rig_hardware, 30.0) and is_equal_approx(bases.rig_scrap, 90.0), bases.rig_hardware)
	var pad: Vector3 = bases.bay_spot(0)
	p._open_ground(pad + Vector3.UP * 0.12)
	put(pad + Vector3(1.6, 0.3, 0.0))
	await ticks(20)
	await look_for("Empty the Rig: 30 Hardware and 90 Scrap")
	ok("at the rig the key empties it", "Empty the Rig: 30 Hardware and 90 Scrap" in bases.offered(), [bases.offered(), here(), pad])
	Input.action_press("interact")
	await ticks(3)
	Input.action_release("interact")
	await ticks(4)
	ok("into the wallet", Vector2i(p.trading.hardware, p.trading.scrap) == purse + Vector2i(30, 90), [purse, p.trading.hardware, p.trading.scrap])
	ok("and it runs again", not bases.rig_full() and bases.rig_hardware < 1.0, bases.rig_hardware)
	# An upgrade halfway must not cost the XP of the minutes before it.
	bases.rig_minutes = 0.0
	bases.rig_hardware = 0.0
	bases.rig_scrap = 0.0
	bases._run_rig(300.0)
	bases._bays["0"]["tier"] = 3
	ok("an upgraded rig keeps what it held and the minutes it ran", bases.tier_of("generator") == 3 and is_equal_approx(bases.rig_hardware, 10.0) and is_equal_approx(bases.rig_minutes, 5.0), [bases.rig_hardware, bases.rig_minutes])
	var skills := SkillTrees.live()
	skills.xp = 0
	bases.empty_rig()
	ok("so it pays the XP of all five minutes", skills.xp == 5 * int(SkillTrees.XP["payout"]), skills.xp)
	bases._bays["0"]["tier"] = 2
	bases.builder.show_builder()
	ok("the builder shows how full it is", "Rig 0 of 30" in bases.builder._hardware.text, bases.builder._hardware.text)
	bases.builder.close()
