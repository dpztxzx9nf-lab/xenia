extends Node3D
## A compound as it stands in the world: a Base Core, stations in the bays round it, walls and a
## gate. player_bases_manager.gd is the one this player owns, guest_base.gd one that somebody else
## in the same world does, and server_base.gd what the dedicated server keeps of either.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const RunSkills := preload("res://scripts/skill_tree/run_skill_tree.gd")

const DRAWN_NEAR := 190.0
const LIGHTS_NEAR := 90.0
const GATE_SLIDE := 0.7  # Seconds.
const AIM_EVERY := 0.2
const AIM_TURN := 4.0  # Radians a second.
const WALLED_UP := 8.0  # Metres over or under the core. Somebody in a tunnel below is not inside.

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
var solids_only := false  # Nobody looks at it: the server.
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
var _ground: Ground
var _ground_for := []
var _tops := PackedFloat32Array()  # How high each pad stands, from the core's own place.
var _gate_y := 0.0
var _gate_stood := []  # [place, whether it was locked] when it was last drawn
var _head: Node3D
var _aim_wait := 0.0
var _aim_at := 0.0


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


## Take over what somebody's game says of their base. `told` has been through SharedBaseRules.clean.
func read_row(told: Dictionary) -> void:
	owner_id = told["owner"]
	clan_tag = told["clan"]
	shared = told["shared"]
	banner = told["banner"]
	trim_i = told["trim"]
	accent_i = told["accent"]
	gate_locked = told["gate_locked"]
	walls_tier = told["walls"]
	stash_cash = told["stash_cash"]
	stash_scrap = told["stash_scrap"]
	crew = told["crew"]
	_at = WorldNet.vec3(told["at"])
	_yaw = told["yaw"]
	_bays = told["bays"]


func core_at() -> Vector3:
	return _at


func bunk_spot() -> Vector3:
	return Catalog.bunk_stand(_at, _yaw)


## Whether a place is inside the walls, if there are any.
func walls_in(spot: Vector3) -> bool:
	if not _planted or walls_tier <= 0 or absf(spot.y - _at.y) > WALLED_UP:
		return false
	var off := (spot - _at).rotated(Vector3.UP, -_yaw)
	return maxf(absf(off.x), absf(off.z)) < Catalog.COMPOUND + 0.4


## On the ground `gap` metres outside the wall that is nearest to a place inside.
func just_outside(spot: Vector3, gap: float) -> Vector3:
	var off := (spot - _at).rotated(Vector3.UP, -_yaw)
	if absf(off.x) > absf(off.z):
		off.x = signf(off.x) * (Catalog.COMPOUND + gap)
	else:
		off.z = (1.0 if off.z >= 0.0 else -1.0) * (Catalog.COMPOUND + gap)
	var out := _at + off.rotated(Vector3.UP, _yaw)
	out.y = Places.height_at(out.x, out.z)
	return out


## The middle of a bay's pad, on top of it.
func bay_spot(i: int) -> Vector3:
	_survey()
	return _at + (Catalog.bay_offset(i) + Vector3.UP * _tops[i]).rotated(Vector3.UP, _yaw)


## Measure the land that the compound stands on. It never changes, so once for every place.
func _survey() -> void:
	var garage := _bay_with("garage")
	if _ground_for == [_at, _yaw, garage]:
		return
	if _ground == null or _ground_for.slice(0, 2) != [_at, _yaw]:
		_ground = Ground.new(Places.field(), _at, _yaw)
	_ground_for = [_at, _yaw, garage]
	_tops.resize(Catalog.BAYS)
	for i in Catalog.BAYS:
		var half := Vector2.ONE * Look.PAD * 0.5 if i != garage else Look.GARAGE * 0.5
		_tops[i] = _ground.span(Catalog.bay_offset(i), half, Catalog.bay_turn(i)).y + Look.PAD_UP
	_gate_y = _ground.height(0.0, Catalog.COMPOUND)


func _bay_with(kind: String) -> int:
	for i in Catalog.BAYS:
		if String(bay_of(i).get("kind", "")) == kind:
			return i
	return -1


func _raise() -> void:
	_clear_view()
	Look.solids_only = solids_only
	if not _planted or _zone == null:
		_keep_bare(0.0)
		return
	_survey()
	_keep_bare(Catalog.COMPOUND)
	_root = Node3D.new()
	_root.name = "Compound"
	_root.position = _at
	_root.rotation.y = _yaw
	add_child(_root)
	var trim: Color = Catalog.TRIM[trim_i]
	var accent: Color = Catalog.ACCENT[accent_i]
	if not solids_only:
		_root.add_child(Look.raise_yard(_ground))
	_core = Look.raise_core(trim, accent)
	_core.position.y = _ground.span(Vector3.ZERO, Vector2(0.8, 0.8)).y
	_root.add_child(_core)
	_root.add_child(Look.raise_pads(_tops, _bay_with("garage"), trim))
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if held.is_empty():
			continue
		var station := Look.raise_station(String(held["kind"]), int(held["tier"]), trim, accent)
		station.position = Catalog.bay_offset(i) + Vector3.UP * _tops[i]
		station.rotation.y = Catalog.bay_turn(i)
		station.set_meta("kind", String(held["kind"]))
		station.set_meta("bay", i)
		_root.add_child(station)
		if String(held["kind"]) == "turret":
			_head = station.get_node(^"Head")
			_head.rotation.y = _aim_at - station.rotation.y
	if walls_tier > 0:
		var was: bool = _gate_stood[1] if _gate_stood.size() == 2 and _gate_stood[0] == _at else gate_locked
		var walls := Look.raise_walls(_ground, walls_tier, trim, accent, gate_locked, was)
		_root.add_child(walls)
		if not solids_only:
			_slide(walls.get_node(^"Gate"))
		_gate_stood = [_at, gate_locked]
	if banner and not solids_only:
		var flag := Look.raise_banner(trim, accent, clan_tag)
		flag.position = Vector3(-3.2, _ground.height(-3.2, -3.2), -3.2)
		flag.rotation.y = PI * 0.25
		_root.add_child(flag)
	var bunk := Look.raise_bunk(trim)
	bunk.position = Catalog.BUNK + Vector3.UP * _ground.span(Catalog.BUNK, Vector2(1.0, 0.5)).y
	_root.add_child(bunk)


func _slide(gate: Node3D) -> void:
	for leaf: Node3D in [gate.get_node(^"Left"), gate.get_node(^"Right")]:
		if leaf.has_meta(&"goes"):
			var slide := leaf.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			slide.tween_property(leaf, ^"position", leaf.get_meta(&"goes"), GATE_SLIDE)


## Nothing grows inside the walls.
func _keep_bare(half: float) -> void:
	var land: Variant = _zone.get("terrain") if is_instance_valid(_zone) else null
	if land is WorldTerrainStreamer and is_instance_valid(land):
		land.keep_bare(get_instance_id(), _at.x, _at.z, half, _yaw)


func _exit_tree() -> void:
	_keep_bare(0.0)


## The guns follow whatever they would shoot at, and look out over the wall when nothing is near.
func _aim(delta: float, zombies: Variant) -> void:
	if _head == null or not is_instance_valid(_head) or _root == null or not _root.visible:
		return
	_aim_wait -= delta
	if _aim_wait <= 0.0:
		_aim_wait = AIM_EVERY
		var i := _bay_with("turret")
		_aim_at = Catalog.bay_turn(i) + PI
		var nest := bay_spot(i)
		var least := Catalog.tier_stat("turret", "range", tier_of("turret"), 18.0)
		if powered() and zombies is Dictionary:
			for one: Variant in zombies.values():
				if not is_instance_valid(one) or one.get("dead") == true:
					continue
				var off: Vector3 = _zone.to_local(one.global_position) - nest
				if off.length() < least:
					least = off.length()
					_aim_at = atan2(off.x, off.z) - _yaw
	var station := _head.get_parent() as Node3D
	_head.rotation.y = rotate_toward(_head.rotation.y, _aim_at - station.rotation.y, AIM_TURN * delta)


func _clear_view() -> void:
	if _root and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_core = null
	_head = null


func _station_near(here: Vector3) -> String:
	for i in Catalog.BAYS:
		var held := bay_of(i)
		if held.is_empty():
			continue
		var off := here - bay_spot(i)
		if Vector2(off.x, off.z).length() <= Catalog.STATION_REACH and absf(off.y) < Catalog.REACH_UP:
			return String(held["kind"])
	return ""


func _near_gate(here: Vector3) -> bool:
	_survey()
	var gate := _at + Vector3(0, _gate_y, Catalog.COMPOUND).rotated(Vector3.UP, _yaw)
	return here.distance_to(gate) <= Catalog.GATE_REACH


func _garage_pad() -> Vector3:
	var i := _bay_with("garage")
	return bay_spot(i) if i >= 0 else Vector3.INF


func _turret_at() -> Vector3:
	var i := _bay_with("turret")
	return bay_spot(i) if i >= 0 else Vector3.INF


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
