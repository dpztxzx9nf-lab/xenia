extends RefCounted
## What every station is broadcasting at any moment, worked out from the time alone.
##
## No game tells another what is playing: they all work it out, so friends hear the same song at the
## same place. A station plays all of its songs, with gaps for its host, and then shuffles them anew.
## Every such round is equally long, which is what makes any moment quick to look up.

const Stations := preload("res://scripts/radio/radio_stations.gd")
const Songs := preload("res://scripts/radio/radio_songs.gd")
const Voices := preload("res://scripts/radio/radio_voices.gd")

const GAPS := {"s": 9.5, "m": 15.0, "l": 27.0}
const LONG_TALK := 42.0  # The gaps of a station that is mostly talk.
const OVER := 2.2  # How far the host talks into the start of the next song.
const PAUSE := 0.45  # At least this between two things that a host says, and at most BREATH.
const BREATH := 1.7
const FRESH := 0.25  # This much of the last round stays out of the start of the next.
## The kinds of public world event, in the order of public_world_events.gd.
const NEWS: Array[String] = ["", "crash", "drop", "blackout"]

static var _decks := {}


## The songs of one round, in order, as places in the station's list.
static func deck(station: int, turn: int) -> PackedInt32Array:
	var key := station * 100000000 + turn
	if _decks.has(key):
		return _decks[key]
	var order := _shuffled(station, turn)
	var size := order.size()
	var fresh := int(size * FRESH)
	var late := _shuffled(station, turn - 1).slice(size - fresh)
	var swap := fresh
	for i in fresh:
		if not late.has(order[i]):
			continue
		while swap < size - fresh and late.has(order[swap]):
			swap += 1
		if swap >= size - fresh:
			break
		var kept := order[i]
		order[i] = order[swap]
		order[swap] = kept
		swap += 1
	if _decks.size() > 60:
		_decks.clear()
	_decks[key] = order
	return order


## Shuffled, with nobody twice in a row where that can be helped.
static func _shuffled(station: int, turn: int) -> PackedInt32Array:
	var dice := _dice(station, turn, 0)
	var rows: Array = songs(station)
	var order := PackedInt32Array(range(rows.size()))
	for i in range(order.size() - 1, 0, -1):
		var j := dice.randi_range(0, i)
		var kept := order[i]
		order[i] = order[j]
		order[j] = kept
	for i in range(1, order.size() - 1):
		if _artist(rows, order[i]) != _artist(rows, order[i - 1]):
			continue
		for j in range(i + 1, order.size()):
			if _artist(rows, order[j]) != _artist(rows, order[i - 1]):
				var kept := order[i]
				order[i] = order[j]
				order[j] = kept
				break
	return order


static func _artist(rows: Array, at: int) -> String:
	return Songs.ALL[rows[at]][1]


static func _dice(station: int, turn: int, what: int) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("%s %d %d" % [Stations.LIST[station]["id"], turn, what])
	return dice


## Keys into radio_songs.gd.
static func songs(station: int) -> Array:
	return Songs.STATIONS[Stations.LIST[station]["id"]]


static func gap(station: int, at: int) -> float:
	var breaks: String = Stations.LIST[station]["breaks"]
	return LONG_TALK if breaks == "l" else GAPS[breaks[at % breaks.length()]]


## How long one round of all the songs takes.
static func round_length(station: int) -> float:
	var sum := 0.0
	var rows := songs(station)
	for i in rows.size():
		sum += float(Songs.ALL[rows[i]][2]) + gap(station, i)
	return sum


## What is on at `now`, in seconds of UTC:
## {song, turn, at, from, until, talking}. `song` is the key of the song that plays, or that comes
## next while the host talks. from and until are when this song, or this gap, begins and ends.
static func now_on(station: int, now: float) -> Dictionary:
	var length := round_length(station)
	var turn := floori(now / length)
	var clock := turn * length
	var order := deck(station, turn)
	var rows := songs(station)
	for i in order.size():
		var song: String = rows[order[i]]
		var end := clock + float(Songs.ALL[song][2])
		if now < end:
			return {"song": song, "turn": turn, "at": i, "from": clock, "until": end, "talking": false}
		clock = end + gap(station, i)
		if now < clock or i == order.size() - 1:
			return {"song": after(station, turn, i), "turn": turn, "at": i, "from": end, "until": clock, "talking": true}
	return {}


## The song that follows place `at` of a round.
static func after(station: int, turn: int, at: int) -> String:
	var order := deck(station, turn)
	return songs(station)[order[at + 1] if at + 1 < order.size() else deck(station, turn + 1)[0]]


## What the host does in the gap after song `at`: [[clip, seconds from the start of the gap]].
## `world` is what it is like out there: {hour, weather, news, place, drop}. Any of it may be missing.
static func talk(station: int, turn: int, at: int, world: Dictionary) -> Array[Array]:
	var id: String = Stations.LIST[station]["id"]
	var breaks: String = Stations.LIST[station]["breaks"]
	var size := breaks[at % breaks.length()]
	var room := gap(station, at)
	var dice := _dice(station, turn, 1 + at)
	var opening := _any(id, "sting", dice)
	var last: Array[String] = []
	var next := after(station, turn, at)
	# With no host, or a jingle's worth of time, the next song speaks for itself.
	if size != "s" and Voices.CLIPS[id].has("song_" + next):
		last.append("song_" + next)
	var left := room + (OVER if last else -0.6) - _long(id, last) - _long(id, [opening]) - 0.8
	var said: Array[String] = []
	var wanted: Array[String] = []
	if size == "s":
		wanted.append(_any(id, "ident", dice))
	else:
		var hour := _any(id, part_of_day(world.get("hour", 12.0)), dice)
		var sky := _any(id, String(world.get("weather", "")), dice)
		var look := [hour, sky] if dice.randf() < 0.5 else [sky, hour]
		if size == "l":
			wanted.append_array(_story(station, turn, at, world, dice))
			wanted.append(_any(id, "ident", dice))
			wanted.append(look[0])
			if breaks == "l":
				wanted.append(look[1])
		else:
			wanted.append([look[0], look[1], _any(id, "ident", dice)][dice.randi_range(0, 2)])
	for clip in wanted:
		if clip != "" and _long(id, [clip]) + PAUSE <= left:
			said.append(clip)
			left -= _long(id, [clip]) + PAUSE
	# The station's name comes first, then the news or the story.
	for clip in said:
		if clip.begins_with("ident"):
			said.erase(clip)
			said.push_front(clip)
			break
	said.append_array(last)
	var plan: Array[Array] = []
	# From the end backwards, so the last word always lands on the start of the next song. What time
	# is left over goes into the pauses, over the music.
	var pause := PAUSE + clampf(left / maxf(said.size(), 1.0), 0.0, BREATH - PAUSE)
	var clock := room + (OVER if last else -0.6)
	for i in range(said.size() - 1, -1, -1):
		clock -= _long(id, [said[i]])
		plan.push_front([said[i], clock])
		clock -= pause
	if opening != "":
		plan.push_front([opening, 0.2])
	return plan


## The main item of a long gap. What is happening in the valley comes first, but not every time.
static func _story(station: int, turn: int, at: int, world: Dictionary, dice: RandomNumberGenerator) -> Array[String]:
	var id: String = Stations.LIST[station]["id"]
	var news := String(world.get("news", ""))
	if news == "" and world.get("drop") == true:
		news = "drop"
	if news != "" and dice.randf() < 0.75:
		if Voices.CLIPS[id].has(news + "_0"):
			var place := "place_%d" % int(world.get("place", -1))
			var told: Array[String] = [_any(id, news, dice)]
			if news != "drop" and Voices.CLIPS[id].has(place):
				told.append(place)
			return told
		return [_any(id, "event", dice)]
	var breaks: String = Stations.LIST[station]["breaks"]
	var count := (turn * songs(station).size() + at) / breaks.length()
	# The story in pieces is told in order, one piece every third gap.
	if Voices.CLIPS[id].has("serial_0") and count % 3 == 2:
		return ["serial_%d" % posmod(count / 3, _count(id, "serial"))]
	# Every line once before any comes again.
	var lines := _count(id, "talk")
	if lines == 0:
		return []
	var order := range(lines)
	var deal := _dice(station, count / lines, -7)
	for i in range(lines - 1, 0, -1):
		var j := deal.randi_range(0, i)
		var kept: int = order[i]
		order[i] = order[j]
		order[j] = kept
	return ["talk_%d" % order[posmod(count, lines)]]


static func part_of_day(hour: float) -> String:
	if hour >= 5.0 and hour < 10.0:
		return "morning"
	if hour >= 10.0 and hour < 17.0:
		return "day"
	return "evening" if hour >= 17.0 and hour < 21.0 else "night"


static func _count(id: String, section: String) -> int:
	return int(Voices.COUNTS[id].get(section, 0))


static func _any(id: String, section: String, dice: RandomNumberGenerator) -> String:
	var count := _count(id, section)
	return "%s_%d" % [section, dice.randi_range(0, count - 1)] if count > 0 else ""


static func _long(id: String, clips: Array) -> float:
	var sum := 0.0
	for clip: String in clips:
		if clip != "":
			sum += float(Voices.CLIPS[id][clip][1])
	return sum
