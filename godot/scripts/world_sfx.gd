extends Node

## Foley, hit feedback, course cues and world audio. Weapon shots and reloads stay in gun_audio.gd.

const FOLDER := "res://audio/sfx/"
## Made by make_soundscape.py in that folder.
const SOUNDSCAPE := "res://audio/soundscape/"
const ZOMBIE_FOLDER := "res://assets/audio/zombies/"
const POOL_3D := 18
const POOL_2D := 8
const POOL_MOVES := 10
const POOL_FEET := 6  # The players' own steps, which no crowd can cut off.
const PITCH_MIN := 0.93
const PITCH_MAX := 1.07
const GROAN_GAP_MS := 420
const GROAN_VOICES := 3
const GROAN_REACH := 34.0
const GROAN_NEAR := 13.0  # Closer than this, one more may groan, and sooner after the last.
## Other people's steps carry further than your own: they are news.
const OTHERS_REACH := 30.0
const STEP_LEAST := 0.55
## Metres from one step to the next: crouching, walking, sprinting, as player.gd has them.
const STRIDES := [1.28, 1.72, 2.08]
## What comes from behind the listener loses some edge, and what is behind a wall loses most of it.
const BEHIND := &"Behind"
const WALLED := &"Walled"
const WALLED_DB := -4.0
const WALL_NEAR := 0.7  # Struck this close to the sound, it was the thing itself or its floor.
const HARD_FLOORS: Array[String] = ["concrete", "metal", "wood", "gravel"]
const FAR_SHOT_FROM := 200.0
const FAR_SHOT_REACH := 1100.0
const FAR_SHOT_AT := 40.0
const IMPACT_GAP_MS := 35
const SHELL_GAP_MS := 28
const SURFACE_VOICES := 6
const MIX := 22050
const AMBIENCE_DB := -24.0
# The open world has its own, in region_ambience.gd.
const OUTDOOR_SCENES: Array[String] = []

const CLIPS := [
	"ambience_field", "gunsmith_snap", "impact_dirt", "impact_steel", "pickup_item", "shell_clink",
	"swing_heavy", "swing_light", "ui_click", "ui_hover", "armor_kevlar", "armor_helmet", "armor_break",
	"melee_swing_light", "melee_swing_heavy", "melee_hit_blade", "melee_hit_wood_bat",
	"melee_hit_metal_crowbar", "melee_hit_axe_chop",
]

## Sounds heard often enough to need several takes. Whoever plays one never gets the same take twice running.
const TAKES := {
	"step_dirt": 5, "step_grass": 5, "step_concrete": 5, "step_metal": 5, "step_wood": 5,
	"step_gravel": 5, "step_sand": 5, "step_snow": 5, "step_water": 5,
	"land_gravel": 2, "land_sand": 2, "land_snow": 2, "land_water": 2,
	"land_dirt": 2, "land_grass": 2, "land_concrete": 2, "land_metal": 2, "land_wood": 2, "jump": 2,
	"impact_flesh": 4, "impact_headshot": 3,
	"zombie_groan": 5, "zombie_aggro": 3, "zombie_death": 3, "zombie_hurt": 4, "zombie_howl": 2, "zombie_shuffle": 5,
	"zombie_scrape": 5, "zombie_idle": 4, "zombie_sleep": 3, "zombie_lunge": 3, "far_shots": 5,
	"mark_hit": 3, "mark_headshot": 3, "mark_armor": 3, "mark_crack": 3, "mark_kill": 2,
	"shell_hull": 3,
}

## What a player's own shot did. Each has a voice to itself, so full-auto fire can neither cut one
## off nor pile them up: loudness in dB, and the shortest gap in ms, which joins the pellets of a shell.
const MARKS := {
	"hit": {"db": -3.2, "gap": 28},
	"headshot": {"db": -2.2, "gap": 55},
	"armor": {"db": -3.5, "gap": 45},
	"crack": {"db": -2.5, "gap": 90},
	"kill": {"db": -2.0, "gap": 90},
}

const COURSE_CUES := [
	"course_count", "course_go", "course_gate", "course_ahead", "course_behind", "course_fault",
	"course_finish", "course_expired", "medal_bronze", "medal_silver", "medal_gold",
]
const COURSE_DB := -10.0

## What the ground of a map is made of, where nothing on the ground itself says so.
const MAP_FLOORS := {}

## What sets each kind of zombie apart, and what its armor does: loudness in dB, how far it
## is heard, how far it carries, and the shortest gap in ms before any other may do the same,
## so a crowd stays readable. "moves" have their own voices and never cut a shot or a scream.
const ZOMBIE_CUES := {
	"howler_shriek": {"db": -13.0, "reach": 90.0, "size": 16.0, "gap": 200},
	"lurker_snarl": {"db": -7.0, "reach": 42.0, "size": 9.0, "gap": 150},
	"fresh_breath": {"db": -9.0, "reach": 22.0, "size": 5.0, "gap": 170, "moves": true},
	"fresh_gasp": {"db": -6.0, "reach": 28.0, "size": 6.0, "gap": 400},
	"step_dirt": {"db": -13.0, "reach": 20.0, "size": 4.2, "gap": 75, "moves": true},
	"crawler_drag": {"db": -9.0, "reach": 20.0, "size": 4.5, "gap": 110, "moves": true},
	"zombie_shuffle": {"db": -13.0, "reach": 22.0, "size": 4.2, "gap": 70, "moves": true},
	"zombie_scrape": {"db": -13.0, "reach": 24.0, "size": 4.2, "gap": 70, "moves": true},
	"zombie_idle": {"db": -10.0, "reach": 16.0, "size": 4.0, "gap": 380, "moves": true},
	"zombie_sleep": {"db": -12.0, "reach": 10.0, "size": 3.2, "gap": 700, "moves": true},
	"zombie_lunge": {"db": -5.0, "reach": 26.0, "size": 7.0, "gap": 110},
	"zombie_hurt": {"db": -9.0, "reach": 36.0, "size": 8.0, "gap": 180},
	"leg_cripple": {"db": -5.0, "reach": 42.0, "size": 8.0, "gap": 80},
	"flanker_rustle": {"db": -12.0, "reach": 16.0, "size": 4.0, "gap": 90, "moves": true},
	"plate_ricochet": {"db": -7.0, "reach": 54.0, "size": 9.0, "gap": 70},
	"plate_crack": {"db": -4.0, "reach": 50.0, "size": 9.0, "gap": 40},
	"plate_shatter": {"db": -2.0, "reach": 64.0, "size": 11.0, "gap": 40},
}

## No screen means no one to hear: a server, or an automated check. Nothing is loaded then.
var silent := DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server") \
		or "--dedicated" in OS.get_cmdline_user_args()
var _streams: Dictionary = {}
var _takes: Dictionary = {}
var _last_take: Dictionary = {}
var _marks: Dictionary = {}
var _course: Array[AudioStreamPlayer] = []
var _next_course := 0
var _pool_feet: Array[AudioStreamPlayer3D] = []
var _next_foot := 0
var _stride := 1.0
var _pool_moves: Array[AudioStreamPlayer3D] = []
var _next_move := 0
var _cue_ms: Dictionary = {}
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_2d: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_2d := 0
var _ambience: AudioStreamPlayer
var _ambience_wanted := false
var _last_groan_ms := -10000
var _wall_ray := PhysicsRayQueryParameters3D.new()
var _last_impact_ms := -10000
var _last_shell_ms := -10000
var _surface_clips: Dictionary = {}
var _pool_surface: Array[AudioStreamPlayer3D] = []
var _next_surface := 0
var _casing_clips: Dictionary = {}
var _scene_path := ""


func _ready() -> void:
	if silent:
		set_process(false)
		return
	guard_mix()
	_build_ears()
	_load_clips()
	_build_pools()
	_warm_surface()
	_ambience = AudioStreamPlayer.new()
	_ambience.name = "FieldAmbience"
	_ambience.bus = effects_bus()
	_ambience.volume_db = AMBIENCE_DB
	add_child(_ambience)
	set_process(true)


func _process(_delta: float) -> void:
	_sync_ambience()


## The two ways a voice can reach the player other than straight from in front. Both run into
## the effects, so the player's volume and the night mix still decide how loud they are.
func _build_ears() -> void:
	for named: StringName in [BEHIND, WALLED]:
		if AudioServer.get_bus_index(named) >= 0:
			continue
		var bus := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, named)
		AudioServer.set_bus_send(bus, effects_bus())
		if named == BEHIND:
			var shelf := AudioEffectHighShelfFilter.new()
			shelf.cutoff_hz = 1100.0
			shelf.gain = 0.42
			AudioServer.add_bus_effect(bus, shelf)
		else:
			var wall := AudioEffectLowPassFilter.new()
			wall.cutoff_hz = 600.0
			wall.db = AudioEffectFilter.FILTER_12DB
			AudioServer.add_bus_effect(bus, wall)
			AudioServer.set_bus_volume_db(bus, WALLED_DB)


## Which way a sound from there comes to the player's ears. One ray, asked once as it starts.
func ear_bus(at: Vector3) -> StringName:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return effects_bus()
	var ear := camera.global_position
	_wall_ray.from = ear
	_wall_ray.to = at
	_wall_ray.collision_mask = 1
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(_wall_ray)
	if not hit.is_empty() and (hit["position"] as Vector3).distance_to(at) > WALL_NEAR:
		return WALLED
	return BEHIND if (at - ear).normalized().dot(-camera.global_basis.z) < -0.2 else effects_bus()


## Metres from the ear, or none where nothing listens.
func _gap(at: Vector3) -> float:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position.distance_to(at) if camera else 0.0


## A ceiling on the effects and one on the whole mix, so that no crowd of sounds can clip. They come
## after the player's volume settings and the night mix, and do nothing until something is too loud.
func guard_mix() -> void:
	for wanted: Array in [["Effects", -1.5], ["Master", -1.0]]:
		var bus := AudioServer.get_bus_index(wanted[0])
		var title := "Xenia %s Safety" % wanted[0]
		if bus < 0 or range(AudioServer.get_bus_effect_count(bus)).any(
				func(i: int) -> bool: return AudioServer.get_bus_effect(bus, i).resource_name == title):
			continue
		var limiter := AudioEffectHardLimiter.new()
		limiter.resource_name = title
		limiter.ceiling_db = wanted[1]
		AudioServer.add_bus_effect(bus, limiter)


## The sound by that name, or one of its takes.
func _pick(clip: String) -> AudioStream:
	if not _takes.has(clip):
		return _streams.get(clip)
	var takes: Array = _takes[clip]
	var last: int = _last_take.get(clip, -1)
	var next := randi() % takes.size()
	if next == last:
		next = (next + 1) % takes.size()
	_last_take[clip] = next
	return takes[next]


func play_3d(clip: String, at: Vector3, volume_db: float = -8.0, max_distance: float = 42.0, unit_size: float = 8.0) -> AudioStreamPlayer3D:
	if silent:
		return null
	var stream := _pick(clip)
	if stream == null:
		return null
	var voice := _take_3d()
	voice.bus = effects_bus()
	_start_3d(voice, stream, at, volume_db, max_distance, unit_size)
	return voice


## A sound worked out by the game itself rather than loaded.
func play_made(stream: AudioStream, at: Vector3, volume_db: float, max_distance: float, unit_size: float, pitch := 1.0) -> void:
	if not silent and stream:
		var voice := _take_3d()
		voice.bus = effects_bus()
		_start_3d(voice, stream, at, volume_db, max_distance, unit_size)
		voice.pitch_scale *= pitch


func _start_3d(voice: AudioStreamPlayer3D, stream: AudioStream, at: Vector3, volume_db: float, max_distance: float, unit_size: float) -> void:
	voice.stream = stream
	voice.global_position = at
	voice.max_distance = max_distance
	voice.unit_size = unit_size
	voice.volume_db = volume_db + randf_range(-1.4, 1.1)
	voice.pitch_scale = randf_range(PITCH_MIN, PITCH_MAX)
	voice.play()


func play_2d(clip: String, volume_db: float = -10.0, bus: StringName = &"Effects") -> void:
	if silent:
		return
	var stream := _pick(clip)
	if stream == null:
		return
	var voice := _take_2d()
	voice.stream = stream
	voice.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	voice.volume_db = volume_db + randf_range(-1.1, 0.8)
	voice.pitch_scale = randf_range(PITCH_MIN, PITCH_MAX)
	voice.play()


func play_ui(selecting: bool) -> void:
	play_2d("ui_click" if selecting else "ui_hover", -14.0 if selecting else -18.0, &"UI")


func play_pickup(at: Vector3 = Vector3.ZERO) -> void:
	if at == Vector3.ZERO:
		play_2d("pickup_item", -9.0)
	else:
		play_3d("pickup_item", at, -8.0, 28.0, 6.0)


func play_footstep(at: Vector3, surface: String, pace: float, crouching: bool, sprinting: bool) -> void:
	var gain := -13.5
	if crouching:
		gain = -20.5
	elif sprinting:
		gain = lerpf(-11.5, -9.5, smoothstep(5.8, 10.0, pace))
	gain += lerpf(-3.0, 0.0, smoothstep(0.55, 2.0, pace))
	# Nobody lands evenly on both feet, and a faster foot lands sharper.
	_stride = -_stride
	_tread("step_", surface, at, gain, 22.0, 4.2, lerpf(0.96, 1.05, smoothstep(0.8, 10.0, pace)) + 0.018 * _stride)


## A step of anybody but the player: a friend, a raider. It says where they are.
func other_step(at: Vector3, surface: String, pace: float, crouching: bool, sprinting: bool) -> void:
	if silent or _gap(at) > OTHERS_REACH:
		return
	var gain := -18.0 if crouching else (-7.0 if sprinting else -10.5)
	_other_tread("step_", surface, at, gain, lerpf(0.96, 1.05, smoothstep(0.8, 10.0, pace)))


func other_land(at: Vector3, fall_speed: float, surface: String) -> void:
	if not silent and _gap(at) <= OTHERS_REACH:
		_other_tread("land_", surface, at, lerpf(-11.0, -6.0, smoothstep(2.4, 8.5, fall_speed)), 1.0)


func _other_tread(what: String, surface: String, at: Vector3, volume_db: float, pitch: float) -> void:
	var clip := what + surface
	var voice := _take_move()
	voice.bus = ear_bus(at + Vector3.UP * 0.4)
	_start_3d(voice, _pick(clip if _takes.has(clip) else what + "dirt"), at, volume_db, OTHERS_REACH, 4.6)
	voice.pitch_scale = pitch * randf_range(0.97, 1.03)


## The steps of someone whose feet nobody else counts. Give back what it returns the next time.
func walk(walked: float, at: Vector3, pace: float, delta: float, crouching: bool, sprinting: bool) -> float:
	if silent or pace < STEP_LEAST:
		return 0.0
	walked += pace * delta
	var stride: float = STRIDES[0 if crouching else (2 if sprinting else 1)]
	if walked < stride:
		return walked
	if _gap(at) <= OTHERS_REACH:
		other_step(at, ground_at(at), pace, crouching, sprinting)
	return fmod(walked, stride)


## Gunfire too far off for the gun's own sound: from the right way, and as faint as it is far.
func far_shots(at: Vector3, burst := true) -> bool:
	var camera := get_viewport().get_camera_3d()
	if silent or camera == null:
		return false
	var way := at - camera.global_position
	var gap := way.length()
	if gap < FAR_SHOT_FROM or gap > FAR_SHOT_REACH:
		return false
	var now := Time.get_ticks_msec()
	if now - int(_cue_ms.get("far_shots", -10000)) < 260:
		return false
	_cue_ms["far_shots"] = now
	var voice := _take_move()
	voice.bus = effects_bus()
	# Put close by, so that the loudness is only what is worked out here.
	_start_3d(voice, _pick("far_shots") if burst else _takes["far_shots"][0], camera.global_position + way / gap * FAR_SHOT_AT,
			lerpf(-13.0, -25.0, inverse_lerp(FAR_SHOT_FROM, FAR_SHOT_REACH, gap)), 0.0, FAR_SHOT_AT)
	return true


func play_jump(at: Vector3) -> void:
	_tread("", "jump", at, -18.0, 18.0, 4.0, 1.0)


func play_land(at: Vector3, fall_speed: float, surface: String = "dirt") -> void:
	var weight := smoothstep(2.4, 8.5, fall_speed)
	_tread("land_", surface, at, lerpf(-16.0, -9.0, weight), 26.0, 5.0, lerpf(1.06, 0.94, weight))


func _tread(what: String, surface: String, at: Vector3, volume_db: float, reach: float, size: float, pitch: float) -> void:
	if silent:
		return
	var clip := what + surface
	if not _takes.has(clip):
		clip = what + "dirt"
	_next_foot = (_next_foot + 1) % POOL_FEET
	var voice := _pool_feet[_next_foot]
	_start_3d(voice, _pick(clip), at, volume_db, reach, size)
	voice.pitch_scale = pitch * randf_range(0.97, 1.03)


func play_melee_swing(kind: String, at: Vector3) -> void:
	var heavy := kind in ["crowbar", "baseball_bat", "fire_axe"]
	play_3d("melee_swing_heavy" if heavy else "melee_swing_light", at, -5.0 if heavy else -8.0, 22.0, 5.0)


func play_melee_hit(kind: String, at: Vector3) -> void:
	var clip := "melee_hit_blade"
	match kind:
		"baseball_bat":
			clip = "melee_hit_wood_bat"
		"crowbar", "iron_club":
			clip = "melee_hit_metal_crowbar"
		"camp_hatchet", "fire_axe":
			clip = "melee_hit_axe_chop"
		"combat_knife", "machete":
			clip = "melee_hit_blade"
	play_3d(clip, at, -6.2, 28.0, 6.0)


func play_impact(kind: String, at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_impact_ms < IMPACT_GAP_MS:
		return
	_last_impact_ms = now
	match kind:
		"steel", "metal":
			_play_surface("metal", at, -7.0, 56.0, 10.0)
		"wood":
			_play_surface("wood", at, -9.0, 38.0, 7.0)
		"concrete":
			_play_surface("concrete", at, -8.5, 42.0, 8.0)
		"asphalt":
			_play_surface("asphalt", at, -8.2, 44.0, 8.0)
		"glass":
			_play_surface("glass", at, -7.4, 48.0, 9.0)
		"grass":
			_play_surface("grass", at, -12.0, 30.0, 6.0)
		"flesh":
			play_3d("impact_flesh", at, -5.5, 38.0, 7.0)
		"kevlar":
			play_3d("armor_kevlar", at, -5.0, 44.0, 8.0)
			zombie_cue("plate_ricochet", at)
		"helmet":
			play_3d("armor_helmet", at, -6.0, 52.0, 9.0)
			zombie_cue("plate_ricochet", at)
		"headshot":
			play_3d("impact_headshot", at, -6.5, 42.0, 7.5)
		_:
			_play_surface("dirt", at, -11.0, 36.0, 7.0)


## An empty case landing. A plastic hull knocks instead of ringing, and a fat case sounds lower.
func play_shell(at: Vector3, hull: bool = false, girth: float = 0.005, again: bool = false) -> void:
	if silent:
		return
	var now := Time.get_ticks_msec()
	if now - _last_shell_ms < SHELL_GAP_MS:
		return
	_last_shell_ms = now
	var ground := _shell_surface(at)
	var clip := _casing_clip(hull, ground, again)
	var voice := _take_surface()
	_start_3d(voice, clip, at, (-16.5 if hull else -18.5) - (6.0 if again else 0.0), 16.0, 3.4)
	voice.pitch_scale *= (1.0 if hull else clampf(pow(0.005 / maxf(girth, 0.001), 0.35), 0.72, 1.10)) * (1.08 if again else 1.0)


func surface_clip(kind: String) -> AudioStreamWAV:
	return _surface_stream(kind)


func casing_clip(hull: bool = false, ground: String = "concrete") -> AudioStreamWAV:
	return _casing_clip(hull, ground, false)


func zombie_groan(at: Vector3) -> bool:
	if silent:
		return false
	# One out of earshot must not use up the turn of one that is close.
	var gap := _gap(at)
	if gap > GROAN_REACH:
		return false
	var near := gap < GROAN_NEAR
	var now := Time.get_ticks_msec()
	if now - _last_groan_ms < (GROAN_GAP_MS >> 1 if near else GROAN_GAP_MS):
		return false
	var groaning := 0
	for voice in _pool_3d:
		if voice.playing and voice.stream in _takes["zombie_groan"]:
			groaning += 1
	if groaning >= GROAN_VOICES + int(near):
		return false
	_last_groan_ms = now
	_dead_voice("zombie_groan", at, -11.0, GROAN_REACH, 8.0)
	return true


func zombie_aggro(at: Vector3) -> void:
	_dead_voice("zombie_aggro", at, -12.0, 40.0, 9.0)


func zombie_death(at: Vector3) -> void:
	_dead_voice("zombie_death", at, -7.5, 42.0, 9.0)


func _dead_voice(clip: String, at: Vector3, volume_db: float, reach: float, size: float) -> void:
	if silent or _gap(at) > reach:
		return
	var bus := ear_bus(at)
	var voice := _take_3d()
	voice.bus = bus
	_start_3d(voice, _pick(clip), at, volume_db, reach, size)


## The foot of an infected comes down: dragged, or set down as a runner's. It takes on the floor.
func zombie_step(at: Vector3, dragged: bool) -> bool:
	var cue := "zombie_shuffle" if dragged else "step_dirt"
	if silent or not _may_cue(cue, at):
		return false
	var ground := ground_at(at)
	if dragged and ground in HARD_FLOORS:
		_cue_ms[cue] = Time.get_ticks_msec()  # They share one turn, or a crowd on concrete never waits.
		return _say_cue("zombie_scrape", "zombie_scrape", at)
	if dragged and ground != "water":
		return _say_cue(cue, cue, at)
	return _say_cue(cue, "step_" + ground, at)


## One of ZOMBIE_CUES. Says whether it was played: nothing out of earshot takes up a voice.
func zombie_cue(cue: String, at: Vector3) -> bool:
	if silent or not (_streams.has(cue) or _takes.has(cue)):
		return false
	return _may_cue(cue, at) and _say_cue(cue, cue, at)


func _may_cue(cue: String, at: Vector3) -> bool:
	var spec: Dictionary = ZOMBIE_CUES[cue]
	return Time.get_ticks_msec() - int(_cue_ms.get(cue, -10000)) >= int(spec["gap"]) and _gap(at) <= float(spec["reach"])


func _say_cue(cue: String, clip: String, at: Vector3) -> bool:
	var spec: Dictionary = ZOMBIE_CUES[cue]
	_cue_ms[cue] = Time.get_ticks_msec()
	var bus := ear_bus(at + Vector3.UP * 0.4)
	var voice := _take_move() if spec.has("moves") else _take_3d()
	voice.bus = bus
	_start_3d(voice, _pick(clip), at, spec["db"], spec["reach"], spec["size"])
	return true


## The scream that calls the others: the long howl underneath, a torn human voice on top.
func zombie_howl(at: Vector3) -> void:
	_dead_voice("zombie_howl", at, -3.0, 90.0, 16.0)
	zombie_cue("howler_shriek", at)


## A plate or helmet gives way: it splits first, and later breaks off.
func armor_broke(at: Vector3, off: bool) -> void:
	zombie_cue("plate_shatter" if off else "plate_crack", at)
	play_3d("armor_break", at, -8.0 if off else -14.0, 46.0, 9.0)


## One of MARKS: the player's own shot landed. Modes and the player both report the same shot; it is heard once.
## Off unless the player turns hit sounds on: the body that was hit is heard either way.
func mark(kind: String) -> void:
	if silent or not Settings.get_value("hit_sounds"):
		return
	var spec: Dictionary = MARKS[kind]
	var now := Time.get_ticks_msec()
	if now - int(_cue_ms.get(kind, -10000)) < int(spec["gap"]):
		return
	_cue_ms[kind] = now
	var voice: AudioStreamPlayer = _marks[kind]
	voice.stream = _pick("mark_" + kind)
	voice.volume_db = float(spec["db"]) + randf_range(-0.8, 0.4)
	voice.pitch_scale = randf_range(0.98, 1.02)
	voice.play()


## The player's own shot met a head.
func headshot_tick() -> void:
	mark("headshot")


## One of COURSE_CUES, for the open-world trial courses. They are tuned to each other, so nothing varies them.
func play_course(cue: String) -> void:
	if silent or not _streams.has(cue):
		return
	_next_course = (_next_course + 1) % _course.size()
	var voice := _course[_next_course]
	voice.stream = _streams[cue]
	voice.volume_db = COURSE_DB
	voice.play()


func surface_under(body: CharacterBody3D) -> String:
	if body == null:
		return "dirt"
	var up := body.up_direction if body.up_direction.length() > 0.1 else Vector3.UP
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		if hit.get_normal().dot(up) < 0.45:
			continue
		var found := _classify(hit.get_collider(), body.global_position, hit.get_collider_shape())
		if found != "":
			return found
	return ground_at(body.global_position, up, body.collision_mask, [body.get_rid()])


## What the floor under a pair of feet is made of.
func ground_at(at: Vector3, up := Vector3.UP, mask := 1, skip: Array[RID] = []) -> String:
	var world := get_viewport().get_world_3d() if is_inside_tree() else null
	if world and world.direct_space_state:
		var from := at + up * 0.35
		var ray := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - up * 1.4, mask, skip))
		if not ray.is_empty():
			var body := ray["collider"] as CollisionObject3D
			var shape: Object = null
			if body and body.get_shape_owners().size() > 0:
				shape = body.shape_owner_get_owner(body.shape_find_owner(ray["shape"]))
			var found := _classify(ray["collider"], at, shape)
			if found != "":
				return found
	return _open_world_surface(at)


## `shape` is the part of the collider that was touched: one body can have floors of all kinds.
func _classify(collider: Variant, at: Vector3, shape: Object = null) -> String:
	if collider == null or not (collider is Node):
		return ""
	if shape and shape.has_meta(&"tread"):
		return shape.get_meta(&"tread")
	var node := collider as Node
	var named := 0  # The body and what holds it. Further out is a whole place, such as Timber Lodge.
	while node:
		for group in ["step_grass", "step_wood", "step_metal", "step_concrete", "step_dirt"]:
			if node.is_in_group(group):
				return group.trim_prefix("step_")
		var label := String(node.name).to_lower() if named < 2 else ""
		named += 1
		if "grass" in label:
			return "grass"
		if "wood" in label or "timber" in label or "plank" in label or "board" in label:
			return "wood"
		if "metal" in label or "steel" in label or "vehicle" in label or "buggy" in label or "container" in label:
			return "metal"
		if "concrete" in label or "asphalt" in label or "pave" in label or "tarmac" in label:
			return "concrete"
		if "dirt" in label or "soil" in label or "earth" in label:
			return "dirt"
		var made: Script = node.get_script()
		if made and MAP_FLOORS.has(made.resource_path.get_file()):
			return MAP_FLOORS[made.resource_path.get_file()]
		node = node.get_parent()
	return _open_world_surface(at)


func _open_world_surface(at: Vector3) -> String:
	var scene := get_tree().current_scene if get_tree() else null
	if scene == null or not ("zone" in scene) or scene.zone == null:
		return "dirt"
	var zone: Node = scene.zone
	if zone.has_method("ground_kind"):
		return zone.ground_kind(at)
	if zone.has_method("is_paved") and zone.is_paved(at) or zone.has_method("on_deck") and zone.on_deck(Vector2(at.x, at.z)):
		return "concrete"
	if zone.has_method("footstep_surface"):
		return String(zone.footstep_surface(at))
	return "dirt"


func _load_clips() -> void:
	for clip_name: String in CLIPS:
		var path := FOLDER + clip_name + ".wav"
		if not ResourceLoader.exists(path):
			continue
		var stream := load(path)
		if stream is AudioStreamWAV and clip_name == "ambience_field":
			var wav := stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
		if stream:
			_streams[clip_name] = stream
	for clip_name: String in TAKES:
		_takes[clip_name] = range(1, TAKES[clip_name] + 1).map(
				func(i: int) -> AudioStream: return load("%s%s_%d.wav" % [SOUNDSCAPE, clip_name, i]))
	for cue: String in COURSE_CUES:
		_streams[cue] = load(SOUNDSCAPE + cue + ".wav")
	for clip_name: String in ZOMBIE_CUES:
		if not _takes.has(clip_name):
			_streams[clip_name] = load(ZOMBIE_FOLDER + clip_name + ".wav")


func _build_pools() -> void:
	for i in POOL_3D + POOL_MOVES + POOL_FEET:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "WorldSfx3D_%d" % i
		voice.bus = effects_bus()
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.attenuation_filter_cutoff_hz = 4200.0
		voice.attenuation_filter_db = -18.0
		voice.max_db = 0.0
		voice.panning_strength = 1.7 if i < POOL_3D + POOL_MOVES else 0.85  # Half of this reaches the ears.
		add_child(voice)
		(_pool_3d if i < POOL_3D else (_pool_moves if i < POOL_3D + POOL_MOVES else _pool_feet)).append(voice)
	for i in SURFACE_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "WorldSfxSurface_%d" % i
		voice.bus = effects_bus()
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.max_db = 0.0
		add_child(voice)
		_pool_surface.append(voice)
	for i in POOL_2D:
		var voice := AudioStreamPlayer.new()
		voice.name = "WorldSfx2D_%d" % i
		voice.bus = effects_bus()
		add_child(voice)
		_pool_2d.append(voice)
	for kind: String in MARKS:
		_marks[kind] = AudioStreamPlayer.new()
		_marks[kind].name = "Mark" + kind.capitalize()
		_marks[kind].bus = effects_bus()
		add_child(_marks[kind])
	for i in 3:
		var voice := AudioStreamPlayer.new()
		voice.name = "Course_%d" % i
		voice.bus = effects_bus()
		add_child(voice)
		_course.append(voice)


func _take_3d() -> AudioStreamPlayer3D:
	for i in POOL_3D:
		var index := (_next_3d + i) % POOL_3D
		if not _pool_3d[index].playing:
			_next_3d = (index + 1) % POOL_3D
			return _pool_3d[index]
	var stolen := _pool_3d[_next_3d]
	_next_3d = (_next_3d + 1) % POOL_3D
	stolen.stop()
	return stolen


func _take_move() -> AudioStreamPlayer3D:
	for voice in _pool_moves:
		if not voice.playing:
			return voice
	_next_move = (_next_move + 1) % POOL_MOVES
	return _pool_moves[_next_move]


func _take_2d() -> AudioStreamPlayer:
	for i in POOL_2D:
		var index := (_next_2d + i) % POOL_2D
		if not _pool_2d[index].playing:
			_next_2d = (index + 1) % POOL_2D
			return _pool_2d[index]
	var stolen := _pool_2d[_next_2d]
	_next_2d = (_next_2d + 1) % POOL_2D
	stolen.stop()
	return stolen


func effects_bus() -> StringName:
	return &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"


func _play_surface(kind: String, at: Vector3, volume_db: float, reach: float, size: float) -> void:
	if silent:
		return
	_start_3d(_take_surface(), _surface_stream(kind), at, volume_db, reach, size)


func _take_surface() -> AudioStreamPlayer3D:
	if _pool_surface.is_empty():
		for i in SURFACE_VOICES:
			var voice := AudioStreamPlayer3D.new()
			voice.name = "WorldSfxSurface_%d" % i
			voice.bus = effects_bus()
			add_child(voice)
			_pool_surface.append(voice)
	for i in SURFACE_VOICES:
		var index := (_next_surface + i) % SURFACE_VOICES
		if not _pool_surface[index].playing:
			_next_surface = (index + 1) % SURFACE_VOICES
			return _pool_surface[index]
	var stolen := _pool_surface[_next_surface]
	_next_surface = (_next_surface + 1) % SURFACE_VOICES
	stolen.stop()
	return stolen


func _warm_surface() -> void:
	for kind in ["metal", "wood", "concrete", "asphalt", "glass", "dirt", "grass"]:
		_surface_stream(kind)
	_casing_clip(false, "concrete", false)
	_casing_clip(true, "dirt", false)


func _surface_stream(kind: String) -> AudioStreamWAV:
	var look := kind if kind in ["metal", "wood", "concrete", "asphalt", "glass", "dirt", "grass"] else "dirt"
	if not _surface_clips.has(look):
		_surface_clips[look] = _make_surface(look)
	return _surface_clips[look]


func _casing_clip(hull: bool, ground: String, again: bool) -> AudioStreamWAV:
	var key := "%s_%s_%s" % ["hull" if hull else "brass", ground, "again" if again else "first"]
	if not _casing_clips.has(key):
		_casing_clips[key] = _make_casing(hull, ground, again)
	return _casing_clips[key]


func _shell_surface(at: Vector3) -> String:
	var space := get_viewport().get_world_3d().direct_space_state if get_viewport() and get_viewport().get_world_3d() else null
	if space:
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.12, at - Vector3.UP * 0.8, 1)
		var ray := space.intersect_ray(query)
		if not ray.is_empty():
			var found := _classify(ray.get("collider"), at)
			if found != "":
				return found
	return _open_world_surface(at)


func _make_surface(kind: String) -> AudioStreamWAV:
	var plan := {
		"metal": {"long": 0.28, "tones": [[1980.0, 0.34, 12.0], [3260.0, 0.16, 16.0], [240.0, 0.22, 20.0]], "noise": [0.28, 0.10, 70.0]},
		"wood": {"long": 0.20, "tones": [[188.0, 0.48, 16.0], [430.0, 0.18, 24.0]], "noise": [0.52, 0.38, 50.0]},
		"concrete": {"long": 0.18, "tones": [[230.0, 0.34, 18.0], [1380.0, 0.14, 32.0]], "noise": [0.62, 0.18, 56.0]},
		"asphalt": {"long": 0.16, "tones": [[270.0, 0.28, 20.0], [1640.0, 0.16, 36.0]], "noise": [0.66, 0.14, 62.0]},
		"glass": {"long": 0.30, "tones": [[3420.0, 0.22, 16.0], [4580.0, 0.14, 18.0], [2740.0, 0.10, 14.0]], "noise": [0.58, 0.05, 40.0]},
		"dirt": {"long": 0.16, "tones": [[88.0, 0.34, 18.0]], "noise": [0.62, 0.72, 36.0]},
		"grass": {"long": 0.15, "tones": [[74.0, 0.24, 20.0]], "noise": [0.56, 0.80, 32.0]},
	}
	var spec: Dictionary = plan[kind]
	var count := int(float(spec["long"]) * MIX)
	var wave := PackedFloat32Array()
	wave.resize(count)
	for tone: Array in spec["tones"]:
		var pitch: float = tone[0]
		var loud: float = tone[1]
		var fade := exp(-float(tone[2]) / MIX)
		var turn := 0.0
		for i in count:
			wave[i] += sin(turn) * loud
			turn += TAU * pitch / MIX
			loud *= fade
			if loud < 0.0004:
				break
	var dice := RandomNumberGenerator.new()
	dice.seed = 70 + kind.hash()
	var noise: Array = spec["noise"]
	var held := 0.0
	var n_loud: float = noise[0]
	var dull: float = noise[1]
	var n_fade := exp(-float(noise[2]) / MIX)
	for i in count:
		held = lerpf(dice.randf_range(-1.0, 1.0), held, dull)
		wave[i] += held * n_loud
		n_loud *= n_fade
	return _wav_from(wave)


func _make_casing(hull: bool, ground: String, again: bool) -> AudioStreamWAV:
	var hard := ground in ["metal", "concrete", "asphalt"]
	var seconds := 0.16 if again else 0.12
	var count := int(seconds * MIX)
	var wave := PackedFloat32Array()
	wave.resize(count)
	var dice := RandomNumberGenerator.new()
	dice.seed = 19 + ground.hash() + int(hull) * 7 + int(again)
	var ping := 0.0 if hull else (2480.0 if hard else 1640.0)
	var thud := 180.0 if hull else (420.0 if hard else 140.0)
	var held := 0.0
	for i in count:
		var t := float(i) / float(MIX)
		held = lerpf(dice.randf_range(-1.0, 1.0), held, 0.2 if hull else 0.08)
		var ring := 0.0 if hull else sin(t * ping * TAU) * exp(-t * (18.0 if hard else 26.0)) * 0.34
		var knock := sin(t * thud * TAU) * exp(-t * 28.0) * (0.42 if hull else 0.22)
		var grit := held * exp(-t * (22.0 if hard else 16.0)) * (0.28 if hard else 0.40)
		wave[i] = ring + knock + grit
	return _wav_from(wave)


func _wav_from(wave: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(wave.size() * 2)
	var peak := 0.0
	for sample in wave:
		peak = maxf(peak, absf(sample))
	var gain := minf(1.0, 0.9 / maxf(peak, 0.001))
	for i in wave.size():
		bytes.encode_s16(i * 2, int(wave[i] * gain * minf(float(wave.size() - i) / 80.0, 1.0) * 32767.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = MIX
	made.data = bytes
	return made


func _sync_ambience() -> void:
	if _ambience == null:
		return
	var tree := get_tree()
	var scene := tree.current_scene if tree else null
	var path := scene.scene_file_path if scene else ""
	if path == _scene_path and _ambience_wanted == (path in OUTDOOR_SCENES):
		if _ambience_wanted and not _ambience.playing and _streams.has("ambience_field"):
			_ambience.play()
		return
	_scene_path = path
	_ambience_wanted = path in OUTDOOR_SCENES
	if _ambience_wanted and _streams.has("ambience_field"):
		_ambience.stream = _streams["ambience_field"]
		_ambience.volume_db = AMBIENCE_DB
		if not _ambience.playing:
			_ambience.play()
	elif _ambience.playing:
		_ambience.stop()
