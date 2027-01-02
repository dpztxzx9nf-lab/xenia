extends RefCounted
## One night on which people come for a base instead of a horde: a crew of raiders in a truck. They
## park a stone's throw away, keep whoever is on the wall busy, set a charge at a section and go for
## what the base keeps its things in. What they take they carry back to the truck in a bag, and it is
## only lost once the truck has left with it. Too many of them down, and the rest run for it.
##
## base_siege.gd says when they come, and has one of these for each. It runs where the infected are
## run. The raiders themselves are raiders/raider_npc.gd: who sees a target fights as they do
## anywhere, see `order` for all the rest.
##
## All places are in world metres.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Tactics := preload("res://scripts/player_bases/night_tactics.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const Sounds := preload("res://scripts/raiders/raider_sounds.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")

## The order is sent to other players, so only ever add to the end.
enum Stage { ROAD, WORK, OFF, STAYS }

const FIRST := 2  # Nights a base has to have held before anybody thinks it is worth the trip.
const EVERY := 3  # Every so many nights it is them and not a horde.
const RICH := 24  # Tiers of anything.
const LEAST := 3
const MOST := 6
const ROLES: Array[int] = [Meshes.Role.BREACHER, Meshes.Role.RIFLEMAN, Meshes.Role.SCOUT, Meshes.Role.RIFLEMAN, Meshes.Role.SCOUT, Meshes.Role.BREACHER]
const CHARGES := 2  # And one more in a full truck.

const DRIVE := 14.0  # Seconds of the way that can be seen.
const LANE := 118.0  # Metres.
const PARKS: Array[float] = [56.0, 50.0, 62.0, 68.0, 44.0]  # Metres from the core.
const TURNS_IN := 13.0  # Metres of the bend with which it comes to stand broadside.
const TRUCK := Vector3(2.1, 1.7, 4.8)
const CLEAR_OF := 9.0  # Metres that nobody may be from where it parks.

const SEEN := 170.0
const AWAY_FOR := 6.0
const ALONE := 75.0  # Seconds they need for all of it with nobody there to stop them.
const FELL_EVERY := 26.0  # Seconds in which each tier of a turret gets one of them, unseen.
const MOST_TIME := 330.0

const REACHES := 1.35  # Metres from the middle of the wall to whoever works at it.
const PLANTS := 4.0
const FUSE := 14.0
const BLAST := 6.0
const HURTS := 62.0
const FORCE := 340.0  # Against the health of a section. The best walls take two.
const BESIDE := 0.25  # And this share of it against the ones beside it.
const MOST_AT_ONCE := 400.0  # Blows in one row, see `suffer` in player_bases_manager.gd.
const PULL_REACH := 3.0
const BACK_OFF := 8.5
const TAKES := 11.0
const TAKE_REACH := 3.3
const HANDS := 2  # So many go in. The rest cover them.
const BOARDS := 3.4
const DUST := 4.0
const WAITS := 16.0  # Seconds that the truck waits for the others once the first is in.
const TOO_CLOSE := 7.5  # Metres to a person at which even the one with the charge turns to them.
const LIES := 900.0
const LINGER := 40.0
const SHOT_WEAR := 8.0  # What a round does to a turret, in blows of an infected.
const POST := 29.0  # Metres from the core to where they cover the others from.

const WORTH := Vector2i(150, 45)  # In the truck they leave behind, and for each of them.
const SCRAP := Vector2i(40, 14)

var id := 0
var whose := 0
var night := 0
var size := LEAST
var stage := Stage.ROAD
var age := 0.0  # Seconds in this stage. On the road it counts up to nothing.
var stop := Vector3.INF
var side := 0.0  # From where, as the angle round the core.
var hand := 1.0  # To which side of its way it stands.
var section := -1  # Where the charge is, or is to be.
var fuse := 0.0
var blasts := 0
var bag := Vector3.INF  # Where it lies.
var carrier := 0  # Or who has it, as raider_id.
var loot := false  # In the truck.
var open := false  # The truck they left has been searched.
var over := false
var news := false

var siege: RefCounted  # base_siege.gd
var raiders: Node3D  # raider_manager.gd, or how the server runs them.
var squad: RefCounted  # raider_crew.gd
var charges := CHARGES

var _solid: StaticBody3D
var _up := 0  # How many are still on their feet, also while none of them is in the scene.
var _due: Array[int] = []  # Roles of those who still have to get out.
var _aboard := 0
var _born := 0.0
var _away := 0.0
var _alone := 0.0
var _felled := 0.0
var _planted := 0.0
var _bag_was := Vector3.ZERO  # Where whoever has it was seen last.
var _taken := 0.0
var _boarding := 0.0
var _dust := 0.0  # Seconds until they know what the charge did. The owner's game has to say so.
var _flees := false
var _shunned: Dictionary[int, bool] = {}  # Sections where a charge was pulled.
var _late: Dictionary[int, float] = {}  # Who -> how long they have been on their way to something.
var _said := ""
var _dice := RandomNumberGenerator.new()


## `worth` is what they can see standing there from the road.
static func size_for(nights: int, hands: int, worth := 0) -> int:
	return clampi(LEAST + int(nights >= 4) + int(nights >= 9) + int(worth >= RICH) + maxi(hands - 1, 0), LEAST, MOST)


## Whether it is their night. The same in every game, so that the board at the core can say so.
static func comes(core: Vector3, on_night: int, held: int) -> bool:
	return held >= FIRST and posmod(on_night + roundi(core.x / 8.0) + roundi(core.z / 8.0) * 5, EVERY) == 0


func setup(of: RefCounted, base: Node3D, who: int, on_night: int, hands: int, number := -1) -> void:
	siege = of
	raiders = of.raiders
	whose = who
	night = on_night
	_dice.randomize()
	size = size_for(base.nights_held, hands, base.worth())
	_up = size
	charges = CHARGES + int(size >= 5)
	squad = raiders.spare_crew(number)
	squad.join(self)


func zone() -> Node3D:
	return siege.attacks.zone


func left() -> int:
	return _up


func living() -> Array:
	return squad.members.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.dead) if squad else []


# The night, a few times a second

## `people` are all players, in world metres. `eta` is how long until they are there.
func tick(base: Node3D, step: float, people: Array, eta: float) -> void:
	if over:
		return
	age += step
	match stage:
		Stage.ROAD:
			if eta > DRIVE:
				return
			if not stop.is_finite():
				_pick_lane(base, people)
				age = -eta
			if age >= 0.0:
				_turn(Stage.WORK)
				if raiders._bare:
					_solid = solid(zone(), stop, side, hand)  # Elsewhere base_crew_show.gd puts it there.
				_due.assign(range(size).map(func(i: int) -> int: return ROLES[i % ROLES.size()]))
		Stage.WORK:
			_work(base, step, people)
		Stage.OFF:
			over = age > DRIVE
		Stage.STAYS:
			over = age > (LINGER if open else LIES)
	if over:
		_dismiss()  # Also when only the truck was left, or the server keeps walking into it.
	var words := JSON.stringify([stage, section, fuse > 0.0, blasts, carrier, bag.is_finite(), loot, _aboard, _flees, open, stop.is_finite(), _due.size(), _up])
	if words != _said:
		_said = words
		news = true


func _turn(to: Stage) -> void:
	stage = to
	age = 0.0


## From where the way in is clear, at an angle near the one that was called. A truck cannot come
## through a house.
func _pick_lane(base: Node3D, people: Array) -> void:
	var core: Vector3 = base.core_at()
	var best := INF
	for n in 11:
		var turn := side + ceilf(n * 0.5) * (1.0 if n % 2 else -1.0) * TAU / 26.0
		for out: float in PARKS:
			var at := _on_ground(core + Vector3(cos(turn), 0.0, sin(turn)) * out)
			for way: float in [1.0, -1.0]:
				var bad := n * 0.6 + absf(out - PARKS[0]) * 0.12 + _trouble(at, turn, way)
				if people.any(func(who: Vector3) -> bool: return _flat(who, at) < CLEAR_OF):
					bad += 40.0
				if siege.attacks.host_built(at):
					bad += 200.0
				if bad < best:
					best = bad
					stop = at
					hand = way
					side = turn
			if best < n * 0.6 + 0.2:
				return


## How much stands in the way of a truck there.
func _trouble(at: Vector3, turn: float, way: float) -> float:
	var bad := 0.0
	if at.y < siege.Hordes.SHORE:
		return 500.0
	var ends := [at + _along(turn, way) * 2.4, at - _along(turn, way) * 2.4]
	bad += absf(Places.height_at(ends[0].x, ends[0].z) - Places.height_at(ends[1].x, ends[1].z)) * 6.0
	var before := Vector3.INF
	var space := zone().get_world_3d().direct_space_state
	for i in 13:
		var spot := place(i / 12.0, at, turn, way, false)
		if spot.y < siege.Hordes.SHORE:
			bad += 30.0
		if before.is_finite():
			bad += maxf(0.0, absf(spot.y - before.y) / maxf(_flat(spot, before), 1.0) - 0.35) * 40.0
			if siege.attacks.host.hold_ready(spot) and siege.attacks.host.hold_ready(before):
				var out := (spot - before).cross(Vector3.UP).normalized()
				for aside: float in [-1.0, 0.0, 1.0]:
					var from := before + out * aside + Vector3.UP * 0.9
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(zone().to_global(from), zone().to_global(spot + out * aside + Vector3.UP * 0.9), 1)).is_empty():
						bad += 9.0 if i > 4 else 4.0
		before = spot
	return bad


static func _along(turn: float, way: float) -> Vector3:
	return Vector3(-sin(turn), 0.0, cos(turn)) * way


## Where the truck is, `share` of its way in, from where it is first seen to where it stands. It
## drives off the other way round.
static func place(share: float, at: Vector3, turn: float, way: float, leaving: bool) -> Vector3:
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var far := at + out * LANE + _along(turn, way) * (22.0 if leaving else -22.0)
	var bend := at + _along(turn, way) * (TURNS_IN if leaving else -TURNS_IN)
	var u := clampf(share, 0.0, 1.0)
	var spot := far.lerp(bend, u).lerp(bend.lerp(at, u), u)
	return _on_ground(spot)


## Its share of the way after so long. It brakes, and pulls away.
static func share_of(on_stage: Stage, seconds: float) -> float:
	match on_stage:
		Stage.ROAD:
			return 1.0 - pow(clampf(-seconds / DRIVE, 0.0, 1.0), 1.6)
		Stage.OFF:
			return 1.0 - pow(clampf(seconds / DRIVE, 0.0, 1.0), 1.7)
	return 1.0


## Which way it points when it stands.
static func heading(turn: float, way: float) -> Vector3:
	return _along(turn, way)


static func solid(ground: Node3D, at: Vector3, turn: float, way: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "CrewTruck"
	body.collision_layer = 1
	body.collision_mask = 0
	for part: Array in [[Vector3(0, 0.75, 0), Vector3(1.9, 0.9, 4.7)], [Vector3(0, 1.5, -0.35), Vector3(1.7, 0.75, 1.9)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		shape.shape = box
		shape.position = part[0]
		body.add_child(shape)
	ground.add_child(body)
	body.transform = standing(at, heading(turn, way))
	return body


## On its wheels on that ground, with its nose that way.
static func standing(at: Vector3, nose: Vector3) -> Transform3D:
	var front := _on_ground(at + nose * 1.55)
	var back := _on_ground(at - nose * 1.55)
	var out := nose.cross(Vector3.UP).normalized() * 0.8
	var tilt := _on_ground(at + out) - _on_ground(at - out)
	var ahead := (front - back).normalized()
	var up := tilt.cross(ahead).normalized()
	return Transform3D(Basis.looking_at(ahead, up if up.y > 0.0 else -up), (front + back) * 0.5)


static func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, Places.height_at(at.x, at.z), at.z)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _work(base: Node3D, step: float, people: Array) -> void:
	for one: Node3D in squad.members:
		one.busy_hands = false
		one.mark = Vector3.INF
	var core: Vector3 = base.core_at()
	var seen := people.any(func(who: Vector3) -> bool: return _flat(who, core) < SEEN)
	_away = 0.0 if seen else _away + step
	if _away > AWAY_FOR:
		_go_unseen(base, step)
		return
	if not _due.is_empty():
		_get_out(step)
		return
	var here := living()
	_up = here.size()
	if _up == 0:
		if _aboard > 0:
			_drive_off()
		else:
			_leave_truck()
		return
	_dust = maxf(0.0, _dust - step)
	_burn(base, step, people)
	_mind_bag(here)
	if section < 0 and _dust <= 0.0 and base.gaps().is_empty() and base.walls_tier > 0 and charges > 0 and not _flees:
		section = _pick_section(base, people)
	var beaten := _up + _aboard <= size / 3 or charges <= 0 and fuse <= 0.0 and _dust <= 0.0 and not _way_in(base)
	if not _flees and (beaten and not _has_bag() or age > MOST_TIME):
		_flees = true
		squad.say(Sounds.Bark.CALL_OFF)
	if _aboard > 0:
		_boarding += step
		if _boarding > WAITS:
			_drive_off()


func _has_bag() -> bool:
	return carrier != 0 or bag.is_finite() or loot


## One after the other, by the doors.
func _get_out(step: float) -> void:
	_born -= step
	if _born > 0.0:
		return
	_born = 0.45
	var role: int = _due.pop_front()
	var n: int = squad.members.size()
	var way := _along(side, hand)
	var out := Vector3(cos(side), 0.0, sin(side))
	# On the far side of it, where nobody on the wall has them in their sights yet.
	var at := _on_ground(stop + way * (1.6 - 1.3 * n) + out * (2.0 + 0.5 * (n % 2)))
	var one: Node3D = raiders.enlist(squad, role, _dice.randi_range(0, 1) + n, zone().to_global(at + Vector3.UP * 0.05), atan2(out.x, out.z))
	squad.roles.append(role)
	squad.numbers.append(one.number)
	squad.spot = Vector2(at.x, at.z)
	squad.way_home = Vector2(stop.x + out.x * 260.0, stop.z + out.z * 260.0)
	squad.calm()
	if _due.is_empty():
		squad.say(Sounds.Bark.MOVE_IN)


## Nobody is near to see it. The guns get some of them, and the rest take what they came for.
func _go_unseen(base: Node3D, step: float) -> void:
	var rest := living().size() + _due.size()
	if _aboard > 0 or _flees and rest > 0:
		# They were on their way out already, so nothing keeps the rest from getting in.
		loot = loot or carrier != 0
		_aboard += rest
		_due.clear()
		_put_away()
		_drive_off()
		return
	if not squad.members.is_empty():
		_up = living().size()
		_due.assign(living().map(func(one: Node3D) -> int: return one.role))
		_put_away()
		if carrier != 0:
			carrier = 0
			bag = _on_ground(base.core_at())
	elif _due.is_empty():
		_up = 0
	else:
		_up = _due.size()
	if _up <= 0:
		_leave_truck()
		return
	_alone += step
	_burn(base, step, [])
	var guns := 0
	for bay: int in base.live_turrets():
		guns += int(base.bay_of(bay)["tier"])
	_felled += guns * step / FELL_EVERY
	if _felled >= 1.0:
		_felled -= 1.0
		_due.pop_back()
	if _alone > ALONE * 0.4 and base.gaps().is_empty() and base.walls_tier > 0:
		_blow(base, maxi(_pick_section(base, []), 0), [])
	if _alone > ALONE and not _due.is_empty():
		loot = true
		_aboard = _due.size()
		_due.clear()
		_drive_off()


func _put_away() -> void:
	for one: Variant in squad.members:
		if is_instance_valid(one):
			one.remove_from_group("zombies")
			raiders.raiders.erase(one)
			one.queue_free()
	squad.members.clear()
	squad.roles.clear()
	squad.numbers.clear()


## It stands there with nobody to drive it, and others may be sent out in their place.
func _leave_truck() -> void:
	carrier = 0
	bag = Vector3.INF
	fuse = 0.0
	section = -1
	_turn(Stage.STAYS)
	squad.leave()
	squad = null


func _drive_off() -> void:
	section = -1
	fuse = 0.0
	carrier = 0
	bag = Vector3.INF
	if _solid:
		_solid.queue_free()
		_solid = null
	_turn(Stage.OFF)
	# Whoever has not made it runs for the hills.
	squad.plan = null
	squad.calm()
	squad = null


## It is over, or the base has gone.
func quit() -> void:
	over = true
	_dismiss()


func _dismiss() -> void:
	if _solid:
		_solid.queue_free()
		_solid = null
	if squad:
		_put_away()
		squad.leave()
		squad = null


# The charge

func _way_in(base: Node3D) -> bool:
	return base.walls_tier <= 0 or not base.gaps().is_empty()


## The side they came to, rather the gate, and rather where nobody waits for them.
func _pick_section(base: Node3D, people: Array) -> int:
	var best := -1
	var least := INF
	for i in Catalog.SECTIONS:
		if _shunned.has(i) and _shunned.size() < Catalog.SECTIONS or i != base.gate_at() and not Tactics.can_land(base, i):
			continue
		var at: Vector3 = base.part_spot("w%d" % i)
		var bad := _flat(at, stop) - float(base.wear.get("w%d" % i, 0.0)) * 0.15
		if i == base.gate_at():
			bad -= 9.0
		if base.burning_side() == i / 7:
			bad += 30.0
		for who: Vector3 in people:
			bad += 9.0 if _flat(who, at) < 6.0 else 0.0
		if bad < least:
			least = bad
			best = i
	return best


## Where the charge sticks, or where whoever sets it kneels.
static func charge_at(base: Node3D, i: int, off := 0.42) -> Vector3:
	return _on_ground(base.part_spot("w%d" % i) + Catalog.section_out(i).rotated(Vector3.UP, base._yaw) * off)


func _planter() -> Node3D:
	var best: Node3D = null
	for role: int in [Meshes.Role.BREACHER, Meshes.Role.SCOUT, Meshes.Role.RIFLEMAN]:
		for one: Node3D in living():
			if one.role == role and best == null:
				best = one
	return best


func _burn(base: Node3D, step: float, people: Array) -> void:
	if fuse <= 0.0:
		return
	fuse -= step
	if fuse <= 0.0:
		_blow(base, section, people)


func _blow(base: Node3D, at: int, people: Array) -> void:
	fuse = 0.0
	section = -1
	blasts += 1
	_dust = DUST
	var told: Array = []
	for i: int in [at, at - 1, at + 1]:
		if i < 0 or i >= Catalog.SECTIONS or i / 7 != at / 7:
			continue
		var blows := FORCE * (1.0 if i == at else BESIDE) / Catalog.BITE
		while blows > 0.0:
			told.append(["w%d" % i, minf(blows, MOST_AT_ONCE)])
			blows -= MOST_AT_ONCE
	siege.attacks.tell_bites.call(whose, told)
	if people.is_empty():
		return
	var from := charge_at(base, at)
	WorldStimuli.sound(WorldStimuli.Kind.CRASH, zone().to_global(from), 170.0)
	for body: Node3D in raiders.threats():
		var gap := zone().to_local(body.global_position).distance_to(from)
		if gap > BLAST:
			continue
		if raiders.Npc.is_infected(body):
			siege.attacks.wound.call(body, 14.0 * (1.0 - gap / BLAST) + 1.0)
		else:
			raiders.hurt_person(body, HURTS * (1.0 - gap / BLAST) + 4.0, zone().to_global(from))


## Somebody at `spot` has pulled the detonator out. What is left of it is theirs.
func pull(base: Node3D, spot: Vector3, slack := 0.0) -> bool:
	if fuse <= 0.0 or section < 0:
		return false
	var at := charge_at(base, section)
	if at.distance_to(spot) > PULL_REACH + slack or base.walls_in(spot):
		return false
	_shunned[section] = true
	fuse = 0.0
	section = -1
	_planted = 0.0
	siege.spill.call([["c4", 1]], at + Vector3.UP * 0.8, spot)
	squad.say(Sounds.Bark.PULLED)
	return true


# The bag

## Somebody at `spot` has it back. The crew has to go in again for more.
func give_back(spot: Vector3, slack := 0.0) -> bool:
	if not bag.is_finite() or bag.distance_to(spot) > PULL_REACH + slack:
		return false
	bag = Vector3.INF
	return true


func _mind_bag(here: Array) -> void:
	if carrier == 0:
		return
	if here.any(func(one: Node3D) -> bool: return one.raider_id == carrier):
		for one: Node3D in here:
			if one.raider_id == carrier:
				_bag_was = zone().to_local(one.global_position)
		return
	carrier = 0
	bag = _bag_was
	squad.say(Sounds.Bark.BAG_DOWN)


func _fetcher() -> Node3D:
	var best: Node3D = null
	var least := INF
	for one: Node3D in living():
		var gap := _flat(zone().to_local(one.global_position), bag)
		if gap < least:
			least = gap
			best = one
	return best


## Those who go in: whoever is no rifleman, and then the others.
func _goes_in(who: Node3D) -> bool:
	var order := living()
	order.sort_custom(func(a: Node3D, b: Node3D) -> bool: return int(a.role == Meshes.Role.RIFLEMAN) * 1000 + squad.members.find(a) < int(b.role == Meshes.Role.RIFLEMAN) * 1000 + squad.members.find(b))
	return order.find(who) < HANDS


# What each of them does. True if this is all there is to it, and false if they fight for themselves.

func set_on(who: Node3D) -> bool:
	return stage == Stage.WORK and (_flees or carrier == who.raider_id)


func needs(who: Node3D) -> bool:
	if set_on(who) or who.busy_hands:
		return true
	if bag.is_finite():
		return _fetcher() == who
	return _planter() == who if section >= 0 else _goes_in(who)


func order(who: Node3D, step: float) -> bool:
	if stage != Stage.WORK:
		return false
	var base: Node3D = siege.attacks.bases.call().get(whose)
	if not is_instance_valid(base):
		return false
	var at: Vector3 = zone().to_local(who.global_position)
	who.crouched = false
	who.aiming = who.has_target()
	if set_on(who):
		return _to_truck(base, who, at, step)
	if _pressed_close(who, at):
		return false
	if bag.is_finite():
		if _fetcher() == who:
			if _walk(base, who, at, bag, who.trait_row["run"], 1.1):
				carrier = who.raider_id
				_bag_was = at
				bag = Vector3.INF
				squad.say(Sounds.Bark.GOT_IT, who)
			return true
	elif fuse > 0.0:
		var hot := charge_at(base, section)
		if _flat(at, hot) < BACK_OFF:
			var way := (at - hot).slide(Vector3.UP).normalized()
			who._go = zone().to_global(at + way * 5.0)
			who._pace = who.trait_row["run"]
			return true
	elif section >= 0:
		if _planter() == who:
			return _plant(base, who, at, step)
	elif carrier == 0 and _way_in(base) and _goes_in(who):
		return _take(base, who, at, step)
	if who.has_target() and who.target_seen:
		return false
	return _cover(base, who, at)


func _pressed_close(who: Node3D, _at: Vector3) -> bool:
	return who.has_target() and who.target_seen and who.target.global_position.distance_to(who.global_position) < TOO_CLOSE


## Walks there, through a gap if there is a wall in between. True once it is within `near`.
func _walk(base: Node3D, who: Node3D, at: Vector3, to: Vector3, pace: float, near: float) -> bool:
	who._pace = pace
	if _flat(at, to) < near:
		who._go = Vector3.INF
		return true
	var inside: bool = base.walls_in(at)
	if base.walls_tier > 0 and base.walls_in(to) != inside:
		var best: Array = []
		var least := INF
		for gap: Array in base.gaps():
			var far := _flat(at, gap[0]) + _flat(gap[0], to)
			if far < least:
				least = far
				best = gap
		if not best.is_empty():
			var out: Vector3 = best[1] * (1.0 if not inside else -1.0)
			var off: Vector3 = at - best[0]
			var lined := absf(off.dot(out.cross(Vector3.UP))) < 0.8 and off.dot(out) < 3.2
			to = _on_ground(best[0] + out * (-1.7 if lined else 1.9))
	if base.has_method("yard_bars"):
		var walk := to - at
		walk.y = 0.0
		if walk.length() > 0.4:
			var along := walk.normalized()
			for bar: Array in base.yard_bars():
				var bar_at: Vector3 = bar[0]
				var face := Vector3(sin(float(bar[1])), 0.0, cos(float(bar[1])))
				var side := face.cross(Vector3.UP)
				var off := bar_at - at
				off.y = 0.0
				var hit := off.dot(along)
				if hit < 0.4 or hit > walk.length() + 0.6 or absf(off.dot(side)) > 1.9:
					continue
				var left: Vector3 = bar_at + side * 2.3
				var right: Vector3 = bar_at - side * 2.3
				to = _on_ground(left if _flat(at, left) + _flat(left, to) <= _flat(at, right) + _flat(right, to) else right)
				break
	who._go = zone().to_global(to)
	return false


func _plant(base: Node3D, who: Node3D, at: Vector3, step: float) -> bool:
	var post := charge_at(base, section, REACHES)
	if not _walk(base, who, at, post, who.trait_row["run"], 0.65):
		_planted = 0.0
		_late[who.raider_id] = float(_late.get(who.raider_id, 0.0)) + step
		if _late[who.raider_id] > 40.0:
			_late.erase(who.raider_id)
			_shunned[section] = true
			section = -1
		return true
	who.crouched = true
	who.busy_hands = true
	who._face(zone().global_basis * (charge_at(base, section) - at))
	_planted += step
	if _planted >= PLANTS:
		_planted = 0.0
		_late.erase(who.raider_id)
		charges -= 1
		fuse = FUSE
		squad.say(Sounds.Bark.CHARGE_SET, who)
	return true


func _take(base: Node3D, who: Node3D, at: Vector3, step: float) -> bool:
	var prize: String = siege.prize_of(base)
	if prize == "":
		_flees = true
		return true
	var spot: Vector3 = base.part_spot(prize)
	if not _walk(base, who, at, spot, who.trait_row["run"] * 0.9, TAKE_REACH):
		return true
	who.crouched = true
	who.busy_hands = true
	who._face(zone().global_basis * (spot - at))
	_taken += step
	if _taken >= TAKES:
		_taken = 0.0
		carrier = who.raider_id
		_bag_was = at
		squad.say(Sounds.Bark.GOT_IT, who)
	return true


func _to_truck(base: Node3D, who: Node3D, at: Vector3, _step: float) -> bool:
	var pace: float = who.trait_row["run"] * (0.78 if carrier == who.raider_id else 1.0)
	if not _walk(base, who, at, stop, pace, BOARDS):
		return true
	if carrier == who.raider_id:
		carrier = 0
		loot = true
		_flees = true  # That is all they came for.
	_aboard += 1
	_up = maxi(_up - 1, 0)
	var n: int = squad.members.find(who)
	squad.members.remove_at(n)
	squad.roles.remove_at(n)
	squad.numbers.remove_at(n)
	who.remove_from_group("zombies")
	raiders.raiders.erase(who)
	who.queue_free()
	return true


## From out there they keep the wall under fire, and the guns on it.
func _cover(base: Node3D, who: Node3D, at: Vector3) -> bool:
	var n: int = maxi(squad.members.find(who), 0)
	var core: Vector3 = base.core_at()
	var guns: Array = base.live_turrets()
	var hunt_gun := not guns.is_empty() and float(who.trait_row["reach"]) > 25.0
	var post: Vector3
	if hunt_gun:
		# Cover from the gun's side of the walls, so the mast is in view.
		var bay: int = guns[n % guns.size()]
		var out: Vector3 = (base.bay_spot(bay) - core).slide(Vector3.UP)
		if out.length() < 0.4:
			out = Vector3(cos(side), 0.0, sin(side))
		else:
			out = out.normalized()
		post = _on_ground(core + out * (POST + n * 1.5) + out.cross(Vector3.UP) * (float(n) - 1.0) * 2.2)
	else:
		var turn: float = side + (n - squad.members.size() * 0.5) * 0.34
		post = _on_ground(core + Vector3(cos(turn), 0.0, sin(turn)) * (POST + n * 1.5))
	if not _walk(base, who, at, post, who.trait_row["run"] * 0.8, 1.6):
		if who._stuck < 2.5:
			return true
		who._go = Vector3.INF
	who._face(zone().global_basis * (core - at))
	who.aiming = true
	# Stand to look: a crouch puts the wall between them and a gun on its mast.
	who.crouched = false
	for bay: int in guns:
		var gun: Vector3 = base.bay_spot(bay) + Vector3.UP * Look.MAST
		if gun.distance_to(at) < float(who.trait_row["reach"]) and who.trait_row["reach"] > 25.0:
			var far := zone().to_global(gun)
			var hit: Dictionary = who._ray(who.eye(), far)
			if hit.is_empty() or _flat(zone().to_local(hit["position"]), gun) < 1.4:
				who.mark = far
				who.mark_part = "b%d" % bay
				return true
	who.crouched = n % 2 == 0 and not hunt_gun
	return true


## A round has gone where the one who fired it wanted it to.
func struck(part: String) -> void:
	siege.attacks.tell_bites.call(whose, [[part, SHOT_WEAR]])


# What they leave

func search(spot: Vector3, slack := 0.0) -> bool:
	if stage != Stage.STAYS or open or _flat(spot, stop) > BOARDS + slack:
		return false
	open = true
	age = 0.0
	siege.spill.call(stash(), stop + Vector3.UP * 1.2, spot)
	return true


## What they had with them, and what they had taken elsewhere.
func stash() -> Array:
	return [["swap", WORTH.x + WORTH.y * size, "army"], ["scrap", SCRAP.x + SCRAP.y * size], ["ammo", 2 + size / 2], ["medkit", 1 + size / 3], ["c4", 1], ["blueprint", 1], siege.gun(), AmmoTypes.found([], ["ap"])]


# For the others

## [id, whose, stage, seconds in it, x and z of where the truck stands, from which side in thousandths,
## to which side it stands, section, seconds left on the charge, blasts, who has the bag, x, y and z of
## where it lies, night, how many came, searched, how many are up, which squad, whether
## the loot is in the truck, how many sit in it, whether they are making off,
## how many have yet to get out, charges they still have, sections where one was pulled, as bits]
func pack() -> Array:
	var lies := bag if bag.is_finite() else Vector3.ZERO
	var at := stop if stop.is_finite() else Vector3.ZERO
	return [id, whose, stage, snappedf(age, 0.1), snappedf(at.x, 0.01), snappedf(at.z, 0.01), roundi(side * 1000.0), int(hand), section if fuse > 0.0 else -1, snappedf(maxf(fuse, 0.0), 0.1), blasts,
		carrier if carrier != 0 else -1 if bag.is_finite() else 0, snappedf(lies.x, 0.01), snappedf(lies.y, 0.01), snappedf(lies.z, 0.01), night, size, int(open), _up, squad.index if squad else -1, int(loot), _aboard, int(_flees), _due.size(), charges, _shunned.keys().reduce(func(all: int, i: int) -> int: return all | 1 << i, 0)]


const PARTS := 26


static func checked(told: Variant) -> Array:
	if told is not Array:
		return []
	return (told as Array).slice(0, 8).filter(func(row: Variant) -> bool:
		return row is Array and row.size() == PARTS and row.all(ClanPass.number) and int(row[2]) in Stage.values() and absf(row[4]) < 20000.0 and absf(row[5]) < 20000.0 and int(row[7]) in [-1, 1] and int(row[8]) in range(-1, Catalog.SECTIONS) and absf(row[12]) < 20000.0 and absf(row[13]) < 5000.0 and absf(row[14]) < 20000.0 and int(row[16]) in range(MOST + 1) and int(row[21]) in range(MOST + 1) and int(row[23]) in range(MOST + 1))


## One whose night is over, with only the truck still there, as the last game told of it.
static func left_behind(of: RefCounted, row: Array, gone: float) -> RefCounted:
	var made := new()
	made.siege = of
	made.raiders = of.raiders
	made.whose = int(row[1])
	made.night = int(row[15])
	made.adopt(row, gone)
	return made


## This game runs the infected from now on. Those of the crew who are in the scene go on as they are.
func adopt(row: Array, gone: float) -> void:
	id = int(row[0])
	stage = int(row[2]) as Stage
	age = float(row[3]) + gone
	if row[4] != 0.0 or row[5] != 0.0:
		stop = _on_ground(Vector3(row[4], 0.0, row[5]))
	side = row[6] / 1000.0
	hand = float(row[7])
	size = int(row[16])
	open = row[17] != 0
	blasts = int(row[10])
	charges = clampi(int(row[24]), 0, CHARGES + 1)
	for i in Catalog.SECTIONS:
		if int(row[25]) >> i & 1:
			_shunned[i] = true
	_dust = DUST  # They look at the wall for themselves before they judge it.
	_up = int(row[18])
	loot = row[20] != 0
	_aboard = int(row[21])
	_flees = row[22] != 0
	if row[9] > 0.0:
		section = int(row[8])
		fuse = maxf(row[9] - gone, 0.1)  # One that was due in the meantime goes off now.
	if int(row[11]) == -1:
		bag = Vector3(row[12], row[13], row[14])
	if stage != Stage.WORK:
		if stage != Stage.ROAD and squad:
			squad.leave()
			squad = null
		return
	squad.way_home = Vector2(stop.x + cos(side) * 260.0, stop.z + sin(side) * 260.0)
	# There may be a crew at another base as well, so only those who came with this one.
	for one: Node3D in raiders.raiders:
		if one.dead or one.squad != squad or squad.index != int(row[19]):
			continue
		squad.members.erase(one)
		squad.members.append(one)
		squad.roles.append(one.role)
		squad.numbers.append(one.number)
	for one: Node3D in squad.members:
		if one.raider_id == int(row[11]):
			carrier = one.raider_id
			_bag_was = zone().to_local(one.global_position)
	var out: int = squad.members.size()
	_due.assign(range(out, out + (clampi(int(row[23]), 0, maxi(size - out, 0)) if out > 0 else _up)).map(func(i: int) -> int: return ROLES[i % ROLES.size()]))
