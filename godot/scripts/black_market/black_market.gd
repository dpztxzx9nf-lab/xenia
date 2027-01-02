extends Node3D
## The Black Market: a handful of stalls that have to be walked up to, and nowhere else to trade
## with them. Nobody takes cash: everything is paid for with other things, on the table of
## trade/trade_screen.gd. What the stalls have on their shelves is in trade/stalls.gd. What only
## they have is handed over here: contraband, attachments, blueprints and finishes.
##
## This node lies over the zone. wallet.gd asks it for the key before its own tills.

const Aim := preload("res://scripts/aim_use.gd")
const Catalog := preload("res://scripts/black_market/market_catalog.gd")
const Sites := preload("res://scripts/black_market/market_sites.gd")
const Stall := preload("res://scripts/black_market/market_stall.gd")
const Ui := preload("res://scripts/trade/trade_screen.gd")
const Trader := preload("res://scripts/trade/trader.gd")
const Table := preload("res://scripts/trade/trade_table.gd")
const Bag := preload("res://scripts/trade/trade_bag.gd")
const Stalls := preload("res://scripts/trade/stalls.gd")
const Regulars := preload("res://scripts/trade/regulars.gd")
const Keepers := preload("res://scripts/black_market/stall_keepers.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Goods := preload("res://scripts/trade/goods.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Registry := Catalog.Registry
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const REACH := 1.9
const LET_GO := 3.0  # Further from the stall than this, the trade is off.
const NEON := Color("FF5C86")
const ROB_REACH := 5.0
const ROB_HOLD := 2.2
const GRABS := 5  # So many kinds of what lies there, and half of each.
const FINISH := Color("D9C9F2")

## `gave` and `got` are ids and how many of each, see trade/trade_bag.gd.
signal traded(who: String, gave: Dictionary, got: Dictionary, worth: float)

var world: Node
var zone: Node3D
var player: CharacterBody3D
var stalls: Array[Stall] = []
var prompt := LootHud.new()
var ui := Ui.new()
var keepers := Keepers.new()

var _at: Node3D  # Where the player is trading just now: a stall, or anybody else who trades.
var _health := 0.0
var _chalk_wait := 0.0
var _robbing := 0.0
var _chats := 0


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "BlackMarket"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	add_child(prompt)
	ui.setup(player)
	add_child(ui)
	for row in Sites.all():
		var stall := Stall.new()
		add_child(stall)
		stall.setup(row["name"], row["at"], row["covered"])
		stalls.append(stall)
	keepers.setup(stalls, player)
	keepers.transform = transform
	world.add_child.call_deferred(keepers)
	player.rounds_landed.connect(_on_shot)
	if world.get("trading"):
		world.trading.market = self


func _exit_tree() -> void:
	ui.close()
	if is_instance_valid(keepers) and keepers.get_parent() == null:
		keepers.free()
	Stall.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


## What each stall has written on its board.
func _tick_boards() -> void:
	for stall in stalls:
		var less := deals(stall.title)
		var words := ""
		if not less.is_empty():
			var gun: String = world.public_events.sale()["gun"]
			words = "TODAY\n%s\n%d mags\nwas %d" % [Weapons.spec(gun)["label"].to_upper(), roundi(less["rare:" + gun] / Goods.MAGAZINE), roundi(full_price("rare:" + gun) / Goods.MAGAZINE)]
		stall.chalk(words)


func _process(delta: float) -> void:
	_chalk_wait -= delta
	if _chalk_wait <= 0.0:
		_chalk_wait = 1.0
		_tick_boards()
	if not ui.is_open():
		return
	if player.health < _health - 0.5 or player.dying or player.in_match or Boot.map_open or not is_instance_valid(_at) or _gap(_at) > LET_GO:
		ui.close()
	_health = player.health


# The key

func ui_open() -> bool:
	return ui.is_open()


func offered() -> String:
	return "Trading" if ui.is_open() else prompt.offered()


func tick(free: bool, key: String, pressed: bool) -> void:
	if free and not ui.is_open() and _tick_robbery(key):
		return
	_robbing = 0.0
	var look := Aim.new(player)
	if free and not ui.is_open():
		for each in stalls:
			# Not from behind it.
			if _gap(each) < LET_GO - 0.2:
				look.thing(each, each)
	var stall: Stall = look.take()
	if stall == null:
		prompt.offer("", "")
		return
	if keepers.is_down(stall.title):
		prompt.say("Nobody is minding the stall", NEON)
		return
	if Regulars.level(stall.title) == Regulars.Level.SHUT:
		prompt.offer(key, "Make It Right", UiKit.BAD, Regulars.words(stall.title))
	else:
		prompt.offer(key, "Trade at the Black Market", NEON, _wares(stall))
	if pressed:
		prompt.offer("", "")
		open_at(stall)


func _wares(stall: Stall) -> String:
	if not deals(stall.title).is_empty():
		return "Today only: %s and more for less" % Weapons.spec(world.public_events.sale()["gun"])["label"]
	var guns := rare_at(stall.title).map(func(kind: String) -> String: return Weapons.spec(kind)["label"])
	var short := Stalls.trader(stall.title).likes(Bag.name_of)
	if not guns.is_empty():
		return "Has %s" % ", ".join(guns)
	return "Looking for %s" % Goods.joined(short) if not short.is_empty() else "Goods for goods"


## The contraband that this stall has.
static func rare_at(place: String) -> Array:
	return Catalog.CONTRABAND.keys().filter(func(kind: String) -> bool: return Catalog.CONTRABAND[kind]["place"] == place)


## The stall that the player is trading at, or nothing.
func _here() -> Stall:
	return _at as Stall if ui.is_open() else stall_in_reach()


func _gap(at: Node3D) -> float:
	var out: Vector3 = (at.front() if at is Stall else at.global_position) - player.global_position
	return Vector2(out.x, out.z).length() if absf(out.y) < 2.2 else INF


func stall_in_reach() -> Stall:
	for stall in stalls:
		if _gap(stall) < REACH:
			return stall
	return null


func open_at(stall: Stall) -> bool:
	return not keepers.is_down(stall.title) and trade_with(trader_of(stall), stall)


## Opens the table with anybody who trades: see trade/trader.gd. `at` is where they stand. It shuts
## when the player walks away from there, is hurt or goes down.
func trade_with(trader: Trader, at: Node3D) -> bool:
	if ui.is_open() or not is_instance_valid(at) or _gap(at) > LET_GO or player.dying:
		return false
	_at = at
	_health = player.health
	ui.open(table_with(trader))
	return true


func table_with(trader: Trader) -> Table:
	var table := Table.new(trader, Bag.new(world, player))
	trader.struck.connect(func(gave: Dictionary, got: Dictionary, worth: float) -> void: traded.emit(trader.title, gave, got, worth))
	return table


func trader_of(stall: Stall) -> Trader:
	var made := Stalls.trader(stall.title)
	made.shelf = _shelf.bind(stall)
	made.about = _about.bind(stall)
	made.hindrance = hindrance.bind(stall)
	made.standing = Regulars.words.bind(stall.title)
	made.deal = Regulars.asks.bind(stall.title)
	made.hand = func(id: String) -> bool: return _make_up(stall.title) if id == Regulars.AMENDS else _grant(id)
	made.struck.connect(func(_gave: Dictionary, got: Dictionary, worth: float) -> void:
		if not got.has(Regulars.AMENDS):
			_risen(stall.title, Regulars.traded.bind(stall.title, worth)))
	made.took = func(id: String, n: int) -> void:
		if Bag.category(id) != "":
			Stalls.note_sold(stall.title, id, n, world.trading.sold)
			world.trading.save()
	return made


# What they make of the player

## Somebody who points a gun at whoever keeps a stall is asked no more questions. Whether that took
## the key.
func _tick_robbery(key: String) -> bool:
	var gun := String(player.weapon)
	if gun == "" or Weapons.is_melee(gun) or not player.is_aiming() or player.dying or player.in_match:
		return false
	var look := Aim.new(player)
	look.exact = true
	for stall in stalls:
		var folk := keepers.folk_of(stall.title)
		if folk and not folk.down and folk.global_position.distance_to(player.global_position) < ROB_REACH:
			look.area(stall, folk.global_transform, folk.bulk(), ROB_REACH, folk)
	var stall: Stall = look.take()
	if stall == null:
		return false
	keepers.scare(stall.title)
	if Regulars.level(stall.title) == Regulars.Level.SHUT:
		prompt.say("Nothing is left out for you to take", UiKit.BAD)
		return true
	_robbing = _robbing + get_process_delta_time() if Input.is_action_pressed("interact") else 0.0
	prompt.offer(key, "Hold to Rob %s" % Regulars.first_name(stall.title), UiKit.BAD, "Every trader will hear of it")
	prompt.progress(_robbing / ROB_HOLD)
	if _robbing >= ROB_HOLD:
		_robbing = 0.0
		prompt.offer("", "")
		rob(stall)
	return true


## Half of some of what lies there goes on the ground, and that was the last trade for a long while.
func rob(stall: Stall) -> void:
	var loot := loot_of(stall)
	for got in loot:
		Stalls.note_sold(stall.title, got[2], got[1], world.trading.sold)
	world.trading.save()
	Spill.burst(world, stall.to_global(Vector3(-0.5, 1.0, 0.9)), loot.map(func(got: Array) -> Array: return got[0]), "Robbed")
	keepers.says(stall.title, Regulars.line("robbed", _next()))
	_fallen(stall.title, &"robbed", Regulars.ROBBED)


## [what loot_spill.gd calls it, how many, what the shelf calls it] of what somebody could grab.
func loot_of(stall: Stall) -> Array[Array]:
	var made: Array[Array] = []
	var left := Stalls.shelf(stall.title, [], world.trading.sold)
	left.shuffle()
	var may := Regulars.LOOT_WORTH
	for told in left:
		var each := float(Bag.describe(told["id"])["worth"])
		var n := mini(ceili(told["n"] * 0.5), int(may / each))
		var row := _as_loot(told["id"], n) if n > 0 else []
		if made.size() < GRABS and not row.is_empty():
			made.append([row, row[1], told["id"]])
			may -= each * row[1]
	return made


## The same thing as loot_spill.gd calls it, or nothing for what can't lie on the ground.
static func _as_loot(id: String, n: int) -> Array:
	var what := Bag.what_of(id)
	match Bag.kind_of(id):
		"hardware", "scrap":
			return [Bag.kind_of(id), n]
		"mat":
			return ["scrap", n]
		"good", "med", "pack":
			return [what, n] if what != "armor" else []  # Plates on the ground are counted in points.
		"gadget":
			return [what, 1]
		"food":
			return ["food", n, what]
		"gun":
			return ["gun", 1, what, Rarity.Tier.COMMON]
	return []


func _on_shot(from: Vector3, ends: Array) -> void:
	for end: Vector3 in ends:
		var title := keepers.struck(Keepers.Life.sight(player, end, from), end)
		if title == "":
			title = keepers.struck(from, end)
		if title != "":
			keepers.drop(title)
			if ui.is_open():
				ui.close()
			_fallen(title, &"shot", Regulars.SHOT)
			return


func _fallen(title: String, deed: StringName, worth: float) -> void:
	Regulars.did(title, deed, worth)
	prompt.toast("%s won't deal with you any more, and word gets around" % Regulars.first_name(title), UiKit.BAD)


## A contract of the board beside this stall was done.
func note_job(number: int) -> void:
	if number < 0 or number >= stalls.size():
		return
	var title := stalls[number].title
	if Regulars.level(title) != Regulars.Level.SHUT:
		keepers.says(title, Regulars.line("job", _next()))
	_risen(title, Regulars.did.bind(title, &"job", Regulars.JOB))


func _risen(title: String, deed: Callable) -> void:
	var before := Regulars.level(title)
	deed.call()
	if Regulars.level(title) > before:
		prompt.toast(Regulars.words(title), NEON)


func _make_up(title: String) -> bool:
	Regulars.make_up(title)
	keepers.says(title, Regulars.line("amends", 0))
	return true


func _next() -> int:
	_chats += 1
	return _chats


# What there is

func _mods() -> Node3D:
	return get_tree().get_first_node_in_group("weapon_mods") as Node3D


func _weapon() -> String:
	return String(player.weapon)


## What this stall sells for less just now, and for what: the price of each thing. Nothing if it does not.
func deals(place: String) -> Dictionary:
	var events: Node = world.get("public_events")
	var sale: Dictionary = events.sale() if events else {}
	return sale["deals"] if sale.get("place", "") == place else {}


## What is on the shelf: first what is cheaper just now, then what everybody needs, and then what
## only these people have.
func _shelf(stall: Stall) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	if Regulars.level(stall.title) == Regulars.Level.SHUT:
		return [{"id": Regulars.AMENDS, "n": 1, "page": Ui.SHELF}]
	for id: String in deals(stall.title):
		made.append({"id": id, "n": 1, "page": Catalog.SALE})
	var guns: Array = player.owned_weapons.filter(func(kind: String) -> bool: return kind != "" and not Weapons.is_melee(kind))
	var under := Regulars.under(stall.title)
	var more := {}
	for id: String in under:
		more[id] = under[id]["n"]
	for told in Stalls.shelf(stall.title, guns, world.trading.sold, more):
		if under.has(told["id"]):
			told["page"] = Catalog.UNDER
		made.append(told)
	# What this stall has first, and then where the others are to be had.
	var kinds: Array = rare_at(stall.title)
	kinds.append_array(Catalog.CONTRABAND.keys().filter(func(kind: String) -> bool: return kind not in kinds))
	for kind: String in kinds:
		made.append({"id": "rare:" + kind, "n": 1, "page": Catalog.RARE})
	for id: String in Catalog.PART_PRICES:
		made.append({"id": "part:" + id, "n": 1, "page": Catalog.PARTS})
	for id in Registry.ORDER:
		made.append({"id": "blueprint:" + id, "n": 1, "page": Catalog.BLUEPRINTS})
	for id: String in Catalog.SKIN_PRICES:
		made.append({"id": "skin:" + id, "n": 1, "page": Catalog.SKINS})
	return made


func _about(id: String, stall: Stall) -> Dictionary:
	if id == Regulars.AMENDS:
		return {"label": "Another Chance", "detail": "For what you did. Then they deal with you again", "worth": Regulars.AMENDS_WORTH, "picture": ""}
	var what := id.get_slice(":", 1)
	var row := {"worth": price_of(id, stall), "picture": ""}
	match id.get_slice(":", 0):
		"rare":
			var parts: Array = Catalog.CONTRABAND[what]["parts"].map(func(part: String) -> String: return Registry.label_of(part)) if Catalog.CONTRABAND.has(what) else []
			return row.merged({"label": Glass.title(what), "picture": what, "tint": Rarity.color_of(Rarity.Tier.CONTRABAND),
				"detail": "With %s" % ", ".join(parts) if not parts.is_empty() else Rarity.highlights(Rarity.Tier.CONTRABAND)}, true)
		"part":
			var held := _weapon()
			return row.merged({"label": Registry.label_of(what), "tint": Registry.tint_of(what), "mod": what,
				"detail": "For your %s. %s" % [Glass.title(held) if held != "" else "gun in hand", Registry.SPECS[what]["effect"]]}, true)
		"blueprint":
			return row.merged({"label": "%s Plans" % Registry.label_of(what), "tint": Registry.tint_of(what), "mod": what, "detail": Registry.SPECS[what]["effect"]}, true)
		"skin":
			return row.merged({"label": Career._finish_label(what), "tint": FINISH, "detail": "For your %s" % Glass.title(_weapon()) if _weapon() != "" else "For the gun in your hands"}, true)
	return {}


## What it costs at a stall, or at the one they are at.
func price_of(id: String, stall: Stall = null) -> int:
	if stall == null:
		stall = _here()
	return int(deals(stall.title).get(id, full_price(id))) if stall else full_price(id)


func full_price(id: String) -> int:
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"rare":
			return Catalog.CONTRABAND[what]["price"] if Catalog.CONTRABAND.has(what) else 0
		"part":
			return Catalog.PART_PRICES.get(what, 0)
		"blueprint":
			return Catalog.blueprint_price(what) if what in Registry.ORDER else 0
		"skin":
			return Catalog.SKIN_PRICES.get(what, 0)
	return 0


## Why this cannot be had just now, apart from what it costs, or "".
func hindrance(id: String, stall: Stall = null) -> String:
	if stall == null:
		stall = _here()
	if stall and Regulars.is_kept_back(stall.title, id):
		return "When they trust you"
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"rare":
			if not Catalog.CONTRABAND.has(what):
				return "Not for sale"
			var place: String = Catalog.CONTRABAND[what]["place"]
			if stall == null or stall.title != place:
				return "Only at %s" % place
			return "You carry it" if what in player.owned_weapons and player.loot_rarity_of(what) == Rarity.Tier.CONTRABAND else ""
		"part":
			if _weapon() == "" or not Registry.fits(_weapon(), what):
				return "Does not fit"
			return "You have it" if _mods().built(_weapon(), what) else ""
		"blueprint":
			return "You know it" if _mods().knows(what) else ""
		"skin":
			if not WeaponBuild.can_finish(_weapon()):
				return "Does not fit"
			return "You have it" if Career.finish_unlocked(_weapon(), what) else ""
	return ""


# Settling it

func _grant(id: String) -> bool:
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"rare":
			player.take_weapon(what, Rarity.Tier.CONTRABAND)
			for part: String in Catalog.CONTRABAND[what]["parts"]:
				if not _mods().grant_built(what, part) and not _mods().is_fitted(what, part):
					_mods().fit(what, part)
			return true
		"part":
			return _mods().grant_built(_weapon(), what)
		"blueprint":
			return _mods().unlock(what)
		"skin":
			if not Career.grant_finish(_weapon(), what):
				return false
			Career.equip_finish(_weapon(), what)
			return true
	return false

