extends Node3D
## Cash and Scrap: the one ledger that every reward, price and wage in the open world goes
## through, with its two chips in the corner of the HUD.
##
## Cash comes out of registers, contracts, raids and drops. Scrap is the material for crafting,
## smelting and base building. It also keeps the tills that stand in the shops and offices.
##
## Money is always somewhere. `cash` and `scrap` are what the player carries, and whoever dies
## drops all of it with their kit: see dropped_kit_system.gd. What is in the bank down in the
## Vault Hub is safe there. The vault of a player base is a third place, and the base's own: see
## player_bases_manager.gd. What is bought is paid with what is in reach where the player stands.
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
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const CASH_MIN := 60
const CASH_MAX := 180
const SAFE_MIN := 160
const SAFE_MAX := 320
## For whatever is opened and searched, on top of what was in it.
const LOOT_CASH := 18
const LOOT_SCRAP := 6
## The Scrap that fits on a player. No single price may be higher than this.
const CARRY := 300
const FULL_WORDS := "You carry all the scrap you can"
const SAVE_EVERY := 8.0
const CASH_TINT := Color("3DDC97")
const SCRAP_TINT := Color("D4A054")

signal earned(cash: int, scrap: int, why: String)

var _askers: Array = []
var world: Node
var zone: Node3D
var player: CharacterBody3D
var hud: Chips
var prompt: LootHud
## On the player.
var scrap := 0
var cash := 0
## In the bank.
var banked_scrap := 0
var banked_cash := 0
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
var _moved := Vector2i.ZERO  # Went into the bank with the first start since there is one.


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
	if _moved != Vector2i.ZERO:
		prompt.toast("Your %s is safe in the Vault Hub Bank" % MoneyKey.words(_moved), CASH_TINT)
		_moved = Vector2i.ZERO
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
	scrap += amount
	earned.emit(0, amount, why)
	if prompt and not quiet:
		prompt.toast("+%d Scrap" % amount, SCRAP_TINT)
	save()
	return scrap


func spend_scrap(amount: int) -> bool:
	return amount > 0 and pay(0, amount)


## `quiet` for what is told in another way.
func add_cash(amount: int, why := "", quiet := false) -> int:
	if amount <= 0:
		return cash
	cash += amount
	earned.emit(amount, 0, why)
	if prompt and not quiet:
		prompt.toast("+$%d" % amount, CASH_TINT)
	save()
	return cash


func spend_cash(amount: int) -> bool:
	return amount > 0 and pay(amount, 0)


## [Cash, Scrap] that can be spent where the player stands: what they carry, and what is stored
## as well while they are at home.
func within_reach() -> Vector2i:
	var money := Vector2i(cash, scrap)
	var base := _own_base()
	if base:
		money += Vector2i(base.stash_cash, base.stash_scrap)
	if _bank_pays():
		money += Vector2i(banked_cash, banked_scrap)
	return money


## Both or neither. Out of the vault first, then what is carried, and the bank for the rest.
func pay(cash_due: int, scrap_due: int) -> bool:
	var due := Vector2i(maxi(0, cash_due), maxi(0, scrap_due))
	var have := within_reach()
	if have.x < due.x or have.y < due.y:
		return false
	var base := _own_base()
	if base:
		due -= base.lose_vault(due.x, due.y)
	var own := due.min(Vector2i(cash, scrap))
	cash -= own.x
	scrap -= own.y
	due -= own
	banked_cash -= due.x
	banked_scrap -= due.y
	save()
	return true


## Out of the player's own pockets, wherever they are: into a vault, or to somebody who takes
## nothing else.
func hand_over(cash_due: int, scrap_due: int) -> bool:
	if cash_due < 0 or scrap_due < 0 or cash < cash_due or scrap < scrap_due:
		return false
	cash -= cash_due
	scrap -= scrap_due
	save()
	return true


## Everything that is carried. Returns how much that was.
func bank_all() -> Vector2i:
	var money := Vector2i(cash, scrap)
	banked_cash += money.x
	banked_scrap += money.y
	cash = 0
	scrap = 0
	save()
	return money


## As much of this as there is, and as fits, back into the player's pockets.
func take_from_bank(cash_wanted: int, scrap_wanted: int) -> Vector2i:
	var money := Vector2i(clampi(cash_wanted, 0, banked_cash), clampi(scrap_wanted, 0, mini(banked_scrap, scrap_fits())))
	banked_cash -= money.x
	banked_scrap -= money.y
	cash += money.x
	scrap += money.y
	save()
	return money


## The player's own base while they stand in it.
func _own_base() -> Node3D:
	var bases: Variant = world.get("player_bases") if world else null
	return bases if is_instance_valid(bases) and player and zone and bases.at_home(zone.to_local(player.global_position)) else null


## The bank pays in the Vault Hub, and for what is ordered to a base of the player or their clan.
func _bank_pays() -> bool:
	if player == null or zone == null or banked_cash + banked_scrap <= 0:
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
	return [["cash", worth_here(SkillTrees.scaled_loot(LOOT_CASH, true))],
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
	return {"scrap": scrap, "cash": cash, "banked_scrap": banked_scrap, "banked_cash": banked_cash}


## A save from before there was a bank says nothing of one: all of that money begins there.
func load_state(data: Dictionary) -> void:
	scrap = maxi(0, int(data.get("scrap", 0)))
	cash = maxi(0, int(data.get("cash", 0)))
	banked_scrap = maxi(0, int(data.get("banked_scrap", 0)))
	banked_cash = maxi(0, int(data.get("banked_cash", 0)))
	if not data.has("banked_cash"):
		_moved = bank_all()


func restore() -> void:
	var data := Save.read(_owner())
	if not data.is_empty():
		load_state(data)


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
	world.stock.open(till, till.to_global(till.mouth()), [["cash", till.payout]], till.title(), -INF, false)
	return true


func _raise_tills() -> void:
	for row: Array in Spots.TILLS:
		var till := Till.new()
		var pay := _dice.randi_range(CASH_MIN, CASH_MAX)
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
