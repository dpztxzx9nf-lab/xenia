extends Node3D
## Drop-anywhere modular tycoon compounds. Plant a Base Core on valid surface terrain,
## then snap functional stations into bays. Hidden from the public tunnel map.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Builder := preload("res://scripts/player_bases/player_base_builder.gd")
const Overlay := preload("res://scripts/weapon_attach_overlay.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const RunSkills := preload("res://scripts/skill_tree/run_skill_tree.gd")
const Zombie := preload("res://scripts/zombie.gd")

const CORE_COST_CASH := 0
const CORE_COST_SCRAP := 0
const DRAWN_NEAR := 190.0
const LIGHTS_NEAR := 90.0
const TURRET_SCAN := 0.2
const VAULT_STEP := 40
const HOLD := 0.8  # Seconds of the key to plant a core, or to empty the vault.
const STOP_CLEAR := 6.0  # Metres from the public stops, the power line and the railway.
const STILL := 0.6  # Seconds of standing still before the core is offered.

var owner_id := "local"
var clan_tag := ""
var shared := false
var banner := false
var trim_i := 0
var accent_i := 0
var gate_locked := true
var walls_tier := 0
var stash_cash := 0
var stash_scrap := 0
var last_error := ""
var trade: Node
var builder: Builder
var overlay: Overlay
var prompt: LootHud

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _planted := false
var _at := Vector3.ZERO
var _yaw := 0.0
var _bays: Dictionary = {}  # "0" -> {kind, tier}
var _root: Node3D
var _core: Node3D
var _payout_wait := 0.0
var _turret_wait := 0.0
var _held := -1.0  # How long the key has been down on what it is held for, or -1.
var _still := 0.0
var _who := "local"
var _qa_clan := ""


static func boot(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made.setup(world, zone, player)
	world.add_child(made)
	return made


func setup(world: Node, zone: Node3D, player: CharacterBody3D) -> void:
	name = "PlayerBases"
	_world = world
	_zone = zone
	_player = player
	trade = world.get("trading") if world else null


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	prompt = LootHud.new()
	prompt.name = "PlayerBasePrompt"
	add_child(prompt)
	builder = Builder.new()
	builder.setup(self)
	add_child(builder)
	overlay = Overlay.new()
	add_child(overlay)
	_who = _account()
	owner_id = _who
	load_state()
	if _planted:
		_raise()


func _exit_tree() -> void:
	save_state()


func _process(delta: float) -> void:
	_still = _still + delta if _player and _player.velocity.length_squared() < 0.04 else 0.0
	_payout_wait -= delta
	_turret_wait -= delta
	if _planted and _payout_wait <= 0.0:
		_payout_wait = _rig_period()
		_pay_rig()
	if _planted and _turret_wait <= 0.0:
		_turret_wait = TURRET_SCAN
		_tick_turrets()
	_cull()
	_hold_bunk()


func ui_open() -> bool:
	return (builder != null and builder.ui_open()) or (overlay != null and overlay.has_method("is_open") and overlay.is_open())


func offered() -> String:
	return prompt.offered() if prompt else ""


func planted() -> bool:
	return _planted


func core_at() -> Vector3:
	return _at


func bay_of(i: int) -> Dictionary:
	return _bays.get(str(i), {})


func tier_of(kind: String) -> int:
	if kind == "walls":
		return walls_tier
	for key: String in _bays:
		var row: Dictionary = _bays[key]
		if String(row.get("kind", "")) == kind:
			return int(row.get("tier", 0))
	return 0


func priced_cash(kind: String, tier: int) -> int:
	return RunSkills.scaled_cost(Catalog.cost_cash(kind, tier))


func priced_scrap(kind: String, tier: int) -> int:
	return RunSkills.scaled_cost(Catalog.cost_scrap(kind, tier))


func markers() -> Array:
	# Hidden off the public tunnel map until physically discovered.
	return []


func on_tunnel_map() -> bool:
	return false


## Permission mask for a visitor. QA passes a fake id and clan.
func permissions_for(who: String, clan: String) -> Dictionary:
	var owner := who == owner_id or who == _who
	var mate := shared and clan_tag != "" and clan == clan_tag
	var allowed := owner or mate
	return {
		"build": allowed,
		"storage": allowed,
		"turret": allowed,
		"respawn": allowed,
		"owner": owner,
	}


func can_build(who := "", clan := "") -> bool:
	return bool(permissions_for(who if who != "" else _who, clan if clan != "" else _clan_of_player())["build"])


func valid_surface(spot: Vector3) -> Dictionary:
	# Live-world places are zone-local world metres: x east, z south, y over the sea.
	var local := spot
	if _zone and _zone.has_method("is_underground") and _zone.is_underground(local):
		return {"ok": false, "why": "Cores stay on the surface, off the tunnels"}
	if _zone and _zone.has_method("in_camp") and _zone.in_camp(_zone.to_global(local) if _zone else local):
		return {"ok": false, "why": "The plaza is not a compound site"}
	var height := Places.height_at(local.x, local.z)
	if _zone and _zone.has_method("height_at"):
		height = float(_zone.height_at(local.x, local.z))
	if height < Catalog.SEA_CLEAR:
		return {"ok": false, "why": "Need dry surface terrain"}
	var slope := _slope(local.x, local.z)
	if slope > Catalog.SLOPE_MAX:
		return {"ok": false, "why": "Ground is too steep"}
	if _zone and _zone.get("field") is WorldField and Places.Density.clears(_zone.field, local.x, local.z, STOP_CLEAR):
		return {"ok": false, "why": "Too close to a roadside place or the railway"}
	if _planted and Vector2(local.x - _at.x, local.z - _at.z).length() < Catalog.MIN_GAP:
		return {"ok": false, "why": "A compound already stands here"}
	return {"ok": true, "why": "", "at": Vector3(local.x, height, local.z)}


func plant_core(spot: Vector3 = Vector3.INF) -> bool:
	last_error = ""
	if _planted:
		last_error = "You already have a Base Core"
		return false
	var here := spot
	if not here.is_finite():
		here = _zone.to_local(_player.global_position) if _zone and _player else Vector3.ZERO
	var check := valid_surface(here)
	if not bool(check["ok"]):
		last_error = String(check["why"])
		return false
	if not _pay(CORE_COST_CASH, CORE_COST_SCRAP):
		return false
	_at = check["at"]
	_yaw = 0.0
	if _player:
		_yaw = _player.look_yaw if _player.get("look_yaw") != null else 0.0
	_planted = true
	owner_id = _who
	_raise()
	save_state()
	_award_build()
	if prompt:
		prompt.toast("Base Core planted", Color("3DDC97"))
	return true


func place_or_upgrade(kind: String, bay: int) -> bool:
	last_error = ""
	if not _planted:
		last_error = "Plant a Base Core first"
		return false
	if not can_build():
		last_error = "No build permission"
		return false
	if Catalog.spec(kind).is_empty():
		last_error = "Unknown station"
		return false
	if kind == "walls":
		return _upgrade_walls()
	if bay < 0 or bay >= Catalog.BAYS:
		last_error = "Pick a bay"
		return false
	var held: Dictionary = bay_of(bay)
	if held.is_empty():
		if tier_of(kind) > 0:
			last_error = "That station already stands in another bay"
			return false
		return _place_station(kind, bay, 1)
	if String(held.get("kind", "")) != kind:
		last_error = "That bay is taken"
		return false
	var next := int(held.get("tier", 1)) + 1
	if next > Catalog.max_tier(kind):
		last_error = "Already max tier"
		return false
	return _place_station(kind, bay, next)


func snap_bay_for(kind: String) -> int:
	if kind == "walls":
		return -1
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if not held.is_empty() and String(held.get("kind", "")) == kind:
			return i
	for i in Catalog.BAYS:
		if bay_of(i).is_empty():
			return i
	return -1


func cycle_trim() -> void:
	trim_i = (trim_i + 1) % Catalog.TRIM.size()
	_raise()
	save_state()


func cycle_accent() -> void:
	accent_i = (accent_i + 1) % Catalog.ACCENT.size()
	_raise()
	save_state()


func toggle_banner() -> void:
	banner = not banner
	_raise()
	save_state()


func toggle_share() -> void:
	shared = not shared
	save_state()


func set_clan(tag: String) -> void:
	clan_tag = tag.strip_edges().to_upper().substr(0, 8)
	save_state()


func toggle_gate() -> void:
	if walls_tier <= 0:
		last_error = "Build walls first"
		return
	if not can_build():
		last_error = "No gate permission"
		return
	gate_locked = not gate_locked
	_raise()
	save_state()


func has_bunk() -> bool:
	if not _planted:
		return false
	return bool(permissions_for(_who, _clan_of_player())["respawn"])


func bunk_spot() -> Vector3:
	return _at + Vector3(2.4, 0.1, 2.4)


func save_state() -> void:
	var bays := {}
	for key: String in _bays:
		bays[key] = (_bays[key] as Dictionary).duplicate()
	Save.write({
		"owner": owner_id,
		"clan": clan_tag,
		"shared": shared,
		"banner": banner,
		"trim": trim_i,
		"accent": accent_i,
		"gate_locked": gate_locked,
		"walls": walls_tier,
		"planted": _planted,
		"at": Save.pack_vec(_at),
		"yaw": _yaw,
		"bays": bays,
		"stash_cash": stash_cash,
		"stash_scrap": stash_scrap,
	})


func load_state() -> void:
	var data := Save.read()
	if data.is_empty():
		_planted = false
		return
	owner_id = String(data.get("owner", _who))
	clan_tag = String(data.get("clan", ""))
	shared = bool(data.get("shared", false))
	banner = bool(data.get("banner", false))
	trim_i = clampi(int(data.get("trim", 0)), 0, Catalog.TRIM.size() - 1)
	accent_i = clampi(int(data.get("accent", 0)), 0, Catalog.ACCENT.size() - 1)
	gate_locked = bool(data.get("gate_locked", true))
	walls_tier = clampi(int(data.get("walls", 0)), 0, 3)
	_planted = bool(data.get("planted", false))
	_at = Save.unpack_vec(data.get("at", []))
	_yaw = float(data.get("yaw", 0.0))
	stash_cash = maxi(0, int(data.get("stash_cash", 0)))
	stash_scrap = maxi(0, int(data.get("stash_scrap", 0)))
	_bays.clear()
	var raw: Variant = data.get("bays", {})
	if raw is Dictionary:
		for key: Variant in raw:
			var row: Variant = raw[key]
			if row is Dictionary and Catalog.KINDS.has(String(row.get("kind", ""))):
				_bays[str(key)] = {"kind": String(row["kind"]), "tier": clampi(int(row.get("tier", 1)), 1, 3)}


func wipe() -> void:
	_clear_view()
	_planted = false
	_bays.clear()
	walls_tier = 0
	stash_cash = 0
	stash_scrap = 0
	clan_tag = ""
	shared = false
	banner = false
	Save.wipe()


func tick(free: bool, key: String, pressed: bool) -> void:
	if builder and builder.ui_open():
		prompt.offer("", "")
		# On a controller the interact button is also "up", which moves through the list.
		if pressed and Input.get_connected_joypads().is_empty():
			builder.close()
		return
	if overlay and overlay.has_method("is_open") and overlay.is_open():
		prompt.offer("", "")
		if pressed:
			overlay.close()
		return
	if not free or _player == null or _zone == null:
		_held = -1.0
		prompt.offer("", "")
		return
	var here := _zone.to_local(_player.global_position)
	if _planted and here.distance_to(_at) <= Catalog.CORE_REACH:
		if can_build():
			prompt.offer(key, "Open Base Builder")
			if pressed:
				builder.show_builder()
				prompt.offer("", "")
		else:
			prompt.offer(key, "Compound held by %s" % owner_id)
		return
	if _planted:
		var used := _station_near(here)
		if used != "":
			_offer_station(used, key, pressed)
			return
		if walls_tier > 0 and _near_gate(here):
			prompt.offer(key, "Unlock Gate" if gate_locked else "Lock Gate")
			if pressed:
				toggle_gate()
			return
	# Nearly all the land is a fit place for one, so it is only offered to somebody who has stopped,
	# and a tap meant for something else never plants it.
	if not _planted and _still >= STILL and bool(valid_surface(here)["ok"]):
		prompt.offer(key, "Hold to Plant Base Core")
		if _hold(pressed) == &"held" and not plant_core(here):
			prompt.toast(last_error, Color("FF5A4A"))
		return
	_held = -1.0
	prompt.offer("", "")


## &"held" once the key has been down for long enough, &"tap" when it is let go before that.
func _hold(pressed: bool) -> StringName:
	if pressed:
		_held = 0.0
	elif _held >= 0.0:
		if not Input.is_action_pressed("interact"):
			_held = -1.0
			prompt.progress(-1.0)
			return &"tap"
		_held += get_process_delta_time()
		if _held >= HOLD:
			_held = -1.0
			prompt.progress(-1.0)
			return &"held"
	prompt.progress(_held / HOLD if _held > 0.15 else -1.0)
	return &""


func use_qa_player(who: String, clan := "") -> void:
	_who = who
	_qa_clan = clan


func powered() -> bool:
	return tier_of("generator") > 0


func turret_damage() -> float:
	var tier := tier_of("turret")
	if tier <= 0:
		return 0.0
	return Catalog.tier_stat("turret", "damage", tier) * RunSkills.modifier("turret_damage_mult")


func turret_range() -> float:
	var tier := tier_of("turret")
	if tier <= 0:
		return 0.0
	return Catalog.tier_stat("turret", "range", tier) * RunSkills.modifier("turret_range_mult")


func wall_hp() -> float:
	if walls_tier <= 0:
		return 0.0
	return Catalog.tier_stat("walls", "hp", walls_tier) * RunSkills.modifier("wall_hp_mult")


func _upgrade_walls() -> bool:
	var next := walls_tier + 1
	if next > Catalog.max_tier("walls"):
		last_error = "Walls already max tier"
		return false
	if not _pay(priced_cash("walls", next), priced_scrap("walls", next)):
		return false
	walls_tier = next
	_raise()
	save_state()
	_award_build()
	return true


func _place_station(kind: String, bay: int, tier: int) -> bool:
	if not _pay(priced_cash(kind, tier), priced_scrap(kind, tier)):
		return false
	_bays[str(bay)] = {"kind": kind, "tier": tier}
	_raise()
	save_state()
	_award_build()
	return true


func _pay(cash: int, scrap: int) -> bool:
	if trade == null:
		trade = _world.get("trading") if _world else null
	if cash <= 0 and scrap <= 0:
		return true
	if trade == null:
		last_error = "No wallet"
		return false
	if cash > 0 and int(trade.cash) < cash:
		last_error = "Need $%d" % cash
		return false
	if scrap > 0 and int(trade.scrap) < scrap:
		last_error = "Need %d scrap" % scrap
		return false
	if cash > 0 and not trade.spend_cash(cash):
		last_error = "Need $%d" % cash
		return false
	if scrap > 0 and not trade.spend_scrap(scrap):
		if cash > 0:
			trade.add_cash(cash)
		last_error = "Need %d scrap" % scrap
		return false
	return true


func _raise() -> void:
	_clear_view()
	if not _planted or _zone == null:
		return
	_root = Node3D.new()
	_root.name = "Compound"
	_root.position = _at
	_root.rotation.y = _yaw
	add_child(_root)
	var trim: Color = Catalog.TRIM[trim_i]
	var accent: Color = Catalog.ACCENT[accent_i]
	_core = Look.raise_core(trim, accent)
	_root.add_child(_core)
	for i in Catalog.BAYS:
		_root.add_child(Look.raise_bay_pad(i, trim))
		var held := bay_of(i)
		if held.is_empty():
			continue
		var station := Look.raise_station(String(held["kind"]), int(held["tier"]), trim, accent)
		station.position = Catalog.bay_offset(i)
		station.set_meta("kind", String(held["kind"]))
		station.set_meta("bay", i)
		_root.add_child(station)
	if walls_tier > 0:
		_root.add_child(Look.raise_walls(walls_tier, trim, accent, gate_locked))
	if banner:
		var flag := Look.raise_banner(trim, accent, clan_tag)
		flag.position = Vector3(-3.2, 0, -3.2)
		_root.add_child(flag)
	var bunk := Look.raise_bunk(trim)
	bunk.position = Vector3(2.4, 0, 2.4)
	_root.add_child(bunk)
	_payout_wait = _rig_period()


func _clear_view() -> void:
	if _root and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_core = null


func _station_near(here: Vector3) -> String:
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if held.is_empty():
			continue
		var pad := _at + Catalog.bay_offset(i).rotated(Vector3.UP, _yaw)
		if here.distance_to(pad) <= Catalog.STATION_REACH:
			return String(held["kind"])
	return ""


func _near_gate(here: Vector3) -> bool:
	var gate := _at + Vector3(0, 0, Catalog.COMPOUND).rotated(Vector3.UP, _yaw)
	return here.distance_to(gate) <= Catalog.GATE_REACH


func _offer_station(kind: String, key: String, pressed: bool) -> void:
	match kind:
		"gunsmith":
			prompt.offer(key, "Use Gunsmith Bay")
			if pressed:
				if _player and String(_player.weapon) != "":
					overlay.open_for(_player)
				else:
					prompt.toast("Need a weapon on the bench", Color("FFBA73"))
		"vault":
			prompt.offer(key, "Store $%d and %d Scrap" % [VAULT_STEP, VAULT_STEP], LootHud.GOLD, "Hold to take out $%d and %d scrap" % [stash_cash, stash_scrap])
			match _hold(pressed):
				&"tap":
					_use_vault()
				&"held":
					if stash_cash + stash_scrap > 0 and not withdraw_vault(stash_cash, stash_scrap):
						prompt.toast("Vault locked", Color("FF5A4A"))
		"garage":
			prompt.offer(key, "Repair and Refuel")
			if pressed:
				_use_garage()
		"generator":
			prompt.offer(key, "Tycoon Rig  T%d" % tier_of("generator"), LootHud.GOLD, "Open the builder")
			if pressed and can_build():
				builder.show_builder()
		"turret":
			prompt.offer(key, "Auto-Turret Nest  T%d" % tier_of("turret"), LootHud.GOLD, "Open the builder")
			if pressed and can_build():
				builder.show_builder()
		_:
			prompt.offer(key, kind.capitalize())


func _use_vault() -> void:
	if not bool(permissions_for(_who, _clan_of_player())["storage"]):
		prompt.toast("Vault locked", Color("FF5A4A"))
		return
	var room := int(Catalog.tier_stat("vault", "room", maxi(1, tier_of("vault")), 400.0))
	if trade == null:
		return
	var put_cash := clampi(room - stash_cash, 0, mini(VAULT_STEP, int(trade.cash)))
	var put_scrap := clampi(room - stash_scrap, 0, mini(VAULT_STEP, int(trade.scrap)))
	if put_cash > 0 and trade.spend_cash(put_cash):
		stash_cash += put_cash
	if put_scrap > 0 and trade.spend_scrap(put_scrap):
		stash_scrap += put_scrap
	save_state()
	prompt.toast("Vault  $%d  /  %d scrap" % [stash_cash, stash_scrap], Color("F7B317"))


func withdraw_vault(cash: int, scrap: int) -> bool:
	if not bool(permissions_for(_who, _clan_of_player())["storage"]):
		return false
	cash = clampi(cash, 0, stash_cash)
	scrap = clampi(scrap, 0, stash_scrap)
	stash_cash -= cash
	stash_scrap -= scrap
	if trade:
		if cash > 0:
			trade.add_cash(cash)
		if scrap > 0:
			trade.add_scrap(scrap)
	save_state()
	return true


func _use_garage() -> void:
	if _world == null:
		return
	var craft := _vehicle_on_pad()
	if craft == null:
		prompt.toast("Park a vehicle on the pad", Color("FFBA73"))
		return
	var tier := maxi(1, tier_of("garage"))
	if craft.has_method("repair_vehicle"):
		craft.repair_vehicle(Catalog.tier_stat("garage", "mend", tier))
	if craft.has_method("add_fuel"):
		craft.add_fuel(Catalog.tier_stat("garage", "fuel", tier))
	prompt.toast("Pad serviced the vehicle", Color("3DDC97"))


func _vehicle_on_pad() -> Node3D:
	var pad := _garage_pad()
	if pad == Vector3.INF:
		return null
	var buggies: Variant = _world.get("buggies")
	if buggies is Dictionary:
		for id: Variant in buggies:
			var craft: Node3D = buggies[id]
			if craft and _zone.to_local(craft.global_position).distance_to(pad) < 5.5:
				return craft
	return null


func _garage_pad() -> Vector3:
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if String(held.get("kind", "")) == "garage":
			return _at + Catalog.bay_offset(i).rotated(Vector3.UP, _yaw)
	return Vector3.INF


func _pay_rig() -> void:
	var tier := tier_of("generator")
	if tier <= 0 or trade == null:
		return
	var cash := int(round(Catalog.tier_stat("generator", "payout_cash", tier) * RunSkills.modifier("rig_payout_mult")))
	var scrap := int(round(Catalog.tier_stat("generator", "payout_scrap", tier) * RunSkills.modifier("rig_payout_mult")))
	if cash > 0:
		trade.add_cash(cash, "Tycoon rig")
	if scrap > 0:
		trade.add_scrap(scrap, "Tycoon rig")
	var skills: Node = RunSkills.live()
	if skills and skills.has_method("award"):
		skills.award("payout")


func _rig_period() -> float:
	var tier := tier_of("generator")
	if tier <= 0:
		return 8.0
	return Catalog.tier_stat("generator", "period", tier, 8.0)


func _tick_turrets() -> void:
	if not powered() or tier_of("turret") <= 0 or _world == null:
		return
	if not bool(permissions_for(_who, _clan_of_player())["turret"]):
		return
	var nest := _turret_at()
	if nest == Vector3.INF:
		return
	var reach := turret_range()
	var damage := turret_damage()
	var zombies: Variant = _world.get("_zombies")
	if not (zombies is Dictionary):
		return
	var best: Node3D = null
	var best_d := reach
	for id: Variant in zombies:
		var z: Node3D = zombies[id]
		if z == null or not is_instance_valid(z):
			continue
		if z.get("dead") and z.dead:
			continue
		var d := _zone.to_local(z.global_position).distance_to(nest)
		if d < best_d:
			best_d = d
			best = z
	if best and best.has_method("take_hit"):
		best.take_hit(damage, Zombie.Zone.BODY)


func _turret_at() -> Vector3:
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if String(held.get("kind", "")) == "turret":
			return _at + Catalog.bay_offset(i).rotated(Vector3.UP, _yaw)
	return Vector3.INF


func _cull() -> void:
	if _root == null or _player == null or _zone == null:
		return
	var far := _zone.to_local(_player.global_position).distance_to(_at) > DRAWN_NEAR
	_root.visible = not far
	var lamp := _core.get_node_or_null("CoreLamp") if _core else null
	if lamp is OmniLight3D:
		var near := _zone.to_local(_player.global_position).distance_to(_at) <= LIGHTS_NEAR
		(lamp as OmniLight3D).visible = near and powered()


func _hold_bunk() -> void:
	if _player == null or not has_bunk() or _zone == null:
		return
	if _player.get("dying") and _player.dying:
		_player.spawn_point = _zone.to_global(bunk_spot())


func _slope(x: float, z: float) -> float:
	var h := Places.height_at(x, z)
	var dx := absf(Places.height_at(x + 3.0, z) - h)
	var dz := absf(Places.height_at(x, z + 3.0) - h)
	return maxf(dx, dz)


func _account() -> String:
	if Account and Account.signed_in and String(Account.player_name) != "":
		return String(Account.player_name)
	return "local"


func _clan_of_player() -> String:
	if _qa_clan != "":
		return _qa_clan
	return clan_tag if owner_id == _who else ""


func _award_build() -> void:
	var skills: Node = RunSkills.live()
	if skills and skills.has_method("award"):
		skills.award("build")
