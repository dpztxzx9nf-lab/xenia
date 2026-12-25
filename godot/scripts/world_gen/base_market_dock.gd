extends Node3D
## Outpost Market Dock and illuminated heli landing pad at every claimable clan base.
##
## Each yard starts with a loading crate. Scrap from surplus supplies buys a lit helipad, then a
## full survivor trade hub. While the base is claimed and the breaker is up, a supply payout
## gathers over real play time; a blackout pauses it. The pad lights can be switched, and when
## they burn they leave a light signature in WorldStimuli that night landings can follow.

const Save := preload("res://scripts/world_gen/base_market_save.gd")
const Hud := preload("res://scripts/world_gen/base_market_hud.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")

const REACH := 2.1
const TERMINAL := Vector3(-5.2, Sites.FLOOR, 3.2)
const DOCK := Vector3(-5.0, 0.0, 5.4)
const PAD := Vector3(6.8, 0.0, 4.6)
const PAD_RADIUS := 2.1
const BEACONS := 8
## Emission sits over 1.2 so AgX glow catches the perimeter lamps.
const BEACON_GLOW := 1.85
const BEACON_EMISSION := 1.45
const PAD_GLOW := 44.0
const PAY_EVERY := 20.0
const PAY := [0, 4, 8, 14]
const PAY_CAP := [0, 24, 48, 84]
const UPGRADE_COST := [0, 0, 36, 80]
const TIER_NAME := ["", "Loading Crate", "Lit Helipad", "Survivor Trade Hub"]
const STASH_PAY := {"ammo": 2, "armor": 5, "meds": 4}
const PACK_PAY := {
	"medkit": 8, "armor": 6, "ammo": 3, "fuel_can": 10, "repair_kit": 12, "road_flare": 6, "barricade": 8,
}

const WOOD := Color("8A5A32")
const WOOD_DARK := Color("5A3A20")
const WOOD_LIGHT := Color("C4925A")
const IRON := Color("4A5158")
const CANVAS := Color("C4B48A")
const CONCRETE := Color("6A7076")
const PAINT := Color("F4F0E6")
const GOLD := Color("F7B317")
const BEACON := Color("FFB03A")
const INK := Color("FFF4D6")

var clan: Node3D
var world: Node
var hud: Hud
var prompt: LootHud
var owner_name := ""
var rows: Array[Dictionary] = []
## Friend-held docks, so the keeper sees the same pad lights the owner switched on.
var _guest: Dictionary = {}

var _zone: Node3D
var _player: CharacterBody3D
var _open_i := -1
var _took := false
var _seconds := 0.0
var _save_wait := 8.0
var _shown := true


func setup(bases: Node3D, live_zone: Node3D, who: CharacterBody3D, host: Node = null, with_view := true) -> void:
	name = "BaseMarketDock"
	clan = bases
	_zone = live_zone
	_player = who
	world = host
	_shown = with_view


func boot_rules() -> void:
	name = "BaseMarketDock"
	_shown = false
	_fill_rows(5)


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	prompt = LootHud.new()
	prompt.name = "MarketPrompt"
	add_child(prompt)
	hud = Hud.new()
	hud.keeper = self
	hud.setup(_player)
	add_child(hud)
	if rows.is_empty():
		_fill_rows(clan.bases.size() if clan else 0)
	if _shown and clan:
		for i in clan.bases.size():
			_raise(i)
	restore()
	_refresh_all()


func _exit_tree() -> void:
	save()


func ui_open() -> bool:
	return hud != null and hud.ui_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


func close_ui() -> void:
	if hud:
		hud.close()
	_open_i = -1
	_took = true


func tick(free: bool, key: String, pressed: bool) -> void:
	if _took:
		_took = false
		pressed = false
	if ui_open():
		prompt.offer("", "")
		if pressed:
			close_ui()
		if hud:
			hud.refresh()
		return
	if not free or _player == null or clan == null:
		prompt.offer("", "")
		return
	var near := _nearest()
	var i: int = near
	if i < 0:
		prompt.offer("", "")
		return
	if not clan.claimed(i):
		prompt.offer(key, "Trade Terminal locked. Claim the base first")
		return
	if not clan.is_mine(i):
		prompt.offer(key, "Held by [%s]" % clan.bases[i]["tag"])
		return
	prompt.offer(key, "Base Trade Terminal")
	if pressed:
		_open_i = i
		hud.open_for(String(clan.bases[i]["name"]))
		_took = true
		prompt.offer("", "")


func present(delta: float) -> void:
	_seconds += delta
	_tick_payouts(delta)
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = 8.0
		save()
	if _shown:
		_pulse()
	if ui_open() and hud:
		hud.refresh()


func report() -> void:
	if clan == null:
		return
	for i in rows.size():
		if not _beacons_live(i):
			continue
		var lamp: Node3D = rows[i].get("root")
		if lamp == null:
			continue
		WorldStimuli.sound(WorldStimuli.Kind.GLOW, lamp.to_global(PAD + Vector3(0, 0.4, 0)), PAD_GLOW, lamp)


func blackout(i: int) -> void:
	if i < 0 or i >= rows.size():
		return
	var root: Node3D = rows[i].get("root")
	if root:
		WorldStimuli.silence(root)
	_dress(i)


func refresh(i: int) -> void:
	_dress(i)


func apply_guest(i: int, tier: int, beacons: bool) -> void:
	if i < 0 or i >= rows.size():
		return
	if clan and clan.is_mine(i):
		_guest.erase(i)
		_dress(i)
		return
	_guest[i] = {"tier": clampi(tier, 1, 3), "beacons": beacons and tier >= 2}
	_dress(i)


func wipe() -> void:
	_guest.clear()
	for i in rows.size():
		rows[i]["tier"] = 1
		rows[i]["payout"] = 0
		rows[i]["play"] = 0.0
		rows[i]["beacons"] = false
		_dress(i)
	if FileAccess.file_exists(Save.path) and Save.allowed():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	save()


func tier_of(i: int) -> int:
	return int(rows[i]["tier"]) if i >= 0 and i < rows.size() else 0


func shown_tier(i: int) -> int:
	if clan and not clan.is_mine(i) and _guest.has(i):
		return int(_guest[i]["tier"])
	return tier_of(i)


func shown_beacons(i: int) -> bool:
	if clan and not clan.is_mine(i) and _guest.has(i):
		return bool(_guest[i]["beacons"])
	return beacons_on(i)


func payout_of(i: int) -> int:
	return int(rows[i]["payout"]) if i >= 0 and i < rows.size() else 0


func play_of(i: int) -> float:
	return float(rows[i]["play"]) if i >= 0 and i < rows.size() else 0.0


func beacons_on(i: int) -> bool:
	return i >= 0 and i < rows.size() and bool(rows[i]["beacons"])


func beacon_energy(i: int) -> float:
	if i < 0 or i >= rows.size():
		return 0.0
	var lamps: Array = rows[i].get("lamps", [])
	if lamps.is_empty():
		return 0.0
	var mesh: MeshInstance3D = lamps[0]
	var skin := mesh.material_override as StandardMaterial3D
	if skin == null or not skin.emission_enabled:
		return 0.0
	return skin.emission_energy_multiplier


func pad_at(i: int) -> Vector3:
	if clan == null or i < 0 or i >= clan.bases.size():
		return Vector3.ZERO
	return clan.spot_of(i, PAD)


func terminal_at(i: int) -> Vector3:
	if clan == null or i < 0 or i >= clan.bases.size():
		return Vector3.ZERO
	return clan.spot_of(i, TERMINAL)


func status_line() -> String:
	if _open_i < 0:
		return ""
	var i := _open_i
	var power := "POWER ON" if clan and clan.powered(i) else "BLACKOUT"
	var lights := "BEACONS ON" if _beacons_live(i) else "BEACONS OFF"
	return "TIER %d  %s    %s    %s\nSCRAP  %d    PAYOUT  %d" % [
		tier_of(i), TIER_NAME[tier_of(i)], power, lights, _scrap(), payout_of(i),
	]


func note_line() -> String:
	if _open_i < 0:
		return ""
	var i := _open_i
	if not clan.powered(i):
		return "Blackout pauses the Outpost Supply Payout. Throw the breaker to start it again."
	if tier_of(i) < 3:
		return "Upgrade costs %d Scrap. Next: %s." % [UPGRADE_COST[tier_of(i) + 1], TIER_NAME[tier_of(i) + 1]]
	return "The trade hub is fully built. Collect the payout while the base stays powered."


## Seconds of powered play, including a check that does not wait in real time.
func advance_play(i: int, seconds: float) -> void:
	if seconds <= 0.0 or i < 0 or i >= rows.size():
		return
	_gather(i, seconds)
	save()


func sell_stash() -> bool:
	if not _ready_trade():
		return false
	var stash = clan.stash
	if stash == null:
		_deny("No Clan Stash here")
		return false
	var paid := 0
	for kind: String in STASH_PAY:
		var n := int(stash.supplies.get(kind, 0))
		if n <= 0:
			continue
		paid += n * int(STASH_PAY[kind])
		stash.supplies[kind] = 0
	if paid <= 0:
		_deny("No surplus stash supplies")
		return false
	stash.save_stash()
	_pay(paid, "Stash supplies")
	return true


func sell_pack() -> bool:
	if not _ready_trade():
		return false
	var pack = _pack()
	if pack == null:
		_deny("No field pack")
		return false
	var paid := 0
	var sold := 0
	for i in range(pack.slots.size() - 1, -1, -1):
		var slot: Dictionary = pack.slots[i]
		var id := String(slot.get("id", ""))
		if not PACK_PAY.has(id):
			continue
		var n := int(slot.get("n", 0))
		if n <= 0:
			continue
		paid += n * int(PACK_PAY[id])
		sold += n
		pack.take(i, n)
	if sold <= 0:
		_deny("No surplus pack supplies")
		return false
	_pay(paid, "Pack supplies")
	return true


func upgrade() -> bool:
	if not _ready_trade():
		return false
	var i := _open_i
	var next := tier_of(i) + 1
	if next > 3:
		_deny("The trade hub is already built")
		return false
	var cost: int = UPGRADE_COST[next]
	if _scrap() < cost:
		_deny("Need %d Scrap to upgrade" % cost)
		return false
	if not _spend(cost):
		_deny("Need %d Scrap to upgrade" % cost)
		return false
	rows[i]["tier"] = next
	if next >= 2:
		rows[i]["beacons"] = true
	_dress(i)
	save()
	_share()
	if prompt:
		prompt.toast("Dock upgraded  %s" % TIER_NAME[next], GOLD)
	if hud:
		hud.note("Upgraded to %s" % TIER_NAME[next])
		hud.refresh()
	return true


func claim_payout() -> bool:
	if not _ready_trade():
		return false
	var i := _open_i
	if not clan.powered(i):
		_deny("Blackout pauses the supply payout")
		return false
	var due := payout_of(i)
	if due <= 0:
		_deny("No supply payout waiting")
		return false
	rows[i]["payout"] = 0
	_pay(due, "Outpost Supply Payout")
	save()
	return true


func toggle_beacons() -> bool:
	if _open_i < 0 or clan == null:
		return false
	var i := _open_i
	if tier_of(i) < 2:
		_deny("Upgrade to the lit helipad first")
		return false
	if not clan.powered(i):
		_deny("Blackout. The pad lights stay dark")
		return false
	rows[i]["beacons"] = not bool(rows[i]["beacons"])
	_dress(i)
	if not _beacons_live(i):
		blackout(i)
	save()
	_share()
	if hud:
		hud.note("Helipad beacons %s" % ("on" if rows[i]["beacons"] else "off"))
		hud.refresh()
	return true


func pack_state() -> Dictionary:
	var held := {}
	for i in rows.size():
		var id := String(rows[i]["id"])
		held[id] = {
			"tier": tier_of(i),
			"payout": payout_of(i),
			"play": play_of(i),
			"beacons": beacons_on(i),
		}
	return held


func load_state(data: Dictionary) -> void:
	for i in rows.size():
		var row: Variant = data.get(String(rows[i]["id"]), {})
		if row is not Dictionary:
			continue
		rows[i]["tier"] = clampi(int(row.get("tier", 1)), 1, 3)
		rows[i]["payout"] = clampi(int(row.get("payout", 0)), 0, PAY_CAP[tier_of(i)])
		rows[i]["play"] = maxf(0.0, float(row.get("play", 0.0)))
		rows[i]["beacons"] = row.get("beacons") == true and tier_of(i) >= 2
		_dress(i)


func restore() -> void:
	var data := Save.read(_owner())
	if not data.is_empty():
		load_state(data)


func save() -> bool:
	return Save.write(_owner(), pack_state())


func _share() -> void:
	if clan:
		clan._say_wait = 0.0


func _owner() -> String:
	return Save.owner_key(owner_name)


func _fill_rows(count: int) -> void:
	rows.clear()
	for i in count:
		var id := "base_%d" % i
		if clan and i < clan.bases.size():
			id = String(clan.bases[i]["id"])
		elif i < Sites.SITES.size():
			id = String(Sites.SITES[i]["id"])
		rows.append({"id": id, "tier": 1, "payout": 0, "play": 0.0, "beacons": false, "root": null, "lamps": [], "lights": []})


func _raise(i: int) -> void:
	var yard: Node3D = clan.bases[i]["root"].get_node("Yard")
	var root := Node3D.new()
	root.name = "MarketDock"
	yard.add_child(root)
	rows[i]["root"] = root
	_box(root, TERMINAL + Vector3(0, 0.52, 0), Vector3(1.15, 1.04, 0.62), WOOD)
	_box(root, TERMINAL + Vector3(0, 1.08, 0), Vector3(1.22, 0.08, 0.68), WOOD_LIGHT)
	_box(root, TERMINAL + Vector3(0.0, 1.28, 0.08), Vector3(0.42, 0.28, 0.08), IRON)
	root.add_child(_sign("TRADE", TERMINAL + Vector3(0, 1.72, 0)))
	_solid(root, TERMINAL + Vector3(0, 0.55, 0), Vector3(1.2, 1.1, 0.7))
	_crate(root, DOCK + Vector3(0, 0.42, 0), Vector3(1.15, 0.84, 0.9), WOOD)
	_crate(root, DOCK + Vector3(0.15, 1.18, -0.05), Vector3(0.95, 0.68, 0.75), WOOD_LIGHT)
	var pad := MeshInstance3D.new()
	pad.name = "Helipad"
	var disc := CylinderMesh.new()
	disc.top_radius = PAD_RADIUS
	disc.bottom_radius = PAD_RADIUS
	disc.height = 0.06
	pad.mesh = disc
	pad.position = PAD + Vector3(0, 0.03, 0)
	pad.material_override = Boot.matte(CONCRETE)
	root.add_child(pad)
	_box(root, PAD + Vector3(-0.55, 0.07, 0), Vector3(0.22, 0.02, 1.5), PAINT)
	_box(root, PAD + Vector3(0.55, 0.07, 0), Vector3(0.22, 0.02, 1.5), PAINT)
	_box(root, PAD + Vector3(0, 0.07, 0), Vector3(1.1, 0.02, 0.22), PAINT)
	var lamps: Array[MeshInstance3D] = []
	var lights: Array[OmniLight3D] = []
	for k in BEACONS:
		var ang := TAU * float(k) / float(BEACONS)
		var at := PAD + Vector3(cos(ang) * (PAD_RADIUS + 0.18), 0.0, sin(ang) * (PAD_RADIUS + 0.18))
		_box(root, at + Vector3(0, 0.28, 0), Vector3(0.12, 0.56, 0.12), IRON)
		var bulb := _glow_box(root, at + Vector3(0, 0.62, 0), Vector3(0.16, 0.16, 0.16), BEACON)
		bulb.name = "Beacon%d" % k
		lamps.append(bulb)
		var light := OmniLight3D.new()
		light.light_color = BEACON
		light.light_energy = 0.0
		light.omni_range = 18.0
		light.shadow_enabled = false
		light.position = at + Vector3(0, 0.7, 0)
		root.add_child(light)
		lights.append(light)
	rows[i]["lamps"] = lamps
	rows[i]["lights"] = lights
	var hub := Node3D.new()
	hub.name = "TradeHub"
	root.add_child(hub)
	_box(hub, DOCK + Vector3(-1.3, 0.7, 0.9), Vector3(1.6, 1.4, 0.12), CANVAS)
	_box(hub, DOCK + Vector3(-1.3, 1.48, 0.9), Vector3(1.8, 0.1, 1.1), WOOD_DARK)
	_crate(hub, DOCK + Vector3(-1.15, 0.38, 0.15), Vector3(0.7, 0.76, 0.7), Color("8B2E24"))
	hub.visible = false
	_dress(i)


func _dress(i: int) -> void:
	if i < 0 or i >= rows.size():
		return
	var root: Node3D = rows[i].get("root")
	if root == null:
		return
	var hub := root.get_node_or_null("TradeHub") as Node3D
	if hub:
		hub.visible = shown_tier(i) >= 3
	var live := _beacons_live(i)
	var lamps: Array = rows[i].get("lamps", [])
	var lights: Array = rows[i].get("lights", [])
	for k in lamps.size():
		var mesh: MeshInstance3D = lamps[k]
		mesh.visible = shown_tier(i) >= 2
		mesh.material_override = _beacon_skin(live, 0.0)
		mesh.visibility_range_end = 900.0 if live else 80.0
	for k in lights.size():
		var light: OmniLight3D = lights[k]
		light.visible = live
		light.light_energy = 3.4 if live else 0.0
		light.omni_range = 90.0 if live else 8.0


func _pulse() -> void:
	for i in rows.size():
		if not _beacons_live(i):
			continue
		var wave := 0.5 + 0.5 * sin(_seconds * 3.4 + float(i))
		var energy := BEACON_EMISSION + 0.55 * wave
		var lamps: Array = rows[i].get("lamps", [])
		var lights: Array = rows[i].get("lights", [])
		for mesh: MeshInstance3D in lamps:
			mesh.material_override = _beacon_skin(true, wave)
			(mesh.material_override as StandardMaterial3D).emission_energy_multiplier = energy
		for light: OmniLight3D in lights:
			light.light_energy = 2.6 + 1.6 * wave


func _beacon_skin(live: bool, wave: float) -> StandardMaterial3D:
	var skin := Boot.unshaded(BEACON if live else Color("3A2A18"))
	if live:
		skin.emission_enabled = true
		skin.emission = WorldGrade.hot(BEACON)
		skin.emission_energy_multiplier = BEACON_EMISSION + 0.55 * wave
	return skin


func _beacons_live(i: int) -> bool:
	return clan != null and clan.powered(i) and shown_tier(i) >= 2 and shown_beacons(i)


func _tick_payouts(delta: float) -> void:
	if clan == null:
		return
	for i in rows.size():
		if clan.is_mine(i) and clan.powered(i):
			_gather(i, delta)


func _gather(i: int, seconds: float) -> void:
	if clan == null or not clan.is_mine(i) or not clan.powered(i):
		return
	rows[i]["play"] = play_of(i) + seconds
	var step: float = PAY_EVERY
	while float(rows[i]["play"]) >= step:
		rows[i]["play"] = float(rows[i]["play"]) - step
		rows[i]["payout"] = mini(PAY_CAP[tier_of(i)], payout_of(i) + int(PAY[tier_of(i)]))


func _nearest() -> int:
	if clan == null or _player == null:
		return -1
	var spot: Vector3 = clan.to_local(_player.global_position)
	var best := -1
	var gap := REACH
	for i in clan.bases.size():
		var here: Vector3 = (clan.bases[i]["frame"] as Transform3D).affine_inverse() * spot
		var far := Vector2(here.x - TERMINAL.x, here.z - TERMINAL.z).length()
		if far < gap and absf(here.y - TERMINAL.y) < 1.8:
			gap = far
			best = i
	return best


func _ready_trade() -> bool:
	if _open_i < 0 or clan == null:
		return false
	if not clan.is_mine(_open_i):
		_deny("Claim this base first")
		return false
	return true


func _scrap() -> int:
	var trade = _trade()
	return int(trade.scrap) if trade else 0


func _pay(amount: int, why: String) -> void:
	var trade = _trade()
	if trade:
		trade.earn(amount, why)
	if prompt:
		prompt.toast("+%d Scrap  %s" % [amount, why], GOLD)
	if hud:
		hud.note("+%d Scrap  %s" % [amount, why])
		hud.refresh()
	save()


func _spend(amount: int) -> bool:
	var trade = _trade()
	if trade == null:
		return false
	return trade.spend(SkillTrees.scaled_cost(amount))


func _trade():
	if world:
		return world.get("trading")
	if clan and clan.get_parent():
		return clan.get_parent().get("trading")
	return null


func _pack():
	if world:
		var logistics: Variant = world.get("logistics")
		if logistics:
			return logistics.pack
	if clan and clan.get_parent():
		var host: Node = clan.get_parent()
		var logistics: Variant = host.get("logistics")
		if logistics:
			return logistics.pack
	return null


func _deny(why: String) -> void:
	if prompt:
		prompt.toast(why, Color("FF5A4A"))
	if hud:
		hud.note(why)


func _refresh_all() -> void:
	for i in rows.size():
		_dress(i)


func _crate(into: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	_box(into, at, size, tint)
	_box(into, at + Vector3(0, size.y * 0.5 + 0.03, 0), Vector3(size.x + 0.06, 0.06, size.z + 0.06), WOOD_DARK)
	_solid(into, at, size)


func _box(into: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = Boot.matte(tint)
	into.add_child(piece)
	return piece


func _glow_box(into: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var piece := _box(into, at, size, tint)
	piece.material_override = _beacon_skin(false, 0.0)
	return piece


func _sign(text: String, at: Vector3) -> Label3D:
	var sign := Label3D.new()
	sign.text = text
	sign.font_size = 36
	sign.pixel_size = 0.007
	sign.position = at
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = WorldGrade.hot(INK, 1.2)
	sign.outline_modulate = Color(0, 0, 0, 0.85)
	sign.outline_size = 8
	sign.visibility_range_end = 48.0
	return sign


func _solid(into: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	body.add_child(shape)
	into.add_child(body)
