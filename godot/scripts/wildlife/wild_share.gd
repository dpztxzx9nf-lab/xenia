extends RefCounted
## The same animals for everybody. A herd has the same name in every game, so the one that is nearest
## to it, or else the one that came first, thinks for it and says how it goes. The others only follow
## that, and take over when they hear no more of it. A shot counts at once for whoever fired it, and
## the game that thinks for the animal is told.

const WildNet := preload("res://scripts/wildlife/wild_net.gd")
const Hunt := preload("res://scripts/wildlife/hunt.gd")
const Zombie := preload("res://scripts/zombie.gd")

const SAY_EVERY := 0.16
const SAY_FAR := 0.55
const NEAR := 95.0  # As close as this to one of the others, a herd is told of often.
const SEEN_FROM := 250.0
const FAR_OFF := 150.0  # Whoever is further away than this lets somebody closer think for it.
const CLOSE := 110.0
const DRAGS := 30.0  # A dog moves a body by no more than this between two messages.
const FORGET_TAKEN := 60.0
const AWAY_KEY := 99  # The sort of one that got up again.

var life: Node3D
var told := 0  # Messages sent, for a check.

var _wait := 0.0
var _deed_wait := 0.0
var _parts: Array = []  # What is still to be said of this round.
var _said: Dictionary[Vector3i, float] = {}
var _taken: Dictionary[String, float] = {}  # Bodies that somebody dressed, which word from before must not bring back.
var _hits: Array = []
var _dressed: Array = []
var _bites: Array = []
var _marks: Array = []
var _marked: Dictionary[int, float] = {}  # How much of a friend's body was eaten when they were last told.
var _mark_wait := 0.0
var _moved: Dictionary[int, float] = {}  # When a dog of this game last had a friend's body in its mouth.


func _init(manager: Node3D) -> void:
	life = manager


func together() -> bool:
	return Net.connected and not life.world.remotes.is_empty()


func tick(delta: float) -> void:
	_mark_wait -= delta
	if _mark_wait <= 0.0:
		_mark_wait = 0.4
		_mind_meals()
	_deed_wait -= delta
	if _deed_wait <= 0.0 and (not _hits.is_empty() or not _dressed.is_empty() or not _bites.is_empty() or not _marks.is_empty()):
		_deed_wait = 0.04
		if together():
			Net.send({"op": WildNet.DEED, "t": WildNet.DEED, "h": _hits.slice(0, WildNet.MOST_DEEDS), "d": _dressed.slice(0, WildNet.MOST_DEEDS), "b": _bites.slice(0, WildNet.MOST_DEEDS), "m": _marks.slice(0, WildNet.MOST_DEEDS)})
		_hits = _hits.slice(WildNet.MOST_DEEDS)
		_dressed = _dressed.slice(WildNet.MOST_DEEDS)
		_bites = _bites.slice(WildNet.MOST_DEEDS)
		_marks = _marks.slice(WildNet.MOST_DEEDS)
	_wait -= delta
	if _wait > 0.0:
		return
	if not together():
		_parts.clear()
		return
	if _parts.is_empty():
		_say()
	# One message at a time: the server holds back a flood.
	_wait = SAY_EVERY / maxf(1.0, _parts.size())
	if _wait < 0.07:
		_wait = 0.07
	if not _parts.is_empty():
		told += 1
		Net.send({"op": WildNet.STATE, "t": WildNet.STATE, "g": _parts.pop_front()})


func _friends() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for friend: Variant in life.world.remotes.values():
		if is_instance_valid(friend) and friend.got_state:
			found.append(life.to_local(friend.global_position))
	return found


func _say() -> void:
	var friends := _friends()
	if friends.is_empty():
		return
	var now := WorldStimuli.now()
	var out: Array = []
	for key: Vector3i in life._groups:
		var all: Array = life._groups[key].filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion() and not one.dressed and one.slot >= 0)
		if all.is_empty() or all[0].led_by != 0:
			continue
		var gap := INF
		for at in friends:
			gap = minf(gap, at.distance_to(all[0].position))
		if gap > SEEN_FROM or now - float(_said.get(key, -9.0)) < (SAY_EVERY * 0.9 if gap < NEAR else SAY_FAR):
			continue
		_said[key] = now
		out.append([key.x, key.y, key.z, 1 if all[0].position.distance_to(life.here) > FAR_OFF else 0, all.slice(0, WildNet.MOST_ROWS).map(_row)])
	while not out.is_empty():
		# A few at a time: one message stays well under what the server takes.
		var part: Array = []
		var rows := 0
		while not out.is_empty() and part.size() < WildNet.MOST_GROUPS and rows + out[0][4].size() <= 16:
			rows += out[0][4].size()
			part.append(out.pop_front())
		_parts.append(part)


## The seconds until a body gets up as one of the infected, or 0.
static func _turns_in(body: Node3D) -> float:
	return maxf(0.1, snappedf(float(body.get_meta(&"turns_at")) - WorldStimuli.now(), 0.1)) if body.has_meta(&"turns_at") else 0.0


static func _row(one: Node3D) -> Array:
	return [one.slot, snappedf(one.position.x, 0.01), snappedf(one.position.y, 0.01), snappedf(one.position.z, 0.01), snappedf(one.rotation.y, 0.01), snappedf(one.eaten, 0.01) if one.dead else snappedf(one.speed, 0.1), _turns_in(one) if one.dead else one.holding(), snappedf(one.health, 0.01), roundi(one.torn * 100.0) if one.dead else one.calls, one.snaps, one.coat]


func accept(from: int, data: Dictionary) -> void:
	if from == Net.local_id or not life.world.remotes.has(from):
		return
	match String(data.get("t", data.get("op", ""))):
		WildNet.STATE:
			for group: Array in WildNet.clean_state(data):
				_hear(from, Vector3i(int(group[0]), int(group[1]), int(group[2])), int(group[3]) == 1, group[4])
		WildNet.DEED:
			var deeds := WildNet.clean_deeds(data)
			for hit: Array in deeds[0]:
				var one := _find(hit)
				if one and one.led_by == 0 and not one.dead:
					one.hit_from = life.to_global(Vector3(hit[5], hit[6], hit[7]))
					var how := int(hit[8]) if hit.size() > 8 else -1
					one.went_in = how if how >= 0 and how < Hunt.BLASTED else -1
					one.take_hit(hit[4], Zombie.Zone.BLAST if how == Hunt.BLASTED else Zombie.Zone.BODY)
			for row: Array in deeds[1]:
				_taken[str([int(row[0]), int(row[1]), int(row[2]), int(row[3])])] = WorldStimuli.now()
				var one := _find(row)
				if one:
					life.take_away(one)
			for mark: Array in deeds[3]:
				var one := _find(mark)
				# Only for the game that thinks for it: the others hear it from there.
				if one and one.dead and one.led_by == 0:
					one.eaten = maxf(one.eaten, clampf(mark[4], 0.0, 1.0))
					if int(mark[5]) == 1 and not one.has_meta(&"turns_at"):
						life.will_turn(one)
					elif int(mark[5]) == 2 and life.is_small(one) and one.position.distance_to(Vector3(mark[6], mark[7], mark[8])) < DRAGS:
						one.laid(Vector3(mark[6], mark[7], mark[8]), mark[9])
			for bite: Array in deeds[2]:
				if int(bite[0]) == Net.local_id and Vector3(bite[2], bite[3], bite[4]).distance_to(life.here) < 9.0 and _is_theirs(from, Vector3(bite[2], bite[3], bite[4])):
					life.hurt_me(bite[1], Vector3(bite[2], bite[3], bite[4]))


## Whether an animal that this friend's game thinks for is there, to have bitten anybody.
func _is_theirs(from: int, at: Vector3) -> bool:
	for herd: Array in life.wild_herds():
		for one: Variant in herd:
			if is_instance_valid(one) and one.led_by == from and one.position.distance_to(at) < 9.0:
				return true
	return false


func _find(row: Array) -> Node3D:
	for one: Variant in life._groups.get(Vector3i(int(row[0]), int(row[1]), int(row[2])), []):
		if is_instance_valid(one) and one.slot == int(row[3]) and not one.is_queued_for_deletion():
			return one
	return null


func _hear(from: int, key: Vector3i, far: bool, rows: Array) -> void:
	var mine: Array = life._groups.get(key, []).filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())
	if mine.is_empty():
		if rows.is_empty() or Vector3(rows[0][1], rows[0][2], rows[0][3]).distance_to(life.here) > (life.WAKE if not life.is_small_sort(key.z) else life.SMALL_WAKE + 30.0):
			return
	else:
		var led: int = mine[0].led_by
		var gap: float = mine[0].position.distance_to(life.here)
		if led == 0:
			var i_am_far := gap > FAR_OFF
			var better := i_am_far if i_am_far != far else from < Net.local_id
			if not better:
				return
		elif far and gap < CLOSE:
			# It is right here, and whoever thinks for it is a long way off.
			take_over(mine[0])
			return
		elif led != from and led < from and mine[0]._unheard < 1.0:
			return
	life._births = life._births.filter(func(row: Dictionary) -> bool: return row["key"] != key)
	var kept: Array = []
	for row: Array in rows:
		var turns_in := 0.0
		if float(row[7]) <= 0.0:
			turns_in = row[6]
			row[6] = 0
		var one: Node3D = null
		for other: Node3D in mine:
			if other.slot == int(row[0]) and other.coat == row[10]:
				one = other
		if one == null:
			if WorldStimuli.now() - float(_taken.get(str([key.x, key.y, key.z, int(row[0])]), -INF)) < FORGET_TAKEN:
				continue
			if float(row[7]) <= 0.0 and Vector3(row[1], row[2], row[3]).distance_to(life.here) > 140.0:
				continue
			one = life.raise_one(key, int(row[0]), row[10], Vector3(row[1], row[2], row[3]), row[4])
			if one == null:
				continue
			if float(row[7]) <= 0.0:
				one.led_by = from
				one.hit_from = one.global_position
				one.die()
		one.led_by = from
		if not one.dead:
			one.told(row)
			if float(row[7]) <= 0.0:
				one.hit_from = one.global_position
				one.die()
		if one.dead and float(row[7]) <= 0.0:
			Hunt.hide_told(one, clampf(float(row[8]) * 0.01, 0.0, 9.0))
			if turns_in > 0.0:
				# Should this game have to look after it by then.
				one.set_meta(&"turns_at", WorldStimuli.now() + minf(turns_in, 90.0))
			if row[5] > one.eaten:
				one.eaten = clampf(row[5], 0.0, 1.0)
				_marked[one.get_instance_id()] = one.eaten  # They know.
			if WorldStimuli.now() - float(_moved.get(one.get_instance_id(), -INF)) > 3.0:
				one.laid(Vector3(row[1], row[2], row[3]), row[4])
		kept.append(one)
	for other: Node3D in mine:
		if other not in kept and not other.dead:
			other.queue_free()
		elif other not in kept:
			kept.append(other)
	for one: Node3D in kept:
		one._unheard = 0.0
	life._groups[key] = kept


## From here on this game thinks for that herd.
func take_over(one: Node3D) -> void:
	for other: Variant in life.herd_of(one):
		if is_instance_valid(other):
			other.led_by = 0
			other._unheard = 0.0
			if other.dead:
				continue
			if &"home" in other:
				other.home = other.position
			other._settle(true)


func _name_of(one: Node3D) -> Array:
	var key: Vector3i = one.get_meta(&"group", Vector3i.ZERO)
	return [key.x, key.y, key.z, one.slot]


func _known(one: Node3D) -> bool:
	return one.slot >= 0 and together()


## `how` is where it went in, or Hunt.BLASTED.
func pass_hit(one: Node3D, amount: float, how: int) -> void:
	if _known(one):
		var from: Vector3 = life.to_local(one.hit_from)
		_hits.append(_name_of(one) + [snappedf(amount, 0.01), snappedf(from.x, 0.1), snappedf(from.y, 0.1), snappedf(from.z, 0.1), how])


func pass_dressed(one: Node3D) -> void:
	_taken[str(_name_of(one))] = WorldStimuli.now()
	if _known(one):
		_dressed.append(_name_of(one))


## The infected of this game killed a friend's animal.
func pass_turning(one: Node3D) -> void:
	if _known(one):
		_mark(one, 1)


func _mark(one: Node3D, what: int) -> void:
	_marked[one.get_instance_id()] = one.eaten
	_marks.append(_name_of(one) + [snappedf(one.eaten, 0.01), what, snappedf(one.position.x, 0.01), snappedf(one.position.y, 0.01), snappedf(one.position.z, 0.01), snappedf(one.rotation.y, 0.01)])


## What the animals of this game ate of a body that a friend's game looks after, and where its dogs took it.
func _mind_meals() -> void:
	var now: Dictionary[int, float] = {}
	for body: Variant in life.carcasses:
		if not is_instance_valid(body) or body.led_by == 0 or not _known(body):
			continue
		var id: int = body.get_instance_id()
		if is_instance_valid(body.held_by):
			_moved[id] = WorldStimuli.now()
			_mark(body, 2)
		elif _moved.has(id):
			# Once more, where it was put down.
			if WorldStimuli.now() - _moved[id] < 1.5:
				_mark(body, 2)
			elif WorldStimuli.now() - _moved[id] > 4.0:
				_moved.erase(id)
		if body.eaten > 0.0:
			now[id] = _marked.get(id, 0.0)
			if body.eaten > now[id] + 0.05:
				now[id] = body.eaten
				_mark(body, 0)
	_marked = now


## An animal that this game thinks for has bitten a friend.
func pass_bite(friend: Node3D, amount: float, at: Vector3) -> void:
	var peer: Variant = life.world.remotes.find_key(friend)
	if peer != null:
		_bites.append([int(peer), snappedf(amount, 0.1), snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)])
