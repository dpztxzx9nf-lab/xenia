extends RefCounted
## What reaches the lamps of each landmark, moment by moment. poi_generators.gd says whether a
## main breaker is in and whether a generator runs. This makes the light of it: lamps strike,
## stutter and settle when the power comes, each a little apart from the next, and drop to a
## dying filament when the breaker goes. Everything that is a lamp there asks here.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

## The breaker of a landmark was thrown home, or its generator took over: everything lights up.
signal flooded(id: StringName)
## And this is when it all went out.
signal cut(id: StringName)

## Seconds a lamp takes to settle, the quickest and the slowest.
const WARM := Vector2(0.4, 0.9)
const APART := 0.12  # And how much later than the first the last one starts.
const EMBER_TIME := 0.4
const EMBER := 0.22  # What is left of the light the moment the relay opens.
const LENS_FROM := 0.35  # Glass looks lit from this much light on.

enum Mood { STEADY, WARMING, FADING }


class Row:
	var closed := true
	var running := false
	## The generator carries the lamps, or did until they have faded.
	var backed := false
	var mood := Mood.STEADY
	var since := 0.0


var clock := 0.0

var _rows: Dictionary[StringName, Row] = {}
var _calm := false


func setup(ids: Array) -> void:
	for id: StringName in ids:
		_rows[id] = Row.new()


func has(id: StringName) -> bool:
	return _rows.has(id)


## Take on a state at once, with no show made of it: a late arrival.
func settle(id: StringName, closed: bool, running: bool) -> void:
	var row := _rows[id]
	row.closed = closed
	row.running = running
	row.backed = running
	row.mood = Mood.STEADY


## Tell it how things stand. True if that is news.
func tell(id: StringName, closed: bool, running: bool) -> bool:
	var row := _rows[id]
	if closed == row.closed and running == row.running:
		return false
	var lights_up := closed and (not row.closed or running and not row.running)
	var goes_out := row.closed and not closed or closed and row.running and not running
	row.closed = closed
	row.running = running
	_calm = HUD_PREFS.reduced_flashes()
	if lights_up:
		row.backed = running
		_start(row, Mood.WARMING)
		flooded.emit(id)
	elif goes_out:
		_start(row, Mood.FADING)
		cut.emit(id)
	else:
		row.backed = running
	return true


func _start(row: Row, mood: Mood) -> void:
	row.mood = mood
	row.since = clock


func advance(delta: float) -> void:
	clock += delta
	for row: Row in _rows.values():
		var gone := clock - row.since
		if row.mood == Mood.WARMING and gone > WARM.y + APART:
			row.mood = Mood.STEADY
		elif row.mood == Mood.FADING and gone > EMBER_TIME:
			row.backed = row.running
			# With the breaker in, whatever the town still has takes over.
			_start(row, Mood.WARMING if row.closed else Mood.STEADY)


## While anything strikes or fades, those who show it look every frame.
func busy() -> bool:
	return _rows.values().any(func(row: Row) -> bool: return row.mood != Mood.STEADY)


## How much of its light a lamp here gives, from 0 to 1. `number` tells one lamp from another.
func share(id: StringName, number := 0) -> float:
	var row: Row = _rows.get(id)
	if row == null:
		return 1.0
	match row.mood:
		Mood.WARMING:
			return strike(clock - row.since, number, _calm)
		Mood.FADING:
			return ember(clock - row.since)
	return float(row.closed)


## Whether there is any power, or the last glow of it.
func live(id: StringName) -> bool:
	var row: Row = _rows.get(id)
	return row == null or row.closed or row.mood == Mood.FADING


## Whether the generator carries this place, whatever the town's own lines do.
func backed(id: StringName) -> bool:
	var row: Row = _rows.get(id)
	return row != null and row.backed and live(id)


## Whether a lamp here is lit, given what the town's lines bring it.
func carries(id: StringName, mains: bool, number := 0) -> bool:
	return (mains or backed(id)) and share(id, number) > LENS_FROM


## How a tube or a sodium lamp comes up: two short strikes, a dim start, one last stutter and
## then full. For those who asked for calm lights it only swells.
static func strike(gone: float, number := 0, calm := false) -> float:
	var luck := fposmod(sin(number * 12.9898 + 4.1) * 43758.5453, 1.0)
	var part := (gone - luck * APART) / lerpf(WARM.x, WARM.y, fposmod(luck * 7.31, 1.0))
	if part <= 0.0:
		return 0.0
	if part >= 1.0:
		return 1.0
	if calm:
		return smoothstep(0.0, 1.0, part)
	if part < 0.12:
		return 0.55
	if part < 0.24:
		return 0.06
	if part < 0.33:
		return 0.75
	if part < 0.42:
		return 0.12
	var up := lerpf(0.5, 1.0, smoothstep(0.42, 1.0, part))
	return up * (1.0 - 0.45 * exp(-pow((part - 0.68) / 0.05, 2.0)))


static func ember(gone: float) -> float:
	return EMBER * exp(-gone * 7.0) * (1.0 - smoothstep(EMBER_TIME * 0.6, EMBER_TIME, gone)) if gone >= 0.0 else 1.0
