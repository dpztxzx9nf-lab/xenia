extends Node3D
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")
## Solar, wind and batteries for a claimed clan base.
##
## A fresh claim still starts on the loud gas generator. Scrap spent at the yard Power Upgrade
## Panel raises three real fittings: rooftop photovoltaic ranks that charge in daylight with no
## sound, a three-blade mast that turns faster in wind and storm, and a rack of cells whose
## lamps store that daytime power so the stash, the bench and the interior lamps can run after
## dark in Quiet Power. WorldStimuli hears the generator only while it is actually running.
##
## Each player's own game keeps the fittings and the charge of every base in the clan file.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Look := preload("res://scripts/world_gen/tycoon/clean_power_mesh.gd")
const UpgradePanel := preload("res://scripts/world_gen/tycoon/clean_power_panel.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const REACH := 1.9
const SIMULATE_EVERY := 0.2
const LOAD := 7.5  # What a powered base draws, in the same units as the charge rates.
const QUIET_FROM := 0.04  # Share of the bank that still counts as Quiet Power.
const SOLAR := [0.0, 9.0, 15.0, 22.0]
const WIND := [0.0, 6.5, 11.0, 16.5]
const HOLD := [0.0, 48.0, 90.0, 140.0]  # Charge a fitted bank can keep.
const COST := {
	&"solar": [28, 46, 72],
	&"wind": [32, 52, 80],
	&"battery": [24, 42, 68],
}
const TITLE := {&"solar": "Rooftop Solar Array", &"wind": "Spinning Wind Turbine", &"battery": "Glowing Battery Bank"}

## The clan bases this belongs to.
var clan: Node3D
var panel: UpgradePanel
var prompt: LootHud

var _player: CharacterBody3D
var _near := -1
var _save_wait := 0.0
var _unspent := 0.0


func setup(bases: Node3D, player: CharacterBody3D) -> void:
	clan = bases
	_player = player
	name = "CleanPower"


func _ready() -> void:
	prompt = LootHud.new()
	prompt.name = "CleanPowerPrompt"
	add_child(prompt)
	panel = UpgradePanel.new()
	panel.setup(_player, self)
	add_child(panel)
	for i in clan.bases.size():
		_fit(i)
		_paint(i)


func ui_open() -> bool:
	return panel != null and panel.is_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


## Every frame the clan is asked for the key. `free` says nothing else wants it.
func tick(free: bool, key: String, pressed: bool) -> void:
	if ui_open():
		if pressed and Input.get_connected_joypads().is_empty():  # On a controller it is also "up".
			panel.close()
		prompt.offer("", "")
		return
	if not free or _player == null:
		prompt.offer("", "")
		_near = -1
		return
	_near = _panel_near()
	if _near < 0:
		prompt.offer("", "")
		return
	if not clan.claimed(_near):
		prompt.offer(key, "Power panel locked. Claim the base at the terminal")
		return
	if not clan.is_mine(_near):
		prompt.offer(key, "Held by [%s]" % clan.bases[_near]["tag"])
		return
	prompt.offer(key, "Power Upgrade Panel")
	if pressed:
		panel.open_for(_near)
		prompt.offer("", "")


func present(delta: float) -> void:
	_unspent += delta
	if _unspent >= SIMULATE_EVERY:
		simulate(_unspent)
		_unspent = 0.0
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = 4.0
		_keep_charge()
	var here := clan.to_local(_player.global_position) if _player else Vector3.ZERO
	for i in clan.bases.size():
		var kit: Dictionary = clan.bases[i]["clean"]
		if here.distance_to(clan.bases[i]["at"]) < 220.0:
			Look.spin_turbine(kit["wind"], delta, spin_rate(i))


## Charge, drain and decide Quiet Power. Checks call this with a made-up span of seconds.
func simulate(delta: float) -> void:
	if delta <= 0.0 or clan == null:
		return
	for i in clan.bases.size():
		_step(i, delta)
		_drive_generator(i)


func quiet(i: int) -> bool:
	if i < 0 or i >= clan.bases.size() or not clan.powered(i):
		return false
	if not clan.is_mine(i) and not _held_upgrades(i):
		return false
	var supply := solar_watts(i) + wind_watts(i)
	if supply + 0.05 >= LOAD:
		return true
	return int(clan.bases[i]["battery"]) > 0 and charge_of(i) > QUIET_FROM


func charge_of(i: int) -> float:
	var hold := capacity(i)
	if hold <= 0.0:
		return 0.0
	return clampf(float(clan.bases[i]["charge"]) / hold, 0.0, 1.0)


func capacity(i: int) -> float:
	return HOLD[clampi(int(clan.bases[i]["battery"]), 0, 3)]


func solar_watts(i: int) -> float:
	var tier := int(clan.bases[i]["solar"])
	if tier <= 0:
		return 0.0
	return SOLAR[tier] * daylight() * (1.0 - 0.55 * cloud()) * SkillTrees.modifier("power_output_mult")


func wind_watts(i: int) -> float:
	var tier := int(clan.bases[i]["wind"])
	if tier <= 0:
		return 0.0
	var blow := wind_ms() / 12.0
	return WIND[tier] * clampf(blow, 0.08, 1.35) * (1.0 + 0.45 * storm()) * SkillTrees.modifier("power_output_mult") * Weekly.turbine_scale()


func generator_watts(i: int) -> float:
	if not clan.bases[i].has("generator"):
		return 0.0
	var engine: Node3D = clan.bases[i]["generator"]
	if engine == null or engine.get("running") != true:
		return 0.0
	# The gas set already keeps the base lit. Power Savant lets a fifth of that
	# output spill into the battery bank.
	return LOAD * maxf(0.0, SkillTrees.modifier("power_output_mult") - 1.0)


func spin_rate(i: int) -> float:
	if int(clan.bases[i]["wind"]) <= 0:
		return 0.0
	return 1.4 + wind_ms() * 0.55 + storm() * 3.2


func daylight() -> float:
	if clan == null or clan._zone == null or clan._zone.atmosphere == null:
		return 0.0
	return 1.0 - clan._zone.atmosphere.get_light_trigger_factor()


func cloud() -> float:
	var sky: WorldAtmosphere = clan._zone.atmosphere if clan and clan._zone else null
	if sky == null or sky.climate == null:
		return 0.0
	return sky.climate.part(WorldWeather.Part.CLOUD)


func wind_ms() -> float:
	var sky: WorldAtmosphere = clan._zone.atmosphere if clan and clan._zone else null
	if sky == null:
		return 3.0
	if sky.weather:
		return sky.weather.part(RegionalWeather.Part.WIND)
	if sky.climate:
		return sky.climate.part(WorldWeather.Part.WIND)
	return 3.0


func storm() -> float:
	var sky: WorldAtmosphere = clan._zone.atmosphere if clan and clan._zone else null
	if sky == null or sky.climate == null:
		return 0.0
	return sky.climate.storm_intensity


func scrap() -> int:
	var purse := _purse()
	return purse.within_reach().y if purse else 0


func tier_of(i: int, kind: StringName) -> int:
	return int(clan.bases[i][String(kind)])


func cost_of(kind: StringName, tier: int) -> int:
	if tier < 0 or tier >= 3:
		return 0
	return SkillTrees.scaled_cost(int(COST[kind][tier]))


func title_of(kind: StringName) -> String:
	return String(TITLE.get(kind, kind))


func mode_words(i: int) -> String:
	if not clan.powered(i):
		return "BLACKOUT"
	return "QUIET POWER" if quiet(i) else "GAS GENERATOR"


func buy(i: int, kind: StringName) -> bool:
	if not clan.is_mine(i) or kind not in COST:
		return false
	var tier := tier_of(i, kind)
	if tier >= 3:
		return false
	var cost := cost_of(kind, tier)
	var purse := _purse()
	if purse == null or not purse.spend(cost):
		if clan.hud:
			clan.hud.announce("NEED SCRAP", "The next %s tier costs %d Scrap." % [title_of(kind), cost], "off")
		return false
	clan.bases[i][String(kind)] = tier + 1
	if kind == &"battery" and float(clan.bases[i]["charge"]) <= 0.0:
		clan.bases[i]["charge"] = 0.0
	_paint(i)
	_drive_generator(i)
	clan._keep()
	if clan.hud:
		clan.hud.announce(title_of(kind).to_upper(), "Tier %d fitted. Quiet Power grows with every bank and panel." % (tier + 1), "on")
	if prompt:
		prompt.toast("%s  Tier %d" % [title_of(kind), tier + 1], Look.GREEN)
	return true


## Drop every fitting, used when a base is given up or the file is wiped.
func clear(i: int) -> void:
	if i < 0 or i >= clan.bases.size():
		return
	clan.bases[i]["solar"] = 0
	clan.bases[i]["wind"] = 0
	clan.bases[i]["battery"] = 0
	clan.bases[i]["charge"] = 0.0
	_paint(i)
	_drive_generator(i)


func pack_of(i: int) -> Dictionary:
	return {
		"solar": int(clan.bases[i]["solar"]),
		"wind": int(clan.bases[i]["wind"]),
		"battery": int(clan.bases[i]["battery"]),
		"charge": float(clan.bases[i]["charge"]),
	}


func unpack(i: int, row: Variant) -> void:
	clan.bases[i]["solar"] = 0
	clan.bases[i]["wind"] = 0
	clan.bases[i]["battery"] = 0
	clan.bases[i]["charge"] = 0.0
	if row is Dictionary:
		clan.bases[i]["solar"] = clampi(int(row.get("solar", 0)), 0, 3)
		clan.bases[i]["wind"] = clampi(int(row.get("wind", 0)), 0, 3)
		clan.bases[i]["battery"] = clampi(int(row.get("battery", 0)), 0, 3)
		var hold := capacity(i)
		var kept: Variant = row.get("charge", 0.0)
		clan.bases[i]["charge"] = clampf(float(kept), 0.0, hold) if kept is float or kept is int else 0.0
	_paint(i)
	_drive_generator(i)


func meshes_visible(i: int) -> Dictionary:
	var kit: Dictionary = clan.bases[i]["clean"]
	return {
		"panel": (kit["panel"] as Node3D).visible,
		"solar": (kit["solar"] as Node3D).visible,
		"wind": (kit["wind"] as Node3D).visible,
		"battery": (kit["battery"] as Node3D).visible,
	}


func led_glow(i: int) -> float:
	var kit: Dictionary = clan.bases[i]["clean"]
	if int(clan.bases[i]["battery"]) <= 0:
		return 0.0
	var led := (kit["battery"] as Node3D).get_node(^"Cell0/Led") as MeshInstance3D
	var tint := (led.material_override as StandardMaterial3D).albedo_color.srgb_to_linear()
	return maxf(tint.r, maxf(tint.g, tint.b))


func _fit(i: int) -> void:
	var yard: Node3D = (clan.bases[i]["root"] as Node3D).get_node(^"Yard")
	var id: StringName = clan.bases[i]["id"]
	var desk := Look.panel()
	desk.position = Sites.PANEL
	yard.add_child(desk)
	var solar := Look.solar()
	solar.position = Vector3(Sites.SOLAR.x, Look.roof_y(id), Sites.SOLAR.z)
	yard.add_child(solar)
	var wind := Look.turbine()
	wind.position = Sites.WIND
	yard.add_child(wind)
	var bank := Look.battery()
	bank.position = Sites.BATTERY
	yard.add_child(bank)
	clan.bases[i]["clean"] = {"panel": desk, "solar": solar, "wind": wind, "battery": bank}
	clan.bases[i]["solar"] = 0
	clan.bases[i]["wind"] = 0
	clan.bases[i]["battery"] = 0
	clan.bases[i]["charge"] = 0.0


func _paint(i: int) -> void:
	if not clan.bases[i].has("clean"):
		return
	var kit: Dictionary = clan.bases[i]["clean"]
	Look.set_panel(kit["panel"], clan.claimed(i), quiet(i))
	Look.set_solar(kit["solar"], int(clan.bases[i]["solar"]) if clan.claimed(i) else 0)
	Look.set_turbine(kit["wind"], int(clan.bases[i]["wind"]) if clan.claimed(i) else 0)
	_paint_battery(i)


func _paint_battery(i: int) -> void:
	if not clan.bases[i].has("clean"):
		return
	var kit: Dictionary = clan.bases[i]["clean"]
	var tier := int(clan.bases[i]["battery"]) if clan.claimed(i) else 0
	Look.set_battery(kit["battery"], tier, charge_of(i), clan.powered(i) or charge_of(i) > 0.02)
	Look.set_panel(kit["panel"], clan.claimed(i), quiet(i))


func _step(i: int, delta: float) -> void:
	if not clan.is_mine(i):
		return
	var made := solar_watts(i) + wind_watts(i) + generator_watts(i)
	var draw := LOAD if clan.powered(i) else 0.0
	var hold := capacity(i)
	var charge := float(clan.bases[i]["charge"])
	if hold > 0.0:
		charge = clampf(charge + (made - draw) * delta, 0.0, hold)
	else:
		charge = 0.0
	clan.bases[i]["charge"] = charge


func _drive_generator(i: int) -> void:
	if not clan.bases[i].has("generator"):
		return
	var engine: Node3D = clan.bases[i]["generator"]
	var want: bool = clan.powered(i) and not quiet(i)
	if engine.running != want:
		engine.run(want)
	_paint_battery(i)


func _held_upgrades(i: int) -> bool:
	return int(clan.bases[i]["solar"]) + int(clan.bases[i]["wind"]) + int(clan.bases[i]["battery"]) > 0


func _panel_near() -> int:
	var spot := clan.to_local(_player.global_position)
	var i: int = clan.base_at(spot)
	if i < 0:
		return -1
	var here: Vector3 = (clan.bases[i]["frame"] as Transform3D).affine_inverse() * spot
	var at: Vector3 = Sites.PANEL
	if Vector2(here.x - at.x, here.z - at.z).length() < REACH and absf(here.y - at.y) < 1.8:
		return i
	return -1


func _purse() -> Node:
	if clan == null:
		return null
	var play := clan.get_parent()
	return play.trading if play and play.get("trading") else null


func _keep_charge() -> void:
	if clan and clan.has_method("save_claims"):
		clan.save_claims()
