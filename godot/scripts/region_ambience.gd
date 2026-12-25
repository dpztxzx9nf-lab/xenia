extends Node
## What each region of the open world sounds like. Every region has a looping bed that fades
## into the next around their shared border, and a few sounds that come now and then from
## real places, such as the hangar or the lighthouse.
##
## Everything plays on the Effects bus, so the player's volume and night mix apply.
## A game without a screen has nobody to hear it, and gets nothing.

const Regions := preload("res://scripts/world_regions.gd")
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
	{"region": Regions.HOME_ID, "clip": "town_creak", "every": Vector2(16, 38), "from": ["town", "gas", "barn"], "reach": 110.0, "high": 3.0, "size": 14.0, "db": -17.0},
	{"region": Regions.DESERT_ID, "clip": "vane_ring", "every": Vector2(8, 19), "from": ["desert_hangar", "desert_tower"], "reach": 150.0, "high": 12.0, "size": 20.0, "db": -15.0},
	{"region": Regions.HARBOR_ID, "clip": "hull_creak", "every": Vector2(10, 24), "from": ["freighter", "container_port", "shed_4"], "reach": 170.0, "high": 4.0, "size": 24.0, "db": -14.0},
	{"region": Regions.HARBOR_ID, "clip": "foghorn", "every": Vector2(48, 95), "from": ["lighthouse"], "reach": 1200.0, "high": 20.0, "size": 260.0, "db": -23.0},
	{"region": Regions.HARBOR_ID, "clip": "gulls", "every": Vector2(13, 34), "from": [], "reach": 0.0, "high": 15.0, "size": 18.0, "db": -19.0},
]

var levels: Dictionary = {}  # Region id -> how loud its bed is now, from 0 to 1.
var _zone: Node3D
var _player: Node3D
var _beds: Dictionary = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _waits: Array[float] = []
var _places: Dictionary = {}
var _clock := randf() * 100.0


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
	if Regions.live:
		for id: String in Regions.Live.SOUND_SPOTS:
			_places[id] = Regions.Live.flat(Regions.Live.SOUND_SPOTS[id])
	else:
		for region in Regions.all():
			for place: Dictionary in region["pois"]:
				_places[place["id"]] = place["at"]
	set_process(true)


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
	var mix := shares(Vector2(here.x, here.z))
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
		bed.volume_db = linear_to_db(levels[id]) + BEDS[id]["db"] + BEDS[id]["gust"] * wind
		if not bed.playing:
			bed.play(randf() * bed.stream.get_length())
	for i in ACCENTS.size():
		if mix[ACCENTS[i]["region"]] < OPEN_ENOUGH:
			continue
		_waits[i] -= delta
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
