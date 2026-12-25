extends Node3D
## Gun racks, clan flags, trophy plaques and milestone trims for every clan base.
##
## clan_bases.gd owns this and passes on the key. Mounted weapons, rack kinds and flag choices
## are kept with the clan base save. Milestone unlocks live in their own cosmetics file so the
## skin gallery can read them in the lobby as well as in the yard.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const RackLook := preload("res://scripts/world_gen/clan_base_props/rack_mesh.gd")
const FlagLook := preload("res://scripts/world_gen/clan_base_props/flag_mesh.gd")
const TrophyLook := preload("res://scripts/world_gen/clan_base_props/trophy_mesh.gd")
const FlagHud := preload("res://scripts/world_gen/clan_base_props/flag_hud.gd")
const Cosmetics := preload("res://scripts/world_gen/clan_base_props/milestone_cosmetics.gd")
const Look := preload("res://scripts/world_gen/clan_base_mesh.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")
const Phase := preload("res://scripts/world_gen/bunker_vaults/bunker_rules.gd").Phase

## In the yard's own space. The rack and plaques sit on the right wall of the house; the tall
## flagpole stands in the front yard, clear of the dock, the pad and the old banner.
const RACK := Vector3(4.15, Sites.FLOOR, -4.05)
const KIT := Vector3(4.15, Sites.FLOOR, -2.55)
const TROPHY := Vector3(4.15, Sites.FLOOR, -1.35)
const FLAG := Vector3(2.35, 0.0, 8.55)
const WALL_A := Vector3(-3.4, Sites.FLOOR, -0.42)
const WALL_B := Vector3(3.4, Sites.FLOOR, -0.42)
const REACH := 1.9
const SLOT_REACH := 1.15
const SCAN_EVERY := 0.25

var clan: Node3D
var prompt: LootHud
var hud: FlagHud
## One for each base: {rack, kit, trophy, flag, walls, kind, slots, emblem, primary, secondary, shown}
var rows: Array[Dictionary] = []

var _player: CharacterBody3D
var _seconds := 0.0
var _scan_wait := 0.0
var _took := false
var _trim_on: Node3D


func setup(bases: Node3D, player: CharacterBody3D) -> void:
	name = "BaseDressing"
	clan = bases
	_player = player


func _ready() -> void:
	prompt = LootHud.new()
	prompt.name = "DressingPrompt"
	add_child(prompt)
	hud = FlagHud.new()
	hud.setup(_player)
	hud.confirmed.connect(_on_flag)
	add_child(hud)
	Cosmetics.load_saved()
	for i in clan.bases.size():
		rows.append(_raise(i))
	restore()
	refresh_all()


func ui_open() -> bool:
	return hud != null and hud.is_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


func tick(free: bool, key: String, pressed: bool) -> void:
	if _took:
		_took = false
		pressed = false
	if hud.is_open():
		prompt.offer("", "")
		if pressed:
			hud.close()
			_took = true
		return
	if not free:
		prompt.offer("", "")
		return
	var hit := _nearest()
	var what: StringName = hit[0]
	var i: int = hit[1]
	var slot: int = hit[2]
	if what == &"":
		prompt.offer("", "")
		return
	if not clan.claimed(i):
		prompt.offer(key, "Claim the base at the terminal first")
		return
	if not clan.is_mine(i) and what != &"trophy":
		prompt.offer(key, "Held by [%s]" % clan.bases[i]["tag"], Look.TINTS[clan.bases[i]["tint"]])
		return
	match what:
		&"kit":
			_offer_kit(i, key, pressed)
		&"rack":
			_offer_rack(i, slot, key, pressed)
		&"flag":
			prompt.offer(key, "Customize Clan Flag")
			if pressed:
				var row: Dictionary = rows[i]
				hud.open_for(i, clan.bases[i]["name"], String(row["emblem"]), int(row["primary"]), int(row["secondary"]))
				prompt.offer("", "")
				_took = true
		&"trophy":
			_offer_trophy(key, pressed)
		_:
			prompt.offer("", "")


func present(delta: float) -> void:
	_seconds += delta
	_scan_wait -= delta
	if _scan_wait <= 0.0:
		_scan_wait = SCAN_EVERY
		_scan_milestones()
	_wear_trim()
	var here := clan.to_local(_player.global_position)
	for i in rows.size():
		if here.distance_to(clan.bases[i]["at"]) > 220.0:
			continue
		if clan.claimed(i):
			FlagLook.wave(rows[i]["flag"], _seconds + i * 1.7)
			for wall: Node3D in rows[i]["walls"]:
				FlagLook.wave(wall, _seconds + i * 1.3 + 0.4)


func flag_of(i: int) -> Dictionary:
	if i < 0 or i >= rows.size():
		return {"emblem": "shield", "primary": Look.TINTS[0], "secondary": FlagLook.COLORS[2], "primary_i": 0, "secondary_i": 2}
	var row: Dictionary = rows[i]
	if clan.claimed(i) and row.get("custom") != true:
		row["primary"] = clampi(int(clan.bases[i]["tint"]), 0, Look.TINTS.size() - 1)
	return {
		"emblem": row["emblem"],
		"primary": FlagLook.COLORS[int(row["primary"])],
		"secondary": FlagLook.COLORS[int(row["secondary"])],
		"primary_i": int(row["primary"]),
		"secondary_i": int(row["secondary"]),
	}


func pack() -> Dictionary:
	var held := {}
	for i in rows.size():
		if not clan.is_mine(i):
			continue
		var row: Dictionary = rows[i]
		held[String(clan.bases[i]["id"])] = {
			"kind": row["kind"],
			"slots": row["slots"],
			"emblem": row["emblem"],
			"primary": row["primary"],
			"secondary": row["secondary"],
			"custom": row.get("custom", false),
		}
	return held


func unpack(held: Variant) -> void:
	if held is not Dictionary:
		refresh_all()
		return
	for i in rows.size():
		var saved: Variant = held.get(String(clan.bases[i]["id"]))
		if saved is not Dictionary:
			continue
		var row: Dictionary = rows[i]
		var kind := String(saved.get("kind", "wood_floor"))
		row["kind"] = kind if RackLook.known(kind) else "wood_floor"
		row["slots"] = _clean_slots(saved.get("slots", []))
		var emblem := String(saved.get("emblem", "shield"))
		row["emblem"] = emblem if FlagLook.emblem_ok(emblem) else "shield"
		row["primary"] = clampi(int(saved.get("primary", clan.bases[i]["tint"])), 0, FlagLook.COLORS.size() - 1)
		row["secondary"] = clampi(int(saved.get("secondary", 2)), 0, FlagLook.COLORS.size() - 1)
		row["custom"] = saved.get("custom") == true
	refresh_all()


func restore() -> void:
	unpack(_read().get(_key(), {}))


func keep() -> void:
	if clan:
		clan.save_claims()


func refresh_all() -> void:
	for i in rows.size():
		refresh(i)


func refresh(i: int) -> void:
	if i < 0 or i >= rows.size():
		return
	var row: Dictionary = rows[i]
	_rebuild_rack(i)
	_paint_flag(i)
	_paint_trophies(i)
	row["shown"] = true


func clear(i: int) -> void:
	if i < 0 or i >= rows.size():
		return
	rows[i]["kind"] = "wood_floor"
	rows[i]["slots"] = ["", "", "", ""]
	rows[i]["emblem"] = "shield"
	rows[i]["primary"] = 0
	rows[i]["secondary"] = 2
	rows[i]["custom"] = false
	refresh(i)


func wipe() -> void:
	for i in rows.size():
		clear(i)
	Cosmetics.reset_for_qa()


func mount(i: int, slot: int, kind: String) -> bool:
	if not _can_use(i) or slot < 0 or slot >= RackLook.SLOTS:
		return false
	kind = Weapons.resolve(kind)
	if kind == "" or kind not in Weapons.ORDER:
		return false
	var slots: Array = rows[i]["slots"]
	if String(slots[slot]) != "":
		return false
	slots[slot] = kind
	rows[i]["slots"] = slots
	_rebuild_rack(i)
	keep()
	clan.save_claims()
	return true


func unmount(i: int, slot: int) -> String:
	if not _can_use(i) or slot < 0 or slot >= RackLook.SLOTS:
		return ""
	var slots: Array = rows[i]["slots"]
	var kind := String(slots[slot])
	if kind == "":
		return ""
	slots[slot] = ""
	rows[i]["slots"] = slots
	_rebuild_rack(i)
	keep()
	clan.save_claims()
	return kind


func set_kind(i: int, kind: String, pay := true) -> bool:
	if not _can_use(i) or not RackLook.known(kind):
		return false
	var cost := RackLook.cost_of(kind)
	if pay and cost > 0 and not _spend(cost):
		return false
	rows[i]["kind"] = kind
	_rebuild_rack(i)
	keep()
	clan.save_claims()
	return true


func set_flag(i: int, emblem: String, primary: int, secondary: int) -> bool:
	if not _can_use(i):
		return false
	rows[i]["emblem"] = emblem if FlagLook.emblem_ok(emblem) else "shield"
	rows[i]["primary"] = clampi(primary, 0, FlagLook.COLORS.size() - 1)
	rows[i]["secondary"] = clampi(secondary, 0, FlagLook.COLORS.size() - 1)
	rows[i]["custom"] = true
	if int(rows[i]["primary"]) < Look.TINTS.size():
		clan.bases[i]["tint"] = int(rows[i]["primary"])
		if clan.is_mine(i):
			clan.bases[i]["mine"]["tint"] = int(rows[i]["primary"])
	_paint_flag(i)
	clan._settle(i)
	keep()
	clan.save_claims()
	return true


func note_milestone(id: String, announce := true) -> bool:
	if not Cosmetics.unlock(id):
		_paint_all_trophies()
		return false
	_paint_all_trophies()
	if announce and clan and clan.hud:
		var row := Cosmetics.row_of(id)
		clan.hud.announce(String(row.get("label", id)).to_upper(), "A trophy plaque and a gallery trim are yours.", "gold")
	return true


func mounted_model(i: int, slot: int) -> Node3D:
	if i < 0 or i >= rows.size():
		return null
	var rack: Node3D = rows[i]["rack"]
	if rack == null:
		return null
	var peg := rack.get_node_or_null("Slot%d" % slot) as Node3D
	if peg == null:
		return null
	return peg.get_node_or_null(^"Weapon") as Node3D


func plaque_up(id: String) -> bool:
	if rows.is_empty():
		return false
	var rail: Node3D = rows[0]["trophy"]
	var plaque := rail.get_node_or_null("Plaque_" + id) as Node3D
	return plaque != null and plaque.visible and Cosmetics.is_unlocked(id)


func _raise(i: int) -> Dictionary:
	var yard: Node3D = (clan.bases[i]["root"] as Node3D).get_node(^"Yard")
	var kit := RackLook.kit_crate()
	kit.position = KIT
	kit.rotation.y = -PI * 0.5
	yard.add_child(kit)
	var trophy := TrophyLook.rail()
	trophy.position = TROPHY
	trophy.rotation.y = -PI * 0.5
	yard.add_child(trophy)
	var flag := FlagLook.flagpole()
	flag.position = FLAG
	flag.add_to_group(&"clan_flagpole")
	yard.add_child(flag)
	var walls: Array[Node3D] = []
	for spot: Vector3 in [WALL_A, WALL_B]:
		var banner := FlagLook.wall_banner()
		banner.position = spot
		yard.add_child(banner)
		walls.append(banner)
	return {
		"rack": null, "kit": kit, "trophy": trophy, "flag": flag, "walls": walls,
		"kind": "wood_floor", "slots": ["", "", "", ""],
		"emblem": "shield", "primary": 0, "secondary": 2, "custom": false, "shown": false,
	}


func _rebuild_rack(i: int) -> void:
	var row: Dictionary = rows[i]
	var yard: Node3D = (clan.bases[i]["root"] as Node3D).get_node(^"Yard")
	if row["rack"] and is_instance_valid(row["rack"]):
		(row["rack"] as Node3D).queue_free()
	var kind := String(row["kind"])
	var rack := RackLook.rack(kind)
	rack.position = RACK
	rack.rotation.y = -PI * 0.5
	if RackLook.wall(kind):
		rack.position.x = 4.72
	yard.add_child(rack)
	row["rack"] = rack
	var slots: Array = row["slots"]
	for s in RackLook.SLOTS:
		var gun := String(slots[s]) if s < slots.size() else ""
		if gun == "":
			continue
		_hang(rack, s, gun, kind)


func _hang(rack: Node3D, slot: int, kind: String, rack_kind: String) -> void:
	var peg := rack.get_node("Slot%d" % slot) as Node3D
	var shown := Node3D.new()
	shown.name = "Weapon"
	shown.set_script(Rifle)
	peg.add_child(shown)
	shown.use_saved_build = true
	shown.show_kind(kind)
	for part in shown.find_children("*", "Node3D", true, false):
		if part.name == &"Laser" or part.name == &"Flashlight":
			part.free()
	shown.scale = Vector3.ONE * (0.72 if Weapons.is_melee(kind) else 0.62)
	shown.rotation.y = PI * 0.5
	if Weapons.is_melee(kind):
		shown.rotation.z = PI * 0.5
	shown.position = Vector3(0.02, 0.04, 0.08)
	if RackLook.wall(rack_kind):
		shown.position.z = 0.1


func _paint_flag(i: int) -> void:
	var row: Dictionary = rows[i]
	var held: bool = clan.claimed(i)
	var tag := String(clan.bases[i]["tag"])
	if held and row.get("custom") != true:
		row["primary"] = clampi(int(clan.bases[i]["tint"]), 0, Look.TINTS.size() - 1)
	var primary: Color = FlagLook.COLORS[int(row["primary"])]
	var secondary: Color = FlagLook.COLORS[int(row["secondary"])]
	var emblem := String(row["emblem"])
	FlagLook.dress(row["flag"], tag, primary, secondary, emblem)
	FlagLook.hoist(row["flag"], held)
	for wall: Node3D in row["walls"]:
		FlagLook.dress(wall, tag, primary, secondary, emblem)
		FlagLook.hoist(wall, held)
	var banner: Node3D = clan.bases[i]["banner"]
	if held:
		Look.dress_banner(banner, tag, primary, emblem, secondary)


func _paint_trophies(i: int) -> void:
	var rail: Node3D = rows[i]["trophy"]
	for child in rail.get_children():
		if String(child.name).begins_with("Plaque_"):
			child.queue_free()
	var n := Cosmetics.MILESTONES.size()
	for k in n:
		var mile: Dictionary = Cosmetics.MILESTONES[k]
		var plaque := TrophyLook.plaque(String(mile["id"]), String(mile["label"]), Cosmetics.is_unlocked(String(mile["id"])))
		plaque.position = Vector3(-0.8 + float(k) * 0.4, 1.35, 0.1)
		plaque.visible = clan.claimed(i)
		rail.add_child(plaque)


func _paint_all_trophies() -> void:
	for i in rows.size():
		_paint_trophies(i)


func _offer_kit(i: int, key: String, pressed: bool) -> void:
	var kind := String(rows[i]["kind"])
	var nxt := RackLook.next_kind(kind)
	var cost := RackLook.cost_of(nxt)
	var words := "Build %s" % RackLook.label_of(nxt) if cost == 0 else "Build %s  ·  %d Scrap" % [RackLook.label_of(nxt), cost]
	prompt.offer(key, words)
	if pressed:
		if set_kind(i, nxt):
			prompt.toast(RackLook.label_of(nxt), Look.GREEN)
		else:
			prompt.toast("Need %d Scrap" % cost, Look.AMBER)
		prompt.offer("", "")


func _offer_rack(i: int, slot: int, key: String, pressed: bool) -> void:
	var slots: Array = rows[i]["slots"]
	var hung := String(slots[slot]) if slot >= 0 and slot < slots.size() else ""
	if hung != "":
		prompt.offer(key, "Take %s from the rack" % String(Weapons.spec(hung).get("label", hung)))
		if pressed:
			_pull(i, slot)
		return
	var held := String(_player.weapon)
	if held == "":
		prompt.offer(key, "Empty rack slot")
		return
	prompt.offer(key, "Mount %s on the rack" % String(Weapons.spec(held).get("label", held)))
	if pressed:
		_place(i, slot, held)


func _place(i: int, slot: int, kind: String) -> void:
	if not mount(i, slot, kind):
		return
	if _player.has_method("drop_weapon"):
		_player.drop_weapon(kind)
	prompt.toast("Mounted %s" % String(Weapons.spec(kind).get("label", kind)), Look.GREEN)
	prompt.offer("", "")


func _pull(i: int, slot: int) -> void:
	var kind := unmount(i, slot)
	if kind == "":
		return
	if _player.has_method("take_weapon"):
		_player.take_weapon(kind)
	prompt.toast("Took %s" % String(Weapons.spec(kind).get("label", kind)), Look.GREEN)
	prompt.offer("", "")


func _offer_trophy(key: String, pressed: bool) -> void:
	var n := Cosmetics.unlocked_count()
	prompt.offer(key, "Trophy plaques  ·  %d / %d" % [n, Cosmetics.MILESTONES.size()])
	if pressed:
		var trim := Cosmetics.equipped()
		if trim == "":
			for row in Cosmetics.MILESTONES:
				if Cosmetics.trim_unlocked(String(row["trim"])):
					Cosmetics.wear(String(row["trim"]))
					prompt.toast("Wearing %s" % String(row["label"]), Look.GREEN)
					break
		prompt.offer("", "")


func _on_flag(i: int, emblem: String, primary: int, secondary: int) -> void:
	set_flag(i, emblem, primary, secondary)


func _nearest() -> Array:
	var spot := clan.to_local(_player.global_position)
	var i: int = clan.base_at(spot)
	if i < 0:
		return [&"", -1, -1]
	var here: Vector3 = (clan.bases[i]["frame"] as Transform3D).affine_inverse() * spot
	var best := &""
	var gap := REACH
	var slot := -1
	for pair: Array in [[&"kit", KIT], [&"flag", FLAG], [&"trophy", TROPHY], [&"rack", RACK]]:
		var at: Vector3 = pair[1]
		var far := Vector2(here.x - at.x, here.z - at.z).length()
		if far < gap and absf(here.y - at.y) < 1.8:
			gap = far
			best = pair[0]
	if best == &"rack":
		slot = _nearest_slot(i, here)
	return [best, i, slot]


func _nearest_slot(i: int, here: Vector3) -> int:
	var kind := String(rows[i]["kind"])
	var origin := RACK
	if RackLook.wall(kind):
		origin.x = 4.72
	var best := 0
	var gap := 99.0
	for s in RackLook.SLOTS:
		var local := RackLook.slot_at(kind, s)
		var at := origin + Vector3(-local.z, local.y, local.x)  # rack yaw -90 deg
		var far := Vector2(here.x - at.x, here.z - at.z).length()
		if far < gap:
			gap = far
			best = s
	return best


func _can_use(i: int) -> bool:
	return i >= 0 and i < rows.size() and clan.is_mine(i)


func _clean_slots(raw: Variant) -> Array:
	var slots: Array = ["", "", "", ""]
	if raw is Array:
		for s in mini(RackLook.SLOTS, raw.size()):
			var kind := Weapons.resolve(String(raw[s]))
			slots[s] = kind if kind in Weapons.ORDER and kind != "" else ""
	return slots


func _key() -> String:
	return clan.stash._slot_key().replace("stash:", "dress:")


func _read() -> Dictionary:
	return clan.stash._read_file()


func _spend(amount: int) -> bool:
	var world: Node = clan.get_parent()
	var trade: Variant = world.get("trading") if world else null
	if trade == null or not trade.has_method("spend_scrap"):
		return false
	return trade.spend_scrap(amount)


func scrap() -> int:
	var world: Node = clan.get_parent()
	var trade: Variant = world.get("trading") if world else null
	return int(trade.scrap) if trade != null else 0


## The plaques are painted when they are won, not every time this looks.
func _earn(id: String) -> void:
	if not Cosmetics.is_unlocked(id):
		note_milestone(id, false)


func _scan_milestones() -> void:
	if Career.dawns_held >= 1:
		_earn("night_siege")
	if Career.zombie_kills >= 50:
		_earn("zombies_50")
	var world: Node = clan.get_parent() if clan else null
	if world == null:
		return
	if int(world.get("_drops_claimed")) >= 1:
		_earn("supply_drop")
	else:
		var drops: Node = world.get_node_or_null(^"SupplyDrops")
		if drops:
			var crate: Variant = drops.get("drop")
			if crate != null and crate.get("opened") == true:
				_earn("supply_drop")
	var bunkers: Variant = world.get("bunkers")
	if bunkers != null and bunkers.get("rules") != null:
		for row: Dictionary in bunkers.rules.rows:
			var phase := int(row.get("phase", 0))
			if phase == Phase.OPEN or phase == Phase.COOLDOWN:
				_earn("bunker_breach")
				break
	var raids: Node = world.get_node_or_null(^"CoopRaids")
	if raids:
		if int(raids.get("completed")) >= 1:
			_earn("coop_raid")
		else:
			var taken: Variant = raids.get("claimed")
			if taken is Dictionary:
				for value: Variant in taken.values():
					if value == true:
						_earn("coop_raid")
						break


func _wear_trim() -> void:
	if _player == null or _player.humanoid == null:
		return
	var trim := Cosmetics.equipped()
	var body: Node3D = _player.humanoid
	var had := body.get_node_or_null(^"MilestoneTrim") as Node3D
	if trim == "":
		if had:
			had.queue_free()
		_trim_on = null
		return
	if had and String(had.get_meta("trim", "")) == trim:
		return
	if had:
		had.queue_free()
	var badge := TrophyLook.badge_mesh(Cosmetics.tint_of(trim))
	badge.set_meta("trim", trim)
	badge.position = Vector3(0.16, 1.28, 0.12)
	body.add_child(badge)
	_trim_on = badge
