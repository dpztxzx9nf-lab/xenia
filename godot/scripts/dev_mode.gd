extends RefCounted
class_name DevMode

## Open-world starter kit, looted weapons, and the owner-only Dev Mode switch.
## Gun Range and Skin Gallery preview keep their own loadouts.

const OWNER := "kneczi"
const STARTER := "glock"
const SAVE_PATH := "user://world_loadout.cfg"
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const DROP_ORDER: Array[String] = [
	"combat_knife", "ruger22", "m18", "m1911", "staccato", "mpx", "mp9", "mp5", "mp7", "m4", "mossberg", "deagle", "ak", "uzi", "galil", "honeybadger", "vss", "mcx_spear", "mini14", "lever3030", "scar",
	"ksg", "mac1014", "spas12", "tavor", "revolver", "svch", "rattler", "bolt", "lmg_tan", "sawed_off", "pipe_shotgun",
	"crossbow", "bow", "cal50", "aug", "m79", "rpg", "mgl", "chainsaw", "flamethrower", "camp_hatchet", "crowbar",
	"baseball_bat", "nail_bat", "iron_club", "machete", "fire_axe", "sledgehammer", "katana", "spear", "shovel", "riot_shield",
]

static var _looted: Array[String] = []
static var _tiers: Dictionary[String, int] = {}  # How good each gun is, where it is better than common.
static var _dirt: Dictionary[String, float] = {}  # And how dirty, see gun_wear.gd.
static var _special: Dictionary[String, Array] = {}  # [round, how many] of the special rounds in it, see ammo_types.gd.
static var _special_old := false  # The file says something else about them.
static var _loaded := false
static var _world: Node = null
static var _badge: Label = null
static var _holds_weather := false
static var _holds_season := false


## Signed-in account whose verified username is the owner. Guests never match.
static func owner_session() -> bool:
	if Account == null or not Account.signed_in:
		return false
	if String(Account.account_id).is_empty():
		return false
	return String(Account.player_name).strip_edges().to_lower() == OWNER


static func can_show() -> bool:
	return owner_session()


static func enabled() -> bool:
	if not owner_session():
		return false
	return bool(Settings.values.get("dev_mode", false))


static func all_weapons() -> Array[String]:
	var guns: Array[String] = []
	for kind in Weapons.ORDER:
		if kind != "":
			guns.append(kind)
	return guns


static func load_saved() -> void:
	if _loaded:
		return
	_loaded = true
	_looted.clear()
	_tiers.clear()
	_dirt.clear()
	_special.clear()
	Homemade.left.clear()
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		GunParts.begin()
		WeaponBuild.field = {STARTER: GunParts.first.get(STARTER, [])}
		return
	for kind: Variant in file.get_value("loadout", "looted", PackedStringArray()):
		var gun := Weapons.resolve(String(kind))
		if gun != "" and gun != STARTER and gun in Weapons.ORDER and gun not in _looted:
			_looted.append(gun)
	var tiers: Variant = file.get_value("loadout", "tiers", {})
	if tiers is Dictionary:
		for kind: Variant in tiers:
			var gun := Weapons.resolve(String(kind))
			if (gun in _looted or gun == STARTER) and tiers[kind] is int and tiers[kind] > 0:
				_tiers[gun] = Rarity.clamp_tier(tiers[kind])
	var dirt: Variant = file.get_value("loadout", "dirt", {})
	if dirt is Dictionary:
		for kind: Variant in dirt:
			var gun := Weapons.resolve(String(kind))
			if (gun in _looted or gun == STARTER) and dirt[kind] is float and dirt[kind] > 0.0:
				_dirt[gun] = minf(dirt[kind], 1.0)
	var special: Variant = file.get_value("loadout", "special", {})
	if special is Dictionary:
		for kind: Variant in special:
			var row: Variant = special[kind]
			if kind is String and (kind in _looted or kind == STARTER) and row is Array and row.size() == 2 and row[0] is String and row[1] is int and row[1] > 0 and row[0] in AmmoTypes.kinds(kind):
				_special[kind] = row
	Homemade.load_state(file.get_value("loadout", "homemade", {}))
	_load_parts(file)


## What is on each gun. A save from before guns had parts of their own gets what the player had
## made in the menu's Gunsmith, and keeps that for the guns that are put away somewhere.
static func _load_parts(file: ConfigFile) -> void:
	var first: Variant = file.get_value("loadout", "first_parts", null)
	if first is Dictionary:
		GunParts.first = first
	else:
		GunParts.begin()
	var parts: Variant = file.get_value("loadout", "parts", {})
	var on := {}
	for kind: String in [STARTER] + _looted:
		on[kind] = GunParts.clean(kind, parts.get(kind, []) if first is Dictionary and parts is Dictionary else GunParts.first.get(kind, []))
	WeaponBuild.field = on
	if first is not Dictionary:
		save()


static func dirt_of(kind: String) -> float:
	load_saved()
	return float(_dirt.get(Weapons.resolve(kind), 0.0))


static func remember_dirt(kind: String, amount: float) -> void:
	load_saved()
	if kind != STARTER and kind not in _looted:
		return
	if amount > 0.0:
		_dirt[kind] = amount
	else:
		_dirt.erase(kind)
	save()


## [round, how many] of the special rounds that are in a carried gun, or nothing.
static func special_in(kind: String) -> Array:
	load_saved()
	return _special.get(kind, [])


## A single shot is not worth a file: that is saved with the next reload, or on the way out.
static func note_special(kind: String, round: String, n: int) -> void:
	load_saved()
	if round == "" or n < 1:
		_special_old = _special.erase(kind) or _special_old
	elif kind == STARTER or kind in _looted:
		_special[kind] = [round, n]
		_special_old = true


## The same for a nail that bent and a bottle that has taken one more shot.
static func note_homemade() -> void:
	_special_old = true


## Rounds that go from a gun into the pack are saved on both sides at once, or they would be in both
## after a restart.
static func save_special() -> void:
	if _special_old:
		save()


static func save() -> void:
	_special_old = false
	var file := ConfigFile.new()
	file.set_value("loadout", "looted", PackedStringArray(_looted))
	file.set_value("loadout", "tiers", _tiers)
	file.set_value("loadout", "first_parts", GunParts.first)
	var parts := {}
	for kind: String in WeaponBuild.field:
		if kind == STARTER or kind in _looted:
			parts[kind] = WeaponBuild.field[kind]
	file.set_value("loadout", "parts", parts)
	file.set_value("loadout", "dirt", _dirt)
	file.set_value("loadout", "special", _special)
	file.set_value("loadout", "homemade", Homemade.pack_state())
	if file.save(SAVE_PATH) != OK:
		push_warning("Could not save the open world loadout")


static func carried() -> Array[String]:
	load_saved()
	if enabled():
		return all_weapons()
	var guns: Array[String] = [STARTER]
	for kind in _looted:
		if kind not in guns:
			guns.append(kind)
	return guns


static func remember(kind: String) -> void:
	load_saved()
	kind = Weapons.resolve(kind)
	if kind == "" or kind == STARTER or kind not in Weapons.ORDER or kind in _looted:
		return
	_looted.append(kind)
	save()


## A dropped kit takes looted guns with it, so they stay gone until the pack is recovered.
static func forget(kind: String) -> void:
	load_saved()
	kind = Weapons.resolve(kind)
	if kind == "" or kind not in _looted:
		return
	_looted.erase(kind)
	_tiers.erase(kind)
	WeaponBuild.drop_field(kind)
	_dirt.erase(kind)
	_special.erase(kind)
	save()


## How good a carried gun is, so that it still is after the game was closed.
static func remember_tier(kind: String, tier: int) -> void:
	load_saved()
	kind = Weapons.resolve(kind)
	if kind != STARTER and kind not in _looted or int(_tiers.get(kind, 0)) == tier:
		return
	if tier > 0:
		_tiers[kind] = tier
	else:
		_tiers.erase(kind)
	_dirt.erase(kind)
	save()


static func tier_of(kind: String) -> int:
	load_saved()
	return int(_tiers.get(Weapons.resolve(kind), 0))


static func give_weapon(player: Node, kind: String) -> void:
	if player == null:
		return
	kind = Weapons.resolve(kind)
	if kind == "" or kind not in Weapons.ORDER:
		return
	remember(kind)
	if player.get("collect_weapons") == true and kind not in player.owned_weapons:
		player.owned_weapons.append(kind)
	if player.has_method("equip_weapon"):
		player.equip_weapon(kind)
	_fill_ammo(player, false)


static func next_drop_weapon(player: Node) -> String:
	load_saved()
	for kind in DROP_ORDER:
		if player != null and kind in player.owned_weapons:
			continue
		if kind in _looted or kind == STARTER:
			continue
		give_weapon(player, kind)
		return kind
	_fill_ammo(player, false)
	return ""


static func apply_player(player: Node) -> void:
	if player == null or player.get("in_match") == true:
		return  # They get their own guns back when the match is over.
	load_saved()
	player.collect_weapons = true
	var held := String(player.weapon)
	player.owned_weapons.assign(carried())
	for kind: String in player.owned_weapons:
		if not player.loot_rarity.has(kind) and tier_of(kind) > 0:
			player.loot_rarity[kind] = tier_of(kind)
		if not WeaponBuild.field.has(kind):
			WeaponBuild.set_field(kind, GunParts.first.get(kind, []) if enabled() else [])
		player.wear.restore(kind, dirt_of(kind))
		if _special.has(kind):
			player._ensure_ammo(kind)  # Now, as it may be put away or lost before it is ever drawn.
	if enabled():
		_top_up(player)
	if held != "" and player.has_weapon(held):
		player.equip_weapon(held)
	elif STARTER in player.owned_weapons:
		player.equip_weapon(STARTER)
	_sync_skins()
	_refresh_badge()


static func begin_open_world(world: Node) -> void:
	_world = world
	load_saved()
	GunParts.world = weakref(world)
	WeaponBuild.in_field = true
	if world == null or world.get("player") == null:
		return
	apply_player(world.player)
	_make_badge(world)
	apply_weather()
	if not Settings.changed.is_connected(_on_runtime_changed):
		Settings.changed.connect(_on_runtime_changed)
	if not Account.changed.is_connected(_on_runtime_changed):
		Account.changed.connect(_on_runtime_changed)


static func end_open_world() -> void:
	save_special()
	WeaponBuild.in_field = false
	GunParts.world = null
	if _holds_season:
		_holds_season = false
		Climate.release()
	if Settings.changed.is_connected(_on_runtime_changed):
		Settings.changed.disconnect(_on_runtime_changed)
	if Account.changed.is_connected(_on_runtime_changed):
		Account.changed.disconnect(_on_runtime_changed)
	_world = null
	_badge = null
	_holds_weather = false


static func _on_runtime_changed() -> void:
	if _world != null and is_instance_valid(_world) and _world.get("player") != null:
		apply_player(_world.player)
		apply_weather()


static func season_choices() -> Array:
	return ["Auto"] + Climate.NAMES


static func weather_choices() -> Array:
	return ["Auto"] + WorldWeather.NAMES


## The live world's weather, or null.
static func world_weather() -> WorldWeather:
	if _world == null or not is_instance_valid(_world) or _world.get("zone") == null:
		return null
	var sky: Variant = _world.zone.get("atmosphere")
	return sky.climate if sky is WorldAtmosphere else null


## Hold the weather chosen in the settings while Dev Mode is on, and let go of it after.
static func apply_weather() -> void:
	var season := Climate.NAMES.find(String(Settings.values.get("dev_season", "Auto"))) if enabled() else -1
	if season >= 0:
		Climate.hold(season + 0.4)
		_holds_season = true
	elif _holds_season:
		_holds_season = false
		Climate.release()
	var weather := world_weather()
	if weather == null:
		return
	var wanted := WorldWeather.NAMES.find(String(Settings.values.get("dev_weather", "Auto"))) if enabled() else -1
	if wanted >= 0:
		_holds_weather = true
		if not weather.forced or weather.target_state != wanted:
			weather.force_state(wanted as WorldWeather.State)
	elif _holds_weather:
		_holds_weather = false
		weather.release()


static func _top_up(player: Node) -> void:
	player.health = player.max_health
	player.world_shield = maxf(float(player.world_shield), 50.0)
	if "armor" in player:
		player.armor = maxf(float(player.armor), 100.0)
	_fill_ammo(player, true)


static func _fill_ammo(player: Node, generous: bool) -> void:
	if player == null:
		return
	for kind in player.owned_weapons:
		player._ensure_ammo(kind)
		if not generous or not player._ammo.has(kind):
			continue
		var gun: Dictionary = Weapons.spec(kind)
		var bag: Dictionary = player._ammo[kind]
		bag["mag"] = WeaponBuild.mag_size(kind, int(gun.get("mag", 0)))
		bag["reserve"] = int(gun.get("reserve", 0)) * 2
		player._ammo[kind] = bag


static func _sync_skins() -> void:
	var progress = load("res://scripts/zombie_progress.gd")
	progress.load_saved()
	if progress.unlocked(progress.equipped()):
		return
	progress.equip("")
	progress.save()


static func _make_badge(world: Node) -> void:
	if world == null:
		return
	var layer := CanvasLayer.new()
	layer.layer = 12
	layer.name = "DevModeBadge"
	world.add_child(layer)
	_badge = Label.new()
	_badge.name = "DevModeLabel"
	_badge.text = "DEV MODE"
	_badge.position = Vector2(18, 14)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_theme_font_size_override("font_size", 14)
	_badge.add_theme_color_override("font_color", Color("FFCB94"))
	_badge.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.06, 0.8))
	_badge.add_theme_constant_override("shadow_offset_x", 1)
	_badge.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_badge)
	_refresh_badge()


static func _refresh_badge() -> void:
	if _badge:
		_badge.visible = enabled()
