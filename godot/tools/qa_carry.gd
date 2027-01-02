extends "res://tools/qa_aim_use.gd"
## Weapons and plates by weight: what fits, what is refused, what the skill tree adds, and how a
## player with many weapons gets at each of them.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_carry.tscn -- --no-signin [--only=<part>] [--shots=<folder>]
## The parts: numbers, limit, ground, others, keys, sheet, looks, kit. "others" goes on from "ground" and that from "limit".

const Bag := preload("res://scripts/hud/tactical_bag.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Sheet := preload("res://scripts/hud/backpack_sheet.gd")
const SAVE := "user://qa_carry.json"

var skills: SkillTrees
var me: Node
var pack: RefCounted
var kit: Node


func _ready() -> void:
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if shots != "":
		RenderingServer.render_loop_enabled = false
	seed(5)
	SkillTrees.save_override = SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for group in p._packs:
		group["rest"] = 99999.0
	clear_all()
	await ticks(60)
	skills = p.skill_trees
	me = p.player
	pack = p.logistics.pack
	kit = p.hud.kit
	_bare()
	for part in ["numbers", "limit", "ground", "others", "keys", "sheet", "looks", "kit"]:
		if only in ["", part]:
			await call("_check_" + part)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _bare() -> void:
	for kind: String in me.owned_weapons.duplicate():
		if kind != DevMode.STARTER:
			me.drop_weapon(kind)
	pack.slots.clear()
	_know(0)
	skills._rebuild_mods()
	skills.tick_world()
	kit.bag.sync()


## As many skills as that, which do nothing by themselves.
func _know(count: int) -> void:
	skills.unlocked.clear()
	for i in count:
		skills.unlocked.append("old_%d" % i)


func _lay(gun: String, tier := 0) -> Pickup:
	return p.loot.drop_weapon(p.loot.to_local(me.global_position + Vector3(4, 0, 0)), gun, tier)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.01


func _check_numbers() -> void:
	var missing := Weapons.ORDER.filter(func(kind: String) -> bool: return kind != "" and not Carry.POUNDS.has(kind))
	ok("every weapon has a weight", missing.is_empty(), missing)
	ok("a new player lifts 80 lb, with 24 slots", _near(Carry.limit(), 80.0) and pack.capacity == 24, [Carry.limit(), pack.capacity])
	ok("empty hands keep the usual pace", is_equal_approx(Carry.pace(0.0), 1.0))
	ok("a full pack is only a little slower", Carry.pace(1.0) > 0.92 and Carry.pace(1.0) < 0.96, Carry.pace(1.0))
	ok("even over the limit the slow stays small", Carry.pace(1.4) >= 0.92, Carry.pace(1.4))
	_know(10)
	ok("ten skills add 20 lb", _near(Carry.limit(), 100.0), Carry.limit())
	_know(98)
	ok("skills stop adding at 60 lb", _near(Carry.limit(), 140.0), Carry.limit())
	_know(28)
	skills.unlocked.append_array(["trail_pack", "apex_hunter"] as Array[String])
	skills._rebuild_mods()
	skills.tick_world()
	ok("both perks add 50 lb and 12 slots", _near(Carry.limit(), 190.0) and pack.capacity == 36 and kit.bag.room() == 36, [Carry.limit(), pack.capacity])
	_bare()


func _check_limit() -> void:
	for kind: String in ["m4", "ak", "scar", "mossberg", "bolt", "deagle"]:
		ok("%s is taken" % kind, p.loot.take(_lay(kind)) and kind in me.owned_weapons)
	ok("all of it weighs 53 lb", _near(me.carry.pounds(), 53.0), me.carry.words())
	ok("that is two thirds full", _near(me.carry.filled(), 53.0 / 80.0), me.carry.filled())
	ok("four plates fit on top", pack.add("armor", 9) == 4 and pack.count("armor") == 4 and pack.used() == 1, [pack.slots, me.carry.words()])
	var heavy := _lay("lmg_tan")
	ok("an LMG is too heavy and stays", not p.loot.take(heavy) and "lmg_tan" not in me.owned_weapons and is_instance_valid(heavy) and heavy in p.loot.loose)
	ok("a better M4 is no heavier", p.loot.take(_lay("m4", 3)) and me.loot_rarity_of("m4") == 3)
	_know(10)
	ok("ten skills later the LMG fits", p.loot.take(heavy) and "lmg_tan" in me.owned_weapons, me.carry.words())
	_know(0)
	ok("nothing is lost over the limit", me.carry.left() < 0.0 and me.carry.plates_fit() == 0 and me.owned_weapons.size() == 8 and pack.count("armor") == 4)


func _check_ground() -> void:
	me._ammo["ak"]["mag"] = 7
	me._ammo["ak"]["reserve"] = 11
	me.wear.dirt["ak"] = 0.7
	var lying: int = p.loot.loose.size()
	ok("an AK is put down", kit.bag.drop_gun("ak") and "ak" not in me.owned_weapons and p.loot.loose.size() == lying + 1)
	ok("and is not remembered as carried", "ak" not in DevMode.carried())
	kit.bag.drop_gun("lmg_tan")
	ok("it comes back with the rounds it had", p.loot.take(p.loot.loose[lying]) and me._ammo["ak"]["mag"] == 7 and me._ammo["ak"]["reserve"] == 11, me._ammo["ak"])
	ok("and as dirty as it was", _near(me.wear.of("ak"), 0.7), me.wear.dirt)
	var box := Bag.Trunk.new(2)
	p.logistics.stow_weapon(box, "ak")
	box.load_rows(JSON.parse_string(JSON.stringify(box.pack_rows())))
	ok("a trunk does not clean it either", me.wear.of("ak") == 0.0 and p.logistics.withdraw(box, 0) and _near(me.wear.of("ak"), 0.7), me.wear.dirt)
	ok("the starting pistol stays", not kit.bag.drop_gun(DevMode.STARTER))
	kit.bag.sync()
	kit.bag.drop(kit.bag._find_id(["armor"] as Array[String]))
	ok("plates are put down one by one", pack.count("armor") == 3, pack.slots)


func _check_others() -> void:
	_know(0)
	var trunk := Bag.Trunk.new(6)
	trunk.put({"id": "weapon", "n": 1, "weapon": "cal50", "rarity": 2, "mag": 3, "reserve": 5})
	trunk.put({"id": "armor", "n": 8})
	ok("a trunk holds eight plates", trunk.count("armor") == 8)
	ok("a .50 in a trunk is too heavy", not p.logistics.withdraw(trunk, 0) and trunk.used() == 2)
	ok("a gun that is not in hand can be stowed", p.logistics.stow_weapon(trunk, "bolt") and "bolt" not in me.owned_weapons and trunk.used() == 3)
	p.logistics.withdraw(trunk, 1)
	ok("only the plates that can be lifted come out", trunk.count("armor") == 8 - (pack.count("armor") - 3) and me.carry.left() < Carry.PLATE and me.carry.left() >= 0.0, [pack.count("armor"), me.carry.words()])
	p.stash.stash.append({"weapon": "cal50", "rarity": 0, "mag": 1, "reserve": 1})
	var banked: int = p.stash.stash.size()
	ok("nor does one come out of a locker", not p.stash.withdraw(banked - 1) and p.stash.stash.size() == banked)
	p.stash.stash.pop_back()
	_bare()


func _press(key: Key, seconds := 0.05) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(ceili(seconds * 60.0) if down else 4)


func _pad(button: JoyButton, seconds := 0.05) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(ceili(seconds * 60.0) if down else 4)


func _check_keys() -> void:
	_know(30)
	for kind: String in ["ak", "deagle", "machete", "crowbar", "scar", "m4"]:
		me.take_weapon(kind, 1)
	await ticks(10)
	var bag: Bag = kit.bag
	ok("the last one found is in slot 1", bag.primary == "m4" and me.weapon == "m4", [bag.primary, bag.secondary, bag.melee])
	ok("the others are spare", bag.spares().size() == 4, bag.spares())
	await _press(KEY_1)
	ok("1 again brings up the next long gun", me.weapon == "ak" and bag.primary == "ak", me.weapon)
	await _press(KEY_1)
	await _press(KEY_1)
	ok("and goes round", me.weapon == "m4", me.weapon)
	await _press(KEY_2)
	var first: String = me.weapon
	await _press(KEY_2)
	ok("2 goes through the sidearms", first in Bag.PISTOLS and me.weapon in Bag.PISTOLS and me.weapon != first, [first, me.weapon])
	await _press(KEY_3)
	var blade: String = me.weapon
	await _press(KEY_3)
	ok("3 goes through what one swings", Weapons.is_melee(blade) and Weapons.is_melee(me.weapon) and me.weapon != blade, [blade, me.weapon])
	await _press(KEY_1)
	ok("1 comes back to the same long gun", me.weapon == "m4", me.weapon)
	var wheel: CanvasLayer = p.hud.wheel
	for way: String in ["1", "Y"]:
		var on_pad := way == "Y"
		var event: InputEvent
		if on_pad:
			event = InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_Y
		else:
			event = InputEventKey.new()
			event.physical_keycode = KEY_1
		event.pressed = true
		Input.parse_input_event(event)
		await ticks(24)
		ok("holding %s shows every weapon" % way, wheel.visible and wheel.guns and wheel.items.size() == me.owned_weapons.size(), wheel.items)
		var goal := "scar" if on_pad else "deagle"
		wheel._go(wheel.items.find(goal))
		if shots != "":
			await shot("wheel_" + way)
		event = event.duplicate()
		event.pressed = false
		Input.parse_input_event(event)
		await ticks(6)
		ok("letting go of %s holds the chosen one" % way, not wheel.visible and me.weapon == goal, me.weapon)
	await _pad(JOY_BUTTON_Y)
	ok("a tap on Y still goes to the next slot", bag.active == 1, bag.active)
	wheel.open(KEY_X)
	ok("X still shows the gadgets, not weapons", not wheel.guns and wheel.items == wheel.ORDER.filter(wheel.carried), wheel.items)
	wheel.close(false)


func _check_sheet() -> void:
	_know(30)
	for kind: String in ["ak", "deagle", "machete", "crowbar", "scar", "m4"]:
		me.take_weapon(kind, 1)
	await ticks(10)
	var bag: Bag = kit.bag
	pack.add("armor", 3)
	pack.add("medkit", 2)
	pack.add("steel", 9)
	kit._open_pack()
	await ticks(30)
	var sheet: Sheet = kit.sheet
	var spare := -1
	for i in sheet._cells.size():
		if sheet._cells[i]["kind"] == Sheet.Kind.SPARE and sheet._item(i)["weapon"] == "ak":
			spare = i
	ok("the sheet lists the spare weapons", spare >= 0 and sheet._spares.size() == bag.spares().size(), sheet._spares)
	sheet._choose(0)
	sheet.step(Vector2.DOWN)
	ok("a stick goes down from the hands to them", sheet._cells[sheet.at]["kind"] == Sheet.Kind.SPARE)
	sheet._choose(spare)
	if shots != "":
		await shot("backpack")
	ok("E holds one", sheet.use_words(spare) == "Hold")
	sheet._grab = spare
	sheet._let_go(1)
	ok("let go over slot 2 it is there", bag.secondary == "ak" and me.weapon == "ak" and bag.active == 1, [bag.primary, bag.secondary])
	sheet.drop(1)
	ok("G puts the one in hand down", "ak" not in me.owned_weapons and me.weapon != "")
	for kind: String in Weapons.ORDER:
		if kind != "" and kind not in me.owned_weapons:
			me.owned_weapons.append(kind)
	_know(28)
	skills.unlocked.append_array(["trail_pack", "apex_hunter"] as Array[String])
	skills._rebuild_mods()
	skills.tick_world()
	kit._refresh(true)
	await ticks(5)
	var tall: float = sheet._tall * sheet._size_now()
	ok("the sheet fits the screen with everything there is", tall <= sheet.size.y and sheet._cells.all(func(cell: Dictionary) -> bool: return cell["box"].size.y > 20.0), [tall, sheet.size.y])
	if shots != "":
		await shot("backpack_most")
	kit._close_pack()
	_bare()


func _check_looks() -> void:
	_bare()
	me.take_weapon("cal50", 2)
	me.take_weapon("lmg_tan", 1)
	me.take_weapon("bolt", 1)
	var gun: Pickup = p.loot.drop_weapon(p.loot.to_local(me.global_position + Vector3(0, 0, -1.6)), "rpg", 2)
	await eyes(true)
	await ticks(90)
	await turn_to(gun.global_position)
	ok("the card says that it is too heavy", p.hud.get_tree().root.find_children("*", "", true, false).any(func(node: Node) -> bool: return node.get("_found") is Array and node._found.size() == 7 and String(node._found[6]).begins_with("Too heavy")))
	if shots != "":
		await shot("too_heavy")
	p.loot.loose.erase(gun)
	gun.queue_free()
	p.skill_panel.show_skills()
	await ticks(5)
	if shots != "":
		await shot("skills")
	p.skill_panel.close()
	await eyes(false)
	_bare()


func _check_kit() -> void:
	_know(0)
	var drops: Node = null
	for child in p.find_children("*", "", true, false):
		if child.has_method("snapshot_kit"):
			drops = child
	for kind: String in ["m4", "ak", "scar", "bolt"]:
		me.take_weapon(kind, 1)
	pack.add("armor", 5)
	var had: int = pack.count("armor")
	var all: Dictionary = drops.snapshot_kit()
	drops._strip_kit(all)
	ok("dying leaves only the pistol", me.owned_weapons == [DevMode.STARTER] and pack.count("armor") == 0, me.owned_weapons)
	for kind: String in ["lmg_tan", "rpg", "cal50"]:
		me.take_weapon(kind)
	drops._grant_kit(all)
	ok("their own kit comes back whole, however heavy", had == 5 and pack.count("armor") == 5 and me.owned_weapons.size() == 8 and me.carry.left() < 0.0, [pack.count("armor"), me.carry.words()])
	ok("and plates are weighed again", pack.add("armor") == 0)
