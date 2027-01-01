extends Node3D
## The Black Market: a handful of stalls that have to be walked up to, and nowhere else to trade
## with them. They take Cash out of the one ledger there is, wallet.gd, and hand things over
## through the systems that already keep them: weapon mods, the field pack, the weapon finishes.
## They pay Cash for what a hunt brings home.
##
## This node lies over the zone. wallet.gd asks it for the key before its own tills.

const Aim := preload("res://scripts/aim_use.gd")
const Catalog := preload("res://scripts/black_market/market_catalog.gd")
const Sites := preload("res://scripts/black_market/market_sites.gd")
const Stall := preload("res://scripts/black_market/market_stall.gd")
const Ui := preload("res://scripts/black_market/market_ui.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Registry := Catalog.Registry
const Trunk := Catalog.Trunk
const Goods := Catalog.Goods
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const REACH := 1.9
const LET_GO := 3.0  # Further from the stall than this, the trade is off.
const NEON := Color("FF5C86")
const SELL_TINT := Color("E2B36F")

signal traded(id: String, cash: int)

var world: Node
var zone: Node3D
var player: CharacterBody3D
var stalls: Array[Stall] = []
var prompt := LootHud.new()
var ui := Ui.new()

var _at: Stall  # Where the player is trading just now.
var _health := 0.0
var _chalk_wait := 0.0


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
	ui.setup(self)
	add_child(ui)
	for row in Sites.all():
		var stall := Stall.new()
		add_child(stall)
		stall.setup(row["name"], row["at"], row["covered"])
		stalls.append(stall)
	if world.get("trading"):
		world.trading.market = self


func _exit_tree() -> void:
	ui.close()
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
			words = "TODAY\n%s\n$%d\nwas $%d" % [Weapons.spec(gun)["label"].to_upper(), less["rare:" + gun], full_price("rare:" + gun)]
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
	prompt.offer(key, "Trade at the Black Market", NEON, _wares(stall))
	if pressed:
		prompt.offer("", "")
		open_at(stall)


func _wares(stall: Stall) -> String:
	if not deals(stall.title).is_empty():
		return "Flash sale: %s and more for less" % Weapons.spec(world.public_events.sale()["gun"])["label"]
	var guns := rare_at(stall.title).map(func(kind: String) -> String: return Weapons.spec(kind)["label"])
	return "Attachments, blueprints and kits for Cash" if guns.is_empty() else "Contraband found nowhere else: %s" % ", ".join(guns)


## The contraband that this stall has.
static func rare_at(place: String) -> Array:
	return Catalog.CONTRABAND.keys().filter(func(kind: String) -> bool: return Catalog.CONTRABAND[kind]["place"] == place)


## The stall that the player is trading at, or nothing.
func _here() -> Stall:
	return _at if ui.is_open() else stall_in_reach()


func _gap(stall: Stall) -> float:
	var out := stall.front() - player.global_position
	return Vector2(out.x, out.z).length() if absf(out.y) < 2.2 else INF


func stall_in_reach() -> Stall:
	for stall in stalls:
		if _gap(stall) < REACH:
			return stall
	return null


func open_at(stall: Stall) -> bool:
	if _gap(stall) > LET_GO or player.dying:
		return false
	_at = stall
	_health = player.health
	ui.open(stall.title)
	return true


# What there is

## What the player carries. A stall takes nothing else.
func cash() -> int:
	return int(world.trading.cash) if world.get("trading") else 0


func _mods() -> Node3D:
	return get_tree().get_first_node_in_group("weapon_mods") as Node3D


func _life() -> Node3D:
	return world.get_node_or_null(^"Wildlife") as Node3D


func _weapon() -> String:
	return String(player.weapon)


## What this stall sells for less just now, and for what: the price of each thing. Nothing if it does not.
func deals(place: String) -> Dictionary:
	var events: Node = world.get("public_events")
	var sale: Dictionary = events.sale() if events else {}
	return sale["deals"] if sale.get("place", "") == place else {}


func hint(tab: String) -> String:
	match tab:
		Catalog.SALE:
			var left := int(world.public_events.seconds_left())
			return "Only here, and only for %d:%02d more. Attachments are for the weapon in your hands: %s" % [left / 60, left % 60, _weapon_label() if _weapon() != "" else "none"]
		Catalog.RARE:
			return "Better than Legendary, with parts fitted. Each is sold at one stall. You pay with what you carry"
		Catalog.PARTS, Catalog.SKINS:
			return "For the weapon in your hands: %s" % (_weapon_label() if _weapon() != "" else "none. Draw one first")
		Catalog.BLUEPRINTS:
			return "Plans for good. Build them onto any weapon at a Weapon Bench"
		Catalog.SUPPLIES:
			var pack: Trunk = world.logistics.pack
			return "Goes straight into your field pack: %d of %d slots used" % [pack.used(), pack.capacity]
	return "Pelts, hides, meat and fish"


func _weapon_label() -> String:
	return Glass.title(_weapon())


## Where else to look, for the foot of the screen.
func elsewhere(place: String) -> String:
	return "Other stalls: %s" % ", ".join(stalls.filter(func(stall: Stall) -> bool: return stall.title != place).map(func(stall: Stall) -> String: return stall.title))


## The rows of a page: {id, label, detail, tint, price, button, can}.
func goods(tab: String) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	match tab:
		Catalog.SALE:
			for id: String in deals(_here().title if _here() else ""):
				var what := id.get_slice(":", 1)
				var row := _row(id, Weapons.spec(what)["label"] if id.begins_with("rare:") else Registry.label_of(what), "", Rarity.color_of(Rarity.Tier.CONTRABAND) if id.begins_with("rare:") else Registry.tint_of(what))
				var kinds := {"rare": "Contraband, parts fitted", "part": "Attachment, ready built", "blueprint": "Blueprint"}
				made.append(row.merged({"detail": "%s. $%d instead of $%d" % [kinds[id.get_slice(":", 0)], row["price"], full_price(id)]}, true))
		Catalog.RARE:
			# What this stall has first, and then what the others do.
			var place := _here().title if _here() else ""
			var kinds: Array = rare_at(place)
			kinds.append_array(Catalog.CONTRABAND.keys().filter(func(kind: String) -> bool: return kind not in kinds))
			for kind: String in kinds:
				var parts := PackedStringArray(Catalog.CONTRABAND[kind]["parts"].map(func(id: String) -> String: return Registry.label_of(id)))
				var words := "%s   $%d" % [Rarity.highlights(Rarity.Tier.CONTRABAND), price_of("rare:" + kind)]
				made.append(_row("rare:" + kind, Weapons.spec(kind)["label"], words + ("\nWith %s" % ", ".join(parts) if not parts.is_empty() else ""),
						Rarity.color_of(Rarity.Tier.CONTRABAND) if kind in rare_at(place) else Glass.SOFT))
		Catalog.PARTS:
			for id: String in Catalog.PART_PRICES:
				var spec: Dictionary = Registry.SPECS[id]
				made.append(_row("part:" + id, spec["label"], spec["effect"], spec["tint"]))
		Catalog.BLUEPRINTS:
			for id in Registry.ORDER:
				var spec: Dictionary = Registry.SPECS[id]
				made.append(_row("blueprint:" + id, spec["label"], "%s %s" % ["Hand weapons." if spec["melee"] else "Firearms.", spec["effect"]], spec["tint"]))
		Catalog.SUPPLIES:
			for id: String in Catalog.SUPPLY_PRICES:
				made.append(_row("supply:" + id, Trunk.ITEMS[id]["label"], Catalog.SUPPLY_WORDS[id], Glass.INK))
		Catalog.SKINS:
			for id: String in Catalog.SKIN_PRICES:
				made.append(_row("skin:" + id, Career._finish_label(id), "Yours for this weapon without the kills.", Glass.INK))
		Catalog.SELL:
			for id in _for_sale():
				var count := stock(id)
				made.append({"id": "sell:" + id, "label": _goods_label(id) if id.begins_with("fish:") else "%s  x%d" % [_goods_label(id), count], "detail": "Fresh from the water" if id.begins_with("fish:") else "$%d each" % _worth(id), "tint": SELL_TINT,
					"price": _worth(id) * count, "button": "SELL   $%d" % (_worth(id) * count), "can": count > 0})
	return made


func _row(id: String, label: String, detail: String, tint: Color) -> Dictionary:
	var price := price_of(id)
	var why := hindrance(id)
	var short := why == "" and cash() < price
	return {"id": id, "label": label, "detail": detail, "tint": tint, "price": price, "button": why if why != "" else "$%d" % price, "can": why == "" and not short}


## What it costs at the stall they are at.
func price_of(id: String) -> int:
	var stall := _here()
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
		"supply":
			return Catalog.SUPPLY_PRICES.get(what, 0)
		"skin":
			return Catalog.SKIN_PRICES.get(what, 0)
	return 0


## Why this cannot be had just now, apart from what it costs, or "".
func hindrance(id: String) -> String:
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"rare":
			if not Catalog.CONTRABAND.has(what):
				return "NOT FOR SALE"
			var place: String = Catalog.CONTRABAND[what]["place"]
			if _here() == null or _here().title != place:
				return "ONLY AT %s" % place.to_upper()
			if player.get("carry") and not player.carry.can_take(what):
				return "TOO HEAVY"
			return "YOU CARRY IT" if what in player.owned_weapons and player.loot_rarity_of(what) == Rarity.Tier.CONTRABAND else ""
		"part":
			if _weapon() == "" or not Registry.fits(_weapon(), what):
				return "DOES NOT FIT"
			return "OWNED" if _mods().built(_weapon(), what) else ""
		"blueprint":
			return "KNOWN" if _mods().knows(what) else ""
		"supply":
			if what == "armor" and player.get("carry") and player.carry.plates_fit() < 1:
				return "TOO HEAVY"
			return "" if world.logistics.pack.room_for({"id": what, "n": 1}) > 0 else "PACK FULL"
		"skin":
			if not WeaponBuild.can_finish(_weapon()):
				return "DOES NOT FIT"
			return "OWNED" if Career.finish_unlocked(_weapon(), what) else ""
	return "NOT FOR SALE"


# Settling it

## Whatever a row stands for. Only at a stall.
func trade(id: String) -> bool:
	var done := false
	if stall_in_reach() or ui.is_open():
		done = sell(id.trim_prefix("sell:")) > 0 if id.begins_with("sell:") else _buy(id)
	if player.get("_audio"):
		player._audio.play_cue("buy" if done else "deny")
	return done


## The goods first and then the Cash, so that nobody ever pays for nothing.
func _buy(id: String) -> bool:
	var price := price_of(id)
	if price <= 0 or cash() < price or hindrance(id) != "" or not _grant(id):
		return false
	world.trading.hand_over(price, 0)
	traded.emit(id, -price)
	return true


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
		"supply":
			if world.logistics.pack.add(what) < 1:
				return false
			world.logistics._changed()
			return true
		"skin":
			if not Career.grant_finish(_weapon(), what):
				return false
			Career.equip_finish(_weapon(), what)
			return true
	return false


func stock(id: String) -> int:
	if id.begins_with("fish:"):
		return 1 if int(id.trim_prefix("fish:")) < _creel().fish.size() else 0
	var life := _life()
	if life == null:
		return 0
	match id:
		"raw":
			return life.raw_meat
		"cooked":
			return life.cooked_meat
	return int(life.pelts.get(id, 0))


func _for_sale() -> Array[String]:
	var made: Array[String] = ["raw", "cooked"]
	made.append_array(Goods.PELTS.keys())
	# Every fish has its own price.
	for i in _creel().fish.size() if _creel() else 0:
		made.append("fish:%d" % i)
	return made


## What the player has caught, or null.
func _creel() -> RefCounted:
	return world.fishing.creel if world.get("fishing") else null


func _worth(id: String) -> int:
	return _creel().worth(int(id.trim_prefix("fish:"))) if id.begins_with("fish:") else Catalog.worth(id)


func _goods_label(id: String) -> String:
	if id.begins_with("fish:"):
		return _creel().label(int(id.trim_prefix("fish:")))
	if Goods.PELTS.has(id):
		return Goods.PELTS[id]["label"]
	return "%s %s" % [id.capitalize(), _life().meat_words() if _life() else "Meat"]


## Sells all there is of it. Returns the Cash it brought.
func sell(id: String) -> int:
	if id not in _for_sale() or stock(id) <= 0:
		return 0
	var paid := _worth(id)
	if id.begins_with("fish:"):
		_creel().give(int(id.trim_prefix("fish:")))
	else:
		paid *= _life().hand_over(id, stock(id))
	world.trading.add_cash(paid, "Black Market")
	traded.emit("sell:" + id, paid)
	return paid
