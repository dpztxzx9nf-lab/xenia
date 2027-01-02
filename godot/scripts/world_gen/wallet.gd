extends Node3D
## What the player has to build and trade with: the one ledger that every reward, price and wage in
## the open world goes through, with its two chips in the corner of the HUD.
##
## There is no money. Hardware and Scrap are what bases, benches and guns are made with. `goods` are
## the coffee, batteries and so on that people trade in, see trade/goods.gd. Cash that was saved up
## before is turned into goods of the same worth once, and the old numbers stay in the save. It also
## keeps the tills that stand in the shops and offices.
##
## Everything is always somewhere. `hardware`, `scrap` and `goods` are what the player carries, and
## whoever dies drops all of it with their kit: see dropped_kit_system.gd. What is in the strongroom
## down in the Vault Hub is safe there. The vault of a player base is a third place, and the base's
## own: see player_bases_manager.gd. What is built is paid with what is in reach.
##
## Scrap is heavy: with CARRY of it on them, a player takes no more along until they have stored
## some. Nobody loses any that way. Whoever has more keeps it, and what they are paid lies at their feet.

const Aim := preload("res://scripts/aim_use.gd")
const Save := preload("res://scripts/world_gen/wallet_save.gd")
const Chips := preload("res://scripts/world_gen/wallet_chips.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Till := preload("res://scripts/world_gen/cash_register.gd")
const Spots := preload("res://scripts/world_gen/cash_spots.gd")
const Sounds := preload("res://scripts/world_gen/cash_sounds.gd")
const MoneyKey := preload("res://scripts/world_gen/money_key.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Goods := preload("res://scripts/trade/goods.gd")
const Materials := preload("res://scripts/trade/materials.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

## What is in a till and in a safe, and in whatever is opened and searched on top of what was in it.
## All of it in the worth that trade/goods.gd counts in.
const TILL_MIN := 60
const TILL_MAX := 180
const SAFE_MIN := 160
const SAFE_MAX := 320
const SAFE_GUN := 0.35
const OLD_MONEY := 0.6  # How often there are banknotes left in one.
const SAFE_GUNS: Array[String] = ["revolver", "deagle", "glock", "sawed_off"]
const LOOT_WORTH := 18
const LOOT_SCRAP := 6
## The Scrap that fits on a player. No single price may be higher than this.
const CARRY := 300
const FULL_WORDS := "You carry all the materials you can"
const SAVE_EVERY := 8.0
const HARDWARE_TINT := Color("9DB7C9")
const SCRAP_TINT := Color("D4A054")

signal found_goods(id: String, amount: int, why: String)
signal earned(hardware: int, scrap: int, why: String)

var _askers: Array = []
var world: Node
var zone: Node3D
var player: CharacterBody3D
var hud: Chips
var prompt: LootHud
## On the player. `scrap` is how many of the building materials there are, for carry and old costs.
var materials: Dictionary[String, int] = {}
var hardware := 0
var goods: Dictionary[String, int] = {}
## In the strongroom.
var banked_materials: Dictionary[String, int] = {}
var banked_hardware := 0

var scrap: int:
	get:
		return Materials.total(materials)
	set(value):
		materials = Materials.from_scrap(maxi(0, value))

var banked_scrap: int:
	get:
		return Materials.total(banked_materials)
	set(value):
		banked_materials = Materials.from_scrap(maxi(0, value))
var banked_goods: Dictionary[String, int] = {}
## Stall -> {at, out}: what this player has taken off its shelf since it was filled, see trade/stalls.gd.
var sold: Dictionary = {}
## What there was in cash before there was none: {carried, banked}. Only kept so it can be undone.
var old_money: Dictionary = {}
var registers: Array[Till] = []
var owner_name := ""
var last_crack := 0
## The stalls that are paid out of this. They get the key before the tills do.
var market: Node3D

var _extracts := 0
var _save_wait := SAVE_EVERY
var _shown := true
var _dice := RandomNumberGenerator.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _till_wait := 0.0
var _at_safe: Till
var _full_told := false
var _told_moved := ""  # What became of the money, to say once.


func setup(host: Node, live_zone: Node3D, who: CharacterBody3D, with_view := true) -> void:
	name = "Wallet"
	world = host
	zone = live_zone
	player = who
	_shown = with_view


func boot_rules() -> void:
	name = "Wallet"
	_shown = false


func _ready() -> void:
	_dice.randomize()
	if zone:
		global_transform = zone.global_transform
	prompt = LootHud.new()
	prompt.name = "WalletPrompt"
	add_child(prompt)
	hud = Chips.new()
	hud.keeper = self
	add_child(hud)
	if _shown and zone:
		_raise_tills()
		_raise_voices()
	restore()


func _exit_tree() -> void:
	save()


func offered() -> String:
	if is_instance_valid(market) and market.offered() != "":
		return market.offered()
	return prompt.offered() if prompt else ""


func tick_world(delta: float) -> void:
	if _told_moved != "":
		prompt.toast(_told_moved, HARDWARE_TINT)
		_told_moved = ""
	_watch_extract()
	_till_wait -= delta
	if _till_wait <= 0.0:
		_till_wait = 0.2
		_settle_tills()
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = SAVE_EVERY
		save()


## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if busy():
		_tick_tills(free, key, pressed)
		return
	if _askers.is_empty():
		_askers = [market, Aim.Asker.new(_tick_tills, func() -> String: return prompt.offered())].filter(is_instance_valid)
	Aim.choose(_askers, free and player != null and zone != null, key, pressed)


## The player has a pick in a safe, so the key is for that.
func busy() -> bool:
	var locks: Variant = world.get("locks") if world else null
	return is_instance_valid(locks) and locks.busy(self)


## The knocking on a safe sounds as it does on a door.
func _play_any(cue: String, at: Vector3) -> void:
	var props: Variant = world.get("no_fake")
	if is_instance_valid(props):
		props._play(cue, at)


func _tick_tills(free: bool, key: String, pressed: bool) -> void:
	var locks: Variant = world.get("locks") if world else null
	var at_it: bool = is_instance_valid(locks) and locks.busy(self)
	var till: Till = _at_safe if at_it else _till_aimed() if free else null
	if till == null:
		if is_instance_valid(locks):
			locks.rest(self)
		prompt.offer("", "")
		return
	if till.locked() and is_instance_valid(locks):
		_at_safe = till
		if locks.tick(self, prompt, key, pressed, till, get_process_delta_time(), _play_any):
			crack(till)
			prompt.offer("", "")
		return
	if is_instance_valid(locks):
		locks.rest(self)
	prompt.offer(key, "Crack the %s" % till.title())
	if pressed:
		crack(till)


# The ledger

func earn(amount: int, why := "") -> int:
	return add_scrap(amount, why)


func spend(amount: int) -> bool:
	return spend_scrap(amount)


## Whether no more Scrap is taken along. Ask before it is offered or picked up. What comes last may
## go a little over, so no heap has to be split.
func scrap_full() -> bool:
	return scrap >= CARRY


## How much of what can be counted out still fits on the player.
func scrap_fits() -> int:
	return maxi(0, CARRY - scrap)


## Pay that comes by itself. Whoever carries all they can finds it at their feet.
func pay_scrap(amount: int, why := "") -> void:
	if amount <= 0:
		return
	if scrap_full() and player and world and not Spill.burst(world, player.global_position + Vector3.UP * 0.6, [["scrap", amount]], why).is_empty():
		prompt.toast("%s. %d lies at your feet" % [FULL_WORDS, amount], SCRAP_TINT)
		return
	add_scrap(amount, why)


## This much for certain, whatever is carried already: what was the player's own, or what they have
## taken. `quiet` for what is told in another way.
func add_scrap(amount: int, why := "", quiet := false) -> int:
	if amount <= 0:
		return scrap
	Materials.add(materials, Materials.from_scrap(amount))
	earned.emit(0, amount, why)
	if prompt and not quiet:
		prompt.toast("+%s" % Materials.words(Materials.from_scrap(amount)), SCRAP_TINT)
	save()
	return scrap


func add_material(id: String, amount: int, why := "", quiet := false) -> int:
	if amount <= 0 or not Materials.is_one(id):
		return int(materials.get(id, 0))
	materials[id] = int(materials.get(id, 0)) + amount
	earned.emit(0, amount, why)
	if prompt and not quiet:
		prompt.toast("+%d %s" % [amount, Materials.label(id)], Materials.TINT[id])
	save()
	return int(materials[id])


func material_in_reach(id: String) -> int:
	var n := int(materials.get(id, 0))
	var base := _own_base()
	if base:
		n += int(base.stash_materials.get(id, 0))
	if _bank_pays():
		n += int(banked_materials.get(id, 0))
	return n


func stored_materials() -> Dictionary[String, int]:
	var heap: Dictionary[String, int] = {}
	var base := _own_base()
	if base:
		Materials.add(heap, base.stash_materials)
	if _bank_pays():
		Materials.add(heap, banked_materials)
	return heap


func materials_in_reach() -> Dictionary[String, int]:
	var heap: Dictionary[String, int] = materials.duplicate()
	var base := _own_base()
	if base:
		Materials.add(heap, base.stash_materials)
	if _bank_pays():
		Materials.add(heap, banked_materials)
	return heap


func spend_scrap(amount: int) -> bool:
	return amount > 0 and pay(0, amount)


## `quiet` for what is told in another way.
func add_hardware(amount: int, why := "", quiet := false) -> int:
	if amount <= 0:
		return hardware
	hardware += amount
	earned.emit(amount, 0, why)
	if prompt and not quiet:
		prompt.toast("+%d Hardware" % amount, HARDWARE_TINT)
	save()
	return hardware


func add_goods(id: String, amount: int, why := "", quiet := false) -> void:
	if amount <= 0 or not Goods.is_swap(id):
		return
	goods[id] = goods.get(id, 0) + amount
	found_goods.emit(id, amount, why)
	if prompt and not quiet:
		prompt.toast("+%d %s" % [amount, Goods.label(id)], Goods.SWAP[id]["tint"])
	save()


## Of one kind, with what is stored here.
func goods_in_reach(id: String) -> int:
	return goods.get(id, 0) + (banked_goods.get(id, 0) if _bank_pays() else 0) + _at_home(id)


func _at_home(id: String) -> int:
	var base := _own_base()
	return base.stash_goods.get(id, 0) if base else 0


## What is carried goes first, then what is stored here.
func spend_goods(id: String, amount: int) -> bool:
	if amount <= 0 or goods_in_reach(id) < amount:
		return false
	var heaps: Array = [goods]
	var base := _own_base()
	if base:
		heaps.append(base.stash_goods)
	heaps.append(banked_goods)
	for heap: Dictionary in heaps:
		var some := mini(amount, heap.get(id, 0))
		if some > 0:
			heap[id] -= some
			amount -= some
			if heap[id] <= 0:
				heap.erase(id)
	if base:
		base.save_state()
	save()
	return true


func take_goods(id: String, amount: int) -> bool:
	if amount <= 0 or goods.get(id, 0) < amount:
		return false
	goods[id] -= amount
	if goods[id] <= 0:
		goods.erase(id)
	save()
	return true


## All the hardware and comforts of this player, here and stored, in what they are worth.
func all_worth() -> int:
	return (hardware + banked_hardware) * Goods.HARDWARE + Goods.worth_of(goods) + Goods.worth_of(banked_goods)


func spend_hardware(amount: int) -> bool:
	return amount > 0 and pay(amount, 0)


## [Hardware, Scrap] that can be spent where the player stands: what they carry, and what is stored
## as well while they are at home.
func within_reach() -> Vector2i:
	var money := Vector2i(hardware, scrap)
	var base := _own_base()
	if base:
		money += Vector2i(base.stash_hardware, base.stash_scrap)
	if _bank_pays():
		money += Vector2i(banked_hardware, banked_scrap)
	return money


## Both or neither. Out of the vault first, then what is carried, and the bank for the rest.
func pay(hardware_due: int, scrap_due: int) -> bool:
	var due := Vector2i(maxi(0, hardware_due), maxi(0, scrap_due))
	var need := Materials.recipe(due.y)
	var have := within_reach()
	if have.x < due.x or not Materials.can_pay(materials_in_reach(), need):
		return false
	var base := _own_base()
	if base:
		due.x -= base.lose_vault(due.x, 0).x
		need = _take_from(base.stash_materials, need)
		base.save_state()
	need = _take_from(materials, need)
	var own_hw := mini(due.x, hardware)
	hardware -= own_hw
	due.x -= own_hw
	need = _take_from(banked_materials, need)
	banked_hardware -= due.x
	save()
	return true


func _take_from(heap: Dictionary, need: Dictionary) -> Dictionary[String, int]:
	var left: Dictionary[String, int] = {}
	for id: String in need:
		var want := int(need[id])
		var some := mini(want, int(heap.get(id, 0)))
		if some > 0:
			heap[id] = int(heap[id]) - some
			if int(heap[id]) <= 0:
				heap.erase(id)
		if want > some:
			left[id] = want - some
	return left


func spend_material(id: String, amount: int) -> bool:
	if amount <= 0 or not Materials.is_one(id) or material_in_reach(id) < amount:
		return false
	var left := amount
	var base := _own_base()
	if base:
		var some := mini(left, int(base.stash_materials.get(id, 0)))
		if some > 0:
			base.stash_materials[id] = int(base.stash_materials[id]) - some
			if int(base.stash_materials[id]) <= 0:
				base.stash_materials.erase(id)
			left -= some
			base.save_state()
	var own := mini(left, int(materials.get(id, 0)))
	if own > 0:
		materials[id] = int(materials[id]) - own
		if int(materials[id]) <= 0:
			materials.erase(id)
		left -= own
	if left > 0:
		banked_materials[id] = int(banked_materials.get(id, 0)) - left
		if int(banked_materials.get(id, 0)) <= 0:
			banked_materials.erase(id)
	save()
	return true


## Out of the player's own pockets, wherever they are: into a vault, or to somebody who takes
## nothing else.
func hand_over(hardware_due: int, scrap_due: int) -> bool:
	if hardware_due < 0 or scrap_due < 0 or hardware < hardware_due or scrap < scrap_due:
		return false
	hardware -= hardware_due
	Materials.take_total(materials, scrap_due)
	save()
	return true


## Pieces taken off the player, for a vault or a trade of one material.
func take_carried(amount: int) -> Dictionary[String, int]:
	return Materials.take_total(materials, amount)


## The same pieces, when a kit or a vault has to give them back as they were.
func take_materials(heap: Dictionary) -> bool:
	var need := Materials.clean(heap)
	if need.is_empty():
		return true
	if not Materials.can_pay(materials, need):
		return false
	Materials.take(materials, need)
	save()
	return true


func add_heap(heap: Dictionary) -> void:
	Materials.add(materials, heap)
	save()


func can_afford(hardware_due: int, scrap_due: int) -> bool:
	return within_reach().x >= maxi(0, hardware_due) and Materials.can_pay(materials_in_reach(), Materials.recipe(maxi(0, scrap_due)))


## Everything that is carried. Returns how much that was.
func bank_all() -> Vector2i:
	var money := Vector2i(hardware, scrap)
	banked_hardware += money.x
	Materials.add(banked_materials, materials)
	hardware = 0
	materials.clear()
	move_goods(goods, banked_goods)
	save()
	return money


## Everything out of one heap onto the other, or so many of each.
static func move_goods(from: Dictionary[String, int], to: Dictionary[String, int], each := 1 << 30) -> int:
	var moved := 0
	for id: String in from.keys():
		var some := mini(from[id], each)
		to[id] = to.get(id, 0) + some
		from[id] -= some
		moved += some
		if from[id] <= 0:
			from.erase(id)
	return moved


func goods_from_bank(each: int) -> int:
	var moved := move_goods(banked_goods, goods, each)
	if moved > 0:
		save()
	return moved


## As much of this as there is, and as fits, back into the player's pockets.
func take_from_bank(hardware_wanted: int, scrap_wanted: int) -> Vector2i:
	var money := Vector2i(clampi(hardware_wanted, 0, banked_hardware), clampi(scrap_wanted, 0, mini(banked_scrap, scrap_fits())))
	banked_hardware -= money.x
	var moved := Materials.take_total(banked_materials, money.y)
	hardware += money.x
	Materials.add(materials, moved)
	save()
	return money


## The player's own base while they stand in it.
func _own_base() -> Node3D:
	var bases: Variant = world.get("player_bases") if world else null
	return bases if is_instance_valid(bases) and player and zone and bases.at_home(zone.to_local(player.global_position)) else null


## The bank pays in the Vault Hub, and for what is ordered to a base of the player or their clan.
func _bank_pays() -> bool:
	if player == null or zone == null or banked_hardware + Materials.total(banked_materials) + banked_goods.size() <= 0:
		return false
	var here := zone.to_local(player.global_position)
	if Vaults.inside(here):
		return true
	var bases: Variant = world.get("player_bases") if world else null
	return is_instance_valid(bases) and bases.home_near(here)


func note_kill(variant: int, night: bool) -> void:
	var pay := 2
	if variant == Variants.ARMORED or variant == Variants.HOWLER:
		pay += 3
	if night:
		pay += 2
	if scrap_full():
		if not _full_told:
			prompt.toast(FULL_WORDS, SCRAP_TINT)
		_full_told = true
		return
	_full_told = false
	earn(pay, "Infected")


## What is in anything that is opened, besides its own finds.
func loose_change() -> Array:
	return [["swap", worth_here(SkillTrees.scaled_loot(LOOT_WORTH, true))],
		["scrap", worth_here(SkillTrees.scaled_loot(Weekly.scaled_int(LOOT_SCRAP, Weekly.salvage_scale())))]]


## It falls out at a place in the scene.
func note_loot(from: Vector3) -> void:
	Spill.burst(world, from, loose_change())


## What is found in a place that is far and dangerous is worth more.
func worth_here(amount: int) -> int:
	return Worth.pay(zone.to_local(player.global_position), amount) if zone and player else amount


func note_extract() -> void:
	pay_scrap(25, "Extraction")


# On disk

func pack_state() -> Dictionary:
	var state := {"scrap": scrap, "hardware": hardware, "banked_scrap": banked_scrap, "banked_hardware": banked_hardware,
		"materials": materials.duplicate(), "banked_materials": banked_materials.duplicate(),
		"goods": goods.duplicate(), "banked_goods": banked_goods.duplicate(), "sold": sold.duplicate(true)}
	if not old_money.is_empty():
		state["old_money"] = old_money.duplicate()
	return state


## A save that still says "hardware" nowhere is from when there was cash. What was carried becomes
## goods that are carried, and what was in the bank goods in the strongroom. A save from before there
## was a bank says nothing of one: all of that begins there.
func load_state(data: Dictionary) -> void:
	materials = Materials.from_save(data, "materials", "scrap")
	hardware = maxi(0, int(data.get("hardware", 0)))
	goods = Goods.clean(data.get("goods"))
	banked_materials = Materials.from_save(data, "banked_materials", "banked_scrap")
	banked_hardware = maxi(0, int(data.get("banked_hardware", 0)))
	banked_goods = Goods.clean(data.get("banked_goods"))
	sold = data["sold"] if data.get("sold") is Dictionary else {}
	old_money = {}
	if data.get("old_money") is Dictionary:
		for where: String in ["carried", "banked"]:
			old_money[where] = int(data["old_money"].get(where, 0))
	if not data.has("hardware") and not data.has("banked_hardware"):
		_trade_in(maxi(0, int(data.get("cash", 0))), maxi(0, int(data.get("banked_cash", 0))))
		if not data.has("banked_cash"):
			bank_all()


func _trade_in(carried: int, stored: int) -> void:
	if carried + stored <= 0:
		return
	old_money = {"carried": carried, "banked": stored}
	var here := Goods.for_money(carried)
	var there := Goods.for_money(stored)
	hardware += here["hardware"]
	banked_hardware += there["hardware"]
	goods.merge(Goods.clean(here["goods"]), true)
	banked_goods.merge(Goods.clean(there["goods"]), true)
	_told_moved = "Nobody takes cash any more. Your $%s is now hardware and goods to trade%s" % [MoneyKey.grouped(carried + stored), ", safe in the Vault Hub" if stored > carried else ""]


func restore() -> void:
	var data := Save.read(_owner())
	if data.is_empty():
		return
	load_state(data)
	if not data.has("hardware") and not data.has("banked_hardware"):
		save()  # So that it is never done twice.


func save() -> bool:
	return Save.write(_owner(), pack_state())


func _owner() -> String:
	return Save.owner_key(owner_name)


# What pays by itself

func _watch_extract() -> void:
	var lifts: Variant = world.get("extract_beacons") if world else null
	if lifts == null:
		return
	while _extracts < int(lifts.completed):
		_extracts += 1
		note_extract()


# The tills

func till_on(pad: StringName, house := &"") -> Till:
	for till in registers:
		if till.pad == pad and (house == &"" or till.building == house):
			return till
	return null


func crack(till: Till) -> bool:
	if till == null or not till.crack():
		return false
	last_crack = till.payout
	_play(till.cue(), till.global_position)
	world.stock.open(till, till.to_global(till.mouth()), _rows_of(till), till.title(), -INF, false)
	return true


## Nobody kept small change in a safe. What people locked away at the end was medicine, drink, rounds
## and now and then the gun they slept beside, so it is worth a hard lock.
func _rows_of(till: Till) -> Array:
	if till.kind != Till.Kind.SAFE:
		return [["swap", till.payout, "till"]] + _old_money(1, 2)
	var rows: Array = [["swap", till.payout, "safe"], ["antibiotics", _dice.randi_range(1, 2)], ["ammo", 1]] + _old_money(2, 4)
	if _dice.randf() < SAFE_GUN:
		rows.append(["gun", 1, SAFE_GUNS[_dice.randi() % SAFE_GUNS.size()], Worth.tier("poi_crate", _dice, till.spot, false)])
	return rows


## What nobody took when they left, because it bought nothing any more.
func _old_money(least: int, most: int) -> Array:
	return [["banknotes", _dice.randi_range(least, most)]] if _dice.randf() < OLD_MONEY else []


func _raise_tills() -> void:
	for row: Array in Spots.TILLS:
		var till := Till.new()
		var pay := _dice.randi_range(TILL_MIN, TILL_MAX)
		if int(row[1]) == Till.Kind.SAFE:
			pay = _dice.randi_range(SAFE_MIN, SAFE_MAX)
		till.setup(row[1], Spots.pad_of(row), row[0], Spots.stand(row), Spots.yaw_of(row), float(row[5]), Worth.pay(Spots.stand(row), pay))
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


func _till_aimed() -> Till:
	var look := Aim.new(player)
	for till in registers:
		if not till.looted and till.grounded:
			look.thing(till, till)
	return look.take()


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
