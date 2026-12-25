extends Node3D
## Town Plaza Trading Post and wooden Bounties Board.
##
## Cash is the living trading currency: shop buys and sells, bounty payouts, and cracked
## registers. Scrap stays the physical material for crafting, smelting and base building.
## Three rotating bounties stay posted until they are claimed.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Save := preload("res://scripts/world_gen/trading_save.gd")
const Hud := preload("res://scripts/world_gen/trading_hud.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Till := preload("res://scripts/world_gen/cash_register.gd")
const Spots := preload("res://scripts/world_gen/cash_spots.gd")
const Sounds := preload("res://scripts/world_gen/cash_sounds.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Botany := preload("res://scripts/world_gen/tycoon/botanical_market.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const REACH := 2.7
const TILL_REACH := 2.1
const TRADE_AT := Vector2(-25.6, 3.2)
const BOARD_AT := Vector2(-25.6, 0.1)
const TRADE_YAW := 90.0
const BOARD_YAW := 90.0
const ACTIVE := 3
const GLOW := 2.2
const CASH_MIN := 40
const CASH_MAX := 180
const EXCHANGE_SCRAP := 5
const EXCHANGE_CASH := 12

const WOOD := Color("8A5A32")
const WOOD_DARK := Color("5A3A20")
const WOOD_LIGHT := Color("C4925A")
const IRON := Color("4A5158")
const CANVAS := Color("C4B48A")
const LAMP := Color("FFB45A")
const INK := Color("FFF4D6")
const CASH_TINT := Color("3DDC97")
const SCRAP_TINT := Color("D4A054")

const GOODS: Array[Dictionary] = [
	{"id": "fuel_can", "label": "Jerry Can", "price": 48},
	{"id": "repair_kit", "label": "Repair Kit", "price": 58},
	{"id": "road_flare", "label": "Road Flares", "price": 32},
	{"id": "barricade", "label": "Barricade Kit", "price": 42},
	{"id": "medkit", "label": "Medkit", "price": 38},
	{"id": "ammo", "label": "Ammo Pack", "price": 28},
	{"id": "crate_rare", "label": "Rare Weapon Supply Crate", "price": 145},
	{"id": "crate_epic", "label": "Epic Weapon Supply Crate", "price": 240},
]

const SELL: Dictionary = {
	"fuel_can": 22,
	"repair_kit": 28,
	"medkit": 16,
	"armor": 20,
	"barricade": 18,
	"roadblock": 24,
	"road_flare": 12,
	"marine_part": 34,
	"weapon": 48,
}
## Ammo sells by the round, in cents. Even two 100-round belts, the biggest Ammo Pack, stay below its price.
const AMMO_CENTS := 10
## What the counter pays for in Scrap instead of Cash, one at a time out of the field pack.
const SCRAP_BUYS := {"ingot": {"label": "Trade Ingot", "price": 45}}

const CATALOG: Array[Dictionary] = [
	{"id": "armored", "title": "Eliminate 5 Armored Infected", "need": 5, "cash": 130, "scrap": 18, "xp": 80},
	{"id": "night_extract", "title": "Complete a Night POI Extraction", "need": 1, "cash": 160, "scrap": 22, "xp": 120},
	{"id": "generator", "title": "Power Up a POI Generator", "need": 1, "cash": 95, "scrap": 0, "xp": 70},
	{"id": "loot", "title": "Loot 4 Containers or Junk Wrecks", "need": 4, "cash": 80, "scrap": 0, "xp": 60},
	{"id": "night_hold", "title": "Survive 2 Minutes at Night", "need": 120, "cash": 110, "scrap": 12, "xp": 90},
]

const GUNS: Array[String] = ["m4", "ak", "scar", "mpx", "mossberg", "glock"]

var world: Node
var zone: Node3D
var player: CharacterBody3D
var hud: Hud
var prompt: LootHud
var scrap := 0
var cash := 0
var bounties: Array[Dictionary] = []
var registers: Array[Till] = []
var owner_name := ""
var last_buy := ""
var last_sell := ""
var last_claim := ""
var last_crack := 0
var botany_page := false  # The counter shows the harvest instead of the supplies.

var _trade: Node3D
var _board: Node3D
var _lamp: OmniLight3D
var _seen_crates: Dictionary = {}
var _seen_wrecks: Dictionary = {}
var _seen_boxes: Dictionary = {}
var _seen_gens: Dictionary = {}
var _extracts := 0
var _night_left := 0.0
var _rotate := 0
var _save_wait := 8.0
var _took := false
var _shown := true
var _dice := RandomNumberGenerator.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _till_wait := 0.0


func setup(host: Node, live_zone: Node3D, who: CharacterBody3D, with_view := true) -> void:
	name = "TradingPost"
	world = host
	zone = live_zone
	player = who
	_shown = with_view


func boot_rules() -> void:
	name = "TradingPost"
	_shown = false
	_fill_bounties()


func _ready() -> void:
	_dice.randomize()
	if zone:
		global_transform = zone.global_transform
	prompt = LootHud.new()
	prompt.name = "TradePrompt"
	add_child(prompt)
	hud = Hud.new()
	hud.keeper = self
	add_child(hud)
	if _shown and zone:
		_trade = _raise_counter()
		_board = _raise_board()
		_raise_tills()
		_raise_voices()
	if bounties.is_empty():
		_fill_bounties()
	restore()
	_refresh_hud()


func _exit_tree() -> void:
	save()


func trade_at() -> Vector3:
	return Places.stand([&"main_street", TRADE_AT.x, TRADE_AT.y])


func board_at() -> Vector3:
	return Places.stand([&"main_street", BOARD_AT.x, BOARD_AT.y])


func map_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var a := trade_at()
	var b := board_at()
	spots.append(Vector2(a.x, a.z))
	spots.append(Vector2(b.x, b.z))
	return spots


func map_spot() -> Vector2:
	var at := trade_at()
	return Vector2(at.x, at.z)


func grounded() -> bool:
	if _trade == null or _board == null:
		return false
	return absf(_trade.position.y - trade_at().y) < 0.08 and absf(_board.position.y - board_at().y) < 0.08


func lamp_energy() -> float:
	return GLOW


func ui_open() -> bool:
	return hud != null and hud.ui_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


func close_ui() -> void:
	if hud:
		hud.close()
	_took = true


func tick_world(delta: float) -> void:
	_watch_loot()
	_watch_extract()
	_watch_gens()
	_watch_night(delta)
	_till_wait -= delta
	if _till_wait <= 0.0:
		_till_wait = 0.2
		_settle_tills()
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = 8.0
		save()
	_refresh_hud()


func tick(free: bool, key: String, pressed: bool) -> void:
	if _took:
		_took = false
		pressed = false
	if ui_open():
		prompt.offer("", "")
		if pressed:
			close_ui()
		return
	if not free or player == null or zone == null:
		prompt.offer("", "")
		return
	var here: Vector3 = zone.to_local(player.global_position)
	var trade_gap := _flat(here, trade_at())
	var board_gap := _flat(here, board_at())
	if trade_gap <= REACH and trade_gap <= board_gap:
		prompt.offer(key, "Trade at the Trading Post")
		if pressed:
			botany_page = false
			hud.open_shop(player, cash, scrap, goods())
			_took = true
		return
	if board_gap <= REACH:
		prompt.offer(key, "Read the Bounties Board")
		if pressed:
			hud.open_board(player, board_rows())
			_took = true
		return
	var till := _till_in_reach(here)
	if till:
		prompt.offer(key, "Crack the %s" % till.title())
		if pressed:
			crack(till)
			_took = true
		return
	prompt.offer("", "")


func earn(amount: int, why := "") -> int:
	return add_scrap(amount, why)


func spend(amount: int) -> bool:
	return spend_scrap(amount)


func add_scrap(amount: int, why := "") -> int:
	if amount <= 0:
		return scrap
	scrap += amount
	if prompt:
		prompt.toast("+%d Scrap" % amount, SCRAP_TINT)
	save()
	_refresh_hud()
	return scrap


func spend_scrap(amount: int) -> bool:
	if amount <= 0 or scrap < amount:
		return false
	scrap -= amount
	save()
	_refresh_hud()
	return true


func earn_cash(amount: int, why := "") -> int:
	return add_cash(amount, why)


func add_cash(amount: int, why := "") -> int:
	if amount <= 0:
		return cash
	cash += amount
	if prompt:
		prompt.toast("+$%d" % amount, CASH_TINT)
	save()
	_refresh_hud()
	return cash


func spend_cash(amount: int) -> bool:
	if amount <= 0 or cash < amount:
		return false
	cash -= amount
	save()
	_refresh_hud()
	return true


func note_kill(variant: int, night: bool) -> void:
	var pay := 2
	if variant == Variants.ARMORED or variant == Variants.HOWLER:
		pay += 3
	if night:
		pay += 2
	earn(pay, "Infected")
	if variant == Variants.ARMORED:
		_advance("armored", 1)


func note_loot() -> void:
	earn(SkillTrees.scaled_loot(Weekly.scaled_int(4, Weekly.salvage_scale())), "Loot")
	add_cash(SkillTrees.scaled_loot(4, true), "Loot")
	_advance("loot", 1)


func note_extract(night: bool) -> void:
	earn(25, "Extraction")
	if night:
		_advance("night_extract", 1)


func note_generator() -> void:
	_advance("generator", 1)


func note_night(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_advance("night_hold", maxi(1, int(round(seconds))))


## The rows on the counter now. Without clan bases there is nobody to buy a harvest from.
func goods() -> Array[Dictionary]:
	var market := _market()
	if market == null:
		return stock()
	return market.rows(scrap) if botany_page else stock()


func _market() -> Botany:
	var bases: Variant = world.get("clan_bases") if world else null
	return bases.greenhouses.market if is_instance_valid(bases) else null


func _trade_botany(id: String) -> bool:
	if id == Botany.PAGE or id == Botany.BACK:
		botany_page = id == Botany.PAGE
	else:
		var why: String = _market().trade(id, self)
		if why != "":
			_deny(why)
			return false
		if player.get("_audio"):
			player._audio.play_cue("buy")
		hud.note("Done")
	_refresh_hud()
	return true


func buy(id: String) -> bool:
	if Botany.owns(id) and _market() != null:
		return _trade_botany(id)
	var good := _good(id)
	if good.is_empty() or player == null:
		return false
	if cash < int(good["price"]):
		_deny("Not enough Cash")
		return false
	if not _deliver(id):
		_deny("Pack is full")
		return false
	if not spend_cash(int(good["price"])):
		return false
	last_buy = id
	if player.get("_audio"):
		player._audio.play_cue("buy")
	WorldSfx.play_pickup(player.global_position)
	if hud:
		hud.note("Bought %s" % String(good["label"]))
		hud.refresh_shop(cash, scrap, goods())
	return true


func sell_slot(slot: int) -> bool:
	var pack = _pack()
	if pack == null or slot < 0 or slot >= pack.slots.size():
		_deny("Nothing to sell")
		return false
	var item: Dictionary = pack.slots[slot]
	if _payout(item) <= 0:
		_deny("The post will not buy that")
		return false
	var taken: Dictionary = pack.take(slot, int(item["n"]))
	if taken.is_empty():
		return false
	last_sell = String(taken["id"])
	add_cash(_payout(taken), "Sold")
	if player and player.get("_audio"):
		player._audio.play_cue("buy")
	if hud:
		hud.note("Sold %s" % Trunk.label_of(taken))
		hud.refresh_shop(cash, scrap, goods())
	return true


func sell_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var pack = _pack()
	if pack == null:
		return rows
	for i in pack.slots.size():
		var item: Dictionary = pack.slots[i]
		var pay := _payout(item)
		if pay <= 0:
			continue
		rows.append({"slot": i, "label": Trunk.label_of(item), "price": pay})
	return rows


func exchange() -> bool:
	if scrap < EXCHANGE_SCRAP:
		_deny("Not enough Scrap")
		return false
	if not spend_scrap(EXCHANGE_SCRAP):
		return false
	add_cash(EXCHANGE_CASH, "Exchange")
	if hud:
		hud.note("Exchanged %d Scrap for $%d" % [EXCHANGE_SCRAP, EXCHANGE_CASH])
		hud.refresh_shop(cash, scrap, goods())
	return true


func crack(till: Till) -> bool:
	if till == null or not till.crack():
		return false
	last_crack = till.payout
	_play(till.cue(), till.global_position)
	add_cash(till.payout, till.title())
	return true


## How many of these the player has on them to sell.
func pack_stock(id: String) -> int:
	var pack = _pack()
	return pack.count(id) if pack else 0


func sell_for_scrap(id: String) -> bool:
	var pack = _pack()
	if not SCRAP_BUYS.has(id) or pack == null or not pack.spend(id):
		_deny("Nothing of that in your field pack")
		return false
	world.logistics._changed()
	last_sell = id
	earn(int(SCRAP_BUYS[id]["price"]), "Sold")
	if player and player.get("_audio"):
		player._audio.play_cue("buy")
	if hud:
		hud.note("Sold a %s for %d Scrap" % [SCRAP_BUYS[id]["label"], SCRAP_BUYS[id]["price"]])
	return true


func claim(slot: int) -> bool:
	if slot < 0 or slot >= bounties.size():
		return false
	var row: Dictionary = bounties[slot]
	if not bool(row.get("done", false)) or bool(row.get("claimed", false)):
		_deny("Bounty is not ready")
		return false
	row["claimed"] = true
	add_cash(int(row["cash"]), "Bounty")
	if int(row.get("scrap", 0)) > 0:
		add_scrap(int(row["scrap"]), "Bounty")
	if Career:
		Career.note_bounty(int(row["xp"]))
	last_claim = String(row["id"])
	_rotate_slot(slot)
	if player and player.get("_audio"):
		player._audio.play_cue("extract")
	if hud:
		var extra := ""
		if int(row.get("scrap", 0)) > 0:
			extra = "   +%d Scrap" % int(row["scrap"])
		hud.announce("BOUNTY CLAIMED", "%s   +$%d   +%d XP%s" % [String(row["title"]), int(row["cash"]), int(row["xp"]), extra])
		hud.refresh_board(board_rows())
	save()
	_refresh_hud()
	return true


func board_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row: Dictionary in bounties:
		rows.append({
			"id": row["id"],
			"title": row["title"],
			"line": _line(row),
			"done": bool(row["done"]),
			"cash": row["cash"],
			"scrap": row["scrap"],
			"xp": row["xp"],
			"progress": row["progress"],
			"need": row["need"],
		})
	return rows


func progress_of(id: String) -> int:
	for row: Dictionary in bounties:
		if String(row["id"]) == id:
			return int(row["progress"])
	return 0


func has_bounty(id: String) -> bool:
	for row: Dictionary in bounties:
		if String(row["id"]) == id:
			return true
	return false


func force_bounties(ids: Array) -> void:
	bounties.clear()
	for id: Variant in ids:
		var spec := _spec(String(id))
		if not spec.is_empty():
			bounties.append(_fresh(spec))
	_refresh_hud()


func pack_state() -> Dictionary:
	var rows: Array = []
	for row: Dictionary in bounties:
		rows.append({"id": row["id"], "progress": row["progress"], "done": row["done"]})
	return {"scrap": scrap, "cash": cash, "bounties": rows, "rotate": _rotate}


func load_state(data: Dictionary) -> void:
	scrap = maxi(0, int(data.get("scrap", 0)))
	cash = maxi(0, int(data.get("cash", 0)))
	_rotate = maxi(0, int(data.get("rotate", 0)))
	var rows: Variant = data.get("bounties", [])
	if rows is Array and rows.size() == ACTIVE:
		bounties.clear()
		for raw: Variant in rows:
			if raw is not Dictionary:
				continue
			var spec := _spec(String(raw.get("id", "")))
			if spec.is_empty():
				continue
			var row := _fresh(spec)
			row["progress"] = clampi(int(raw.get("progress", 0)), 0, int(spec["need"]))
			row["done"] = bool(raw.get("done", false)) or int(row["progress"]) >= int(spec["need"])
			bounties.append(row)
	if bounties.size() != ACTIVE:
		_fill_bounties()
	_refresh_hud()


func restore() -> void:
	var data := Save.read(_owner())
	if not data.is_empty():
		load_state(data)


func save() -> bool:
	return Save.write(_owner(), pack_state())


func till_on(pad: StringName, house := &"") -> Till:
	for till in registers:
		if till.pad == pad and (house == &"" or till.building == house):
			return till
	return null


func _owner() -> String:
	return Save.owner_key(owner_name)


func _fill_bounties() -> void:
	bounties.clear()
	for i in ACTIVE:
		bounties.append(_fresh(CATALOG[i]))
	_rotate = ACTIVE


func _fresh(spec: Dictionary) -> Dictionary:
	return {
		"id": spec["id"],
		"title": spec["title"],
		"need": spec["need"],
		"cash": spec["cash"],
		"scrap": spec["scrap"],
		"xp": spec["xp"],
		"progress": 0,
		"done": false,
		"claimed": false,
	}


func _spec(id: String) -> Dictionary:
	for spec: Dictionary in CATALOG:
		if String(spec["id"]) == id:
			return spec
	return {}


## Everything on the counter: the field supplies, then the gadgets.
static func stock() -> Array[Dictionary]:
	return GOODS + Gadgets.goods()


func _good(id: String) -> Dictionary:
	for good: Dictionary in stock():
		if String(good["id"]) == id:
			return good
	return {}


## What the post pays for a whole slot, in Cash. 0 is for what it will not buy.
static func _payout(item: Dictionary) -> int:
	var id := String(item.get("id", ""))
	var n := maxi(1, int(item.get("n", 1)))
	if id == "ammo":
		return maxi(1, roundi(n * AMMO_CENTS / 100.0))
	if not SELL.has(id):
		return 0
	if id == "weapon":
		return int(SELL[id]) + int(item.get("rarity", 0)) * 18
	return int(SELL[id]) * n


func _advance(id: String, amount: int) -> void:
	for row: Dictionary in bounties:
		if String(row["id"]) != id or bool(row["done"]):
			continue
		row["progress"] = mini(int(row["need"]), int(row["progress"]) + amount)
		if int(row["progress"]) >= int(row["need"]):
			row["done"] = true
			_complete(row)
	save()
	_refresh_hud()


func _complete(row: Dictionary) -> void:
	if hud:
		hud.announce("BOUNTY COMPLETE", "%s   Claim it at the plaza board" % String(row["title"]))
	if player and player.get("_audio"):
		player._audio.play_cue("extract")


func _rotate_slot(slot: int) -> void:
	var used: Dictionary = {}
	for row: Dictionary in bounties:
		used[String(row["id"])] = true
	var pick := {}
	for step in CATALOG.size():
		var spec: Dictionary = CATALOG[(_rotate + step) % CATALOG.size()]
		if not used.has(String(spec["id"])):
			pick = spec
			_rotate = (_rotate + step + 1) % CATALOG.size()
			break
	if pick.is_empty():
		pick = CATALOG[_rotate % CATALOG.size()]
		_rotate = (_rotate + 1) % CATALOG.size()
	bounties[slot] = _fresh(pick)


func _line(row: Dictionary) -> String:
	var have := int(row["progress"])
	var need := int(row["need"])
	if String(row["id"]) == "night_hold":
		return "%s  %d/%d s" % [String(row["title"]), have, need]
	return "%s  %d/%d" % [String(row["title"]), have, need]


func _deliver(id: String) -> bool:
	if Gadgets.is_one(id):
		var pouch: Variant = world.get("throwables") if world else null
		return is_instance_valid(pouch) and pouch.add(id) > 0
	var pack = _pack()
	if pack == null:
		return _deliver_direct(id)
	match id:
		"fuel_can", "repair_kit", "road_flare", "barricade", "medkit":
			return pack.add(id) > 0
		"ammo":
			var kind := _ammo_kind()
			var mag := int(Weapons.spec(kind).get("mag", 30))
			return pack.put({"id": "ammo", "n": mag * 2, "weapon": kind}) > 0
		"crate_rare":
			return _give_gun(pack, Rarity.Tier.RARE)
		"crate_epic":
			return _give_gun(pack, Rarity.Tier.EPIC)
	return false


func _deliver_direct(id: String) -> bool:
	if player == null:
		return false
	match id:
		"ammo":
			player.add_ammo()
			return true
		"medkit":
			player.heal(35.0)
			return true
		"crate_rare":
			player.take_weapon(_pick_gun(), Rarity.Tier.RARE)
			return true
		"crate_epic":
			player.take_weapon(_pick_gun(), Rarity.Tier.EPIC)
			return true
	return false


func _give_gun(pack, tier: int) -> bool:
	var kind := _pick_gun()
	var gun: Dictionary = Weapons.spec(kind)
	return pack.put({
		"id": "weapon",
		"n": 1,
		"weapon": kind,
		"rarity": tier,
		"mag": int(gun.get("mag", 30)),
		"reserve": int(gun.get("reserve", 90)),
	}) > 0


func _pick_gun() -> String:
	return GUNS[_dice.randi() % GUNS.size()]


func _ammo_kind() -> String:
	if player and String(player.weapon) != "" and not Weapons.is_melee(String(player.weapon)):
		return String(player.weapon)
	return "m4"


func _pack():
	if world == null:
		return null
	var logistics: Variant = world.get("logistics")
	if logistics == null:
		return null
	return logistics.pack


func _watch_loot() -> void:
	if world == null:
		return
	var loot: Variant = world.get("loot")
	if loot:
		for crate in loot.crates:
			var id: int = (crate as Node).get_instance_id()
			if crate.is_open and not _seen_crates.has(id):
				_seen_crates[id] = true
				note_loot()
			elif not crate.is_open:
				_seen_crates.erase(id)
	var wrecks: Variant = world.get("wrecks")
	if wrecks:
		for wreck: Dictionary in wrecks.wrecks:
			var node: Node = wreck.get("node")
			if node == null:
				continue
			var id := node.get_instance_id()
			if bool(wreck.get("searched", false)) and not _seen_wrecks.has(id):
				_seen_wrecks[id] = true
				note_loot()
			elif not bool(wreck.get("searched", false)):
				_seen_wrecks.erase(id)
	var fake: Variant = world.get("no_fake")
	if fake:
		for box in fake.containers:
			var id: int = (box as Node).get_instance_id()
			if bool(box.looted) and not _seen_boxes.has(id):
				_seen_boxes[id] = true
				note_loot()


func _watch_extract() -> void:
	if world == null:
		return
	var lifts: Variant = world.get("extract_beacons")
	if lifts == null:
		return
	var done := int(lifts.completed)
	if done > _extracts:
		var night: bool = float(lifts.last_bonus.get("mult", 1.0)) > 1.0
		if zone and zone.get("atmosphere") and zone.atmosphere.has_method("is_night"):
			night = night or zone.atmosphere.is_night()
		for i in done - _extracts:
			note_extract(night)
		_extracts = done


func _watch_gens() -> void:
	if world == null:
		return
	var gens: Variant = world.get("poi_gens")
	if gens == null:
		return
	for i in gens.rows.size():
		if gens.powered(i) and not _seen_gens.has(i):
			_seen_gens[i] = true
			_advance("generator", 1)
		elif not gens.powered(i):
			_seen_gens.erase(i)


func _watch_night(delta: float) -> void:
	if player == null or zone == null or player.dying:
		return
	if zone.get("atmosphere") == null or not zone.atmosphere.has_method("is_night") or not zone.atmosphere.is_night():
		return
	_night_left += delta
	var whole := int(_night_left)
	if whole <= 0:
		return
	_night_left -= float(whole)
	_advance("night_hold", whole)


func _refresh_hud() -> void:
	if hud:
		hud.refresh_tracker(board_rows())
		if hud.ui_open():
			hud.refresh_shop(cash, scrap, goods())
			hud.refresh_board(board_rows())


func _deny(why: String) -> void:
	if player and player.get("_audio"):
		player._audio.play_cue("deny")
	if hud:
		hud.note(why)


func _flat(here: Vector3, at: Vector3) -> float:
	return Vector2(here.x - at.x, here.z - at.z).length()


func _raise_tills() -> void:
	for row: Array in Spots.TILLS:
		var till := Till.new()
		var pay := _dice.randi_range(CASH_MIN, CASH_MAX)
		if int(row[1]) == Till.Kind.SAFE:
			pay = _dice.randi_range(90, CASH_MAX)
		till.setup(row[1], Spots.pad_of(row), row[0], Spots.stand(row), Spots.yaw_of(row), float(row[5]), pay)
		add_child(till)
		registers.append(till)
	_settle_tills()


func _settle_tills() -> void:
	if zone == null:
		return
	for till in registers:
		if till.grounded:
			continue
		if zone.has_method("is_solid") and not zone.is_solid(till.spot.x, till.spot.z):
			continue
		till.ground(till.spot)


func _till_in_reach(here: Vector3) -> Till:
	var best: Till = null
	var best_gap := TILL_REACH
	for till in registers:
		if till.looted or not till.grounded:
			continue
		var gap := _flat(here, till.global_position if zone == null else zone.to_local(till.global_position))
		if gap < best_gap:
			best_gap = gap
			best = till
	return best


func _raise_voices() -> void:
	if WorldSfx.silent:
		return
	for cue: String in Sounds.CUES:
		Sounds.cue(cue)
	for i in 4:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = WorldSfx.effects_bus()
		add_child(voice)
		_voices.append(voice)


func _play(cue: String, at: Vector3) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = Sounds.cue(cue)
	voice.global_position = at
	voice.volume_db = -6.0
	voice.max_distance = 32.0
	voice.unit_size = 7.0
	voice.pitch_scale = randf_range(0.96, 1.05)
	voice.play()


func _raise_counter() -> Node3D:
	var root := Node3D.new()
	root.name = "Counter"
	var at := trade_at()
	root.position = at
	root.rotation.y = deg_to_rad(TRADE_YAW)
	add_child(root)
	_box(root, Vector3(0, 0.52, 0), Vector3(2.4, 1.04, 0.92), WOOD)
	_box(root, Vector3(0, 1.08, 0), Vector3(2.55, 0.1, 1.02), WOOD_LIGHT)
	_box(root, Vector3(-0.7, 1.28, 0.1), Vector3(0.55, 0.28, 0.4), CANVAS)
	_box(root, Vector3(0.15, 1.26, -0.05), Vector3(0.42, 0.24, 0.32), IRON)
	_box(root, Vector3(0.85, 1.32, 0.08), Vector3(0.28, 0.36, 0.28), Color("8B2E24"))
	_box(root, Vector3(0, 1.85, -0.42), Vector3(0.12, 1.5, 0.12), WOOD_DARK)
	_box(root, Vector3(0, 2.55, -0.42), Vector3(1.7, 0.42, 0.08), WOOD)
	var sign := _sign("TRADING POST", Vector3(0, 2.55, -0.36))
	root.add_child(sign)
	_lamp = OmniLight3D.new()
	_lamp.light_color = LAMP
	_lamp.light_energy = 2.4
	_lamp.omni_range = 7.5
	_lamp.shadow_enabled = false
	_lamp.position = Vector3(0.95, 2.15, 0.15)
	root.add_child(_lamp)
	var bulb := _box(root, Vector3(0.95, 2.15, 0.15), Vector3(0.16, 0.2, 0.16), LAMP, true)
	bulb.name = "Lantern"
	_solid(root, Vector3(2.4, 1.15, 0.95), 0.58)
	return root


func _raise_board() -> Node3D:
	var root := Node3D.new()
	root.name = "BountiesBoard"
	var at := board_at()
	root.position = at
	root.rotation.y = deg_to_rad(BOARD_YAW)
	add_child(root)
	_box(root, Vector3(-0.7, 0.85, 0), Vector3(0.12, 1.7, 0.12), WOOD_DARK)
	_box(root, Vector3(0.7, 0.85, 0), Vector3(0.12, 1.7, 0.12), WOOD_DARK)
	_box(root, Vector3(0, 1.55, 0), Vector3(1.7, 1.15, 0.1), WOOD)
	_box(root, Vector3(0, 1.55, 0.06), Vector3(1.52, 0.98, 0.04), CANVAS)
	for i in 3:
		_box(root, Vector3(0, 1.82 - i * 0.28, 0.09), Vector3(1.28, 0.2, 0.02), Color("EFE4C8"))
	root.add_child(_sign("BOUNTIES", Vector3(0, 2.28, 0.08)))
	_solid(root, Vector3(1.7, 2.2, 0.28), 1.1)
	return root


func _box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = WorldGrade.hot(tint)
		skin.emission_energy_multiplier = GLOW
	piece.material_override = skin
	into.add_child(piece)
	return piece


func _sign(text: String, at: Vector3) -> Label3D:
	var sign := Label3D.new()
	sign.text = text
	sign.font_size = 42
	sign.pixel_size = 0.007
	sign.position = at
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = WorldGrade.hot(INK, 1.25)
	sign.outline_modulate = Color(0, 0, 0, 0.85)
	sign.outline_size = 8
	sign.visibility_range_end = 48.0
	return sign


func _solid(into: Node3D, size: Vector3, y: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position.y = y
	body.add_child(shape)
	into.add_child(body)
