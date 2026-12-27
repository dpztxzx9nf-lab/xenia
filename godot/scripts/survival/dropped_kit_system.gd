extends Node3D
## Dropped tactical packs, the twenty-minute recovery clock, and the vault-hub wakeup notice.
##
## A death in the open world snapshots non-starter kit, leaves a pack at that spot, and keeps
## the Unix clock running across logout. Minutes 0–10 belong to the owner and their clan.
## Minutes 10–20 open the pack to anyone. At 20:00 it despawns.

const Pack := preload("res://scripts/survival/dropped_kit_pack.gd")
const Save := preload("res://scripts/survival/dropped_kit_save.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")

const STARTER := "glock"
const LOCK_SEC := 600
const LIFE_SEC := 1200
const REACH := Pack.REACH
const NOTICE_SEC := 6.5
const POINTS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const LOCKED_TINT := Color("3EC8D8")
const OPEN_TINT := Color("E0A04A")
const GOLD := Color("F7B317")
const INK := Color("FFF4D6")

enum Phase { OWNER_CLAN_LOCKED, PUBLIC_OPEN, EXPIRED }

var world: Node
var zone: Node3D
var player: CharacterBody3D
var hud: LootHud
## QA can pin the Unix clock. Negative uses the real one.
var clock_unix := -1
## QA can stand in as another survivor: {id, peer, clan}.
var viewer: Dictionary = {}

var _live_kit: Dictionary = {}
var _live_at := Vector3.INF
var _rows: Dictionary = {}  # id -> record
var _packs: Dictionary = {}  # id -> Pack
var _notice: CanvasLayer
var _pill: Label
var _notice_left := 0.0
var _said_wake := false
var _next_id := 1
var _tick_wait := 0.0


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var kit := new()
	kit.world = host
	kit.zone = live_zone
	kit.player = who
	return kit


func _ready() -> void:
	name = "DroppedKits"
	if zone:
		global_transform = zone.global_transform
	hud = LootHud.new()
	hud.name = "DroppedKitPrompt"
	add_child(hud)
	_build_notice()
	restore()


func _exit_tree() -> void:
	persist()


func _physics_process(delta: float) -> void:
	if player and not player.dying and player.health > 0.0:
		_live_kit = snapshot_kit()
		if zone:
			_live_at = zone.to_local(player.global_position)
	_tick_wait -= delta
	if _tick_wait <= 0.0:
		_tick_wait = 0.25
		_refresh_phases()
	if _notice_left > 0.0:
		_notice_left = maxf(0.0, _notice_left - delta)
		if _notice:
			_notice.visible = _notice_left > 0.0


func now() -> int:
	return clock_unix if clock_unix >= 0 else int(Time.get_unix_time_from_system())


func phase_of(died: int, at := -1) -> Phase:
	var age := (at if at >= 0 else now()) - died
	if age >= LIFE_SEC:
		return Phase.EXPIRED
	if age >= LOCK_SEC:
		return Phase.PUBLIC_OPEN
	return Phase.OWNER_CLAN_LOCKED


func offered() -> String:
	return hud.offered() if hud else ""


func map_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		var phase := phase_of(int(row["died"]))
		if phase == Phase.EXPIRED:
			continue
		var at: Vector3 = row["at"]
		rows.append({
			"at": Vector2(at.x, at.z),
			"name": "DROPPED KIT",
			"tint": OPEN_TINT if phase == Phase.PUBLIC_OPEN else LOCKED_TINT,
			"id": id,
		})
	return rows


func map_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for row in map_rows():
		spots.append(row["at"])
	return spots


func active_own() -> Dictionary:
	var mine := _owner_key()
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		if String(row.get("owner", "")) == mine and phase_of(int(row["died"])) != Phase.EXPIRED:
			return row
	return {}


func tick(free: bool, key: String, pressed: bool) -> void:
	if hud == null:
		return
	if not free or player == null or player.dying or zone == null:
		hud.offer("", "")
		return
	var pack := _near_pack()
	if pack == null:
		hud.offer("", "")
		return
	var who := _who()
	var allowed := can_loot(pack.kit_id, who)
	if not allowed:
		hud.offer("", "Clan kit locked", GOLD)
		return
	hud.offer(key, _prompt_for(pack, who), GOLD)
	if pressed:
		try_loot(pack.kit_id, who)


func drop_on_death() -> String:
	if player == null or zone == null:
		return ""
	var kit := _live_kit if not _live_kit.is_empty() else snapshot_kit()
	if not _kit_worth_dropping(kit):
		_strip_kit(kit)
		return ""
	var at := _live_at if _live_at.is_finite() else zone.to_local(player.global_position)
	var id := "k%d_%d" % [now(), _next_id]
	_next_id += 1
	var row := {
		"id": id,
		"owner": _owner_key(),
		"peer": Net.local_id,
		"clan": _own_clan(),
		"died": now(),
		"at": at,
		"kit": kit,
		"notice": false,
	}
	_rows[id] = row
	_strip_kit(kit)
	_spawn_pack(row)
	persist()
	_tell({"do": "drop", "row": _pack_row(row)})
	_live_kit = {}
	return id


func note_wake() -> void:
	var expired_away := _expired_notice()
	_refresh_phases()
	var own := active_own()
	if not own.is_empty():
		_show_notice(_wake_words(own))
		_said_wake = true
		return
	if expired_away:
		_show_notice("Your dropped kit expired while you were away")
		_said_wake = true


func restore() -> void:
	_clear_packs()
	_rows.clear()
	var data := Save.read()
	var kept: Variant = data.get("kits", [])
	if kept is Array:
		for item: Variant in kept:
			var row := _clean_row(item)
			if row.is_empty():
				continue
			_rows[String(row["id"])] = row
			_next_id = maxi(_next_id, int(row.get("n", 1)) + 1)
	var expired_away := _expired_notice()
	_refresh_phases()
	for id: String in _rows.keys():
		if phase_of(int(_rows[id]["died"])) != Phase.EXPIRED:
			_spawn_pack(_rows[id])
	persist()
	var own := active_own()
	if not own.is_empty():
		_show_notice(_wake_words(own))
		_said_wake = true
	elif expired_away:
		_show_notice("Your dropped kit expired while you were away")
		_said_wake = true


func persist() -> bool:
	var kits: Array = []
	for id: String in _rows:
		kits.append(_pack_row(_rows[id]))
	return Save.write({"kits": kits, "next": _next_id})


func can_loot(id: String, who: Dictionary) -> bool:
	if not _rows.has(id):
		return false
	var row: Dictionary = _rows[id]
	var phase := phase_of(int(row["died"]))
	if phase == Phase.EXPIRED:
		return false
	if phase == Phase.PUBLIC_OPEN:
		return true
	return _is_owner(row, who) or _same_clan(row, who)


func try_loot(id: String, who: Dictionary = {}) -> bool:
	if who.is_empty():
		who = _who()
	if not can_loot(id, who):
		return false
	var row: Dictionary = _rows[id]
	_grant_kit(row.get("kit", {}))
	_forget(id)
	_tell({"do": "take", "id": id})
	if hud:
		hud.toast("Recovered dropped kit" if _is_owner(row, who) else "Looted dropped pack", GOLD)
	return true


func accept(_from: int, data: Dictionary) -> void:
	var act := String(data.get("do", ""))
	match act:
		"drop":
			var row := _clean_row(data.get("row"))
			if row.is_empty() or _rows.has(String(row["id"])):
				return
			if String(row.get("owner", "")) == _owner_key():
				return
			_rows[String(row["id"])] = row
			if phase_of(int(row["died"])) != Phase.EXPIRED:
				_spawn_pack(row)
		"take", "gone":
			var id := String(data.get("id", ""))
			if id != "" and _rows.has(id) and String(_rows[id].get("owner", "")) != _owner_key():
				_forget(id, false)
		"all":
			var kept: Variant = data.get("kits", [])
			if kept is Array:
				for item: Variant in kept:
					accept(_from, {"do": "drop", "row": item})


func snapshot_kit() -> Dictionary:
	var kit := {
		"weapons": [],
		"pack": [],
		"food": {},
		"bandages": 0,
		"gadgets": {},
		"armor": 0.0,
		"shield": 0.0,
	}
	if player == null:
		return kit
	for kind: String in player.owned_weapons:
		if kind == "" or kind == STARTER:
			continue
		var bag: Dictionary = player._ammo.get(kind, {})
		kit["weapons"].append({
			"kind": kind,
			"rarity": player.loot_rarity_of(kind),
			"mag": int(bag.get("mag", 0)),
			"reserve": int(bag.get("reserve", 0)),
		})
	if world and world.get("logistics") and world.logistics:
		kit["pack"] = world.logistics.pack.pack_rows()
	if world and world.get("survival") and world.survival:
		var satchel: Dictionary = world.survival.satchel.pack_state()
		kit["food"] = satchel.get("food", {})
		kit["bandages"] = int(satchel.get("bandages", 0))
	if world and world.get("throwables") and world.throwables:
		var gadgets := {}
		for id in Gadgets.ORDER:
			gadgets[id] = int(world.throwables.counts.get(id, 0))
		kit["gadgets"] = gadgets
	kit["armor"] = player.armor
	kit["shield"] = player.world_shield
	return kit


func _kit_worth_dropping(kit: Dictionary) -> bool:
	if kit.get("weapons") is Array and not (kit["weapons"] as Array).is_empty():
		return true
	if kit.get("pack") is Array and not (kit["pack"] as Array).is_empty():
		return true
	if int(kit.get("bandages", 0)) > 0:
		return true
	if float(kit.get("armor", 0.0)) > 0.5 or float(kit.get("shield", 0.0)) > 0.5:
		return true
	var food: Variant = kit.get("food", {})
	if food is Dictionary:
		for id: Variant in food:
			if int(food[id]) > 0:
				return true
	var gadgets: Variant = kit.get("gadgets", {})
	if gadgets is Dictionary:
		for id: Variant in gadgets:
			if int(gadgets[id]) > 0:
				return true
	return false


func _strip_kit(kit: Dictionary) -> void:
	if player == null:
		return
	var guns: Array = kit.get("weapons", [])
	for item: Variant in guns:
		if item is Dictionary:
			var kind := String(item.get("kind", ""))
			if kind != "" and kind != STARTER:
				player.drop_weapon(kind)
				DevMode.forget(kind)
	if player.owned_weapons.is_empty() or STARTER not in player.owned_weapons:
		player.owned_weapons.append(STARTER)
	player.equip_weapon(STARTER)
	if world and world.get("logistics") and world.logistics:
		world.logistics.pack.slots.clear()
		world.logistics.save()
	if world and world.get("survival") and world.survival:
		world.survival.satchel.clear()
		world.survival.save()
	if world and world.get("throwables") and world.throwables:
		for id in Gadgets.ORDER:
			world.throwables.counts[id] = 0
		world.throwables.save()
	player.armor = 0.0
	player.world_shield = 0.0


func _grant_kit(kit: Variant) -> void:
	if player == null or kit is not Dictionary:
		return
	var guns: Variant = kit.get("weapons", [])
	if guns is Array:
		for item: Variant in guns:
			if item is not Dictionary:
				continue
			var kind := String(item.get("kind", ""))
			if kind == "" or kind == STARTER:
				continue
			DevMode.give_weapon(player, kind)
			player.set_loot_rarity(kind, int(item.get("rarity", 0)))
			player._ensure_ammo(kind)
			player._ammo[kind] = {
				"mag": clampi(int(item.get("mag", 0)), 0, player.mag_capacity(kind)),
				"reserve": clampi(int(item.get("reserve", 0)), 0, 9999),
			}
	if world and world.get("logistics") and world.logistics and kit.get("pack") is Array:
		for slot: Variant in kit["pack"]:
			var clean := Trunk.checked(slot)
			if not clean.is_empty():
				world.logistics.pack.put(clean)
		world.logistics.save()
	if world and world.get("survival") and world.survival:
		var food: Variant = kit.get("food", {})
		if food is Dictionary:
			for id: Variant in food:
				world.survival.satchel.add(String(id), int(food[id]))
		world.survival.satchel.add_bandages(int(kit.get("bandages", 0)))
		world.survival.save()
	if world and world.get("throwables") and world.throwables:
		var gadgets: Variant = kit.get("gadgets", {})
		if gadgets is Dictionary:
			for id: Variant in gadgets:
				world.throwables.add(String(id), int(gadgets[id]))
	player.add_armor(float(kit.get("armor", 0.0)))
	player.world_shield = maxf(player.world_shield, float(kit.get("shield", 0.0)))


func _refresh_phases() -> void:
	var gone: Array[String] = []
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		var phase := phase_of(int(row["died"]))
		if phase == Phase.EXPIRED:
			gone.append(id)
			continue
		if _packs.has(id) and is_instance_valid(_packs[id]):
			(_packs[id] as Pack).present(phase)
	for id in gone:
		var own := String(_rows[id].get("owner", "")) == _owner_key()
		_forget(id, false)
		if own:
			_tell({"do": "gone", "id": id})
	if not gone.is_empty():
		persist()


func _expired_notice() -> bool:
	var mine := _owner_key()
	var found := false
	for id: String in _rows.keys():
		var row: Dictionary = _rows[id]
		if String(row.get("owner", "")) != mine:
			continue
		if phase_of(int(row["died"])) != Phase.EXPIRED:
			continue
		if bool(row.get("notice", false)):
			continue
		row["notice"] = true
		found = true
	if found:
		persist()
	return found


func _spawn_pack(row: Dictionary) -> void:
	var id := String(row["id"])
	if _packs.has(id) and is_instance_valid(_packs[id]):
		return
	var pack: Pack = Pack.new()
	pack.setup(row)
	add_child(pack)
	var at: Vector3 = row["at"]
	pack.global_position = zone.to_global(at) if zone else at
	pack.present(phase_of(int(row["died"])))
	_packs[id] = pack


func _forget(id: String, save := true) -> void:
	if _packs.has(id) and is_instance_valid(_packs[id]):
		_packs[id].queue_free()
	_packs.erase(id)
	_rows.erase(id)
	if save:
		persist()


func _clear_packs() -> void:
	for id: String in _packs:
		if is_instance_valid(_packs[id]):
			_packs[id].queue_free()
	_packs.clear()


func _near_pack() -> Pack:
	if player == null:
		return null
	var best: Pack = null
	var nearest := REACH
	for id: String in _packs:
		var pack: Pack = _packs[id]
		if pack == null or not is_instance_valid(pack) or pack.phase == Pack.Phase.EXPIRED:
			continue
		var gap := pack.gap_to(player.global_position)
		if gap <= nearest:
			nearest = gap
			best = pack
	return best


func _prompt_for(pack: Pack, who: Dictionary) -> String:
	if pack.phase == Pack.Phase.PUBLIC_OPEN:
		return "Loot Dropped Pack"
	if _is_owner(_rows.get(pack.kit_id, {}), who):
		return "Recover Dropped Kit"
	return "Recover Clanmate Kit"


func _who() -> Dictionary:
	if not viewer.is_empty():
		return viewer
	return {"id": _owner_key(), "peer": Net.local_id, "clan": _own_clan()}


func _is_owner(row: Dictionary, who: Dictionary) -> bool:
	if row.is_empty():
		return false
	if String(who.get("id", "")) != "" and String(who.get("id", "")) == String(row.get("owner", "")):
		return true
	return int(who.get("peer", 0)) != 0 and int(who.get("peer", 0)) == int(row.get("peer", 0))


func _same_clan(row: Dictionary, who: Dictionary) -> bool:
	var theirs := String(who.get("clan", "")).strip_edges()
	var ours := String(row.get("clan", "")).strip_edges()
	return theirs != "" and ours != "" and theirs.to_lower() == ours.to_lower()


func _owner_key() -> String:
	if Account and String(Account.player_name).strip_edges() != "":
		return String(Account.player_name).strip_edges()
	return "local_%d" % Net.local_id


func _own_clan() -> String:
	if world == null or world.get("clan_bases") == null:
		return ""
	var bases = world.clan_bases
	for i in bases.bases.size():
		if bases.is_mine(i):
			return String(bases.bases[i].get("tag", ""))
	return ""


func clan_of_peer(peer: int) -> String:
	if world == null or world.get("clan_bases") == null:
		return ""
	var held: Variant = world.clan_bases._friends.get(peer, {})
	if held is Dictionary:
		for i: Variant in held:
			var row: Variant = held[i]
			if row is Dictionary and String(row.get("tag", "")) != "":
				return String(row["tag"])
	return ""


func _wake_words(row: Dictionary) -> String:
	var left := maxi(0, LIFE_SEC - (now() - int(row["died"])))
	var mins := maxi(1, ceili(float(left) / 60.0))
	var here := zone.to_local(player.global_position) if zone and player else Vector3.ZERO
	var at: Vector3 = row["at"]
	var delta := Vector2(at.x - here.x, at.z - here.z)
	var metres := int(round(delta.length()))
	return "Dropped kit active · %dm left · %dm %s" % [mins, metres, _compass(delta)]


func _compass(delta: Vector2) -> String:
	if delta.length() < 1.0:
		return "HERE"
	var yaw := atan2(delta.x, -delta.y)
	var i := int(round(yaw / (PI * 0.25))) % 8
	if i < 0:
		i += 8
	return POINTS[i]


func _show_notice(words: String) -> void:
	if _pill:
		_pill.text = words
	if _notice:
		_notice.visible = true
	_notice_left = NOTICE_SEC
	if hud:
		hud.toast(words, INK)


func _build_notice() -> void:
	_notice = CanvasLayer.new()
	_notice.layer = 24
	_notice.visible = false
	add_child(_notice)
	var wrap := MarginContainer.new()
	wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wrap.offset_top = 86.0
	wrap.offset_left = -280.0
	wrap.offset_right = 280.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.add_child(wrap)
	var pill := PanelContainer.new()
	var paint := StyleBoxFlat.new()
	paint.bg_color = Color("141B22", 0.88)
	paint.corner_radius_top_left = 10
	paint.corner_radius_top_right = 10
	paint.corner_radius_bottom_left = 10
	paint.corner_radius_bottom_right = 10
	paint.content_margin_left = 14
	paint.content_margin_right = 14
	paint.content_margin_top = 6
	paint.content_margin_bottom = 6
	pill.add_theme_stylebox_override("panel", paint)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(pill)
	_pill = Label.new()
	_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.add_theme_color_override("font_color", INK)
	_pill.add_theme_font_size_override("font_size", 16)
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(_pill)


func _tell(data: Dictionary) -> void:
	if not Net.is_online():
		return
	var packet := data.duplicate(true)
	packet["t"] = "ow_kit"
	packet["op"] = "ow_kit"
	if Net.using_dedicated:
		Net.send(packet)
	else:
		Net.send(packet)


func _pack_row(row: Dictionary) -> Dictionary:
	var at: Vector3 = row["at"]
	return {
		"id": row["id"],
		"owner": row.get("owner", ""),
		"peer": int(row.get("peer", 0)),
		"clan": row.get("clan", ""),
		"died": int(row.get("died", 0)),
		"p": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)],
		"kit": row.get("kit", {}),
		"notice": bool(row.get("notice", false)),
	}


func _clean_row(raw: Variant) -> Dictionary:
	if raw is not Dictionary:
		return {}
	var id := String(raw.get("id", ""))
	if id == "":
		return {}
	var at := Vector3.ZERO
	if raw.get("at") is Vector3:
		at = raw["at"]
	elif raw.get("p") is Array and (raw["p"] as Array).size() >= 3:
		at = Vector3(float(raw["p"][0]), float(raw["p"][1]), float(raw["p"][2]))
	else:
		return {}
	if not at.is_finite():
		return {}
	return {
		"id": id,
		"owner": String(raw.get("owner", "")),
		"peer": int(raw.get("peer", 0)),
		"clan": String(raw.get("clan", "")),
		"died": int(raw.get("died", 0)),
		"at": at,
		"kit": raw.get("kit", {}) if raw.get("kit") is Dictionary else {},
		"notice": bool(raw.get("notice", false)),
	}
