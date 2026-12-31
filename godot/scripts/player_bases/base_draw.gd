extends RefCounted
## What draws infected to a base: its generator, its lights in the dark, and whatever noise is made
## in it. Each pack that lives within earshot takes more and more notice for as long as that goes
## on, and in the end some of them set out. They are missing where they came from, so a place that
## has sent its infected has none to send for a while. A base that is quiet and dark is forgotten.
##
## Whoever runs a world's zombies has one of these, inside base_attack.gd. Places are world metres.

const PackLife := preload("res://scripts/world_gen/pack_life.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

## The order is sent to other players, so only ever add to the end.
enum Cause { GENERATOR, LIGHTS, SHOTS, ENGINE, NOISE, SIEGE }
const WORDS := {
	Cause.GENERATOR: "They heard your generator", Cause.LIGHTS: "They saw your lights",
	Cause.SHOTS: "They heard the shooting", Cause.ENGINE: "They heard an engine", Cause.NOISE: "They heard a noise",
	Cause.SIEGE: "The night horde",
}
## Metres that each tier of the generator is heard, on a still night a quarter further.
const HUM: Array[float] = [190.0, 240.0, 290.0]
const NIGHT_AIR := 0.25
const GLOW := 240.0  # In full darkness.
const DARK_FROM := 0.3
## A short noise is heard this much further than infected nearby jump at it, see world_stimuli.gd.
const FAR := 4.0
const TURRET := 55.0
## How much of its patience one right beside the source would lose in a second.
const STIRS := {Cause.GENERATOR: 1.0 / 400.0, Cause.LIGHTS: 1.0 / 400.0, Cause.SHOTS: 1.0 / 25.0, Cause.ENGINE: 1.0 / 120.0, Cause.NOISE: 1.0 / 60.0}
const LASTS := 4.0  # Seconds that a short noise is on their mind.
const FORGETS := 1.0 / 240.0
const PATIENCE := Vector2(0.75, 1.3)  # No two packs are alike.
const SHARE := 0.8  # Of a pack. Somebody always stays behind.
const PACE := 1.9
const TURNS_BACK := 25.0  # Seconds of silence.
const MOST_GROUPS := 60  # That another game may hand over.
const MOST_IN_GROUP := 14
const TOLD_KINDS := 100
## What of WorldStimuli counts, and as what.
const HEARD := {
	WorldStimuli.Kind.GUNSHOT: Cause.SHOTS, WorldStimuli.Kind.ENGINE: Cause.ENGINE, WorldStimuli.Kind.HORN: Cause.NOISE,
	WorldStimuli.Kind.CRASH: Cause.NOISE, WorldStimuli.Kind.BREAKER: Cause.NOISE, WorldStimuli.Kind.KLAXON: Cause.NOISE,
}

var packs: Array = []
var heed: Dictionary[int, Dictionary] = {}  # Whose base -> {pack: how much notice it has taken}
## Those on their way: {whose, pack, cause, n, gap, side, lost}
var groups: Array[Dictionary] = []

var _noises: Dictionary[int, Dictionary] = {}  # Whose base -> {cause: [metres, seconds left]}
var _patience: Dictionary[int, float] = {}


## Something at this base could be heard `reach` metres off by infected nearby.
func noise(whose: int, cause: Cause, reach: float) -> void:
	var here: Dictionary = _noises.get_or_add(whose, {})
	here[cause] = [maxf(reach * FAR, here[cause][0] if here.has(cause) else 0.0), LASTS]


## All that this base gives away now: cause -> metres.
func signals(whose: int, base: Node3D) -> Dictionary:
	var out := {}
	if base.powered():
		out[Cause.GENERATOR] = HUM[clampi(base.tier_of("generator"), 1, 3) - 1] * (1.0 + NIGHT_AIR * WorldStimuli.darkness)
		if WorldStimuli.darkness > DARK_FROM:
			out[Cause.LIGHTS] = GLOW * WorldStimuli.darkness
	for cause: int in _noises.get(whose, {}):
		out[cause] = _noises[whose][cause][0]
	return out


func quiet(whose: int, base: Node3D) -> bool:
	return signals(whose, base).is_empty()


## `open` says whether anybody may set out for this base now, and `room` how many more may come.
## Returns the packs that do, as {pack, cause, n}.
func listen(whose: int, base: Node3D, step: float, open: bool, room: int) -> Array[Dictionary]:
	var going: Array[Dictionary] = []
	var given := signals(whose, base)
	var mind: Dictionary = heed.get_or_add(whose, {})
	var core: Vector3 = base.core_at()
	for index in packs.size():
		if not PackLife.settled(index):
			break
		var gap := _flat(packs[index]["at"], core)
		var most := 0.0
		var why := Cause.NOISE
		var stirred := 0.0
		if open:
			for cause: int in given:
				var share := (1.0 - gap / float(given[cause])) * float(STIRS[cause])
				if share > 0.0:
					stirred += share
					if share > most:
						most = share
						why = cause as Cause
		var level := float(mind.get(index, 0.0)) + (stirred if stirred > 0.0 else -FORGETS) * step
		if level <= 0.0:
			mind.erase(index)
			continue
		mind[index] = level
		if stirred <= 0.0 or room < 2 or level < _patience.get_or_add(index, randf_range(PATIENCE.x, PATIENCE.y)):
			continue
		var many := mini(room, ceili(floorf(PackLife.living(packs[index]) + 0.001) * SHARE))
		if many < 2:
			mind[index] = minf(level, PATIENCE.y)
			continue
		mind.erase(index)
		_patience.erase(index)
		room -= many
		going.append({"pack": index, "cause": why, "n": many})
	for cause: int in _noises.get(whose, {}).keys():
		_noises[whose][cause][1] -= step
		if _noises[whose][cause][1] <= 0.0:
			_noises[whose].erase(cause)
	return going


## A pack that nobody has near them sets out as one group. It is only a distance until it gets near.
func set_out(whose: int, base: Node3D, going: Dictionary, many: int) -> void:
	var pack: Dictionary = packs[going["pack"]]
	PackLife.take(pack, going["n"])
	var off: Vector3 = pack["at"] - base.core_at()
	groups.append({"whose": whose, "pack": going["pack"], "cause": going["cause"], "n": many, "took": going["n"], "gap": Vector2(off.x, off.z).length(), "side": atan2(off.z, off.x), "lost": 0.0})


## All who are on their way, for whoever runs the zombies next. A push of a night's horde also says
## who is in it, as one number each.
func told() -> Array:
	return groups.map(func(group: Dictionary) -> Array:
		var row := [group["whose"], group["pack"], group["cause"], group["n"], group["took"], roundi(group["gap"]), snappedf(group["side"], 0.01)]
		if group.has("who"):
			row.append(group["who"].map(func(one: Array) -> int: return int(one[0]) * TOLD_KINDS + int(one[1])))
		return row)


## Another game ran the zombies until now, and this is what it last said. Those who were on their
## way to a base that is gone are back where they came from.
func adopt(rows: Variant, standing: Dictionary) -> void:
	if rows is not Array:
		return
	for row: Variant in (rows as Array).slice(0, MOST_GROUPS):
		if row is not Array or (row as Array).size() not in [7, 8] or not (row as Array).slice(0, 7).all(ClanPass.number) or int(row[1]) < 0 or int(row[1]) >= packs.size():
			continue
		groups.append({
			"whose": int(row[0]), "pack": int(row[1]), "cause": clampi(int(row[2]), 0, Cause.size() - 1), "n": clampi(int(row[3]), 1, MOST_IN_GROUP),
			"took": clampf(float(row[4]), 0.0, MOST_IN_GROUP), "gap": clampf(float(row[5]), 0.0, 999.0), "side": clampf(float(row[6]), -TAU, TAU), "lost": 0.0,
		})
		if (row as Array).size() == 8:
			groups[-1]["who"] = _told_who(row[7])
		if not standing.has(int(row[0])):
			send_home(groups[-1])


static func _told_who(told: Variant) -> Array:
	if told is not Array or not (told as Array).all(ClanPass.number):
		return []
	return (told as Array).slice(0, MOST_IN_GROUP).map(func(one: Variant) -> Array:
		var number := maxi(0, int(one))
		return [clampi(number / TOLD_KINDS, 0, Zombie.Kind.BRUTE), clampi(number % TOLD_KINDS, 0, Zombie.Variants.NAMES.size() - 1)])


## They walk. Those who have not heard or seen anything for a while go home again.
func walk(whose: int, base: Node3D, step: float, wanted: bool) -> void:
	var given := signals(whose, base)
	for group: Dictionary in groups.duplicate():
		if group["whose"] != whose:
			continue
		if group["cause"] == Cause.SIEGE:
			group["gap"] = maxf(0.0, group["gap"] - PACE * step)  # Nothing makes these turn back.
			continue
		var hears: bool = wanted and given.values().any(func(reach: float) -> bool: return reach >= group["gap"])
		group["lost"] = 0.0 if hears else group["lost"] + step
		if group["lost"] > TURNS_BACK:
			send_home(group)
			continue
		group["gap"] = maxf(0.0, group["gap"] - PACE * step)


func send_home(group: Dictionary) -> void:
	PackLife.give_back(packs[group["pack"]], group["took"])
	groups.erase(group)


func coming(whose: int) -> int:
	var sum := 0
	for group in groups:
		sum += int(group["n"]) if group["whose"] == whose else 0
	return sum


func forget(whose: int) -> void:
	for group: Dictionary in groups.duplicate():
		if group["whose"] == whose:
			send_home(group)
	heed.erase(whose)
	_noises.erase(whose)


static func any_kind() -> int:
	var roll := randf()
	return Zombie.Kind.RUNNER if roll < 0.12 else Zombie.Kind.BRUTE if roll > 0.95 else Zombie.Kind.WALKER


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
