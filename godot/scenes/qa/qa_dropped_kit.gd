extends Node
## Dropped-kit death recovery: pack spawn, clan lock, public unlock, Unix expiry, bunk wakeup.
## godot --headless --path godot res://scenes/qa/qa_dropped_kit.tscn -- --no-signin

const Places := preload("res://scripts/world_gen/live_places.gd")
const KitSave := preload("res://scripts/survival/dropped_kit_save.gd")
const SurvivalSave := preload("res://scripts/survival/survival_save.gd")
const System := preload("res://scripts/survival/dropped_kit_system.gd")

const SAVE := "user://qa_dropped_kit.json"
const SURVIVAL := "user://qa_dropped_kit_survival.json"

var p: Node3D
var kits: System
var fails := 0
var checks := 0
var _started := 0
var _loadout_before := ""


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	checks += 1
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func put(at: Vector3) -> void:
	p.player.global_position = p._open_ground(at)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()


func town(x: float, z: float, up := 0.2) -> Vector3:
	return Places.stand([&"main_street", x, z]) + Vector3.UP * up


func here() -> Vector3:
	return p.zone.to_local(p.player.global_position)


func _ready() -> void:
	_started = Time.get_ticks_msec()
	Engine.max_fps = 0
	KitSave.path = SAVE
	SurvivalSave.path = SURVIVAL
	_forget()
	_keep_loadout()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	kits = p.dropped_kits
	ok("the open world boots the dropped-kit system", kits != null)
	if kits == null:
		_finish()
		return
	kits.clock_unix = 1_700_000_000
	await _check_death_spawn()
	await _check_lock_and_public()
	await _check_expire_and_wake()
	_finish()


func _check_death_spawn() -> void:
	put(Places.arrival(0) + Vector3.UP * 0.05)
	await ticks(20)
	DevMode.give_weapon(p.player, "m4")
	p.player.add_armor(40.0)
	if p.logistics:
		p.logistics.pack.add("medkit", 1)
		p.logistics.save()
	await ticks(8)
	ok("the live kit holds the looted rifle", "m4" in p.player.owned_weapons, p.player.owned_weapons)
	var fell := here()
	p.player.take_damage(500)
	await ticks(8)
	ok("death starts while the kit is still on the body", p.player.dying)
	var t := 0
	while p.player.dying and t < 480:
		t += 1
		await get_tree().physics_frame
	await ticks(10)
	ok("respawn wakes in the vault hub bunk", not p.player.dying and p.vaults.inside(), here())
	ok("the starter pistol stays", "glock" in p.player.owned_weapons and "m4" not in p.player.owned_weapons, p.player.owned_weapons)
	ok("a dropped pack stands at the death spot", kits.map_rows().size() == 1, kits.map_rows())
	var row: Dictionary = kits.active_own()
	ok("the pack keeps the death place", not row.is_empty() and (row["at"] as Vector3).distance_to(fell) < 4.0, [row.get("at"), fell])
	ok("the pack holds the rifle", _kit_has_gun(row.get("kit", {}), "m4"), row.get("kit"))
	var words := kits._pill.text if kits._pill else ""
	ok("wakeup names the live kit", words.contains("Dropped kit active") and words.contains("left"), words)
	ok("the pack is still inside the clan lock", kits.phase_of(int(row.get("died", 0))) == System.Phase.OWNER_CLAN_LOCKED)


func _check_lock_and_public() -> void:
	var row: Dictionary = kits.active_own()
	var id := String(row.get("id", ""))
	var owner := {"id": String(row.get("owner", "")), "peer": int(row.get("peer", 0)), "clan": "HAVEN"}
	var mate := {"id": "clanmate", "peer": 22, "clan": "HAVEN"}
	var outsider := {"id": "outsider", "peer": 33, "clan": "OTHER"}
	kits._rows[id]["clan"] = "HAVEN"
	ok("the owner can recover during the lock", kits.can_loot(id, owner))
	ok("a clanmate can recover during the lock", kits.can_loot(id, mate))
	ok("an outsider is blocked during the lock", not kits.can_loot(id, outsider))
	kits.clock_unix = int(row["died"]) + System.LOCK_SEC + 5
	kits._refresh_phases()
	ok("after ten minutes the pack is public", kits.phase_of(int(row["died"])) == System.Phase.PUBLIC_OPEN)
	ok("an outsider can loot the open pack", kits.can_loot(id, outsider))
	var pack = kits._packs.get(id)
	ok("the locator shifts to amber when public", pack != null and pack.phase == pack.Phase.PUBLIC_OPEN)
	ok("the map mark stays while the pack is open", kits.map_rows().size() == 1)


func _check_expire_and_wake() -> void:
	var row: Dictionary = kits.active_own()
	var id := String(row.get("id", ""))
	kits.clock_unix = int(row["died"]) + System.LIFE_SEC + 2
	kits._refresh_phases()
	ok("at twenty minutes the pack despawns", kits.map_rows().is_empty() and not kits._packs.has(id), kits.map_rows())
	# Relog: a kit that timed out while the game was closed.
	KitSave.write({"kits": [{
		"id": "k_away",
		"owner": kits._owner_key(),
		"peer": 1,
		"clan": "",
		"died": kits.now() - System.LIFE_SEC - 30,
		"p": [fell_x(), 1.0, 0.0],
		"kit": {"weapons": [{"kind": "m4", "rarity": 0, "mag": 10, "reserve": 30}]},
		"notice": false,
	}]})
	kits.restore()
	var words := kits._pill.text if kits._pill else ""
	ok("login after a timeout says the kit expired", words.contains("expired while you were away"), words)
	ok("the expired pack is gone from the map", kits.map_rows().is_empty())
	# Relog with time still on the clock.
	KitSave.write({"kits": [{
		"id": "k_live",
		"owner": kits._owner_key(),
		"peer": 1,
		"clan": "",
		"died": kits.now() - 360,
		"p": [fell_x(), 1.0, 0.0],
		"kit": {"weapons": [{"kind": "m4", "rarity": 0, "mag": 10, "reserve": 30}]},
		"notice": false,
	}]})
	kits.restore()
	words = kits._pill.text if kits._pill else ""
	ok("login with a live kit shows the remaining clock", words.contains("Dropped kit active") and words.contains("left"), words)
	ok("the live pack returns after relog", kits.map_rows().size() == 1, kits.map_rows())
	ok("the Unix clock kept running across the closed game", kits.phase_of(kits.now() - 360) == System.Phase.OWNER_CLAN_LOCKED)


func fell_x() -> float:
	return 40.0


func _kit_has_gun(kit: Variant, kind: String) -> bool:
	if kit is not Dictionary or kit.get("weapons") is not Array:
		return false
	for item: Variant in kit["weapons"]:
		if item is Dictionary and String(item.get("kind", "")) == kind:
			return true
	return false


func _keep_loadout() -> void:
	_loadout_before = FileAccess.get_file_as_string(DevMode.SAVE_PATH) if FileAccess.file_exists(DevMode.SAVE_PATH) else ""


func _restore_loadout() -> void:
	if _loadout_before == "":
		if FileAccess.file_exists(DevMode.SAVE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DevMode.SAVE_PATH))
	else:
		var file := FileAccess.open(DevMode.SAVE_PATH, FileAccess.WRITE)
		if file:
			file.store_string(_loadout_before)
	DevMode._loaded = false
	DevMode.load_saved()


func _forget() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	if FileAccess.file_exists(SURVIVAL):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SURVIVAL))


func _finish() -> void:
	if p:
		remove_child(p)
		p.queue_free()
		await ticks(3)
	_forget()
	_restore_loadout()
	print("%s  qa_dropped_kit  fails=%d  (%.0f s)" % ["PASS" if fails == 0 else "FAIL", fails, (Time.get_ticks_msec() - _started) / 1000.0])
	get_tree().quit(mini(fails, 1))
