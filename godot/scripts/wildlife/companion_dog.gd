extends "res://scripts/wildlife/wild_animal.gd"
## A dog. As a stray it wanders by a camp, a barn or a roadside until somebody feeds it or wins
## it over. From then on it goes where its person goes, or stays at home, and lies down hurt
## rather than ever being lost.
##
## What it does comes from what it hears, smells and needs, weighed by its nature: _choose looks at
## all of that a few times a second and takes what matters most just then. dog_breeds.gd has the
## natures, wildlife_manager.gd what the pack knows together, dog_rig.gd the movements.

signal warned(at: Vector3, gap: float, what: String)
signal changed

const Breeds := preload("res://scripts/wildlife/dog_breeds.gd")
const Body := preload("res://scripts/wildlife/dog_body.gd")
const DogRig := preload("res://scripts/wildlife/dog_rig.gd")
const Poses := preload("res://scripts/wildlife/dog_poses.gd")
const Pose := Poses.Pose

enum Order { STRAY, FOLLOW, STAY, HOME }
const ORDER_WORDS: Array[String] = ["stray", "follow", "stay", "home"]

const NAMES := Breeds.NAMES
const COLLAR := Color("E8452C")
const HEALTH := 100.0  # Of a middling dog. Each breed has its own.
const HEEL := 2.3  # It stops this close to its person...
const LAG := 3.6  # ...and gets up once they are this far off.
const TRAIL_STEP := 0.7
const TRAIL_MOST := 120
const LOST := 48.0
const FLOOR := 1.8  # Further up or down than this is another floor.
const PARTED := 3.0  # Seconds without getting nearer to its person there.
const WANDER := 3.2
const FIRE_PULL := 18.0
const THINK_EVERY := 0.025
const SENSE_EVERY := 0.3
const CHOOSE_EVERY := 0.6
const BARKS_EACH := 4  # For one thing. After that it only stares and growls.
const GUARD := 8.5  # Whatever is awake and this close to its person is fought off.
const LEASH := 15.0
const BITE_REACH := 1.35
const PETTING := 1.8
const TRUST_PET := 0.34
const REVIVED := 50.0
const COMES_ROUND := 100.0  # Seconds after which it gets up by itself.
const WAITS_FOR := 60.0  # Left behind this long, one told to stay comes after its person.
const NEEDY := 30.0  # Of 100. As scripts/survival/needs.gd has it.
const LEAD := 9.0  # How far ahead of its person it follows a scent before it waits.
const FULL_GAME := 45.0
const ERRANDS: Array[StringName] = [&"get", &"fetch", &"go"]
const REACHES := Vector2(28.0, 90.0)  # Metres from its person that it goes when told: at first, and once it has learned.
const GIVES_UP := 50.0
const PRAISE := 9.0  # Seconds after a job in which a hand on it is praise for that.
const STICKS: Array[StringName] = [&"find_stick", &"bring_stick", &"chew", &"tease"]
const PLACES := {&"get": "Attack", &"fetch": "Fetch", &"go": "Scout"}
const SCARE_NEAR := 20.0
const Ride := preload("res://scripts/wildlife/dog_ride.gd")
const BIG := 4.0  # Kilos of a fish that is worth a bark in the water,
const HUGE := 9.0  # and of one that has to be laid on the ground, which is an event.
const LETS_GO := 2.2  # Seconds left of crew.lost when it turns to its person.

## What they all know together: dog_pack.gd.
var crew: RefCounted
var order := Order.STRAY
var dog_name := ""
var fur := ""
## A number for life, from which its nature comes.
var soul := 0
var nature: Dictionary[String, float] = {}
var breed: Dictionary = {}
var site := -1
var downed := false
var trust := 0.0
## How much it has been through with its person, 0 to 1.
var bond := 0.4
## Fights it has come out of. It gets harder to hit.
var fights := 0
## How often each kind of infected has hurt it.
var hurt_by_kind: Dictionary[int, int] = {}
## How well it knows each thing that it can be told, 0 to 1.
var skills: Dictionary[StringName, float] = {&"get": 0.0, &"fetch": 0.0, &"go": 0.0}
## What it was told to do just now, with whom, and where.
var errand := &""
var errand_on: Node3D
var errand_at := Vector3.INF
## It was sent here, and comes along again once its person has caught up with it.
var posted := false
## Something of the player's own loot that it brings.
var cargo: Node3D
## 0 to 100, full when nothing is known. scripts/survival/needs.gd says how fast they go.
var food := 100.0
var water := 100.0
var appetite := 1.0
## Breath left, 0 to 1.
var wind := 1.0
var wet := 0.0
var foe: Node3D
var barks := 0
var bites := 0
var pets := 0
var home := Vector3.ZERO
## What it is about just now, and with whom or where.
var doing := &""
var mark: Node3D
var spot := Vector3.INF
var pose := Pose.STAND
## What it has in its mouth.
var carries: Node3D
## Places where it was hurt: [place, how much that still counts].
var scares: Array[Array] = []

var ride: Ride  # While it is in a pod.

var _worth := 0.0
var _doing_for := 0.0
var _trail: Array[Vector3] = []
var _on_trail := false
var _resting := true
var _idle := 0.0
var _sense_wait := randf() * SENSE_EVERY
var _choose_wait := randf() * CHOOSE_EVERY
var _bark_wait := 0.0
var _barked_at: Dictionary[int, int] = {}
var _told: Dictionary[int, float] = {}  # Game that it has shown its person, and until when that counts.
var _bite_wait := 0.0
var _petted := 0.0
var _eating := 0.0
var _down_for := 0.0
var _hurt_wait := 0.0
var _voice_wait := 6.0
var _stuck := 0.0
var _stuck_at := Vector3.ZERO
var _left_behind := 0.0
var _parted := 0.0
var _parted_by := 0.0
var _uneasy := 0.0  # Seconds left of being on edge.
var _slot_wait := 0.0
var _slot := Vector3.INF
var _gone_from_them := 0.0  # How long its person has been away, until it has greeted them.
var _curious := 0.0
var _dry_here := false
var _howls_again := 0.0
var _beat := 0
var _mind_left := randf() * THINK_EVERY
var _legs_left := randf() * 0.011  # So that not all of them are posed in the same frame.
var _part := 0  # Of what it is doing.
var _errand_for := 0.0
var _errand_wait := 0.0
var _errand_part := 0
var _errand_left := 0.0
var _nosed: Array[Vector3] = []
var _praise := 0.0
var _landed_for := 0.0  # Seconds since the fish it watched came out of the water.
var _by_fish := Vector2.ZERO  # Where along that it stands, and on which side.
var _felt := false  # It has said that something bites.
var _last_word := &""
var _met := false
var _friend := Vector3.INF  # Who strokes it, when that is not its own person.
var _stroked := 0.0
var _stroke_for := 0.0


func _make_rig() -> Rig:
	return DogRig.new()


func _looks() -> String:
	return "%s:%s" % [coat, fur]


func setup(manager: Node3D, kind: String, at: Vector3, yaw: float) -> void:
	super(manager, kind, at, yaw)
	crew = manager.crew
	breed = Breeds.BREEDS[kind]
	fur = Body.coat_of(kind, fur)
	set_soul(soul)
	full_health = breed["health"]
	health = full_health
	appetite = breed["eats"]
	agile = 6.5
	_acceleration = 14.0
	dog_name = NAMES[kind][0]


func set_soul(number: int) -> void:
	soul = number
	nature = Breeds.nature(coat, soul)
	_learn()


func _ready() -> void:
	super()
	add_to_group(&"dogs")
	home = position
	if order == Order.STRAY:
		rig.sit = 1.0
	else:
		rig.wear_collar(COLLAR)
	rig.snap()


func is_companion() -> bool:
	return order != Order.STRAY


func called() -> String:
	return Breeds.title(coat)


func voice(what: String, up := 0.6) -> void:
	Audio.play(what, global_position + Vector3.UP * up * float(rig.plan["tall"]) * 1.6, breed["voice"])


## Fed or petted often enough: it is yours now.
func befriend() -> void:
	order = Order.FOLLOW
	trust = 1.0
	rig.wear_collar(COLLAR)
	_trail.clear()
	_petted = PETTING
	_drop_it()
	changed.emit()


func pet() -> void:
	pets += 1
	_petted = PETTING
	voice("pant")
	if order == Order.STRAY:
		# One that keeps its distance takes longer.
		trust = minf(1.0, trust + TRUST_PET * lerpf(0.82, 1.12, nature["close"]))
	else:
		bond = minf(1.0, bond + 0.02)


## A hand on it, for this long. `touching` is false while it is still on its way to that hand.
func stroked(delta: float, touching: bool) -> void:
	_petted = maxf(_petted, 0.5)
	_stroked = 0.25
	if not touching:
		return
	_stroke_for += delta
	if _voice_wait <= 0.0:
		_voice_wait = 2.4
		voice("pant")
	if order == Order.STRAY:
		trust = minf(1.0, trust + delta * 0.16 * lerpf(0.7, 1.2, nature["close"]))
		return
	bond = minf(1.0, bond + delta * 0.004)
	# It calms down, and what it was afraid of here counts for less.
	_uneasy = maxf(0.0, _uneasy - delta * 3.0)
	for row in scares:
		if (row[0] as Vector3).distance_to(position) < SCARE_NEAR:
			row[1] = maxf(0.0, float(row[1]) - delta * 0.08)
	health = minf(full_health, health + delta * 3.0)
	if _praise > 0.0 and _stroke_for > 0.5:
		_praise = 0.0
		learn(_last_word, 0.09)
		life.say("Good dog. %s gets better at %s" % [dog_name, crew.errands.WORDS[_last_word]])
	if _stroke_for > 2.0 and nature["lively"] > 0.5 and crew.quiet_for > 10.0:
		crew.stick_again = minf(crew.stick_again, WorldStimuli.now() + 2.0)


## By the hand of a friend, who is there. It stays with them for as long as that goes on.
func petted_by(at: Vector3) -> void:
	_petted = maxf(_petted, 0.9)
	_friend = at
	if speed < 0.2:
		heading = ((at - position) * Vector3(1, 0, 1)).normalized()


func let_go() -> void:
	_petted = minf(_petted, 0.45)
	_stroked = 0.0
	_stroke_for = 0.0


## On its back only for somebody it is sure of, and with nothing about.
func rolls_over() -> bool:
	return _stroke_for > 2.4 and order != Order.STRAY and bond > 0.5 and nature["close"] + bond > 1.05 and _uneasy <= 0.0


func bandage(amount: float) -> void:
	health = minf(full_health, health + amount)
	bond = minf(1.0, bond + 0.03)
	_petted = PETTING


func learn(word: StringName, much: float) -> void:
	if skills.has(word):
		var had := skills[word]
		skills[word] = minf(1.0, had + much * lerpf(0.7, 1.35, nature["clever"]) * (1.0 - had * 0.5))


func eat(amount: float) -> void:
	food = clampf(food + amount, 0.0, 100.0)
	_eating = 2.6
	bond = minf(1.0, bond + 0.01)


func drink(amount: float) -> void:
	water = clampf(water + amount, 0.0, 100.0)
	_eating = 2.6


## 1 when it has all it needs, down to 0.6 on an empty stomach.
func strength() -> float:
	return lerpf(0.6, 1.0, clampf(minf(food, water) / NEEDY, 0.0, 1.0))


func needs_words() -> String:
	if downed:
		return "Hurt"
	if water < NEEDY:
		return "Thirsty"
	if food < NEEDY:
		return "Hungry"
	return "Hurt" if health < full_health * 0.45 else ("Worn out" if wind < 0.2 else "")


func set_order(now: Order) -> void:
	posted = false
	_errand_off()
	order = now
	_trail.clear()
	_left_behind = 0.0
	foe = null
	wanted_speed = 0.0
	home = position
	_drop_it()
	changed.emit()


func toggle_order() -> void:
	if order == Order.FOLLOW:
		crew.bid_stay(self)
	else:
		set_order(Order.FOLLOW)


## Its person has the crosshair on it.
func looked_at() -> void:
	if doing != &"beside":  # One that lies against them stays down.
		_curious = 0.4


## With four of them at one's side every frame counts. A mind that works forty times a second is quick
## enough, and legs are posed in every other frame when frames are short.
func tick(delta: float) -> void:
	if ride == null:
		_board()
	if ride:
		_ride(delta)
		return
	if _skipped > 0.0 or position.distance_squared_to(life.here) > 3600.0 or delta > 1.0 / 45.0:
		_mind_left = 0.0
		super(delta)
		return
	away = position.distance_to(life.here)
	_tick_blow(delta)
	_mind_left += delta
	if _mind_left >= THINK_EVERY:
		think(_mind_left)
		_mind_left = 0.0
	move(delta)
	rig.pace = speed
	_legs_left += delta
	if _legs_left >= pose_every(away, position - life.here, life.player_view()):
		rig.pose(_legs_left)
		_legs_left = 0.0


## Seconds between two poses: the legs of one far off or behind the camera need no more than this.
static func pose_every(gap: float, out: Vector3, view: Vector3) -> float:
	if gap > 7.0 and out.dot(view) < 0.0:
		return 0.05
	return 1.0 / 90.0 if gap < 25.0 else 1.0 / 45.0


# In a pod

# It goes in behind its person. With the doors shut it is in there with them, wherever it was.
func _board() -> void:
	var cabin: Dictionary = crew.cabin
	if cabin.is_empty() or order != Order.FOLLOW or downed or position.distance_to(life.here) > (200.0 if cabin["moving"] else LOST) or crew.hands.dog == self:
		return
	if not cabin["moving"] and (is_instance_valid(foe) or not Ride.can_walk(cabin, cabin["pod"].global_transform.affine_inverse() * global_position)):
		return
	foe = null
	_errand_off()
	_drop_it()
	_trail.clear()
	_petted = 0.0
	_stroked = 0.0
	ride = Ride.new(self, cabin)


func _ride(delta: float) -> void:
	var pods: Node3D = life.world.tunnel_transit
	var end: float = pods.open_end(ride.pod) if is_instance_valid(ride.pod) else 0.0
	var with_them: bool = crew.cabin.get("pod") == ride.pod
	if not is_instance_valid(ride.pod) or end == 0.0 and not with_them:
		# The pod went without them.
		rejoin()
		return
	var moving: bool = end == 0.0
	_petted = maxf(0.0, _petted - delta)
	_mind_body(delta)
	away = position.distance_to(life.here)
	if downed:
		# It lies where it fell until somebody helps it up.
		speed = 0.0
		ride.put()
	elif not ride.tick(delta, crew.cabin, moving, crew.cabin["end"] if moving else end):
		_get_out()
		return
	_hold(Pose.HURT if downed else Pose.HAPPY if _petted > 0.0 and speed < 0.3 else ride.pose_of(moving) as Pose)
	watch(life.here)
	rig.pace = speed
	_legs_left += delta
	if _legs_left >= pose_every(away, position - life.here, life.player_view()):
		rig.pose(_legs_left)
		_legs_left = 0.0


func _get_out() -> void:
	ride.end_it()
	ride = null
	home = position
	wanted_speed = 0.0
	_resting = false
	_trail.clear()
	_slot = Vector3.INF
	_stuck = 0.0
	_stuck_at = position
	_settle(true)


## The land over a tunnel says nothing about it, and nobody walks where the pods drive.
func _dry(at: Vector3) -> bool:
	return super(at) and not life.on_rails(at)


func think(delta: float) -> void:
	_petted = maxf(0.0, _petted - delta)
	_eating = maxf(0.0, _eating - delta)
	_curious = maxf(0.0, _curious - delta)
	_uneasy = maxf(0.0, _uneasy - delta)
	_bark_wait -= delta
	_bite_wait -= delta
	_voice_wait -= delta
	_hurt_wait -= delta
	_doing_for += delta
	_landed_for += delta
	_praise = maxf(0.0, _praise - delta)
	_stroked = maxf(0.0, _stroked - delta)
	_mind_body(delta)
	if downed:
		_lie_hurt(delta)
		return
	if order == Order.STRAY:
		_wait_for_someone()
		return
	if _hurt_wait <= 0.0 and health < full_health:
		health = minf(full_health, health + (5.0 if coat == "mutt" else 2.5) * strength() * delta)
	_lay_trail()
	_sense_wait -= delta
	if _sense_wait <= 0.0:
		_sense_wait = SENSE_EVERY
		_sense()
	var mine: Vector3 = life.here
	_mind_being_left(mine, delta)
	_mind_floors(mine, delta)
	if position.distance_to(mine) > 60.0:
		_gone_from_them += delta
	_mind_post(mine)
	if _petted > 0.0 or _eating > 0.0:
		wanted_speed = 0.0
		if _stroked > 0.0 and flat_gap(mine) > (0.72 if _stroke_for < 0.9 else 1.1):
			_walk_to(mine, 0.66, 3.4)  # Right up to them, within an arm's length.
	elif errand != &"" and _on_errand(delta):
		pass
	elif is_instance_valid(foe) and _fights(foe):
		_drop_it()
		_fight(delta)
	else:
		_choose_wait -= delta
		if _choose_wait <= 0.0:
			_choose_wait = CHOOSE_EVERY
			_choose()
		if doing == &"" or not _go_about(delta):
			if order == Order.FOLLOW:
				_follow(mine, delta)
			elif order == Order.HOME:
				_be_home()
			else:
				_stay()
	_hold_itself(mine, delta)
	_keep_off()


# Its body

func _mind_body(delta: float) -> void:
	var fast: float = breed["fast"]
	if speed > fast * 0.45:
		wind = maxf(0.0, wind - delta * (speed / fast) / float(breed["wind"]))
	else:
		wind = minf(1.0, wind + delta * (0.035 if speed < 0.2 else 0.012) * strength())
	if crew.rain > 0.05 and not _dry_here:
		wet = minf(1.0, wet + crew.rain * delta * 0.05)
	if order != Order.STRAY and crew.needs:
		var gone: Vector2 = crew.needs.dog_drain(delta, appetite, speed > fast * 0.45)
		food = clampf(food - gone.x, 0.0, 100.0)
		water = clampf(water - gone.y, 0.0, 100.0)
	rig.pant = clampf((0.45 - wind) * 2.6 + maxf(0.0, crew.heat - 0.72) * 2.0, 0.0, 1.0) if _eating <= 0.0 and not downed and doing not in [&"track", &"point", &"carry", &"sniff"] and not mouth_full() else 0.0
	rig.limp = 1.0 if health < full_health * 0.35 else 0.0
	rig.shiver = 1.0 if chill() > 0.35 and speed < 1.0 else 0.0


func mouth_full() -> bool:
	return is_instance_valid(carries) or is_instance_valid(cargo) or has_stick()


func has_stick() -> bool:
	return is_instance_valid(crew.stick) and crew.stick.by == self


func chill() -> float:
	return crew.cold * (1.0 + wet * 0.5) - float(breed["coat"])


func fastest() -> float:
	return float(breed["fast"]) * strength() * lerpf(0.62, 1.0, smoothstep(0.02, 0.2, wind))


func move(delta: float) -> void:
	var was := rotation.y
	super(delta)
	if is_instance_valid(cargo):
		cargo.global_position = global_transform * rig.mouth() - Vector3.UP * 0.06
	if delta > 0.0:
		rig.turning = angle_difference(was, rotation.y) / delta
	if away < 13.0 and speed > 0.8:
		# Two of its four feet are heard in every stride.
		var beat := int(rig._phase * 2.0)
		if beat != _beat:
			_beat = beat
			Audio.play("paws", global_position, clampf(1.5 - float(rig.plan["tall"]) * 0.8, 0.8, 1.4))


## No two of them stand in one place.
func _keep_off() -> void:
	for other: Node3D in crew.dogs:
		if other == self or not is_instance_valid(other):
			continue
		var out := (position - other.position) * Vector3(1, 0, 1)
		var room := 0.55 + float(rig.plan["half"]) + float(other.rig.plan["half"])
		if out.length_squared() > room * room or doing == &"rest" and speed < 0.1:
			continue
		if out.length() < 0.02:
			out = Vector3.RIGHT.rotated(Vector3.UP, float(soul % 6))
		if speed > 0.3:
			heading = (heading + out.normalized() * 0.8).normalized()
		elif other.speed < 0.3 and wanted_speed < 0.1 and get_instance_id() < other.get_instance_id():
			heading = out.normalized()
			wanted_speed = 0.8


# A stray

func _wait_for_someone() -> void:
	var gap := position.distance_to(life.here)
	var seen := gap < 11.0
	_hold(Pose.STAND)
	if _petted > 0.0:
		_hold(Pose.HAPPY)
	elif seen:
		# A shy one backs off from somebody who comes at it in a hurry.
		if nature["bold"] < 0.5 and crew.pace > 3.0 and gap < 7.0 and trust < 0.5:
			head_for(position * 2.0 - life.here)
			wanted_speed = 2.6
			_hold(Pose.COWER)
			return
		_hold(Pose.STAND if gap < 4.5 else Pose.SIT)
		rig.wag = 0.45 + trust * 0.4
		rig.ears = 0.6
		rig.neck = 0.15
		rig.tail = 0.45
	elif wanted_speed <= 0.2:
		_hold(Pose.LIE if crew.night > 0.6 or nature["lively"] < 0.4 else Pose.SIT)
	if seen:
		wanted_speed = 0.0
		head_for(life.here)
		watch(life.here)
	else:
		rig.look = 0.0
		_wander()
	if seen and _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(7.0, 13.0)
		voice("whine")


## Near its camp, a fire, or somebody carrying meat.
func _wander() -> void:
	var pull := home
	var fire: Vector3 = life.fire_near(position, FIRE_PULL)
	if fire.is_finite():
		pull = fire
	elif life.raw_meat + life.cooked_meat > 0 and position.distance_to(life.here) < 14.0:
		pull = life.here
	if flat_gap(pull) > 1.4 and flat_gap(home) < WANDER + 4.0:
		head_for(pull)
		wanted_speed = 1.15
		return
	if flat_gap(home) > WANDER:
		head_for(home)
		wanted_speed = 1.05
		return
	wanted_speed = 0.0
	if _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(6.0, 12.0)
		heading = heading.rotated(Vector3.UP, life.dice.randf_range(-0.8, 0.8))


# With its person

## Where its person walked, so that it finds the same doors and stairs.
func _lay_trail() -> void:
	if order != Order.FOLLOW or crew.riding:
		_trail.clear()
		return
	var last: Vector3 = _trail[-1] if not _trail.is_empty() else Vector3.INF
	if not last.is_finite() or last.distance_to(life.here) > TRAIL_STEP:
		_trail.append(life.here)
		if _trail.size() > TRAIL_MOST:
			_trail.pop_front()


## Its own place by its person: a herder goes well ahead, a guard at their knee. When they creep
## it comes in behind them, and indoors or on a stair it follows in their steps.
func _find_slot(mine: Vector3) -> void:
	var place: Vector2 = breed["place"]
	if crew.sneaking:
		place = Vector2(place.x * 0.45, -1.5 - absf(place.x) * 0.25)
	elif _uneasy > 0.0 or crew.night > 0.6:
		place.y = minf(place.y, 1.0)
	else:
		place *= lerpf(1.25, 0.75, nature["close"])
	var way: Vector3 = crew.going
	var at := mine + way.cross(Vector3.UP) * place.x + way * place.y
	at.y = mine.y
	_slot = at if life.clear_between(mine, at) and _dry(at) else Vector3.INF


func _follow(mine: Vector3, delta: float) -> void:
	var gap := position.distance_to(mine)
	_on_trail = false
	if crew.riding:
		wanted_speed = 0.0
		return
	if gap > LOST:
		rejoin()
		return
	_slot_wait -= delta
	if _slot_wait <= 0.0:
		_slot_wait = 0.35
		_find_slot(mine)
	var level := absf(mine.y - position.y) < FLOOR
	var beside := _slot.is_finite() and gap < 16.0 and level
	if beside:
		_slot += crew.going * crew.pace * delta
	var goal := _slot if beside else mine
	var off := flat_gap(goal) if beside else gap
	var walking: bool = crew.pace > 0.6
	if _step_out_of_the_way(mine):
		return
	if _resting and (gap < LAG if not walking else off < 1.6):
		wanted_speed = 0.0
		_trail.clear()
		return
	_resting = (gap < HEEL or beside and off < 0.8 and gap < LAG) if not walking else off < 0.7
	if _resting and not walking:
		wanted_speed = 0.0
		return
	while _trail.size() > 1 and (flat_gap(_trail[0]) < 0.8 or position.distance_to(_trail[1]) < position.distance_to(_trail[0])):
		_trail.pop_front()
	# Straight there if nothing is in the way, or else by the way its person went.
	if gap < 14.0 and absf(mine.y - position.y) < 0.9 and life.clear_between(position, goal):
		head_for(goal)
	elif not _trail.is_empty():
		head_for(_trail[0])
		_on_trail = true
	else:
		head_for(mine)
	wanted_speed = clampf(crew.pace * (1.0 if beside else 0.6) + (off - (0.4 if beside else HEEL * 0.6)) * 1.7, 1.0, fastest())
	_mind_stuck(delta)


## A clever dog does not stand in front of a gun that is being aimed.
func _step_out_of_the_way(mine: Vector3) -> bool:
	if not crew.aiming or nature["clever"] < 0.5:
		return false
	var out := (position - mine) * Vector3(1, 0, 1)
	var view: Vector3 = life.player_view()
	var ahead := out.dot(view)
	var side := out.dot(view.cross(Vector3.UP))
	if ahead < 0.4 or ahead > 12.0 or absf(side) > 0.9:
		return false
	heading = (view.cross(Vector3.UP) * (1.0 if side >= 0.0 else -1.0) - view * 0.35).normalized()
	wanted_speed = 3.6
	return true


func _mind_stuck(delta: float) -> void:
	_stuck += delta
	if position.distance_to(_stuck_at) > 0.7:
		_stuck = 0.0
		_stuck_at = position
	elif _stuck > 3.0:
		if _waits_below():
			wanted_speed = 0.0
		else:
			rejoin()


## No dog climbs a ladder. So where its person went down into a drain or came up out of one, and
## it gets no nearer on foot, it finds its own way.
func _mind_floors(mine: Vector3, delta: float) -> void:
	var gap := position.distance_to(mine)
	if order != Order.FOLLOW or errand != &"" or crew.riding or is_instance_valid(foe) or absf(mine.y - position.y) < FLOOR \
			or not (life.under_ground(mine) or life.under_ground(position)) or gap < _parted_by - 1.0:
		_parted = 0.0
		_parted_by = gap
		return
	_parted += delta
	if _parted > PARTED:
		_parted = 0.0
		rejoin()


## At the foot of a ladder to a roof it waits.
func _waits_below() -> bool:
	var up: float = life.here.y - position.y
	return up > FLOOR and not life.under_ground(position)


## Come up from behind, when it has lost the way or its person travelled too fast to follow.
func rejoin() -> void:
	var at := Vector3.INF
	for back: Vector3 in life.places_behind():
		if not at.is_finite() or crew.room_at(back, self):
			at = back
			if crew.room_at(back, self):
				break
	if at.is_finite():
		_stand_at(at)
		head_for(life.here)
		rotation.y = atan2(-heading.x, -heading.z)
		speed = 3.0


func _stand_at(at: Vector3) -> void:
	if ride:
		ride.end_it()
		ride = null
	position = at
	away = position.distance_to(life.here)
	foe = null
	_errand_off()
	_drop_it()
	_trail.clear()
	_stuck = 0.0
	_stuck_at = position
	_left_behind = 0.0
	_slot = Vector3.INF
	_settle(true)
	rig.snap()


func _stay() -> void:
	wanted_speed = 0.0
	if flat_gap(home) > 1.2:
		head_for(home)
		wanted_speed = clampf(flat_gap(home), 1.0, 3.5)


## Never lost: left alone where it was told to stay for long enough, it goes home or comes along again.
func _mind_being_left(mine: Vector3, delta: float) -> void:
	_left_behind = _left_behind + delta if order == Order.STAY and position.distance_to(mine) > 200.0 and not crew.riding else 0.0
	if _left_behind > WAITS_FOR:
		crew.catch_up(self)
	if order == Order.HOME:
		home = crew.bed_of(self)
		if flat_gap(home) > 40.0 or absf(position.y - home.y) > 4.0:
			_stand_at(home)


## About the yard of its own base, round the spot where it sleeps.
func _be_home() -> void:
	wanted_speed = 0.0
	if flat_gap(home) > 1.0:
		head_for(home)
		wanted_speed = clampf(flat_gap(home), 1.0, 3.0)


func _feel_ahead() -> float:
	return 0.0 if _on_trail else super()


# What it is about

## Everything it could do now, and how much it matters to this dog. The strongest wins, and what it
## is already about has a little the better of it.
func _choose() -> void:
	var best := &""
	var best_worth := 0.0
	var with: Node3D = null
	var at := Vector3.INF
	var mine: Vector3 = life.here
	var gap := position.distance_to(mine)
	var calm: bool = _uneasy <= 0.0 and not is_instance_valid(foe)
	var free: bool = order != Order.FOLLOW or crew.still > 2.5 and gap < 14.0
	if crew.riding and order == Order.FOLLOW:
		_drop_it()
		return
	var rows: Array[Array] = []  # [what, how much it matters, with whom, where]
	var fallen: Array = crew.fallen_near(position)
	if not fallen.is_empty():
		rows.append([&"stand_over", 3.0, fallen[0], fallen[1]])
	if calm:
		var hurt: Node3D = crew.hurt_mate(self)
		if hurt:
			rows.append([&"tend", 1.2, hurt, Vector3.INF])
		if _curious <= 0.0:
			_weigh_needs(rows, free)
		if order == Order.FOLLOW and not is_instance_valid(carries):
			_weigh_game(rows, mine)
		_weigh_stick(rows, mine)
		if gap < 14.0 and (crew.lost > 0.0 and doing == &"angle" or not crew.on_the_line().is_empty()):
			rows.append([&"angle", 1.15, null, Vector3.INF])
		elif gap < 14.0 and order == Order.FOLLOW and crew.fishing > 0.0 and crew.pace < 0.6:
			rows.append([&"wait_bite", 1.05 if crew.tug > 0.9 else 0.66 + nature["close"] * 0.1, null, Vector3.INF])
		if crew.howled > 0.0 and WorldStimuli.now() > _howls_again and nature["vocal"] > 0.45 and coat in ["husky", "bloodhound"]:
			rows.append([&"howl", 1.0, null, Vector3.INF])
		if wet > 0.25 and crew.rain < 0.05 or wet > 0.25 and _dry_here:
			rows.append([&"shake", 1.1, null, Vector3.INF])
	if is_instance_valid(carries):
		rows.append([&"carry", 1.5, carries, Vector3.INF])
	if calm and free and _curious <= 0.0:
		_weigh_leisure(rows, mine, gap)
	for row in rows:
		var worth: float = row[1] + (0.15 if row[0] == doing and (row[2] == mark or row[2] == null) else 0.0)
		if worth > best_worth:
			best = row[0]
			best_worth = worth
			with = row[2]
			at = row[3]
	if best == doing and with == mark:
		_worth = best_worth
		return
	if best != &"" or doing not in [&"howl", &"shake"] or _doing_for > 3.0:
		_take_up(best, best_worth, with, at)


func _weigh_needs(rows: Array[Array], free: bool) -> void:
	for want: StringName in [&"water", &"food"]:
		var left := water if want == &"water" else food
		if left > (75.0 if free else NEEDY):
			continue
		var bowl: Node3D = crew.bowl_near(position, want, 40.0 if free else 14.0)
		if bowl:
			rows.append([&"drink" if want == &"water" else &"eat", 0.55 + (75.0 - left) / 90.0, bowl, life.to_local(bowl.global_position)])
		elif want == &"water" and left < 60.0:
			var bank: Vector3 = crew.river_near(position, 26.0 if free else 12.0)
			if bank.is_finite():
				rows.append([&"drink", 0.5 + (75.0 - left) / 100.0, null, bank])


func _weigh_game(rows: Array[Array], mine: Vector3) -> void:
	if coat in ["lab", "mutt", "pointer"]:
		var shot: Node3D = crew.small_game_near(position, 50.0)
		if shot and shot.position.distance_to(mine) < 60.0 and shot.position.distance_to(mine) > 4.0:
			rows.append([&"fetch", 0.9 if coat == "lab" else 0.62, shot, Vector3.INF])
	if crew.sneaking and coat != "pointer" and nature["clever"] + bond > 1.0:
		return  # It knows what creeping means.
	if nature["prey"] > 0.62 and wind > 0.45:
		var rabbit: Node3D = crew.rabbit_near(position, 32.0 if coat == "greyhound" else 18.0)
		if rabbit and rabbit.position.distance_to(mine) < FULL_GAME:
			rows.append([&"hunt", 0.35 + nature["prey"] * 0.6, rabbit, Vector3.INF])
	if coat in ["bloodhound", "pointer"]:
		var game: Node3D = crew.scent_for(self, float(breed["nose"]))
		if game:
			rows.append([&"point" if coat == "pointer" and position.distance_to(game.position) < 38.0 else &"track", 0.8, game, Vector3.INF])


## A stick, and somebody to throw it.
func _weigh_stick(rows: Array[Array], mine: Vector3) -> void:
	var stick: Node3D = crew.stick
	if is_instance_valid(stick):
		if stick.by == self:
			rows.append([doing if doing in STICKS else &"bring_stick", 1.45, null, Vector3.INF])
		elif keen() and stick.live and stick.by == null:
			if stick.flying or stick.thrown > 0 and stick.position.distance_to(mine) > 3.4:
				rows.append([&"chase", 1.35, null, Vector3.INF])
			elif stick.position.distance_to(mine) < 3.4 and position.distance_to(mine) < 9.0:
				rows.append([&"wait_throw", 0.95, null, Vector3.INF])
	elif doing == &"find_stick" or crew.may_play(self) and keen():
		rows.append([&"find_stick", 0.96, null, Vector3.INF])


func keen() -> bool:
	return (nature["lively"] > 0.44 or coat == "lab") and wind > 0.32 and minf(food, water) > NEEDY and health > full_health * 0.5


func _weigh_leisure(rows: Array[Array], mine: Vector3, gap: float) -> void:
	var tired := 1.0 - wind
	if order == Order.FOLLOW and crew.still > 7.0 and gap < 14.0 and (doing == &"beside" or crew.beside(self) < 2):
		# Somebody who sits still in the dark or hurt has a dog against them. In the cold it takes a little
		# longer, and work and play still go first. On a mild day only one that likes to be close comes.
		var hurt: bool = life.player.health < 60.0
		if hurt or crew.night > 0.6 and crew.night + nature["close"] + crew.cold > 1.3:
			rows.append([&"beside", 0.9 + crew.cold * 0.2, null, Vector3.INF])
		elif crew.still > lerpf(60.0, 14.0, crew.cold) and nature["close"] + crew.cold > 0.6:
			rows.append([&"beside", 0.5 + crew.cold * 0.1, null, Vector3.INF])
	if order == Order.HOME and _gone_from_them > 60.0 and gap < 16.0:
		rows.append([&"greet", 1.3, null, Vector3.INF])
	if chill() > 0.1:
		var fire: Vector3 = life.fire_near(position, FIRE_PULL)
		if fire.is_finite():
			rows.append([&"rest", 0.62 + chill() * 0.5, null, fire + ((position - fire) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, float(crew.dogs.find(self)) * 0.5) * 1.7])
	var easy: float = tired * 1.1 + crew.night * 0.35 + minf(crew.still / 80.0, 0.42) + (0.5 - nature["lively"]) * 0.3
	if order == Order.HOME:
		easy += 0.12
	if easy > 0.42:
		rows.append([&"rest", easy, null, Vector3.INF])
	var needy := minf(food, water) < NEEDY
	if nature["lively"] > 0.5 and wind > 0.55 and not needy and crew.night < 0.6 and crew.quiet_for > 12.0:
		var mate: Node3D = crew.playmate(self)
		if mate:
			rows.append([&"play", nature["lively"] * 0.85 - tired * 0.4, mate, Vector3.INF])
	var thing: Array = crew.worth_a_sniff(self)
	if not thing.is_empty():
		rows.append([&"sniff", 0.38 + nature["lively"] * 0.2, thing[0], thing[1]])
	if breed["fights"] == &"guard" or coat == "rottweiler" or coat == "terrier":
		rows.append([&"watch", 0.40 + crew.night * 0.12, null, Vector3.INF])


func _take_up(what: StringName, worth := 0.0, with: Node3D = null, at := Vector3.INF) -> void:
	if doing == &"carry" and is_instance_valid(carries) and what != &"carry":
		_put_down()
	if has_stick() and what not in STICKS:
		crew.stick.put_down(position + forward() * 0.5)
	doing = what
	_worth = worth
	mark = with
	spot = at
	_doing_for = 0.0
	_landed_for = 0.0
	_part = 0
	_stuck = 0.0
	_stuck_at = position


func _drop_it() -> void:
	_take_up(&"")


## True while that takes its legs.
func _go_about(delta: float) -> bool:
	var mine: Vector3 = life.here
	var gap := position.distance_to(mine)
	if order == Order.FOLLOW and doing in [&"rest", &"play", &"sniff", &"watch", &"greet", &"beside", &"find_stick", &"wait_throw", &"angle", &"wait_bite"] and (crew.pace > 0.6 and gap > LAG or gap > 16.0):
		_drop_it()
		return false
	if doing in [&"tend", &"fetch", &"hunt", &"track", &"point", &"play"] and not is_instance_valid(mark):
		_drop_it()
		return false
	match doing:
		&"tend":
			if not mark.downed:
				_drop_it()
				return false
			_walk_to(mark.position, 0.95, 4.5)
		&"eat", &"drink":
			_use_bowl()
		&"fetch":
			_fetch()
		&"carry":
			_carry(mine)
		&"hunt":
			_hunt(mine)
		&"track":
			_track(mine)
		&"point":
			_point_out(mine)
		&"howl":
			wanted_speed = 0.0
			if _part == 0:
				_part = 1
				_howls_again = WorldStimuli.now() + 30.0
				voice("howl" if coat == "husky" else "bay", 0.9)
			if _doing_for > 2.8:
				_drop_it()
		&"shake":
			wanted_speed = 0.0
			if _part == 0:
				_part = 1
				wet = 0.0
				rig.shake_off()
			if _doing_for > 1.3:
				_drop_it()
		&"greet":
			if _walk_to(mine, 1.2, 7.0):
				_petted = 2.4
				_gone_from_them = 0.0
				if nature["vocal"] > 0.45:
					voice("bark")
				_drop_it()
		&"rest":
			if spot.is_finite():
				_walk_to(spot, 0.6, 1.4)
			else:
				wanted_speed = 0.0
				# Those who get on lie down together.
				if _part == 0 and order != Order.HOME:
					_part = 1
					var warm: Node3D = crew.resting_mate(self)
					if warm:
						spot = warm.position + warm.global_basis.x * (0.62 if soul % 2 == 0 else -0.62)
		&"play":
			_play()
		&"sniff":
			if spot.is_finite() and _walk_to(spot, 0.7, 1.4):
				if _doing_for > 7.0 + _part:
					crew.sniffed(self, mark, spot)
					_drop_it()
			elif _doing_for > 12.0:
				crew.sniffed(self, mark, spot)
				_drop_it()
		&"watch":
			_keep_watch(mine)
		&"stand_over":
			var at: Vector3 = life.to_local(mark.global_position) if is_instance_valid(mark) else mine
			if _walk_to(at, 0.85, fastest()):
				head_for(at)
				if _bark_wait <= 0.0:
					# It calls for whoever could help.
					_bark_wait = life.dice.randf_range(3.0, 5.0)
					barks += 1
					rig.lunge = maxf(rig.lunge, 0.16)
					voice("bark")
		&"beside":
			_lie_beside(mine)
		&"find_stick":
			_find_stick(mine)
		&"bring_stick":
			_bring_stick(mine)
		&"wait_throw":
			_wait_throw(mine)
		&"chase":
			_chase()
		&"chew":
			wanted_speed = 0.0
			if _doing_for > 9.0:
				crew.stick.live = false
				_drop_it()
		&"tease":
			_tease(mine)
		&"angle":
			return _watch_the_line()
		&"wait_bite":
			_wait_for_a_bite(mine)
		_:
			return false
	return true


# What it is told

## By its person, who looks at that. It does not know the word yet, or knows it well.
func send(what: StringName, whom: Node3D, at: Vector3) -> void:
	_drop_it()
	_errand_off()
	if order != Order.FOLLOW:
		order = Order.FOLLOW
	_petted = 0.0
	_resting = false
	errand = what
	errand_on = whom
	errand_at = at
	_errand_for = 0.0
	_errand_part = 0
	_errand_left = 2.6
	_stuck_at = position
	_errand_wait = lerpf(1.3, 0.06, skills[what]) * lerpf(1.3, 0.75, nature["clever"])
	var mine: Vector3 = life.here
	var reach := reach_of(what)
	var out := (at - mine) * Vector3(1, 0, 1)
	if out.length() > reach:
		if what == &"go":
			errand_at = mine + out.normalized() * reach
			errand_at.y = at.y if absf(at.y - life.Places.height_at(at.x, at.z)) > 1.5 else life.Places.height_at(errand_at.x, errand_at.z)
		else:
			_errand_off()
			_curious = 1.5
			life.say("%s has not learned to go that far yet" % dog_name, life.Cue.AMBER)
			return
	voice("bark" if nature["vocal"] > 0.4 and not hushed() else "pant")


func reach_of(what: StringName) -> float:
	return lerpf(REACHES.x, REACHES.y, skills[what])


## Called back, or something came in between.
func _errand_off() -> void:
	if is_instance_valid(cargo):
		_leave_cargo(position + forward() * 0.4)
	cargo = null
	errand = &""
	errand_on = null


func recall() -> void:
	_errand_off()
	_drop_it()
	foe = null


func _errand_done() -> void:
	learn(errand, 0.06)
	_last_word = errand
	_praise = PRAISE
	bond = minf(1.0, bond + 0.004)
	_errand_off()


## True while that takes its legs.
func _on_errand(delta: float) -> bool:
	doing = &""
	_errand_for += delta
	_on_trail = false
	_resting = false
	if _errand_wait > 0.0:
		_errand_wait -= delta
		wanted_speed = 0.0
		head_for(errand_at)
		return true
	if crew.riding or _errand_for > GIVES_UP or health < full_health * 0.25:
		_errand_off()
		return false
	if errand == &"get":
		return _go_get(delta)
	# Somebody it cannot pass: it comes back to its person and says so.
	if is_instance_valid(foe) and foe.get("asleep") != true and position.distance_to(life.to_local(foe.global_position)) < 5.5:
		_errand_off()
		return false
	_mind_going()
	return _go_fetch() if errand == &"fetch" else _go_look(delta)


func _go_get(delta: float) -> bool:
	if not is_instance_valid(errand_on) or errand_on.get("dead") == true:
		_errand_done()
		return false
	if courage() + 0.15 + skills[&"get"] * 0.25 < 0.3:
		life.say("%s will not go in alone" % dog_name, life.Cue.AMBER)
		_errand_off()
		return false
	foe = errand_on
	errand_at = life.to_local(foe.global_position)
	_mind_going()
	_fight(delta)
	return true


## Held up for long enough, it is there as far as it can get.
func _mind_going() -> void:
	if position.distance_to(_stuck_at) > 0.7:
		_stuck_at = position
		_errand_left = 2.6
	_errand_left -= THINK_EVERY


func _held_up() -> bool:
	return _errand_left <= 0.0


func _go_fetch() -> bool:
	var mine: Vector3 = life.here
	if is_instance_valid(cargo):
		if _walk_to(mine, 1.0, 6.5) or _held_up() and flat_gap(mine) < 3.0:
			_leave_cargo(mine + (position - mine).normalized() * 0.45)
			_errand_done()
			_petted = 0.9
		return true
	if not is_instance_valid(errand_on) or errand_on.get("dressed") == true or errand_on.is_queued_for_deletion():
		_errand_off()
		return false
	# Another dog has it by now, or brings it already.
	if is_instance_valid(errand_on.get("held_by")) or errand_on.has_meta(&"dog"):
		_errand_off()
		return false
	if _walk_to(errand_at, 0.55, fastest()):
		if errand_on.has_method("take_hit"):
			var body := errand_on
			_errand_done()
			_pick_up(body)
			return true
		cargo = errand_on
		cargo.set_meta(&"dog", true)
		cargo.set_process(false)
		_errand_left = 2.6
	elif _held_up():
		_errand_off()
		return false
	return true


func _leave_cargo(at: Vector3) -> void:
	if not is_instance_valid(cargo):
		return
	at.y = floor_y(at) + 0.12
	cargo.global_position = life.to_global(at)
	cargo._from = cargo.position
	cargo._to = cargo.position
	cargo.age = maxf(cargo.age, 4.0)
	cargo.refused = false
	cargo.remove_meta(&"dog")
	cargo.set_process(true)
	cargo = null


## There, its nose along the ground round about, and then it says what it has found.
func _go_look(_delta: float) -> bool:
	match _errand_part:
		0:
			if _walk_to(errand_at, 0.8, fastest() * lerpf(0.6, 0.85, skills[&"go"])) or _held_up():
				_errand_part = 1
				_errand_left = 2.6
				_nosed.clear()
				for turn: float in [0.6, 2.7, 4.8]:
					var at: Vector3 = position + forward().rotated(Vector3.UP, turn) * life.dice.randf_range(1.8, 3.6)
					at.y = position.y
					if life.clear_between(position, at) and _dry(at):
						_nosed.append(at)
		1:
			if _nosed.is_empty():
				_errand_part = 2
				var found: Array = crew.errands.smells(position, 7.0 + minf(float(breed["nose"]) * 0.12, 9.0))
				if not found.is_empty():
					_nosed.append(found[1])
					life.cue.point_at(found[1], "%s  ·  CRATE" % dog_name.to_upper(), life.Cue.GREEN)
					voice("whine")
				elif not is_instance_valid(foe):
					life.cue.point_at(position, "%s  ·  ALL CLEAR" % dog_name.to_upper(), life.Cue.GREEN)
			elif _walk_to(_nosed[0], 0.5, 1.6) or _held_up():
				_nosed.pop_front()
				_errand_left = 2.6
		2:
			if _nosed.is_empty() or _walk_to(_nosed[0], 1.3, 3.0) or _held_up():
				var on_it: bool = not _nosed.is_empty()
				var there: Vector3 = _nosed[0] if on_it else position + (position - life.here)
				_errand_done()
				set_order(Order.STAY)
				head_for(there)
				posted = not crew.at_home(position)
				_met = false
	return true


## Sent ahead, it waits there until its person has come and gone on.
func _mind_post(mine: Vector3) -> void:
	if not posted or order != Order.STAY:
		return
	var gap := position.distance_to(mine)
	if gap < 5.0:
		_met = true
	elif _met and gap > 6.5 and crew.room_along(self):
		set_order(Order.FOLLOW)


# Close by

func _lie_beside(mine: Vector3) -> void:
	if not spot.is_finite() or _part == 0:
		_part = 1
		var side: Vector3 = life.player_view().cross(Vector3.UP)
		if crew.dogs.any(func(other: Node3D) -> bool: return other != self and other.doing == &"beside" and (other.position - mine).dot(side) > 0.0):
			side = -side
		spot = mine + side * (0.50 + float(rig.plan["half"]))
	if _walk_to(spot, 0.22, 1.6) or _doing_for > 6.0:
		wanted_speed = 0.0
		# Alongside, with its back to whatever wind there is.
		var out := (mine - position) * Vector3(1, 0, 1)
		if out.length() > 0.1:
			heading = out.normalized().rotated(Vector3.UP, -PI * 0.5)


# A fish on the line

## It comes to the water's edge beside its person, and barks when the fish jumps. What is landed has
## to be smelled.
func _watch_the_line() -> bool:
	var fish: Array = crew.on_the_line()
	if fish.is_empty():
		if crew.lost <= 0.0:
			_drop_it()
			return false
		# It got away. The dog looks for it where it was, and then at its person.
		wanted_speed = 0.0
		if crew.lost > LETS_GO:
			head_for(crew.bait)
		elif _part != 3:
			_part = 3
			if nature["vocal"] > 0.3 and not hushed():
				voice("whine")
		return true
	var at: Vector3 = fish[0]
	if fish[2] and _part == 0:
		_part = 1
		_by_fish = Vector2.ZERO
		_landed_for = 0.0
	# In the first moment it is not yet where it will hang or lie.
	var lies: bool = fish[2] and _landed_for > 0.2 and at.y - position.y < 0.6
	if not spot.is_finite():
		spot = _place_by_the_water(fish[5], at)
	var goal := spot
	if lies:
		# Beside it, at an arm's length from the nearest part of it.
		var half: Vector3 = fish[6] * Vector3(1, 0, 1)
		var across := half.cross(Vector3.UP).normalized() if half.length() > 0.05 else Vector3.RIGHT
		if _by_fish.y == 0.0:
			var out := position - at
			_by_fish = Vector2(clampf(out.dot(half) / maxf(half.length_squared(), 0.01), -0.6, 0.6), 1.0 if out.dot(across) >= 0.0 else -1.0)
			if crew.in_water(at + across * _by_fish.y * 1.1) and not crew.in_water(at - across * _by_fish.y * 1.1):
				_by_fish.y = -_by_fish.y
		var off := 0.4 + float(rig.plan["half"]) + half.length() * 0.2
		if fish[4]:
			off += 1.5  # None of them wants its nose in that.
		elif fish[3] >= HUGE and nature["bold"] < 0.5 and _landed_for < 3.0:
			off += 1.1
		at += half * _by_fish.x
		goal = at + across * _by_fish.y * off
	if _walk_to(goal, 0.25 if lies else 0.35, 5.0) or _doing_for > 5.0 and not lies:
		wanted_speed = 0.0
		head_for(at)
		if fish[2] and fish[4]:
			if _part != 4:
				_part = 4
				voice("growl")
		elif (fish[1] > 0.9 or fish[1] > 0.4 and fish[3] >= BIG or fish[2] and fish[3] >= HUGE and _landed_for < 3.5) and _bark_wait <= 0.0 and not hushed():
			_bark_wait = life.dice.randf_range(1.2, 3.0) - nature["vocal"]
			barks += 1
			rig.lunge = maxf(rig.lunge, 0.16)
			voice("bark")
	return true


## To one side of its person, the next dog to the other, and dry if that can be.
func _place_by_the_water(mine: Vector3, fish: Vector3) -> Vector3:
	var way := ((fish - mine) * Vector3(1, 0, 1)).normalized()
	var turn: int = maxi(crew.dogs.find(self), 0)
	var side := way.cross(Vector3.UP) * (1.4 + 0.8 * (turn / 2)) * (-1.0 if turn % 2 == 0 else 1.0)
	for ahead: float in [0.6, 0.0, -0.8]:
		if not crew.in_water(mine + side + way * ahead):
			return mine + side + way * ahead
	return mine + side * 0.6 - way


## With the line in the water it keeps its person company, and tells them of a fish with its ears.
func _wait_for_a_bite(mine: Vector3) -> void:
	if not spot.is_finite() or spot.distance_to(mine) > 4.0:
		spot = _place_by_the_water(mine, crew.bait)
		_part = 0
	if (_part == 0 and not _walk_to(spot, 0.35, 3.0)) and _doing_for < 8.0:
		return
	_part = 1
	wanted_speed = 0.0
	head_for(crew.bait)
	if crew.tug < 0.9:
		_felt = false
	elif not _felt:
		_felt = true
		if nature["vocal"] > 0.3 and not hushed():
			voice("whine")


# A stick

func _find_stick(mine: Vector3) -> void:
	if _part == 0:
		_part = 1
		var side := 1.0 if soul % 2 == 0 else -1.0
		for turn: float in [1.0, 1.6, -1.0, -1.6, 2.3, -2.3, 0.4]:
			var at: Vector3 = mine + life.player_view().rotated(Vector3.UP, turn * side) * life.dice.randf_range(5.0, 9.0)
			at.y = life.Places.height_at(at.x, at.z)
			if absf(at.y - mine.y) < 2.0 and life.clear_between(mine, at) and _dry(at):
				spot = at
				return
		crew.stick_again = WorldStimuli.now() + 30.0
		_drop_it()
	elif _part == 1:
		if _walk_to(spot, 0.6, 5.0) or _doing_for > 6.0:
			_part = 2
			_doing_for = 0.0
	elif _doing_for > 1.3:
		crew.take_stick(self)
		_take_up(&"bring_stick", 1.45)
	else:
		wanted_speed = 0.0


func _bring_stick(mine: Vector3) -> void:
	if not has_stick():
		_drop_it()
		return
	var front: Vector3 = mine + life.player_view() * 1.55
	if not life.clear_between(mine, front):
		front = mine
	if _walk_to(front, 0.45 if front != mine else 1.2, 7.0) or _doing_for > 14.0 and flat_gap(mine) < 4.0:
		var back: bool = crew.stick.thrown > 0
		crew.stick.put_down(position + ((mine - position) * Vector3(1, 0, 1)).normalized() * 0.55)
		if back:
			learn(&"fetch", 0.03)
			bond = minf(1.0, bond + 0.006)
			_last_word = &"fetch"
			_praise = PRAISE
		if nature["vocal"] > 0.35:
			voice("bark")
		_take_up(&"wait_throw", 0.95)
	elif _doing_for > 25.0:
		crew.stick.live = false
		_drop_it()


func _wait_throw(mine: Vector3) -> void:
	var stick: Node3D = crew.stick
	if not is_instance_valid(stick) or stick.by != null:
		_drop_it()
		return
	# A step back from it, on the far side from its person.
	var off := ((stick.position - mine) * Vector3(1, 0, 1)).normalized() * 0.9
	if _walk_to(stick.position + off, 0.4, 3.0):
		head_for(mine)
	if stick.idle > 26.0:
		stick.live = false
		_drop_it()


func _chase() -> void:
	var stick: Node3D = crew.stick
	if not is_instance_valid(stick) or stick.by != null and stick.by != self or _doing_for > 16.0:
		if is_instance_valid(stick) and _doing_for > 16.0:
			stick.live = false
		_drop_it()
		return
	head_for(stick.position + stick.speed * 0.25 * nature["clever"] * Vector3(1, 0, 1))
	wanted_speed = fastest() if flat_gap(stick.position) > 1.6 else 2.4
	if not stick.flying and flat_gap(stick.position) < 0.75:
		stick.held(self)
		_take_up(_and_now(), 1.45)


## It has the stick. What then depends on who it is.
func _and_now() -> StringName:
	if coat == "lab":
		return &"bring_stick"
	var brings: float = nature["close"] * 0.35 + nature["clever"] * 0.25 + skills[&"fetch"] * 0.55 + bond * 0.15
	if life.dice.randf() < brings:
		return &"bring_stick"
	return &"tease" if nature["lively"] > 0.72 and coat != "husky" else &"chew"


## Catch me. It keeps just out of reach, and gives in after a while.
func _tease(mine: Vector3) -> void:
	if not has_stick():
		_drop_it()
		return
	var out := ((position - mine) * Vector3(1, 0, 1))
	var gap := out.length()
	if _doing_for > 9.0:
		_take_up(&"bring_stick", 1.45)
		return
	var way := out.normalized() if gap > 0.1 else forward()
	var round_it := way.cross(Vector3.UP) * (1.0 if soul % 2 == 0 else -1.0)
	if gap < 3.4:
		heading = (way + round_it * 0.7).normalized()
		wanted_speed = minf(7.0, fastest())
	elif gap > 6.0:
		heading = (round_it - way * 0.9).normalized()
		wanted_speed = 5.0
	elif fmod(_doing_for, 3.0) < 1.1:
		wanted_speed = 0.0
		head_for(mine)
	else:
		heading = round_it
		wanted_speed = 4.4


## True once it is there.
func _walk_to(at: Vector3, near: float, fast: float) -> bool:
	var gap := flat_gap(at)
	if gap <= near:
		wanted_speed = 0.0
		if gap > 0.15:
			head_for(at)
		return true
	head_for(at)
	wanted_speed = clampf((gap - near * 0.5) * 2.0, 0.9, minf(fast, fastest()))
	return false


func _use_bowl() -> void:
	if mark == null and not spot.is_finite():
		_drop_it()
		return
	if _walk_to(spot, 0.55 if mark else 0.3, 3.0):
		var what := &"water" if doing == &"drink" else &"food"
		var wants := 100.0 - (water if doing == &"drink" else food)
		var got: float = float(mark.take(what, wants)) if is_instance_valid(mark) else wants
		if got > 0.0 and doing == &"drink":
			drink(got)
		elif got > 0.0:
			eat(got)
		_drop_it()
	elif _doing_for > 14.0:
		_drop_it()


func _fetch() -> void:
	if mark.dressed or is_instance_valid(mark.held_by) and mark.held_by != self:
		_drop_it()
	elif _walk_to(mark.position, 0.5, fastest()):
		_pick_up(mark)
	elif _doing_for > 20.0:
		_drop_it()


func _pick_up(what: Node3D) -> void:
	carries = what
	what.held_by = self
	_take_up(&"carry", 1.5, what)


func _put_down() -> void:
	if is_instance_valid(carries):
		carries.held_by = null
		carries.position = position + forward() * 0.55
		carries._settle(true)
	carries = null


func _carry(mine: Vector3) -> void:
	if not is_instance_valid(carries) or carries.dressed:
		carries = null
		_drop_it()
		return
	carries.position = position + Basis(Vector3.UP, rotation.y) * rig.mouth() - Vector3.UP * 0.08
	carries.rotation = Vector3(0, rotation.y + PI * 0.5, 0)
	if _walk_to(mine, 1.3, 6.5):
		carries.brought = true
		_put_down()
		_petted = 1.2
		bond = minf(1.0, bond + 0.01)
		_drop_it()
		life.say("%s brought you a rabbit" % dog_name)


## Flat out after a rabbit. It gives up when its breath does, or its person is far behind.
func _hunt(mine: Vector3) -> void:
	if mark.dead or position.distance_to(mine) > FULL_GAME + 12.0 or wind < 0.08 or _doing_for > 14.0:
		if mark.dead and position.distance_to(mark.position) < 2.0 and nature["close"] + bond > 0.9 and not is_instance_valid(mark.held_by):
			_pick_up(mark)
		else:
			_told[mark.get_instance_id()] = WorldStimuli.now() + 40.0
			_drop_it()
		return
	# A clever one cuts the corner.
	var ahead: Vector3 = mark.forward() * mark.speed * 0.35 * nature["clever"]
	head_for(mark.position + ahead)
	wanted_speed = fastest()
	if position.distance_to(mark.position) < 1.0:
		rig.lunge = 0.35
		mark.hit_from = global_position
		mark.take_hit(9.0)


## Nose down along the scent, never far ahead. It stops, looks back and waits for its person.
func _track(mine: Vector3) -> void:
	var game := mark
	var off := position.distance_to(game.position)
	var gap := position.distance_to(mine)
	if _part == 0:
		_part = 1
		voice("bay" if coat == "bloodhound" and not crew.sneaking else "whine")
		crew.show_game(self, game)
	if game.dead or off > float(breed["nose"]) * 1.3 or _doing_for > 25.0 and gap > LEAD + 6.0:
		# Nobody came along, or there is nothing left to find.
		_told[game.get_instance_id()] = WorldStimuli.now() + 180.0
		_drop_it()
		return
	if off < 26.0:
		_told[game.get_instance_id()] = WorldStimuli.now() + 240.0
		_take_up(&"point", 0.9, game)
		return
	var lead: float = (game.position - mine).normalized().dot((position - mine).normalized()) if gap > 1.5 else 0.0
	if gap > LEAD and lead > 0.0:
		wanted_speed = 0.0
		head_for(mine)
	else:
		_doing_for = minf(_doing_for, 12.0)
		var side := (game.position - position).normalized().cross(Vector3.UP) * sin(_doing_for * 1.1) * 3.0
		head_for(game.position + side)
		wanted_speed = clampf(crew.pace + 1.0, 1.6, 4.0)


## Stock still, one paw up, for as long as its person is about and the game does not bolt.
func _point_out(mine: Vector3) -> void:
	wanted_speed = 0.0
	head_for(mark.position)
	watch(mark.position)
	if _part == 0:
		_part = 1
		crew.show_game(self, mark)
	if mark.dead or mark.speed > 4.0 or position.distance_to(mine) > 22.0 or _doing_for > 40.0:
		_told[mark.get_instance_id()] = WorldStimuli.now() + 240.0
		_drop_it()


## One bows, one runs, the other after it, and then the other way round.
func _play() -> void:
	if mark.doing != &"play" and _doing_for > 2.5 or _doing_for > lerpf(12.0, 32.0, nature["lively"]) or wind < 0.35:
		_drop_it()
		return
	var first := get_instance_id() < mark.get_instance_id()
	var turn := int(_doing_for / 3.4)
	var runs := (turn % 2 == 0) == first
	var gap := flat_gap(mark.position)
	if fmod(_doing_for, 3.4) < 1.1:
		wanted_speed = 0.0 if gap < 3.2 else 3.0
		head_for(mark.position)
		if gap < 3.2 and _part <= turn:
			_part = turn + 1
			if nature["vocal"] > 0.6:
				voice("bark")
		return
	var middle: Vector3 = life.here if order == Order.FOLLOW else home
	if runs:
		# Round and round, never far from the others.
		var out := (position - middle) * Vector3(1, 0, 1)
		heading = (out.normalized().cross(Vector3.UP) * (1.0 if first else -1.0) + out.normalized() * clampf((4.5 - out.length()) * 0.3, -0.9, 0.9)).normalized()
		wanted_speed = minf(6.0, fastest())
	else:
		head_for(mark.position)
		wanted_speed = minf(5.4, fastest()) if gap > 1.1 else 1.5


## Each takes its own side to look out over. At home it goes round the walls.
func _keep_watch(mine: Vector3) -> void:
	if order == Order.HOME:
		if not spot.is_finite():
			spot = crew.round_of(self, _part)
		if _walk_to(spot, 0.8, 1.7) and _doing_for > 5.0:
			_part += 1
			_doing_for = 0.0
			spot = crew.round_of(self, _part)
		elif _doing_for > 15.0:
			_drop_it()
		return
	wanted_speed = 0.0
	var turn := TAU * float(crew.dogs.find(self)) / maxi(1, crew.dogs.size())
	head_for(position + crew.going.rotated(Vector3.UP, turn))


# How it holds itself

func _hold(now: Pose) -> void:
	pose = now
	Poses.hold(rig, now)


## How it stands, sits and looks, by what it is doing.
func _hold_itself(mine: Vector3, delta: float) -> void:
	var still := speed < 0.15 and wanted_speed < 0.1
	_idle = _idle + delta if still and not is_instance_valid(foe) else 0.0
	rig.tilt_head = 0.0
	if _stroked > 0.0 and not still:
		_hold(Pose.GO)
		rig.wag = 0.8
		rig.ears = -0.2
		return
	if _stroked > 0.0 and _stroke_for > 0.9:
		_hold(Pose.BELLY if rolls_over() else Pose.LEAN)
		# Its flank to them, and into the hand.
		heading = ((mine - position) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, -PI * 0.5)
		rig.tilt_head = 0.10 * sin(_stroke_for * 1.6)
		if pose == Pose.LEAN:
			watch(mine)
			rig.look *= 0.6
		return
	if _petted > 0.0:
		_hold(Pose.HAPPY)
		rig.neck = 0.30 + 0.08 * sin(_petted * 9.0)
		head_for(_friend if _friend.is_finite() else mine)
		watch(_friend if _friend.is_finite() else mine)
		return
	_friend = Vector3.INF
	if _eating > 0.0:
		_hold(Pose.EAT)
		rig.jaw = 0.10 + 0.10 * sin(_eating * 19.0)
		rig.look = 0.0
		return
	if errand != &"" and errand != &"get" and not (is_instance_valid(foe) and still and _errand_wait <= 0.0):
		if _errand_wait > 0.0:
			_hold(Pose.STAND)
			rig.ears = 0.9
			rig.tilt_head = 0.36 * (1.0 if soul % 2 == 0 else -1.0)
			watch(mine)
		elif errand == &"go" and _errand_part == 1:
			_hold(Pose.TRACK)
			rig.look = 0.0
		else:
			_hold(Pose.GO)
			rig.look = 0.0
			rig.jaw = 0.16 if mouth_full() else 0.0
		return
	if is_instance_valid(foe):
		# Stiff, and pointing straight at it.
		var at: Vector3 = life.to_local(foe.global_position)
		if still:
			head_for(at)
		watch(at)
		_hold(Pose.COWER if courage() < 0.3 else Pose.GUARD)
		if _bark_wait > 0.45 and _bark_wait < 1.2:
			rig.jaw = 0.22
		return
	match doing:
		&"rest":
			if still:
				_hold(Pose.SLEEP if _idle > 14.0 and (crew.night > 0.4 or wind < 0.6 or crew.still > 60.0 or order == Order.HOME) else Pose.LIE)
				rig.look = 0.0
				return
		&"tend":
			_hold(Pose.LIE if still and _idle > 3.0 else Pose.STAND)
			watch(mark.position)
			if still and _voice_wait <= 0.0:
				_voice_wait = 9.0
				voice("whine")
			return
		&"stand_over":
			if still:
				_hold(Pose.GUARD)
				rig.look = sin(_idle * 0.8 + soul) * 0.9
				return
		&"beside":
			if still:
				_hold(Pose.SLEEP if _idle > 45.0 and crew.night > 0.5 else Pose.BESIDE)
				rig.look = 0.5
				return
		&"find_stick":
			if _part == 2:
				_hold(Pose.TRACK)
				return
		&"wait_throw":
			if still:
				var eager := fmod(_doing_for, 4.6)
				_hold(Pose.BOW if eager < 1.5 else Pose.STAND)
				rig.wag = 1.0
				rig.ears = 0.8
				if eager >= 1.5 and is_instance_valid(crew.stick):
					watch(crew.stick.position if eager < 2.6 else mine)
				return
		&"chew":
			if still:
				_hold(Pose.CHEW)
				rig.jaw = 0.12 + 0.08 * sin(_doing_for * 7.0)
				rig.tilt_head = 0.22 * sin(_doing_for * 1.3)
				return
		&"tease":
			if still:
				_hold(Pose.BOW)
				return
		&"wait_bite":
			if still:
				if crew.tug > 0.9:
					_hold(Pose.POINT if coat == "pointer" else Pose.STAND)
					rig.wag = 0.0 if coat == "pointer" else 0.7
					rig.ears = 1.0
				else:
					_hold(Pose.LIE if _idle > 14.0 + 26.0 * nature["lively"] else Pose.SIT if _idle > 1.0 else Pose.STAND)
					rig.ears = 0.9 if crew.tug > 0.0 else 0.35
					rig.tilt_head = 0.24 * (1.0 if soul % 2 == 0 else -1.0) * nature["clever"] if crew.tug > 0.0 else 0.0
				# Now and then it looks up at them.
				watch(mine if crew.tug == 0.0 and fmod(_doing_for + soul, 11.0) < 2.2 else crew.bait)
				return
		&"angle":
			var fish: Array = crew.on_the_line()
			if still and fish.is_empty() and crew.lost > 0.0:
				_hold(Pose.STAND)
				var hopes: bool = crew.lost > LETS_GO
				rig.ears = 0.9 if hopes else -0.4
				rig.wag = 0.0
				rig.tilt_head = 0.3 * (1.0 if soul % 2 == 0 else -1.0) if hopes else 0.0
				watch(crew.bait if hopes else mine)
				return
			if still and not fish.is_empty() and fish[2] and fish[4]:
				# It smells what is wrong with that one.
				_hold(Pose.GUARD if nature["bold"] > 0.4 else Pose.COWER)
				watch(fish[0])
				return
			if still and not fish.is_empty():
				if fish[2] and fish[3] >= HUGE and _landed_for < 3.0:
					_hold(Pose.BOW if nature["lively"] > 0.5 else Pose.STAND)
					rig.ears = 0.9
				elif fish[2]:
					# Held up on the line it is begged for, and on the ground it gets a nose in its side.
					_hold(Pose.TRACK if fish[0].y - position.y < 0.6 else Pose.BEG)
				else:
					_hold(Pose.BOW if fish[1] > 0.9 and nature["lively"] > 0.5 else Pose.STAND)
					rig.ears = 0.9
				rig.wag = 0.9
				watch(fish[0])
				return
		&"play":
			if still or speed < 1.5 and fmod(_doing_for, 3.4) < 1.1:
				_hold(Pose.BOW)
				return
		&"point":
			_hold(Pose.POINT)
			return
		&"howl":
			_hold(Pose.HOWL)
			return
		&"track", &"sniff":
			if not still or doing == &"sniff":
				_hold(Pose.TRACK)
				rig.look = 0.0
			else:
				_hold(Pose.STAND)
				rig.wag = 0.4
				watch(mine)
			return
		&"watch":
			_hold(Pose.SIT if still and _idle > 6.0 else Pose.STAND if still else Pose.GO)
			rig.ears = 0.8
			rig.look = sin(_idle * 0.5 + soul) * 0.7 if still else 0.0
			return
	if not still:
		_hold(Pose.GO)
		rig.look = 0.0
		if mouth_full():
			rig.jaw = 0.16
			rig.neck = 0.10
		return
	var sits := _idle > (1.2 if order == Order.STAY else 4.5)
	var needy := minf(food, water) < NEEDY
	_hold(Pose.BEG if sits and needy else (Pose.SIT if sits else Pose.STAND))
	if needy and _voice_wait <= 0.0:
		_voice_wait = life.dice.randf_range(16.0, 28.0)
		voice("whine")
	if position.distance_to(mine) < 4.0:
		rig.wag = maxf(rig.wag, 0.35)
	watch(mine)
	if _curious > 0.0:
		# It listens to what they might mean by that.
		rig.tilt_head = 0.34 * (1.0 if soul % 2 == 0 else -1.0) * nature["clever"]
		rig.ears = 0.8


# On guard

func _sense() -> void:
	var best: Node3D = null
	var hears: float = float(breed["ears"]) * (1.3 if crew.night > 0.45 else 1.0) * (0.75 if pose == Pose.SLEEP else 1.0)
	var smells := minf(float(breed["nose"]) * 0.7, 26.0)  # Those that lie still can only be smelled.
	var best_gap := hears
	for body: Variant in crew.foes:
		if not is_instance_valid(body) or body.get("dead") == true:
			continue
		var at: Vector3 = life.to_local(body.global_position)
		if absf(at.y - position.y) > 4.5:
			continue
		var gap := position.distance_to(at)
		if body.get("asleep") == true and gap > smells:
			continue
		if body == foe:
			gap -= 2.0
		if gap < best_gap:
			best = body
			best_gap = gap
	if errand == &"get" and is_instance_valid(errand_on) and errand_on.get("dead") != true:
		best = errand_on
		best_gap = position.distance_to(life.to_local(best.global_position))
	_dry_here = crew.rain <= 0.05 or crew.under_roof(position)
	if best and not is_instance_valid(foe):
		_choose_wait = 0.0  # Whatever it was about, it thinks again at once.
	foe = best
	if best == null:
		_barked_at.clear()
		_mind_scares()
		return
	_uneasy = 5.0
	var id := best.get_instance_id()
	var said: int = _barked_at.get(id, 0)
	if _bark_wait > 0.0 or said >= BARKS_EACH and best_gap > 7.0:
		return
	# The others heard the first of them. The quiet ones leave it at that.
	if said == 0 and crew.warned_of(id) and nature["vocal"] < 0.6 and best_gap > 9.0:
		_barked_at[id] = 2
		_bark_wait = 1.5
		return
	_barked_at[id] = said + 1
	_bark_wait = life.dice.randf_range(0.75, 1.1) if said % 2 == 0 else lerpf(3.4, 1.9, nature["vocal"])
	bark_at(best)


## Whether it keeps its voice down because its person is creeping.
func hushed() -> bool:
	return crew.sneaking and nature["clever"] * 0.55 + bond * 0.55 > 0.55


func bark_at(body: Node3D) -> void:
	barks += 1
	if hushed():
		voice("growl")
	else:
		rig.lunge = maxf(rig.lunge, 0.16)
		voice("bay" if breed["fights"] == &"bay" and coat == "bloodhound" and barks % 2 == 1 else "bark")
	var at: Vector3 = life.to_local(body.global_position)
	head_for(at)
	var what := "INFECTED"
	if body.is_in_group(&"infected_predators"):
		what = "HOUND" if body.get("coat") == "hound" else "WOLF"
	elif body.is_in_group(&"wildlife"):
		what = String(body.get("coat")).to_upper()
	crew.note_warning(body.get_instance_id())
	warned.emit(at, position.distance_to(at), what)


## Back where it was once hurt, it goes stiff and growls, a little less each time that nothing comes.
func _mind_scares() -> void:
	for row in scares:
		var gap := position.distance_to(row[0])
		if gap > SCARE_NEAR * 2.0:
			row[2] = false
		elif gap < SCARE_NEAR and not row[2]:
			row[2] = true
			if row[1] > 0.25:
				_uneasy = 6.0
				watch(row[0])
				voice("growl")
			row[1] = float(row[1]) * 0.7
	scares = scares.filter(func(row: Array) -> bool: return row[1] > 0.1)


## Whether it dares, 0 to 1 and over: its nature, what it has lived through, who is beside it, and
## how many there are. It dares much more for somebody it loves who is badly hurt.
func courage() -> float:
	var dares := nature["bold"] * 0.6 + bond * 0.25 + minf(fights, 40) * 0.005
	dares += 0.10 * maxi(0, crew.near_mates(self) - 1) - 0.07 * maxi(0, crew.foes_near(position, 9.0) - 1)
	dares -= 0.45 * (1.0 - health / full_health)
	if life.player.health < 35.0:
		dares += 0.5 * bond
	return dares


## It goes for whatever is awake and near its person. One that plays dead it only points out.
func _fights(body: Node3D) -> bool:
	if body.get("asleep") == true or health < full_health * 0.25:
		return false
	var at: Vector3 = life.to_local(body.global_position)
	if absf(at.y - position.y) > 1.6:
		return false
	if order == Order.STAY:
		return position.distance_to(at) < (3.0 if home.distance_to(life.here) > 12.0 else GUARD)
	if order == Order.HOME:
		return at.distance_to(home) < 16.0
	# When their person creeps they wait for them to begin.
	if hushed() and at.distance_to(life.here) > 5.0 and body.get("_chasing") != true:
		return false
	return at.distance_to(life.here) < (LEASH if bites > 0 and _bite_wait > -2.0 else GUARD + (2.0 if breed["fights"] == &"guard" else 0.0))


func _fight(_delta: float) -> void:
	var at: Vector3 = life.to_local(foe.global_position)
	var gap := position.distance_to(at)
	var mine: Vector3 = life.here if order != Order.HOME else home
	_on_trail = false
	_resting = false
	var out := ((position - at) * Vector3(1, 0, 1)).normalized()
	if courage() < 0.3:
		# Too many, or too much. Behind its person it still bares its teeth.
		var back := mine + ((mine - at) * Vector3(1, 0, 1)).normalized() * 2.0
		_walk_to(back, 0.8, fastest())
		if gap < BITE_REACH and _bite_wait <= 0.0:
			_bite()
		return
	var style: StringName = breed["fights"]
	if style == &"bay" and errand == &"" and at.distance_to(mine) > 3.4 and gap > 1.6:
		# It holds it at a distance with its voice.
		if gap < 3.2:
			heading = out
			wanted_speed = 3.0
		else:
			head_for(at)
			wanted_speed = 3.5 if gap > 4.6 else 0.0
		return
	if style == &"herd":
		_herd(at, gap, mine, out)
		return
	# In, a bite, and out of reach again. One that knows this kind keeps further off in between.
	var every: float = breed["every"]
	var kind := int(foe.get("kind")) if foe is Zombie else -1
	var wary: float = 0.5 * nature["clever"] if int(hurt_by_kind.get(kind, 0)) > 1 else 0.0
	if _bite_wait > every * 0.30:
		heading = out.rotated(Vector3.UP, 0.7)
		wanted_speed = 4.5 if gap < 2.4 + wary else 0.0
		return
	head_for(at + crew.side_of(foe, self) * (0.7 if gap < 5.0 else 0.0))
	wanted_speed = fastest() if gap > BITE_REACH else 0.6
	if gap < BITE_REACH + 0.25 and _bite_wait <= 0.0:
		_bite()


## Round and round on the far side of it, so that it turns its back on the person. A nip at the
## heels when it does not.
func _herd(at: Vector3, gap: float, mine: Vector3, out: Vector3) -> void:
	var beyond := at + ((at - mine) * Vector3(1, 0, 1)).normalized() * 2.4
	if _bite_wait <= 0.0:
		head_for(at)
		wanted_speed = fastest() if gap > BITE_REACH else 0.6
		if gap < BITE_REACH + 0.25:
			_bite()
		return
	if flat_gap(beyond) > 1.2:
		var round_it := out.cross(Vector3.UP)
		if round_it.dot(beyond - position) < 0.0:
			round_it = -round_it
		heading = (round_it + out * clampf((2.4 - gap) * 0.8, -0.8, 1.2)).normalized()
		wanted_speed = minf(6.5, fastest())
	else:
		head_for(at)
		wanted_speed = 0.0
	provoke(foe)


func _bite() -> void:
	_bite_wait = breed["every"]
	bites += 1
	if bites % 6 == 0:
		fights += 1
		bond = minf(1.0, bond + 0.004)
		_learn()
	rig.lunge = 0.35
	voice("snarl")
	life.dog_bites(self, foe, float(breed["bite"]) * strength())


## What it has been through makes it harder to hit, the more so the cleverer it is.
func _learn() -> void:
	dodges = 0.45 + 0.28 * minf(1.0, fights / 40.0) * nature["clever"]


# Hurt

## In the player's kind of damage, out of 100.
func mauled(amount: float, from: Vector3) -> void:
	if downed or order == Order.STRAY or not is_finite(amount) or amount <= 0.0:
		return
	hit_from = from
	health = maxf(0.0, health - amount)
	_hurt_wait = 8.0
	_uneasy = 8.0
	if is_instance_valid(_blow_by) and _blow_by is Zombie:
		hurt_by_kind[int(_blow_by.kind)] = int(hurt_by_kind.get(int(_blow_by.kind), 0)) + 1
	_remember(position, 0.4)
	voice("whine", 0.5)
	if health <= 0.0:
		_go_down()


func _remember(at: Vector3, how_much: float) -> void:
	for row in scares:
		if (row[0] as Vector3).distance_to(at) < SCARE_NEAR:
			row[1] = minf(1.0, float(row[1]) + how_much)
			return
	scares.append([at, how_much, true])
	if scares.size() > 5:
		scares.pop_front()


func take_hit(amount: float, _zone: int = 0) -> bool:
	mauled(amount * 22.0, hit_from)
	return false


## A dog is only ever down, never dead.
func die() -> void:
	_go_down()


func _go_down() -> void:
	if downed:
		return
	_put_down()
	_errand_off()
	posted = false
	_drop_it()
	downed = true
	health = 0.0
	foe = null
	speed = 0.0
	wanted_speed = 0.0
	_down_for = 0.0
	_blow_left = -1.0
	_voice_wait = 0.0
	_remember(position, 0.8)
	changed.emit()


func _lie_hurt(delta: float) -> void:
	_down_for += delta
	wanted_speed = 0.0
	speed = 0.0
	_hold(Pose.HURT)
	rig.neck = -0.15 + 0.1 * sin(_down_for * 1.4)
	rig.look = 0.0
	if _voice_wait <= 0.0:
		_voice_wait = 5.0
		voice("whine", 0.3)
		life.show_downed(self)
	if _down_for > COMES_ROUND:
		revive()


func revive() -> void:
	if not downed:
		return
	downed = false
	health = minf(REVIVED, full_health)
	_petted = PETTING
	_hurt_wait = 4.0
	_stuck = 0.0
	_resting = true
	_hold(Pose.STAND)
	changed.emit()


# Keeping

func pack_state() -> Dictionary:
	return {
		"coat": coat, "fur": fur, "soul": soul, "name": dog_name, "order": ORDER_WORDS[order], "health": snappedf(health, 0.1),
		"downed": downed, "site": site, "at": [snappedf(position.x, 0.01), snappedf(position.y, 0.01), snappedf(position.z, 0.01)],
		"food": snappedf(food, 0.1), "water": snappedf(water, 0.1), "bond": snappedf(bond, 0.001), "fights": fights,
		"skills": {"get": snappedf(skills[&"get"], 0.001), "fetch": snappedf(skills[&"fetch"], 0.001), "go": snappedf(skills[&"go"], 0.001)},
		"scares": scares.map(func(row: Array) -> Array: return [roundi(row[0].x), roundi(row[0].y), roundi(row[0].z), snappedf(row[1], 0.01)]),
		"knows": hurt_by_kind.keys().map(func(kind: int) -> Array: return [kind, hurt_by_kind[kind]]),
	}


## What it had been through, out of a file that anybody could have edited.
func remember(kept: Dictionary) -> void:
	var knows: Variant = kept.get("skills")
	if knows is Dictionary:
		for word in ERRANDS:
			var well: Variant = knows.get(String(word))
			if typeof(well) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(well)):
				skills[word] = clampf(float(well), 0.0, 1.0)
	for row: Variant in _rows(kept.get("scares"), 4):
		if scares.size() < 5:
			scares.append([Vector3(row[0], row[1], row[2]), clampf(row[3], 0.0, 1.0), false])
	for row: Variant in _rows(kept.get("knows"), 2):
		if hurt_by_kind.size() < 20:
			hurt_by_kind[int(row[0])] = clampi(int(row[1]), 0, 9999)
	_learn()


static func _rows(list: Variant, long: int) -> Array:
	if list is not Array:
		return []
	return list.filter(func(row: Variant) -> bool: return row is Array and row.size() == long and row.all(func(n: Variant) -> bool: return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(n)))
