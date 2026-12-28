extends Node3D
## Cash and Scrap: the one ledger that every reward, price and wage in the open world goes
## through, with its two chips in the corner of the HUD.
##
## Cash comes out of registers, contracts, raids and drops. Scrap is the material for crafting,
## smelting and base building. It also keeps the tills that stand in the shops and offices.

const Save := preload("res://scripts/world_gen/wallet_save.gd")
const Chips := preload("res://scripts/world_gen/wallet_chips.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Till := preload("res://scripts/world_gen/cash_register.gd")
const Spots := preload("res://scripts/world_gen/cash_spots.gd")
const Sounds := preload("res://scripts/world_gen/cash_sounds.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

const TILL_REACH := 2.1
const CASH_MIN := 60
const CASH_MAX := 180
const SAFE_MIN := 160
const SAFE_MAX := 320
## For whatever is opened and searched, on top of what was in it.
const LOOT_CASH := 18
const LOOT_SCRAP := 6
const SAVE_EVERY := 8.0
const CASH_TINT := Color("3DDC97")
const SCRAP_TINT := Color("D4A054")

var world: Node
var zone: Node3D
var player: CharacterBody3D
var hud: Chips
var prompt: LootHud
var scrap := 0
var cash := 0
var registers: Array[Till] = []
var owner_name := ""
var last_crack := 0
## The stalls that are paid out of this. They get the key before the tills do.
var market: Node3D

var _seen_crates: Dictionary = {}
var _seen_wrecks: Dictionary = {}
var _seen_boxes: Dictionary = {}
var _extracts := 0
var _save_wait := SAVE_EVERY
var _shown := true
var _dice := RandomNumberGenerator.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _till_wait := 0.0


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
	_watch_loot()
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
	if is_instance_valid(market):
		market.tick(free, key, pressed)
		free = free and market.offered() == ""
	var till := _till_in_reach(zone.to_local(player.global_position)) if free and player and zone else null
	if till == null:
		prompt.offer("", "")
		return
	prompt.offer(key, "Crack the %s" % till.title())
	if pressed:
		crack(till)


# The ledger

func earn(amount: int, why := "") -> int:
	return add_scrap(amount, why)


func spend(amount: int) -> bool:
	return spend_scrap(amount)


## `quiet` for what is told in another way.
func add_scrap(amount: int, _why := "", quiet := false) -> int:
	if amount <= 0:
		return scrap
	scrap += amount
	if prompt and not quiet:
		prompt.toast("+%d Scrap" % amount, SCRAP_TINT)
	save()
	return scrap


func spend_scrap(amount: int) -> bool:
	if amount <= 0 or scrap < amount:
		return false
	scrap -= amount
	save()
	return true


## `quiet` for what is told in another way.
func add_cash(amount: int, _why := "", quiet := false) -> int:
	if amount <= 0:
		return cash
	cash += amount
	if prompt and not quiet:
		prompt.toast("+$%d" % amount, CASH_TINT)
	save()
	return cash


func spend_cash(amount: int) -> bool:
	if amount <= 0 or cash < amount:
		return false
	cash -= amount
	save()
	return true


func note_kill(variant: int, night: bool) -> void:
	var pay := 2
	if variant == Variants.ARMORED or variant == Variants.HOWLER:
		pay += 3
	if night:
		pay += 2
	earn(pay, "Infected")


func note_loot() -> void:
	earn(SkillTrees.scaled_loot(Weekly.scaled_int(LOOT_SCRAP, Weekly.salvage_scale())), "Loot")
	add_cash(SkillTrees.scaled_loot(LOOT_CASH, true), "Loot")


func note_extract() -> void:
	earn(25, "Extraction")


# On disk

func pack_state() -> Dictionary:
	return {"scrap": scrap, "cash": cash}


func load_state(data: Dictionary) -> void:
	scrap = maxi(0, int(data.get("scrap", 0)))
	cash = maxi(0, int(data.get("cash", 0)))


func restore() -> void:
	var data := Save.read(_owner())
	if not data.is_empty():
		load_state(data)


func save() -> bool:
	return Save.write(_owner(), pack_state())


func _owner() -> String:
	return Save.owner_key(owner_name)


# What pays by itself

func _watch_loot() -> void:
	if world == null:
		return
	var loot: Variant = world.get("loot")
	if loot:
		for crate in loot.crates:
			_note_once(_seen_crates, crate, crate.is_open)
	var wrecks: Variant = world.get("wrecks")
	if wrecks:
		for wreck: Dictionary in wrecks.wrecks:
			if wreck.get("node") != null:
				_note_once(_seen_wrecks, wreck["node"], bool(wreck.get("searched", false)))
	var fake: Variant = world.get("no_fake")
	if fake:
		for box in fake.containers:
			_note_once(_seen_boxes, box, bool(box.looted))


## Pays when it is opened, and again once it has been filled and opened anew.
func _note_once(seen: Dictionary, box: Node, opened: bool) -> void:
	var id := box.get_instance_id()
	if not opened:
		seen.erase(id)
	elif not seen.has(id):
		seen[id] = true
		note_loot()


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
	add_cash(till.payout, till.title())
	return true


func _raise_tills() -> void:
	for row: Array in Spots.TILLS:
		var till := Till.new()
		var pay := _dice.randi_range(CASH_MIN, CASH_MAX)
		if int(row[1]) == Till.Kind.SAFE:
			pay = _dice.randi_range(SAFE_MIN, SAFE_MAX)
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
		var at := zone.to_local(till.global_position)
		var gap := Vector2(here.x - at.x, here.z - at.z).length()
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
