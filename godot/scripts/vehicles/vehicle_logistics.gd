extends Node3D
## The vehicles as a base on the move: trunks to load, cans to fill them up from, kits to mend
## them with, and the field pack a player carries it all in. open_world.gd adds one, tells it when
## the key is free and asks it whether it wants the key.
##
## At the tail of a vehicle, or a helicopter's cargo doors, the key opens the trunk. With a can in
## the pack and room in the tank it pours first, with a repair kit and a hurt engine it mends, and
## holding the key still opens the trunk.
##
## A trunk is this player's own, as the stash lockers are: friends in the same world see their own
## things in it. The fuel and the engine are the vehicle's, and shared like the rest of it.

const Aim := preload("res://scripts/aim_use.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const TrunkUi := preload("res://scripts/vehicles/vehicle_trunk_ui.gd")
const Save := preload("res://scripts/vehicles/logistics_save.gd")
const FieldGear := preload("res://scripts/field_gear/field_gear.gd")
const Sounds := preload("res://scripts/vehicles/logistics_sounds.gd")
const Supplies := preload("res://scripts/world_gen/interactive_props/logistics_supplies.gd")
const Meshes := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const PACK_SLOTS := 24
const PACK_MOST := 40
const WORK_SIGHT := 20.0  # Nobody reaches a vehicle whose middle is further off.
const TRUNK_REACH := 2.6  # Further from the bodywork than this, the trunk shuts.
const HOLD := 0.38  # Seconds on the key that open the trunk when a can would be poured.
const STILL := 1.0  # Metres a second. Anything faster is leaving.
const ANSWER := 2.0  # How long another game gets to say that the fuel arrived.
const HEAL := 35.0  # As in world_loot_crates.gd.
const PLATE := 50.0
const PATCH := 25.0  # Armor that Field Repair makes of so much Raw Salvage.
const PATCH_COSTS := 3
const SHOWN := 1.25
const SAVE_EVERY := 20.0
const GOOD := Color("4ED8C8")
const GOLD := Color("F7B317")
const DULL := Color("9AA7B8")
const KITS := {"barricade": "wood", "roadblock": "metal"}
const MELTS := {"ingot": 45, "marine_part": 15, "steel": 8, "salvage": 1}  # The Scrap that one of these comes to.

var pack := Trunk.new(PACK_SLOTS)
var hud: LootHud
var ui: TrunkUi
var supplies: Supplies
## When set, used instead of Account so a check can sign a name in.
var owner_name := ""

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _took := -9  # The frame of the press that closed the trunk.
var _pressing: Node3D
var _held := 0.0
var _wrenching: Node3D
## A can or kit on its way into a vehicle that another game runs: {vehicle, item, source, before, left}.
var _pending: Dictionary = {}
var _saved: Dictionary = {}
var _save_wait := SAVE_EVERY
var _chip: PanelContainer
var _chip_words: Label
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "VehicleLogistics"
	_world = world
	_zone = zone
	pack.on_a_back = true
	_player = player
	player.carry = Carry.new(player, pack)
	pack.plates_fit = player.carry.plates_fit


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = LootHud.new()
	add_child(hud)
	hud.name = "LogisticsHud"
	_build_chip()
	ui = TrunkUi.new()
	ui.keeper = self
	add_child(ui)
	supplies = Supplies.new()
	supplies.setup(_zone, _player)
	supplies.stock = _world.get("stock")
	supplies.give_back = _give_back
	add_child(supplies)
	for craft: Node3D in vehicles().values():
		craft.rear_is_cargo = true
	var forts: Variant = _world.get("forts")
	if is_instance_valid(forts):
		forts.packed.connect(_on_wall_packed)
		forts.kit_used.connect(_on_kit_used)
	if not WorldSfx.silent:
		for cue: String in Sounds.CUES:
			Sounds.cue(cue)
		for i in 3:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			voice.unit_size = 6.0
			voice.max_distance = 36.0
			voice.volume_db = -5.0
			add_child(voice)
			_voices.append(voice)
	restore()


func _exit_tree() -> void:
	close_trunk()
	save()


## Every vehicle by the name it is saved under.
func vehicles() -> Dictionary:
	var found := {}
	var buggies: Variant = _world.get("buggies")
	if buggies is Dictionary:
		found.merge(buggies)
	var air: Variant = _world.get("aircraft")
	if is_instance_valid(air):
		for id: String in air.helicopters:
			found["air_" + id] = air.helicopters[id]
	return found


## The floating origin moved.
func shift_world(by: Vector3) -> void:
	global_position += by


# The key

func ui_open() -> bool:
	return ui.is_open()


func offered() -> String:
	return hud.offered()


## Every frame. `free` says that nothing else wants the key just now. True if this does.
func tick(free: bool, key: String, pressed: bool) -> bool:
	if Engine.get_process_frames() - _took < 2:
		pressed = false  # It closed the trunk.
	if ui.is_open():
		hud.offer("", "")
		_pressing = null
		if Boot.map_open or _player.dying or _player.in_match or not _can_reach(ui.vehicle):
			close_trunk()
		return true
	if not free or not _pending.is_empty():
		hud.offer("", "")
		hud.progress(-1.0)
		_pressing = null
		_stop_wrench()
		return false
	var job := job_near()
	if job.is_empty():
		_pressing = null
		_stop_wrench()
		hud.progress(-1.0)
		return _tick_pickups(key, pressed)
	_offer_job(key, job)
	var act: String = job["act"]
	if act == "locked":
		return true
	if act == "trunk":
		_pressing = null
		_stop_wrench()
		if pressed:
			open_trunk(job["vehicle"])
		return true
	if act == "wrench":
		_tick_wrench(job, pressed)
		return true
	_stop_wrench()
	hud.progress(-1.0)
	if pressed:
		_pressing = job["vehicle"]
		_held = 0.0
	elif _pressing != null:
		_tick_press(job)
	return true


func _tick_wrench(job: Dictionary, pressed: bool) -> void:
	var craft: Node3D = job["vehicle"]
	if pressed:
		_wrenching = craft
		_held = 0.0
	if _wrenching != craft:
		return
	if not Input.is_action_pressed("interact"):
		_stop_wrench()
		hud.progress(-1.0)
		return
	if craft.get("following") == true:
		_held += get_process_delta_time()
		hud.progress(clampf(_held / 2.8, 0.0, 1.0))
		if _held >= 2.8:
			craft.sync.ask("wrench")
			_held = 0.0
			_stop_wrench()
			hud.toast("Field repair sent", GOOD)
			SkillTrees.practise("mend", 40.0)
		return
	var share: float = craft.field_repair_step(get_process_delta_time()) if craft.has_method("field_repair_step") else 0.0
	hud.progress(share if share < 1.0 else 1.0)
	if share >= 1.0 or (craft.has_method("needs_care") and not craft.needs_care()):
		_play("repair", craft.global_position)
		hud.toast("Vehicle repaired", GOOD)
		SkillTrees.practise("mend", 40.0)
		_stop_wrench()
		hud.progress(-1.0)
		_changed()


func _stop_wrench() -> void:
	if _wrenching == null:
		return
	if is_instance_valid(_wrenching) and _wrenching.has_method("stop_field_repair"):
		_wrenching.stop_field_repair()
	_wrenching = null
	_held = 0.0


## A tap does the job. Holding the key opens the trunk instead.
func _tick_press(job: Dictionary) -> void:
	if _pressing != job["vehicle"]:
		_pressing = null
	elif not Input.is_action_pressed("interact"):
		_pressing = null
		use_on(job["vehicle"], "fuel_can" if job["act"] == "pour" else "repair_kit", pack)
	else:
		_held += get_process_delta_time()
		if _held >= HOLD and job["cargo"]:
			_pressing = null
			open_trunk(job["vehicle"])


## What the key is for on the vehicle that is aimed at: {vehicle, act, cargo}, or {}.
func job_near() -> Dictionary:
	var best := {}
	var least: RefCounted = null
	for craft: Node3D in vehicles().values():
		if craft.global_position.distance_squared_to(_player.global_position) > WORK_SIGHT * WORK_SIGHT or not _at_rest(craft):
			continue
		if craft.get("front_is_work") != null:
			craft.front_is_work = _act_for(craft) != ""
		var look := Aim.at_craft(craft, _player)
		if look == null or look.score >= Aim.bar or least and look.score >= least.score:
			continue
		var cargo: bool = craft.aims_cargo(_player)
		var act := _act_for(craft)
		if craft.care_first(_player):
			act = "wrench"
		elif not cargo and craft.seat_aimed(_player) >= 0:
			continue
		elif act == "" and cargo:
			act = "locked" if _locked(craft) else "trunk"
		if act != "":
			least = look
			best = {"vehicle": craft, "act": act, "cargo": cargo and not _locked(craft)}
	if least:
		Aim.claim(least)
	return best


func _act_for(craft: Node3D) -> String:
	if pack.count("fuel_can") > 0 and not craft.is_fuel_full():
		return "pour"
	if pack.count("repair_kit") > 0 and craft.health < Condition.FULL:
		return "mend"
	return ""


func _at_rest(craft: Node3D) -> bool:
	if craft.is_in_group("aircraft"):
		return craft.pilot == null and craft.grounded
	return craft.occupant(0) == null and craft.velocity.length() < STILL


func _can_reach(craft: Variant) -> bool:
	return is_instance_valid(craft) and _at_rest(craft) and craft.hull_gap(_player) < TRUNK_REACH


## Someone else locked it. The trunk goes with the doors.
func _locked(craft: Node3D) -> bool:
	return craft.get("locked") == true and craft.key_holder != craft.sync.id_of(_player)


func _offer_job(key: String, job: Dictionary) -> void:
	var craft: Node3D = job["vehicle"]
	var trunk := "%s (%d/%d)" % ["Open Cargo Bay" if craft.is_in_group("aircraft") else "Open Trunk", craft.trunk.used(), craft.trunk.capacity]
	match String(job["act"]):
		"trunk":
			hud.offer(key, trunk)
		"locked":
			hud.offer(key, "Trunk Locked", DULL)
		"pour":
			hud.offer(key, "Refuel with Jerry Can", GOLD, "Fuel %d%%" % ceili(craft.fuel) + _or_hold(key, trunk, job["cargo"]))
		"mend":
			hud.offer(key, "Use Repair Kit", GOLD, "Engine %d%%" % roundi(craft.health) + _or_hold(key, trunk, job["cargo"]))
		"wrench":
			var tires := "   ·   Flat tire" if craft.has_method("tires_mask") and int(craft.tires_mask()) != 0 else ""
			hud.offer(key, "Hold to Field Repair", GOLD, "Engine %d%%%s" % [roundi(craft.health), tires])
			hud.progress(craft.repair_progress if craft.get("repair_progress") != null else 0.0)


static func _or_hold(key: String, trunk: String, cargo: bool) -> String:
	return "   ·   Hold %s  %s" % [key, trunk] if cargo else ""


static func _pack_name(spare: Node3D) -> String:
	return "medkit" if spare.kind == Pickup.Kind.MEDKIT else "armor"


func _tick_pickups(key: String, pressed: bool) -> bool:
	var look := Aim.new(_player)
	supplies.weigh(look)
	var loot: Variant = _world.get("loot")
	if is_instance_valid(loot):
		for spare: Node3D in loot.spares():
			if pack.room_for({"id": _pack_name(spare), "n": 1}) > 0:
				look.place(spare, spare.global_position, 0.24, Aim.REACH, spare)
	var found: Variant = look.take()
	if found is Supplies.Supply and CarParts.is_item(found.item):
		var part := CarParts.of_item(found.item)
		hud.offer(key, "Carry " + CarParts.label_of(part), GOLD, CarParts.words_of(part))
		if pressed:
			collect(found)
		return true
	if found is Supplies.Supply:
		var supply: Supplies.Supply = found
		var label: String = Trunk.ITEMS[supply.item]["label"]
		# In a shared world a bundle goes to one player whole.
		if pack.room_for({"id": supply.item, "n": 1}) < (supply.amount if supply.ask.is_valid() else 1):
			var heavy: bool = supply.item == "armor" and _player.carry.plates_fit() < supply.amount
			hud.offer(key, "Too Heavy" if heavy else "Field Pack Full", DULL, "Drop a weapon or a plate to take the %s" % label if heavy else "Stow something in a trunk to take the %s" % label)
		else:
			hud.offer(key, "Pick Up " + label + ("  ×%d" % supply.amount if supply.amount > 1 else ""), GOLD, "Field Pack %d/%d" % [pack.used(), pack.capacity])
			if pressed:
				collect(supply)
		return true
	if found:
		var item := _pack_name(found)
		hud.offer(key, "Pack %s" % Trunk.ITEMS[item]["label"])
		if pressed:
			pack.add(item)
			loot.put_away(found)
			_changed()
			hud.offer("", "")
		return true
	hud.offer("", "")
	return false


func collect(supply: Supplies.Supply) -> bool:
	if not supply.waiting():
		return false
	if CarParts.is_item(supply.item):
		return _carry(supply)
	if supply.ask.is_valid():
		if pack.room_for({"id": supply.item, "n": 1}) >= supply.amount:
			supply.ask.call()
		return false
	var found := {"id": supply.item, "n": supply.amount}
	if supply.since > 0.0:
		found["since"] = supply.since
	var got := pack.put(found)
	if got < 1:
		return false
	supplies.collect(supply, got)
	WorldSfx.play_pickup(_player.global_position)
	var how := FieldGear.how(supply.item, Controller.in_hand())
	if AmmoTypes.is_item(supply.item):
		how = _how_to_load(supply.item)
	hud.toast("+%d %s%s" % [got, Trunk.ITEMS[supply.item]["label"], "   ·   " + how if how != "" else ""], GOLD)
	hud.offer("", "")
	_changed()
	return true


## For which gun it is, until they have loaded some. Then only when it is for none.
func _how_to_load(item: String) -> String:
	var guns := AmmoTypes.guns_for(item, _player.owned_weapons)
	if guns.is_empty():
		return "For none of your guns"
	if not _player.picked.is_empty():
		return ""
	return "Aim and press Reload to put them in your %s" % Weapons.spec(guns[0]).get("label", "")


## A part for a vehicle is too big for the pack. It goes into both hands.
func _carry(supply: Supplies.Supply) -> bool:
	var hands: Node = _world.get("part_carrier")
	if not is_instance_valid(hands) or not hands.hands_free():
		return _refuse("Your hands are full")
	if supply.ask.is_valid():
		supply.ask.call()
		return false
	hands.take(CarParts.of_item(supply.item))
	supplies.collect(supply)
	hud.offer("", "")
	return true


## Somebody else had it first.
func _give_back(item: String) -> void:
	if CarParts.is_item(item):
		_world.part_carrier.lose(CarParts.of_item(item))
		return
	for i in pack.slots.size():
		if pack.slots[i]["id"] == item:
			pack.take(i)
			_changed()
			return


## This hears the key before the vehicles do, for while the trunk is open.
func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if ui.is_open():
		# On a controller the interact button is also "up", so there it moves through the list.
		var key := event.is_action_pressed("interact") and event is not InputEventJoypadButton
		if key or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
			if key:
				_took = Engine.get_process_frames()
			close_trunk()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.physical_keycode == KEY_H and pack.count("medkit") > 0 and _hands_free():
		var kit = get_parent().get("survival") if get_parent() else null
		if kit and kit.has_method("wants_wrap_key") and kit.wants_wrap_key():
			return
		use_item(pack, pack.find("medkit"))


func _hands_free() -> bool:
	return not (Boot.map_open or _player.dying or _player.chat_controls_locked or _player.match_controls_locked or _player.overlay_locked)


# The trunk

func open_trunk(craft: Node3D) -> void:
	if ui.is_open() or not _can_reach(craft) or _locked(craft):
		return
	hud.offer("", "")
	_play("trunk", craft.global_position)
	ui.open(craft)


func close_trunk() -> void:
	if ui == null or not ui.is_open():
		return
	if is_instance_valid(ui.vehicle) and ui.vehicle.is_inside_tree():
		_play("trunk", ui.vehicle.global_position)
	ui.close()
	save()


## Moves one slot of the pack into the trunk, or as much of it as fits.
func stow(trunk: Trunk, index: int) -> bool:
	return _move(pack, trunk, index, "The trunk is full")


## Takes one slot out of the trunk. Guns go to the hands and ammo to the gun it is for.
func withdraw(trunk: Trunk, index: int) -> bool:
	if index < 0 or index >= trunk.slots.size():
		return false
	var slot := trunk.slots[index]
	match slot["id"]:
		"weapon":
			return _take_weapon(trunk, index)
		"ammo":
			return _take_ammo(trunk, index)
	if CarParts.is_item(slot["id"]):
		if not _world.part_carrier.hands_free():
			return _refuse("Your hands are full")
		trunk.take(index)
		close_trunk()
		_world.part_carrier.take(CarParts.of_item(slot["id"]))
		_changed()
		return true
	return _move(trunk, pack, index, "Too heavy. You carry %s" % _player.carry.words() if slot["id"] == "armor" and _player.carry.plates_fit() < 1 else "Your field pack is full")


func _move(from: Trunk, to: Trunk, index: int, full: String) -> bool:
	if index < 0 or index >= from.slots.size():
		return false
	var slot := from.slots[index]
	var done := to.put(slot)
	if done < 1:
		return _refuse(full)
	from.take(index, done)
	_changed()
	return true


## A gun, the one in hand unless it is said which, with its rarity and its rounds.
func stow_weapon(trunk: Trunk, kind := "") -> bool:
	if kind == "":
		kind = _player.weapon
	if kind == "" or Weapons.is_melee(kind):
		return _refuse("No firearm in hand")
	_player.unload_special(kind)
	var bag: Dictionary = _player._ammo.get(kind, {})
	var slot := {"id": "weapon", "n": 1, "weapon": kind, "rarity": _player.loot_rarity_of(kind), "mag": int(bag.get("mag", 0)), "reserve": _player.spare_with(kind), "dirt": Carry.dirt_on(_player, kind), "parts": GunParts.on(kind).duplicate()}
	if trunk.put(slot) < 1:
		return _refuse("The trunk is full")
	_player.drop_weapon(kind)
	_changed()
	return true


func _take_weapon(trunk: Trunk, index: int) -> bool:
	var kind: String = trunk.slots[index]["weapon"]
	if _player.weapon == kind:
		return _refuse("Stow the %s in your hands first" % Weapons.spec(kind).get("label", kind))
	if not _player.carry.can_take(kind):
		return _refuse(_player.carry.refusal(kind))
	var slot := trunk.take(index)
	# Spare rounds picked up since then are kept.
	var spare := int(_player._ammo[kind]["reserve"]) if _player._ammo.has(kind) else 0
	Carry.take_used(_player, kind, int(slot["rarity"]), float(slot.get("dirt", 0.0)), GunParts.in_row(kind, slot))
	# One of the same kind that is carried stays as it is, and may have a smaller magazine.
	var fits: int = mini(int(slot["mag"]), _player.mag_capacity(kind))
	_player._ammo[kind]["mag"] = fits
	_player._ammo[kind]["reserve"] = maxi(spare, int(slot["reserve"])) + int(slot["mag"]) - fits
	_changed()
	return true


## Two magazines of spare rounds for the gun in hand, or whatever is left.
func stow_ammo(trunk: Trunk) -> bool:
	var kind: String = _player.weapon
	if kind == "" or Weapons.is_melee(kind) or not _player._ammo.has(kind):
		return _refuse("No firearm in hand")
	var bag: Dictionary = _player._ammo[kind]
	var rounds := mini(int(bag["reserve"]), maxi(1, int(Weapons.spec(kind)["mag"])) * 2)
	if rounds < 1:
		return _refuse("No spare ammo for it")
	var done := trunk.put({"id": "ammo", "n": rounds, "weapon": kind})
	if done < 1:
		return _refuse("The trunk is full")
	bag["reserve"] = int(bag["reserve"]) - done
	_changed()
	return true


func _take_ammo(trunk: Trunk, index: int) -> bool:
	var kind: String = trunk.slots[index]["weapon"]
	var caliber := String(Weapons.spec(kind).get("caliber", ""))
	if caliber != "" and not _player._ammo.has(kind):
		kind = _player.gun_for(caliber)  # Any gun that fires the same round will do.
	if not _player._ammo.has(kind):
		return _refuse("You carry nothing that fires it")
	var bag: Dictionary = _player._ammo[kind]
	var room := SkillTrees.most_reserve(kind) - int(bag["reserve"])
	if room < 1:
		return _refuse("Ammo already full")
	var out := trunk.take(index, room)
	bag["reserve"] = int(bag["reserve"]) + int(out["n"])
	_changed()
	return true


## A plate off the player's own armor.
func stow_armor(trunk: Trunk) -> bool:
	if _player.armor < PLATE:
		return _refuse("No whole plate to spare")
	if trunk.add("armor") < 1:
		return _refuse("The trunk is full")
	_player.give_up(0.0, PLATE)
	_changed()
	return true


# Using things

## Uses one thing out of the pack or the trunk that is open.
func use_item(source: Trunk, index: int) -> bool:
	if index < 0 or index >= source.slots.size():
		return false
	if _player.in_match:
		return _refuse("Not during a match")
	var item: String = source.slots[index]["id"]
	match item:
		"fuel_can", "repair_kit":
			return ui.is_open() and use_on(ui.vehicle, item, source)
		"medkit", "armor":
			var good: float = _player.heal(HEAL) if item == "medkit" else _player.add_armor(PLATE)
			if good <= 0.0:
				return _refuse("Health already full" if item == "medkit" else "Armor already full")
			source.take(index)
			if item == "medkit" and _player.has_method("act"):
				_player.act("wrap")
				if _player.survival:
					_player.survival.on_medkit()
			WorldSfx.play_pickup(_player.global_position)
			hud.toast("+%d %s" % [ceili(good), "Medkit" if item == "medkit" else "Armor Plate"], GOOD)
			_changed()
			return true
		"painkillers", "adrenaline", "duct_tape", "poncho", "banknotes":
			var kit: Variant = _world.get("survival")
			return is_instance_valid(kit) and kit.quick.use(item, source)
		"salvage":
			match salvage_makes(_player):
				"armor":
					return _patch_armor(source)
				"rounds":
					return _load_rounds(source)
				"special":
					return _load_special(source)
			return _melt_all(source, index)
		"book_guns", "book_cars", "book_locks":
			if SkillTrees.live() == null or not SkillTrees.live().read_book(item):
				return _refuse("You know this one by heart")
			WorldSfx.play_pickup(_player.global_position)
			hud.toast("You read %s" % Trunk.ITEMS[item]["label"], GOOD)
			_changed()
			return true
		"bundle":
			return _unpack(source, index)
		"barricade", "roadblock":
			var forts: Variant = _world.get("forts")
			if not is_instance_valid(forts) or source != pack and not _move(source, pack, index, "Your field pack is full"):
				return false
			close_trunk()
			forts.begin_kit(KITS[item])
			return true
		"ingot", "marine_part", "steel":
			var wallet: Variant = _world.get("trading")
			if not is_instance_valid(wallet):
				return false
			if wallet.scrap_full():
				return _refuse(wallet.FULL_WORDS)
			source.take(index)
			wallet.add_scrap(MELTS[item])
			_changed()
			return true
	return AmmoTypes.is_item(item) and _put_in(item, source)


## Special rounds, into the gun in hand if it fires them, or else into the first that does.
func _put_in(item: String, source: Trunk) -> bool:
	var guns := AmmoTypes.guns_for(item, [_player.weapon] + _player.owned_weapons)
	if guns.is_empty():
		return _refuse("None of your guns fires these")
	if source != pack or _player.hands_full or _player.dying:
		return false
	_player.equip_weapon(guns[0])
	if _player.weapon != guns[0] or not _player.pick_round(guns[0], AmmoTypes.kind_in(item)):
		return false
	hud.toast("%s for the %s" % [AmmoTypes.label_of(item), Weapons.spec(guns[0]).get("label", "")], GOOD)
	return true


## Raw salvage comes by the armful, and is worth little apiece.
func _melt_all(source: Trunk, index: int) -> bool:
	var wallet: Variant = _world.get("trading")
	if not is_instance_valid(wallet):
		return false
	if wallet.scrap_full():
		return _refuse(wallet.FULL_WORDS)
	# What does not fit stays as it is.
	var got := source.take(index, mini(int(source.slots[index]["n"]), ceili(float(wallet.scrap_fits()) / MELTS["salvage"])))
	wallet.add_scrap(int(got["n"]) * MELTS["salvage"])
	_changed()
	return true


## What this player can make of Raw Salvage with their own hands just now: "armor", "rounds",
## "special" when they have all the ordinary ones they can carry, or "".
static func salvage_makes(who: Node) -> String:
	var patches := SkillTrees.modifier("field_repair_bonus") > 0.5
	if SkillTrees.modifier("hand_load_bonus") > 0.5 and who.wants_ammo() and (not patches or who.armor >= who.MAX_ARMOR):
		return "rounds"
	if SkillTrees.modifier("hand_load_bonus") > 0.5 and hand_loads(who) != "" and (not patches or who.armor >= who.MAX_ARMOR):
		return "special"
	return "armor" if patches else ""


## The special round that a hand loader makes for the gun in hand: what it is loaded with now, or
## else the first kind there is for it.
static func hand_loads(who: Node) -> String:
	var kinds := AmmoTypes.kinds(who.weapon)
	if kinds.is_empty() or AmmoTypes.pack() == null:
		return ""
	return who.next_round(who.weapon) if who.next_round(who.weapon) in kinds else kinds[0]


## Hand loader: a magazine for the gun in hand.
func _load_rounds(source: Trunk) -> bool:
	if source.count("salvage") < PATCH_COSTS:
		return _refuse("Needs %d Raw Salvage" % PATCH_COSTS)
	# Not add_ammo(), which also fills the belts of the guns on vehicles.
	var kind: String = _player.ammo_gun()
	var got: Dictionary = _player.add_rounds(kind, int(Weapons.spec(kind).get("pack", Weapons.spec(kind)["mag"])))
	if int(got["amount"]) <= 0:
		return _refuse("Ammo already full")
	for i in PATCH_COSTS:
		source.spend("salvage")
	_play("repair", _player.global_position)
	SkillTrees.practise("load")
	hud.toast("+%d %s rounds   ·   %d Raw Salvage used" % [int(got["amount"]), Weapons.spec(got["weapon"]).get("label", ""), PATCH_COSTS], GOOD)
	_changed()
	return true


## Hand loader, with every pocket full of ordinary rounds: some of the better ones.
func _load_special(source: Trunk) -> bool:
	if source.count("salvage") < PATCH_COSTS:
		return _refuse("Needs %d Raw Salvage" % PATCH_COSTS)
	var item := AmmoTypes.item_of(_player.weapon, hand_loads(_player))
	for i in PATCH_COSTS:
		source.spend("salvage")
	@warning_ignore("integer_division")
	var made := maxi(1, AmmoTypes.box_of(item) / 2)
	AmmoTypes.pocket(item, made)
	_play("repair", _player.global_position)
	SkillTrees.practise("load")
	hud.toast("+%d %s   ·   %d Raw Salvage used" % [made, AmmoTypes.label_of(item), PATCH_COSTS], GOOD)
	return true


## Field Repair: plates cut from raw salvage, wherever the player stands.
func _patch_armor(source: Trunk) -> bool:
	if source.count("salvage") < PATCH_COSTS:
		return _refuse("Needs %d Raw Salvage" % PATCH_COSTS)
	var good: float = _player.add_armor(PATCH)
	if good <= 0.0:
		return _refuse("Armor already full")
	for i in PATCH_COSTS:
		source.spend("salvage")
	_play("repair", _player.global_position)
	SkillTrees.practise("patch")
	hud.toast("+%d Armor   ·   %d Raw Salvage used" % [ceili(good), PATCH_COSTS], GOOD)
	_changed()
	return true


## A Supply Bundle is a magazine for the gun in hand and a bandage.
func _unpack(source: Trunk, index: int) -> bool:
	if not open_bundle():
		return _refuse("Ammo and bandages are full")
	source.take(index)
	_changed()
	return true


## Gives what is in a bundle, as far as there is room for it. False if there is none at all.
func open_bundle() -> bool:
	var got: Dictionary = _player.add_ammo(1)
	var kit: Variant = _world.get("survival")
	var words := PackedStringArray()
	if int(got["amount"]) > 0:
		words.append("+%d %s rounds" % [int(got["amount"]), Weapons.spec(got["weapon"]).get("label", "")])
	if is_instance_valid(kit) and kit.grant_bandage(1) > 0:
		words.append("+1 Bandage")
	if words.is_empty():
		return false
	WorldSfx.play_pickup(_player.global_position)
	hud.toast(", ".join(words), GOOD)
	return true


## Pours a can or spends a repair kit on a vehicle. False if it would do nothing.
func use_on(craft: Node3D, item: String, source: Trunk) -> bool:
	if not is_instance_valid(craft) or source.count(item) < 1 or not _pending.is_empty():
		return false
	var fuel := item == "fuel_can"
	if craft.is_fuel_full() if fuel else (craft.health >= Condition.FULL and not (craft.has_method("needs_care") and craft.needs_care())):
		return _refuse("The tank is full" if fuel else "The engine is sound")
	if craft.get("following") == true:
		# Another game or the server runs it. The can is only used up once they say it went in.
		_pending = {"vehicle": craft, "item": item, "source": source, "before": craft.fuel if fuel else craft.health, "left": ANSWER}
		craft.sync.ask("fuel" if fuel else "mend")
		return true
	var gain: float = craft.add_fuel(Condition.CAN) if fuel else craft.repair_vehicle(Condition.KIT)
	_spent(craft, item, source, gain)
	return true


func _spent(craft: Node3D, item: String, source: Trunk, gain: float) -> void:
	source.spend(item)
	_show_use(craft, item)
	if item == "fuel_can":
		_play("pour", craft.global_position)
		hud.toast("+%d%% Fuel   ·   Tank %d%%" % [roundi(gain), ceili(craft.fuel)], GOOD)
	else:
		_play("repair", craft.global_position)
		SkillTrees.practise("mend", gain)
		hud.toast("+%d%% Engine   ·   Now %d%%" % [roundi(gain), roundi(craft.health)], GOOD)
	_changed()


func _tick_pending(delta: float) -> void:
	if _pending.is_empty():
		return
	var craft: Variant = _pending["vehicle"]
	if not is_instance_valid(craft):
		_pending = {}
		return
	var now: float = craft.fuel if _pending["item"] == "fuel_can" else craft.health
	_pending["left"] = float(_pending["left"]) - delta
	var gain := now - float(_pending["before"])
	if gain > 0.5:
		var done := _pending
		_pending = {}
		_spent(craft, done["item"], done["source"], gain)
	elif float(_pending["left"]) <= 0.0:
		_pending = {}
		_refuse("That did not work. Nothing was used up")


## The can tipped up at the filler with fuel running out of it, or the kit set down beside it.
func _show_use(craft: Node3D, item: String) -> void:
	var shown := Node3D.new()
	craft.add_child(shown)
	var thing := Meshes.make(item)
	shown.add_child(thing)
	shown.global_transform = craft.filler_place()
	if item == "fuel_can":
		thing.position = Vector3(-0.12, 0.06, 0)
		var stream := MeshInstance3D.new()
		var thread := CylinderMesh.new()
		thread.top_radius = 0.012
		thread.bottom_radius = 0.007
		thread.height = 0.24
		stream.mesh = thread
		var amber := StandardMaterial3D.new()
		amber.albedo_color = Color("C98A2B")
		amber.roughness = 0.25
		stream.material_override = amber
		stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stream.position = Vector3(0.36, -0.03, 0)
		stream.visible = false
		shown.add_child(stream)
		var tip := shown.create_tween()
		tip.tween_property(thing, "rotation:z", -1.9, 0.28).set_trans(Tween.TRANS_SINE)
		tip.tween_callback(stream.show)
		tip.tween_interval(SHOWN - 0.5)
		tip.tween_callback(stream.hide)
		tip.tween_property(thing, "rotation:z", 0.0, 0.22)
		tip.tween_callback(shown.queue_free)
	else:
		thing.position = Vector3(0, -0.2, 0)
		var work := shown.create_tween()
		work.tween_interval(SHOWN)
		work.tween_callback(shown.queue_free)


func _on_wall_packed(kind: String) -> void:
	var item := "roadblock" if kind == "metal" else "barricade"
	if pack.add(item) > 0:
		hud.toast("+1 %s" % Trunk.ITEMS[item]["label"], GOLD)
		_changed()


func _on_kit_used(kind: String) -> void:
	if pack.spend("roadblock" if kind == "metal" else "barricade"):
		_changed()


# Saving

func save() -> void:
	if not Save.allowed():
		return
	var rows: Dictionary = _saved.get("vehicles", {}).duplicate()
	var all := vehicles()
	for id: String in all:
		var craft: Variant = all[id]
		if not is_instance_valid(craft):
			continue
		var row: Dictionary = rows.get(id, {}).duplicate() if rows.get(id) is Dictionary else {}
		row["trunk"] = craft.trunk.pack_rows()
		if _own_wear(craft):
			row["fuel"] = snappedf(craft.fuel, 0.1)
			row["health"] = snappedf(craft.health, 0.1)
			if craft.has_method("tires_told"):
				row["tires"] = craft.tires_told()
		rows[id] = row
	var data := {"vehicles": rows, "pack": pack.pack_rows()}
	if data != _saved and Save.write(Save.owner_key(owner_name), data):
		_saved = data


func restore() -> void:
	_saved = Save.read(Save.owner_key(owner_name))
	if _saved.get("vehicles") is not Dictionary:
		_saved["vehicles"] = {}
	# Perks that add slots are only counted later on, and nothing may be lost before they are.
	pack.capacity = PACK_MOST
	pack.load_rows(_saved.get("pack"))
	pack.capacity = PACK_SLOTS
	var all := vehicles()
	for id: String in all:
		var row: Variant = _saved["vehicles"].get(id)
		if row is not Dictionary:
			continue
		var craft: Node3D = all[id]
		craft.trunk.load_rows(row.get("trunk"))
		if _own_wear(craft):
			craft.fuel = minf(Save.percent(row.get("fuel"), craft.fuel), float(craft.get("fuel_max")) if craft.get("fuel_max") != null else 100.0)
			craft.health = Save.percent(row.get("health"), craft.health, Condition.HEALTH_LEAST)
			if craft.has_method("apply_tires_mask") and (row.get("tires") is float or row.get("tires") is int):
				craft.apply_tires_mask(int(row.get("tires")))
	_show_pack()


## The fuel and the engine of a vehicle that somebody else runs are theirs to remember.
func _own_wear(craft: Node3D) -> bool:
	return not craft.sync.shared if craft.is_in_group("aircraft") else not Net.using_dedicated and craft.following != true


func _changed() -> void:
	_show_pack()
	ui.refresh()
	save()


# Every frame

func _process(delta: float) -> void:
	_tick_pending(delta)
	# The open world shows it in the corner and in the backpack.
	_chip.get_parent().visible = not _player.has_meta("tactical_hotbar") and pack.used() > 0 and not Boot.map_open and not ui.is_open() and not _player.match_controls_locked
	if ui.is_open():
		ui.show_gauges()
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = SAVE_EVERY
		save()


# On the screen

## What is in the pack, in a line at the side of the screen.
func _build_chip() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PackHud"
	layer.layer = 6
	add_child(layer)
	_chip = LootHud._plate(GOLD)
	_chip_words = LootHud._label(_chip, 15, Color("FFF4D6"))
	_chip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_chip.offset_right = -24
	_chip.offset_left = -24
	_chip.offset_top = 268
	layer.add_child(_chip)


func _show_pack() -> void:
	var lines := PackedStringArray()
	for slot in pack.slots:
		lines.append(Trunk.label_of(slot) + ("    %s Use" % Controller.either("[H]", "[Hold Left]") if slot["id"] == "medkit" else ""))
	_chip_words.text = "\n".join(lines)
	_chip.reset_size()


func _refuse(words: String) -> bool:
	hud.toast(words, DULL)
	if ui and ui.is_open():
		ui.say(words)
	return false


func _play(cue: String, at: Vector3) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = Sounds.cue(cue)
	voice.global_position = at + Vector3.UP * 0.8
	voice.play()
