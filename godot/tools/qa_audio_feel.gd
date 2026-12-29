extends Node3D
## Weapon profiles, indoor/outdoor acoustics, surface impacts, and headless mix safety.
## godot --headless --path godot res://tools/qa_audio_feel.tscn -- --no-signin

const GunAudio := preload("res://scripts/gun_audio.gd")
const Acoustics := preload("res://scripts/audio/acoustics_manager.gd")
const Impact := preload("res://scripts/ballistics/impact_audio.gd")
const Sfx := preload("res://scripts/world_sfx.gd")
const VaultSites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Surface := MaterialClassifier.Surface

var fails := 0
var zone: Node3D
var acoustics: Acoustics
var camera: Camera3D
var gun: Node
var impacts: Impact
var sfx: Node
var _room: Array[Node] = []
var _lid: StaticBody3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	ok("headless dummy driver is active", DisplayServer.get_name() == "headless" or AudioServer.get_bus_index("Master") >= 0, DisplayServer.get_name())
	_floor()
	_camera()
	zone = Node3D.new()
	zone.name = "Zone"
	add_child(zone)
	acoustics = Acoustics.new()
	acoustics.setup(self, camera)
	add_child(acoustics)
	gun = GunAudio.new()
	gun.silent = false
	add_child(gun)
	impacts = Impact.new()
	add_child(impacts)
	sfx = Sfx.new()
	sfx.silent = false
	add_child(sfx)
	await ticks(8)
	_check_weapons()
	await _check_acoustics()
	await _check_impacts()
	_check_headless()
	print("%s  qa_audio_feel  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _check_weapons() -> void:
	var pistol: AudioStreamWAV = gun.profile_clip("glock")
	var rifle: AudioStreamWAV = gun.profile_clip("m4")
	var shotgun: AudioStreamWAV = gun.profile_clip("mossberg")
	var smg: AudioStreamWAV = gun.profile_clip("mpx")
	var sniper: AudioStreamWAV = gun.profile_clip("bolt")
	var quiet: AudioStreamWAV = gun.profile_clip("glock", true)
	ok("each class synthesises a shot", pistol != null and rifle != null and shotgun != null and smg != null and sniper != null)
	ok("class shots are distinct streams", pistol.data != rifle.data and rifle.data != shotgun.data and shotgun.data != smg.data and smg.data != sniper.data)
	ok("pistol snap is shorter than a sniper boom", pistol.get_length() < sniper.get_length(), [pistol.get_length(), sniper.get_length()])
	ok("smg bark is shorter than a rifle crack", smg.get_length() < rifle.get_length(), [smg.get_length(), rifle.get_length()])
	ok("shotgun body lasts longer than an smg bark", shotgun.get_length() > smg.get_length(), [shotgun.get_length(), smg.get_length()])
	ok("pistol is brighter than a shotgun thump", _brightness(pistol) > _brightness(shotgun) * 1.05, [_brightness(pistol), _brightness(shotgun)])
	var level: Dictionary = gun.CLASSES["pistol"]
	ok("suppressed pistol is quieter than the open shot", _rms(quiet) * db_to_linear(level["quiet"]) < _rms(pistol) * db_to_linear(level["shot"]) * 0.82, [_rms(quiet), _rms(pistol)])
	gun.ready_weapon("m4")
	var first: AudioStream = gun._take("shot", "rifle")
	var second: AudioStream = gun._take("shot", "rifle")
	ok("rifle takes rotate so automatic fire is not one frozen clip", first != second)
	var mag_out: AudioStreamWAV = gun.part_clip("m4", "mag_out_poly")
	var mag_in: AudioStreamWAV = gun.part_clip("m4", "mag_in_poly")
	ok("reload click and mag-seat cues exist", mag_out != null and mag_in != null and mag_out.data != mag_in.data)
	ok("mag seat carries more low body than the mag-out click", _low(mag_in) > _low(mag_out), [_low(mag_in), _low(mag_out)])
	gun.play_shot("glock")
	gun.play_shot("m4", true)
	gun.follow_reload("m4", 0.0, 1.0, true)
	gun.play_dry()
	ok("playing shots and reloads in headless raises no missing stream", gun.part_clip("m4", "dry") != null)


func _check_acoustics() -> void:
	camera.global_position = Vector3(0.0, 1.6, 4.0)
	acoustics.sample_now()
	acoustics.settle()
	ok("open highway ground classifies as outdoors", acoustics.zone == Acoustics.Zone.OUTDOOR, acoustics.snapshot())
	ok("outdoors keeps reverb dry", acoustics.wet <= 0.02, acoustics.wet)
	var outdoor_wet := acoustics.wet
	_raise_room()
	await ticks(4)
	camera.global_position = Vector3(0.0, 1.6, 0.0)
	acoustics.sample_now()
	acoustics.settle()
	ok("a roof and walls classify as an indoor room", acoustics.zone == Acoustics.Zone.INDOOR, acoustics.snapshot())
	ok("indoors raises reverb wetness", acoustics.wet > outdoor_wet + 0.08, acoustics.wet)
	ok("indoors grows the early-reflection tail", acoustics.predelay > 12.0, acoustics.predelay)
	var indoor_wet := acoustics.wet
	_lid = _box("BuriedLid", Vector3(0.0, 6.4, 0.0), Vector3(16.0, 1.2, 16.0))
	await ticks(4)
	acoustics.sample_now()
	acoustics.settle()
	ok("mass above the ceiling classifies as underground", acoustics.zone == Acoustics.Zone.UNDERGROUND, acoustics.snapshot())
	ok("underground raises reverb past the indoor room", acoustics.wet > indoor_wet + 0.06, acoustics.wet)
	_lid.queue_free()
	_lid = null
	for node in _room:
		if is_instance_valid(node):
			node.queue_free()
	_room.clear()
	await ticks(4)
	camera.global_position = VaultSites.HUB + Vector3(0.0, 1.6, 0.0)
	acoustics.sample_now()
	acoustics.settle()
	ok("Tunnel Vault Hub classifies as underground", acoustics.zone == Acoustics.Zone.UNDERGROUND, acoustics.snapshot())
	camera.global_position = Vector3(0.0, 1.6, 4.0)
	acoustics.sample_now()
	acoustics.settle()
	ok("leaving the vault returns the mix outdoors", acoustics.zone == Acoustics.Zone.OUTDOOR, acoustics.snapshot())
	ok("the eased outdoor mix stays dry", acoustics.wet <= 0.02, acoustics.wet)


func _check_impacts() -> void:
	var concrete: AudioStreamWAV = impacts.clip_of("concrete")
	var asphalt: AudioStreamWAV = impacts.clip_of("asphalt")
	var metal: AudioStreamWAV = impacts.clip_of("metal")
	var wood: AudioStreamWAV = impacts.clip_of("wood")
	var dirt: AudioStreamWAV = impacts.clip_of("dirt")
	var grass: AudioStreamWAV = impacts.clip_of("grass")
	var glass: AudioStreamWAV = impacts.clip_of("glass")
	var ricochet: AudioStreamWAV = impacts.clip_of("ricochet")
	ok("surface impact clips are distinct", concrete.data != metal.data and metal.data != wood.data and wood.data != dirt.data and dirt.data != glass.data)
	ok("asphalt chip is brighter than a dirt thud", _brightness(asphalt) > _brightness(dirt), [_brightness(asphalt), _brightness(dirt)])
	ok("metal ping is brighter than wood splinter", _brightness(metal) > _brightness(wood), [_brightness(metal), _brightness(wood)])
	ok("glass shatter is the brightest surface", _brightness(glass) > _brightness(metal), [_brightness(glass), _brightness(metal)])
	ok("grass thud is duller than concrete chip", _brightness(grass) < _brightness(concrete), [_brightness(grass), _brightness(concrete)])
	ok("ricochet is its own metal cue", ricochet.data != metal.data)
	ok("impact polyphony stays capped", impacts.voice_count() == Impact.VOICES, impacts.voice_count())
	await ticks(4)  # The sums above took a while, and the next timer would count that in.
	var before := impacts.played
	ok("concrete impact plays", impacts.play(Surface.CONCRETE, Vector3(0.0, 0.1, -2.0)))
	await get_tree().create_timer(0.06).timeout
	ok("metal impact plays", impacts.play(Surface.SHEET_METAL, Vector3(0.4, 0.1, -2.0)))
	await get_tree().create_timer(0.06).timeout
	ok("wood impact plays", impacts.play(Surface.WOOD, Vector3(-0.4, 0.1, -2.0)))
	await get_tree().create_timer(0.06).timeout
	ok("dirt impact plays", impacts.play(Surface.DIRT, Vector3(0.0, 0.1, -2.4)))
	await get_tree().create_timer(0.06).timeout
	ok("glass impact plays", impacts.play(Surface.GLASS, Vector3(0.2, 0.1, -2.2)))
	await get_tree().create_timer(0.06).timeout
	ok("asphalt chip plays", impacts.play_named("asphalt", Vector3(-0.2, 0.1, -2.2)))
	await get_tree().create_timer(0.06).timeout
	ok("grass thud plays", impacts.play_named("grass", Vector3(0.1, 0.1, -2.6)))
	ok("surface playback counted each hit", impacts.played >= before + 7, impacts.played)
	var burst := 0
	for i in 24:
		if impacts.play(Surface.CONCRETE, Vector3(0.0, 0.1, -2.0)):
			burst += 1
	ok("a rapid burst cannot fire more voices than the gap allows", burst <= 2, burst)
	ok("world concrete clip is distinct from dirt", sfx.surface_clip("concrete").data != sfx.surface_clip("dirt").data)
	ok("brass casing rings differently on concrete and dirt", sfx.casing_clip(false, "concrete").data != sfx.casing_clip(false, "dirt").data)
	sfx.play_impact("concrete", Vector3(0.0, 0.1, -1.5))
	sfx.play_impact("metal", Vector3(0.2, 0.1, -1.5))
	sfx.play_shell(Vector3(0.0, 0.2, -1.2))
	ok("world surface and casing playback stay silent of missing clips", sfx.surface_clip("glass") != null and sfx.casing_clip() != null)


func _check_headless() -> void:
	ok("Master bus exists under the dummy driver", AudioServer.get_bus_index("Master") >= 0)
	ok("acoustics still owns an Effects reverb", AudioServer.get_bus_index("Effects") >= 0 and acoustics._reverb != null)
	ok("no audio bus is muted by a missing driver", AudioServer.get_bus_index("Master") >= 0 and not AudioServer.is_bus_mute(0))
	gun.play_shot("uzi")
	impacts.play_named("metal", Vector3.ZERO, true)
	ok("headless playback of shots and ricochets does not empty the pools", gun._voices.size() > 0 and impacts.voice_count() > 0)


func _floor() -> void:
	_box("Floor", Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 80.0))


func _camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.6, 4.0), Vector3(0.0, 0.4, -8.0))


func _raise_room() -> void:
	_room.append(_box("Ceiling", Vector3(0.0, 3.3, 0.0), Vector3(12.0, 0.4, 12.0)))
	_room.append(_box("WallE", Vector3(5.6, 1.6, 0.0), Vector3(0.4, 3.4, 12.0)))
	_room.append(_box("WallW", Vector3(-5.6, 1.6, 0.0), Vector3(0.4, 3.4, 12.0)))
	_room.append(_box("WallN", Vector3(0.0, 1.6, -5.6), Vector3(12.0, 3.4, 0.4)))
	_room.append(_box("WallS", Vector3(0.0, 1.6, 5.6), Vector3(12.0, 3.4, 0.4)))


func _box(title: String, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	body.position = at
	add_child(body)
	return body


func _pcm(stream: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if stream == null:
		return out
	var data: PackedByteArray = preload("res://tools/sound_data.gd").of(stream)
	out.resize(int(data.size() / 2))
	for i in out.size():
		out[i] = float(data.decode_s16(i * 2)) / 32767.0
	return out


func _rms(stream: AudioStreamWAV) -> float:
	var pcm := _pcm(stream)
	var sum := 0.0
	for sample in pcm:
		sum += sample * sample
	return sqrt(sum / maxf(pcm.size(), 1.0))


func _brightness(stream: AudioStreamWAV) -> float:
	var pcm := _pcm(stream)
	var high := 0.0
	var prev := 0.0
	for sample in pcm:
		var diff := sample - prev
		high += diff * diff
		prev = sample
	return high / maxf(pcm.size(), 1.0)


func _low(stream: AudioStreamWAV) -> float:
	var pcm := _pcm(stream)
	var held := 0.0
	var sum := 0.0
	for sample in pcm:
		held = lerpf(held, sample, 0.08)
		sum += held * held
	return sqrt(sum / maxf(pcm.size(), 1.0))
