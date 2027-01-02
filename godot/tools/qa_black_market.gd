extends "res://tools/qa_open_world.gd"
## The Black Market, in the live world: stalls that are solid, on clear ground and the only place
## to trade; what is on the shelves and what they take for it; that every purchase really arrives and is still there
## after a new start; and the goods that change hands.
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
const Standing := preload("res://scripts/settlements/standing.gd")
const Regulars := preload("res://scripts/trade/regulars.gd")
const Barter := preload("res://scripts/trade/barter.gd")
const Bag := Market.Bag
const Stalls := Market.Stalls
const ACCOUNT := "qa_black_market"
const BUILDS := "user://qa_market_builds.cfg"
const FILES: Array[String] = ["user://qa_market_mods.json", "user://qa_market_life.json", "user://qa_market_cash.json", "user://qa_market_pack.json", BUILDS, "user://xenia_career_qa_black_market.json", "user://qa_market_standing.json"]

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
	Standing.path = FILES[6]
	Standing.read_again()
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
		await _check_trust()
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
	for i in 60:  # A place underground is still being put up when the game draws it too.
		if m.offered() != "":
			break
		await ticks(2)


## A table at the stall that they stand at.
func table() -> RefCounted:
	return m.ui.table if m.ui.is_open() else m.table_with(m.trader_of(m.stall_in_reach()))


func row(id: String) -> Dictionary:
	for each: Dictionary in table().shelf():
		if each["id"] == id:
			return each
	return {}


## Buys one thing with whatever it takes of hardware and comforts.
func buy(id: String) -> bool:
	var t := table()
	t.clear()
	t.want(id, 1)
	return t.theirs.has(id) and t.make_fair() and t.strike()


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
	p.trading.hardware = 500
	p.player.equip_weapon("m4")
	put(town(-8, 0))
	await ticks(8)
	ok("away from a stall there is nothing to press", m.offered() == "" and m.stall_in_reach() == null, m.offered())
	ok("and nothing can be opened", not m.open_at(m.stalls[0]))
	await go_to(m.stalls[0])
	await press()
	ok("the key opens the trade at a stall", m.ui.is_open() and p.player.overlay_locked)
	ok("the screen has all pages, and no flash sale", m.ui.pages() == ["Supplies", Catalog.RARE, Catalog.PARTS, Catalog.BLUEPRINTS, Catalog.SKINS] and m.ui.buttons.has("have hardware") and m.ui.buttons.has("want good:soap"), [m.ui.pages(), m.ui.buttons.keys()])
	var tills: String = p.trading.prompt.offered()
	ok("nothing else wants the key meanwhile", tills == "" and p.trading.offered() == "Trading", [tills, p.trading.offered()])
	var held: String = p.player.weapon
	for code: Key in [KEY_TAB, KEY_O, KEY_2]:
		await tap(code)
	ok("the backpack, the skill tree and the hotbar wait until it is closed", m.ui.is_open() and p.player.overlay_locked and not p.hud.kit.bag.open and not p.skill_panel.open and p.player.weapon == held, [p.hud.kit.bag.open, p.skill_panel.open, p.player.weapon])


func _check_parts() -> void:
	var mods := p.get_node(^"WeaponMods")
	m.ui.show_page(Catalog.PARTS)
	for id: String in [Registry.CAN, Registry.ACOG, Registry.RAIL, Registry.LONG_MAG]:
		var before: int = p.trading.hardware
		m.ui.buttons["want part:" + id].pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		ok("%s: nothing for nothing" % id, m.ui._verdict.text == "Lopsided" and m.ui._strike.disabled, m.ui._verdict.text)
		m.ui._fair.pressed.emit()
		ok("%s: one key makes it fair" % id, m.ui._verdict.text == "Fair" and not m.ui._strike.disabled, m.ui._verdict.text)
		m.ui._strike.pressed.emit()
		await ticks(1)
		ok("%s: traded for and bolted on" % id, mods.is_fitted("m4", id) and before - p.trading.hardware == Catalog.PART_PRICES[id] / 10, [before, p.trading.hardware])
		ok("%s: it can't be had twice" % id, not buy("part:" + id) and row("part:" + id)["why"] == "You have it")
	ok("the parts are what the weapon now is", WeaponBuild.suppressed("m4") and WeaponBuild.worn_id("m4", "optic") == "acog" and WeaponBuild.worn_id("m4", "side") == "laser" and WeaponBuild.mag_size("m4", 30) == 48)
	p.trading.hardware = 1
	ok("with too little it is not to be had", not buy("part:" + Registry.DRUM) and not mods.built("m4", Registry.DRUM) and p.trading.hardware == 1)
	table().clear()
	p.player.equip_weapon("revolver")
	p.trading.hardware = 500
	ok("a part that does not fit is not sold", not buy("part:" + Registry.LONG_MAG) and p.trading.hardware == 500 and row("part:" + Registry.LONG_MAG)["why"] == "Does not fit")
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
	var before: int = p.trading.hardware
	ok("a blueprint is learned for good", buy("blueprint:" + Registry.TORCH) and mods.knows(Registry.TORCH) and before - p.trading.hardware == Catalog.blueprint_price(Registry.TORCH) / 10 and not buy("blueprint:" + Registry.TORCH), before - p.trading.hardware)
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	ok("a bundle goes into the field pack", buy("pack:bundle") and pack.count("bundle") == 1, pack.pack_rows())
	while pack.room_for({"id": "fuel_can", "n": 1}) > 0:
		pack.add("fuel_can")
	before = p.trading.hardware
	ok("with a full pack nothing is taken or given", not buy("pack:road_flare") and p.trading.hardware == before and "full" in table().hitch(), table().hitch())
	table().put("pack:fuel_can", 1)
	ok("unless something out of it goes the other way", table().strike() and pack.count("road_flare") == 1 and pack.used() == pack.capacity, [table().hitch(), pack.pack_rows()])
	pack.slots.clear()
	pack.add("fuel_can")
	p.logistics._changed()
	ok("the skin is not theirs yet", not Career.finish_unlocked("m4", "cobalt_arc"))
	before = p.trading.hardware
	ok("a skin is unlocked and worn", buy("skin:cobalt_arc") and Career.finish_unlocked("m4", "cobalt_arc") and WeaponBuild.finish_of("m4") == "cobalt_arc" and before - p.trading.hardware == Catalog.SKIN_PRICES["cobalt_arc"] / 10, WeaponBuild.finish_of("m4"))
	ok("for this weapon alone, and once", not Career.finish_unlocked("ak", "cobalt_arc") and not buy("skin:cobalt_arc"))
	for odd: String in ["", "part:", "part:nothing", "skin:nothing", "pack:parcel", "gun:nothing", "blueprint:" + Registry.ACOG, "cash:1"]:
		before = p.trading.hardware
		ok("nonsense gets nothing: '%s'" % odd, not buy(odd) and p.trading.hardware == before)


func _check_selling() -> void:
	var life := p.get_node(^"Wildlife")
	life.raw_meat = 4
	life.cooked_meat = 2
	life.pelts.clear()
	life.pelts["bear_pelt"] = 1
	life.pelts["rabbit_pelt"] = 3
	p.player.owned_weapons.assign(["glock", "m4", "ak"])
	p.player._ensure_ammo("ak")
	p.player.equip_weapon("m4")
	var hub := table()
	hub.clear()
	var offered: Array = hub.bag.rows().map(func(each: Dictionary) -> String: return each["id"])
	ok("everything carried can be offered, but not the last sidearm", ["hardware", "hide:bear_pelt", "meat:raw", "gun:ak", "ammo:ak", "pack:fuel_can"].all(func(id: String) -> bool: return id in offered) and "gun:glock" not in offered, offered)
	hub.put("hide:bear_pelt", 1)
	hub.put("hide:rabbit_pelt", 3)
	hub.put("meat:raw", 4)
	hub.put("meat:cooked", 9)
	ok("no more than there is", hub.mine["meat:cooked"] == 2, hub.mine)
	ok("somebody has to want something for it", not hub.strike() and hub.hitch() != "")
	var before: int = p.trading.goods.get("batteries", 0)
	hub.want("good:batteries", 8)
	ok("a hunt is traded for batteries", hub.strike() and p.trading.goods.get("batteries", 0) == before + 8 and life.pelts["bear_pelt"] == 0 and life.pelts["rabbit_pelt"] == 0 and life.raw_meat == 0 and life.cooked_meat == 0, [hub.hitch(), p.trading.goods, life.pelts])
	var left: int = row("good:batteries").get("n", 0)
	ok("and the shelf has so many less", left == m.Stalls.shelf("Vault Hub", [], {}).filter(func(each: Dictionary) -> bool: return each["id"] == "good:batteries")[0]["n"] - 8, left)
	hub.put("gun:ak", 1)
	hub.put("ammo:ak", 90)
	hub.want("med:bandage", 1)
	var worth: float = hub.pays("gun:ak")
	ok("a gun goes with its rounds", worth > 50.0 and hub.strike() and "ak" not in p.player.owned_weapons and not p.player._ammo.has("ak"), [worth, hub.hitch(), p.player.owned_weapons])
	hub.put("gun:m4", 1)
	hub.want("part:" + Registry.DRUM, 1)
	p.trading.hardware = 500
	hub.make_fair()
	ok("nobody gives the gun away that the part is for", not hub.strike(), hub.hitch())
	hub.clear()
	# What can be lifted. The rocket launcher is 18 pounds, and the M4 that goes the other way 7.5.
	var carry: RefCounted = p.player.carry
	var filler: int = carry.plates_fit()
	for i in filler:
		p.logistics.pack.slots.append({"id": "armor", "n": 1})
	var loaded: String = hub.bag.lacks_room({}, {"gun:rpg": 1})
	ok("what is too heavy stays on the table", "Too heavy" in loaded and "Too heavy" in hub.bag.lacks_room({}, {"pack:armor": 1}), [loaded, carry.words()])
	ok("unless enough goes the other way", "Too heavy" not in hub.bag.lacks_room({"pack:armor": 3}, {"gun:rpg": 1}), hub.bag.lacks_room({"pack:armor": 3}, {"gun:rpg": 1}))
	ok("a gun that is given away does not hide the weight of its better one", "Too heavy" in hub.bag.lacks_room({"gun:m4": 1}, {"rare:m4": 1, "pack:armor": 1}), hub.bag.lacks_room({"gun:m4": 1}, {"rare:m4": 1, "pack:armor": 1}))
	var most: int = SkillTrees.most_reserve("m4")
	var usual: int = Weapons.spec("m4")["reserve"]
	ok("rounds for a gun that is swapped leave room for those it comes with", hub.bag.lacks_room({"gun:m4": 1}, {"rare:m4": 1, "ammo:m4": most - usual + 1}) != "" and hub.bag.lacks_room({"gun:m4": 1}, {"rare:m4": 1, "ammo:m4": most - usual}) == "", [most, usual])
	var counted: Dictionary = p.player._ammo["m4"]
	p.player._ammo.erase("m4")
	ok("a gun that was not drawn yet has its rounds as well", hub.bag.have("ammo:m4") == usual and hub.bag.room("ammo:m4") == most - usual, [hub.bag.have("ammo:m4"), hub.bag.room("ammo:m4")])
	p.player._ammo["m4"] = counted
	ok("rounds are handed over before the gun", hub._place("part:x") < hub._place("ammo:m4") and hub._place("ammo:m4") < hub._place("rare:m4"))
	for i in filler:
		p.logistics.pack.slots.pop_back()
	var both: Array = m.Stalls.shelf("Vault Hub", ["m79", "mgl"], {}).filter(func(each: Dictionary) -> bool: return String(each["id"]).begins_with("ammo:"))
	ok("two launchers that share their rounds are offered them once", both.size() == 1, both)
	var turns: Array = ["fish:0", "gun:ak", "hardware", "fish:2", "scrap", "fish:1"]
	turns.sort_custom(func(a: String, b: String) -> bool: return hub._turn(a) < hub._turn(b))
	ok("the last fish goes first, and a gun last of all", turns.slice(2) == ["fish:2", "fish:1", "fish:0", "gun:ak"], turns)
	p.player.loot_rarity["m4"] = 4
	var clean: float = hub.bag.about("gun:m4")["worth"]
	p.player.wear.dirt["m4"] = 1.0
	ok("a dirty gun is worth a little less", hub.bag.about("gun:m4")["worth"] < clean and "dirty" in hub.bag.about("gun:m4")["detail"], [clean, hub.bag.about("gun:m4")])
	p.player.wear.clean("m4")
	# Who wants what.
	var fish := {}
	for stall in m.stalls:
		var there: RefCounted = m.table_with(m.trader_of(stall))
		fish[stall.title] = there.trader.want("fish:0", "fish")
		for id: String in m.Stalls.ALL[stall.title]["shelf"]:
			if id.begins_with(m.Stalls.SPECIAL):  # Boxes for the guns that are carried.
				id = "pack:" + AmmoTypes.item_of("mossberg" if id.ends_with("slug") else "ak", id.trim_prefix(m.Stalls.SPECIAL))
			if id != "ammo":
				ok("%s: %s is a thing, and never buys more of itself" % [stall.title, id], there.asks(id) > there.pays(id) and not m.Bag.describe(id).is_empty(), [there.asks(id), there.pays(id)])
		ok("%s has something to say" % stall.title, there.trader.line != "" and not there.trader.likes(m.Bag.name_of).is_empty())
	ok("fish is worth far more inland than at the coast", fish["Red Mesa Airfield"] > fish["Kelp Bay Harbor"] * 3.0, fish)
	Climate.hold(3.5)
	var winter: float = m.Bag.season("food:canned_food") if Climate.season() == Climate.Season.WINTER else 0.0
	Climate.hold(1.5)
	ok("food is dearer in winter", winter > 1.2 and m.Bag.season("food:canned_food") == 1.0, winter)
	Climate.release()
	life.pelts["boar_hide"] = 2
	life.save()


func _check_trust() -> void:
	var stall: Stall = m.stalls.filter(func(each: Stall) -> bool: return each.title == "Timber Lodge")[0]
	var other := "Kelp Bay Harbor"
	var who := Regulars.who(stall.title)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Standing.path))
	Standing.read_again()
	p.trading.sold = {}
	m.keepers.keepers[stall.title].quiet = 0.0
	await go_to(stall)
	await ticks(60)
	var folk: Node3D = m.keepers.folk_of(stall.title)
	ok("somebody stands beside the stall and greets them", folk != null and folk.said in Regulars.LINES[Regulars.Level.STRANGER], folk.said if folk else "nobody")
	var t := table()
	var asked: float = t.asks("good:soap")
	ok("a stranger pays the full price and hears of nothing else", is_equal_approx(asked, 6.0 * 1.35) and row("gun:bolt").is_empty() and row("pack:noisemaker").is_empty(), asked)
	p.trading.hardware = 900
	t = table()
	t.want("gadget:tripwire", 2)
	t.make_fair()
	ok("a trade earns a little trust", t.strike() and Standing.of(who) > 0.1 and Standing.of(who) <= Regulars.MOST_A_TRADE, Standing.of(who))
	m.note_job(m.stalls.find(stall))
	ok("a job done here earns more, and the others hear of it", Standing.of(who) > 5.0 and is_equal_approx(Standing.of(Regulars.who(other)), 1.0), [Standing.of(who), Standing.of(Regulars.who(other))])
	Standing.did(who, &"stood", 20.0)
	t = table()
	ok("somebody they know pays less", t.asks("good:soap") < asked * 0.95, [t.asks("good:soap"), asked])
	if not m.ui.is_open():
		await press()
	t = table()
	t.clear()
	var pick := ""
	for each: Dictionary in t.shelf():
		if String(each.get("why", "")) == "" and int(each.get("n", 0)) > 0 and Bag.category(each["id"]) != "":
			pick = each["id"]
			break
	t.want(pick, 1)
	var friend_fair: bool = t.make_fair()
	await ticks(2)
	ok("and a fair trade with them is a good deal", pick != "" and friend_fair and t.asked() > 0.0 and Barter.lean(t.given(), t.asked(), true, t.saved()) == "Good deal" and m.ui.is_open() and m.ui._verdict.text == "Good deal", [pick, t.given(), t.asked(), t.saved(), m.ui._verdict.text if m.ui.is_open() else "shut"])
	ok("and sees what is under the counter, but not all of it for sale", row("pack:noisemaker")["page"] == Catalog.UNDER and row("pack:noisemaker")["why"] == "" and row("gun:bolt")["why"] != "", [row("pack:noisemaker"), row("gun:bolt")])
	Standing.did(who, &"stood", 60.0)
	ok("family gets all of it", row("gun:bolt")["why"] == "" and Regulars.level(stall.title) == Regulars.Level.FAMILY)
	for each in m.stalls:
		t = m.table_with(m.trader_of(each))
		Standing.did(Regulars.who(each.title), &"stood", 100.0)
		var gains: Array = t.shelf().map(func(told: Dictionary) -> String: return told["id"]).filter(func(id: String) -> bool: return Bag.category(id) not in ["", "guns"] and t.trader.want(id, Bag.category(id)) * float(Bag.describe(id)["worth"]) * Bag.season(id) >= t.asks(id))
		ok("%s: even family can't sell it straight back for more" % each.title, gains.is_empty(), gains)
		ok("%s: nothing is on the shelf and under the counter as well" % each.title, Regulars.UNDER[each.title].values().all(func(ids: Dictionary) -> bool: return ids.keys().all(func(id: String) -> bool: return not Stalls.ALL[each.title]["shelf"].has(id) and not Bag.describe(id).is_empty())))
	var most := 0.0
	for each in m.stalls:
		for i in 12:
			p.trading.sold = {}
			most = maxf(most, m.loot_of(each).reduce(func(sum: float, got: Array) -> float: return sum + got[1] * float(Bag.describe(got[2])["worth"]), 0.0))
	ok("no robbery is worth the amends, wherever it is sold", most > 60.0 and most * 1.6 * 1.4 <= Regulars.AMENDS_WORTH, most)
	# At gunpoint.
	p.player.take_weapon("m4")
	p.player.equip_weapon("m4")
	m.ui.close()
	var lying: int = p.loot.loose.size()
	await turn_to(folk.global_position + Vector3.UP * 1.25)
	Input.action_press("weapon_aim")
	await ticks(40)
	await turn_to(folk.global_position + Vector3.UP * 1.25)
	ok("with a gun pointed at them the key is for something else", "Rob" in m.offered(), [m.offered(), p.player.is_aiming(), p.player.weapon, folk.global_position.distance_to(p.player.global_position), m._robbing])
	ok("and they shrink back", folk.humanoid.pose_clip == "Idle_Shield_Loop", folk.said)
	Input.action_press("interact")
	await ticks(60)
	ok("it takes a while", Regulars.level(stall.title) == Regulars.Level.FAMILY)
	await ticks(120)
	Input.action_release("interact")
	await ticks(10)
	ok("then half of what lies there is on the ground", p.loot.loose.size() > lying, p.loot.loose.size() - lying)
	ok("they are done with the player, and the others heard", Regulars.level(stall.title) == Regulars.Level.SHUT and Standing.deeds(who)[-1][0] == "robbed" and Standing.deeds(Regulars.who(other))[-1][0] == "heard_robbed" and Standing.of(Regulars.who(other)) < 90.0, [Standing.of(who), Standing.of(Regulars.who(other))])
	ok("there is nothing to rob twice", await _again(), m.offered())
	Input.action_release("weapon_aim")
	await ticks(30)
	t = table()
	ok("all that is left is to make up for it", t.shelf().map(func(told: Dictionary) -> String: return told["id"]) == [Regulars.AMENDS], t.shelf())
	p.trading.hardware = 900
	t.want(Regulars.AMENDS, 1)
	ok("which costs more than there was to take", t.make_fair() and t.given() >= Regulars.AMENDS_WORTH and t.strike(), t.hitch())
	ok("and then they start over", Regulars.level(stall.title) == Regulars.Level.STRANGER and not row("pack:barricade").is_empty(), Standing.of(who))
	var chest: Vector3 = folk.global_position + Vector3.UP * 1.1
	p.player.rounds_landed.emit(chest + Vector3(0, 0.1, 3), [chest + Vector3(0, 2.5, -3)])
	ok("a shot over their head hits nobody", not m.keepers.is_down(stall.title))
	Standing.did(who, &"stood", 100.0)
	p.player._ammo["m4"] = {"mag": 30, "reserve": 90}
	await turn_to(chest)
	Input.action_press("weapon_aim")
	await ticks(40)
	await turn_to(folk.global_position + Vector3.UP * 1.25)
	Input.action_press("attack")
	await ticks(4)
	Input.action_release("attack")
	Input.action_release("weapon_aim")
	await ticks(5)
	ok("one out of a real gun hits them and ends it, even for family", m.keepers.is_down(stall.title) and folk.down and Regulars.level(stall.title) == Regulars.Level.SHUT and not m.open_at(stall), Standing.of(who))
	m.keepers.keepers[stall.title].hurt = 0.1
	await ticks(30)
	ok("they get up again", not folk.down and not m.keepers.is_down(stall.title))


func _again() -> bool:
	Input.action_press("interact")
	await ticks(5)
	Input.action_release("interact")
	return not "Hold to Rob" in m.offered()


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
	var purse := TradeSave.read(TradeSave.owner_key())
	ok("the hardware and the goods are kept", int(purse["hardware"]) == p.trading.hardware and purse["goods"].has("batteries"), purse)
	ok("and what was taken off the shelves", purse["sold"].has("Vault Hub"), purse["sold"])
	ok("the pack is kept", "fuel_can" in FileAccess.get_file_as_string(PackSave.path))
	ok("the skin is kept", "cobalt_arc" in FileAccess.get_file_as_string(FILES[5]) and "cobalt_arc" in FileAccess.get_file_as_string(BUILDS))
	var life := p.get_node(^"Wildlife")
	life.pelts.clear()
	life.restore()
	ok("the pelts are kept", life.pelts.get("boar_hide", 0) == 2, life.pelts)
