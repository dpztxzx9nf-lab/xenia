class_name WorldStimuli
extends RefCounted
## What zombies can hear and see from afar: noises that fade in a few seconds, burning flares,
## and beams of light. Whoever makes one reports it here, and zombie.gd asks a few times a
## second. It is all shared state in one game. What others have to hear of goes out by `told`, see
## coop/shared_noise.gd.
##
## Every place is a scene position. When the open world's floating origin moves, `shift` moves
## these along with it.

## HUM is a machine that keeps running, GLOW a lamp or a fire that stays where it is, TOOLS
## somebody at work, RADIO an unmuted handheld set, BREAKER a power breaker thrown home,
## KLAXON the alarm of a vault, and DECOY a thrown rock, can or noisemaker.
enum Kind { FOOTSTEP, SWING, ENGINE, GUNSHOT, HORN, FLARE, CRASH, HOWL, HUM, GLOW, TOOLS, RADIO, BREAKER, KLAXON, DECOY }

## A higher number always wins. Between equals, the louder one does.
const PRIORITY := {Kind.FOOTSTEP: 1, Kind.SWING: 1, Kind.ENGINE: 2, Kind.GUNSHOT: 3, Kind.CRASH: 3, Kind.HOWL: 3, Kind.HORN: 4, Kind.FLARE: 5, Kind.HUM: 2, Kind.GLOW: 2, Kind.TOOLS: 1, Kind.RADIO: 1, Kind.BREAKER: 3, Kind.KLAXON: 4, Kind.DECOY: 2}
## From here up, it can pull a zombie off someone it is already after.
const LURES: int = PRIORITY[Kind.HORN]
## Seconds that a noise is remembered.
const HOLD := {Kind.FOOTSTEP: 1.2, Kind.SWING: 1.2, Kind.ENGINE: 1.5, Kind.GUNSHOT: 5.0, Kind.HORN: 7.0, Kind.FLARE: 20.0, Kind.CRASH: 5.0, Kind.HOWL: 7.0, Kind.HUM: 1.5, Kind.GLOW: 1.5, Kind.TOOLS: 1.5, Kind.RADIO: 1.4, Kind.BREAKER: 5.0, Kind.KLAXON: 2.0, Kind.DECOY: 6.5}
## How much of its usual reach each still has with one that plays dead. A howl loses nothing.
const STIRS := {
	Kind.FOOTSTEP: 0.375, Kind.SWING: 0.4, Kind.ENGINE: 0.35, Kind.GUNSHOT: 0.42, Kind.CRASH: 0.42,
	Kind.HORN: 0.5, Kind.FLARE: 0.35, Kind.HOWL: 1.0, Kind.HUM: 0.4, Kind.GLOW: 0.45, Kind.TOOLS: 0.4,
	Kind.RADIO: 0.4, Kind.BREAKER: 0.9, Kind.KLAXON: 1.0, Kind.DECOY: 0.45,
}
## How far each kind carries, as a share of its radius, at noon and at midnight. A lamp is lost in
## daylight and seen for miles in the dark, and still night air carries sound. Anything not listed
## goes by NOISE_CARRY. A howl is already made keener by whoever hears it.
const CARRY := {Kind.GLOW: Vector2(0.3, 1.55), Kind.FLARE: Vector2(1.0, 1.5), Kind.HOWL: Vector2.ONE}
const NOISE_CARRY := Vector2(1.0, 1.25)
const MOST_SOUNDS := 40
const ALARMS: Array[Kind] = [Kind.GUNSHOT, Kind.CRASH]
const BEAM_STALE := 0.5  # A lamp that stops reporting is off.
## What a wall, a pane and a vehicle leave of a noise on the far side.
const MUFFLE_WALL := 0.40
const MUFFLE_GLASS := 0.85
const MUFFLE_VEHICLE := 0.70
const MUFFLE_NEAR := 0.45  # A hit this close to either end is the floor or the thing itself.

const HORN_RADIUS := 90.0
const HOWL_RADIUS := 70.0
const RADIO_RADIUS := 13.0
const BREAKER_RADIUS := 18.0
const BREAKER_HUM_RADIUS := 7.0
const KLAXON_RADIUS := 80.0
const ENGINE_RADIUS := Vector2(40.0, 65.0)  # Pulling away gently, and flat out.
const PRONE_RADIUS := 1.6
const CREEP_RADIUS := 3.0
const WALK_RADIUS := 12.0
const RUN_RADIUS := 18.0
const JUMP_RADIUS := 18.0
const SWING_RADIUS := 10.0
const QUIET_RADIUS := 18.0
const PISTOL_RADIUS := 55.0
const RIMFIRE_RADIUS := 26.0
const CARBINE_RADIUS := 65.0
const RIFLE_RADIUS := 75.0
const GUN_RADIUS := {
	"glock": PISTOL_RADIUS, "m18": PISTOL_RADIUS, "staccato": PISTOL_RADIUS, "m1911": PISTOL_RADIUS, "deagle": PISTOL_RADIUS, "revolver": PISTOL_RADIUS,
	"uzi": CARBINE_RADIUS, "mpx": CARBINE_RADIUS, "mp5": CARBINE_RADIUS, "aug": CARBINE_RADIUS, "tavor": CARBINE_RADIUS, "mp7": CARBINE_RADIUS, "rattler": CARBINE_RADIUS, "m4": CARBINE_RADIUS,
	"mossberg": 78.0, "mac1014": 78.0, "spas12": 78.0, "sawed_off": 80.0, "pipe_shotgun": 80.0, "svch": 80.0, "galil": RIFLE_RADIUS, "mcx_spear": 80.0, "ksg": 78.0, "vss": 25.0, "mp9": CARBINE_RADIUS, "honeybadger": 50.0, "lever3030": 78.0, "mini14": RIFLE_RADIUS, "ruger22": RIMFIRE_RADIUS, "bolt": 80.0, "lmg_tan": 80.0,
	"cal50": 85.0, "rpg": 85.0, "m79": 60.0, "mgl": 60.0, "crossbow": 12.0, "bow": 6.0, "chainsaw": 45.0, "flamethrower": 60.0,
}


class Stimulus:
	var kind := Kind.FOOTSTEP
	var position := Vector3.ZERO
	var goal := Vector3.ZERO  # Where it sends whoever hears it: its own place, but for a howl.
	var radius := 0.0
	var priority := 0
	var heard_at := 0.0
	var until := 0.0
	var source := 0  # The instance id of whatever made it, or 0.


class Beam:
	var origin := Vector3.ZERO
	var forward := Vector3.FORWARD
	var reach := 0.0
	var angle_cos := 1.0
	var seen_at := 0.0
	var exclude: Array[RID] = []  # What the light comes from, so that does not block it.


## The weather, told every frame by whichever WorldWeather is running. Without one it is dry,
## quiet and clear.
const RAIN_HUSH := 0.35  # The share of a footstep's reach that a downpour swallows.
const THUNDER_HUSH := 0.75  # And that a clap right overhead takes from a shot.
static var rain := 0.0
static var thunder := 0.0
static var sight := 1.0  # How far zombies see, as a share of clear weather.

## Optional. Called with a place, returns true where noises and lights draw nobody: the camp.
static var hushed: Callable
## 0 by day and 1 at full night. Only a world with an hour of its own sets it.
static var darkness := 0.0
## Optional. Called with a place, returns true under the ground, where it is always night.
static var buried: Callable
## Optional. Called with every noise and everything that burns: its kind, place, radius and seconds,
## and what burns there, or 0.
static var told: Callable

static var _sounds: Array[Stimulus] = []
static var _lures: Dictionary[int, Stimulus] = {}
static var _beams: Dictionary[int, Beam] = {}
static var _skipped := 0.0
static var _smokes: Array[Smoke] = []


## Forget everything, between scenes and between checks.
static func reset() -> void:
	_sounds.clear()
	_lures.clear()
	_beams.clear()
	_smokes.clear()
	hushed = Callable()
	buried = Callable()
	told = Callable()
	darkness = 0.0
	_skipped = 0.0
	clear_weather()


static func clear_weather() -> void:
	rain = 0.0
	thunder = 0.0
	sight = 1.0


## How dark it is at a place, from 0 to 1.
static func gloom_at(spot: Vector3) -> float:
	return 1.0 if darkness < 1.0 and buried.is_valid() and bool(buried.call(spot)) else darkness


## How much of its usual reach a footstep has in this rain.
static func step_scale() -> float:
	return 1.0 - RAIN_HUSH * clampf(rain, 0.0, 1.0)


## And a shot, under this thunder.
static func shot_scale() -> float:
	return 1.0 - THUNDER_HUSH * clampf(thunder, 0.0, 1.0)


static func now() -> float:
	return Time.get_ticks_msec() * 0.001 + _skipped


## For checks: let this many seconds pass at once.
static func skip(seconds: float) -> void:
	_skipped += seconds


static func shift(by: Vector3) -> void:
	for noise in _sounds:
		noise.position += by
		noise.goal += by
	for lure: Stimulus in _lures.values():
		lure.position += by
		lure.goal += by
	for beam: Beam in _beams.values():
		beam.origin += by
	for cloud in _smokes:
		cloud.at += by


# Smoke

const SMOKE_WIDE := 4.6  # Metres from the middle of a cloud to its edge.
const SMOKE_FOR := 20.0
const MOST_SMOKES := 32
const SMOKE_GROWS := 2.5  # Seconds until it stands,
const SMOKE_THINS := 4.0  # and that it takes to go at the end.
const SMOKE_HIDES := 1.5  # Metres of it that nobody sees through.


## A cloud that nobody sees through. They expect to find nobody in it, and cannot tell.
class Smoke:
	var at: Vector3
	var since: float

	func wide() -> float:
		return SMOKE_WIDE * WorldStimuli.smoke_share(WorldStimuli.now() - since)


## How much of its full width a cloud has at this age, from 0 to 1.
static func smoke_share(age: float) -> float:
	return clampf(age / SMOKE_GROWS, 0.0, 1.0) ** 0.5 * clampf((SMOKE_FOR - age) / SMOKE_THINS, 0.0, 1.0) if age >= 0.0 else 0.0


static func smoke(at: Vector3) -> Smoke:
	_smokes = _smokes.filter(func(old: Smoke) -> bool: return now() - old.since < SMOKE_FOR)
	if _smokes.size() >= MOST_SMOKES:
		_smokes.pop_front()
	var cloud := Smoke.new()
	cloud.at = at
	cloud.since = now()
	_smokes.append(cloud)
	return cloud


## Whether a cloud lies between these two places, or around one of them.
static func in_smoke(from: Vector3, to: Vector3) -> bool:
	if _smokes.is_empty():
		return false
	var way := to - from
	var long := way.length()
	if long < 0.01:
		return false
	way /= long
	for cloud in _smokes:
		var wide := cloud.wide()
		if wide < 0.5:
			continue
		var along := (cloud.at - from).dot(way)
		var off := (from + way * along).distance_squared_to(cloud.at)
		if off >= wide * wide:
			continue
		var half := sqrt(wide * wide - off)
		if minf(along + half, long) - maxf(along - half, 0.0) >= SMOKE_HIDES:
			return true
	return false


# Noises

## A noise that carries `radius` metres. Another of the same kind from the same source replaces
## the last one, so a burst of fire is one noise that moves with the shooter.
static func sound(kind: Kind, at: Vector3, radius: float, by: Object = null) -> Stimulus:
	if radius <= 0.0 or not at.is_finite() or _is_hushed(at):
		return null
	var time := now()
	var source := by.get_instance_id() if by else 0
	var slot: Stimulus = null
	var oldest: Stimulus = null
	for noise in _sounds:
		if noise.until <= time or (source != 0 and noise.source == source and noise.kind == kind):
			slot = noise
			break
		if not _may_replace(kind, noise):
			continue
		if oldest == null or noise.priority < oldest.priority or (noise.priority == oldest.priority and noise.heard_at < oldest.heard_at):
			oldest = noise
	if slot == null and _sounds.size() < MOST_SOUNDS:
		slot = Stimulus.new()
		_sounds.append(slot)
	if slot == null:
		if oldest == null:
			return null
		slot = oldest
	_fill(slot, kind, at, radius, time, float(HOLD[kind]), source)
	if told.is_valid():
		told.call(kind, at, radius, float(HOLD[kind]), 0)
	return slot


## A shot, or the swing of a hand weapon. `share` is what a better suppressor leaves of the radius.
static func gunshot(weapon: String, at: Vector3, quiet: bool, by: Object = null, loud := false, share := 1.0) -> void:
	if Weapons.is_melee(weapon):
		sound(Kind.SWING, at, gun_radius(weapon, quiet, loud), by)
	else:
		sound(Kind.GUNSHOT, at, gun_radius(weapon, quiet, loud) * shot_scale() * share, by)


static func gun_radius(weapon: String, quiet := false, loud := false) -> float:
	if weapon == "" or Weapons.is_melee(weapon):
		return SWING_RADIUS
	var reach: float = GUN_RADIUS.get(weapon, RIFLE_RADIUS)
	if quiet:
		# A suppressor cuts the attraction radius by about 60%.
		return reach * 0.40
	if loud:
		return reach * 1.18
	return reach


static func footstep(at: Vector3, crouching: bool, sprinting: bool, by: Object = null, prone := false) -> void:
	var reach := PRONE_RADIUS if prone else (CREEP_RADIUS if crouching else (RUN_RADIUS if sprinting else WALK_RADIUS))
	sound(Kind.FOOTSTEP, at, reach * step_scale() * SkillTrees.modifier("footstep_noise_mult") * SkillTrees.soft_steps, by)


## A jump or a landing. As loud as a sprint, so idle infected and patrols hear it.
static func jumped(at: Vector3, by: Object = null) -> void:
	sound(Kind.FOOTSTEP, at, JUMP_RADIUS * step_scale() * SkillTrees.modifier("footstep_noise_mult") * SkillTrees.soft_steps, by)


## A thrown rock, can or wind-up noisemaker striking the ground.
static func decoy(at: Vector3, radius: float, by: Object = null) -> void:
	sound(Kind.DECOY, at, radius, by)


static func horn(at: Vector3, by: Object = null) -> void:
	sound(Kind.HORN, at, HORN_RADIUS, by)


## Whether a full list may drop a noise to make room for a new one of this kind. The world's
## hums and glows fill every slot and keep refreshing, so a radio would never be heard. A radio
## may take an ambient hum or glow, and those may not take a radio back.
static func _may_replace(kind: Kind, noise: Stimulus) -> bool:
	if kind in [Kind.HUM, Kind.GLOW] and noise.kind == Kind.RADIO:
		return false
	if kind == Kind.RADIO and noise.kind in [Kind.HUM, Kind.GLOW]:
		return true
	return noise.priority <= int(PRIORITY[kind])


## An unmuted handheld radio. Close stealth quarters only; earpiece and off emit nothing.
static func radio(at: Vector3, radius := RADIO_RADIUS, by: Object = null) -> void:
	sound(Kind.RADIO, at, radius, by)


## Glass, planks or a door giving way. As pressing as a shot, though it carries less far.
static func crash(at: Vector3, radius: float, by: Object = null) -> void:
	sound(Kind.CRASH, at, radius, by)


## A howler's scream. It is heard from where the howler stands, and sends them to `prey`.
static func howl(at: Vector3, prey: Vector3, radius := HOWL_RADIUS, by: Object = null) -> void:
	var scream := sound(Kind.HOWL, at, radius, by)
	if scream:
		scream.goal = prey


## A heavy breaker thrown home, and the circuit it wakes humming after it.
static func breaker(at: Vector3, by: Object = null) -> void:
	sound(Kind.BREAKER, at, BREAKER_RADIUS, by)
	hum(at, by)


static func hum(at: Vector3, by: Object = null) -> void:
	sound(Kind.HUM, at, BREAKER_HUM_RADIUS, by)


## A vault's alarm. It is soon forgotten, so whoever sounds it keeps on sounding it.
static func klaxon(at: Vector3, by: Object = null) -> void:
	sound(Kind.KLAXON, at, KLAXON_RADIUS, by)


## `effort` goes from 0, just rolling, to 1, flat out. `loud` is less than 1 behind a big muffler.
static func engine(at: Vector3, effort: float, by: Object = null, loud := 1.0) -> void:
	sound(Kind.ENGINE, at, lerpf(ENGINE_RADIUS.x, ENGINE_RADIUS.y, clampf(effort, 0.0, 1.0)) * loud, by)


## Stop everything that this source is making, in this very moment: a machine that is switched off.
static func silence(by: Object) -> void:
	var source := by.get_instance_id()
	for noise in _sounds:
		if noise.source == source:
			noise.until = -INF


## Fills `into` with the shots, the crashes and the burning flares of just now, for the compass.
## The list is the caller's own, so that asking makes nothing new.
static func recent_alarms(into: Array[Stimulus]) -> void:
	into.clear()
	var time := now()
	for noise in _sounds:
		if noise.until > time and noise.kind in ALARMS:
			into.append(noise)
	for id in _lures:
		if _lures[id].until > time:
			into.append(_lures[id])


# Flares

## Something that burns until it is dropped or `seconds` have gone by.
static func lure(id: int, at: Vector3, radius: float, seconds: float) -> void:
	if _is_hushed(at):
		_lures.erase(id)
		return
	if not _lures.has(id):
		_lures[id] = Stimulus.new()
	_fill(_lures[id], Kind.FLARE, at, radius, now(), seconds, id)
	if told.is_valid():
		told.call(Kind.FLARE, at, radius, seconds, id)


static func drop_lure(id: int) -> void:
	_lures.erase(id)


# Beams

## A lamp reports this every frame while it is lit. `angle` is from the middle to the edge, in radians.
static func beam(id: int, origin: Vector3, forward: Vector3, reach: float, angle: float, exclude: Array[RID] = []) -> void:
	if _is_hushed(origin):
		_beams.erase(id)
		return
	var lamp: Beam = _beams.get(id)
	if lamp == null:
		lamp = Beam.new()
		_beams[id] = lamp
	lamp.origin = origin
	lamp.forward = forward.normalized()
	lamp.reach = reach
	lamp.angle_cos = cos(angle)
	lamp.seen_at = now()
	lamp.exclude = exclude


static func end_beam(id: int) -> void:
	_beams.erase(id)


static func has_beam(id: int) -> bool:
	return _beams.has(id) and now() - _beams[id].seen_at <= BEAM_STALE


## The nearest lamp whose cone covers this spot, or null. Walls are for the caller to check.
static func beam_on(spot: Vector3) -> Beam:
	var best: Beam = null
	var best_gap := INF
	var time := now()
	for lamp: Beam in _beams.values():
		if time - lamp.seen_at > BEAM_STALE:
			continue
		var out := spot - lamp.origin
		var gap := out.length()
		if gap < best_gap and gap <= lamp.reach and out.dot(lamp.forward) >= gap * lamp.angle_cos:
			best = lamp
			best_gap = gap
	return best


# Asking

## How many metres this one carries at this hour.
static func reach_of(what: Stimulus) -> float:
	return what.radius * carry(what.kind)


static func carry(kind: Kind) -> float:
	var span: Vector2 = CARRY.get(kind, NOISE_CARRY)
	return lerpf(span.x, span.y, darkness)


## What this place gives away: how many metres the furthest light and the furthest noise carry from
## among those made within `within` metres of it. What zombies do themselves is not counted.
static func signature(at: Vector3, within: float) -> Dictionary:
	var light := 0.0
	var noise := 0.0
	var time := now()
	for what: Stimulus in _sounds + _lures.values():
		if what.until <= time or what.kind == Kind.HOWL or what.position.distance_to(at) > within:
			continue
		if what.kind == Kind.GLOW or what.kind == Kind.FLARE:
			light = maxf(light, reach_of(what))
		else:
			noise = maxf(noise, reach_of(what))
	for lamp: Beam in _beams.values():
		if time - lamp.seen_at <= BEAM_STALE and lamp.origin.distance_to(at) <= within:
			light = maxf(light, lamp.reach)
	return {"light": light, "noise": noise}


## What draws the most attention at this spot, or null when nothing carries that far. The result
## is reused later, so copy what you need from it. `keen` stretches how far it hears.
## `world` muffles noises that have to come through a wall. Lights are left as they are.
static func strongest(ear: Vector3, least_priority := 0, keen := 1.0, world: World3D = null) -> Stimulus:
	var best: Stimulus = null
	var best_score := -INF
	var time := now()
	for noise in _sounds:
		var score := _score(noise, ear, time, least_priority, keen if noise.kind != Kind.GLOW else 1.0, world)
		if score > best_score:
			best_score = score
			best = noise
	for lamp: Stimulus in _lures.values():
		var score := _score(lamp, ear, time, least_priority, 1.0, world)
		if score > best_score:
			best_score = score
			best = lamp
	return best


## What would rouse one that plays dead at this spot, or null. `keen` stretches how far it hears.
static func rousing(ear: Vector3, keen := 1.0, world: World3D = null) -> Stimulus:
	var best: Stimulus = null
	var time := now()
	for i in _sounds.size() + _lures.size():
		var what: Stimulus = _sounds[i] if i < _sounds.size() else _lures.values()[i - _sounds.size()]
		var reach := what.radius * float(STIRS[what.kind]) * maxf(keen, carry(what.kind))
		if world != null and what.kind != Kind.GLOW and what.kind != Kind.FLARE:
			reach *= muffling(ear, what.position, world)
		if what.until > time and ear.distance_to(what.position) <= reach \
				and (best == null or what.priority > best.priority):
			best = what
	return best


## How much of a noise still reaches `ear` from `at`. Open air is 1. A wall takes most of it.
static func muffling(ear: Vector3, at: Vector3, world: World3D) -> float:
	if world == null:
		return 1.0
	var space := world.direct_space_state
	if space == null:
		return 1.0
	var from := ear + Vector3.UP * 1.4
	var to := at + Vector3.UP * 1.0
	var skip: Array[RID] = []
	var share := 1.0
	for i in 3:
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, skip)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return share
		var struck: Vector3 = hit["position"]
		var what := hit["collider"] as Node
		# Floors, the listener, and other bodies are not walls.
		if struck.distance_to(from) < MUFFLE_NEAR or struck.distance_to(to) < MUFFLE_NEAR \
				or what is CharacterBody3D or (hit["normal"] as Vector3).y > 0.7:
			skip.append(hit["rid"])
			from = struck + (to - from).normalized() * 0.08
			continue
		if what != null and what.is_in_group(&"glass_panes"):
			share *= MUFFLE_GLASS
		elif what != null and what.is_in_group(&"vehicles"):
			share *= MUFFLE_VEHICLE
		else:
			share *= MUFFLE_WALL
		skip.append(hit["rid"])
		from = struck + (to - from).normalized() * 0.08
	return share


## Live noises, for the globe heatmaps and other readers. The array is a copy.
static func listed_sounds() -> Array[Stimulus]:
	return _sounds.duplicate()


## How many noises and flares are still going.
static func count() -> int:
	var time := now()
	var live := 0
	for noise in _sounds:
		live += int(noise.until > time)
	for burning: Stimulus in _lures.values():
		live += int(burning.until > time)
	return live


# The priority, plus how loud it is here, from 0 at the edge to 1 at the source.
static func _score(what: Stimulus, ear: Vector3, time: float, least: int, keen: float, world: World3D = null) -> float:
	if what.until <= time or what.priority < least:
		return -INF
	var gap := ear.distance_to(what.position)
	var reach := reach_of(what) * keen
	if world != null and what.kind != Kind.GLOW and what.kind != Kind.FLARE:
		reach *= muffling(ear, what.position, world)
	if reach <= 0.05:
		return -INF
	# Inverse falloff: close noises stay loud, far ones fade faster than a straight line.
	var loud := 1.0 - gap / reach
	loud *= loud
	return -INF if gap > reach else what.priority + 0.99 * loud


static func _fill(slot: Stimulus, kind: Kind, at: Vector3, radius: float, time: float, seconds: float, source: int) -> void:
	slot.kind = kind
	slot.position = at
	slot.goal = at
	slot.radius = radius
	slot.priority = PRIORITY[kind]
	slot.heard_at = time
	slot.until = time + seconds
	slot.source = source


static func _is_hushed(at: Vector3) -> bool:
	return hushed.is_valid() and bool(hushed.call(at))
