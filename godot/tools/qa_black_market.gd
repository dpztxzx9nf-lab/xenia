extends "res://tools/qa_open_world.gd"
## The Black Market, in the live world: stalls that are solid, on clear ground and the only place
## to trade; what each page sells and buys; that every purchase really arrives and is still there
## after a new start; and the Cash that changes hands.
## godot --headless --path godot res://tools/qa_black_market.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Market := preload("res://scripts/black_market/black_market.gd")
const Catalog := Market.Catalog
const Sites := Market.Sites
const Stall := Market.Stall
const Registry := Market.Registry
const ModSave := preload("res://scripts/weapon_mods/weapon_mod_save.gd")
const LifeSave := preload("res://scripts/wildlife/wildlife_save.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const PackSave := preload("res://scripts/vehicles/logistics_save.gd")
const ACCOUNT := "qa_black_market"
const BUILDS := "user://qa_market_builds.cfg"
const FILES: Array[String] = ["user://qa_market_mods.json", "user://qa_market_life.json", "user://qa_market_cash.json", "user://qa_market_pack.json", BUILDS, "user://xenia_career_qa_black_market.json"]

var m: Market


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(ACCOUNT)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	ModSave.path = FILES[0]
	LifeSave.path = FILES[1]
	TradeSave.path = FILES[2]
	PackSave.path = FILES[3]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	m = p.get_node_or_null(^"BlackMarket")
	ok("the open world has its Black Market", m != null)
	if m:
		clear_all()
		p.get_node("Wildlife")._loose = false
		_check_ground()
		await _check_stalls()
		await _check_key()
		await _check_parts()
		await _check_others()
		await _check_selling()
		await _check_letting_go()
		_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", FILES.all(func(path: String) -> bool: return not FileAccess.file_exists(path)))
	print("%s  qa_black_market  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path in FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func press() -> void:
	Input.action_press("interact")
	await ticks(2)
	await get_tree().process_frame
	Input.action_release("interact")
	await ticks(2)


func tap(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await ticks(2)


## Stand where a customer does, looking at the stall.
func go_to(stall: Stall) -> void:
	put(p.zone.to_local(stall.front()) + Vector3.UP * 0.1)
	await ticks(6)
	face(-stall.global_basis.z)
	await ticks(6)


func row(tab: String, id: String) -> Dictionary:
	for each in m.goods(tab):
		if each["id"] == id:
			return each
	return {}


func _check_ground() -> void:
	var field := Places.field()
	for each in Sites.SURFACE:
		var pad := field.poi(each[0])
		var at := Vector2(each[1], each[2])
		var spot := Places.flat([each[0], each[1], each[2]])
		var good := field.roads.gap_at(spot.x, spot.y) > 5.0 and field.slope_at(spot.x, spot.y) < 0.06 and Places.height_at(spot.x, spot.y) > 1.2
		for solid: Dictionary in PoiKits.build(field, pad).solids:
			if solid.has("points"):
				good = good and not Array(solid["points"]).any(func(corner: Vector3) -> bool: return Vector2(corner.x, corner.z).distance_to(at) < 2.4)
				continue
			var size: Vector3 = solid.get("size", Vector3.ONE * float(solid.get("radius", 0.5)) * 2.0)
			var into: Vector3 = (solid["xf"] as Transform3D).affine_inverse() * Vector3(at.x, (solid["xf"] as Transform3D).origin.y, at.y)
			good = good and not (absf(into.x) < size.x * 0.5 + 2.2 and absf(into.z) < size.z * 0.5 + 2.2)
		ok("the stall at %s stands on clear, level ground" % each[0], good, each)
	ok("one in the vault hub, one at the pod station, and several out in the open", m.stalls.size() == Sites.SURFACE.size() + 2 and Sites.SURFACE.size() >= 3, m.stalls.size())


func _check_stalls() -> void:
	for stall in m.stalls:
		await go_to(stall)
		var words: String = m.offered()
		ok("%s: a customer can stand there, and is asked in" % stall.title, "Trade at the Black Market" in words and p.player.is_on_floor(), [words, here()])
		# Walk straight at it.
		var before: Vector3 = stall.to_local(p.player.global_position)
		Input.action_press("move_forward")
		await ticks(70)
		Input.action_release("move_forward")
		var after: Vector3 = stall.to_local(p.player.global_position)
		ok("%s: the table is solid" % stall.title, after.z > 0.75 and absf(after.y) < 0.5, [before, after])
	var stall := m.stalls[0]
	ok("it has a lantern, a sign and weapons on its rack", stall.get_node_or_null(^"Lantern") is OmniLight3D and stall.get_node_or_null(^"Sign") != null and stall.find_children("Rack_*", "", false, false).size() == Stall.GUNS.size())
	ok("the lantern is one the world can put out", not (stall.get_node(^"Lantern") as OmniLight3D).shadow_enabled)
	var tris := 0
	for piece: MeshInstance3D in [stall.get_child(0), stall.get_child(1)]:
		tris += piece.mesh.surface_get_array_len(0) / 3
	ok("a stall is cheap to draw", tris < 9000, tris)


func _check_key() -> void:
	p.trading.cash = 5000
	p.player.equip_weapon("m4")
	put(town(-8, 0))
	await ticks(8)
	ok("away from a stall there is nothing to press", m.offered() == "" and m.stall_in_reach() == null, m.offered())
	ok("and nothing can be bought or opened", not m.trade("part:" + Registry.ACOG) and not m.open_at(m.stalls[0]) and p.trading.cash == 5000, p.trading.cash)
	await go_to(m.stalls[0])
	await press()
	ok("the key opens the trade at a stall", m.ui.is_open() and p.player.overlay_locked)
	ok("the screen names the Cash and the pages", m.ui._purse.text == "$5000" and m.ui._tabs.values().filter(func(tab: Control) -> bool: return tab.visible).size() == 6 and not m.ui._tabs[Catalog.SALE].visible and m.ui.buttons.size() == Catalog.CONTRABAND.size(), [m.ui._purse.text, m.ui.buttons.keys()])
	var tills: String = p.trading.prompt.offered()
	ok("nothing else wants the key meanwhile", tills == "" and p.trading.offered() == "Trading", [tills, p.trading.offered()])
	var held: String = p.player.weapon
	for code: Key in [KEY_TAB, KEY_O, KEY_2]:
		await tap(code)
	ok("the backpack, the skill tree and the hotbar wait until it is closed", m.ui.is_open() and p.player.overlay_locked and not p.hud.kit.bag.open and not p.skill_panel.open and p.player.weapon == held, [p.hud.kit.bag.open, p.skill_panel.open, p.player.weapon])


func _check_parts() -> void:
	var mods := p.get_node(^"WeaponMods")
	m.ui.show_tab(Catalog.PARTS)
	for id: String in [Registry.CAN, Registry.ACOG, Registry.RAIL, Registry.LONG_MAG]:
		var before: int = p.trading.cash
		m.ui.buttons["part:" + id].pressed.emit()
		await ticks(1)
		ok("%s: bought, paid for and bolted on" % id, mods.is_fitted("m4", id) and before - p.trading.cash == Catalog.PART_PRICES[id], [before, p.trading.cash])
		ok("%s: it cannot be bought twice" % id, not m.trade("part:" + id) and row(Catalog.PARTS, "part:" + id)["button"] == "OWNED")
	ok("the parts are what the weapon now is", WeaponBuild.suppressed("m4") and WeaponBuild.worn_id("m4", "optic") == "acog" and WeaponBuild.worn_id("m4", "side") == "laser" and WeaponBuild.mag_size("m4", 30) == 48)
	p.trading.cash = 10
	m.ui.refresh()
	ok("without the Cash it is not for sale", not m.trade("part:" + Registry.DRUM) and not mods.built("m4", Registry.DRUM) and p.trading.cash == 10 and m.ui.buttons["part:" + Registry.DRUM].disabled)
	p.player.equip_weapon("revolver")
	p.trading.cash = 5000
	ok("a part that does not fit is not sold", not m.trade("part:" + Registry.LONG_MAG) and p.trading.cash == 5000 and row(Catalog.PARTS, "part:" + Registry.LONG_MAG)["button"] == "DOES NOT FIT")
	# What was bought can be taken off and put back on at a bench.
	p.player.equip_weapon("m4")
	var bench := preload("res://scripts/weapon_mods/weapon_mod_bench_ui.gd").new()
	add_child(bench)
	m.ui.close()
	bench.open_for(p.player)
	ok("the bench lists what was bought", bench._buttons.has(Registry.ACOG) and bench.offer(Registry.ACOG) == ["Take off", true], bench._buttons.keys())
	bench.press(Registry.ACOG)
	ok("and takes it off", not mods.is_fitted("m4", Registry.ACOG) and mods.built("m4", Registry.ACOG))
	bench.press(Registry.ACOG)
	ok("and puts it back", mods.is_fitted("m4", Registry.ACOG))
	bench.close()
	bench.queue_free()
	await ticks(2)


func _check_others() -> void:
	var mods := p.get_node(^"WeaponMods")
	await go_to(m.stalls[0])
	await press()
	m.ui.show_tab(Catalog.BLUEPRINTS)
	var before: int = p.trading.cash
	var price := Catalog.blueprint_price(Registry.TORCH)
	ok("a blueprint is learned for good", m.trade("blueprint:" + Registry.TORCH) and mods.knows(Registry.TORCH) and before - p.trading.cash == price and not m.trade("blueprint:" + Registry.TORCH), before - p.trading.cash)
	m.ui.show_tab(Catalog.SUPPLIES)
	var pack: Market.Trunk = p.logistics.pack
	pack.slots.clear()
	before = p.trading.cash
	ok("fuel and a repair kit go into the field pack", m.trade("supply:fuel_can") and m.trade("supply:repair_kit") and pack.count("fuel_can") == 1 and pack.count("repair_kit") == 1 and before - p.trading.cash == 105, pack.pack_rows())
	while pack.room_for({"id": "fuel_can", "n": 1}) > 0:
		pack.add("fuel_can")
	before = p.trading.cash
	ok("a full pack costs nothing", not m.trade("supply:repair_kit") and p.trading.cash == before and row(Catalog.SUPPLIES, "supply:repair_kit")["button"] == "PACK FULL")
	pack.slots.clear()
	pack.add("fuel_can")
	p.logistics._changed()
	m.ui.show_tab(Catalog.SKINS)
	ok("the skin is not theirs yet", not Career.finish_unlocked("m4", "cobalt_arc"))
	before = p.trading.cash
	ok("a skin is unlocked and worn", m.trade("skin:cobalt_arc") and Career.finish_unlocked("m4", "cobalt_arc") and WeaponBuild.finish_of("m4") == "cobalt_arc" and before - p.trading.cash == Catalog.SKIN_PRICES["cobalt_arc"], WeaponBuild.finish_of("m4"))
	ok("for this weapon alone, and once", not Career.finish_unlocked("ak", "cobalt_arc") and not m.trade("skin:cobalt_arc"))
	for odd: String in ["", "part:", "part:nothing", "skin:nothing", "supply:ammo", "sell:nothing", "blueprint:" + Registry.ACOG, "cash:1"]:
		before = p.trading.cash
		ok("nonsense buys nothing: '%s'" % odd, not m.trade(odd) and p.trading.cash == before)


func _check_selling() -> void:
	var life := p.get_node(^"Wildlife")
	life.raw_meat = 4
	life.cooked_meat = 2
	life.pelts.clear()
	life.pelts["bear_pelt"] = 1
	life.pelts["rabbit_pelt"] = 3
	m.ui.show_tab(Catalog.SELL)
	var before: int = p.trading.cash
	ok("pelts sell for Cash", m.trade("sell:bear_pelt") and p.trading.cash - before == Catalog.worth("bear_pelt") and life.pelts["bear_pelt"] == 0, p.trading.cash - before)
	before = p.trading.cash
	ok("all of a kind at once", m.trade("sell:rabbit_pelt") and p.trading.cash - before == 3 * Catalog.worth("rabbit_pelt"))
	before = p.trading.cash
	ok("and so does meat", m.trade("sell:raw") and m.trade("sell:cooked") and life.raw_meat == 0 and life.cooked_meat == 0 and p.trading.cash - before == 4 * Catalog.worth("raw") + 2 * Catalog.worth("cooked"), p.trading.cash - before)
	before = p.trading.cash
	ok("nothing left sells for nothing", not m.trade("sell:raw") and not m.trade("sell:bear_pelt") and p.trading.cash == before)
	life.pelts["boar_hide"] = 2
	life.save()


func _check_letting_go() -> void:
	ok("the trade is still open", m.ui.is_open())
	p.player.take_damage(5.0)
	await ticks(3)
	ok("it shuts when they are hurt", not m.ui.is_open() and not p.player.overlay_locked)
	await go_to(m.stalls[1])
	await press()
	ok("the stalls out in the open trade as well", m.ui.is_open(), here())
	put(here() + Vector3(9, 0.2, 9))
	await ticks(4)
	ok("it shuts when they walk off", not m.ui.is_open() and not p.player.overlay_locked)
	await go_to(m.stalls[1])
	await press()
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	Input.parse_input_event(event)
	await ticks(3)
	ok("and on the way out by key", not m.ui.is_open())
	var off := InputEventAction.new()
	off.action = "ui_cancel"
	Input.parse_input_event(off)
	await ticks(2)


## Everything again, as a new start would read it.
func _check_disk() -> void:
	p.trading.save()
	var kept := ModSave.read(ModSave.owner_key())
	ok("the parts are kept", Registry.MARKET.all(func(id: String) -> bool: return id in kept["crafted"]["m4"] and id in kept["equipped"]["m4"]), kept["equipped"])
	ok("the blueprint is kept", Registry.TORCH in kept["unlocked"], kept["unlocked"])
	ok("the Cash is kept", int(TradeSave.read(TradeSave.owner_key())["cash"]) == p.trading.cash, p.trading.cash)
	ok("the pack is kept", "fuel_can" in FileAccess.get_file_as_string(PackSave.path))
	ok("the skin is kept", "cobalt_arc" in FileAccess.get_file_as_string(FILES[5]) and "cobalt_arc" in FileAccess.get_file_as_string(BUILDS))
	var life := p.get_node(^"Wildlife")
	life.pelts.clear()
	life.restore()
	ok("the pelts are kept", life.pelts.get("boar_hide", 0) == 2, life.pelts)
