extends RefCounted
## One fish on one line, as numbers: nothing here is drawn, heard or sent. The player reels or lets
## go, and leans the rod to one side. The fish rests, runs to a side, leaps, dives or shakes its head,
## each kind in its own way. Reeling against a run strains the line, leaning away from where it pulls
## tires it, and a tired fish comes in.
##
##     var fight := Fight.new("pike", 4.0, 14.0, 1.0)
##     fight.step(delta, reeling, lean)
##     if fight.over != Fight.End.NONE: ...

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")

enum End { NONE, LANDED, SNAPPED, SPOOLED, SHOOK }
enum Mood { REST, RUN, LEAP, DIVE, SHAKE, SULK }

const NEAR := 2.4  # Metres of line at which it can be lifted out.
const SPOOL := 85.0
const REEL := 3.1  # Metres a second with nothing pulling.
const WARNING := 0.78  # Of the tension that the line takes, from where on it shows and sings.
const GIVES := 1.25  # Seconds that a line holds at its limit and well over it.

var id := ""
var kilos := 1.0
var line := 10.0  # Metres of it that are out.
var side := 0.0  # Radians that the fish has gone round the player, to the right.
var pull_side := 1.0  # Which way it wants to go now: 1 is to the right.
var power := 0.4  # Its pull at its best, as a share of what the line takes.
var strength := 1.0  # 1 when it is fresh and 0 when it is done.
var tension := 0.25
var strain := 0.0  # At 1 the line breaks.
var slack := 0.0  # Seconds that nothing has held the hook.
var mood := Mood.REST
var left := 1.2  # Seconds until it has another idea.
var height := 0.0  # Metres that it is over the water, in a leap.
var leaps := 0
var turned := false  # True in the step in which it has a new mood.
var against := false  # Whether the rod leans the right way.
var over := End.NONE
var seconds := 0.0
var _last := 3.0  # Seconds of hard work that it has in it.
var _speed := 3.0
var _luck := RandomNumberGenerator.new()
var _way := Catalog.Fight.DART


## `line_grade` is how much more the line takes than the first one, 1 or more. `helped` is a second
## player with a hand on it.
func _init(species: String, weight: float, distance: float, line_grade := 1.0, legend := false, luck := -1) -> void:
	id = species
	kilos = weight
	line = maxf(distance, NEAR + 1.0)
	_way = Catalog.fight(species)
	if luck >= 0:
		_luck.seed = luck
	else:
		_luck.randomize()
	power = clampf(0.42 + 0.165 * log(1.0 + weight * 1.4), 0.3, 1.14) / line_grade * (1.12 if legend else 1.0)
	_last = (2.4 + 5.6 * log(1.0 + weight * 1.4)) * (1.7 if legend else 1.0)
	_speed = clampf(2.0 + 0.8 * log(1.0 + weight), 2.0, 5.2)
	pull_side = 1.0 if _luck.randf() < 0.5 else -1.0
	if _way == Catalog.Fight.DEAD:
		power = 0.5 / line_grade
		_last = 2.0
		pull_side = 0.0
		left = INF
	elif _way == Catalog.Fight.RUN:
		_choose(Mood.RUN)


func tired() -> bool:
	return strength <= 0.12


## How hard it pulls just now, 0 to 1 and a little over.
func pull() -> float:
	var share: float = {Mood.REST: 0.30, Mood.RUN: 1.0, Mood.LEAP: 0.75, Mood.DIVE: 1.05, Mood.SHAKE: 0.85, Mood.SULK: 0.62}[mood]
	return power * share * (0.42 + 0.58 * strength)


func step(delta: float, reeling: bool, lean: float, helped := false) -> void:
	if over != End.NONE:
		return
	seconds += delta
	turned = false
	left -= delta
	if left <= 0.0:
		_choose(_next())
	lean = clampf(lean, -1.0, 1.0)
	var asked := 0.0 if _way == Catalog.Fight.DEAD or mood == Mood.REST else pull_side
	var with := -lean * asked  # 1 is right against it.
	against = with > 0.35
	_strain(delta, reeling, with, helped)
	_tire(delta, reeling, with, helped)
	_move(delta, reeling, with)
	if line >= SPOOL:
		over = End.SPOOLED
	elif strain >= 1.0:
		over = End.SNAPPED
	elif slack > 3.2:
		over = End.SHOOK
	elif line <= NEAR and (tired() or _way == Catalog.Fight.DEAD):
		over = End.LANDED


func _strain(delta: float, reeling: bool, with: float, helped: bool) -> void:
	var hard := pull()
	var want := hard * (1.0 if reeling else 0.62) + (0.17 if reeling else 0.0)
	if mood == Mood.LEAP and reeling:
		want += 0.24
	if mood == Mood.SHAKE:
		want += 0.12 * sin(seconds * 19.0)
	want -= 0.11 * maxf(with, 0.0)
	want += 0.10 * maxf(-with, 0.0)
	if helped:
		want *= 0.82
	tension = move_toward(tension, maxf(want, 0.03), delta * (1.5 if want > tension else 2.4))
	if tension > 0.92:
		strain += delta / GIVES * clampf((tension - 0.86) * 3.4, 0.2, 1.4)
	else:
		strain = maxf(0.0, strain - delta * 0.6)
	# A line that nobody holds lets a fish spit it out, but only one that is in the air or shakes.
	var loose := not reeling and mood in [Mood.SHAKE] and with <= 0.0
	slack = slack + delta if loose else maxf(0.0, slack - delta * 2.0)


## Work is what tires it: a taut line, and most of all one that holds it from the other side.
func _tire(delta: float, reeling: bool, with: float, helped: bool) -> void:
	var work := 0.30 + 0.55 * tension
	if mood == Mood.REST:
		work = 0.75 if reeling else -0.10
	elif reeling and mood != Mood.LEAP:
		work += 0.15
	if mood == Mood.LEAP:
		work = 1.15
	work += 0.85 * maxf(with, 0.0)
	if helped:
		work += 0.35
	strength = clampf(strength - delta * work / _last, 0.0, 1.0)


func _move(delta: float, reeling: bool, with: float) -> void:
	var fresh := 0.35 + 0.65 * strength
	var out := 0.0
	match mood:
		Mood.RUN:
			out = _speed * fresh * (1.25 if _way == Catalog.Fight.RUN else 0.9)
		Mood.DIVE:
			out = _speed * 0.55 * fresh
		Mood.LEAP:
			out = _speed * 0.4 * fresh
		Mood.SHAKE:
			out = _speed * 0.25 * fresh
	if tired():
		out *= 0.15
	var held := clampf(0.35 + 0.5 * maxf(with, 0.0), 0.0, 0.85)
	var rate := out * (1.0 - held)
	if reeling:
		rate = out * (1.0 - held) * 0.45 - REEL * clampf(1.12 - pull() * 1.05, 0.16, 1.0)
	line = maxf(line + rate * delta, NEAR - 0.1)
	if line < NEAR + 0.3 and not tired() and _way != Catalog.Fight.DEAD and mood != Mood.RUN:
		# It has seen who is at the other end.
		_choose(Mood.RUN)
		line = NEAR + 0.4
	if mood != Mood.REST:
		side += pull_side * delta * (out / maxf(line, 4.0)) * 0.55 * (1.0 - 0.7 * maxf(with, 0.0))
	side = clampf(side, -0.9, 0.9)
	if absf(side) > 0.8 and signf(side) == signf(pull_side):
		pull_side = -pull_side
		turned = true
	height = 0.0
	if mood == Mood.LEAP:
		var part := clampf(1.0 - left / _leap_time(), 0.0, 1.0)
		height = sin(part * PI) * clampf(0.7 + 0.25 * log(1.0 + kilos), 0.7, 1.9)


func _leap_time() -> float:
	return clampf(0.75 + 0.09 * log(1.0 + kilos), 0.75, 1.2)


func _choose(next: Mood) -> void:
	mood = next
	turned = true
	if next != Mood.LEAP and _luck.randf() < 0.62:
		pull_side = -pull_side
	match next:
		Mood.REST:
			left = _luck.randf_range(1.0, 1.9) + (1.0 - strength) * 1.2
		Mood.RUN:
			left = _luck.randf_range(1.3, 2.4) * (1.35 if _way == Catalog.Fight.RUN else (0.62 if _way == Catalog.Fight.DART else 1.0))
		Mood.LEAP:
			leaps += 1
			left = _leap_time()
		Mood.DIVE:
			left = _luck.randf_range(1.8, 3.0)
		Mood.SHAKE:
			left = _luck.randf_range(0.9, 1.6)
		Mood.SULK:
			left = _luck.randf_range(1.6, 2.6)


## What it thinks of next. The first is what it does most.
func _next() -> Mood:
	if _way == Catalog.Fight.DEAD:
		return Mood.REST
	if tired():
		return Mood.REST
	if mood != Mood.REST and not (mood == Mood.SULK or mood == Mood.LEAP and _luck.randf() < 0.35):
		return Mood.REST
	var roll := _luck.randf()
	match _way:
		Catalog.Fight.JUMP:
			return Mood.LEAP if roll < 0.55 else Mood.RUN
		Catalog.Fight.DIVE:
			return Mood.DIVE if roll < 0.7 else Mood.RUN
		Catalog.Fight.ROLL:
			return Mood.SHAKE if roll < 0.55 else (Mood.LEAP if roll < 0.68 else Mood.RUN)
		Catalog.Fight.SULK:
			return Mood.RUN if mood == Mood.SULK or roll < 0.3 else Mood.SULK
	return Mood.RUN


static func why(end: End) -> String:
	return ["", "", "The line broke. Let go of the reel while it pulls.", "It took all of your line.", "It shook the hook out."][end]
