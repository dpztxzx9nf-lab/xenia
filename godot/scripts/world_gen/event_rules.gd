extends RefCounted
## What everybody shares of the world event of the moment: which crates of it are open, and the horde
## that was sent through a town. Whoever runs that world's zombies has one: the dedicated server, on
## the relay the one player who does, or a game that plays by itself. Which event it is, where and
## when all follow from the clock, see public_world_events.gd.

const Events := preload("res://scripts/world_gen/public_world_events.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")

enum Fate { NONE, COMING, FELL, GONE }

const MANY := 20  # In the horde.
const NEAREST := 70.0  # Metres out that it starts at the least, however late the world is.
const LATEST := 300.0  # A world that wakes up later than this into the event has missed it.
const REACH := 4.6
const THINK := 0.5

var host: Node  # Has hordes, _zombies and _packs.
var zone: Node3D
var clock: Callable
var spill: Callable  # Of (rows, from, spot), for everybody in this world.

var which := -1
var kind := 0
var open := 0  # One bit for each crate.
var band := -1  # The slot of the horde.
var fate := Fate.NONE

var _last := Vector3.ZERO  # Where one of the horde was seen last.
var _wait := 0.0
var _said := []
var _dice := RandomNumberGenerator.new()


func setup(world: Node, ground: Node3D, time: Callable, out: Callable) -> void:
	host = world
	zone = ground
	clock = time
	spill = out


## True if there is news for everyone.
func tick(delta: float) -> bool:
	_wait -= delta
	if _wait > 0.0:
		return false
	_wait = THINK
	var now := Events.slot_of(clock.call())
	if now != which:
		_next(now)
	if kind == Events.Kind.MIGRATION:
		_follow_horde()
	var told := pack()
	if told == _said:
		return false
	_said = told
	return true


func _next(now: int) -> void:
	_let_go()
	which = now
	kind = Events.kind_of_slot(now)
	open = 0
	band = -1
	fate = Fate.NONE


func _follow_horde() -> void:
	var hordes: Hordes = host.get("hordes")
	if hordes == null or fate >= Fate.FELL:
		return
	if band < 0:
		var age := Events.age_of(clock.call())
		if age < LATEST:
			band = hordes.send_through(Events.poi_of_slot(which, kind), MANY, maxf((Events.LEAD - age) * Hordes.PACE, NEAREST), which)
		fate = Fate.COMING if band >= 0 else Fate.GONE
		return
	if hordes.bands.get(band, {}).get("sent", -1) == which:
		for body: Node3D in hordes._members(hordes.first + band).slice(0, 1):
			_last = zone.to_local(body.global_position)
		return
	fate = Fate.FELL if hordes.fallen.has(band) and _last != Vector3.ZERO else Fate.GONE
	if fate == Fate.FELL:
		spill.call(Events.loot_of(kind, 0, _dice, Loot.bonus_now()), _last + Vector3.UP * 0.7, _last + Vector3.FORWARD)


## It is a horde like any other from here on.
func _let_go() -> void:
	_last = Vector3.ZERO
	var hordes: Hordes = host.get("hordes")
	if hordes and hordes.bands.has(band):
		hordes.bands[band].erase("sent")


## Somebody standing at `spot`, in world metres, opens a crate of it. True if that is news.
func ask(part: int, spot: Vector3, slack := 0.0) -> bool:
	if Events.slot_of(clock.call()) != which or part < 0 or part >= Events.crates_of(kind) or open & 1 << part:
		return false
	if kind == Events.Kind.NIGHT_DROP and Events.age_of(clock.call()) < Events.LEAD - slack:
		return false
	var at := Events.crate_spot(which, kind, part)
	if Vector2(at.x - spot.x, at.z - spot.z).length() > REACH + slack or absf(at.y - spot.y) > 4.0:
		return false
	open |= 1 << part
	spill.call(Events.loot_of(kind, part, _dice, Loot.bonus_now()), at + Vector3.UP * 0.85, spot)
	return true


## [which event, what is open, the horde's slot, what became of it]
func pack() -> Array:
	return [which, open, band, fate]


static func checked(told: Variant) -> Array:
	if told is not Array or (told as Array).size() != 4 or not (told as Array).all(ClanPass.number):
		return []
	return [int(told[0]), int(told[1]) & 3, clampi(int(told[2]), -1, Hordes.SLOTS - 1), clampi(int(told[3]), 0, Fate.size() - 1)]


## The world has a new keeper: carry on from what the last one said.
func adopt(told: Array) -> void:
	forget()
	if told.is_empty():
		return
	_next(told[0])
	open = told[1]
	band = told[2]
	fate = told[3]
	var hordes: Hordes = host.get("hordes")
	if fate == Fate.COMING and hordes and hordes.bands.has(band):
		hordes.bands[band]["sent"] = which


func forget() -> void:
	which = -1
	kind = 0
	open = 0
	band = -1
	fate = Fate.NONE
	_last = Vector3.ZERO
	_said = []
