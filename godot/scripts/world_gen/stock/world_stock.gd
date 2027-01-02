extends RefCounted
## What is left in the containers of a world, and how they come to have something in them again.
## Whoever runs the world has one of these: the dedicated server, the keeper on the relay, or the
## player's own game when they are by themselves. stock_keeper.gd shows it.
##
## What was emptied is empty for everybody. Nothing fills up on a clock. A few bands of scavengers
## and traders are on their way round the island, from place to place, and hide a part of what they
## carry in what they find empty, one container at a time and as fast as they can walk. They keep
## out of the way of players, so nobody sees it happen. Where much is searched they leave little.
## What they leave is never as good as what was there first. Big finds come from outside, with the
## convoys and the supply drops.
##
## A container goes by a number that says where it stands, see key_of(). So every game and the
## server mean the same one without a list of them all. Places are in world metres.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")

const DEFAULT := "user://xenia_world_stock.json"
const SAVE_EVERY := 15.0
const MOST := 8000
const AWAY_MOST := 2.0 * 86400.0  # Seconds without a game that are caught up with.
const CATCH_UP := 60.0

const AT_ONCE := 50  # In one message. A long one gets lost on the relay.
const MOST_ROWS := 16
const MOST_MONEY := 1200
const COUNTED: Array[String] = ["swap", "hardware", "scrap"]
const REACH := 9.0  # Metres from the middle of a container. A trawler is long.
const CLEAR := 260.0  # No band goes to work this near a player, and nobody sees a lid that far off.

const BANDS := 6
const TRAVEL := 7.0  # Metres a second from place to place, in whatever still runs,
const WINDING := 1.3  # on roads that are not straight.
const WALK := 1.3
const STASHING := 7.0  # Seconds at each container.
const GOODS := Vector2i(24, 45)  # Containers that a band has something for before it goes for more.
const STAY := Vector2i(10, 24)  # and that it sees to in one place.
const FETCH := Vector2(500.0, 1100.0)  # Seconds that it is gone from the island for more.

const LEAVES := Vector2(0.35, 0.6)  # The part of a first haul that one visit leaves.
const QUIET_MOST := 0.85  # They never bring a container above this where it is quiet,
const BUSY_MOST := 0.4  # or above this where everything is always searched.
const BUSY_AT := 40.0  # So many searches of late make a place half as busy as can be.
const BUSY_HALF := 7200.0  # Seconds until half of them are forgotten.
const PER_LEVEL := 0.03
const WORTH_IT := 0.15  # They add nothing for less than this,
const FURTHER := 80.0  # and would rather walk so many metres more to something empty.

var path := DEFAULT  # "" keeps nothing on disk.
## True while the file on disk could not be read and could not be moved aside.
var unread := false
var dice := RandomNumberGenerator.new()
## Of every container that was ever opened: the part of a first haul that is in it, 0 if it is empty.
var parts: Dictionary[int, float] = {}
var busy: Dictionary[StringName, float] = {}
var bands: Array[Dictionary] = []  # {at, place, key, goods, stay, done, left}

var _by_place: Dictionary[StringName, Dictionary] = {}
var _spots: Array = []  # Of the players.
var _opened: Array[int] = []  # Not told to anybody yet.
var _filled: Array[int] = []
var _wait := SAVE_EVERY
var _changed := false

static var _middles: Dictionary[StringName, Vector2] = {}


func _init() -> void:
	dice.randomize()


# Which one

## Tenths of a metre, and quarters for the height. It fits a number that JSON keeps whole. The odd
## bit that is added keeps places written down in round numbers away from where it is rounded.
static func key_of(at: Vector3) -> int:
	return (((roundi(at.x * 10.0 + 0.237) + 524288) << 20 | (roundi(at.z * 10.0 + 0.237) + 524288)) << 12) | clampi(roundi(at.y * 4.0 + 0.137) + 512, 0, 4095)


static func spot_of(key: int) -> Vector3:
	return Vector3(((key >> 32) - 524288) * 0.1, ((key & 4095) - 512) * 0.25, ((key >> 12 & 1048575) - 524288) * 0.1)


static func is_key(told: Variant) -> bool:
	return ClanPass.number(told) and float(told) > 0.0 and float(told) < 4503599627370496.0


static func middles() -> Dictionary[StringName, Vector2]:
	if _middles.is_empty():
		for id: StringName in Places.PLACES:
			var pad: Dictionary = Places.field().poi(id)
			_middles[id] = Vector2(pad["x"], pad["z"])
	return _middles


## Every container counts to the place it is nearest to, also those beside the roads.
static func place_of(key: int) -> StringName:
	var at := spot_of(key)
	var best := &""
	var least := INF
	for id: StringName in middles():
		var gap := _middles[id].distance_squared_to(Vector2(at.x, at.z))
		if gap < least:
			least = gap
			best = id
	return best


# Opening

func is_empty(key: int) -> bool:
	return parts.get(key, 1.0) <= 0.0


## Everything that is empty just now.
func empties() -> Array[int]:
	var found: Array[int] = []
	for key in parts:
		if parts[key] <= 0.0:
			found.append(key)
	return found


## Somebody standing at `spot` opens it, and `rows` is what a full one would hold this time.
## Returns what does come out, or null if it was empty or is out of their reach.
func open(key: int, rows: Array, spot: Vector3, slack := 0.0) -> Variant:
	var gap := spot_of(key) - spot
	if is_empty(key) or Vector2(gap.x, gap.z).length() > REACH + slack or absf(gap.y) > REACH + slack:
		return null
	var part: float = parts.get(key, 1.0)
	if not parts.has(key) and parts.size() >= MOST:
		_forget_one()
	_put(key, 0.0)
	_opened.append(key)
	var place := place_of(key)
	busy[place] = busy.get(place, 0.0) + 1.0
	return thin(rows, part, dice)


## What is left of a find where only a part of it is there.
static func thin(rows: Array, part: float, roll: RandomNumberGenerator) -> Array:
	if part >= 1.0 or rows.is_empty():
		return rows
	var left: Array = []
	for row: Array in rows:
		var some := row.duplicate()
		if row[0] in COUNTED:
			some[1] = maxi(1, roundi(row[1] * minf(part * roll.randf_range(0.7, 1.25), 0.95)))
			left.append(some)
		elif row[0] in ["gun", "blueprint", "skin"]:
			if roll.randf() < part * 0.5:
				if row[0] == "gun" and row.size() > 3:
					some[3] = mini(row[3], Rarity.Tier.RARE)
				left.append(some)
		elif roll.randf() < 0.35 + part * 0.6:
			if row[1] > 1:
				some[1] = maxi(1, ceili(row[1] * part))
			left.append(some)
	# Whoever hides something hides at least one thing worth finding.
	if left.all(func(row: Array) -> bool: return row[0] in COUNTED):
		var plain := rows.filter(func(row: Array) -> bool: return not row[0] in COUNTED + ["gun", "blueprint", "skin"])
		left.append(plain[roll.randi() % plain.size()] if not plain.is_empty() else ["ammo", 1])
	return left


## There is a full haul in it again, which somebody left who did not get away with it.
func fill(key: int) -> void:
	if is_empty(key):
		_filled.append(key)
	if parts.erase(key):
		_by_place.get(place_of(key), {}).erase(key)
		_changed = true


func _put(key: int, part: float) -> void:
	parts[key] = part
	_by_place.get_or_add(place_of(key), {})[key] = true
	_changed = true


## Too many to remember. The one that is nearest to full is as good as new.
func _forget_one() -> void:
	var best := 0
	for key in parts:
		if best == 0 or parts[key] > parts[best]:
			best = key
	if parts[best] <= 0.0:
		_filled.append(best)
	parts.erase(best)
	_by_place[place_of(best)].erase(best)


# The bands

## `spots` are all players, in world metres.
func tick(delta: float, spots: Array) -> void:
	advance(delta, spots)
	_wait -= delta
	if _wait <= 0.0:
		_wait = SAVE_EVERY
		save()


func advance(seconds: float, spots: Array) -> void:
	_spots = spots
	for place in busy:
		busy[place] *= pow(0.5, seconds / BUSY_HALF)
	while bands.size() < BANDS:
		_set_out()
	for band in bands:
		band["left"] -= seconds
		for i in 200:
			if band["left"] > 0.0:
				break
			band["left"] += _next_of(band)


func _set_out() -> void:
	var id: StringName = middles().keys()[dice.randi() % middles().size()]
	bands.append({"at": middles()[id], "place": id, "key": 0, "goods": dice.randi_range(GOODS.x, GOODS.y),
		"stay": dice.randi_range(STAY.x, STAY.y), "done": {}, "left": dice.randf_range(30.0, 600.0)})


## A band has got to where it was going. Returns how long it takes to its next stop.
func _next_of(band: Dictionary) -> float:
	if band["key"] != 0:
		_stash(band)
	if band["goods"] <= 0:
		band["goods"] = dice.randi_range(GOODS.x, GOODS.y)
		return dice.randf_range(FETCH.x, FETCH.y) + _go_on(band)
	if band["stay"] > 0:
		var next := _nearest_empty(band)
		if next != 0:
			var at := spot_of(next)
			var way := Vector2(at.x, at.z)
			var far: float = band["at"].distance_to(way)
			band["key"] = next
			band["at"] = way
			return far / WALK + STASHING if far < 300.0 else far * WINDING / TRAVEL + STASHING
	return _go_on(band)


func _stash(band: Dictionary) -> void:
	var key: int = band["key"]
	band["key"] = 0
	band["done"][key] = true
	band["stay"] -= 1
	# Somebody has come along since. They walk past.
	if not parts.has(key) or not is_quiet(key):
		return
	var crowd := crowded(band["place"])
	var was := parts[key]
	var most := most_in(band["place"])
	if was >= most:
		return
	band["goods"] -= 1
	_put(key, minf(was + dice.randf_range(LEAVES.x, LEAVES.y) * lerpf(1.0, 0.6, crowd), most))
	if was <= 0.0:
		_filled.append(key)


## From 0 to 1.
func crowded(place: StringName) -> float:
	var searches: float = busy.get(place, 0.0)
	return searches / (searches + BUSY_AT)


func most_in(place: StringName) -> float:
	return minf(lerpf(QUIET_MOST - 0.09, BUSY_MOST, crowded(place)) + PER_LEVEL * Worth.level(Vector3(middles()[place].x, 0, middles()[place].y)), QUIET_MOST)


func is_quiet(key: int) -> bool:
	var at := spot_of(key)
	return _spots.all(func(spot: Vector3) -> bool: return Vector2(spot.x - at.x, spot.z - at.z).length() > CLEAR)


## They do not pass every lid on the way, so it is the nearest of some.
func _nearest_empty(band: Dictionary) -> int:
	var most := most_in(band["place"])
	var best := 0
	var least := INF
	for key: int in _by_place.get(band["place"], {}):
		if parts[key] > most - WORTH_IT or band["done"].has(key) or dice.randf() < 0.35 or not is_quiet(key):
			continue
		var at := spot_of(key)
		var gap: float = band["at"].distance_to(Vector2(at.x, at.z)) + (0.0 if parts[key] <= 0.0 else FURTHER)
		if gap < least:
			least = gap
			best = key
	return best


## On to another place: rather one that is near, and where they do not meet anybody.
func _go_on(band: Dictionary) -> float:
	var from: StringName = band["place"]
	var odds := {}
	var total := 0.0
	for id: StringName in middles():
		if id == from:
			continue
		odds[id] = (1.0 - 0.7 * crowded(id)) / (middles()[from].distance_to(middles()[id]) + 1200.0)
		total += odds[id]
	var pick := dice.randf() * total
	var to := from
	for id: StringName in odds:
		to = id
		pick -= odds[id]
		if pick <= 0.0:
			break
	var far: float = band["at"].distance_to(middles()[to])
	band["place"] = to
	band["at"] = middles()[to]
	band["stay"] = dice.randi_range(STAY.x, STAY.y)
	band["done"] = {}
	return maxf(far * WINDING / TRAVEL, 20.0)


# For everybody else

## A player's game says that they have opened one: {key, rows, from}. False if it was empty already.
func asked(data: Dictionary, spot: Vector3, slack: float, loot: RefCounted) -> bool:
	if not is_key(data.get("key")) or data.get("rows") is not Array:
		return false
	var key := int(data["key"])
	var from := ClanPass.place(data.get("from"))
	if not from.is_finite() or from.distance_to(spot_of(key)) > REACH:
		return false
	var rows: Array = []
	for row: Variant in (data["rows"] as Array).slice(0, MOST_ROWS):
		var find := Loot.clean(row, MOST_MONEY)
		if not find.is_empty():
			rows.append(find)
	var out: Variant = open(key, rows, spot, slack)
	if out == null:
		return false
	var water := float(data["water"]) if ClanPass.number(data.get("water")) else -INF
	loot.spill(out, from, spot, Loot.Spill.NEAR, water)
	return true


## For somebody who has just come: all that is empty, a bit at a time.
func whole() -> Array[Dictionary]:
	var out := _pack("empty", empties())
	if out.is_empty():
		out.append({"do": "empty", "keys": []})
	out[0]["first"] = true
	return out


static func told_of(fresh: Array[Array]) -> Array[Dictionary]:
	return _pack("empty", fresh[0]) + _pack("full", fresh[1])


static func _pack(what: String, keys: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for start in range(0, keys.size(), AT_ONCE):
		out.append({"do": what, "keys": keys.slice(start, start + AT_ONCE)})
	return out


## What was opened and what has something in it again since the last time: [[], []].
func news() -> Array[Array]:
	var told: Array[Array] = [_opened.duplicate(), _filled.duplicate()]
	_opened.clear()
	_filled.clear()
	return told


## The world has a new keeper: all that is known is what is empty.
func adopt(empty: Array) -> void:
	forget()
	for key: int in empty:
		_put(key, 0.0)


func forget() -> void:
	parts.clear()
	busy.clear()
	bands.clear()
	_by_place.clear()
	_opened.clear()
	_filled.clear()


# On disk

func load_all(now: float) -> void:
	forget()
	unread = false
	if path == "" or not FileAccess.file_exists(path):
		return
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if kept is not Dictionary or kept.get("parts") is not Array:
		# Never write over something that could not be read.
		push_error("What is left in the world's containers could not be read. It is kept as it was.")
		var kept_as := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
		unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept_as)) != OK
		return
	for row: Variant in (kept["parts"] as Array).slice(0, MOST):
		if row is Array and row.size() == 2 and is_key(row[0]) and ClanPass.number(row[1]):
			_put(int(row[0]), clampf(row[1], 0.0, 1.0))
	if kept.get("busy") is Dictionary:
		for id: String in kept["busy"]:
			if Places.PLACES.has(StringName(id)) and ClanPass.number(kept["busy"][id]):
				busy[StringName(id)] = clampf(kept["busy"][id], 0.0, 10000.0)
	# Nobody was there, but the bands went on.
	var away := clampf(now - float(kept["at"]), 0.0, AWAY_MOST) if ClanPass.number(kept.get("at")) else 0.0
	for i in int(away / CATCH_UP):
		advance(CATCH_UP, [])
	news()


func save() -> void:
	if path == "" or not _changed:
		return
	if unread:
		push_error("What is left in the world's containers could not be read. It is kept as it was.")
		return
	var told: Array = []
	for key in parts:
		told.append([key, snappedf(parts[key], 0.01)])
	_changed = not QuietSave.put(path, JSON.stringify({"v": 1, "at": int(Time.get_unix_time_from_system()), "busy": busy, "parts": told}))
