extends Node3D
## Town Plaza Trading Post and wooden Bounties Board.
##
## Scrap is earned from loot, wrecks, infected, extractions and claimed bounties, then spent
## at the counter on field supplies. Three rotating bounties stay posted until they are claimed.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Save := preload("res://scripts/world_gen/trading_save.gd")
const Hud := preload("res://scripts/world_gen/trading_hud.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const REACH := 2.7
const TRADE_AT := Vector2(-25.6, 3.2)
const BOARD_AT := Vector2(-25.6, 0.1)
const TRADE_YAW := 90.0
const BOARD_YAW := 90.0
const ACTIVE := 3
const GLOW := 2.2

const WOOD := Color("8A5A32")
const WOOD_DARK := Color("5A3A20")
const WOOD_LIGHT := Color("C4925A")
const IRON := Color("4A5158")
const CANVAS := Color("C4B48A")
const LAMP := Color("FFB45A")
const INK := Color("FFF4D6")

const GOODS: Array[Dictionary] = [
	{"id": "fuel_can", "label": "Jerry Can", "price": 18},
	{"id": "repair_kit", "label": "Repair Kit", "price": 22},
	{"id": "road_flare", "label": "Road Flares", "price": 12},
	{"id": "barricade", "label": "Barricade Kit", "price": 16},
	{"id": "medkit", "label": "Medkit", "price": 14},
	{"id": "ammo", "label": "Ammo Pack", "price": 10},
	{"id": "crate_rare", "label": "Rare Weapon Supply Crate", "price": 55},
	{"id": "crate_epic", "label": "Epic Weapon Supply Crate", "price": 95},
]

const CATALOG: Array[Dictionary] = [
	{"id": "armored", "title": "Eliminate 5 Armored Infected", "need": 5, "scrap": 40, "xp": 80},
	{"id": "night_extract", "title": "Complete a Night POI Extraction", "need": 1, "scrap": 50, "xp": 120},
	{"id": "generator", "title": "Power Up a POI Generator", "need": 1, "scrap": 30, "xp": 70},
	{"id": "loot", "title": "Loot 4 Containers or Junk Wrecks", "need": 4, "scrap": 25, "xp": 60},
	{"id": "night_hold", "title": "Survive 2 Minutes at Night", "need": 120, "scrap": 35, "xp": 90},
]

const GUNS: Array[String] = ["m4", "ak", "scar", "mpx", "mossberg", "glock"]

var world: Node
var zone: Node3D
var player: CharacterBody3D
var hud: Hud
var prompt: LootHud
var scrap := 0
var bounties: Array[Dictionary] = []
var owner_name := ""
var last_buy := ""
var last_claim := ""

var _trade: Node3D
var _board: Node3D
var _lamp: OmniLight3D
var _seen_crates: Dictionary = {}
var _seen_wrecks: Dictionary = {}
var _seen_boxes: Dictionary = {}
var _seen_gens: Dictionary = {}
var _extracts := 0
var _night_left := 0.0
var _rotate := 0
var _save_wait := 8.0
var _took := false
var _shown := true
var _dice := RandomNumberGenerator.new()


func setup(host: Node, live_zone: Node3D, who: CharacterBody3D, with_view := true) -> void:
	name = "TradingPost"
	world = host
	zone = live_zone
	player = who
	_shown = with_view


func boot_rules() -> void:
	name = "TradingPost"
	_shown = false
	_fill_bounties()


func _ready() -> void:
	_dice.randomize()
	if zone:
		global_transform = zone.global_transform
	prompt = LootHud.new()
	prompt.name = "TradePrompt"
	add_child(prompt)
	hud = Hud.new()
	hud.keeper = self
	add_child(hud)
	if _shown and zone:
		_trade = _raise_counter()
		_board = _raise_board()
	if bounties.is_empty():
		_fill_bounties()
	restore()
	_refresh_hud()


func _exit_tree() -> void:
	save()


func trade_at() -> Vector3:
	return Places.stand([&"main_street", TRADE_AT.x, TRADE_AT.y])


func board_at() -> Vector3:
	return Places.stand([&"main_street", BOARD_AT.x, BOARD_AT.y])


func map_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var a := trade_at()
	var b := board_at()
	spots.append(Vector2(a.x, a.z))
	spots.append(Vector2(b.x, b.z))
	return spots


func map_spot() -> Vector2:
	var at := trade_at()
	return Vector2(at.x, at.z)


func grounded() -> bool:
	if _trade == null or _board == null:
		return false
	return absf(_trade.position.y - trade_at().y) < 0.08 and absf(_board.position.y - board_at().y) < 0.08


func lamp_energy() -> float:
	return GLOW


func ui_open() -> bool:
	return hud != null and hud.ui_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


func close_ui() -> void:
	if hud:
		hud.close()
	_took = true


func tick_world(delta: float) -> void:
	_watch_loot()
	_watch_extract()
	_watch_gens()
	_watch_night(delta)
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = 8.0
		save()
	_refresh_hud()


func tick(free: bool, key: String, pressed: bool) -> void:
	if _took:
		_took = false
		pressed = false
	if ui_open():
		prompt.offer("", "")
		if pressed:
			close_ui()
		return
	if not free or player == null or zone == null:
		prompt.offer("", "")
		return
	var here: Vector3 = zone.to_local(player.global_position)
	var trade_gap := _flat(here, trade_at())
	var board_gap := _flat(here, board_at())
	if trade_gap <= REACH and trade_gap <= board_gap:
		prompt.offer(key, "Trade at the Trading Post")
		if pressed:
			hud.open_shop(player, scrap, GOODS)
			_took = true
		return
	if board_gap <= REACH:
		prompt.offer(key, "Read the Bounties Board")
		if pressed:
			hud.open_board(player, board_rows())
			_took = true
		return
	prompt.offer("", "")


func earn(amount: int, why := "") -> int:
	if amount <= 0:
		return scrap
	scrap += amount
	if prompt and why != "":
		prompt.toast("+%d Scrap  %s" % [amount, why], Color("F7B317"))
	save()
	_refresh_hud()
	return scrap


func spend(amount: int) -> bool:
	if amount <= 0 or scrap < amount:
		return false
	scrap -= amount
	save()
	_refresh_hud()
	return true


func note_kill(variant: int, night: bool) -> void:
	var pay := 2
	if variant == Variants.ARMORED or variant == Variants.HOWLER:
		pay += 3
	if night:
		pay += 2
	earn(pay, "Infected")
	if variant == Variants.ARMORED:
		_advance("armored", 1)


func note_loot() -> void:
	earn(4, "Loot")
	_advance("loot", 1)


func note_extract(night: bool) -> void:
	earn(25, "Extraction")
	if night:
		_advance("night_extract", 1)


func note_generator() -> void:
	_advance("generator", 1)


func note_night(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_advance("night_hold", maxi(1, int(round(seconds))))


func buy(id: String) -> bool:
	var good := _good(id)
	if good.is_empty() or player == null:
		return false
	if scrap < int(good["price"]):
		_deny("Not enough Scrap")
		return false
	if not _deliver(id):
		_deny("Pack is full")
		return false
	if not spend(int(good["price"])):
		return false
	last_buy = id
	if player.get("_audio"):
		player._audio.play_cue("buy")
	WorldSfx.play_pickup(player.global_position)
	if hud:
		hud.note("Bought %s" % String(good["label"]))
		hud.refresh_shop(scrap, GOODS)
	return true


func claim(slot: int) -> bool:
	if slot < 0 or slot >= bounties.size():
		return false
	var row: Dictionary = bounties[slot]
	if not bool(row.get("done", false)) or bool(row.get("claimed", false)):
		_deny("Bounty is not ready")
		return false
	row["claimed"] = true
	earn(int(row["scrap"]), "Bounty")
	if Career:
		Career.note_bounty(int(row["xp"]))
	last_claim = String(row["id"])
	_rotate_slot(slot)
	if player and player.get("_audio"):
		player._audio.play_cue("extract")
	if hud:
		hud.announce("BOUNTY CLAIMED", "%s   +%d Scrap   +%d XP" % [String(row["title"]), int(row["scrap"]), int(row["xp"])])
		hud.refresh_board(board_rows())
	save()
	_refresh_hud()
	return true


func board_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row: Dictionary in bounties:
		rows.append({
			"id": row["id"],
			"title": row["title"],
			"line": _line(row),
			"done": bool(row["done"]),
			"scrap": row["scrap"],
			"xp": row["xp"],
			"progress": row["progress"],
			"need": row["need"],
		})
	return rows


func progress_of(id: String) -> int:
	for row: Dictionary in bounties:
		if String(row["id"]) == id:
			return int(row["progress"])
	return 0


func has_bounty(id: String) -> bool:
	for row: Dictionary in bounties:
		if String(row["id"]) == id:
			return true
	return false


func force_bounties(ids: Array) -> void:
	bounties.clear()
	for id: Variant in ids:
		var spec := _spec(String(id))
		if not spec.is_empty():
			bounties.append(_fresh(spec))
	_refresh_hud()


func pack_state() -> Dictionary:
	var rows: Array = []
	for row: Dictionary in bounties:
		rows.append({"id": row["id"], "progress": row["progress"], "done": row["done"]})
	return {"scrap": scrap, "bounties": rows, "rotate": _rotate}


func load_state(data: Dictionary) -> void:
	scrap = maxi(0, int(data.get("scrap", 0)))
	_rotate = maxi(0, int(data.get("rotate", 0)))
	var rows: Variant = data.get("bounties", [])
	if rows is Array and rows.size() == ACTIVE:
		bounties.clear()
		for raw: Variant in rows:
			if raw is not Dictionary:
				continue
			var spec := _spec(String(raw.get("id", "")))
			if spec.is_empty():
				continue
			var row := _fresh(spec)
			row["progress"] = clampi(int(raw.get("progress", 0)), 0, int(spec["need"]))
			row["done"] = bool(raw.get("done", false)) or int(row["progress"]) >= int(spec["need"])
			bounties.append(row)
	if bounties.size() != ACTIVE:
		_fill_bounties()
	_refresh_hud()


func restore() -> void:
	var data := Save.read(_owner())
	if not data.is_empty():
		load_state(data)


func save() -> bool:
	return Save.write(_owner(), pack_state())


func _owner() -> String:
	return Save.owner_key(owner_name)


func _fill_bounties() -> void:
	bounties.clear()
	for i in ACTIVE:
		bounties.append(_fresh(CATALOG[i]))
	_rotate = ACTIVE


func _fresh(spec: Dictionary) -> Dictionary:
	return {
		"id": spec["id"],
		"title": spec["title"],
		"need": spec["need"],
		"scrap": spec["scrap"],
		"xp": spec["xp"],
		"progress": 0,
		"done": false,
		"claimed": false,
	}


func _spec(id: String) -> Dictionary:
	for spec: Dictionary in CATALOG:
		if String(spec["id"]) == id:
			return spec
	return {}


func _good(id: String) -> Dictionary:
	for good: Dictionary in GOODS:
		if String(good["id"]) == id:
			return good
	return {}


func _advance(id: String, amount: int) -> void:
	for row: Dictionary in bounties:
		if String(row["id"]) != id or bool(row["done"]):
			continue
		row["progress"] = mini(int(row["need"]), int(row["progress"]) + amount)
		if int(row["progress"]) >= int(row["need"]):
			row["done"] = true
			_complete(row)
	save()
	_refresh_hud()


func _complete(row: Dictionary) -> void:
	if hud:
		hud.announce("BOUNTY COMPLETE", "%s   Claim it at the plaza board" % String(row["title"]))
	if player and player.get("_audio"):
		player._audio.play_cue("extract")


func _rotate_slot(slot: int) -> void:
	var used: Dictionary = {}
	for row: Dictionary in bounties:
		used[String(row["id"])] = true
	var pick := {}
	for step in CATALOG.size():
		var spec: Dictionary = CATALOG[(_rotate + step) % CATALOG.size()]
		if not used.has(String(spec["id"])):
			pick = spec
			_rotate = (_rotate + step + 1) % CATALOG.size()
			break
	if pick.is_empty():
		pick = CATALOG[_rotate % CATALOG.size()]
		_rotate = (_rotate + 1) % CATALOG.size()
	bounties[slot] = _fresh(pick)


func _line(row: Dictionary) -> String:
	var have := int(row["progress"])
	var need := int(row["need"])
	if String(row["id"]) == "night_hold":
		return "%s  %d/%d s" % [String(row["title"]), have, need]
	return "%s  %d/%d" % [String(row["title"]), have, need]


func _deliver(id: String) -> bool:
	var pack = _pack()
	if pack == null:
		return _deliver_direct(id)
	match id:
		"fuel_can", "repair_kit", "road_flare", "barricade", "medkit":
			return pack.add(id) > 0
		"ammo":
			var kind := _ammo_kind()
			var mag := int(Weapons.spec(kind).get("mag", 30))
			return pack.put({"id": "ammo", "n": mag * 2, "weapon": kind}) > 0
		"crate_rare":
			return _give_gun(pack, Rarity.Tier.RARE)
		"crate_epic":
			return _give_gun(pack, Rarity.Tier.EPIC)
	return false


func _deliver_direct(id: String) -> bool:
	if player == null:
		return false
	match id:
		"ammo":
			player.add_ammo()
			return true
		"medkit":
			player.heal(35.0)
			return true
		"crate_rare":
			player.take_weapon(_pick_gun(), Rarity.Tier.RARE)
			return true
		"crate_epic":
			player.take_weapon(_pick_gun(), Rarity.Tier.EPIC)
			return true
	return false


func _give_gun(pack, tier: int) -> bool:
	var kind := _pick_gun()
	var gun: Dictionary = Weapons.spec(kind)
	return pack.put({
		"id": "weapon",
		"n": 1,
		"weapon": kind,
		"rarity": tier,
		"mag": int(gun.get("mag", 30)),
		"reserve": int(gun.get("reserve", 90)),
	}) > 0


func _pick_gun() -> String:
	return GUNS[_dice.randi() % GUNS.size()]


func _ammo_kind() -> String:
	if player and String(player.weapon) != "" and not Weapons.is_melee(String(player.weapon)):
		return String(player.weapon)
	return "m4"


func _pack():
	if world == null:
		return null
	var logistics: Variant = world.get("logistics")
	if logistics == null:
		return null
	return logistics.pack


func _watch_loot() -> void:
	if world == null:
		return
	var loot: Variant = world.get("loot")
	if loot:
		for crate in loot.crates:
			var id: int = (crate as Node).get_instance_id()
			if crate.is_open and not _seen_crates.has(id):
				_seen_crates[id] = true
				note_loot()
			elif not crate.is_open:
				_seen_crates.erase(id)
	var wrecks: Variant = world.get("wrecks")
	if wrecks:
		for wreck: Dictionary in wrecks.wrecks:
			var node: Node = wreck.get("node")
			if node == null:
				continue
			var id := node.get_instance_id()
			if bool(wreck.get("searched", false)) and not _seen_wrecks.has(id):
				_seen_wrecks[id] = true
				note_loot()
			elif not bool(wreck.get("searched", false)):
				_seen_wrecks.erase(id)
	var fake: Variant = world.get("no_fake")
	if fake:
		for box in fake.containers:
			var id: int = (box as Node).get_instance_id()
			if bool(box.looted) and not _seen_boxes.has(id):
				_seen_boxes[id] = true
				note_loot()


func _watch_extract() -> void:
	if world == null:
		return
	var lifts: Variant = world.get("extract_beacons")
	if lifts == null:
		return
	var done := int(lifts.completed)
	if done > _extracts:
		var night: bool = float(lifts.last_bonus.get("mult", 1.0)) > 1.0
		if zone and zone.get("atmosphere") and zone.atmosphere.has_method("is_night"):
			night = night or zone.atmosphere.is_night()
		for i in done - _extracts:
			note_extract(night)
		_extracts = done


func _watch_gens() -> void:
	if world == null:
		return
	var gens: Variant = world.get("poi_gens")
	if gens == null:
		return
	for i in gens.rows.size():
		if gens.powered(i) and not _seen_gens.has(i):
			_seen_gens[i] = true
			_advance("generator", 1)
		elif not gens.powered(i):
			_seen_gens.erase(i)


func _watch_night(delta: float) -> void:
	if player == null or zone == null or player.dying:
		return
	if zone.get("atmosphere") == null or not zone.atmosphere.has_method("is_night") or not zone.atmosphere.is_night():
		return
	_night_left += delta
	var whole := int(_night_left)
	if whole <= 0:
		return
	_night_left -= float(whole)
	_advance("night_hold", whole)


func _refresh_hud() -> void:
	if hud:
		hud.refresh_tracker(board_rows())
		if hud.ui_open():
			hud.refresh_shop(scrap, GOODS)
			hud.refresh_board(board_rows())


func _deny(why: String) -> void:
	if player and player.get("_audio"):
		player._audio.play_cue("deny")
	if hud:
		hud.note(why)


func _flat(here: Vector3, at: Vector3) -> float:
	return Vector2(here.x - at.x, here.z - at.z).length()


func _raise_counter() -> Node3D:
	var root := Node3D.new()
	root.name = "Counter"
	var at := trade_at()
	root.position = at
	root.rotation.y = deg_to_rad(TRADE_YAW)
	add_child(root)
	_box(root, Vector3(0, 0.52, 0), Vector3(2.4, 1.04, 0.92), WOOD)
	_box(root, Vector3(0, 1.08, 0), Vector3(2.55, 0.1, 1.02), WOOD_LIGHT)
	_box(root, Vector3(-0.7, 1.28, 0.1), Vector3(0.55, 0.28, 0.4), CANVAS)
	_box(root, Vector3(0.15, 1.26, -0.05), Vector3(0.42, 0.24, 0.32), IRON)
	_box(root, Vector3(0.85, 1.32, 0.08), Vector3(0.28, 0.36, 0.28), Color("8B2E24"))
	_box(root, Vector3(0, 1.85, -0.42), Vector3(0.12, 1.5, 0.12), WOOD_DARK)
	_box(root, Vector3(0, 2.55, -0.42), Vector3(1.7, 0.42, 0.08), WOOD)
	var sign := _sign("TRADING POST", Vector3(0, 2.55, -0.36))
	root.add_child(sign)
	_lamp = OmniLight3D.new()
	_lamp.light_color = LAMP
	_lamp.light_energy = 2.4
	_lamp.omni_range = 7.5
	_lamp.shadow_enabled = false
	_lamp.position = Vector3(0.95, 2.15, 0.15)
	root.add_child(_lamp)
	var bulb := _box(root, Vector3(0.95, 2.15, 0.15), Vector3(0.16, 0.2, 0.16), LAMP, true)
	bulb.name = "Lantern"
	_solid(root, Vector3(2.4, 1.15, 0.95), 0.58)
	return root


func _raise_board() -> Node3D:
	var root := Node3D.new()
	root.name = "BountiesBoard"
	var at := board_at()
	root.position = at
	root.rotation.y = deg_to_rad(BOARD_YAW)
	add_child(root)
	_box(root, Vector3(-0.7, 0.85, 0), Vector3(0.12, 1.7, 0.12), WOOD_DARK)
	_box(root, Vector3(0.7, 0.85, 0), Vector3(0.12, 1.7, 0.12), WOOD_DARK)
	_box(root, Vector3(0, 1.55, 0), Vector3(1.7, 1.15, 0.1), WOOD)
	_box(root, Vector3(0, 1.55, 0.06), Vector3(1.52, 0.98, 0.04), CANVAS)
	for i in 3:
		_box(root, Vector3(0, 1.82 - i * 0.28, 0.09), Vector3(1.28, 0.2, 0.02), Color("EFE4C8"))
	root.add_child(_sign("BOUNTIES", Vector3(0, 2.28, 0.08)))
	_solid(root, Vector3(1.7, 2.2, 0.28), 1.1)
	return root


func _box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = WorldGrade.hot(tint)
		skin.emission_energy_multiplier = GLOW
	piece.material_override = skin
	into.add_child(piece)
	return piece


func _sign(text: String, at: Vector3) -> Label3D:
	var sign := Label3D.new()
	sign.text = text
	sign.font_size = 42
	sign.pixel_size = 0.007
	sign.position = at
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = WorldGrade.hot(INK, 1.25)
	sign.outline_modulate = Color(0, 0, 0, 0.85)
	sign.outline_size = 8
	sign.visibility_range_end = 48.0
	return sign


func _solid(into: Node3D, size: Vector3, y: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position.y = y
	body.add_child(shape)
	into.add_child(body)
