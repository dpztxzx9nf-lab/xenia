extends Node
## How much food fits on a player, and the pantry and the fridge at home: nobody loses food, what does
## not fit stays where it was, the sheet moves it, the stove cooks from it, and it is saved.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_pantry.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const KitSave := preload("res://scripts/survival/survival_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Rooms := preload("res://scripts/player_bases/player_base_rooms.gd")
const Larder := preload("res://scripts/player_bases/base_larder.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const SAVES := {"base": "user://qa_pantry_base.json", "kit": "user://qa_pantry_kit.json", "skills": "user://qa_pantry_skills.json"}
const MATE := "fedcba9876543210"

var fails := 0
var p: Node3D
var bases: Bases
var kit: Node
var wild: Node


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = maxf(p.player.health, 60.0)
		await get_tree().physics_frame


func _wipe() -> void:
	Save.path = SAVES["base"]
	KitSave.path = SAVES["kit"]
	SkillTrees.save_override = SAVES["skills"]
	for path: String in SAVES.values():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	_plain()
	Climate.hold(0.4)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	bases = p.player_bases
	kit = p.survival
	wild = p.get_node(^"Wildlife")
	_carrying()
	await _loot()
	await _patch()
	await _home()
	await _sheet()
	_stove()
	_mates()
	_saved()
	p.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _plain() -> void:
	var stock := {}
	ok("without a kitchen meat stays outside", Larder.act(stock, 1, {"raw_meat": 5, "potato": 5}) == {"potato": 5} and stock == {"potato": 5}, stock)
	ok("nothing without a home", Larder.act(stock, 0, {"potato": 1}).is_empty())
	ok("no more comes out than is in", Larder.act(stock, 2, {"potato": -9, "raw_meat": 3}) == {"potato": -5, "raw_meat": 3} and stock == {"raw_meat": 3}, stock)
	ok("it has an end", Larder.act(stock, 1, {"potato": 900})["potato"] == 200 and Larder.level(stock, 1, Larder.PANTRY) == 4, stock)
	ok("nonsense is thrown out", Larder.clean({"potato": NAN, "x": 3, "corn": -4, "canteen": 5, "tomato": 1e9, 7: 7, "fish": "3"}) == {"tomato": 999})
	ok("an old base has an empty one", Larder.clean(null).is_empty())
	ok("whoever lives there gets something plain", Larder.meal({"meat_potatoes": 2, "potato": 1, "raw_meat": 9, "fish": 2}) == "potato" and Larder.meal({"raw_meat": 9, "fish": 1}) == "" and Larder.meal({"bottled_water": 1, "potato": 1}, true) == "bottled_water")


func _carrying() -> void:
	kit.satchel.clear()
	kit.satchel.creel.fillets = 0
	wild.raw_meat = 0
	wild.cooked_meat = 0
	kit.satchel.add("potato", 20)
	ok("ten pounds of potatoes", is_equal_approx(kit.satchel.pounds(), 10.0) and not kit.satchel.full(), kit.satchel.pounds())
	kit.satchel.add("canteen", 5)
	wild.raw_meat = 10
	ok("meat counts, the canteen does not", is_equal_approx(kit.satchel.pounds(), 18.0), kit.satchel.pounds())
	ok("the last one may go over", kit.satchel.fits("raw_meat") == 9, kit.satchel.fits("raw_meat"))
	# Somebody who comes from before with far more than that.
	var old := {"food": {"potato": 99, "hearty_stew": 99, "corn": 99}, "bandages": 7}
	kit.satchel.load_state(old)
	wild.raw_meat = 20
	ok("an old save keeps every bit of it", kit.satchel.count("potato") == 99 and kit.satchel.count("hearty_stew") == 99 and kit.satchel.count("raw_meat") == 20 and kit.satchel.full() and kit.satchel.fits("corn") == 0, kit.satchel.pounds())
	ok("and can still eat it", kit.eat("hearty_stew") and kit.satchel.count("hearty_stew") == 98)
	kit.give_back("potato", 0)
	kit.satchel.clear()
	wild.raw_meat = 0


func _loot() -> void:
	var crates: Node = p.zone.loot if p.zone.get("loot") else p.find_child("*LootCrates*", true, false)
	if crates == null:
		ok("the crates are there", false)
		return
	var can := Pickup.new()
	add_child(can)
	can.which = "canned_food"
	can.setup(Pickup.Kind.FOOD, "", Vector3.ZERO, Vector3.ZERO, 0.0, 0.0)
	can.count = 2
	kit.satchel.add("canned_food", 25)
	var took: bool = crates.take(can)
	ok("a full pack leaves food on the ground", not took and kit.satchel.count("canned_food") == 25 and is_instance_valid(can) and not can.is_queued_for_deletion())
	kit.satchel.take("canned_food")
	took = crates.take(can)
	ok("with room it is taken whole", took and kit.satchel.count("canned_food") == 26, kit.satchel.words())
	await ticks(2)


func _patch() -> void:
	p.player.global_position = p.zone.to_global(Places.stand([&"main_street", 0.0, 0.0]) + Vector3.UP)
	await ticks(5)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)
	var bed: Node3D = get_tree().get_nodes_in_group(&"food_patches")[0]
	p.player.global_position = bed.to_global(Vector3(0, 0.4, 0))
	await ticks(6)
	await Facing.at(p, bed.to_global(Vector3(0, 0.1, 1.2)))
	await ticks(3)
	await _press()
	ok("nothing is picked with a full pack", kit.may_pick(p.water_spots._name_of(bed)) and kit.satchel.count("potato") == 0, Facing.said(p))
	kit.satchel.clear()
	await ticks(3)
	await _press()
	ok("with room it is", not kit.may_pick(p.water_spots._name_of(bed)) and kit.satchel.count("potato") == 2, kit.satchel.words())


func _press() -> void:
	Input.action_press("interact")
	await ticks(3)
	Input.action_release("interact")
	await ticks(3)


func _home() -> void:
	var spot := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70), Vector3(120, 0, -40)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)
	p.player.look_yaw = 0.0
	ok("a base is planted", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases._bays["8"] = {"kind": "home", "tier": 1}
	bases._raise()
	await ticks(4)
	ok("a cabin has a pantry and no fridge", await _go("pantry") and Rooms.fitting_boxes(1).size() == 3, Facing.said(p))
	bases._bays["8"] = {"kind": "home", "tier": 2}
	bases._raise()
	await ticks(4)


func _go(use: String) -> bool:
	var turn: float = Catalog.bay_turn(8) + bases._yaw
	p.player.global_position = p.zone.to_global(bases.bay_spot(8) + Rooms.uses(3)[use].rotated(Vector3.UP, turn) + Vector3.UP * 0.05)
	p.player.velocity = Vector3.ZERO
	await ticks(6)
	return await Facing.about(p, "Open the %s" % use.capitalize())


func _sheet() -> void:
	kit.satchel.clear()
	kit.satchel.add("potato", 30)
	kit.satchel.add("vegetable_soup", 3)
	wild.raw_meat = 12
	kit.satchel.creel.fish.assign([{"id": "bluegill", "kg": 0.2, "sick": false, "legend": ""}])
	kit.satchel.creel.fillets = 2
	var ui: Node = bases.larder_ui
	ok("the pantry is offered", await _go("pantry"), Facing.said(p))
	await _press()
	ok("and E opens it", ui.is_open() and ui.where == "pantry" and p.player.overlay_locked)
	ok("only what belongs there is in it", ui.buttons.keys() == ["m|potato"], ui.buttons.keys())
	ui.buttons["m|potato"].pressed.emit()
	ok("a click moves one", bases.larder == {"potato": 1} and kit.satchel.count("potato") == 29, bases.larder)
	ui._move("m|potato", true)
	ok("a right click the rest", bases.larder == {"potato": 30} and kit.satchel.count("potato") == 0, bases.larder)
	ui._move("s|potato", true)
	ok("out again goes what fits on somebody", kit.satchel.count("potato") + int(bases.larder.get("potato", 0)) == 30 and kit.satchel.full() and bases.larder.has("potato"), [bases.larder, kit.satchel.pounds()])
	ui.store_all()
	ok("the button puts it all away", bases.larder == {"potato": 30}, bases.larder)
	await _press()
	ok("E shuts it", not ui.is_open() and not p.player.overlay_locked)
	ok("the fridge is offered", await _go("fridge"), Facing.said(p))
	await _press()
	await ticks(30)
	ok("its door swings open", ui.is_open() and ui.where == "fridge" and absf(bases._fridge_door.rotation.y) > 1.5)
	var tree := SkillTrees.live()
	var known: Variant = tree.get("_meat") if tree else null
	ui.store_all()
	ok("meat, meals and fillets go in, a whole fish stays", bases.larder == {"potato": 30, "vegetable_soup": 3, "raw_meat": 12, "fish": 2} and wild.raw_meat == 0 and kit.satchel.creel.fish.size() == 1, bases.larder)
	await ticks(90)
	ui._move("s|raw_meat", true)
	await ticks(90)
	ok("taking meat out is no hunt", wild.raw_meat == 12 and not bases.larder.has("raw_meat"), [wild.raw_meat, known])
	ui.store_all()
	p.player.global_position += Vector3(0, 0, 9)
	await ticks(3)
	ok("walking off shuts it", not ui.is_open())
	await ticks(40)
	ok("and the door", bases._fridge_door.rotation.y == 0.0)
	var there: Node = bases._home
	ok("what is stored can be seen", there.get_node(^"PantryGoods").get_meta(&"level") > 0 and there.get_node(^"FridgeGoods").get_meta(&"level") > 0)


func _stove() -> void:
	kit.satchel.clear()
	kit.satchel.creel.fish.clear()
	kit.satchel.creel.fillets = 0
	wild.raw_meat = 0
	bases.larder = {"potato": 2, "raw_meat": 1, "tomato": 1}
	bases._offer_home(bases, "stove", "E", true)
	ok("the stove cooks from what is stored", kit.satchel.count("meat_potatoes") == 1 and bases.larder == {"potato": 1, "tomato": 1}, [bases.larder, kit.satchel.words()])
	bases.larder = {"potato": 1}
	kit.satchel.add("tomato", 1)
	bases._offer_home(bases, "stove", "E", true)
	ok("and from both together", kit.satchel.count("vegetable_soup") == 1 and bases.larder.is_empty() and kit.satchel.count("tomato") == 0, [bases.larder, kit.satchel.words()])
	kit.satchel.clear()
	kit.satchel.add("canned_food", 25)
	bases.larder = {"potato": 2, "raw_meat": 2}
	bases._offer_home(bases, "stove", "E", true)
	ok("with a full pack the meal goes in the fridge", kit.satchel.count("meat_potatoes") == 0 and bases.larder == {"potato": 1, "raw_meat": 1, "meat_potatoes": 1}, [bases.larder, kit.satchel.words()])
	kit.satchel.clear()
	kit.satchel.add("corn", 50)
	bases.larder = {"raw_meat": 150}
	bases._offer_home(bases, "stove", "E", true)
	ok("what is carried can be cooked with everything full", kit.satchel.count("roast_corn") == 1 and kit.satchel.count("corn") == 49 and bases.larder == {"raw_meat": 150}, kit.satchel.words())
	bases.larder = {"raw_meat": 150, "potato": 1}
	bases._offer_home(bases, "stove", "E", true)
	ok("what is stored cannot, and nothing is lost", kit.satchel.count("corn") == 49 and bases.larder == {"raw_meat": 150, "potato": 1}, bases.larder)
	bases._asked[999] = {"peer": -1, "what": "larder"}
	bases.larder = {"potato": 5}
	kit.satchel.clear()
	bases.larder_ui.open(bases, "pantry")
	bases.larder_ui._move("s|potato", true)
	ok("nothing more comes out until the last answer is there", bases.larder == {"potato": 5} and kit.satchel.count("potato") == 0)
	bases._asked.erase(999)
	bases.larder_ui.close()
	# The answer of a clan mate's game, when somebody was quicker.
	kit.satchel.clear()
	bases._food_moved(bases, {"potato": -1, "raw_meat": -1}, {"potato": -1}, "meat_potatoes", {"tomato": 1})
	ok("what was meant for a pot that fails comes back", kit.satchel.count("potato") == 1 and kit.satchel.count("tomato") == 1 and wild.raw_meat == 0 and kit.satchel.count("meat_potatoes") == 0, kit.satchel.words())
	bases._food_moved(bases, {"corn": 5}, {"corn": 2}, "", {})
	ok("and what finds no room", kit.satchel.count("corn") == 3, kit.satchel.words())
	bases.larder = {"meat_potatoes": 1, "corn": 2}
	ok("whoever lives there is served the plain food first", bases.serve() == "corn" and bases.larder == {"meat_potatoes": 1, "corn": 1}, bases.larder)


func _mates() -> void:
	bases.larder = {"potato": 4, "raw_meat": 6}
	bases.shared = true
	bases.crew = {MATE: "Ann"}
	var row := bases.pack()
	ok("everybody hears of it", row["larder"] == bases.larder and Rules.clean(JSON.parse_string(JSON.stringify(row)))["larder"] == bases.larder, row["larder"])
	var stranger: Dictionary = bases._answer(7, "0123456789abcdef", {"what": "larder", "n": 1, "food": {"potato": -4}})
	ok("a stranger gets nothing", not stranger["ok"] and bases.larder["potato"] == 4)
	var mate: Dictionary = bases._answer(7, MATE, {"what": "larder", "n": 2, "food": {"potato": -9.0, "corn": 3.0, "x": 5}})
	ok("a clan mate does", mate["ok"] and mate["food"] == {"potato": -4, "corn": 3} and bases.larder == {"raw_meat": 6, "corn": 3}, mate)
	var odd: Dictionary = bases._answer(7, MATE, {"what": "larder", "n": 3, "food": "all"})
	ok("nonsense moves nothing", odd["food"].is_empty() and bases.larder == {"raw_meat": 6, "corn": 3})
	bases.crew = {}


func _saved() -> void:
	bases.save_state()
	bases.larder = {}
	bases.load_state()
	ok("it is saved with the base", bases.larder == {"raw_meat": 6, "corn": 3}, bases.larder)
	bases._bays["8"]["tier"] = 1
	ok("a smaller home gives out what it cannot keep", Larder.act(bases.larder, 1, {"raw_meat": -6}) == {"raw_meat": -6})
