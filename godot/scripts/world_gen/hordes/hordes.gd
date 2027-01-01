extends RefCounted
## Hordes: large groups of infected that really cross the map, whether or not anybody is near them.
##
## Nothing here goes by a clock. A horde follows the road it is on, straight on where roads meet and
## back where one ends. A noise turns it off the road and to where that came from. Lights at night,
## or a generator, hold it for as long as they are on. Where it passes a place, some of those who
## live there come along. A new one sets off where a lot of noise was made and enough of those who
## heard it are left, and it goes the way the noise went. A wildfire drives whoever lives in its way
## out ahead of it.
##
## A horde that finds nobody where a noise drew it stays there, as a crowd. A crowd moans, and the
## more there are of it the further that carries. Those who live within earshot of it lose their
## peace, and some of them set off and really walk there. So it grows until somebody thins it out or
## leads it away with a louder noise, and the land around it empties. One that is full sends half of
## it down the road. None stays near the camp or a base.
##
## A crowd that stands near a building with room for all of it goes inside, and fills its rooms. In
## there they stand about in the dark until somebody comes in, or a noise goes on for long enough to
## bring them out. Who nails its doors shut has them where they are: nobody hears them, and nobody
## joins them. See packed_houses.gd for which buildings, and packed_view.gd for what it looks like.
##
## Whoever runs a world's zombies has one of these. Each horde is one of the last packs of `_packs`
## before the events', so the zombies of it are spawned, counted and put away like any others.
## Places are world metres, and level ones are Vector2(x, z).

const PackLife := preload("res://scripts/world_gen/pack_life.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")

## The order is sent to other players, so only ever add to the end.
enum Why { ROAD, SHOTS, ENGINE, NOISE, LIGHTS, GENERATOR, BASE, SIEGE, FIRE, CROWD }

const SLOTS := 8  # Groups at once, in all. Several of them may still meet and become one.
const HORDES := 2
const MOST := 24
const ENOUGH := 8
const FEW := 5  # Fewer than this are no horde, and stay where they are once nothing draws them.
const PACE := 1.9
# Crowds.
const CROWDS := 3
const CROWD_MOST := 40
const FULL := 36  # Enough for one in the open.
const MOANS := 42.0  # Metres that one of them would carry. A crowd carries this times the root of how many.
const COMERS := 3  # Groups on their way to crowds at once.
const COMES := 0.5  # The share of a pack that goes.
const STRETCH := 60.0
const CROWD_OFF_CAMP := 220.0
const CROWD_OFF_BASE := 150.0
# In a building.
const SHELTER := 90.0  # Metres that a crowd goes to one,
const TOWN_END := 160.0  # and a horde whose road ends there.
const MUFFLED := 0.4  # The share of a noise's reach that gets through the walls.
const DRAWN := 1.0 / 8.0  # How much of their peace a noise right outside takes in a second.
const NEXT_DOOR := 12.0  # What is nearer than this to its walls, they go for by themselves.
const ROAMS := 0.8
const SHUFFLES := 6  # One in three of them does not stand still. Their numbers are even.
const WAKE_IN := 90.0
const SLEEP_IN := 130.0
const LIES := 0.2  # The share of them that lie or crouch in there.
const BESIDE := 5.0  # Nobody comes up nearer to a player than this, whatever is between them.
const SPILLS := 60.0  # Metres to which those still inside come out after the others.
const WAKE := 150.0
const SLEEP := 200.0
const BODIES := 12  # Up at once for one player. The rest walk behind, and come up as those fall.
const BODIES_EACH := 4
const UNSEEN := 45.0  # Nobody of it comes up nearer to a player than this.
const BEHIND := 90.0

# What it can hear and see. Many ears hear further than one, so these are shares of WorldStimuli's.
const HEARS := {
	WorldStimuli.Kind.GUNSHOT: [Why.SHOTS, 5.0], WorldStimuli.Kind.ENGINE: [Why.ENGINE, 3.0], WorldStimuli.Kind.HORN: [Why.NOISE, 5.0],
	WorldStimuli.Kind.CRASH: [Why.NOISE, 3.0], WorldStimuli.Kind.KLAXON: [Why.NOISE, 5.0], WorldStimuli.Kind.BREAKER: [Why.NOISE, 3.0],
	WorldStimuli.Kind.DECOY: [Why.NOISE, 2.0], WorldStimuli.Kind.FLARE: [Why.NOISE, 3.0],
}
const OWN := 25.0  # What crashes nearer than this was one of them.
const HUM := 180.0  # A generator, by day.
const GLOW := 900.0  # A place with power, at night.
const DARK_FROM := 0.25
# Setting off. How much of its peace a pack right beside the noise loses in a second.
const STIRS := {Why.SHOTS: 1.0 / 30.0, Why.ENGINE: 1.0 / 90.0, Why.NOISE: 1.0 / 45.0, Why.CROWD: 1.0 / 100.0}
const FORGETS := 1.0 / 240.0
const SHARE := 0.8
const TOGETHER := 260.0  # Those who heard something this near to each other's noise go together.

const THERE := 6.0
const AROUND := 14.0  # How near to a lamp it stands.
const MEETS := 40.0
const PASSES := 45.0
const AT_BASE := 120.0
const LAGS := 25.0
const LOST := 100.0
const CAMP_CLEAR := 5.0
const TURNS: Array[float] = [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]
const TOWN := &"main_street"
const LOOKS_AHEAD := 12.0
const STEEP := 0.8
const SHORE := 1.0
const TURNS_OFF := 0.35
# A wildfire.
const FLEES_FROM := 90.0  # Seconds before it gets to where they live that they go,
const DEAF_FROM := 45.0  # and that nothing else can turn them.
const OUT_OF_WOODS := 12  # How many come running out of the forest once one has caught.
const CAUGHT := Vector2(25.0, 150.0)  # Seconds after it started within which they do.
const PAST_IT := 140.0  # Metres beyond where it can get to.
const GIVES_UP := 90.0  # Metres it walks without getting any nearer before it lets go of a noise.

var host: Node  # Has _zombies, _packs and raise_held(spot, kind, pack, state).
var zone: Node3D
var first := 0  # Its first slot in _packs.
var bands: Dictionary[int, Dictionary] = {}  # Slot -> {road, i, dir, goal, why, head, best, walked, up}
var heed: Dictionary[int, Dictionary] = {}  # Pack -> {level, goal, why}
## [{whose, at, reach, room, why}] for every base that may be attacked now, see base_attack.gd.
var bases := func() -> Array: return []
var join_attack := func(_whose: int, _index: int, _n: int, _why: int) -> int: return 0
## {at, room} of a base that a horde was sent for, or {} once that is over. See base_siege.gd.
var besieged := func(_whose: int) -> Dictionary: return {}
## Where every base stands, in world metres, whether or not its owner is there.
var homes := func() -> Array: return []
var generators: Node3D  # poi_generators.gd
var built := func(_spot: Vector3) -> bool: return false  # Inside the walls of somebody's base.
## A crowd has just filled this one. Whoever hid in there did not get out any more.
var moved_in := func(_house: Houses.House) -> void: pass
var told: Variant = []  # What the last one to run the zombies said.
var fallen: Dictionary[int, bool] = {}  # Slots whose horde has been put down to the last one.

var _begun := false
var _driven: Array = []  # Zombies of other packs that run from it now.
var _called: Dictionary[int, int] = {}  # Zombies of other packs that walk to a crowd now -> its slot.
var _fire := Vector2i(-99, -99)  # The last wildfire that drove some out of the forest.
var _listen_wait := 0.0


static func rows() -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	for slot in SLOTS:
		made.append({"at": Vector3.ZERO, "spread": 12.0, "count": 0, "left": 0, "rest": 0.0, "awake": false, "due": 0, "wake": WAKE, "sleep": SLEEP, "horde": true})
	return made


func setup(world: Node, ground: Node3D) -> void:
	host = world
	zone = ground
	first = host._packs.find_custom(func(pack: Dictionary) -> bool: return pack.get("horde", false))


func owns(index: int) -> bool:
	return index >= first and index < first + SLOTS


func row(slot: int) -> Dictionary:
	return host._packs[first + slot]


## Five times a second, after the packs. `people` are all players, in world metres.
func tick(step: float, people: Array) -> void:
	if not _begun:
		_begun = true
		_seed()
	_listen_wait -= step
	if _listen_wait <= 0.0:
		_flee_fire()
		_listen(1.0 - _listen_wait)
		_listen_wait = 1.0
	for slot: int in bands.keys():
		_walk(slot, step, people)
	_meet()


## They have been on the road since before anybody came here: one towards Main Town, the other far off.
func _seed() -> void:
	var roads := Places.field().roads
	var near: Array[int] = []
	var far: Array[int] = []
	for n in roads.lines.size():
		(near if roads.lines[n]["from"] == TOWN else far).append(n)
	var line: Dictionary = roads.lines[near.pick_random()]
	var out := randi_range(85, 130)
	start(roads.point(line["first"] + out), randi_range(14, 20), {"road": roads.lines.find(line), "i": line["first"] + out, "dir": -1})
	line = roads.lines[far.pick_random()]
	out = randi_range(60, int(line["count"]) - 60)
	start(roads.point(line["first"] + out), randi_range(12, 18), {"road": roads.lines.find(line), "i": line["first"] + out, "dir": [-1, 1].pick_random()})
	# And two buildings have been full for as long: one of those near Main Town, and one further off.
	var free := Houses.all().filter(func(house: Houses.House) -> bool: return may_stand(_flat(house.middle)))
	free.sort_custom(func(a: Houses.House, b: Houses.House) -> bool: return a.middle.distance_squared_to(Places.camp()) < b.middle.distance_squared_to(Places.camp()))
	for part: Array in [free.slice(0, free.size() / 3), free.slice(free.size() / 3)]:
		if not part.is_empty():
			fill(part.pick_random(), randf_range(0.6, 0.85))


## A crowd is in there already, this large a share of all that it holds.
func fill(house: Houses.House, share: float) -> int:
	var slot := start(house.middle, maxi(ENOUGH, roundi(house.holds * share)), {"why": Why.CROWD, "goal": _flat(house.middle), "house": house})
	if slot >= 0:
		_move_in(slot)
	return slot


func start(at: Vector3, many: int, way: Dictionary) -> int:
	for slot in SLOTS:
		if bands.has(slot):
			continue
		var pack := row(slot)
		pack.merge({"at": Vector3(at.x, Places.height_at(at.x, at.z), at.z), "count": mini(many, CROWD_MOST if way.get("why") == Why.CROWD else MOST), "left": 0, "due": 0, "rest": 0.0, "awake": false, "met": false, "wake": WAKE, "sleep": SLEEP}, true)
		bands[slot] = {"road": -1, "i": 0, "dir": 1, "goal": Vector2.INF, "why": Why.ROAD, "head": Vector2.ZERO, "best": INF, "walked": 0.0, "up": false}.merged(way, true)
		_find_head(slot)
		fallen.erase(slot)
		return slot
	return -1


func end(slot: int) -> void:
	bands.erase(slot)
	row(slot).merge({"count": 0, "left": 0, "due": 0, "awake": false, "met": false, "rest": 0.0}, true)


func size_of(slot: int) -> int:
	var pack := row(slot)
	return int(pack["left"]) + int(pack["due"]) if pack["awake"] else int(pack["count"])


## Nobody is near them any more. Called before the pack forgets who was up.
func put_away(index: int, at_a_base: int) -> void:
	var pack: Dictionary = host._packs[index]
	pack["count"] = maxi(0, int(pack["left"]) - at_a_base + int(pack["due"]))
	if bands.has(index - first):
		bands[index - first]["up"] = false


# Setting off

## Those who live somewhere lose their peace while there is noise, and remember where it went last.
func _listen(step: float) -> void:
	var sounds := _noises()
	var moans := _moans()
	if sounds.is_empty() and moans.is_empty() and heed.is_empty():
		return
	for index in host._packs.size():
		if not PackLife.settled(index):
			break
		var here := _flat(host._packs[index]["at"])
		var loudest := _loudest(here, sounds)
		if loudest.is_empty():
			loudest = _loudest(here, moans)
		var mind: Dictionary = heed.get(index, {"level": 0.0})
		if loudest.is_empty():
			mind["level"] -= FORGETS * step
		else:
			mind["level"] = minf(2.0, mind["level"] + float(STIRS[loudest["why"]]) * loudest["share"] * step)
			mind["goal"] = loudest["goal"]
			mind["why"] = loudest["why"]
		if mind["level"] > 0.0:
			heed[index] = mind
		else:
			heed.erase(index)
	_set_off()
	_join_crowds()
	_call_over()


func _set_off() -> void:
	if SLOTS - bands.size() < 2 or _walking() >= HORDES:
		return
	var ready: Array = heed.keys().filter(func(index: int) -> bool: return heed[index]["why"] != Why.CROWD and heed[index]["level"] >= 1.0 and not host._packs[index]["awake"] and PackLife.living(host._packs[index]) >= PackLife.FEWEST)
	if ready.is_empty():
		return
	var goal: Vector2 = heed[ready[0]]["goal"]
	ready = ready.filter(func(index: int) -> bool: return heed[index]["goal"].distance_to(goal) < TOGETHER)
	ready.sort_custom(func(a: int, b: int) -> bool: return _flat(host._packs[a]["at"]).distance_to(goal) < _flat(host._packs[b]["at"]).distance_to(goal))
	if ready.reduce(func(sum: int, index: int) -> int: return sum + _going(index), 0) < ENOUGH:
		return
	var gone := 0
	var made: Array[int] = []
	for index: int in ready:
		var many := mini(_going(index), MOST - gone)
		if many <= 0:
			break
		var at: Vector3 = host._packs[index]["at"]
		var slot := start(at, many, {"goal": heed[index]["goal"], "why": heed[index]["why"]}) if bands.size() < SLOTS else -1
		if slot < 0:
			# No room for another group, so they go with the nearest.
			made.sort_custom(func(a: int, b: int) -> bool: return row(a)["at"].distance_squared_to(at) < row(b)["at"].distance_squared_to(at))
			row(made[0])["count"] += many
		else:
			made.append(slot)
		PackLife.take(host._packs[index], many)
		heed.erase(index)
		gone += many


## Hordes that are on their way somewhere.
func _walking() -> int:
	return bands.keys().filter(func(slot: int) -> bool: return bands[slot]["why"] != Why.CROWD and size_of(slot) >= ENOUGH).size()


func _going(index: int) -> int:
	return ceili(floorf(PackLife.living(host._packs[index]) + 0.001) * SHARE)


## One that comes down a road into a place, from this many metres out, and goes on through it, for
## public_world_events.gd. It is marked with `sent` and joins no other. Returns its slot, or -1.
func send_through(pad: StringName, many: int, out: float, sent: int) -> int:
	var way := road_into(pad, out)
	if way.is_empty():
		return -1
	if not _room():
		return -1
	var at := _road_point(way["i"])
	return start(Vector3(at.x, 0.0, at.y), many, way.merged({"sent": sent}))


## True with a slot free. The smallest that only wanders about, with nobody near it, makes room.
func _room() -> bool:
	if bands.size() < SLOTS:
		return true
	var spare: Array = bands.keys().filter(func(slot: int) -> bool: return (bands[slot]["why"] == Why.ROAD or _comes(slot)) and not bands[slot].has("sent") and not row(slot)["awake"])
	if spare.is_empty():
		return false
	spare.sort_custom(func(a: int, b: int) -> bool: return size_of(a) < size_of(b))
	_settle(spare[0])
	return true


# Crowds

## Whether it stands somewhere because of the company.
func is_crowd(slot: int) -> bool:
	return bands.has(slot) and bands[slot]["why"] == Why.CROWD and not _comes(slot)


## Whether it is a few on their way to a crowd.
func _comes(slot: int) -> bool:
	return bands[slot]["why"] == Why.CROWD and bands[slot].get("comes", false)


func _most(slot: int) -> int:
	if bands.has(slot) and bands[slot].has("house"):
		return bands[slot]["house"].holds
	return CROWD_MOST if is_crowd(slot) else MOST


## From here on it calls nobody else, and half of it may leave.
func _full(slot: int) -> int:
	return mini(FULL, floori(_most(slot) * 0.9))


static func moan_reach(many: int) -> float:
	return MOANS * sqrt(many) if many >= ENOUGH else 0.0


func _moans() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for slot: int in bands:
		if is_crowd(slot) and size_of(slot) >= ENOUGH and size_of(slot) < _full(slot) and not is_shut_in(slot):
			found.append({"goal": bands[slot]["goal"], "why": Why.CROWD, "reach": moan_reach(size_of(slot)), "own": false})
	return found


func _crowd_at(goal: Vector2) -> int:
	for slot: int in bands:
		if is_crowd(slot) and bands[slot]["goal"].distance_to(goal) < MEETS and not is_shut_in(slot):
			return slot
	return -1


## Never where it would shut somebody in.
func may_stand(spot: Vector2) -> bool:
	return spot.distance_to(_flat(Places.camp())) > CROWD_OFF_CAMP and homes.call().all(func(home: Vector3) -> bool: return _flat(home).distance_to(spot) > CROWD_OFF_BASE)


## It has come to where the noise was, and nobody is there. False if it goes on.
func _stand(slot: int) -> bool:
	var band := bands[slot]
	var here := _flat(row(slot)["at"])
	if band["why"] == Why.FIRE:
		return false  # No noise drew it there. It ran from the flames, which still come after it.
	if band.has("sent") or band.has("siege") or size_of(slot) < ENOUGH or not may_stand(here) or bands.keys().filter(is_crowd).size() >= CROWDS:
		return false
	band.merge({"why": Why.CROWD, "goal": here, "road": -1, "best": INF, "walked": 0.0}, true)
	return true


## Those whose peace is gone walk to the crowd that they hear. While somebody is near them they are
## up, and go one by one: see _call_over.
func _join_crowds() -> void:
	for index: int in heed.keys():
		if heed[index]["why"] != Why.CROWD or heed[index]["level"] < 1.0 or host._packs[index]["awake"]:
			continue
		if bands.size() > SLOTS - 3 or bands.keys().filter(_comes).size() >= COMERS:
			return
		var to := _crowd_at(heed[index]["goal"])
		heed.erase(index)
		if to < 0 or PackLife.living(host._packs[index]) < PackLife.FEWEST:
			continue
		var on_their_way: int = bands.keys().filter(_comes).reduce(func(sum: int, slot: int) -> int: return sum + size_of(slot), 0)
		var many := mini(ceili(floorf(PackLife.living(host._packs[index]) + 0.001) * COMES), _most(to) - size_of(to) - on_their_way)
		if many > 0 and start(host._packs[index]["at"], many, {"goal": bands[to]["goal"], "why": Why.CROWD, "comes": true}) >= 0:
			PackLife.take(host._packs[index], many)


## Those who are up, hear it and have nothing else on their mind. Half of them go, as of any pack.
func _call_over() -> void:
	for id: int in _called.keys():
		var zombie: CharacterBody3D = host._zombies.get(id)
		if zombie == null or zombie.dead or zombie.wits == null or owns(int(zombie.get_meta("pack"))):
			_called.erase(id)
			continue
		var slot := _called[id]
		if not is_crowd(slot) or size_of(slot) >= _full(slot):
			zombie.wits.march_to = Vector3.INF
			_called.erase(id)
			continue
		if _flat(zone.to_local(zombie.global_position)).distance_to(bands[slot]["goal"]) < AROUND and row(slot)["awake"]:
			host._packs[int(zombie.get_meta("pack"))]["left"] -= 1
			_take_in(slot, zombie)
			_called.erase(id)
			continue
		_send_to(zombie, slot)
	for zombie: CharacterBody3D in host._zombies.values():
		var index := int(zombie.get_meta("pack"))
		if zombie.arena_id % 2 or _called.has(zombie.arena_id) or not heed.has(index) or heed[index]["why"] != Why.CROWD or heed[index]["level"] < 1.0:
			continue
		if zombie.dead or zombie.asleep or zombie.siege != null or zombie.wits == null or zombie.wits.mood != Zombie.Wits.Mood.IDLE:
			continue
		var to := _crowd_at(heed[index]["goal"])
		if to >= 0:
			_called[zombie.arena_id] = to
			_send_to(zombie, to)


## A stretch at a time, so that each way is a short one to find.
func _send_to(zombie: CharacterBody3D, slot: int) -> void:
	var spot := _flat(zone.to_local(zombie.global_position)).move_toward(bands[slot]["goal"], STRETCH)
	zombie.home = zone.to_global(Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y))
	zombie.wits.march_to = zombie.home


func _take_in(slot: int, zombie: CharacterBody3D) -> void:
	var taken: Array = _members(first + slot).map(func(each: Node3D) -> int: return int(each.get_meta("place", -1)))
	zombie.set_meta("pack", first + slot)
	zombie.set_meta("place", range(CROWD_MOST).filter(func(place: int) -> bool: return not taken.has(place))[0])
	zombie.wits.march_to = Vector3.INF
	row(slot)["left"] += 1


## A full one that nobody is near. Half of it walks off down the road, if there is room for another horde.
func _overflow(slot: int) -> void:
	if size_of(slot) < _full(slot) or is_shut_in(slot) or row(slot)["awake"] or _walking() >= HORDES or SLOTS - bands.size() < 2:
		return
	var many := size_of(slot) / 2
	var at: Vector3 = row(slot)["at"]
	var gone := start(at, many, {"head": bands[slot]["head"]})
	if gone >= 0:
		row(slot)["count"] -= many
		_back_to_road(gone)
		bands[gone]["left_crowd"] = slot


# In a building

## The one that it fills, or null. On its way to one it is not in there yet.
func house_of(slot: int) -> Houses.House:
	return bands[slot].get("house") if bands.has(slot) and bands[slot].get("inside", false) else null


func is_shut_in(slot: int) -> bool:
	var house := house_of(slot)
	return house != null and _nailed_up(house)


## Somebody has boarded up every door of it. See plank_barricade.gd.
func _nailed_up(house: Houses.House) -> bool:
	var boards := host.get_tree().get_nodes_in_group(&"plank_barricades").map(func(wall: Node3D) -> Vector3: return zone.to_local(wall.global_position))
	return not boards.is_empty() and house.doors.all(func(door: Vector3) -> bool: return boards.any(func(at: Vector3) -> bool: return at.distance_to(door) < 1.2))


## The nearest that holds all of them and that nobody else has, or null.
func _shelter(slot: int, within: float) -> Houses.House:
	var here := _flat(row(slot)["at"])
	var best: Houses.House = null
	for house in Houses.all():
		var gap := here.distance_to(_flat(house.middle))
		if gap >= within or house.holds < size_of(slot) or bands.values().any(func(other: Dictionary) -> bool: return other.get("house") == house):
			continue
		if may_stand(_flat(house.middle)) and not _nailed_up(house):
			within = gap
			best = house
	return best


func _go_in(slot: int, house: Houses.House) -> void:
	bands[slot].merge({"why": Why.CROWD, "house": house, "goal": _flat(house.middle), "road": -1, "best": INF, "walked": 0.0}, true)


func _move_in(slot: int) -> void:
	var band := bands[slot]
	band.merge({"inside": true, "drawn": 0.0}, true)
	row(slot).merge({"at": band["house"].middle, "wake": WAKE_IN, "sleep": SLEEP_IN}, true)
	moved_in.call(band["house"])


## Those who are still in there come out after the others.
func _move_out(band: Dictionary, slot: int) -> void:
	if band.get("inside", false):
		band["from"] = band["house"]
		row(slot).merge({"wake": WAKE, "sleep": SLEEP}, true)
	for what: String in ["house", "inside", "drawn"]:
		band.erase(what)


## What is left of a noise for those behind walls. It has to go on before they all come out for it,
## and what is right beside them is nothing to leave for.
func _through_walls(band: Dictionary, noise: Dictionary, step: float) -> Dictionary:
	var house: Houses.House = band["house"]
	var share := 0.0
	if not noise.is_empty() and not house.has(Vector3(noise["goal"].x, house.middle.y, noise["goal"].y), NEXT_DOOR) and not _nailed_up(house):
		share = maxf(0.0, 1.0 - _flat(house.middle).distance_to(noise["goal"]) / (float(noise["reach"]) * MUFFLED))
	band["drawn"] = maxf(0.0, float(band["drawn"]) + (share * DRAWN if share > 0.0 else -FORGETS) * step)
	return noise if band["drawn"] >= 1.0 else {}


## Nobody sees a body appear: it is far off, or there is a wall before it, glass not counted.
func _hidden(spot: Vector3, people: Array) -> bool:
	var space: PhysicsDirectSpaceState3D = host.get_world_3d().direct_space_state
	for who: Vector3 in people:
		var gap := who.distance_to(spot)
		if gap > UNSEEN:
			continue
		if gap < BESIDE:
			return false
		for high: float in [0.4, 1.5]:
			var ray := PhysicsRayQueryParameters3D.create(zone.to_global(who + Vector3.UP * 1.6), zone.to_global(spot + Vector3.UP * high), 1)
			var skip: Array[RID] = []
			var behind := false
			for attempt in 6:
				ray.exclude = skip
				var hit := space.intersect_ray(ray)
				if hit.is_empty():
					break
				if hit["collider"] is StaticBody3D and not (hit["collider"] as Node).is_in_group(&"glass_panes"):
					behind = true
					break
				skip.append(hit["rid"])
			if not behind:
				return false
	return true


func _come_up_inside(index: int, house: Houses.House, people: Array) -> bool:
	var all := _members(index)
	for place in house.spots.size():
		var spot := house.spots[place]
		if all.any(func(other: Node3D) -> bool: return int(other.get_meta("place", -1)) == place or zone.to_local(other.global_position).distance_to(spot) < 0.8) or not _hidden(spot, people):
			continue
		var at := zone.to_global(spot)
		if host.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.4, 1)).is_empty():
			continue  # The building is not up yet.
		var variant := Variants.LURKER if randf() < LIES else Variants.PLAIN
		var zombie: CharacterBody3D = host.raise_held(spot + Vector3.UP * 0.05, Zombie.Kind.RUNNER if variant == Variants.PLAIN and randf() < 0.1 else Zombie.Kind.WALKER, index, Variants.first_state(variant))
		zombie.set_meta("place", place)
		zombie.set_meta("stands", spot)
		zombie.rotation.y = place * 2.39996
		host._packs[index]["left"] += 1
		return true
	return false


## They stand where they are in there, and who was out after somebody comes back in. Once most of
## them are far off, nobody is left to come back to.
func _keep_in(slot: int, people: Array) -> void:
	var house := house_of(slot)
	var pack := row(slot)
	var away := 0
	var middle := Vector2.ZERO
	var all := _members(first + slot)
	for zombie: CharacterBody3D in all:
		var here := zone.to_local(zombie.global_position)
		var inside := house.has(here, 0.6)
		var gap := _flat(here).distance_to(_flat(house.middle))
		middle += _flat(here) / all.size()
		away += int(gap > SPILLS)
		zombie.home_range = ROAMS
		if zombie.wits == null or zombie.wits.mood != Zombie.Wits.Mood.IDLE or zombie._lure_left > 0.0:
			zombie.remove_meta("stands")
			if zombie.wits:
				zombie.wits.march_to = Vector3.INF
			continue
		if gap > LOST and not people.any(func(who: Vector3) -> bool: return who.distance_to(here) < UNSEEN):
			_send_back(slot, zombie)
			continue
		if inside and not zombie.has_meta("stands"):
			zombie.set_meta("stands", here)
		var place: Vector3 = zombie.get_meta("stands", house.spots[int(zombie.get_meta("place", 0)) % house.spots.size()])
		zombie.home = zone.to_global(place)
		zombie.wits.march_to = Vector3.INF if inside else zombie.home
		if inside and here.distance_to(place) < ROAMS and zombie.arena_id % SHUFFLES != 0:
			zombie._wander_dir = Vector3.ZERO
	if away * 2 > all.size() and int(pack["due"]) == 0:
		_move_out(bands[slot], slot)
		middle = _clear_of_camp(middle)
		pack["at"] = Vector3(middle.x, Places.height_at(middle.x, middle.y), middle.y)
		bands[slot]["goal"] = middle


## It got stuck somewhere. It catches up where nobody sees it.
func _send_back(slot: int, zombie: CharacterBody3D) -> void:
	host._zombies.erase(zombie.arena_id)
	zombie.remove_from_group("zombies")
	zombie.queue_free()
	row(slot)["left"] -= 1
	row(slot)["due"] += 1


# Out of a wildfire's way

## Those who live where it is about to burn leave, all of them, and so do some out of the forest where
## it started. They go with the wind, past where it can get to.
func _flee_fire() -> void:
	for zombie: Variant in _driven:
		if is_instance_valid(zombie) and zombie.wits:
			zombie.wits.march_to = Vector3.INF
	_driven.clear()
	var fire := Wildfire.now()
	if fire.is_empty() or Wildfire.alive(fire) < 1.0:
		return
	var time := Wildfire.burned(fire)
	var away := _beyond(fire)
	if fire["id"] != _fire and time > CAUGHT.x:
		_fire = fire["id"]
		if time < CAUGHT.y:
			_run(Wildfire.head(fire, FLEES_FROM), OUT_OF_WOODS, away)
	for index in host._packs.size():
		if not PackLife.settled(index):
			break
		var pack: Dictionary = host._packs[index]
		var here := _flat(pack["at"])
		if here.distance_to(fire["at"]) > 2600.0:
			continue
		var due := Wildfire.due_at(here.x, here.y)
		if due < -Wildfire.FLAMES or due > FLEES_FROM:
			continue
		if not pack["awake"] and PackLife.living(pack) >= 1.0:
			var many := floori(PackLife.living(pack) + 0.001)
			if _run(here, many, away):
				PackLife.take(pack, many)
	_drive(away)


## Those who are up and not after anybody. Whoever hunts a player follows them into the flames.
## Each goes by where they are now, so they keep going until it cannot reach them.
func _drive(away: Vector2) -> void:
	for zombie: CharacterBody3D in host._zombies.values():
		if zombie.dead or zombie.siege != null or not PackLife.settled(int(zombie.get_meta("pack"))) or zombie.wits == null or zombie.wits.mood != Zombie.Wits.Mood.IDLE:
			continue
		var here := _flat(zone.to_local(zombie.global_position))
		var due := Wildfire.due_at(here.x, here.y)
		if due < -Wildfire.FLAMES or due > FLEES_FROM:
			continue
		var spot := here + here.direction_to(away) * 60.0
		zombie.wits.march_to = zone.to_global(Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y))
		zombie.home = zombie.wits.march_to
		_driven.append(zombie)


## They join others who run from it near by, or make a horde of their own. False without room for them.
func _run(here: Vector2, many: int, away: Vector2) -> bool:
	for slot: int in bands:
		if bands[slot]["why"] == Why.FIRE and size_of(slot) + many <= MOST and _flat(row(slot)["at"]).distance_to(here) < TOGETHER:
			row(slot)["due" if row(slot)["awake"] else "count"] += many
			return true
	return _room() and start(Vector3(here.x, 0.0, here.y), many, {"goal": away, "why": Why.FIRE}) >= 0


static func _beyond(fire: Dictionary) -> Vector2:
	return fire["at"] + Wildfire.WAY * ((Wildfire.A + Wildfire.C) * float(fire["lasts"]) + PAST_IT)


## Whether it stands at what drew it. One that runs from a fire goes on along the road from there.
static func _stays(band: Dictionary) -> bool:
	return band["why"] >= Why.LIGHTS and band["why"] != Why.FIRE


## {road, i, dir} of whoever walks into a place from this many metres out. The longest road there is
## to it, as a short one would bring them in too soon.
static func road_into(pad: StringName, out: float) -> Dictionary:
	var roads := Places.field().roads
	var best := {}
	var most := -1.0
	for n in roads.lines.size():
		var line: Dictionary = roads.lines[n]
		if not pad in [line["from"], line["to"]]:
			continue
		var dir := -1 if line["from"] == pad else 1  # Towards the place.
		var i: int = line["first"] if dir < 0 else line["first"] + line["count"] - 1
		var gone := 0.0
		while gone < out and i - dir >= line["first"] and i - dir < line["first"] + line["count"]:
			gone += Vector2(roads.px[i], roads.pz[i]).distance_to(Vector2(roads.px[i - dir], roads.pz[i - dir]))
			i -= dir
		if gone > most + 1.0:
			most = gone
			best = {"road": n, "i": i, "dir": dir}
	return best


# What it hears and sees

func _noises() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var time := WorldStimuli.now()
	for what: WorldStimuli.Stimulus in WorldStimuli.listed_sounds():
		if what.until > time and HEARS.has(what.kind):
			found.append({"goal": _flat(zone.to_local(what.position)), "why": HEARS[what.kind][0], "reach": what.radius * float(HEARS[what.kind][1]), "own": what.kind == WorldStimuli.Kind.CRASH})
	return found


func _loudest(here: Vector2, among: Array[Dictionary]) -> Dictionary:
	var best := {}
	for what in among:
		var gap := here.distance_to(what["goal"])
		var share: float = 1.0 - gap / float(what["reach"])
		if share > 0.0 and share > float(best.get("share", 0.0)) and not (what["own"] and gap < OWN):
			best = what.merged({"share": share})
	return best


## What stands there and goes on: bases, and places with power.
func _steady() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for base: Dictionary in bases.call():
		found.append({"goal": _flat(base["at"]), "why": Why.BASE, "reach": base["reach"], "own": false, "base": base})
	if generators:
		for i in generators.rows.size():
			var at: Vector3 = generators.rows[i]["at"]
			if generators.powered(i) and _flat(at).distance_to(_flat(Places.camp())) > Places.CAMP_SIZE + CAMP_CLEAR:
				var dark := WorldStimuli.darkness > DARK_FROM
				found.append({"goal": _flat(at), "why": Why.LIGHTS if dark else Why.GENERATOR, "reach": GLOW * WorldStimuli.darkness if dark else HUM, "own": false})
	return found


# The walk

func _walk(slot: int, step: float, people: Array) -> void:
	var band := bands[slot]
	var pack := row(slot)
	if pack["awake"]:
		band["up"] = true
	elif band["up"]:
		end(slot)  # The last of them fell.
		fallen[slot] = true
		return
	if size_of(slot) <= 0:
		end(slot)
		return
	var here := _flat(pack["at"])
	if band.has("siege") and _besiege(slot, here):
		if bands.has(slot) and (not _steer(slot, people) if pack["awake"] else true):
			_advance(slot, step)
		return
	if is_crowd(slot):
		if not pack["awake"] and size_of(slot) < FEW:
			_settle(slot)
			return
		if not may_stand(here):
			_back_to_road(slot)  # Somebody has built next to it.
		else:
			_overflow(slot)
			if not band.has("house") and not pack["awake"]:
				var house := _shelter(slot, SHELTER)
				if house:
					_go_in(slot, house)
	var noise := _loudest(here, _noises())
	if band.get("inside", false):
		noise = _through_walls(band, noise, step)
	if band["why"] == Why.FIRE and Wildfire.due_at(here.x, here.y) < DEAF_FROM:
		noise = {}
	var steady := _steady()
	if not noise.is_empty():
		_turn_to(band, noise, slot)
	elif band["why"] == Why.SIEGE:
		pass
	elif band["why"] == Why.FIRE:
		if not Wildfire.burning():
			_back_to_road(slot)
	elif band["why"] == Why.CROWD:
		pass
	elif band["why"] >= Why.LIGHTS:
		var same := steady.filter(func(what: Dictionary) -> bool: return what["goal"].distance_to(band["goal"]) < 1.0)
		if same.is_empty():
			_back_to_road(slot)  # It went dark, or quiet.
		elif band["why"] == Why.BASE and here.distance_to(band["goal"]) < AT_BASE:
			_come_upon(slot, same[0]["base"])
			if not bands.has(slot):
				return
	elif band["why"] == Why.ROAD:
		var bright := _loudest(here, steady)
		if not bright.is_empty():
			_turn_to(band, bright, slot)
	if not bands.has(slot):
		return  # Too few to go on, so they stay with whoever lives there.
	var waits := _steer(slot, people) if pack["awake"] else false
	if not waits:
		_advance(slot, step)
	if bands.has(slot) and not pack["awake"]:
		_gather(slot)


func _turn_to(band: Dictionary, what: Dictionary, slot: int) -> void:
	if band["goal"].is_finite() and band["goal"].distance_to(what["goal"]) < 1.0:
		return
	_move_out(band, slot)
	band.erase("comes")
	band.merge({"goal": what["goal"], "why": what["why"], "road": -1, "best": INF, "walked": 0.0}, true)


func _advance(slot: int, step: float) -> void:
	var band := bands[slot]
	var pack := row(slot)
	var here := _flat(pack["at"])
	var goal: Vector2 = band["goal"]
	if band["road"] >= 0:
		goal = _road_point(band["i"])
		for i in 200:
			if here.distance_to(goal) >= THERE and _clear_of_camp(goal) == goal:
				break
			_next_on_road(band)
			goal = _road_point(band["i"])
		if band.has("ended"):
			band.erase("ended")
			if _ends_here(slot):
				return
	elif band.has("house"):
		if band.get("inside", false):
			return
		if here.distance_to(goal) < 0.5:
			_move_in(slot)
			return
	elif here.distance_to(goal) < (AROUND if _stays(band) else THERE):
		if _comes(slot):
			var there := _crowd_at(goal)
			if there < 0:
				_back_to_road(slot)  # It has left.
			elif not row(slot)["awake"] and size_of(slot) + size_of(there) > _most(there):
				_settle(slot)
		elif not _stays(band) and not _others_coming(slot, goal) and not _stand(slot):
			_back_to_road(slot)
		return
	var way := here.direction_to(goal)
	if band["road"] < 0:
		band["walked"] += PACE * step
		if here.distance_to(goal) < band["best"] - 2.0:
			band["best"] = here.distance_to(goal)
			band["walked"] = 0.0
		elif band["walked"] > GIVES_UP:
			_back_to_road(slot)
			return
		way = _way_round(here, way)
	way = _past_camp(here, way, goal)
	here = _clear_of_camp(here + way * minf(PACE * step, here.distance_to(goal)))
	band["head"] = (band["head"] as Vector2).lerp(way, 0.12).normalized() if band["head"] != Vector2.ZERO else way
	pack["at"] = Vector3(here.x, Places.height_at(here.x, here.y), here.y)


## A road that ends in a town ends there for a horde as well, if there is a building for it and
## another horde to walk the roads.
func _ends_here(slot: int) -> bool:
	if bands[slot].has("sent") or bands[slot].has("siege") or row(slot)["awake"] or size_of(slot) < ENOUGH or _walking() < 2 or bands.keys().filter(is_crowd).size() >= CROWDS:
		return false
	var house := _shelter(slot, TOWN_END)
	if house:
		_go_in(slot, house)
	return house != null


## Water and cliffs turn it aside.
func _way_round(here: Vector2, way: Vector2) -> Vector2:
	for turn in TURNS:
		var next := here + way.rotated(turn) * LOOKS_AHEAD
		if Places.height_at(next.x, next.y) > SHORE and Places.field().slope_at(next.x, next.y) < STEEP:
			return way.rotated(turn)
	return way


## Along the edge of the camp while that is between them and where they go.
func _past_camp(here: Vector2, way: Vector2, goal: Vector2) -> Vector2:
	var camp := _flat(Places.camp())
	var off := here - camp
	if off.length() > Places.CAMP_SIZE + CAMP_CLEAR + 2.0 or way.dot(off) >= 0.0 or here.distance_to(goal) < THERE:
		return way
	var along := Vector2(-off.y, off.x).normalized()
	return along if along.dot(goal - camp) >= 0.0 else -along


func _clear_of_camp(spot: Vector2) -> Vector2:
	var camp := _flat(Places.camp())
	var off := spot - camp
	return spot if off.length() > Places.CAMP_SIZE + CAMP_CLEAR else camp + (off.normalized() if off.length() > 0.1 else Vector2.RIGHT) * (Places.CAMP_SIZE + CAMP_CLEAR)


func _road_point(i: int) -> Vector2:
	var roads := Places.field().roads
	return Vector2(roads.px[i], roads.pz[i])


## Where another road leaves this one partway, about one in three takes it.
func _turned_off(band: Dictionary) -> bool:
	var roads := Places.field().roads
	for id in Places.field().junctions:
		if Places.field().junctions[id]["point"] != band["i"] or randf() > TURNS_OFF:
			continue
		for n in roads.lines.size():
			var other: Dictionary = roads.lines[n]
			if id in [other["from"], other["to"]]:
				var dir := 1 if other["from"] == id else -1
				band.merge({"road": n, "i": other["first"] if dir > 0 else other["first"] + other["count"] - 1, "dir": dir}, true)
				return true
	return false


## Straight on where roads meet, and back where this one ends.
func _next_on_road(band: Dictionary) -> void:
	var roads := Places.field().roads
	var line: Dictionary = roads.lines[band["road"]]
	var next: int = band["i"] + band["dir"]
	if _turned_off(band):
		return
	if next >= line["first"] and next < line["first"] + line["count"]:
		band["i"] = next
		return
	var pad: StringName = line["from"] if band["dir"] < 0 else line["to"]
	if Places.field().junctions.has(pad):
		var meets := Places.field().junctions[pad]
		var along := _road_point(meets["point"] + 1) - _road_point(meets["point"] - 1)
		var on_dir := 1 if along.dot(band["head"]) >= 0.0 else -1
		band.merge({"road": roads.lines.find(roads.line(meets["road"])), "i": meets["point"] + on_dir, "dir": on_dir}, true)
		return
	var best := -INF
	var on := {"dir": -band["dir"]}
	for n in roads.lines.size():
		var other: Dictionary = roads.lines[n]
		if n == band["road"] or other["from"] != pad and other["to"] != pad:
			continue
		var dir := 1 if other["from"] == pad else -1
		var from: int = other["first"] if dir > 0 else other["first"] + other["count"] - 1
		var straight := (_road_point(from + dir * 8) - _road_point(from)).normalized().dot(band["head"])
		if straight > best:
			best = straight
			on = {"road": n, "i": from, "dir": dir}
	band.merge(on, true)
	if best == -INF:
		band["ended"] = true


## Nothing draws it any more, so it goes on the way it was going, along the nearest road.
func _back_to_road(slot: int) -> void:
	var band := bands[slot]
	band.erase("comes")
	_move_out(band, slot)
	if band.has("siege"):
		var after: Dictionary = besieged.call(band["siege"])
		if not after.is_empty():
			# Whatever led it astray is over, so it goes on to where it was going.
			band.merge({"goal": _flat(after["at"]), "why": Why.SIEGE, "road": -1, "best": INF, "walked": 0.0}, true)
			return
		band.erase("siege")
	if size_of(slot) < FEW and not row(slot)["awake"]:
		_settle(slot)
		return
	var roads := Places.field().roads
	var here := _flat(row(slot)["at"])
	var best := INF
	for i in roads.px.size():
		var gap := here.distance_squared_to(_road_point(i))
		if gap < best:
			best = gap
			band["i"] = i
	band.merge({"road": roads.road_of[band["i"]], "goal": Vector2.INF, "why": Why.ROAD}, true)
	var line: Dictionary = roads.lines[band["road"]]
	var along := _road_point(mini(band["i"] + 1, line["first"] + line["count"] - 1)) - _road_point(maxi(band["i"] - 1, line["first"]))
	band["dir"] = 1 if along.dot(band["head"]) >= 0.0 else -1


func _find_head(slot: int) -> void:
	var band := bands[slot]
	var goal: Vector2 = band["goal"]
	if band["road"] >= 0:
		goal = _road_point(clampi(band["i"] + band["dir"] * 3, 0, Places.field().roads.px.size() - 1))
	if goal.is_finite():
		band["head"] = _flat(row(slot)["at"]).direction_to(goal)


func _others_coming(slot: int, goal: Vector2) -> bool:
	return size_of(slot) < ENOUGH and bands.keys().any(func(other: int) -> bool: return other != slot and bands[other]["why"] not in [Why.ROAD, Why.CROWD] and bands[other]["goal"].distance_to(goal) < TOGETHER and _flat(row(other)["at"]).distance_to(goal) > MEETS)


## Too few to be a horde. They stay with whoever lives nearest.
func _settle(slot: int) -> void:
	PackLife.give_back(host._packs[nearest_pack(row(slot)["at"])], size_of(slot))
	end(slot)


func nearest_pack(spot: Vector3) -> int:
	var best := 0
	for index in host._packs.size():
		if not PackLife.settled(index):
			break
		if _flat(host._packs[index]["at"]).distance_squared_to(_flat(spot)) < _flat(host._packs[best]["at"]).distance_squared_to(_flat(spot)):
			best = index
	return best


# Meeting others

## Some of those who live where it passes come along.
func _gather(slot: int) -> void:
	var pack := row(slot)
	if int(pack["count"]) < ENOUGH or bands[slot].has("siege") or bands[slot]["why"] == Why.CROWD:
		return
	for index in host._packs.size():
		if int(pack["count"]) >= MOST or not PackLife.settled(index):
			return
		var other: Dictionary = host._packs[index]
		if other["awake"] or PackLife.living(other) < PackLife.FEWEST or _flat(other["at"]).distance_to(_flat(pack["at"])) > PASSES:
			continue
		var many := mini(_going(index), MOST - int(pack["count"]))
		PackLife.take(other, many)
		pack["count"] += many


func _meet() -> void:
	for slot: int in bands.keys():
		for other: int in bands.keys():
			if other == slot or not bands.has(slot) or not bands.has(other) or not _may_meet(slot, other):
				continue
			if _flat(row(slot)["at"]).distance_to(_flat(row(other)["at"])) > MEETS:
				# What has just walked off from a crowd is clear of it now.
				if bands[other].get("left_crowd", -1) == slot:
					bands[other].erase("left_crowd")
				continue
			if bands[other].get("left_crowd", -1) == slot or size_of(slot) + size_of(other) > _most(slot):
				continue
			if row(other)["awake"]:
				# Both are up, so they walk over, each as they are.
				for zombie: CharacterBody3D in _members(first + other):
					_take_in(slot, zombie)
				row(slot)["due"] += int(row(other)["due"])
			else:
				row(slot)["due" if row(slot)["awake"] else "count"] += size_of(other)
			end(other)


## Whether `slot` takes in `other`: the larger one the smaller, but a crowd whoever comes by.
func _may_meet(slot: int, other: int) -> bool:
	if bands[slot].has("siege") or bands[other].has("siege") or bands[slot].has("sent") or bands[other].has("sent"):
		return false
	if is_shut_in(slot):
		return false
	if row(other)["awake"] and not (_comes(other) and is_crowd(slot) and row(slot)["awake"]):
		return false
	if is_crowd(slot) != is_crowd(other):
		return is_crowd(slot)
	return size_of(other) <= size_of(slot)


func _come_upon(slot: int, base: Dictionary) -> void:
	var many := mini(size_of(slot), int(base["room"]))
	if many < 1:
		return
	var went: int = join_attack.call(base["whose"], first + slot, many, base["why"])
	if not row(slot)["awake"]:
		row(slot)["count"] -= went
		if row(slot)["count"] <= 0:
			end(slot)


# Those who were sent for a base

## A horde sets out for a base. If there is no room for one, another that nobody is near makes way.
## Returns its slot, or -1.
func send(whose: int, at: Vector3, core: Vector3, many: int, people: Array) -> int:
	if bands.size() >= SLOTS:
		var spare := bands.keys().filter(func(slot: int) -> bool: return not row(slot)["awake"] and not bands[slot].has("siege") and not bands[slot].has("sent") and (bands[slot]["why"] == Why.ROAD or _comes(slot)))
		if spare.is_empty():
			return -1
		var gap := func(slot: int) -> float: return people.reduce(func(least: float, who: Vector3) -> float: return minf(least, _flat(who).distance_to(_flat(row(slot)["at"]))), INF)
		spare.sort_custom(func(a: int, b: int) -> bool: return gap.call(a) > gap.call(b))
		_settle(spare[0])
	return start(at, many, {"goal": _flat(core), "why": Why.SIEGE, "siege": whose})


## It is over. Those who are left go back to the road.
func dismiss(whose: int) -> void:
	for slot: int in bands.keys():
		if bands[slot].get("siege") == whose:
			bands[slot].erase("siege")
			_back_to_road(slot)


## After a change of who runs them. It may be after a noise just now, so only its number tells.
func own_again(whose: int, slot: int) -> int:
	if not bands.has(slot):
		return -1
	bands[slot]["siege"] = whose
	return slot


## True while it is so near to the base that nothing else can draw it off.
func _besiege(slot: int, here: Vector2) -> bool:
	var band := bands[slot]
	var after: Dictionary = besieged.call(band["siege"])
	if after.is_empty():
		band.erase("siege")
		_back_to_road(slot)
		return false
	var core := _flat(after["at"])
	if here.distance_to(core) > AT_BASE:
		return false
	if band["goal"].distance_to(core) > 1.0 or band["why"] != Why.SIEGE:
		_back_to_road(slot)
	_come_upon(slot, {"whose": band["siege"], "room": after["room"], "why": after["why"]})
	return true


# Those who are up

func most_up(players: int) -> int:
	return BODIES + BODIES_EACH * maxi(players - 1, 0)


## Another of them comes up, in its own place in the crowd or further back, where nobody is near.
func bring_in(index: int, people: Array) -> bool:
	var pack: Dictionary = host._packs[index]
	if int(pack["left"]) >= most_up(people.size()):
		return false
	var band: Dictionary = bands.get(index - first, {})
	if band.get("inside", false):
		return _come_up_inside(index, band["house"], people)
	if band.has("from"):
		if _flat(band["from"].middle).distance_to(_flat(pack["at"])) < SPILLS:
			return _come_up_inside(index, band["from"], people)
		band.erase("from")
	var taken: Array = _members(index).map(func(zombie: Node3D) -> int: return int(zombie.get_meta("place", -1)))
	var free := range(_most(index - first)).filter(func(place: int) -> bool: return not taken.has(place))
	# The first place that is free, or another when that one is under a roof.
	return not free.is_empty() and (_come_up(index, free[0], people) or _come_up(index, free.pick_random(), people))


func _come_up(index: int, place: int, people: Array) -> bool:
	var pack: Dictionary = host._packs[index]
	var head: Vector2 = bands[index - first]["head"] if bands.has(index - first) else Vector2.DOWN
	var spot := stands_at(_flat(pack["at"]), place) if is_crowd(index - first) else place_of(_flat(pack["at"]), head, place)
	var back := 0.0
	while back <= BEHIND and people.any(func(who: Vector3) -> bool: return _flat(who).distance_to(spot - head * back) < UNSEEN):
		back += 15.0
	if back > BEHIND:
		return false
	spot -= head * back
	var from := zone.to_global(Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y))
	var hit: Dictionary = host.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 30.0, from - Vector3.UP * 20.0, 1))
	if hit.is_empty() or hit["position"].y > from.y + 0.6 or built.call(zone.to_local(hit["position"])):
		return false
	var roll := randf()
	var kind := Zombie.Kind.RUNNER if roll < 0.1 else Zombie.Kind.BRUTE if roll > 0.96 else Zombie.Kind.WALKER
	var variant := Variants.ARMORED if kind == Zombie.Kind.WALKER and randf() < 0.08 else Variants.PLAIN
	var zombie: CharacterBody3D = host.raise_held(zone.to_local(hit["position"]) + Vector3.UP * 0.05, kind, index, Variants.first_state(variant))
	zombie.set_meta("place", place)
	zombie.rotation.y = atan2(-head.x, -head.y)
	pack["left"] += 1
	return true


## Where one of them walks. The same number always walks in the same place, near by and far off.
static func place_of(middle: Vector2, head: Vector2, place: int) -> Vector2:
	var file := place % 4
	var rank := place / 4
	var loose := Vector2(sin(place * 12.9898) * 1.1, cos(place * 78.233) * 1.4)
	var side := Vector2(-head.y, head.x)
	return middle + side * ((file - 1.5) * 2.3 + loose.x) - head * ((rank - 2.5) * 3.2 + loose.y)


## And where one of them stands in a crowd, which has no front.
static func stands_at(middle: Vector2, place: int) -> Vector2:
	return middle + Vector2.from_angle(place * 2.39996) * (1.7 * sqrt(place + 0.6) + sin(place * 12.9898) * 0.5)


func _members(index: int) -> Array:
	return host._zombies.values().filter(func(zombie: CharacterBody3D) -> bool: return int(zombie.get_meta("pack")) == index and not zombie.dead and zombie.siege == null)


## Those with nothing better to do walk on. True while the rest wait for the others.
func _steer(slot: int, people: Array) -> bool:
	if house_of(slot):
		_keep_in(slot, people)
		return true
	var band := bands[slot]
	var pack := row(slot)
	var at := _flat(pack["at"])
	var stands: bool = _stays(band) and at.distance_to(band["goal"]) < AROUND + 1.0
	var close := 0
	var busy := 0
	var middle := Vector2.ZERO
	var all := _members(first + slot)
	for zombie: CharacterBody3D in all:
		var here := _flat(zone.to_local(zombie.global_position))
		middle += here / all.size()
		zombie.home = zone.to_global(pack["at"])
		zombie.home_range = AROUND
		var engaged: bool = zombie.wits == null or zombie.wits.mood != Zombie.Wits.Mood.IDLE or zombie._lure_left > 0.0
		if zombie.wits:
			zombie.wits.march_to = Vector3.INF
		if engaged:
			busy += 1
			continue
		if here.distance_to(at) < LAGS:
			close += 1
		elif here.distance_to(at) > LOST and not people.any(func(who: Vector3) -> bool: return _flat(who).distance_to(here) < UNSEEN):
			_send_back(slot, zombie)
			continue
		if not stands or is_crowd(slot) and here.distance_to(at) > AROUND:
			var place := int(zombie.get_meta("place", 0))
			var spot := stands_at(at, place) if stands else _clear_of_camp(place_of(at, band["head"], place))
			zombie.wits.march_to = zone.to_global(Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y))
	if all.is_empty():
		return false
	if busy * 3 > all.size():
		# They are after somebody, and the horde is where most of them are.
		if middle.distance_to(at) > LAGS:
			middle = _clear_of_camp(middle)
			pack["at"] = Vector3(middle.x, Places.height_at(middle.x, middle.y), middle.y)
			if band["road"] >= 0:
				_back_to_road(slot)
			elif is_crowd(slot):
				band["goal"] = middle  # Where they lost whoever that was, they stay.
		return true
	return close * 2 < all.size() - busy


# For the others

## [slot, x, z, heading, how many, how many of them are not up, whether they walk, then what the
## next one to run the zombies has to know: road, step of it, direction, why, and the goal].
func pack_rows() -> Array:
	var out: Array = []
	for slot: int in bands:
		var band := bands[slot]
		var pack := row(slot)
		var goal: Vector2 = band["goal"] if band["goal"].is_finite() else Vector2.ZERO
		out.append([slot, snappedf(pack["at"].x, 0.1), snappedf(pack["at"].z, 0.1), snappedf(band["head"].angle(), 0.01), size_of(slot), int(pack["due"]) if pack["awake"] else int(pack["count"]),
			int(_comes(slot) or not (_stays(band) and _flat(pack["at"]).distance_to(goal) < AROUND + 1.0)), band["road"], band["i"], band["dir"], band["why"], roundi(goal.x), roundi(goal.y)])
	return out


static func checked(rows_told: Variant) -> Array:
	if rows_told is not Array:
		return []
	return (rows_told as Array).slice(0, SLOTS).filter(func(each: Variant) -> bool:
		return each is Array and each.size() == 13 and each.all(ClanPass.number) and int(each[0]) >= 0 and int(each[0]) < SLOTS and absf(each[1]) < 20000.0 and absf(each[2]) < 20000.0)


func follow(rows_told: Variant) -> void:
	told = rows_told
	_begun = true


## This game runs the zombies from now on.
func adopt() -> void:
	bands.clear()
	heed.clear()
	_called.clear()
	var fire := Wildfire.now()
	if not fire.is_empty() and Wildfire.burned(fire) > CAUGHT.x:
		_fire = fire["id"]  # Whoever ran them before has sent some out of the forest already.
	var roads := Places.field().roads
	var known := checked(told)
	for slot in SLOTS:
		if not known.any(func(each: Array) -> bool: return int(each[0]) == slot):
			end(slot)
	for each: Array in known:
		var slot := int(each[0])
		var pack := row(slot)
		var many := clampi(int(each[4]), 0, CROWD_MOST)
		pack["at"] = Vector3(each[1], Places.height_at(each[1], each[2]), each[2])
		pack["count"] = many
		pack["due"] = clampi(many - int(pack["left"]), 0, CROWD_MOST) if pack["awake"] else 0
		var why := clampi(int(each[10]), 0, Why.size() - 1)
		bands[slot] = {"road": -1, "i": clampi(int(each[8]), 0, roads.px.size() - 1), "dir": 1 if each[9] >= 0 else -1, "goal": Vector2(each[11], each[12]) if why != Why.ROAD else Vector2.INF, "why": why, "head": Vector2.from_angle(each[3]), "best": INF, "walked": 0.0, "up": pack["awake"]}
		if why == Why.CROWD and int(each[6]) == 1:
			bands[slot]["comes"] = true
		var house := Houses.at(Vector2(each[1], each[2])) if is_crowd(slot) else null
		if house:
			bands[slot].merge({"house": house, "goal": _flat(house.middle), "inside": true, "drawn": 0.0}, true)
			pack.merge({"at": house.middle, "wake": WAKE_IN, "sleep": SLEEP_IN}, true)
		if why == Why.ROAD:
			bands[slot]["road"] = roads.road_of[bands[slot]["i"]]
	for zombie: CharacterBody3D in host._zombies.values():
		if owns(int(zombie.get_meta("pack"))):
			zombie.set_meta("place", zombie.arena_id % CROWD_MOST)


static func _flat(spot: Vector3) -> Vector2:
	return Vector2(spot.x, spot.z)
