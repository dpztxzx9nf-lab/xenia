extends Node3D
## Dropped tactical packs, the twenty-minute recovery clock, and the vault-hub wakeup notice.
##
## A death in the open world snapshots non-starter kit, leaves a pack at that spot, and keeps
## the Unix clock running across logout. Minutes 0–10 belong to the owner and their clan.
## Minutes 10–20 open the pack to anyone. At 20:00 it despawns.
##
## In a shared world everybody sees the packs of everybody else. One of the games there has the
## last word on who took a pack, so that nothing is ever taken twice: the dedicated server, or on
## the relay the player who runs the zombies. Only this player's own packs are kept on disk.

const Aim := preload("res://scripts/aim_use.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Pack := preload("res://scripts/survival/dropped_kit_pack.gd")
const Save := preload("res://scripts/survival/dropped_kit_save.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Waypoint := preload("res://scripts/supply_run_view.gd").Waypoint
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Materials := preload("res://scripts/trade/materials.gd")

const Ledger := preload("res://scripts/survival/kit_ledger.gd")

const Goods := preload("res://scripts/trade/goods.gd")
const MoneyKey := preload("res://scripts/world_gen/money_key.gd")
const STARTER := "glock"
const LOCK_SEC := Ledger.LOCK_SEC
const LIFE_SEC := Ledger.LIFE_SEC
const RELAY_ROOM := 3900  # Letters. The relay passes on no more than 4096.
const PATIENCE := 2.5  # Seconds until we ask again, or give up on a world too old to answer.
const MOST_MONEY := 10000000  # In one pack, whatever another game says is in it.
const NOTICE_SEC := 6.5
const MARK_EDGE := Vector2(130, 170)  # Inside the ring of the supply run's arrows.
const MARK_FROM := 4.0  # Metres. Any nearer and the pack itself is in view.
const POINTS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const LOCKED_TINT := Color("3EC8D8")
const OPEN_TINT := Color("E0A04A")
const GOLD := UiKit.AMBER
const INK := UiKit.INK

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
var _mark: Waypoint
var _mark_kit: Dictionary = {}
var _notice_left := 0.0
var _said_wake := false
var _next_id := 1
var _tick_wait := 0.0
var _me := 0  # Who we were in the world that heard of these packs.
var _teller := 0  # Who has the last word, on the relay.
var _knows := false  # Whoever has it has said so. Then their silence is only a slow line.
var _asked: Dictionary[String, float] = {}  # id -> how much longer to wait for a word on it
var _gone: Dictionary[String, int] = {}  # id -> when it may be forgotten that it was taken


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
	_build_mark()
	restore()


func _exit_tree() -> void:
	# Closing the game while down does not save what was on the player.
	if is_instance_valid(player) and player.dying and not player.in_match:
		drop_on_death(true)
	persist()


func _physics_process(delta: float) -> void:
	if player and not player.dying and player.health > 0.0:
		_live_kit = snapshot_kit()
		if zone:
			_live_at = zone.to_local(player.global_position)
	_tick_shared(delta)
	_tick_wait -= delta
	if _tick_wait <= 0.0:
		_tick_wait = 0.25
		_refresh_phases()
		_mark_kit = _nearest_own()
	if _notice_left > 0.0:
		_notice_left = maxf(0.0, _notice_left - delta)
		if _notice:
			_notice.visible = _notice_left > 0.0


func _process(_delta: float) -> void:
	_point_mark()


## Over this player's own pack, or at the edge of the screen towards it, until it is picked up.
func _point_mark() -> void:
	var camera := get_viewport().get_camera_3d()
	_mark.visible = false
	if _mark_kit.is_empty() or not _rows.has(_mark_kit["id"]) or camera == null or zone == null or player == null or player.dying or Boot.map_open:
		return
	var here := zone.to_local(player.global_position)
	var at: Vector3 = _mark_kit["at"]
	var gap := here.distance_to(at)
	if gap < MARK_FROM or Vaults.inside(here) or Transit.inside(here) >= 0:
		return
	_mark.point(camera, zone.to_global(at) + Vector3.UP * 1.1, "YOUR KIT  %d m  ·  %d min" % [roundi(gap), minutes_left(_mark_kit)], GOLD)


func marked() -> bool:
	return _mark != null and _mark.visible


func minutes_left(row: Dictionary) -> int:
	return maxi(1, ceili((LIFE_SEC - (now() - int(row["died"]))) / 60.0))


func _nearest_own() -> Dictionary:
	var best: Dictionary = {}
	if player == null or zone == null:
		return best
	var here := zone.to_local(player.global_position)
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		if _is_mine(row) and phase_of(int(row["died"])) != Phase.EXPIRED and (best.is_empty() or here.distance_squared_to(row["at"]) < here.distance_squared_to(best["at"])):
			best = row
	return best


func _build_mark() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	_mark = Waypoint.new()
	_mark.edge = MARK_EDGE
	layer.add_child(_mark)
	var fit := func() -> void: _mark.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	fit.call()
	Settings.changed.connect(fit)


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
		if phase == Phase.EXPIRED or not can_loot(id, _who()):
			continue
		var at: Vector3 = row["at"]
		rows.append({
			"at": Vector2(at.x, at.z),
			"name": "YOUR KIT" if _is_mine(row) else "DROPPED KIT",
			"note": "%d min left" % minutes_left(row),
			"mine": _is_mine(row),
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
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		if _is_mine(row) and phase_of(int(row["died"])) != Phase.EXPIRED:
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
		var left := LOCK_SEC - (now() - int(_rows[pack.kit_id]["died"])) if _rows.has(pack.kit_id) else LOCK_SEC
		hud.say("Someone else's pack  ·  locked for %d min" % maxi(1, ceili(left / 60.0)), LOCKED_TINT)
		return
	hud.offer(key, _prompt_for(pack, who), GOLD)
	if pressed and not _asked.has(pack.kit_id):
		try_loot(pack.kit_id, who)


## `leaving` while the world itself is going: the pack is there the next time.
func drop_on_death(leaving := false) -> String:
	if player == null or zone == null:
		return ""
	var kit := _live_kit if not _live_kit.is_empty() else snapshot_kit()
	# The money is counted now: what was stored or earned since the last living moment
	# would otherwise be in two places, or stay on the player.
	var carried := _purse()
	kit["hardware"] = carried.hardware if carried else 0
	kit["scrap"] = carried.scrap if carried else 0
	kit["materials"] = carried.materials.duplicate() if carried else {}
	kit["goods"] = carried.goods.duplicate() if carried else {}
	if not _kit_worth_dropping(kit):
		_strip_kit(kit)
		return ""
	var at := _live_at if _live_at.is_finite() else zone.to_local(player.global_position)
	var id := "k%s_%d_%d" % [ClanPass.uid().left(6), now(), _next_id]
	_next_id += 1
	var row := {
		"id": id,
		"uid": ClanPass.uid(),
		"owner": _owner_key(),
		"mates": _mates(),
		"peer": Net.local_id,
		"clan": _own_clan(),
		"died": now(),
		"at": at,
		"kit": kit,
		"notice": false,
	}
	_rows[id] = row
	_strip_kit(kit)
	if not leaving:
		_spawn_pack(row)
	persist()
	_announce(row)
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
			if row.is_empty() or not _adopt(row):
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
		if _is_mine(_rows[id]):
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
	return _is_owner(row, who) or _same_clan(row, who) or Ledger.may_take(row, String(who.get("uid", "")), now() - int(row["died"]))


func try_loot(id: String, who: Dictionary = {}) -> bool:
	if who.is_empty():
		who = _who()
	if not can_loot(id, who):
		return false
	if not _shares() or _has_last_word():
		_take(id, who)
		return true
	# The server or the keeper decides. What they say comes to `accept`.
	_ask_for(id)
	return true


func _ask_for(id: String) -> void:
	_asked[id] = PATIENCE
	_send({"do": "take", "id": id, "k": ClanPass.secret()}, 0 if Net.using_dedicated else int(world._keeper))


func _take(id: String, who: Dictionary) -> void:
	var row: Dictionary = _rows[id]
	_grant_kit(row.get("kit", {}))
	_note_gone(id)
	_forget(id)
	_send({"do": "gone", "id": id, "by": _title()})
	if hud:
		hud.toast("Recovered dropped kit" if _is_owner(row, who) else "Looted dropped pack", GOLD)


# In a shared world

func _shares() -> bool:
	return Net.is_online()


## On the relay whoever runs the zombies has it.
func _has_last_word() -> bool:
	return not Net.using_dedicated and world != null and (world.get("is_keeper") == true or int(world.get("_keeper")) == 0)


func _mates() -> Array[String]:
	var bases: Variant = world.get("player_bases") if world else null
	return bases.mates() if is_instance_valid(bases) and bases.has_method("mates") else [] as Array[String]


func _title() -> String:
	return world._local_title() if world and world.has_method("_local_title") and world._local_title() != "You" else ClanPass.clean_name(Account.player_name)


func _note_gone(id: String) -> void:
	_gone[id] = now() + LIFE_SEC


func _announce(row: Dictionary) -> void:
	if not _shares():
		return
	var words := Ledger.told(row, now(), true)
	words["owner"] = _title()
	if Net.using_dedicated:
		_send({"do": "drop", "row": words, "k": ClanPass.secret()})
	elif JSON.stringify(words).length() < RELAY_ROOM:
		# One that is too much for the relay stays between this player and their own game.
		_send({"do": "drop", "row": words})


## Everybody who comes into a world says what they left lying in it and hears what the others did.
func _tick_shared(delta: float) -> void:
	var me := Net.local_id if _shares() else 0
	var teller := int(world.get("_keeper")) if me != 0 and not Net.using_dedicated and world else 0
	if me == _me and teller != _teller:
		_teller = teller
		_knows = false
		if teller != 0 and teller != me:
			_send({"do": "hello"}, teller)
	if me != _me:
		_me = me
		_teller = teller
		_knows = false
		_asked.clear()
		for id: String in _rows.keys():
			if not _is_mine(_rows[id]):
				_forget(id, false)
		if me != 0:
			_send({"do": "hello"})
			for id: String in _rows:
				if phase_of(int(_rows[id]["died"])) != Phase.EXPIRED:
					_announce(_rows[id])
	for id: String in _asked.keys():
		_asked[id] -= delta
		if _asked[id] > 0.0:
			continue
		_asked.erase(id)
		if _rows.has(id) and _knows and not _has_last_word():
			_ask_for(id)
			continue
		# This world knows nothing of shared packs, so nobody else can have taken it.
		if _rows.has(id) and _is_mine(_rows[id]):
			_take(id, _who())


func accept(from: int, data: Dictionary) -> void:
	var id := String(data["id"]) if data.get("id") is String else ""
	match data.get("do"):
		"hello":
			if _has_last_word():
				_send({"do": "here"}, from)
				for each: String in _rows:
					if not _is_mine(_rows[each]) or phase_of(int(_rows[each]["died"])) != Phase.EXPIRED:
						_send({"do": "drop", "row": Ledger.told(_rows[each], now(), true)}, from)
		"here":
			_knows = _knows or Net.using_dedicated or from == int(world._keeper)
		"drop":
			var row := Ledger.clean(data.get("row"), now())
			if row.is_empty() or _rows.has(row["id"]) or _is_mine(row):
				return
			if _gone.has(row["id"]):
				if _has_last_word():
					_send({"do": "gone", "id": row["id"]}, from)
				return
			_rows[row["id"]] = row
			_spawn_pack(row)
		"take":
			if _has_last_word() and _rows.has(id):
				_hand_over(from, id, data)
			elif _has_last_word():
				# A kit too big for the relay was never announced, so its owner has to hear that.
				_send({"do": "no", "id": id, "why": "gone" if _gone.has(id) else "unknown"}, from)
		"got":
			if not _rows.has(id) or not _asked.has(id):
				return
			_asked.erase(id)
			if data.get("kit") is Dictionary:
				_rows[id]["kit"] = data["kit"]
			var own := _is_mine(_rows[id])
			_grant_kit(_rows[id]["kit"])
			_note_gone(id)
			_forget(id)
			if hud:
				hud.toast("Recovered dropped kit" if own else "Looted dropped pack", GOLD)
		"gone":
			_asked.erase(id)
			if id == "":
				return
			_note_gone(id)
			if not _rows.has(id):
				return
			var mine := _is_mine(_rows[id])
			_forget(id)
			if mine and hud:
				hud.toast("%s picked up your dropped kit" % ClanPass.clean_name(data.get("by")), GOLD)
		"no":
			_asked.erase(id)
			if _rows.has(id) and data.get("why") == "unknown" and _is_mine(_rows[id]):
				_take(id, _who())
			elif _rows.has(id) and data.get("why") in ["gone", "unknown"]:
				_note_gone(id)
				_forget(id)


## The relay has nobody else to ask, so the keeper checks what the server would.
func _hand_over(to: int, id: String, data: Dictionary) -> void:
	var row: Dictionary = _rows[id]
	var body: Variant = world.remotes.get(to)
	var near: bool = is_instance_valid(body) and zone.to_local(body.global_position).distance_to(row["at"]) <= Ledger.REACH
	if not near or body.is_down() or not Ledger.may_take(row, ClanPass.uid_of(data.get("k")), now() - int(row["died"])):
		_send({"do": "no", "id": id, "why": "locked"}, to)
		return
	_send({"do": "got", "id": id, "kit": row["kit"]}, to)
	_send({"do": "gone", "id": id, "by": world._survivor_name(to)})
	accept(to, {"do": "gone", "id": id, "by": world._survivor_name(to)})


func snapshot_kit() -> Dictionary:
	var kit := {
		"weapons": [],
		"pack": [],
		"food": {},
		"bandages": 0,
		"antibiotics": 0,
		"gadgets": {},
		"armor": 0.0,
		"shield": 0.0,
		"hardware": 0,
		"goods": {},
		"scrap": 0,
		"materials": {},
	}
	if player == null:
		return kit
	var purse := _purse()
	if purse:
		kit["hardware"] = purse.hardware
		kit["goods"] = purse.goods.duplicate()
		kit["scrap"] = purse.scrap
		kit["materials"] = purse.materials.duplicate()
	for kind: String in player.owned_weapons:
		if kind == "" or kind == STARTER:
			continue
		var bag: Dictionary = player._ammo.get(kind, {})
		kit["weapons"].append({
			"kind": kind,
			"rarity": player.loot_rarity_of(kind),
			"mag": int(bag.get("mag", 0)) if String(bag.get("round", "")) == "" else 0,
			"reserve": int(bag.get("reserve", 0)),
			"parts": GunParts.on(kind).duplicate(),
			"dirt": Carry.dirt_on(player, kind),
		})
	if world and world.get("logistics") and world.logistics:
		# The special rounds that are in the guns lie in it with the others.
		kit["pack"] = world.logistics.pack.pack_rows() + player.special_rows()
	if world and world.get("survival") and world.survival:
		var satchel: Dictionary = world.survival.satchel.pack_state()
		kit["food"] = satchel.get("food", {})
		kit["bandages"] = int(satchel.get("bandages", 0))
		kit["antibiotics"] = int(satchel.get("antibiotics", 0))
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
	if int(kit.get("bandages", 0)) + int(kit.get("antibiotics", 0)) > 0 or int(kit.get("hardware", 0)) + int(kit.get("scrap", 0)) > 0 or not Goods.clean(kit.get("goods")).is_empty():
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
	player.lose_special()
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
	if world and world.get("stealth") and world.stealth.get("decoys"):
		world.stealth.decoys.empty_pockets()
	player.armor = 0.0
	player.world_shield = 0.0
	var purse := _purse()
	if purse:
		purse.hand_over(mini(int(kit.get("hardware", 0)), purse.hardware), 0)
		var held := Materials.clean(kit.get("materials"))
		if held.is_empty():
			purse.hand_over(0, mini(int(kit.get("scrap", 0)), purse.scrap))
		elif not purse.take_materials(held):
			purse.hand_over(0, mini(int(kit.get("scrap", 0)), purse.scrap))
		var fell := Goods.clean(kit.get("goods"))
		for id: String in fell:
			purse.take_goods(id, mini(fell[id], purse.goods.get(id, 0)))


func _grant_kit(kit: Variant) -> void:
	if player == null or kit is not Dictionary:
		return
	# Parts of guns that are carried already. They wait until the pack has its own things back, and
	# what has no room then lies at the player's feet.
	var loose := {}
	var guns: Variant = kit.get("weapons", [])
	if guns is Array:
		for item: Variant in guns:
			if item is not Dictionary:
				continue
			var kind := String(item.get("kind", ""))
			if kind == "" or kind == STARTER:
				continue
			var carried: bool = kind in player.owned_weapons
			DevMode.give_weapon(player, kind)
			if carried:
				loose[kind] = GunParts.in_row(kind, item)
			else:
				WeaponBuild.set_field(kind, GunParts.in_row(kind, item))
				DevMode.save()
			player.set_loot_rarity(kind, int(item.get("rarity", 0)))
			player._ensure_ammo(kind)
			player.unload_special(kind)
			var loaded := clampi(int(item.get("mag", 0)), 0, 9999)
			var fits: int = mini(loaded, player.mag_capacity(kind))
			player._ammo[kind] = {
				"mag": fits,
				"reserve": clampi(int(item.get("reserve", 0)) + loaded - fits, 0, 9999),
			}
			Carry.put_dirt(player, kind, clampf(float(item.get("dirt", 0.0)), 0.0, 1.0))
	if world and world.get("logistics") and world.logistics and kit.get("pack") is Array:
		# What was theirs comes back whole, however heavy.
		var lifts: Callable = world.logistics.pack.plates_fit
		world.logistics.pack.plates_fit = Callable()
		for slot: Variant in kit["pack"]:
			var clean := Trunk.checked(slot)
			if not clean.is_empty() and AmmoTypes.is_item(clean["id"]):
				AmmoTypes.pocket(clean["id"], clean["n"])
			elif not clean.is_empty():
				world.logistics.pack.put(clean)
		world.logistics.pack.plates_fit = lifts
		world.logistics.save()
	for kind: String in loose:
		GunParts.stripped(kind, loose[kind])
	if world and world.get("survival") and world.survival:
		var food: Variant = kit.get("food", {})
		if food is Dictionary:
			for id: Variant in food:
				world.survival.satchel.add(String(id), int(food[id]))
		world.survival.satchel.add_bandages(int(kit.get("bandages", 0)))
		world.survival.satchel.add_antibiotics(int(kit.get("antibiotics", 0)))
		world.survival.save()
	if world and world.get("throwables") and world.throwables:
		var gadgets: Variant = kit.get("gadgets", {})
		if gadgets is Dictionary:
			for id: Variant in gadgets:
				world.throwables.add(String(id), int(gadgets[id]))
	player.add_armor(float(kit.get("armor", 0.0)))
	player.world_shield = maxf(player.world_shield, float(kit.get("shield", 0.0)))
	var purse := _purse()
	if purse:
		purse.add_hardware(clampi(int(kit.get("hardware", 0)), 0, MOST_MONEY), "Kit")
		var held := Materials.clean(kit.get("materials"), MOST_MONEY)
		if held.is_empty():
			purse.add_scrap(clampi(int(kit.get("scrap", 0)), 0, MOST_MONEY), "Kit")
		else:
			purse.add_heap(held)
		var found := Goods.clean(kit.get("goods"), MOST_MONEY)
		# It fell while there was still cash.
		var old := Goods.for_money(clampi(int(kit.get("cash", 0)), 0, MOST_MONEY))
		purse.add_hardware(old["hardware"], "Kit")
		for more: Dictionary in [found, old["goods"]]:
			for id: String in more:
				purse.add_goods(id, more[id], "Kit", true)


func _purse() -> Node:
	return world.get("trading") if world else null


## What a pack of this player's holds, for the words about it: "24 hardware and 35 scrap", or "".
static func money_words(kit: Variant) -> String:
	if kit is not Dictionary:
		return ""
	var parts := PackedStringArray()
	if int(kit.get("hardware", 0)) > 0:
		parts.append("%d hardware" % int(kit["hardware"]))
	var held := Materials.clean(kit.get("materials"))
	if not held.is_empty():
		parts.append(Materials.words(held))
	elif int(kit.get("scrap", 0)) > 0:
		parts.append(Materials.cost_words(int(kit["scrap"])))
	var goods := MoneyKey.count(Goods.clean(kit.get("goods")))
	if goods > 0:
		parts.append("%d trade goods" % goods)
	return Goods.joined(Array(parts))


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
		_forget(id, false)
	if not gone.is_empty():
		persist()


func _expired_notice() -> bool:
	var found := false
	for id: String in _rows.keys():
		var row: Dictionary = _rows[id]
		if not _is_mine(row):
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
	var look := Aim.new(player)
	for id: String in _packs:
		var pack: Pack = _packs[id]
		if is_instance_valid(pack) and pack.phase != Pack.Phase.EXPIRED:
			look.thing(pack, pack)
	return look.take()


func _prompt_for(pack: Pack, who: Dictionary) -> String:
	if pack.phase == Pack.Phase.PUBLIC_OPEN:
		return "Loot Dropped Pack"
	if _is_owner(_rows.get(pack.kit_id, {}), who):
		var money := money_words((_rows[pack.kit_id] as Dictionary).get("kit"))
		return "Recover Dropped Kit" if money == "" else "Recover Dropped Kit: %s" % money
	return "Recover Clanmate Kit"


func _who() -> Dictionary:
	if not viewer.is_empty():
		return viewer
	return {"id": _owner_key(), "uid": ClanPass.uid(), "peer": Net.local_id, "clan": _own_clan()}


func _is_mine(row: Dictionary) -> bool:
	return row.get("uid", "") == ClanPass.uid()


## A pack from a save. Those from before packs had a uid are this player's if the name says so.
func _adopt(row: Dictionary) -> bool:
	if row["uid"] == "" and (row["owner"] == _owner_key() or String(row["owner"]).begins_with("local_")):
		row["uid"] = ClanPass.uid()
	return _is_mine(row)


func _is_owner(row: Dictionary, who: Dictionary) -> bool:
	if row.is_empty():
		return false
	if String(row.get("uid", "")) != "":
		return String(who.get("uid", "")) == String(row["uid"])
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
	var bases: Variant = world.get("player_bases") if world else null
	return String(bases.clan_tag) if is_instance_valid(bases) else ""


func _wake_words(row: Dictionary) -> String:
	var mins := minutes_left(row)
	var here := zone.to_local(player.global_position) if zone and player else Vector3.ZERO
	var at: Vector3 = row["at"]
	var delta := Vector2(at.x - here.x, at.z - here.z)
	var metres := int(round(delta.length()))
	var money := money_words(row.get("kit"))
	return "Dropped kit active%s · %dm left · %dm %s" % [" · " + money if money != "" else "", mins, metres, _compass(delta)]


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


func _build_notice() -> void:
	_notice = CanvasLayer.new()
	_notice.layer = 6  # Over the game, under every open screen.
	_notice.visible = false
	add_child(_notice)
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", Glass.pane(Glass.PANE, 21, Vector2(22, 8)))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.offset_top = 86.0
	_notice.add_child(pill)
	TopBanners.join(pill, TopBanners.Row.KIT_NEWS, false)
	_pill = Label.new()
	_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill.add_theme_color_override("font_color", INK)
	_pill.add_theme_font_size_override("font_size", 16)
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(_pill)


## To one player on the relay, or to everyone. A game from before this knew "ow_kit", and had
## nobody who decides, so that name is not used any more.
func _send(words: Dictionary, to := 0) -> void:
	if not _shares():
		return
	words.merge({"t": "ow_pack", "op": "ow_pack"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


func _pack_row(row: Dictionary) -> Dictionary:
	var at: Vector3 = row["at"]
	return {
		"id": row["id"],
		"uid": row.get("uid", ""),
		"mates": row.get("mates", []),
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
		"uid": String(raw.get("uid", "")),
		"mates": raw.get("mates", []) if raw.get("mates") is Array else [],
		"owner": String(raw.get("owner", "")),
		"peer": int(raw.get("peer", 0)),
		"clan": String(raw.get("clan", "")),
		"died": int(raw.get("died", 0)),
		"at": at,
		"kit": raw.get("kit", {}) if raw.get("kit") is Dictionary else {},
		"notice": bool(raw.get("notice", false)),
	}
