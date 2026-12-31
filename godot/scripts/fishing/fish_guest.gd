extends RefCounted
## The one fish that has seen the bait. It leaves its way, comes over as its kind does, makes up its
## mind, and bites or goes. What the player does with the bait is all that it goes by.

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")

enum Doing { COMES, LOOKS, BITES, LEAVES }
enum Told { NOTHING, PECK, BITE, MISSED, GONE }

const HOLDS := 1.35  # Seconds that it keeps the bait in its mouth.
const PATIENCE := 9.0

var fish: Dictionary
var at := Vector2.ZERO
var ahead := Vector2(0, -1)
var doing := Doing.COMES
var trust := 0.0
var left := 0.0  # Seconds that it still holds the bait.
var _way := Catalog.Way.NIBBLE
var _bait := ""
var _turn := 0.0
var _waited := 0.0
var _peck := 1.0
var _luck := RandomNumberGenerator.new()


func _init(who: Dictionary, from: Vector2, bait: String) -> void:
	fish = who
	at = from
	_bait = bait
	_way = Catalog.way(who["id"])
	_luck.randomize()
	_turn = _luck.randf() * TAU


## How well the bait is worked, 0 to 1. `pace` is how fast it is drawn, and `twitched` how many
## seconds ago it last hopped.
static func worked(bait: String, pace: float, twitched: float) -> float:
	match bait:
		"spinner":
			return 1.0 if pace > 0.4 else 0.10
		"fly":
			return 1.0 if twitched > 0.35 and twitched < 3.5 else (0.35 if pace < 0.2 else 0.2)
		"live":
			return 1.0 if pace < 0.2 else 0.6
	return 1.0 if pace < 0.2 and twitched > 1.2 else 0.15


func tick(delta: float, lure: Vector2, pace: float, twitched: float, feeding := 1.0) -> Told:
	var gap := lure - at
	var fit := worked(_bait, pace, twitched)
	if _way == Catalog.Way.CIRCLE and (pace > 0.2 or twitched < 0.4) and _bait == "worm":
		fit = 0.0
	match doing:
		Doing.COMES:
			_swim(gap, {Catalog.Way.STRIKE: 4.2, Catalog.Way.CREEP: 0.9, Catalog.Way.CIRCLE: 1.3, Catalog.Way.FOLLOW: 2.0}.get(_way, 1.6), delta)
			if gap.length() < (0.55 if _way == Catalog.Way.STRIKE else 1.15):
				doing = Doing.LOOKS
				if _way == Catalog.Way.STRIKE and _luck.randf() < 0.35 + fit * 0.65:
					return _take()
		Doing.LOOKS:
			_waited += delta
			_hover(gap, lure, delta)
			trust += delta * fit * feeding * (0.35 + 0.5 * Catalog.likes(fish["id"], _bait)) * {Catalog.Way.STRIKE: 1.6, Catalog.Way.CREEP: 0.8, Catalog.Way.CIRCLE: 0.45}.get(_way, 0.75)
			if trust >= 1.0:
				return _take()
			if _waited > PATIENCE or fit == 0.0 and _waited > 1.0 and _luck.randf() < delta * 1.4:
				doing = Doing.LEAVES
			_peck -= delta
			if _peck <= 0.0 and _way in [Catalog.Way.NIBBLE, Catalog.Way.CREEP] and fit > 0.3:
				_peck = _luck.randf_range(0.5, 1.1)
				return Told.PECK
		Doing.BITES:
			left -= delta
			at = lure
			if left <= 0.0:
				doing = Doing.LEAVES
				return Told.MISSED
		Doing.LEAVES:
			_waited += delta
			_swim(-gap if gap != Vector2.ZERO else ahead, 3.6, delta)
			if gap.length() > 7.0 or _waited > PATIENCE + 6.0:
				return Told.GONE
	return Told.NOTHING


func scare() -> void:
	if doing != Doing.BITES:
		doing = Doing.LEAVES


func _take() -> Told:
	doing = Doing.BITES
	left = HOLDS
	return Told.BITE


func _swim(to: Vector2, pace: float, delta: float) -> void:
	if to.length_squared() < 0.0001:
		return
	ahead = ahead.slerp(to.normalized(), minf(delta * 5.0, 1.0)) if ahead.angle_to(to) != PI else to.normalized()
	at += to.normalized() * minf(pace * delta, to.length())


func _hover(gap: Vector2, lure: Vector2, delta: float) -> void:
	match _way:
		Catalog.Way.CIRCLE:
			_turn += delta * 1.1
			var goal := lure + Vector2.from_angle(_turn) * lerpf(1.3, 0.5, trust)
			_swim(goal - at, 1.8, delta)
		Catalog.Way.FOLLOW:
			_swim(gap - gap.normalized() * lerpf(0.9, 0.25, trust), 2.4, delta)
			ahead = ahead.slerp(gap.normalized(), minf(delta * 6.0, 1.0)) if gap.length() > 0.05 else ahead
		_:
			_turn += delta * 2.2
			var goal := lure - ahead * (0.35 + 0.12 * sin(_turn))
			at = at.lerp(goal, minf(delta * 3.0, 1.0))
			if gap.length() > 0.08:
				ahead = ahead.slerp(gap.normalized(), minf(delta * 3.0, 1.0))
