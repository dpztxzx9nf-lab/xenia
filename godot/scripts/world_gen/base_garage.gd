extends Node3D
## Vehicle Garage Bay and hydraulic lift for every clan base.
##
## Drive a highway vehicle onto the pad, or land a helicopter beside it, then use the console
## to refuel, repair and fit permanent Scrap upgrades. Power on the base makes the work faster
## and cheaper. The bay itself can be raised with Scrap. Claims, bay levels and vehicle fittings
## are kept per player in the clan bases file.

const Aim := preload("res://scripts/aim_use.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Look := preload("res://scripts/world_gen/base_garage_mesh.gd")
const Hud := preload("res://scripts/world_gen/base_garage_hud.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")

const TURN := 1.3  # Seconds from one pull on a wrench to the next.
const BAY_REACH := 4.6
const LIFTS_EVERY := 0.2
const HELI_REACH := 5.4
const BAY_MAX := 3
const BAY_COST: Array[int] = [0, 0, 45, 90]
const ARMOR_COST := 35
const FUEL_COST := 30
const TRUNK_COST := 28
const TRUNK_EXTRA := 4
const FUEL_GAIN := 1.4
const ARMOR_SCALE := 0.62
const RAM_GAIN := 1.35
const SERVICE_ON := 6
const SERVICE_OFF := 14
const TIME_ON := 0.9
const TIME_OFF := 2.1

## The clan bases this belongs to.
var clan: Node3D
var hud: Hud
var prompt: LootHud

var _player: CharacterBody3D
var _bays: Array[Dictionary] = []
var _held: Dictionary = {}  # base id -> {level}
var _fits: Dictionary = {}  # vehicle id -> {armor, fuel, trunk}
var _lift_wait := 0.0
var _job: Dictionary = {}  # {craft, base, left, total}
var _took := -9  # The frame of the last press that a screen used up.


func setup(bases: Node3D, player: CharacterBody3D) -> void:
	name = "BaseGarage"
	clan = bases
	_player = player


func _ready() -> void:
	hud = Hud.new()
	hud.setup(_player, self)
	add_child(hud)
	prompt = LootHud.new()
	prompt.name = "GaragePrompt"
	add_child(prompt)
	for i in clan.bases.size():
		_bays.append(_raise(i))
	load_state()
	apply_all()


func ui_open() -> bool:
	return hud.is_open()


func offered() -> String:
	return prompt.offered()


func tick(free: bool, key: String, pressed: bool) -> void:
	if Engine.get_process_frames() - _took < 2:
		pressed = false
	if hud.is_open():
		prompt.offer("", "")
		if pressed:
			hud.close()
			_took = Engine.get_process_frames()
		return
	if not free:
		prompt.offer("", "")
		return
	var i := _console_near()
	if i < 0:
		prompt.offer("", "")
		return
	if not clan.claimed(i):
		prompt.offer(key, "Garage locked. Claim the base at the terminal")
		return
	if not clan.is_mine(i) and clan.claimed(i):
		prompt.offer(key, "Held by [%s]" % clan.bases[i]["tag"])
		return
	prompt.offer(key, "Garage Console")
	if pressed:
		hud.open_for(i)
		prompt.offer("", "")
		_took = Engine.get_process_frames()


func present(delta: float) -> void:
	_tick_job(delta)
	_lift_wait -= delta
	if _lift_wait <= 0.0:
		_lift_wait = LIFTS_EVERY
		_tick_lifts()


func relight() -> void:
	for i in _bays.size():
		_light(i)
		Look.set_console(_bays[i]["console"], clan.powered(i), clan.claimed(i))


func shift_world(_by: Vector3) -> void:
	pass


# Asking

func bay_of(i: int) -> Dictionary:
	return _bays[i] if i >= 0 and i < _bays.size() else {}


func bay_level(i: int) -> int:
	if i < 0 or i >= clan.bases.size():
		return 1
	var row: Variant = _held.get(String(clan.bases[i]["id"]), {})
	return clampi(int(row.get("level", 1)) if row is Dictionary else 1, 1, BAY_MAX)


func vehicle_on_bay(i: int) -> Node3D:
	if i < 0 or i >= clan.bases.size():
		return null
	var pad: Vector3 = (_bays[i]["bay"] as Node3D).global_position
	var best: Node3D = null
	var gap := INF
	var fleet := _vehicles()
	for id: String in fleet:
		var craft: Node3D = fleet[id]
		if not is_instance_valid(craft):
			continue
		var reach := HELI_REACH if craft.is_in_group("aircraft") else BAY_REACH
		if craft.is_in_group("aircraft") and craft.get("grounded") != true:
			continue
		var far := Vector2(craft.global_position.x - pad.x, craft.global_position.z - pad.z).length()
		if far < reach and far < gap and absf(craft.global_position.y - pad.y) < 3.2:
			gap = far
			best = craft
	return best


func vehicle_id(craft: Node3D) -> String:
	for id: String in _vehicles():
		if _vehicles()[id] == craft:
			return id
	return ""


func fittings(id: String) -> Dictionary:
	var row: Variant = _fits.get(id, {})
	if row is Dictionary:
		return {"armor": row.get("armor") == true, "fuel": row.get("fuel") == true, "trunk": row.get("trunk") == true}
	return {"armor": false, "fuel": false, "trunk": false}


func scrap() -> int:
	var trade: Variant = _world().get("trading") if _world() else null
	return trade.within_reach().y if trade != null else 0


func service_cost(i: int) -> int:
	var cost := SERVICE_ON if clan.powered(i) else SERVICE_OFF
	return maxi(2, cost - (bay_level(i) - 1) * 2)


func service_time(i: int) -> float:
	var wait := TIME_ON if clan.powered(i) else TIME_OFF
	return maxf(0.35, wait - (bay_level(i) - 1) * 0.25)


func lamp_hdr(i: int) -> float:
	return Look.lamp_hdr(_bays[i]["bay"]) if i >= 0 and i < _bays.size() else 0.0


func lamps_on(i: int) -> bool:
	return clan.powered(i) and lamp_hdr(i) > WorldGrade.GLOW_FROM


func base_title(i: int) -> String:
	return "GARAGE  ·  %s" % String(clan.bases[i]["name"]).to_upper() if i >= 0 else "GARAGE"


func console_note(i: int) -> String:
	var craft := vehicle_on_bay(i)
	var power := "POWER ON  ·  faster, cheaper work" if clan.powered(i) else "BLACKOUT  ·  hand tools, slower and dearer"
	if craft == null:
		return "Bay level %d. Pull a vehicle onto the pad, or land a helicopter beside it.  %s" % [bay_level(i), power]
	return "%s on the pad.  Fuel %d%%   Engine %d%%   Trunk %d/%d.  %s" % [
		craft.class_title() if craft.has_method("class_title") else "VEHICLE",
		ceili(craft.fuel), ceili(craft.health), craft.trunk.used(), craft.trunk.capacity, power]


func console_rows(i: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var craft := vehicle_on_bay(i)
	var busy := not _job.is_empty()
	var cost := service_cost(i)
	var need: bool = craft != null and (craft.fuel < _fuel_cap(craft) - 0.4 or craft.health < _health_cap(craft) - 0.4)
	rows.append({"act": "service", "ok": craft != null and need and not busy and scrap() >= cost, "label": "1   Refuel & Full Repair    %d scrap    %.1fs" % [cost, service_time(i)]})
	var id := vehicle_id(craft) if craft else ""
	var fit := fittings(id)
	rows.append({"act": "armor", "ok": craft != null and not fit["armor"] and scrap() >= ARMOR_COST, "label": "2   Reinforced Bumper / Hull Armor    %d scrap" % ARMOR_COST if not fit["armor"] else "2   Hull Armor fitted"})
	rows.append({"act": "fuel", "ok": craft != null and not fit["fuel"] and scrap() >= FUEL_COST, "label": "3   Extended Fuel Tank  +40%%    %d scrap" % FUEL_COST if not fit["fuel"] else "3   Extended tank fitted"})
	rows.append({"act": "trunk", "ok": craft != null and not fit["trunk"] and scrap() >= TRUNK_COST, "label": "4   Expanded Cargo Trunk  +%d slots    %d scrap" % [TRUNK_EXTRA, TRUNK_COST] if not fit["trunk"] else "4   Expanded trunk fitted"})
	var level := bay_level(i)
	if level < BAY_MAX:
		var raise := BAY_COST[level + 1]
		rows.append({"act": "bay", "ok": scrap() >= raise, "label": "5   Upgrade Garage Bay to level %d    %d scrap" % [level + 1, raise]})
	else:
		rows.append({"act": "bay", "ok": false, "label": "5   Garage Bay is fully raised"})
	rows.append({"act": "close", "ok": true, "label": "Close"})
	return rows


func choose(i: int, act: String) -> bool:
	match act:
		"service":
			return start_service(i)
		"armor", "fuel", "trunk":
			return buy_upgrade(i, act)
		"bay":
			return upgrade_bay(i)
		"close":
			hud.close()
			return true
	return false


# Work

func start_service(i: int, instant := false) -> bool:
	var craft := vehicle_on_bay(i)
	if craft == null or not clan.claimed(i) or not _job.is_empty():
		return false
	if craft.fuel >= _fuel_cap(craft) - 0.4 and craft.health >= _health_cap(craft) - 0.4:
		return false
	var cost := service_cost(i)
	if not _spend(cost):
		return false
	if instant:
		_finish_service(craft)
		return true
	_job = {"craft": craft, "base": i, "left": service_time(i), "total": service_time(i)}
	Look.set_lift(_bays[i]["bay"], true)
	return true


func finish_service_now() -> void:
	if _job.is_empty():
		return
	_finish_service(_job["craft"])
	_job = {}


func buy_upgrade(i: int, kind: String) -> bool:
	var craft := vehicle_on_bay(i)
	var id := vehicle_id(craft) if craft else ""
	if craft == null or id == "" or kind not in ["armor", "fuel", "trunk"]:
		return false
	var fit := fittings(id)
	if fit[kind]:
		return false
	var price := ARMOR_COST if kind == "armor" else (FUEL_COST if kind == "fuel" else TRUNK_COST)
	if not _spend(price):
		return false
	fit[kind] = true
	WorldSfx.play_3d("weld", craft.global_position + Vector3.UP * 0.6, -4.0, 40.0, 8.0)
	_fits[id] = fit
	apply_to(craft, id)
	_keep()
	prompt.toast("%s fitted" % kind.to_upper(), Color("F7B317"))
	return true


func upgrade_bay(i: int) -> bool:
	if not clan.claimed(i):
		return false
	var level := bay_level(i)
	if level >= BAY_MAX:
		return false
	if not _spend(BAY_COST[level + 1]):
		return false
	_held[String(clan.bases[i]["id"])] = {"level": level + 1}
	_keep()
	prompt.toast("GARAGE BAY  LEVEL %d" % (level + 1), Color("4ED8C8"))
	return true


func apply_all() -> void:
	for id: String in _vehicles():
		apply_to(_vehicles()[id], id)


func apply_to(craft: Node3D, id: String) -> void:
	if craft == null or not is_instance_valid(craft):
		return
	var fit := fittings(id)
	craft.set_meta(&"garage_fit", fit)
	craft.set("fuel_max", 100.0 * FUEL_GAIN if fit["fuel"] else 100.0)
	craft.set("health_max", 100.0)
	craft.set("damage_scale", ARMOR_SCALE if fit["armor"] else 1.0)
	craft.set("ram_power", RAM_GAIN if fit["armor"] else 1.0)
	var room := _base_trunk(craft) + (TRUNK_EXTRA if fit["trunk"] else 0)
	craft.trunk.capacity = room
	craft.fuel = minf(craft.fuel, _fuel_cap(craft))
	craft.health = minf(craft.health, _health_cap(craft))
	Look.fit_kit(craft, fit["armor"], fit["trunk"])
	_reload_trunk(craft, id)


func wipe() -> void:
	_held.clear()
	_fits.clear()
	_job = {}
	apply_all()


# Persistence. Same file as the claims, under a key of its own.

func save_state() -> void:
	var blob: Dictionary = clan.stash._read_file()
	blob[_slot_key()] = {"bays": _held.duplicate(true), "vehicles": _fits.duplicate(true)}
	var file := FileAccess.open(clan.save_path, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save the clan garage")
		return
	file.store_string(JSON.stringify(blob, "\t"))


func load_state() -> void:
	_held.clear()
	_fits.clear()
	var held: Variant = clan.stash._read_file().get(_slot_key(), {})
	if held is Dictionary:
		var bays: Variant = held.get("bays", {})
		if bays is Dictionary:
			for key: Variant in bays:
				var row: Variant = bays[key]
				if row is Dictionary:
					_held[String(key)] = {"level": clampi(int(row.get("level", 1)), 1, BAY_MAX)}
		var vehicles: Variant = held.get("vehicles", {})
		if vehicles is Dictionary:
			for key: Variant in vehicles:
				var row: Variant = vehicles[key]
				if row is Dictionary:
					_fits[String(key)] = {"armor": row.get("armor") == true, "fuel": row.get("fuel") == true, "trunk": row.get("trunk") == true}


func _keep() -> void:
	save_state()


func _slot_key() -> String:
	return "garage:" + clan.stash._slot_key()


# Internals

func _raise(i: int) -> Dictionary:
	var yard: Node3D = clan.bases[i]["root"].get_node(^"Yard")
	var bay := Look.bay()
	bay.position = Sites.GARAGE
	yard.add_child(bay)
	var desk := Look.console()
	desk.position = Sites.CONSOLE
	yard.add_child(desk)
	Look.set_console(desk, false, false)
	Look.set_lamps(bay, false, 0.0, false)
	return {"bay": bay, "console": desk}


func _light(i: int) -> void:
	var night := 0.0
	if clan._zone and clan._zone.atmosphere:
		night = clan._zone.atmosphere.get_light_trigger_factor()
	var near: bool = clan.to_local(_player.global_position).distance_to(clan.bases[i]["at"]) < clan.LIGHTS_NEAR
	Look.set_lamps(_bays[i]["bay"], clan.powered(i), night, near)


func _tick_lifts() -> void:
	for i in _bays.size():
		var busy: bool = not _job.is_empty() and int(_job["base"]) == i
		Look.set_lift(_bays[i]["bay"], busy or vehicle_on_bay(i) != null)


func _tick_job(delta: float) -> void:
	if _job.is_empty():
		return
	var craft: Node3D = _job["craft"]
	if not is_instance_valid(craft) or vehicle_on_bay(int(_job["base"])) != craft:
		_job = {}
		return
	var before := ceili(float(_job["left"]) / TURN)
	_job["left"] = float(_job["left"]) - delta
	if ceili(float(_job["left"]) / TURN) != before:
		WorldSfx.play_3d("wrench", craft.global_position + Vector3.UP * 0.6, -4.0, 30.0, 6.0)
	if float(_job["left"]) <= 0.0:
		_finish_service(craft)
		_job = {}


func _finish_service(craft: Node3D) -> void:
	if craft == null or not is_instance_valid(craft):
		return
	WorldSfx.play_3d("repair", craft.global_position + Vector3.UP * 0.6, -4.0, 34.0, 7.0)
	craft.fuel = _fuel_cap(craft)
	craft.health = _health_cap(craft)
	if craft.get("engine") != null and craft.fuel > 0.0:
		craft.set("_stalled", false)
	prompt.toast("REFUELLED  ·  REPAIRED", Color("4ED8C8"))
	var world := _world()
	if world and world.get("logistics"):
		world.logistics.save()


func _console_near() -> int:
	var look := Aim.new(_player)
	for i in _bays.size():
		look.thing(i, _bays[i]["console"])
	var found: Variant = look.take()
	return found if found != null else -1


func _vehicles() -> Dictionary:
	var world := _world()
	if world == null:
		return {}
	var found := {}
	var buggies: Variant = world.get("buggies")
	if buggies is Dictionary:
		found.merge(buggies)
	var air: Variant = world.get("aircraft")
	if is_instance_valid(air):
		for id: String in air.helicopters:
			found["air_" + id] = air.helicopters[id]
	return found


func _world() -> Node:
	return clan.get_parent() if clan else null


func _spend(amount: int) -> bool:
	var trade: Variant = _world().get("trading") if _world() else null
	if trade == null:
		return false
	return trade.spend(SkillTrees.scaled_cost(amount))


func _fuel_cap(craft: Node3D) -> float:
	var cap: Variant = craft.get("fuel_max")
	return float(cap) if cap is float or cap is int else 100.0


func _health_cap(craft: Node3D) -> float:
	var cap: Variant = craft.get("health_max")
	return float(cap) if cap is float or cap is int else 100.0


func _base_trunk(craft: Node3D) -> int:
	if craft.is_in_group("aircraft"):
		return int(craft.PLAN["trunk"]) if craft.get("PLAN") is Dictionary else 10
	var profile: Variant = craft.get("profile")
	return int(profile["trunk"]) if profile is Dictionary else craft.trunk.capacity


func _reload_trunk(craft: Node3D, id: String) -> void:
	var world := _world()
	if world == null or world.get("logistics") == null:
		return
	var saved: Variant = world.logistics.get("_saved")
	if saved is Dictionary and saved.get("vehicles") is Dictionary:
		var row: Variant = saved["vehicles"].get(id)
		if row is Dictionary:
			craft.trunk.load_rows(row.get("trunk"))
