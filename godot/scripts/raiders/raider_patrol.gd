extends RefCounted
## One squad of two to four raiders and the way it walks: a stretch of highway and the open ground
## around a place, there and back again. While nobody is near, the squad is only a spot that moves
## along its route. The manager puts people on that spot when somebody comes within sight.
##
## Places in here are world metres, x and z, so a moving origin does not touch them.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Meshes := preload("res://scripts/raiders/raider_mesh.gd")
const Tactics := preload("res://scripts/raiders/raider_tactics.gd")
const Sounds := preload("res://scripts/raiders/raider_sounds.gd")

enum Mood { PATROL, INSPECT, ALERT, FIGHT }

const EVERY := 3  # Road points from one stop on the route to the next: 24 metres.
const ASIDE := 2.4  # Off the middle of the road.
const NEAR_CAMP := 75.0
const PACE := 1.55
const STOP_REACH := 16.0
const STOP_FOR := 6.5
const SEARCH_FOR := 14.0
const REST := 240.0  # Seconds until others take over a route whose squad is dead.
const BARK_GAP := 5.0
const URGENT_GAP := 2.4
const HEARD_AGAIN := {WorldStimuli.Kind.FLARE: 45.0, WorldStimuli.Kind.ENGINE: 20.0, WorldStimuli.Kind.HUM: 150.0, WorldStimuli.Kind.GLOW: 150.0, WorldStimuli.Kind.TOOLS: 60.0, WorldStimuli.Kind.RADIO: 30.0}
## A beacon on the shortwave. Past NOSY they leave their route for it, as far as BEACON_GAP off.
const NOSY := 0.5
const BEACON_GAP := 45.0
const FORGETS := 1.0 / 120.0
const MOST_FIRING := 2  # On one player at a time.

## The four routes: which road, how far along it from its first end to walk (negative counts from
## its other end), and then open ground around a place.
const ROUTES: Array[Dictionary] = [
	{"name": "Valley Highway", "road": &"valley_highway", "from": 640.0, "to": 150.0,
		"ground": [[&"main_street", 20.0, -130.0], [&"main_street", 60.0, -98.0], [&"main_street", 112.0, -66.0]]},
	{"name": "Bay Highway", "road": &"bay_highway", "from": 620.0, "to": 150.0,
		"ground": [[&"main_street", 24.0, 146.0], [&"main_street", -30.0, 130.0], [&"main_street", -52.0, 104.0]]},
	{"name": "Desert Rose Motel", "road": &"scrubland_highway", "from": -520.0, "to": -90.0,
		"ground": [[&"desert_rose_motel", -40.0, 30.0], [&"desert_rose_motel", 34.0, 38.0], [&"desert_rose_motel", 10.0, -62.0]]},
	{"name": "Red Mesa Airfield", "road": &"red_mesa_highway", "from": -520.0, "to": -150.0,
		"ground": [[&"airfield", -104.0, -16.0], [&"airfield", 50.0, 56.0], [&"airfield", 96.0, -26.0]]},
]

var index := 0
var title := ""
var points: Array[Vector2] = []
var stops: Dictionary[int, Vector2] = {}  # Point on the route -> what there is to look at.
var spot := Vector2.ZERO
var leg := 0  # The point it is walking to.
var step := 1
var roles: Array[int] = []
var numbers: Array[int] = []
var members: Array = []  # Raiders in the scene who are on their feet.
var fallen: Array = []  # Those who are on the ground with something left in them.
var tactics := Tactics.new()
var hides_for := 0.0  # Seconds that they keep low, hit from who knows where.
var rest := 0.0
var mood := Mood.PATROL
var pause := 0.0
var search := 0.0
var focus := Vector2.INF  # Where the trouble is, as far as they know.
var focus_kind := -1
var curiosity := 0.0
var drawn := Vector2.INF  # Where that broadcast comes from.
var foe: Node3D
var foe_at := Vector2.INF
var _looked: Dictionary[int, bool] = {}
var _heard: Dictionary[int, float] = {}  # Who made a noise -> when it is news again.
var _quiet_until := 0.0
var _said := -1


func setup(number: int, dice: RandomNumberGenerator) -> void:
	index = number
	title = ROUTES[number]["name"]
	points = path(ROUTES[number])
	leg = dice.randi_range(0, points.size() - 1)
	spot = points[leg]
	muster(dice)


## The route on the ground, from the far end of the road to the last place.
static func path(row: Dictionary) -> Array[Vector2]:
	var roads := Places.field().roads
	var line := roads.line(row["road"])
	var made: Array[Vector2] = []
	var span: float = line["length"]
	var from := fposmod(float(row["from"]), span)
	var to := fposmod(float(row["to"]), span)
	var gap: float = span / (int(line["count"]) - 1)
	var i := roundi(from / gap)
	var last := roundi(to / gap)
	var way := signi(last - i)
	var camp := Places.camp()
	while (last - i) * way >= 0:
		var at: int = line["first"] + clampi(i, 0, int(line["count"]) - 1)
		var out := roads.side(at) * ASIDE * way
		var place := Vector2(roads.px[at] + out.x, roads.pz[at] + out.z)
		if place.distance_to(Vector2(camp.x, camp.z)) > NEAR_CAMP:
			made.append(place)
		i += way * EVERY
	for spot_row: Array in row["ground"]:
		made.append(Places.flat(spot_row))
	return made


## Two to four people. There is always a rifleman, and a third or fourth is of another kind.
func muster(dice: RandomNumberGenerator) -> void:
	roles.assign([Meshes.Role.RIFLEMAN, [Meshes.Role.SCOUT, Meshes.Role.BREACHER][(index + dice.randi_range(0, 1)) % 2]])
	var size := dice.randi_range(2, 4)
	if size >= 3:
		roles.append(Meshes.Role.BREACHER if roles[1] == Meshes.Role.SCOUT else Meshes.Role.SCOUT)
	if size == 4:
		roles.append([Meshes.Role.RIFLEMAN, Meshes.Role.SCOUT][dice.randi_range(0, 1)])
	numbers.clear()
	for i in roles.size():
		numbers.append(dice.randi_range(0, 1) + i)
	tactics.whole = 0
	calm()


func calm() -> void:
	mood = Mood.PATROL
	pause = 0.0
	search = 0.0
	focus = Vector2.INF
	focus_kind = -1
	foe = null
	foe_at = Vector2.INF
	hides_for = 0.0
	tactics.clear()


# Who is still in it

func drop(one: Node3D) -> void:
	fallen.erase(one)
	var at := members.find(one)
	if at < 0:
		return
	members.remove_at(at)
	if at < roles.size():
		roles.remove_at(at)
		numbers.remove_at(at)
	for other: Node3D in members:
		other.nerve.lose("friend_dead" if one.dead else "friend_down")
		if at == 0:
			other.nerve.lose("leader")
	if members.is_empty():
		rest = REST


func fell(one: Node3D) -> void:
	drop(one)
	fallen.append(one)
	if members.is_empty():
		var was := foe_at  # To crawl away from.
		calm()
		foe_at = was
	elif mood != Mood.FIGHT:
		mood = Mood.ALERT
		search = SEARCH_FOR


func back(one: Node3D) -> void:
	fallen.erase(one)
	members.append(one)
	roles.append(one.role)
	numbers.append(one.number)


func fights_infected() -> bool:
	return is_instance_valid(foe) and foe is Zombie


## One of them was hit, and nobody heard from where. All they know is the side it came from.
func startled(who: Node3D, from: Vector3) -> void:
	if mood == Mood.FIGHT and hides_for <= 0.0:
		return
	if hides_for <= 0.0:
		var here: Vector3 = who.global_position
		var way := (from - here).slide(Vector3.UP).normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6))
		look_into(who.manager.flat(here + way * 22.0), WorldStimuli.Kind.GUNSHOT)
		hides_for = randf_range(3.5, 5.5)
		say(Sounds.Bark.WHERE)
	search = maxf(search, SEARCH_FOR)


## Wrecks and crates close to the way are worth a look.
func note_stops(finds: Array[Vector2]) -> void:
	stops.clear()
	for find in finds:
		var best := -1
		var best_gap := STOP_REACH
		for i in points.size():
			var gap := points[i].distance_to(find)
			if gap < best_gap:
				best_gap = gap
				best = i
		if best >= 0 and not stops.has(best):
			stops[best] = find


func goal() -> Vector2:
	return points[leg]


func advance() -> void:
	if leg + step < 0 or leg + step >= points.size():
		step = -step
		_looked.clear()
	leg = clampi(leg + step, 0, points.size() - 1)


## The squad came to the point it was walking to. True if there is something to look at there.
func arrive() -> bool:
	var here := leg
	advance()
	if not stops.has(here) or _looked.has(here):
		return false
	_looked[here] = true
	mood = Mood.INSPECT
	pause = STOP_FOR
	focus = stops[here]
	return true


## Out of sight it just moves along.
func stroll(delta: float) -> void:
	var left := PACE * delta
	lose_interest(delta)
	if curiosity >= NOSY and drawn.is_finite():
		if spot.distance_to(drawn) > BEACON_GAP:
			spot = spot.move_toward(drawn, left)
		return
	while left > 0.0:
		var gap := spot.distance_to(goal())
		if gap > left:
			spot = spot.move_toward(goal(), left)
			return
		spot = goal()
		left -= maxf(gap, 0.01)
		advance()


## They hear a broadcast. The nearer it is, the sooner they want to know who sends it.
func intrigue(at: Vector2, by: float) -> void:
	curiosity = minf(curiosity + by, 1.0)
	drawn = at


func lose_interest(delta: float) -> void:
	curiosity = maxf(curiosity - FORGETS * delta, 0.0)
	if curiosity <= 0.0:
		drawn = Vector2.INF


func tick(delta: float) -> void:
	lose_interest(delta)
	hides_for = maxf(0.0, hides_for - delta)
	match mood:
		Mood.INSPECT:
			pause -= delta
			if pause <= 0.0:
				calm()
		Mood.ALERT:
			search -= delta
			if search <= 0.0:
				say(Sounds.Bark.LOST)
				calm()
		Mood.FIGHT:
			if not members.any(func(one: Node) -> bool: return one.has_target()):
				# Out of sight: they go and look where that was.
				look_into(foe_at if foe_at.is_finite() else spot, WorldStimuli.Kind.GUNSHOT)


## Go and see what is over there, weapons up.
func look_into(at: Vector2, kind: int) -> void:
	mood = Mood.ALERT
	focus = at
	focus_kind = kind
	search = SEARCH_FOR
	foe = null


## Something heard or seen. False when it is no news to them or they are busy.
func hear(source: int, kind: int, at: Vector2) -> bool:
	if mood == Mood.FIGHT:
		return false
	var now := WorldStimuli.now()
	if now < float(_heard.get(source, 0.0)):
		return false
	_heard[source] = now + float(HEARD_AGAIN.get(kind, 2.5))
	var fresh := mood != Mood.ALERT
	look_into(at, kind)
	if fresh:
		say(Sounds.Bark.HEARD)
	return true


func spotted(body: Node3D, at: Vector2, infected: bool) -> void:
	var fresh := mood != Mood.FIGHT
	mood = Mood.FIGHT
	if fresh or not is_instance_valid(foe) or foe == body or not infected:
		foe = body
		foe_at = at
	if fresh:
		say(Sounds.Bark.INFECTED if infected else Sounds.Bark.SPOTTED)


## How many of them have this one in their sights just now, not counting `but`.
func firing_at(body: Node3D, but: Node3D) -> int:
	return members.filter(func(one: Node3D) -> bool: return one != but and one.is_firing_at(body)).size()


func leader() -> Node3D:
	return members[0] if not members.is_empty() else null


## One line at a time for the whole squad. `who` speaks, or else whoever leads.
func say(bark: int, who: Node3D = null) -> bool:
	var speaker := who if who else leader()
	var now := WorldStimuli.now()
	if speaker == null or now < _quiet_until - (BARK_GAP - URGENT_GAP if bark in Sounds.URGENT and bark != _said else 0.0):
		return false
	_quiet_until = now + BARK_GAP
	_said = bark
	speaker.speak(bark, randi() % (Sounds.LINES[bark] as Array).size())
	return true
