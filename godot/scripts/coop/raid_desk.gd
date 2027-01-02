extends RefCounted
## The dedicated server's say in how players hurt each other and each other's bases. Anybody can be
## fought anywhere: there is no safe place. Whoever has just arrived is let be until they have
## looked about them or fire themselves, clan mates cannot hurt each other, and whoever rides a pod
## or fights a match is out of it.
##
## A base can be raided whether its owner is there or not. While they are, their game hears what was
## hit, as it does for infected. While they are away the book of bases has it.

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Fights := preload("res://scripts/coop/open_fights.gd")

const TOLD_AGAIN := 20.0  # Seconds before an owner hears of the same raid again.
const ANGRY_FOR := 45.0  # Seconds that the guns of a base remember who struck it.
const TURRET_HURT: Array[float] = [5.0, 7.0, 9.0, 10.5, 12.0]  # Health for each shot that lands on a raider.
const NEST_UP := 3.6
const TURRET_WOUND := 1.6

var desk: Node  # shared_desk.gd
var host: Node
var zone: Node3D

var _clock := 0.0
var _purses: Dictionary[int, Dictionary] = {}  # Who -> what they may still deal out.
var _angry: Dictionary = {}  # Whose base -> {who: until}
var _told: Dictionary = {}  # Whose base -> when its owner was last told of a raid.
var _guns: Dictionary[Vector2i, float] = {}  # Whose base and in which bay -> when that turret may fire again.


func setup(shared: Node) -> void:
	desk = shared
	host = shared.host
	zone = shared.zone


func arrived(rec: Dictionary) -> void:
	rec["let_be"] = _clock + Fights.LET_BE


func gone(id: int) -> void:
	_purses.erase(id)
	for whose: int in _angry:
		_angry[whose].erase(id)


func renamed(from: int, to: int) -> void:
	for kept: Dictionary in [_angry, _told]:
		if kept.has(from):
			kept[to] = kept[from]
			kept.erase(from)


func forget_base(whose: int) -> void:
	_angry.erase(whose)
	_told.erase(whose)
	for gun: Vector2i in _guns.keys():
		if gun.x == whose:
			_guns.erase(gun)


# Players

func hit(rec: Dictionary, data: Dictionary) -> void:
	rec["let_be"] = 0.0
	var other: Dictionary = host._by_id.get(int(data["to"]) if ClanPass.number(data.get("to")) else 0, {})
	if other.is_empty() or other == rec or not ClanPass.number(data.get("d")) or not _can_fight(rec) or not _can_fight(other):
		return
	if other.get("let_be", 0.0) > _clock or Rules.allied(desk.known_rows(), rec.get("uid", ""), other.get("uid", "")):
		return
	if rec["body"].global_position.distance_to(other["body"].global_position) > Fights.FURTHEST:
		return
	var dealt := Fights.allow(_purses.get_or_add(int(rec["id"]), {}), float(data["d"]), _clock)
	if dealt > 0.0:
		host.hurt_player(other, dealt, rec)


func _can_fight(rec: Dictionary) -> bool:
	if not is_instance_valid(rec.get("body")) or rec.get("downed", false) or desk.matches.spared(int(rec["id"])):
		return false
	# Whoever has a seat in a pod is held in it, and a slow game shows them there a while longer.
	return host.tunnel_transit.desk.ride_of(int(rec["id"])).is_empty() and rec.get("pod_due", {}).is_empty()


# Bases

func strike(rec: Dictionary, data: Dictionary) -> void:
	rec["let_be"] = 0.0
	var whose := int(data["to"]) if ClanPass.number(data.get("to")) else 0
	var base: Node3D = desk.walls.standing.get(whose)
	if base == null or not _can_fight(rec) or data.get("rows") is not Array:
		return
	if not Rules.raidable(base.row) or rec.get("uid", "") == "" or Rules.lets_in(base.row, rec["uid"]):
		return
	if _spot(rec).distance_to(base.core_at()) > Rules.STRIKE_REACH:
		return
	var purse: Dictionary = _purses.get_or_add(int(rec["id"]), {})
	var landed: Array = []
	for row: Variant in (data["rows"] as Array).slice(0, 12):
		if row is not Array or (row as Array).size() != 3 or not Catalog.is_part(row[0]) or not ClanPass.number(row[1]):
			continue
		if base.stage_of(row[0]) == 2 or base.part_hp(row[0]) <= 0.0:
			continue
		var given := Rules.allow(purse, float(row[1]), int(row[2]) == 1 if ClanPass.number(row[2]) else false, _clock)
		if given > 0.0:
			landed.append([row[0], given / Catalog.BITE])
	if landed.is_empty():
		return
	(_angry.get_or_add(whose, {}) as Dictionary)[int(rec["id"])] = _clock + ANGRY_FOR
	WorldStimuli.crash(rec["body"].global_position, 30.0)
	desk.damage(whose, landed, rec["name"])
	if whose > 0 and _clock - float(_told.get(whose, -INF)) > TOLD_AGAIN:
		_told[whose] = _clock
		desk.tell_id(whose, {"op": "ow_base", "do": "raid", "name": rec["name"]})


## The guns of every base know who struck it, and those of a base whose owner is away also see to
## the infected. While the owner is here their own game does that.
func tick(delta: float) -> void:
	_clock += delta
	for whose: int in _angry.keys():
		for id: int in _angry[whose].keys():
			if _angry[whose][id] < _clock:
				_angry[whose].erase(id)
		if _angry[whose].is_empty():
			_angry.erase(whose)
	for whose: int in desk.walls.standing:
		if _angry.has(whose) or whose < 0 and desk.attacks.rows.has(whose):
			_fire(whose, desk.walls.standing[whose])


func _fire(whose: int, base: Node3D) -> void:
	for bay: int in base.live_turrets():
		_fire_one(whose, base, bay)


func _fire_one(whose: int, base: Node3D, bay: int) -> void:
	var gun := Vector2i(whose, bay)
	if _guns.get(gun, 0.0) > _clock:
		return
	var tier := int(base.bay_of(bay)["tier"])
	_guns[gun] = _clock + Catalog.tier_stat("turret", "period", tier)
	var reach := Catalog.tier_stat("turret", "range", tier)
	var nest: Vector3 = base.bay_spot(bay) + Vector3.UP * NEST_UP
	var best: Variant = null
	var least := reach
	for id: int in _angry.get(whose, {}):
		var rec: Dictionary = host._by_id.get(id, {})
		if rec.is_empty() or not _can_fight(rec):
			continue
		var gap := _spot(rec).distance_to(nest)
		if gap < least and _sees(nest, _spot(rec) + Vector3.UP * 1.2, base, bay):
			least = gap
			best = rec
	if best != null:
		host.hurt_player(best, TURRET_HURT[clampi(tier, 1, TURRET_HURT.size()) - 1])
		return
	if whose > 0:
		return
	for zombie: Variant in desk.attacks.rows[whose]["held"].values() if desk.attacks.rows.has(whose) else []:
		if is_instance_valid(zombie) and not zombie.dead:
			var gap := zone.to_local(zombie.global_position).distance_to(nest)
			if gap < least:
				least = gap
				best = zombie
	if best != null:
		host.wound(best, Catalog.tier_stat("turret", "damage", tier) * TURRET_WOUND * base.turret_scale())


func _sees(from: Vector3, to: Vector3, base: Node3D, bay: int) -> bool:
	var ask := PhysicsRayQueryParameters3D.create(zone.to_global(from), zone.to_global(to), 1)
	var nest: String = "b%d" % bay
	var own: Array[RID] = []
	for part: Node in base.find_children("*", "StaticBody3D", true, false):
		if part.get("key") == nest:
			own.append(part.get_rid())
	ask.exclude = own
	return zone.get_world_3d().direct_space_state.intersect_ray(ask).is_empty()


func _spot(rec: Dictionary) -> Vector3:
	return zone.to_local(rec["body"].global_position)
