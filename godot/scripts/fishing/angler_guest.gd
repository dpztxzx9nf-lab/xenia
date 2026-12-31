extends RefCounted
## The rod of another player: it is in their hands, its line runs to where they say, and what they
## land hangs from it. All of it goes by what fishing.gd's told() says, which anybody could have made
## up, so nothing in it is taken as it is.

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const FishMesh := preload("res://scripts/fishing/fish_mesh.gd")
const Rod := preload("res://scripts/fishing/fishing_rod.gd")
const RodPose := preload("res://scripts/fishing/rod_pose.gd")

const HELPS := 9
const READY := 1
const WIND := 2
const FLY := 3
const WAIT := 4
const FIGHT := 5
const SHOW := 6
const BIG := 4.0  # Kilos from where on a second pair of hands is welcome.
const REACH := 110.0

var phase := 0
var helps := 0  # Whose line they have a hand on.
var _home: Node  # fishing.gd
var _id := 0
var _body: Node3D
var _rod: Rod
var _hold := RodPose.Hold.new()
var _end := Vector3.ZERO
var _goal := Vector3.ZERO
var _tension := 0.0
var _lean := 0.0
var _fish := ""
var _kilos := 1.0
var _sick := false
var _shown: MeshInstance3D
var _splash := 0.0
var _age := 0.0


func _init(fishing: Node, id: int, body: Node3D) -> void:
	_home = fishing
	_id = id
	_body = body


func place() -> Vector3:
	return _body.global_position if is_instance_valid(_body) else Vector3.INF


func wants_help() -> bool:
	return phase == FIGHT and _kilos >= BIG


## What fishing.gd's on_the_line() says, for theirs.
func on_the_line() -> Array:
	if phase not in [FIGHT, SHOW] or _fish == "" or _rod == null:
		return []
	var stands: Vector3 = _home.zone.to_local(place())
	if phase == SHOW:
		var seen := is_instance_valid(_shown)
		return [_shown.position if seen else _end, 0.0, true, _kilos, _sick, stands, _shown.basis.z * 0.5 if seen else Vector3.ZERO]
	return [_end, 1.0 if _goal.y - _level() > 0.15 else 0.5 if _tension > 0.4 else 0.0, false, _kilos, _sick, stands, Vector3.ZERO]


## False once the rod is put away.
func hear(said: Variant, delta: float) -> bool:
	if said is not Array or said.is_empty() or not is_instance_valid(_body) or not ClanPass.number(said[0]):
		return false
	var before := phase
	phase = int(said[0])
	helps = 0
	if phase == HELPS:
		helps = int(said[1]) if said.size() > 1 and ClanPass.number(said[1]) else 0
		_put_away()
		return true
	if said.size() < 11 or phase < READY or phase > SHOW or not range(1, 8).all(func(i: int) -> bool: return ClanPass.number(said[i])):
		return false
	_age = _age + delta if phase == before else 0.0
	_goal = Vector3(said[1], said[2], said[3])
	_tension = clampf(said[4], 0.0, 1.2)
	_lean = clampf(said[5], -1.0, 1.0)
	var all := Catalog.order()
	_fish = all[int(said[6])] if int(said[6]) >= 0 and int(said[6]) < all.size() else ""
	_kilos = clampf(said[7], 0.05, 600.0)
	_sick = ClanPass.number(said[10]) and int(said[10]) == 1
	if phase != before:
		_change(before, said[8])
	if place().distance_to(_home.player.global_position) > REACH:
		_put_away()
		return true
	if _rod == null:
		_take_out()
	_rod.tie(Catalog.BAITS[clampi(int(said[9]), 0, Catalog.BAITS.size() - 1)] if ClanPass.number(said[9]) else "worm")
	_show(delta)
	return true


func _change(before: int, key: Variant) -> void:
	if before == 0 or before in [READY, WIND]:
		_end = _goal
	if phase in [FIGHT, SHOW] and key is String and key.length() < 40:
		_home.waters.take(key)
	if phase == WAIT and before == FLY:
		_home.shadows.splash(_goal, 0.3, false)
	if phase == SHOW and _fish != "":
		var legend: String = key if key is String and Catalog.LEGENDS.has(key) and Catalog.LEGENDS[key]["fish"] == _fish else ""
		if legend != "" or Catalog.is_trophy(_fish, _kilos):
			_home._tell_all(_home.world._survivor_name(_id), _fish, _kilos, legend)


func _take_out() -> void:
	_rod = Rod.new()
	_home.add_child(_rod)
	_body.humanoid.burden = RodPose.hold_it.bind(_rod.rod, _hold)


func _put_away() -> void:
	if _rod == null:
		return
	_rod.queue_free()
	_rod = null
	_drop_fish()
	if is_instance_valid(_body) and is_instance_valid(_body.humanoid):
		_body.humanoid.burden = Callable()


func free_all() -> void:
	_put_away()


func _drop_fish() -> void:
	if is_instance_valid(_shown):
		_shown.queue_free()
	_shown = null


func _show(delta: float) -> void:
	var zone: Node3D = _home.zone
	var part := 1.0 - exp(-delta * 14.0)
	_end = _end.lerp(_goal, part) if _end.distance_to(_goal) < 30.0 else _goal
	match phase:
		READY:
			_hold.ease_to(0.62, 0.0, 0.0, 0.0, delta)
		WIND:
			_hold.ease_to(0.9, 0.0, -1.0, 0.0, delta)
		FLY:
			_hold.ease_to(0.3, 0.0, 1.0 if _age < 0.28 else 0.0, 0.0, delta)
		WAIT:
			_hold.ease_to(0.45, 0.0, 0.0, 0.0, delta)
		FIGHT:
			_hold.ease_to(0.95 + 0.25 * _tension, _lean, 0.0, _tension, delta)
			_hold.turn += delta * 6.0
		SHOW:
			_hold.ease_to(0.30, 0.42, 0.0, 0.0, delta)
	_rod.wind(_hold.turn)
	if phase in [READY, WIND]:
		_rod.bend(_rod.tip() + Vector3.DOWN, 0.03)
		_rod.hang(Time.get_ticks_msec() * 0.001)
		_drop_fish()
		return
	var end := zone.to_global(_end)
	_rod.bend(end, {FIGHT: 0.25 + _tension * 0.85, SHOW: 0.2}.get(phase, 0.06))
	_rod.string_to(end, 0.35 if phase == WAIT else 0.05, _tension)
	_rod.lure.visible = phase in [FLY, WAIT]
	_rod.lure.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 2.5), end)
	_show_catch(delta)


func _show_catch(delta: float) -> void:
	_splash -= delta
	if phase == FIGHT and _splash <= 0.0 and _tension > 0.3:
		_splash = 0.7
		_home.shadows.splash(Vector3(_end.x, _end.y, _end.z), clampf(0.3 + _kilos * 0.03, 0.3, 1.0), _kilos > 3.0 and randf() < 0.4)
	var leaps := phase == FIGHT and _fish != "" and _goal.y - _level() > 0.15
	if _fish == "" or phase != SHOW and not leaps:
		_drop_fish()
		return
	if _shown == null:
		_shown = FishMesh.fish(_fish, _kilos, _sick)
		_home._stage.add_child(_shown)
	var long := Catalog.length_of(_fish, _kilos)
	var facing: Basis = _home.zone.global_basis.inverse() * _body.global_basis.orthonormalized()
	if phase == SHOW and _kilos >= _home.LAY_DOWN:
		_shown.basis = (facing * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5)).scaled_local(Vector3.ONE * long)
		_shown.position = _end
		FishMesh.move(_shown, 1.5 * exp(-_age), 12.0)
	elif phase == SHOW:
		var hang := facing * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)
		_shown.basis = hang.scaled_local(Vector3.ONE * long)
		_shown.position = _end + hang.z * long * 0.48
		FishMesh.move(_shown, 0.25 + 2.0 * exp(-_age), 14.0)
	else:
		_shown.position = _end
		_shown.basis = (facing * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, 0.5)).scaled_local(Vector3.ONE * long)
		FishMesh.move(_shown, 2.4, 17.0)


func _level() -> float:
	var water: Dictionary = _home.waters.at(_goal.x, _goal.z)
	return water.get("level", _goal.y)
