extends Node
## What each region of the open world sounds like. Every region has a looping bed that fades
## into the next around their shared border, and a few sounds that come now and then from
## real places, such as the hangar or the lighthouse.
##
## Over the beds lies the country itself: wind as strong as the weather's, crickets after dark,
## songbirds by day, owls and coyotes by night, and now and then the gunfire of a raider squad
## that really is somewhere over there.
##
## Everything plays on the Ambient bus, so the player's volume and night mix apply.
## A game without a screen has nobody to hear it, and gets nothing.

const Regions := preload("res://scripts/world_regions.gd")
const Box := preload("res://scripts/audio/sound_box.gd")
const FOLDER := "res://assets/audio/ambience/"
# How far either side of a border the beds change over. Shorter than the sky takes, or the
# town would still be heard in the middle of the narrow mountain pass.
const FADE_OUTSIDE := 60.0
const FADE_INSIDE := 70.0
const FADE := 2.0  # Seconds for a whole change, even after a respawn far away.
const SILENT := 0.001
const OPEN_ENOUGH := 0.35  # How much of a region must be heard before its places are.

## The loops all have the same loudness. "gust" is how far, in dB, the wind wanders on top.
const BEDS := {
	Regions.HOME_ID: {"clip": "town_bed", "db": -20.0, "gust": 2.0},
	Regions.PASS_ID: {"clip": "pass_bed", "db": -18.5, "gust": 3.5},
	Regions.DESERT_ID: {"clip": "desert_bed", "db": -18.5, "gust": 3.5},
	Regions.HARBOR_ID: {"clip": "harbor_bed", "db": -17.0, "gust": 1.5},
}

## "from" names places in world_regions.gd, and the nearest one within "reach" is used.
## Without it the sound comes from somewhere around the player. "size" is how far it carries.
const ACCENTS: Array[Dictionary] = [
	{"region": Regions.HOME_ID, "clip": "town_creak", "every": Vector2(16, 38), "from": ["town", "gas", "barn", "millbrook"], "reach": 140.0, "high": 3.0, "size": 14.0, "db": -17.0},
	{"region": Regions.PASS_ID, "clip": "town_creak", "every": Vector2(18, 42), "from": ["timber", "lookout", "cinder"], "reach": 160.0, "high": 4.0, "size": 16.0, "db": -18.0},
	{"region": Regions.DESERT_ID, "clip": "vane_ring", "every": Vector2(8, 19), "from": ["desert_hangar", "desert_tower", "gulch"], "reach": 170.0, "high": 12.0, "size": 20.0, "db": -15.0},
	{"region": Regions.HARBOR_ID, "clip": "hull_creak", "every": Vector2(10, 24), "from": ["freighter", "container_port", "shed_4", "city", "maple", "cove"], "reach": 190.0, "high": 4.0, "size": 24.0, "db": -14.0},
	{"region": Regions.HARBOR_ID, "clip": "foghorn", "every": Vector2(48, 95), "from": ["lighthouse"], "reach": 1200.0, "high": 20.0, "size": 260.0, "db": -23.0},
	{"region": Regions.HARBOR_ID, "clip": "gulls", "every": Vector2(13, 34), "from": [], "reach": 0.0, "high": 15.0, "size": 18.0, "db": -19.0},
]

const COUNTRY := "res://audio/soundscape/"
const AIR_WIND_DB := -13.0  # In a gale. See _tick_air for a breeze.
const AIR_NIGHT_DB := -17.0
const CALM := 2.5  # Metres a second of wind that nobody hears,
const GALE := 14.0  # and the most there is to hear, but for a blizzard,
const HOWL := 1.2  # which is so much louder still.
const BELOW_DB := -10.0  # The hollow air of a tunnel.
const UNDER_GROUND := 0.2  # What is left of the beds down there.
## How many crickets there are in each region.
const CRICKETS := {Regions.HOME_ID: 1.0, Regions.PASS_ID: 0.3, Regions.DESERT_ID: 0.55, Regions.HARBOR_ID: 0.6}
## Animals nobody sees. "hours" is 1 by day and -1 by night, "regions" how likely one is to call
## there, "ring" how far off it sits and "again" how many times more it may call from the same spot.
const CALLS: Array[Dictionary] = [
	{"clip": "bird", "takes": 5, "every": Vector2(7, 20), "hours": 1, "regions": {Regions.HOME_ID: 1.0, Regions.PASS_ID: 0.8, Regions.HARBOR_ID: 0.35, Regions.DESERT_ID: 0.12},
		"ring": Vector2(18, 48), "high": Vector2(4, 9), "size": 14.0, "db": -19.0, "again": 3, "gap": Vector2(2.2, 4.8)},
	{"clip": "owl", "takes": 2, "every": Vector2(35, 90), "hours": -1, "regions": {Regions.HOME_ID: 0.8, Regions.PASS_ID: 1.0, Regions.HARBOR_ID: 0.2},
		"ring": Vector2(35, 80), "high": Vector2(6, 11), "size": 26.0, "db": -17.0, "again": 1, "gap": Vector2(9, 16)},
	{"clip": "coyote", "takes": 2, "every": Vector2(60, 150), "hours": -1, "regions": {Regions.DESERT_ID: 1.0, Regions.HOME_ID: 0.25, Regions.PASS_ID: 0.2},
		"ring": Vector2(90, 170), "high": Vector2(2, 5), "size": 60.0, "db": -17.0, "again": 0, "gap": Vector2(1, 2)},
]
const LOOK_EVERY := 0.2
const GUNFIRE_EVERY := Vector2(50, 150)
const ANSWER_AFTER := Vector2(1.6, 5.0)

var levels: Dictionary = {}  # Region id -> how loud its bed is now, from 0 to 1.
var _zone: Node3D
var _player: Node3D
var _beds: Dictionary = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _waits: Array[float] = []
var _places: Dictionary = {}
var _clock := randf() * 100.0
var _mix: Dictionary = {}
var _look_wait := 0.0
var _wind: AudioStreamPlayer
var _night: AudioStreamPlayer
var _below: AudioStreamPlayer
var _songs: Array[Dictionary] = []  # One for each of CALLS: its voice, takes and what is left of its turn.
var _open := 1.0
var _dark := 0.0
var _wet := 0.0
var _blow := CALM
var _gunfire_wait := randf_range(20.0, GUNFIRE_EVERY.y)
var _volleys := 0
var _fired_from := Vector2.INF


func setup(zone: Node3D, player: Node3D) -> void:
	name = "RegionAmbience"
	_zone = zone
	_player = player


func _ready() -> void:
	set_process(false)
	if WorldSfx.silent or _zone == null or _player == null:
		return
	for id: String in BEDS:
		var bed := AudioStreamPlayer.new()
		bed.name = String(BEDS[id]["clip"]).to_pascal_case()
		bed.stream = load(FOLDER + BEDS[id]["clip"] + ".wav")
		bed.bus = WorldSfx.effects_bus()
		add_child(bed)
		_beds[id] = bed
		levels[id] = 0.0
	for accent in ACCENTS:
		var voice := AudioStreamPlayer3D.new()
		voice.name = String(accent["clip"]).to_pascal_case()
		voice.stream = load(FOLDER + accent["clip"] + ".wav")
		voice.bus = WorldSfx.effects_bus()
		voice.unit_size = accent["size"]
		voice.max_db = 0.0
		voice.panning_strength = 0.8
		add_child(voice)
		_voices.append(voice)
		_waits.append(randf_range(3.0, accent["every"].y))
	_wind = _air("air_wind")
	_night = _air("air_night")
	_below = _air("below", Box.loop("below_loop"))
	for beast in CALLS:
		var voice := AudioStreamPlayer3D.new()
		voice.name = String(beast["clip"]).to_pascal_case()
		voice.bus = WorldSfx.effects_bus()
		voice.unit_size = beast["size"]
		voice.max_db = 0.0
		voice.panning_strength = 0.9
		add_child(voice)
		_songs.append({"voice": voice, "wait": randf_range(2.0, beast["every"].y), "left": 0, "spot": Vector3.ZERO, "last": -1,
			"takes": range(1, int(beast["takes"]) + 1).map(func(i: int) -> AudioStream: return load("%s%s_%d.wav" % [COUNTRY, beast["clip"], i]))})
	if Regions.live:
		for id: String in Regions.Live.SOUND_SPOTS:
			_places[id] = Regions.Live.flat(Regions.Live.SOUND_SPOTS[id])
	else:
		for region in Regions.all():
			for place: Dictionary in region["pois"]:
				_places[place["id"]] = place["at"]
	set_process(true)


func _air(clip: String, made: AudioStream = null) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.name = clip.to_pascal_case()
	voice.stream = made if made else load(COUNTRY + clip + ".wav")
	voice.bus = WorldSfx.effects_bus()
	voice.volume_db = -60.0
	add_child(voice)
	return voice


## How much of each region belongs in the mix at a spot. The shares add up to 1.
static func shares(spot: Vector2) -> Dictionary:
	if Regions.live:
		return Regions.Live.shares(spot)
	var found := {}
	var away := 0.0
	for region in Regions.all():
		if not region["home"]:
			found[region["id"]] = smoothstep(-FADE_OUTSIDE, FADE_INSIDE, Regions.depth(region, spot))
			away += found[region["id"]]
	if away > 1.0:
		for id: String in found:
			found[id] /= away
	found[Regions.HOME_ID] = maxf(0.0, 1.0 - away)
	return found


func _process(delta: float) -> void:
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	_clock += delta
	var here := _zone.to_local(_player.global_position)
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_mix = shares(Vector2(here.x, here.z))
		_read_sky(here)
	var mix := _mix
	_tick_air(delta)
	_tick_calls(delta, here)
	_tick_gunfire(delta, here)
	# Two slow waves that never line up, so nobody hears the loops come round.
	var wind := 0.6 * sin(_clock * 0.37) + 0.4 * sin(_clock * 0.83 + 1.7)
	for id: String in _beds:
		var bed: AudioStreamPlayer = _beds[id]
		# The square root keeps the overall loudness steady halfway through a crossing.
		levels[id] = move_toward(levels[id], sqrt(mix[id]), delta / FADE)
		if levels[id] <= SILENT:
			if bed.playing:
				bed.stop()
			continue
		bed.volume_db = linear_to_db(levels[id] * lerpf(UNDER_GROUND, 1.0, _open)) + BEDS[id]["db"] + BEDS[id]["gust"] * wind
		if not bed.playing:
			bed.play(randf() * bed.stream.get_length())
	for i in ACCENTS.size():
		if mix[ACCENTS[i]["region"]] < OPEN_ENOUGH:
			continue
		_waits[i] -= delta * _open
		if _waits[i] <= 0.0:
			var every: Vector2 = ACCENTS[i]["every"]
			_waits[i] = randf_range(every.x, every.y)
			_sound(i, here)


func _sound(index: int, here: Vector3) -> void:
	var accent := ACCENTS[index]
	var flat := Vector2(here.x, here.z)
	var spot := flat + Vector2.from_angle(randf() * TAU) * randf_range(16.0, 34.0)
	if not accent["from"].is_empty():
		var nearest: float = accent["reach"]
		var found := false
		for id: String in accent["from"]:
			var gap := flat.distance_to(_places[id])
			if gap < nearest:
				nearest = gap
				spot = _places[id]
				found = true
		if not found:
			return
	var voice := _voices[index]
	voice.global_position = _zone.to_global(Vector3(spot.x, here.y + accent["high"], spot.y))
	voice.volume_db = accent["db"] + randf_range(-2.5, 1.0)
	voice.pitch_scale = randf_range(0.94, 1.05)
	voice.play()


# What the day and the weather are like right now. A zone without them has a mild afternoon.
func _read_sky(here: Vector3) -> void:
	var sky: WorldAtmosphere = _zone.get("atmosphere")
	if sky == null or sky.weather == null:
		return
	_open = 0.0 if _zone.has_method("is_underground") and _zone.is_underground(here) else 1.0
	_dark = sky.get_light_trigger_factor()
	_wet = clampf(maxf(sky.weather.part(RegionalWeather.Part.RAIN), sky.weather.part(RegionalWeather.Part.SNOW) * 0.7), 0.0, 1.0)
	_blow = sky.weather.part(RegionalWeather.Part.WIND)


func _tick_air(delta: float) -> void:
	var gust := 0.6 * sin(_clock * 0.29 + 0.8) + 0.4 * sin(_clock * 0.71)
	var blow := clampf(inverse_lerp(CALM, GALE, _blow + gust * 0.22 * _blow), 0.0, 1.0)
	_ease_air(_wind, sqrt(blow) * _open * (1.0 + HOWL * smoothstep(GALE, WorldWeather.BLIZZARD_WIND, _blow)), AIR_WIND_DB, delta)
	var crickets := 0.0
	for id: String in CRICKETS:
		crickets += CRICKETS[id] * float(_mix.get(id, 0.0))
	_ease_air(_night, crickets * smoothstep(0.35, 1.0, _dark) * (1.0 - _wet) * _open, AIR_NIGHT_DB, delta)
	_ease_air(_below, 1.0 - _open, BELOW_DB, delta)


func _ease_air(voice: AudioStreamPlayer, wanted: float, full_db: float, delta: float) -> void:
	var level := db_to_linear(voice.volume_db - full_db) if voice.playing else 0.0
	level = move_toward(level, wanted, delta / FADE)
	if level <= SILENT:
		if voice.playing:
			voice.stop()
		return
	voice.volume_db = linear_to_db(level) + full_db
	if not voice.playing:
		voice.play(randf() * voice.stream.get_length())


func _tick_calls(delta: float, here: Vector3) -> void:
	var hours := 1 if _dark < 0.25 else (-1 if _dark > 0.75 else 0)
	for i in CALLS.size():
		var beast := CALLS[i]
		var song := _songs[i]
		song["wait"] -= delta
		if song["wait"] > 0.0:
			continue
		if song["left"] > 0:
			song["left"] -= 1
		else:
			song["wait"] = randf_range(beast["every"].x, beast["every"].y)
			if beast["hours"] != hours or _open < 0.9 or _wet > 0.3:
				continue
			var chance := 0.0
			for id: String in beast["regions"]:
				chance += beast["regions"][id] * float(_mix.get(id, 0.0))
			if randf() > chance:
				continue
			var out := Vector2.from_angle(randf() * TAU) * randf_range(beast["ring"].x, beast["ring"].y)
			song["spot"] = here + Vector3(out.x, randf_range(beast["high"].x, beast["high"].y), out.y)
			song["left"] = randi_range(0, beast["again"])
			song["last"] = (int(song["last"]) + randi_range(1, song["takes"].size() - 1)) % song["takes"].size() if song["last"] >= 0 else randi() % song["takes"].size()
		if song["left"] > 0:
			song["wait"] = randf_range(beast["gap"].x, beast["gap"].y)
		else:
			song["wait"] = randf_range(beast["every"].x, beast["every"].y)
		_say(beast, song)


func _say(beast: Dictionary, song: Dictionary) -> void:
	var voice: AudioStreamPlayer3D = song["voice"]
	voice.stream = song["takes"][song["last"]]
	voice.global_position = _zone.to_global(song["spot"])
	voice.volume_db = beast["db"] + randf_range(-2.0, 1.0)
	voice.pitch_scale = randf_range(0.97, 1.03)
	voice.play()


# Raiders out of sight are a spot walking its route. Now and then that squad has shot at something.
func _tick_gunfire(delta: float, here: Vector3) -> void:
	_gunfire_wait -= delta
	if _gunfire_wait > 0.0:
		return
	if _volleys > 0:
		_volleys -= 1
	else:
		_gunfire_wait = randf_range(GUNFIRE_EVERY.x, GUNFIRE_EVERY.y)
		_fired_from = _squad_beyond(Vector2(here.x, here.z))
		if not _fired_from.is_finite() or _open < 0.9:
			return
		_volleys = randi_range(1, 3)
	WorldSfx.far_shots(_zone.to_global(Vector3(_fired_from.x, here.y, _fired_from.y)))
	_gunfire_wait = randf_range(ANSWER_AFTER.x, ANSWER_AFTER.y) if _volleys > 0 else randf_range(GUNFIRE_EVERY.x, GUNFIRE_EVERY.y)


## Where one of the squads is that are too far off to be in the scene, the nearer the likelier.
func _squad_beyond(here: Vector2) -> Vector2:
	var raiders := get_tree().get_first_node_in_group("raider_manager")
	if raiders == null or not raiders.leads():
		return Vector2.INF
	var found := Vector2.INF
	var best := 0.0
	for squad: RefCounted in raiders.squads:
		var gap: float = here.distance_to(squad.spot)
		if gap < WorldSfx.FAR_SHOT_FROM or gap > WorldSfx.FAR_SHOT_REACH or squad.roles.is_empty() or squad.rest > 0.0 or not squad.members.is_empty():
			continue
		var pull := randf() * (1.0 - gap / (WorldSfx.FAR_SHOT_REACH * 1.3))
		if pull > best:
			best = pull
			found = squad.spot
	return found
