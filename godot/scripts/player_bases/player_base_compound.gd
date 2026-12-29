extends Node3D
## A compound as it stands in the world: a Base Core, stations in the bays round it, walls and a
## gate. player_bases_manager.gd is the one this player owns, guest_base.gd one that somebody else
## in the same world does, and server_base.gd what the dedicated server keeps of either.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Tag := preload("res://scripts/hud/world_tag.gd")
const Sounds := preload("res://scripts/siege_tactics/siege_parts.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const DRAWN_NEAR := 190.0
const LIGHTS_NEAR := 90.0
const GATE_SLIDE := 0.7  # Seconds.
const AIM_EVERY := 0.2
const AIM_TURN := 4.0  # Radians a second.
const HEARD := 70.0  # Metres.
const FUMES := 0.35  # Seconds between two puffs from something broken.
const STEP_OUT := 1.2  # From the middle of the wall to where somebody is put who was inside.
const UNDER_WHEELS := 5.5  # Metres from the middle of the garage in which a vehicle stands on its floor.
const WALLED_UP := 8.0  # Metres over or under the core. Somebody in a tunnel below is not inside.

var owner_id := "local"
var clan_tag := ""
var shared := false
var banner := false
var trim_i := 0
var accent_i := 0
var gate_locked := true
var shut_down := false  # The generator, by somebody's own hand: no power, and nothing to hear.
var walls_tier := 0
var stash_cash := 0
var stash_scrap := 0
var last_error := ""
## How worn the parts of it are, in percent: Catalog.is_part -> 1 to 100. What is not in here is as new.
var wear: Dictionary = {}
## What infected have done to it that nobody has told its owner yet, on the game that runs them.
var bites: Dictionary = {}
## What lies in front of the broken vault for anybody to take: cash and scrap.
var loose := Vector2i.ZERO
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
var _shown_wear: Dictionary = {}  # Part -> 1 or 2, as it was last drawn.
var _marks: Dictionary[int, Mark] = {}  # bay -> what infected go for there
var _signs: Array[Node3D] = []
var _fume_wait := 0.0


func priced_cash(kind: String, tier: int) -> int:
	return SkillTrees.station_cost(Catalog.cost_cash(kind, tier))


func priced_scrap(kind: String, tier: int) -> int:
	return SkillTrees.station_cost(Catalog.cost_scrap(kind, tier))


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
	shut_down = told["shut_down"]
	walls_tier = told["walls"]
	stash_cash = told["stash_cash"]
	stash_scrap = told["stash_scrap"]
	crew = told["crew"]
	wear = told["wear"]
	loose = Vector2i(told["loose"][0], told["loose"][1])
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


## Whether a place is this base, walls or no walls, with a step to spare round it.
func at_home(spot: Vector3) -> bool:
	if not _planted or absf(spot.y - _at.y) > WALLED_UP:
		return false
	var off := (spot - _at).rotated(Vector3.UP, -_yaw)
	return maxf(absf(off.x), absf(off.z)) < Catalog.COMPOUND + 1.5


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


## Walls that come up must not shut in whoever roamed there until then.
func clear_out(zombies: Array) -> void:
	for zombie: Variant in zombies:
		if not is_instance_valid(zombie) or zombie.dead:
			continue
		var spot := _zone.to_local(zombie.global_position)
		if walls_in(spot):
			zombie.global_position = _zone.to_global(just_outside(spot, STEP_OUT)) + Vector3.UP * 0.05
			zombie.reset_physics_interpolation()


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
		var station := Look.raise_station(String(held["kind"]), int(held["tier"]), trim, accent, self, "b%d" % i)
		station.position = Catalog.bay_offset(i) + Vector3.UP * _tops[i]
		station.rotation.y = Catalog.bay_turn(i)
		station.set_meta("kind", String(held["kind"]))
		station.set_meta("bay", i)
		_root.add_child(station)
		if String(held["kind"]) == "turret":
			_head = station.get_node(^"Head")
			_head.rotation.y = _aim_at - station.rotation.y
	_shown_wear = _worn_parts()
	_raise_walls()
	_mark_bays()
	if banner and not solids_only:
		var flag := Look.raise_banner(trim, accent, clan_tag)
		flag.position = Vector3(-3.2, _ground.height(-3.2, -3.2), -3.2)
		flag.rotation.y = PI * 0.25
		_root.add_child(flag)
	var bunk := Look.raise_bunk(trim)
	bunk.position = Catalog.BUNK + Vector3.UP * _ground.span(Catalog.BUNK, Vector2(1.0, 0.5)).y
	_root.add_child(bunk)


func _raise_walls() -> void:
	var old := _root.get_node_or_null(^"Perimeter")
	if old:
		_root.remove_child(old)
		old.queue_free()
	if walls_tier <= 0:
		return
	var worn := {}
	for part: String in _shown_wear:
		if part.begins_with("w"):
			worn[int(part)] = _shown_wear[part]
	var was: bool = _gate_stood[1] if _gate_stood.size() == 2 and _gate_stood[0] == _at else gate_locked
	var walls := Look.raise_walls(_ground, walls_tier, Catalog.TRIM[trim_i], Catalog.ACCENT[accent_i], gate_locked, was, worn, self)
	_root.add_child(walls)
	if not solids_only:
		_slide(walls.get_node(^"Gate"))
	_gate_stood = [_at, gate_locked]


# Wear and repairs

## 0 for as good as new, 1 for battered and 2 for broken.
func stage_of(part: String) -> int:
	var worn := float(wear.get(part, 0.0))
	return 2 if worn >= 100.0 else 1 if worn >= Catalog.BATTERED else 0


## Whether a station stands here and is not broken.
func works(kind: String) -> bool:
	var i := _bay_with(kind)
	return i >= 0 and stage_of("b%d" % i) < 2


## What a part takes before it breaks, in the hit points of the catalog. 0 if there is no such part.
func part_hp(part: String) -> float:
	if part.begins_with("w"):
		return Catalog.tier_stat("walls", "hp", walls_tier)
	var held := bay_of(int(part))
	return 0.0 if held.is_empty() else Catalog.STATION_HP[int(held["tier"]) - 1]


## How much there is to defend: every tier of everything.
func worth() -> int:
	var sum := walls_tier
	for held: Dictionary in _bays.values():
		sum += int(held["tier"])
	return sum


## In world metres.
func part_spot(part: String) -> Vector3:
	var i := int(part)
	if part.begins_with("b"):
		return bay_spot(i)
	var spot := _at + Catalog.section_offset(i).rotated(Vector3.UP, _yaw)
	spot.y = Places.height_at(spot.x, spot.z)
	return spot


## The broken or open sections, as the middle of the gap in world metres and which way is out.
func gaps() -> Array[Array]:
	var found: Array[Array] = []
	if walls_tier > 0:
		for i in Catalog.SECTIONS:
			if stage_of("w%d" % i) == 2 or i == Catalog.GATE and not gate_locked:
				found.append([part_spot("w%d" % i), Catalog.section_out(i).rotated(Vector3.UP, _yaw)])
	return found


## What infected go for in the bays that still work.
func marks() -> Array[Mark]:
	var found: Array[Mark] = []
	for i: int in _marks:
		if not bay_of(i).is_empty() and stage_of("b%d" % i) < 2:
			found.append(_marks[i])
	return found


func is_absent() -> bool:
	return false


## What a player here did to it. Nobody breaks what is their own.
func struck(_part: String, _amount: float, _blow: StringName) -> void:
	pass


func take_bite(part: String, amount: float) -> void:
	bites[part] = float(bites.get(part, 0.0)) + amount


## What it costs to make one part as new, or all of them: cash and scrap.
func mend_price(part := "") -> Vector2i:
	var sum := Vector2.ZERO
	for each: String in wear if part == "" else [part]:
		var held := {"kind": "walls", "tier": walls_tier} if each.begins_with("w") else bay_of(int(each))
		if held.is_empty() or int(held["tier"]) <= 0:
			continue
		var share := float(wear.get(each, 0.0)) / 100.0 * Catalog.MEND / (Catalog.SECTIONS if each.begins_with("w") else 1)
		sum += Vector2(priced_cash(held["kind"], held["tier"]), priced_scrap(held["kind"], held["tier"])) * share
	return Vector2i(ceili(sum.x - 0.001), ceili(sum.y - 0.001))


## The worn part that somebody stands at, or "". Of a machine that still runs, only the builder tells.
func _worn_near(here: Vector3) -> String:
	var best := ""
	var least := Catalog.STATION_REACH
	for part: String in wear:
		if part.begins_with("b") and stage_of(part) < 2 or wear[part] < 5.0:
			continue
		var off := here - part_spot(part)
		if absf(off.y) > Catalog.REACH_UP:
			continue
		var gap := Vector2(off.x, off.z).length()
		if part.begins_with("w"):
			# A wall is as near as the nearest bit of it.
			var along := off.rotated(Vector3.UP, -_yaw - int(part) / 7 * PI * 0.5)
			gap = Vector2(maxf(absf(along.x) - Look.PANEL * 0.4, 0.0), along.z).length()
		if gap < least:
			least = gap
			best = part
	return best


## Why the gate cannot be worked, or nothing.
func _gate_trouble() -> String:
	if walls_tier <= 0:
		return "Build walls first"
	return "Repair the gate first" if stage_of("w%d" % Catalog.GATE) == 2 else ""


func part_title(part: String) -> String:
	if part == "w%d" % Catalog.GATE:
		return "Gate"
	return "Wall" if part.begins_with("w") else String(Catalog.spec(bay_of(int(part)).get("kind", "")).get("short", "Station"))


func _worn_parts() -> Dictionary:
	var found := {}
	for part: String in wear:
		if stage_of(part) > 0:
			found[part] = stage_of(part)
	return found


## Draws the wear anew, but only if something is battered or broken now that was not, or the other
## way round. `was` is how worn everything was before, for what can be seen and heard of it.
func _show_wear(was := {}) -> void:
	if not _planted or _root == null:
		return
	if not solids_only:
		_feel_wear(was)
	var now := _worn_parts()
	if now == _shown_wear:
		return
	var walls := func(worn: Dictionary) -> Dictionary:
		var part := {}
		for key: String in worn:
			if key.begins_with("w"):
				part[key] = worn[key]
		return part
	var before: Dictionary = walls.call(_shown_wear)
	_shown_wear = now
	if before != walls.call(now):
		_raise_walls()
	_mark_bays()


func _feel_wear(was: Dictionary) -> void:
	if _player == null or _zone == null or _zone.to_local(_player.global_position).distance_to(_at) > HEARD:
		return
	for part: String in wear:
		if float(wear[part]) < float(was.get(part, 0.0)) + 0.5:
			continue
		var at := _zone.to_global(part_spot(part)) + Vector3.UP * 1.1
		var out := (Catalog.section_out(int(part)) if part.begins_with("w") else Vector3.BACK).rotated(Vector3.UP, _yaw)
		if stage_of(part) == 2:
			Sounds.play("steel", at)
			Sounds.play("plank", at)
			FX.armor_shatter(_zone, at, -out)
			FX.dust(_zone, at - Vector3.UP, 1.4)
		else:
			WorldSfx.play_impact("metal", at)
			FX.armor_spark(_zone, at + out * 0.25, out)


## A sign over each machine that is out of order, and a mark on each for infected to go for.
func _mark_bays() -> void:
	for each in _signs:
		each.queue_free()
	_signs.clear()
	for i in Catalog.BAYS:
		if bay_of(i).is_empty():
			continue
		if not _marks.has(i):
			_marks[i] = Mark.new()
			_marks[i].base = self
			_marks[i].key = "b%d" % i
			add_child(_marks[i])
		# The pump of the garage, because there is nothing in the middle of the pad.
		var off := Vector3(-1.5, 0, -2.3).rotated(Vector3.UP, Catalog.bay_turn(i) + _yaw) if String(bay_of(i)["kind"]) == "garage" else Vector3.ZERO
		_marks[i].position = bay_spot(i) + off
		if stage_of("b%d" % i) == 2 and not solids_only:
			var sign_at := Catalog.bay_offset(i) + Vector3.UP * (_tops[i] + 2.5)
			_signs.append(Tag.over(_root, "BROKEN", sign_at, preload("res://scripts/hud/ui_kit.gd").BAD))
	if _head and is_instance_valid(_head):
		_head.rotation.x = 0.0 if works("turret") else 0.42


## Whatever is broken smokes.
func _smoke(delta: float) -> void:
	_fume_wait -= delta
	if _fume_wait > 0.0 or _signs.is_empty() or _root == null or not _root.visible:
		return
	_fume_wait = FUMES
	var pool := Pool.of(_zone)
	if pool == null or _player == null or _zone.to_local(_player.global_position).distance_to(_at) > HEARD:
		return
	for each in _signs:
		pool.smoke(each.global_position - Vector3.UP * randf_range(0.9, 1.3), Vector3(randf_range(-0.3, 0.3), 0.9, randf_range(-0.3, 0.3)), Color("3A3633"), randf_range(0.12, 0.2), 1.6, 0.4)


## Where infected want to be when they come for a machine. Zombies take it for somebody to bite.
class Mark:
	extends Node3D

	var base: Node3D
	var key := ""

	func take_bite(amount: float) -> void:
		base.take_bite(key, amount)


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
	if not works("turret"):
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
	_signs.clear()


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
	return not shut_down and works("generator")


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
	return int(Catalog.tier_stat("vault", "room", maxi(1, tier_of("vault")), 800.0))


func _pay(cash: int, scrap: int) -> bool:
	if cash <= 0 and scrap <= 0:
		return true
	if trade == null:
		last_error = "No wallet"
		return false
	var money: Vector2i = trade.within_reach()
	if money.x < cash:
		last_error = "Need $%d" % cash
		return false
	if money.y < scrap:
		last_error = "Need %d scrap" % scrap
		return false
	return trade.pay(cash, scrap)
