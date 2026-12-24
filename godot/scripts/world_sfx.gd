extends Node

## Foley and world audio. Weapon shots and reloads stay in gun_audio.gd.

const FOLDER := "res://audio/sfx/"
const ZOMBIE_FOLDER := "res://assets/audio/zombies/"
const POOL_3D := 18
const POOL_2D := 8
const POOL_MOVES := 10
const PITCH_MIN := 0.93
const PITCH_MAX := 1.07
const GROAN_GAP_MS := 420
const GROAN_VOICES := 3
const IMPACT_GAP_MS := 35
const SHELL_GAP_MS := 28
const AMBIENCE_DB := -24.0
# The open world has its own, in region_ambience.gd.
const OUTDOOR_SCENES := [
	"res://scenes/gun_range.tscn",
]

const CLIPS := [
	"ambience_field", "gunsmith_snap", "impact_dirt", "impact_flesh", "impact_headshot",
	"impact_steel", "jump_land", "pickup_item", "shell_clink", "step_dirt", "step_grass",
	"step_metal", "step_wood", "swing_heavy", "swing_light", "ui_click", "ui_hover", "zombie_aggro", "zombie_death",
	"zombie_groan", "zombie_howl", "armor_kevlar", "armor_helmet", "armor_break",
	"shot_rifle_556", "shot_rifle_762", "shot_smg", "shot_pistol", "shot_revolver",
	"shot_shotgun", "shot_sniper", "shot_crossbow", "shot_suppressed",
	"reload_mag_out", "reload_mag_in", "dry_fire_click",
	"melee_swing_light", "melee_swing_heavy", "melee_hit_blade", "melee_hit_wood_bat",
	"melee_hit_metal_crowbar", "melee_hit_axe_chop",
]

## What sets each kind of zombie apart, and what its armor does: loudness in dB, how far it
## is heard, how far it carries, and the shortest gap in ms before any other may do the same,
## so a crowd stays readable. "moves" have their own voices and never cut a shot or a scream.
const ZOMBIE_CUES := {
	"howler_shriek": {"db": -7.0, "reach": 90.0, "size": 16.0, "gap": 200},
	"lurker_snarl": {"db": -7.0, "reach": 42.0, "size": 9.0, "gap": 150},
	"fresh_breath": {"db": -9.0, "reach": 22.0, "size": 5.0, "gap": 170, "moves": true},
	"fresh_gasp": {"db": -6.0, "reach": 28.0, "size": 6.0, "gap": 400},
	"step_dirt": {"db": -13.0, "reach": 20.0, "size": 4.2, "gap": 75, "moves": true},
	"crawler_drag": {"db": -9.0, "reach": 20.0, "size": 4.5, "gap": 110, "moves": true},
	"leg_cripple": {"db": -5.0, "reach": 42.0, "size": 8.0, "gap": 80},
	"flanker_rustle": {"db": -12.0, "reach": 16.0, "size": 4.0, "gap": 90, "moves": true},
	"plate_ricochet": {"db": -7.0, "reach": 54.0, "size": 9.0, "gap": 70},
	"plate_crack": {"db": -4.0, "reach": 50.0, "size": 9.0, "gap": 40},
	"plate_shatter": {"db": -2.0, "reach": 64.0, "size": 11.0, "gap": 40},
}
const TICK := "headshot_tick"
const TICK_GAP_MS := 60  # One tick for all the pellets of a shell.

## No screen means no one to hear: a server, or an automated check. Nothing is loaded then.
var silent := DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server") \
		or "--dedicated" in OS.get_cmdline_user_args()
var _streams: Dictionary = {}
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
var _groan_playing := 0
var _last_impact_ms := -10000
var _last_shell_ms := -10000
var _scene_path := ""


func _ready() -> void:
	if silent:
		set_process(false)
		return
	_load_clips()
	_build_pools()
	_ambience = AudioStreamPlayer.new()
	_ambience.name = "FieldAmbience"
	_ambience.bus = effects_bus()
	_ambience.volume_db = AMBIENCE_DB
	add_child(_ambience)
	set_process(true)


func _process(_delta: float) -> void:
	_groan_playing = 0
	for voice in _pool_3d:
		if voice.playing and voice.stream == _streams.get("zombie_groan"):
			_groan_playing += 1
	_sync_ambience()


func play_3d(clip: String, at: Vector3, volume_db: float = -8.0, max_distance: float = 42.0, unit_size: float = 8.0) -> void:
	if silent:
		return
	var stream: AudioStream = _streams.get(clip)
	if stream == null:
		return
	_start_3d(_take_3d(), stream, at, volume_db, max_distance, unit_size)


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
	var stream: AudioStream = _streams.get(clip)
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
	var clip := "step_" + surface if surface in ["dirt", "grass", "wood", "metal"] else "step_dirt"
	var gain := -16.0
	if crouching:
		gain = -22.0
	elif sprinting:
		gain = lerpf(-13.5, -11.0, smoothstep(5.8, 10.0, pace))
	gain += lerpf(-3.0, 0.0, smoothstep(0.55, 2.0, pace))
	play_3d(clip, at, gain, 22.0, 4.2)


func play_land(at: Vector3, fall_speed: float) -> void:
	var weight := smoothstep(2.4, 8.5, fall_speed)
	play_3d("jump_land", at, lerpf(-16.0, -9.0, weight), 26.0, 5.0)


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
		"steel":
			play_3d("impact_steel", at, -7.0, 56.0, 10.0)
		"flesh":
			play_3d("impact_flesh", at, -8.5, 38.0, 7.0)
		"kevlar":
			play_3d("armor_kevlar", at, -5.0, 44.0, 8.0)
			zombie_cue("plate_ricochet", at)
		"helmet":
			play_3d("armor_helmet", at, -6.0, 52.0, 9.0)
			zombie_cue("plate_ricochet", at)
		"headshot":
			play_3d("impact_headshot", at, -6.5, 42.0, 7.5)
		_:
			play_3d("impact_dirt", at, -11.0, 36.0, 7.0)


func play_shell(at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_shell_ms < SHELL_GAP_MS:
		return
	_last_shell_ms = now
	play_3d("shell_clink", at, -18.5, 16.0, 3.4)


func zombie_groan(at: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_groan_ms < GROAN_GAP_MS or _groan_playing >= GROAN_VOICES:
		return false
	_last_groan_ms = now
	play_3d("zombie_groan", at, -11.0, 34.0, 8.0)
	return true


func zombie_aggro(at: Vector3) -> void:
	play_3d("zombie_aggro", at, -8.0, 40.0, 9.0)


func zombie_death(at: Vector3) -> void:
	play_3d("zombie_death", at, -7.5, 42.0, 9.0)


## One of ZOMBIE_CUES. Says whether it was played: nothing out of earshot takes up a voice.
func zombie_cue(cue: String, at: Vector3) -> bool:
	if silent or not _streams.has(cue):
		return false
	var spec: Dictionary = ZOMBIE_CUES[cue]
	var now := Time.get_ticks_msec()
	if now - int(_cue_ms.get(cue, -10000)) < int(spec["gap"]):
		return false
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > float(spec["reach"]):
		return false
	_cue_ms[cue] = now
	_start_3d(_take_move() if spec.has("moves") else _take_3d(), _streams[cue], at, spec["db"], spec["reach"], spec["size"])
	return true


## The scream that calls the others: the long howl underneath, a torn human voice on top.
func zombie_howl(at: Vector3) -> void:
	play_3d("zombie_howl", at, -3.0, 90.0, 16.0)
	zombie_cue("howler_shriek", at)


## A plate or helmet gives way: it splits first, and later breaks off.
func armor_broke(at: Vector3, off: bool) -> void:
	zombie_cue("plate_shatter" if off else "plate_crack", at)
	play_3d("armor_break", at, -8.0 if off else -14.0, 46.0, 9.0)


## The player's own shot met a head. Sits on top of the hit marker's tone.
func headshot_tick() -> void:
	var now := Time.get_ticks_msec()
	if now - int(_cue_ms.get(TICK, -10000)) < TICK_GAP_MS:
		return
	_cue_ms[TICK] = now
	play_2d(TICK, -9.0)


func surface_under(body: CharacterBody3D) -> String:
	if body == null:
		return "dirt"
	var up := body.up_direction if body.up_direction.length() > 0.1 else Vector3.UP
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		if hit.get_normal().dot(up) < 0.45:
			continue
		var found := _classify(hit.get_collider(), body.global_position)
		if found != "":
			return found
	var space := body.get_world_3d().direct_space_state if body.get_world_3d() else null
	if space:
		var from := body.global_position + up * 0.35
		var query := PhysicsRayQueryParameters3D.create(from, from - up * 1.4, body.collision_mask)
		query.exclude = [body.get_rid()]
		var ray := space.intersect_ray(query)
		if not ray.is_empty():
			var found := _classify(ray.get("collider"), body.global_position)
			if found != "":
				return found
	return _open_world_surface(body.global_position)


func _classify(collider: Variant, at: Vector3) -> String:
	if collider == null or not (collider is Node):
		return ""
	var node := collider as Node
	while node:
		for group in ["step_grass", "step_wood", "step_metal", "step_dirt"]:
			if node.is_in_group(group):
				return group.trim_prefix("step_")
		var label := String(node.name).to_lower()
		if "grass" in label:
			return "grass"
		if "wood" in label or "timber" in label or "plank" in label or "board" in label:
			return "wood"
		if "metal" in label or "steel" in label:
			return "metal"
		if "dirt" in label or "soil" in label or "earth" in label or "rangefloor" in label:
			return "dirt"
		if node.is_in_group("range_targets"):
			return "metal"
		node = node.get_parent()
	return _open_world_surface(at)


func _open_world_surface(at: Vector3) -> String:
	var scene := get_tree().current_scene if get_tree() else null
	if scene == null or not ("zone" in scene) or scene.zone == null:
		return "dirt"
	var zone: Node = scene.zone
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
	for clip_name: String in ZOMBIE_CUES.keys() + [TICK]:
		if not _streams.has(clip_name):
			_streams[clip_name] = load(ZOMBIE_FOLDER + clip_name + ".wav")


func _build_pools() -> void:
	for i in POOL_3D + POOL_MOVES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "WorldSfx3D_%d" % i
		voice.bus = effects_bus()
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.attenuation_filter_cutoff_hz = 4200.0
		voice.attenuation_filter_db = -18.0
		voice.max_db = 0.0
		voice.panning_strength = 0.85
		add_child(voice)
		(_pool_3d if i < POOL_3D else _pool_moves).append(voice)
	for i in POOL_2D:
		var voice := AudioStreamPlayer.new()
		voice.name = "WorldSfx2D_%d" % i
		voice.bus = effects_bus()
		add_child(voice)
		_pool_2d.append(voice)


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
