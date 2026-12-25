extends RefCounted
class_name DevMode

## Open-world starter kit, looted weapons, and the owner-only Dev Mode switch.
## Gun Range, Skin Gallery preview, and Zombie Rounds keep their own loadouts.

const Places := preload("res://scripts/world_gen/live_places.gd")

const OWNER := "kneczi"
const STARTER := "glock"
const SAVE_PATH := "user://world_loadout.cfg"
const PICKUP_RANGE := 2.6
const DROP_ORDER: Array[String] = [
	"combat_knife", "mpx", "m4", "mossberg", "deagle", "ak", "uzi", "scar",
	"mac1014", "revolver", "svch", "rattler", "bolt", "lmg_tan", "sawed_off",
	"crossbow", "cal50", "rpg", "chainsaw", "camp_hatchet", "crowbar",
	"baseball_bat", "iron_club", "machete", "fire_axe",
]
## Landmark caches a survivor can walk up to. The starter pistol is not among them.
const CACHES: Array[Dictionary] = [
	{"id": "town_mpx", "kind": "mpx", "spot": [&"main_street", -48.0, 42.0]},
	{"id": "camp_knife", "kind": "combat_knife", "spot": [&"camp", 18.0, -12.0]},
	{"id": "lodge_m4", "kind": "m4", "spot": [&"timber_lodge", -28.0, -18.0]},
	{"id": "lookout_ak", "kind": "ak", "spot": [&"fire_lookout", 8.0, 10.0]},
	{"id": "motel_shotgun", "kind": "mossberg", "spot": [&"desert_rose_motel", 16.0, -28.0]},
	{"id": "airfield_scar", "kind": "scar", "spot": [&"airfield", 36.0, 42.0]},
	{"id": "port_deagle", "kind": "deagle", "spot": [&"kelp_bay_port", -22.0, -18.0]},
	{"id": "light_bolt", "kind": "bolt", "spot": [&"lighthouse", -8.0, 28.0]},
]

static var _looted: Array[String] = []
static var _taken: Array[String] = []
static var _loaded := false
static var _world: Node = null
static var _badge: Label = null
static var _pickups: Node3D = null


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
	_taken.clear()
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	for kind: Variant in file.get_value("loadout", "looted", PackedStringArray()):
		var gun := Weapons.resolve(String(kind))
		if gun != "" and gun != STARTER and gun in Weapons.ORDER and gun not in _looted:
			_looted.append(gun)
	for id: Variant in file.get_value("loadout", "taken", PackedStringArray()):
		if String(id) not in _taken:
			_taken.append(String(id))


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("loadout", "looted", PackedStringArray(_looted))
	file.set_value("loadout", "taken", PackedStringArray(_taken))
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
	if player == null:
		return
	load_saved()
	player.collect_weapons = true
	var held := String(player.weapon)
	player.owned_weapons.assign(carried())
	if enabled():
		_top_up(player)
	if held != "" and player.has_weapon(held):
		player.equip_weapon(held)
	elif STARTER in player.owned_weapons:
		player.equip_weapon(STARTER)
	_sync_skins()
	_refresh_badge()
	_refresh_pickups()


static func begin_open_world(world: Node) -> void:
	_world = world
	load_saved()
	if world == null or world.get("player") == null:
		return
	apply_player(world.player)
	_spawn_pickups(world)
	_make_badge(world)
	if not Settings.changed.is_connected(_on_runtime_changed):
		Settings.changed.connect(_on_runtime_changed)
	if not Account.changed.is_connected(_on_runtime_changed):
		Account.changed.connect(_on_runtime_changed)


static func end_open_world() -> void:
	if Settings.changed.is_connected(_on_runtime_changed):
		Settings.changed.disconnect(_on_runtime_changed)
	if Account.changed.is_connected(_on_runtime_changed):
		Account.changed.disconnect(_on_runtime_changed)
	_world = null
	_badge = null
	_pickups = null


static func nearby_cache(world: Node) -> Dictionary:
	if world == null or world.get("player") == null or world.get("zone") == null:
		return {}
	load_saved()
	var here: Vector3 = world.zone.to_local(world.player.global_position)
	var best := {}
	var best_gap := PICKUP_RANGE
	for cache in CACHES:
		if String(cache["id"]) in _taken:
			continue
		var at: Vector3 = Places.stand(cache["spot"])
		var gap := Vector2(here.x - at.x, here.z - at.z).length()
		if gap < best_gap:
			best_gap = gap
			best = cache
	return best


static func take_cache(world: Node, cache: Dictionary) -> void:
	if cache.is_empty() or world == null or world.get("player") == null:
		return
	var id := String(cache["id"])
	give_weapon(world.player, String(cache["kind"]))
	if id not in _taken:
		_taken.append(id)
		save()
	_refresh_pickups()
	if world.get("_run_view") and world._run_view.has_method("announce"):
		var label := String(Weapons.spec(String(cache["kind"])).get("label", cache["kind"]))
		world._run_view.announce("WEAPON FOUND", label, Color("6FE07F"), "pickup")
	WorldSfx.play_pickup(world.player.global_position)


static func prompt_for(cache: Dictionary, key: String) -> String:
	if cache.is_empty():
		return ""
	var label := String(Weapons.spec(String(cache["kind"])).get("label", cache["kind"]))
	return "%s  PICK UP %s" % [key, label]


static func _on_runtime_changed() -> void:
	if _world != null and is_instance_valid(_world) and _world.get("player") != null:
		apply_player(_world.player)


static func _top_up(player: Node) -> void:
	player.health = player.max_health
	player.world_shield = maxf(float(player.world_shield), 50.0)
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


static func _spawn_pickups(world: Node) -> void:
	if world == null or world.get("zone") == null:
		return
	_pickups = Node3D.new()
	_pickups.name = "WeaponCaches"
	world.zone.add_child(_pickups)
	for cache in CACHES:
		var node := Node3D.new()
		node.name = String(cache["id"])
		node.position = Places.stand(cache["spot"])
		_pickups.add_child(node)
		var crate := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.72, 0.42, 0.52)
		crate.mesh = mesh
		crate.position = Vector3(0.0, 0.22, 0.0)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("8A6A45")
		crate.material_override = paint
		node.add_child(crate)
		var tag := Label3D.new()
		tag.text = String(Weapons.spec(String(cache["kind"])).get("label", cache["kind"]))
		tag.position = Vector3(0.0, 0.72, 0.0)
		tag.font_size = 28
		tag.modulate = Color("FFF3E6")
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		node.add_child(tag)
	_refresh_pickups()


static func _refresh_pickups() -> void:
	if _pickups == null or not is_instance_valid(_pickups):
		return
	load_saved()
	for node in _pickups.get_children():
		node.visible = String(node.name) not in _taken
