extends RefCounted
## Everything the player's dogs know together: who is in the pack, what one of them has noticed for
## all the others, where home is, what the weather does to them, and what there is to smell, chase,
## eat and drink nearby. companion_dog.gd asks here and makes up its own mind.
##
## Whatever has to be looked for is looked for once for all of them, a few times a second.

const Spawns := preload("res://scripts/wildlife/wildlife_spawns.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Deer := preload("res://scripts/wildlife/wildlife_deer.gd")
const Cue := preload("res://scripts/wildlife/wildlife_hud.gd")
const Hands := preload("res://scripts/wildlife/dog_hands.gd")
const Errands := preload("res://scripts/wildlife/dog_errands.gd")
const Stick := preload("res://scripts/wildlife/dog_stick.gd")
const NEEDS := "res://scripts/survival/needs.gd"

const MOST := 8  # In all.
const ALONG := 4  # That walk with their person at once.
const LOOK_EVERY := 0.3
const HEARD_FOR := 6.0  # A bark is news to the others for this long.
const TRACK_EVERY := 1.0
const TRACK_LASTS := 90.0
const MOST_TRACKS := 24
const STICK_AFTER := Vector2(150.0, 320.0)  # Seconds until one of them thinks of a stick again.
const THROWN := 0.16  # Seconds until it leaves the hand, as in anim_action_mocap.gd.

## Yard of a base, from its core, where there may be room to lie. The first free ones are taken.
const YARD: Array[Vector2] = [
	Vector2(2.6, 9.0), Vector2(-2.6, 9.0), Vector2(4.4, 10.4), Vector2(-4.4, 10.4), Vector2(3.0, 12.0), Vector2(-3.0, 12.0), Vector2(5.6, 8.4), Vector2(-5.6, 8.4),
	Vector2(9.0, 3.0), Vector2(-9.0, 3.0), Vector2(9.0, -3.0), Vector2(-9.0, -3.0), Vector2(3.0, -9.0), Vector2(-3.0, -9.0), Vector2(0.0, 11.0), Vector2(0.0, -11.0),
	Vector2(1.5, 7.0), Vector2(-1.5, 7.0), Vector2(7.0, 7.0), Vector2(-7.0, 7.0), Vector2(7.0, -7.0), Vector2(-7.0, -7.0), Vector2(11.0, 0.0), Vector2(-11.0, 0.0),
]

var life: Node3D
var dogs: Array[Node3D] = []
## scripts/survival/needs.gd, once there is one.
var needs: Script

# How things are, for all of them.
var night := 0.0
var heat := 0.0
var cold := 0.0
var rain := 0.0
var wind := Vector3.ZERO
var pace := 0.0  # Of their person, metres a second,
var going := Vector3.FORWARD  # and the way they go.
var still := 0.0  # Seconds since they last went anywhere.
var sneaking := false
var aiming := false
var riding := false
var cabin := {}  # The pod that they are in, see cabin_now() in tunnel_transit.gd.
var quiet_for := 0.0  # Seconds without a foe near any of them.
var howled := 0.0  # Seconds left in which a howl is still answered.
var foes: Array[Node3D] = []

var hands: Hands  # The player's, on a dog.
var errands: Errands
var stick: Stick
var stick_again := 40.0

var _throw_in := -1.0
var _throw_way := Vector3.FORWARD

var _look_wait := 0.0
var _was := Vector3.INF
var _warned: Dictionary[int, float] = {}
var _tracks: Array[Array] = []  # [who, where, until when]
var _track_wait := 0.0
var _track_turn := 0
var _sniffed: Dictionary[int, Array] = {}  # Dog -> the places that it knows by now.
var _beds: Array[Vector3] = []
var _beds_for := []
var _room := SphereShape3D.new()


func _init(manager: Node3D) -> void:
	life = manager
	hands = Hands.new(manager)
	errands = Errands.new(manager)
	_room.radius = 0.45
	if ResourceLoader.exists(NEEDS):
		needs = load(NEEDS)


func tick(delta: float) -> void:
	for i in range(dogs.size() - 1, -1, -1):
		if not is_instance_valid(dogs[i]) or dogs[i].is_queued_for_deletion():
			dogs.remove_at(i)
	howled = maxf(0.0, howled - delta)
	errands.tick(delta)
	_mind_stick(delta)
	_mind_person(delta)
	_mind_rod(delta)
	_look_wait -= delta
	if _look_wait > 0.0 or dogs.is_empty():
		return
	_look_wait = LOOK_EVERY
	_mind_weather()
	foes = life.dog_foes()
	_mind_beds()
	quiet_for = quiet_for + LOOK_EVERY if not dogs.any(func(dog: Node3D) -> bool: return is_instance_valid(dog.foe)) else 0.0
	_mind_tracks()


func _mind_person(delta: float) -> void:
	var here: Vector3 = life.here
	var pods: Variant = life.world.get("tunnel_transit")
	cabin = pods.cabin_now() if is_instance_valid(pods) else {}
	if cabin.get("moving", false):
		# They stand in a room, however fast that is.
		_was = here
		pace = 0.0
		still += delta
	elif _was.is_finite() and delta > 0.0:
		var step := (here - _was) * Vector3(1, 0, 1)
		var fast := step.length() / delta
		pace = lerpf(pace, fast if fast < 30.0 else 0.0, 1.0 - exp(-7.0 * delta))
		if fast > 0.5 and fast < 30.0:
			var yaw := lerp_angle(atan2(-going.x, -going.z), atan2(-step.x, -step.z), 1.0 - exp(-3.5 * delta))
			going = Basis(Vector3.UP, yaw) * Vector3.FORWARD
		still = 0.0 if pace > 0.4 else still + delta
	_was = here
	sneaking = life.player.net_crouching == true
	aiming = life.player.is_aiming()
	riding = life.riding() or cabin.get("moving", false)


func _mind_weather() -> void:
	var sky: Node = life.zone.atmosphere
	night = WorldAtmosphere.light_trigger_at(sky.time_of_day)
	var weather: RegionalWeather = sky.weather
	if weather == null:
		return
	var part := RegionalWeather.Part
	rain = weather.part(part.RAIN)
	wind = weather.wind()
	var air: float = Climate.temperature(life.here.x, life.here.z)
	heat = clampf(inverse_lerp(18.0, 38.0, air), 0.0, 1.0)
	cold = clampf(inverse_lerp(14.0, -16.0, air) + rain * 0.2, 0.0, 1.0)


func under_roof(at: Vector3) -> bool:
	return not life.ray(at + Vector3.UP * 0.8, at + Vector3.UP * 14.0).is_empty()


# Who is in it

func along() -> Array[Node3D]:
	return dogs.filter(func(dog: Node3D) -> bool: return dog.order == dog.Order.FOLLOW)


func full() -> bool:
	return dogs.size() >= MOST


func room_along(for_one: Node3D = null) -> bool:
	return along().filter(func(dog: Node3D) -> bool: return dog != for_one).size() < ALONG


# Sticks

func _mind_stick(delta: float) -> void:
	if not is_instance_valid(stick):
		stick = null
		return
	if _throw_in >= 0.0:
		_throw_in -= delta
		if _throw_in < 0.0:
			stick.show()
			stick.throw(_hand(), _throw_way)
			life.Audio.play("flap", stick.global_position)
	stick.tick(delta)
	var far: float = stick.position.distance_to(life.here)
	if stick.by == null and (far > 60.0 or not stick.live and far > 14.0 or stick.idle > stick.LASTS):
		stick.queue_free()
		stick = null


## Whether now is a time to go and find one: outdoors, in the light, with nothing going on.
func may_play(dog: Node3D) -> bool:
	return stick == null and WorldStimuli.now() > stick_again and quiet_for > 14.0 and still > 12.0 and night < 0.6 and not aiming and life.player.health > 30.0 \
			and dog.position.distance_to(life.here) < 14.0 and not dogs.any(func(other: Node3D) -> bool: return other != dog and other.doing == &"find_stick") \
			and not under_roof(life.here) and not life.under_ground(life.here)


func take_stick(dog: Node3D) -> void:
	stick_again = WorldStimuli.now() + life.dice.randf_range(STICK_AFTER.x, STICK_AFTER.y)
	if stick == null:
		stick = Stick.new(life)
		life.add_child(stick)
	stick.held(dog)


## By the player, or by a friend who has it at their feet and looks along `way`.
func throw_stick(way: Vector3) -> bool:
	if not is_instance_valid(stick) or not stick.free_to_take() or _throw_in >= 0.0:
		return false
	life.player.act("throw")
	_throw_in = THROWN
	_throw_way = way
	stick.hide()
	return true


func _hand() -> Vector3:
	return life.here + Vector3.UP * 1.5 + _throw_way * 0.5


# At the water

## Seconds that the dogs still take their person to be fishing, after the line has come in.
const LINGERS := 14.0
const GRIEVES := 4.5
var fishing := 0.0
var bait := Vector3.INF  # Where the line went in last.
var tug := 0.0  # What line_out() says of the fish at the bait.
var lost := 0.0  # Seconds left of looking for the one that got away.
var _fought := false


func _mind_rod(delta: float) -> void:
	lost = maxf(0.0, lost - delta)
	fishing = maxf(0.0, fishing - delta)
	tug = 0.0
	var rod: Variant = life.world.get("fishing")
	if not is_instance_valid(rod) or dogs.is_empty():
		return
	var out: Array = rod.line_out()
	if not out.is_empty():
		bait = life.to_local(life.zone.to_global(out[0]))
		tug = out[1]
		fishing = LINGERS
		lost = 0.0
	var fights: bool = rod.phase == rod.Phase.FIGHT
	if fights:
		bait = life.to_local(life.zone.to_global(rod.lure))
		fishing = LINGERS
	elif rod.phase == rod.Phase.AWAY:
		fishing = 0.0
	elif _fought and rod.phase == rod.Phase.READY:
		lost = GRIEVES
	elif _fought and rod.phase == rod.Phase.SHOW:
		fishing = LINGERS
		for dog in dogs:
			if dog.doing == &"angle":
				dog.bond = minf(1.0, dog.bond + 0.008)
	_fought = fights


## What fishing.gd says of the fish on the player's line, with the place as the dogs know places.
func on_the_line() -> Array:
	var rod: Variant = life.world.get("fishing")
	var fish: Array = rod.on_the_line() if is_instance_valid(rod) else []
	if not fish.is_empty():
		fish[6] = life.to_local(life.zone.to_global(fish[0] + fish[6])) - life.to_local(life.zone.to_global(fish[0]))
		for i: int in [0, 5]:
			fish[i] = life.to_local(life.zone.to_global(fish[i]))
	return fish


func in_water(at: Vector3) -> bool:
	var spot: Vector3 = life.zone.to_local(life.to_global(at))
	return not life.world.fishing.waters.at(spot.x, spot.z).is_empty()


# Close by

## How many others lie against the player.
func beside(but: Node3D = null) -> int:
	return dogs.filter(func(dog: Node3D) -> bool: return dog != but and dog.doing == &"beside").size()


## The warmth of the dogs that lie against the player, 0 to 1. Two of them are as good as a blanket.
func warmth() -> float:
	var sum := 0.0
	for dog in dogs:
		if dog.doing == &"beside" and dog.speed < 0.1 and dog.position.distance_to(life.here) < 1.3:
			sum += 0.6
	return minf(sum, 1.0)


## [who, where] of a person near here who is down, or badly hurt in the case of their own. `who` is null for that one.
func fallen_near(at: Vector3) -> Array:
	if (life.player.dying or life.player.health < 22.0) and life.here.distance_to(at) < 40.0:
		return [null, life.here]
	for friend: Variant in life.world.remotes.values():
		if is_instance_valid(friend) and friend.has_method("is_down") and friend.is_down():
			var spot: Vector3 = life.to_local(friend.global_position)
			if spot.distance_to(at) < 25.0 and spot.distance_to(life.here) < 40.0:
				return [friend, spot]
	return []


func names() -> Array:
	return dogs.map(func(dog: Node3D) -> String: return dog.dog_name)


## Another dog is standing there.
func room_at(at: Vector3, but: Node3D) -> bool:
	return dogs.all(func(dog: Node3D) -> bool: return dog == but or dog.position.distance_to(at) > 1.1)


func hurt_mate(dog: Node3D) -> Node3D:
	for other in dogs:
		if other != dog and other.downed and other.position.distance_to(dog.position) < 25.0:
			# Two at its side are enough. The others keep watch.
			if dogs.filter(func(one: Node3D) -> bool: return one != dog and one.doing == &"tend" and one.mark == other).size() < 2:
				return other
	return null


## Those near enough to count on in a fight.
func near_mates(dog: Node3D) -> int:
	return dogs.filter(func(other: Node3D) -> bool: return other != dog and not other.downed and other.position.distance_to(dog.position) < 12.0).size() + (1 if life.here.distance_to(dog.position) < 12.0 else 0)


func foes_near(at: Vector3, reach: float) -> int:
	return foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and foe.get("dead") != true and foe.get("asleep") != true and life.to_local(foe.global_position).distance_to(at) < reach).size()


## Each comes from a side of its own when several go for one: which way round it, from that foe.
func side_of(foe: Node3D, dog: Node3D) -> Vector3:
	var on_it := dogs.filter(func(other: Node3D) -> bool: return other.foe == foe and not other.downed)
	if on_it.size() < 2:
		return Vector3.ZERO
	return Vector3.FORWARD.rotated(Vector3.UP, TAU * on_it.find(dog) / on_it.size() + foe.rotation.y) * 1.3


func note_warning(id: int) -> void:
	if _warned.size() > 40:
		_warned.clear()
	_warned[id] = WorldStimuli.now() + HEARD_FOR


func warned_of(id: int) -> bool:
	return _warned.get(id, 0.0) > WorldStimuli.now()


## Somebody lively, rested and doing nothing better, or already asking for it.
func playmate(dog: Node3D) -> Node3D:
	var best: Node3D = null
	for other in dogs:
		if other == dog or other.downed or other.order == other.Order.FOLLOW and dog.order != dog.Order.FOLLOW or other.position.distance_to(dog.position) > 14.0:
			continue
		if other.doing == &"play" and other.mark == dog:
			return other
		if best == null and other.doing in [&"", &"sniff", &"watch"] and other.nature["lively"] > 0.45 and other.wind > 0.5 and other.wanted_speed < 2.0:
			best = other
	return best


func resting_mate(dog: Node3D) -> Node3D:
	for other in dogs:
		if other != dog and other.doing == &"rest" and other.speed < 0.1 and other.position.distance_to(dog.position) < 9.0 and dog.nature["close"] > 0.45:
			return other
	return null


# Home

func has_home() -> bool:
	var base: Node3D = life.world.get("player_bases")
	return is_instance_valid(base) and base.planted()


func at_home(at: Vector3) -> bool:
	return has_home() and life.world.player_bases.at_home(at)


## Where this one sleeps in its owner's yard. It moves with the base.
func bed_of(dog: Node3D) -> Vector3:
	if not has_home():
		return dog.home
	if _beds.is_empty():
		_mind_beds()
	var mine := dogs.filter(func(other: Node3D) -> bool: return other.order == other.Order.HOME).find(dog)
	return _beds[maxi(mine, 0) % _beds.size()]


func _mind_beds() -> void:
	if not has_home():
		_beds.clear()
		_beds_for.clear()
		return
	var base: Node3D = life.world.player_bases
	var core: Vector3 = base._at
	var near: bool = life.here.distance_to(core) < 60.0
	var now := [core, base._yaw, hash(base._bays), base.walls_tier, near]
	if now == _beds_for:
		return
	_beds_for = now
	_beds.clear()
	for off in YARD:
		var at := core + Vector3(off.x, 0, off.y).rotated(Vector3.UP, base._yaw)
		if near:
			var hit: Dictionary = life.ray(at + Vector3.UP * 1.6, at + Vector3.DOWN * 2.4)
			if hit.is_empty() or (hit["normal"] as Vector3).y < 0.9 or not _is_free(hit["position"] + Vector3.UP * 0.62):
				continue
			at.y = life.to_local(hit["position"]).y
		_beds.append(at)
	if _beds.is_empty():
		_beds.append(core + Vector3(0, 0, 3).rotated(Vector3.UP, base._yaw))


func _is_free(at: Vector3) -> bool:
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = _room
	ask.transform.origin = at
	ask.collision_mask = 1
	ask.exclude = [life.player.get_rid()]
	return life.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


## The next place on its walk round the yard.
func round_of(dog: Node3D, step: int) -> Vector3:
	return _beds[posmod(dog.soul + step * 3, _beds.size())] if not _beds.is_empty() else dog.home


## Left alone too long where it was told to stay.
func catch_up(dog: Node3D) -> void:
	if has_home():
		dog.set_order(dog.Order.HOME)
	elif room_along():
		dog.set_order(dog.Order.FOLLOW)
	else:
		dog._left_behind = 0.0


# What there is to eat, drink and smell

func bowl_near(at: Vector3, what: StringName, reach: float) -> Node3D:
	var best: Node3D = null
	for bowl: Node in life.get_tree().get_nodes_in_group(&"dog_bowls"):
		if bowl is Node3D and bowl.is_inside_tree() and float(bowl.holds(what)) > 0.0:
			var gap := life.to_local(bowl.global_position).distance_to(at)
			if gap < reach:
				reach = gap
				best = bowl
	return best


## Dry ground at the water's edge, or INF.
func river_near(at: Vector3, reach: float) -> Vector3:
	if not WorldField.has_river(at.z):
		return Vector3.INF
	var field := Places.field()
	var middle := field.river_x(at.z)
	var side := signf(at.x - middle)
	if absf(at.x - middle) > reach + WorldField.RIVER_HALF + 8.0:
		return Vector3.INF
	var level := field.river_level(at.z)
	for i in 24:
		var x := middle + side * (WorldField.RIVER_HALF * 0.4 + i)
		var y := Places.height_at(x, at.z)
		if y > level + 0.05:
			var bank := Vector3(x, y, at.z)
			return bank if bank.distance_to(at) < reach and y < level + 0.9 else Vector3.INF
	return Vector3.INF


## Something small that was shot and lies about.
func small_game_near(at: Vector3, reach: float) -> Node3D:
	for body: Variant in life.carcasses:
		if is_instance_valid(body) and life.is_small(body) and not body.dressed and not is_instance_valid(body.held_by) and body.position.distance_to(at) < reach:
			if not body.brought:
				return body
	return null


func rabbit_near(at: Vector3, reach: float) -> Node3D:
	for rabbit: Variant in life.rabbits:
		if is_instance_valid(rabbit) and not rabbit.dead and rabbit.position.distance_to(at) < reach:
			return rabbit
	return null


## The nearest game that this nose can find and has not shown yet. A scent carries down the wind, and
## blood twice as far.
func scent_for(dog: Node3D, nose: float) -> Node3D:
	var best: Node3D = null
	var least := 1.0
	var blows := wind.normalized()
	for herd: Array in [life.deer, life.grazers, life.boars, life.rabbits, life.fowl]:
		for one: Variant in herd:
			if not is_instance_valid(one) or one.dead or dog._told.get(one.get_instance_id(), 0.0) > WorldStimuli.now():
				continue
			var out: Vector3 = one.position - dog.position
			var reach := nose * lerpf(0.55, 1.1, 0.5 - 0.5 * out.normalized().dot(blows)) * (0.45 if life.is_small(one) else 1.0) * (2.4 if one.is_bleeding() else 1.0)
			if out.length() / reach < least:
				least = out.length() / reach
				best = one
	return best


## What has gone by leaves a track, and a dog wants to know who that was.
func _mind_tracks() -> void:
	_track_wait -= LOOK_EVERY
	if _track_wait > 0.0:
		return
	_track_wait = TRACK_EVERY
	var now := WorldStimuli.now()
	_tracks = _tracks.filter(func(row: Array) -> bool: return row[2] > now)
	if _tracks.size() >= MOST_TRACKS:
		return
	var walkers: Array[Node3D] = []
	walkers.append_array(foes)
	for herd: Array in [life.deer, life.boars, life.rabbits, life.strays]:
		for one: Variant in herd:
			if is_instance_valid(one):
				walkers.append(one)
	for friend: Variant in life.world.remotes.values():
		if is_instance_valid(friend):
			walkers.append(friend)
	if walkers.is_empty():
		return
	_track_turn += 1
	var one: Variant = walkers[_track_turn % walkers.size()]
	if not is_instance_valid(one):
		return
	var at: Vector3 = life.to_local(one.global_position)
	if at.distance_to(life.here) < 60.0 and _tracks.all(func(row: Array) -> bool: return (row[1] as Vector3).distance_to(at) > 4.0):
		_tracks.append([one.get_instance_id(), at, now + TRACK_LASTS])


## [who, where] of something nearby that this dog has not had its nose in, or [].
func worth_a_sniff(dog: Node3D) -> Array:
	var known: Array = _sniffed.get(dog.get_instance_id(), [])
	var best := []
	var least := 13.0
	var weigh := func(who: Node3D, at: Vector3) -> Array:
		if absf(at.y - dog.position.y) > 1.5 or known.any(func(spot: Vector3) -> bool: return spot.distance_to(at) < 2.5):
			return [INF]
		return [at.distance_to(dog.position), who, at]
	var rows: Array[Array] = []
	for body: Variant in life.carcasses + life.strays:
		if is_instance_valid(body):
			rows.append(weigh.call(body, body.position))
	for track in _tracks:
		rows.append(weigh.call(null, track[1]))
	for row in rows:
		if row[0] < least:
			least = row[0]
			best = [row[1], row[2]]
	return best


func sniffed(dog: Node3D, _what: Node3D, at: Vector3) -> void:
	var known: Array = _sniffed.get_or_add(dog.get_instance_id(), [])
	known.append(at)
	if known.size() > 12:
		known.pop_front()


## A tracker or a pointer lets its person see where the game is.
func show_game(dog: Node3D, game: Node3D) -> void:
	if dog.position.distance_to(life.here) < 60.0:
		life.cue.point_at(game.position, "%s  ·  %s" % [dog.dog_name.to_upper(), String(game.called()).to_upper()], Cue.GREEN)


# Words to all of them

## What the whistle would do just now: [words, whether it does anything].
func whistle_words() -> Array:
	if dogs.is_empty():
		return ["No dogs yet", false]
	var with := along().size()
	if _out().size() > 0:
		return ["Let go to call them back", true]
	if _callable().is_empty():
		return ["Let go to make them stay" if with > 1 else "Let go to make it stay", with > 0]
	return ["Let go to call them in", true]


func _callable() -> Array[Node3D]:
	var waiting := dogs.filter(func(dog: Node3D) -> bool: return dog.order != dog.Order.FOLLOW and not dog.downed and dog.position.distance_to(life.here) < 160.0)
	waiting.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.distance_to(life.here) < b.position.distance_to(life.here))
	return waiting.slice(0, maxi(0, ALONG - along().size()))


## Those that are off on an errand.
func _out() -> Array[Node3D]:
	return dogs.filter(func(dog: Node3D) -> bool: return dog.errand != &"" and not dog.downed)


func whistle() -> void:
	life.Audio.play("whistle", life.player.global_position + Vector3.UP * 1.6)
	var out := _out()
	if not out.is_empty():
		for dog in out:
			dog.recall()
		life.say("%s comes back" % out[0].dog_name if out.size() == 1 else "They come back")
		return
	var waiting := _callable()
	if waiting.is_empty():
		for dog in along():
			bid_stay(dog)
		life.say("They stay here" if dogs.size() > 1 else "%s stays here" % dogs[0].dog_name)
		return
	for dog in waiting:
		dog.set_order(dog.Order.FOLLOW)
	life.say("%s comes along" % waiting[0].dog_name if waiting.size() == 1 else "%d dogs come along" % waiting.size())


## In its own yard a dog that is told to stay is at home there.
func bid_stay(dog: Node3D) -> void:
	dog.set_order(dog.Order.HOME if at_home(dog.position) else dog.Order.STAY)
