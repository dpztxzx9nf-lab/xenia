extends Node3D
## A compound as it stands in the world: a Base Core, stations in the bays round it, walls and a
## gate. player_bases_manager.gd is the one this player owns, guest_base.gd one that somebody else
## in the same world does.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const RunSkills := preload("res://scripts/skill_tree/run_skill_tree.gd")

const DRAWN_NEAR := 190.0
const LIGHTS_NEAR := 90.0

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
## Those the owner has let into the clan: ClanPass uid -> name.
var crew: Dictionary = {}

var _zone: Node3D
var _player: CharacterBody3D
var _planted := false
var _at := Vector3.ZERO
var _yaw := 0.0
var _bays: Dictionary = {}  # "0" -> {kind, tier}
var _root: Node3D
var _core: Node3D


func priced_cash(kind: String, tier: int) -> int:
	return RunSkills.scaled_cost(Catalog.cost_cash(kind, tier))


func priced_scrap(kind: String, tier: int) -> int:
	return RunSkills.scaled_cost(Catalog.cost_scrap(kind, tier))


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


func core_at() -> Vector3:
	return _at


func bunk_spot() -> Vector3:
	return _at + Catalog.BUNK_SIDE.rotated(Vector3.UP, _yaw)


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
	bunk.position = Catalog.BUNK
	_root.add_child(bunk)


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


func _garage_pad() -> Vector3:
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if String(held.get("kind", "")) == "garage":
			return _at + Catalog.bay_offset(i).rotated(Vector3.UP, _yaw)
	return Vector3.INF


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


func powered() -> bool:
	return tier_of("generator") > 0


## What the next tier of a station in this bay would be, or 0 with the reason in `last_error`.
func next_tier(kind: String, bay: int) -> int:
	last_error = ""
	if Catalog.spec(kind).is_empty():
		last_error = "Unknown station"
		return 0
	if kind == "walls":
		if walls_tier >= Catalog.max_tier("walls"):
			last_error = "Walls already max tier"
			return 0
		return walls_tier + 1
	if bay < 0 or bay >= Catalog.BAYS:
		last_error = "Pick a bay"
		return 0
	var held := bay_of(bay)
	if held.is_empty():
		if tier_of(kind) > 0:
			last_error = "That station already stands in another bay"
			return 0
		return 1
	if String(held.get("kind", "")) != kind:
		last_error = "That bay is taken"
		return 0
	var next := int(held.get("tier", 1)) + 1
	if next > Catalog.max_tier(kind):
		last_error = "Already max tier"
		return 0
	return next


func vault_room() -> int:
	return int(Catalog.tier_stat("vault", "room", maxi(1, tier_of("vault")), 400.0))


func _pay(cash: int, scrap: int) -> bool:
	if cash <= 0 and scrap <= 0:
		return true
	if trade == null:
		last_error = "No wallet"
		return false
	if int(trade.cash) < cash:
		last_error = "Need $%d" % cash
		return false
	if int(trade.scrap) < scrap:
		last_error = "Need %d scrap" % scrap
		return false
	if cash > 0:
		trade.spend_cash(cash)
	if scrap > 0:
		trade.spend_scrap(scrap)
	return true
