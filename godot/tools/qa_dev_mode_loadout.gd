extends Node
## Open-world starter kit and owner-only Dev Mode.
## godot --headless --path godot res://tools/qa_dev_mode_loadout.tscn -- --no-signin --settings-qa

const Places := preload("res://scripts/world_gen/live_places.gd")

var fails := 0
var p: Node3D


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Engine.max_fps = 0
	_wipe_saves()
	_guest()
	await _open_world_starts_with_pistol()
	await _non_owner_cannot_use_dev_mode()
	await _owner_can_toggle_dev_mode()
	await _pickup_adds_weapon()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe_saves() -> void:
	for path in ["user://world_loadout.cfg", "user://xenia-settings-qa.cfg", "user://xenia-settings.cfg"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DevMode._loaded = false
	DevMode._looted.clear()
	DevMode._taken.clear()
	Settings.values["dev_mode"] = false
	Settings._current["dev_mode"] = false


func _guest() -> void:
	Account.signed_in = false
	Account.account_id = ""
	Account.player_name = ""
	Account.ticket = ""
	Account._refresh = ""


func _sign_in(username: String, account_id: String) -> void:
	Account.signed_in = true
	Account.account_id = account_id
	Account.player_name = username
	Account.ticket = "qa-ticket"
	Account._refresh = "qa-refresh"
	Account.changed.emit()


func _open_world_starts_with_pistol() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	var guns: Array = p.player.owned_weapons.duplicate()
	ok("open world starts with the starter pistol only", guns == ["glock"] and p.player.weapon == "glock", guns)
	ok("open world does not start with every weapon", p.player.owned_weapons.size() == 1 and not p.player.has_weapon("m4"), p.player.owned_weapons)
	ok("starter pistol has reserve ammo", p.player._ammo.has("glock") and int(p.player._ammo["glock"]["reserve"]) > 0, p.player._ammo.get("glock", {}))
	ok("guest cannot turn on Dev Mode", not DevMode.enabled() and not DevMode.can_show())


func _non_owner_cannot_use_dev_mode() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "dev_mode", true)
	cfg.save("user://xenia-settings-qa.cfg")
	Settings.values["dev_mode"] = true
	Settings._current["dev_mode"] = true
	_sign_in("OtherPlayer", "acct-other")
	ok("a signed-in non-owner cannot show Dev Mode", not DevMode.can_show() and not DevMode.owner_session())
	ok("a config true is ignored for a non-owner", not bool(Settings.get_value("dev_mode")) and not DevMode.enabled())
	DevMode.apply_player(p.player)
	ok("a non-owner still has only the starter pistol", p.player.owned_weapons == ["glock"], p.player.owned_weapons)
	var menu: Control = load("res://scripts/settings_menu.gd").new()
	add_child(menu)
	menu.open()
	await ticks(2)
	menu._switch_section(5)
	await ticks(2)
	ok("settings hides Dev Mode from a non-owner", not _menu_has_dev_mode(menu))
	menu.queue_free()
	await ticks(1)
	_guest()
	var guest_menu: Control = load("res://scripts/settings_menu.gd").new()
	add_child(guest_menu)
	guest_menu.open()
	await ticks(2)
	guest_menu._switch_section(5)
	await ticks(2)
	ok("settings hides Dev Mode from a signed-out guest", not _menu_has_dev_mode(guest_menu))
	guest_menu.queue_free()
	await ticks(1)


func _owner_can_toggle_dev_mode() -> void:
	_sign_in("Kneczi", "acct-owner")
	ok("the owner session can show Dev Mode", DevMode.can_show() and DevMode.owner_session())
	var menu: Control = load("res://scripts/settings_menu.gd").new()
	add_child(menu)
	menu.open()
	await ticks(2)
	menu._switch_section(5)
	await ticks(2)
	ok("settings shows Dev Mode for the owner", _menu_has_dev_mode(menu))
	menu.queue_free()
	await ticks(1)
	var draft: Dictionary = Settings.values.duplicate(true)
	draft["dev_mode"] = true
	ok("owner can save Dev Mode on", Settings.commit(draft))
	await ticks(2)
	ok("Dev Mode on grants every weapon", DevMode.enabled() and p.player.owned_weapons.size() == DevMode.all_weapons().size() and p.player.has_weapon("rpg") and p.player.has_weapon("fire_axe"), p.player.owned_weapons.size())
	ok("Dev Mode on fills health and shield", p.player.health >= p.player.max_health - 0.1 and p.player.world_shield >= 50.0, [p.player.health, p.player.world_shield])
	ok("Dev Mode on unlocks skins for testing", load("res://scripts/zombie_progress.gd").unlocked("blackout"))
	var badge := p.find_child("DevModeLabel", true, false)
	ok("Dev Mode badge is visible while testing", badge != null and badge.visible)
	draft["dev_mode"] = false
	ok("owner can save Dev Mode off", Settings.commit(draft))
	await ticks(2)
	ok("Dev Mode off returns to the starter pistol", not DevMode.enabled() and p.player.owned_weapons == ["glock"] and p.player.weapon == "glock", p.player.owned_weapons)
	ok("Dev Mode badge hides when testing is off", badge != null and not badge.visible)
	ok("skins lock again when Dev Mode is off", not load("res://scripts/zombie_progress.gd").unlocked("blackout"))


func _pickup_adds_weapon() -> void:
	_guest()
	DevMode.apply_player(p.player)
	p.player.give_weapon("m4")
	ok("adding a weapon puts it on the carried loadout", "m4" in p.player.owned_weapons and p.player.has_weapon("m4") and p.player.weapon == "m4", p.player.owned_weapons)
	p.player.equip_weapon("mpx")
	ok("equipping a new gun adds it to the scroll list", "mpx" in p.player.owned_weapons and p.player.weapon == "mpx", p.player.owned_weapons)
	var cache: Dictionary = DevMode.CACHES[0]
	var at: Vector3 = Places.stand(cache["spot"])
	p.player.global_position = p.zone.to_global(at + Vector3.UP * 0.2)
	p.player.velocity = Vector3.ZERO
	await ticks(6)
	var near := DevMode.nearby_cache(p)
	ok("a landmark cache is in reach", not near.is_empty() and String(near["kind"]) == String(cache["kind"]), near)
	DevMode.take_cache(p, near)
	ok("picking up a cache adds that weapon", String(cache["kind"]) in p.player.owned_weapons, p.player.owned_weapons)
	_sign_in("kneczi", "acct-owner")
	var draft: Dictionary = Settings.values.duplicate(true)
	draft["dev_mode"] = true
	Settings.commit(draft)
	await ticks(2)
	draft["dev_mode"] = false
	Settings.commit(draft)
	await ticks(2)
	ok("Dev Mode off keeps weapons found while testing the real kit", "m4" in p.player.owned_weapons and "mpx" in p.player.owned_weapons and String(cache["kind"]) in p.player.owned_weapons, p.player.owned_weapons)


func _menu_has_dev_mode(menu: Node) -> bool:
	for node in menu.find_children("*", "", true, false):
		if node is Label and String(node.text).contains("Dev Mode"):
			return true
		if node is CheckButton and String(node.accessibility_name) == "Dev Mode":
			return true
	return false
