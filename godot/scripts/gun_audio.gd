extends Node

## One weapon's voice: shots and their echoes, the action, reloads and the empty click, and the few
## match cues that go with them. A shot is one of several takes for its class, never the same one twice
## running, and its echo is that of the place it is heard in: open land, a room or a tunnel. What a
## weapon's own parts sound like, in a reload and when it is worked after a shot, is in
## audio/weapons/reload, one folder each. Hit feedback, steps and the world are in world_sfx.gd.

const HitFeedback := preload("res://scripts/hit_feedback.gd")
const Box := preload("res://scripts/audio/sound_box.gd")
const Acoustics := preload("res://scripts/audio/acoustics_manager.gd")

const FOLDER := "res://audio/weapons/"
const SFX_FOLDER := "res://audio/sfx/"
const SHOTS := "res://audio/soundscape/"
const VOICES := 18
const VOICES_FAR := 10  # For everyone but the player.
const SAW_LEVEL := {"idle": 0.30, "rev": 0.62, "cut": 0.70}
const FAR_DB := -2.2
## Walls hand back more of a shot than open land does.
const ECHO_DB := {"open_": 3.0, "room_": 6.0, "under_": 2.0}
const CUE_DB := -4.0
const TAKES := {"shot": 4, "quiet": 3}
const PARTS := FOLDER + "reload/%s/%s.wav"
## The files are levelled against each other, so this one number sets them all against the shots.
const PARTS_DB := -8.0
## Match cues, and what each of them is in the world.
const CUES := {
	"round": "call_in", "run_start": "call_in", "extract": "call_out", "ally_down": "call_bad", "revive": "call_good",
	"buy": "cash", "deny": "deny", "pickup": "pickup", "put_down": "put_down",
}

## Loudness in dB of the shot, of the echo after it and of the shot through a suppressor, then how
## heavy an echo it has. Faster guns sit lower, so that stacked shots stay under the limiter.
const CLASSES := {
	"pistol": {"shot": -4.0, "tail": -17.2, "echo": "light", "quiet": -11.2},
	"rimfire": {"shot": -11.4, "tail": -26.0, "echo": "light", "quiet": -17.6},
	"magnum": {"shot": -2.4, "tail": -14.2, "echo": "middle", "quiet": -9.8},
	"revolver": {"shot": -2.4, "tail": -14.2, "echo": "middle"},  # Nothing quiets a gap at the cylinder.
	"smg": {"shot": -5.6, "tail": -20.0, "echo": "light", "quiet": -12.6},
	"rifle": {"shot": -4.4, "tail": -17.0, "echo": "middle", "quiet": -11.2},
	"battle": {"shot": -3.6, "tail": -16.0, "echo": "middle", "quiet": -10.6},
	"lmg": {"shot": -4.4, "tail": -17.4, "echo": "middle", "quiet": -11.6},
	"shotgun": {"shot": -2.2, "tail": -13.2, "echo": "heavy", "quiet": -9.2},
	"marksman": {"shot": -2.8, "tail": -12.6, "echo": "heavy", "quiet": -9.8},
	"sniper": {"shot": -1.6, "tail": -10.8, "echo": "heavy", "quiet": -9.2},
}

## Roster id -> its class, and how high the shot sits within it.
const GUNS := {
	"glock": ["pistol", 1.03], "m18": ["pistol", 0.97], "staccato": ["pistol", 1.00], "m1911": ["magnum", 0.88], "deagle": ["magnum", 1.0], "revolver": ["revolver", 1.0],
	"mpx": ["smg", 1.04], "mp5": ["smg", 0.98], "mp7": ["smg", 1.12], "mp9": ["smg", 1.08], "uzi": ["smg", 0.91],
	"m4": ["rifle", 1.0], "aug": ["rifle", 1.05], "tavor": ["rifle", 1.03], "rattler": ["rifle", 0.90], "honeybadger": ["rifle", 0.86], "galil": ["rifle", 0.96], "vss": ["rifle", 0.78],
	"scar": ["battle", 0.97], "mcx_spear": ["battle", 0.90], "ak": ["battle", 1.05], "ak47": ["battle", 1.05],
	"lmg_tan": ["lmg", 1.0],
	"truck_gun": ["lmg", 0.80],  # On a pickup, see vehicles/gun_mount.gd.
	"mossberg": ["shotgun", 1.0], "ksg": ["shotgun", 0.94], "mac1014": ["shotgun", 1.07], "spas12": ["shotgun", 0.96], "sawed_off": ["shotgun", 0.90], "pipe_shotgun": ["shotgun", 0.83],
	"svch": ["marksman", 1.0], "mini14": ["rifle", 0.94], "ruger22": ["rimfire", 1.0], "lever3030": ["marksman", 0.90], "bolt": ["sniper", 1.07], "cal50": ["sniper", 0.86],
}

## Set before adding to the scene for another player's weapon, so it is heard from where they are.
var spatial := false
var spatial_movement := false
## A server or an automated check has no one to hear it, so nothing is loaded or played.
var silent: bool = WorldSfx.silent

var _voices: Array[Node] = []
var _next := 0
## Each new shot takes over from the echo before last, so a burst leaves one echo and not twenty.
var _echoes: Array[Node] = []
var _next_echo := 0
var _saw: Node
var _clips: Dictionary = {}
var _last_take: Dictionary = {}
var _kind := ""
var _saw_state := ""
var _waiting: Array = []


func _ready() -> void:
	if silent:
		return
	WorldSfx.guard_mix()
	for i in VOICES_FAR if spatial else VOICES:
		_voices.append(_new_voice())
	for i in 2:
		_echoes.append(_new_voice())
		if spatial:
			# From far off, the echo is most of what is left of a shot.
			_echoes[i].unit_size = 24.0
			_echoes[i].attenuation_filter_cutoff_hz = 2600.0
	_saw = _new_voice()
	if spatial:
		return
	for cue: String in CUES:
		Box.takes(CUES[cue])



func _new_voice() -> Node:
	var voice: Node = AudioStreamPlayer3D.new() if spatial else AudioStreamPlayer.new()
	if spatial:
		voice.unit_size = 14.0
		voice.max_distance = 220.0
		voice.attenuation_filter_cutoff_hz = 4200.0
	voice.bus = "Effects"
	add_child(voice)
	return voice


func _process(delta: float) -> void:
	for i in range(_waiting.size() - 1, -1, -1):
		_waiting[i][0] -= delta
		if _waiting[i][0] <= 0.0:
			_play_part(_kind, _waiting[i][1])
			_waiting.remove_at(i)


## Load a weapon's sounds as it is picked up, so the first shot does not hitch.
func ready_weapon(kind: String) -> void:
	_waiting.clear()
	set_saw("")
	_kind = kind
	if silent or kind == "" or not WeaponHandling.DEFS.has(kind):
		return
	if GUNS.has(kind):
		var group: String = GUNS[kind][0]
		for what: String in ["shot", "quiet"]:
			if CLASSES[group].has(what):
				_every_take(what, group)
	elif kind != "chainsaw":
		_clip("shot_" + kind)
	for cue in WeaponHandling.plan(kind, true)["cues"] + WeaponHandling.plan(kind, false)["cues"] + WeaponHandling.cycle_cues(kind):
		_part_takes(kind, cue[1])
	_part_takes(kind, "dry")
	_play_part(kind, "lift")


## The shot and its echo, then the bolt or pump that follows. No two in a row are quite alike: the
## take, the pitch and the echo all change, each by too little to notice on its own.
func play_shot(kind: String, suppressed: bool = false, loud: bool = false, hush := 1.0) -> void:
	if silent:
		return
	_kind = kind
	if GUNS.has(kind):
		var group: String = GUNS[kind][0]
		var level: Dictionary = CLASSES[group]
		var pitch: float = GUNS[kind][1]
		suppressed = suppressed and level.has("quiet")
		var what := "quiet" if suppressed else "shot"
		# A round slower than sound leaves no crack behind it.
		var bark := (2.4 if loud and not suppressed else 0.0) + 5.0 * (hush - 1.0)
		_start(_next_voice(), _take(what, group), float(level[what]) + bark + randf_range(-0.85, 0.25), pitch * randf_range(0.972, 1.028))
		_next_echo = (_next_echo + 1) % _echoes.size()
		var place := Acoustics.echo()
		_start(_echoes[_next_echo], Box.take(place + String(level["echo"])), float(level["tail"]) + float(ECHO_DB[place]) - (13.0 if suppressed else 0.0) + bark * 0.4 + randf_range(-1.6, 1.1), pitch * randf_range(0.91, 1.08))
	elif kind == "bow":
		_play_part(kind, "bow_shot")
	else:
		_play_db("shot_" + kind, (-4.2 if kind == "crossbow" else (-3.6 if kind in ["m79", "mgl", "rpg"] else -5.0)) + randf_range(-0.35, 0.0), randf_range(0.975, 1.025))
	for cue in WeaponHandling.cycle_cues(kind):
		_waiting.append([float(cue[0]), cue[1]])


## Play every contact the reload has passed since the last frame.
func follow_reload(kind: String, before: float, after: float, dry: bool, rounds: int = 0) -> void:
	if silent:
		return
	for cue in WeaponHandling.plan(kind, dry, rounds)["cues"]:
		if before < float(cue[0]) and after >= float(cue[0]):
			_play_part(kind, cue[1])


## This weapon's own sound for one contact, never the same take twice in a row.
func _play_part(kind: String, cue: String) -> void:
	var takes := _part_takes(kind, cue)
	if silent or takes.is_empty():
		return
	var last := int(_last_take.get(kind + cue, -1))
	var next := randi() % takes.size()
	if next == last:
		next = (next + 1) % takes.size()
	_last_take[kind + cue] = next
	_start(_next_voice(), takes[next], PARTS_DB, randf_range(0.98, 1.02))


func _part_takes(kind: String, cue: String) -> Array:
	var key := "part_%s_%s" % [kind, cue]
	if not _clips.has(key):
		var takes: Array = []
		var one := _load(PARTS % [kind, cue])
		while one:
			takes.append(one)
			one = _load(PARTS % [kind, "%s_%d" % [cue, takes.size() + 1]])
		_clips[key] = takes
	return _clips[key]


## Bots walk through here. The player's own steps go straight to WorldSfx.
func play_footstep(_left: bool, pace: float, crouching: bool, sprinting: bool) -> void:
	var walker := get_parent() as CharacterBody3D
	if walker and spatial_movement:
		WorldSfx.other_step(walker.global_position, WorldSfx.surface_under(walker), pace, crouching, sprinting)


func play_landing(weight: float) -> void:
	var walker := get_parent() as CharacterBody3D
	if walker and spatial_movement:
		WorldSfx.other_land(walker.global_position, lerpf(3.0, 8.5, weight), WorldSfx.surface_under(walker))


## A part of a gun on a vehicle, which sounds as the light machine gun's own.
func play_mounted(cue: String) -> void:
	_play_part("lmg_tan", cue)


func play_dry() -> void:
	if silent:
		return
	_play_part(_kind, "dry")


func play_cue(name: String) -> void:
	if WorldSfx.MARKS.has(name):
		if not spatial:
			WorldSfx.mark(name)
			_play_confirm(name)
		return
	if CUES.has(name):
		if not silent:
			_start(_next_voice(), Box.take(CUES[name]), CUE_DB, randf_range(0.98, 1.02))
		return
	_play(name, 0.6, randf_range(0.98, 1.02))


## A short procedural confirm on top of the recorded mark, so body, armor, headshot and kill
## stay distinct even when several land in one burst.
func _play_confirm(name: String) -> void:
	if silent or not Settings.get_value("hit_sounds"):
		return
	var kind: int = HitFeedback.kind_of_cue(name)
	var clip: AudioStreamWAV = HitFeedback.confirm_clip(kind)
	var level := -10.2
	match kind:
		HitFeedback.Kind.HEAD:
			level = -7.2
		HitFeedback.Kind.ARMOR, HitFeedback.Kind.CRACK:
			level = -8.8
		HitFeedback.Kind.KILL:
			level = -6.8
	_start(_next_voice(), clip, level, randf_range(0.98, 1.02))


func blast_clip() -> AudioStream:
	return Box.take("boom")


## First take of a class profile, for checks that compare weapons without a speaker.
func profile_clip(kind: String, suppressed: bool = false) -> AudioStreamWAV:
	var group := String(GUNS[kind][0]) if GUNS.has(kind) else "pistol"
	var what := "quiet" if suppressed and CLASSES.get(group, {}).has("quiet") else "shot"
	var takes := _every_take(what, group)
	return takes[0] as AudioStreamWAV if not takes.is_empty() else null


func part_clip(kind: String, cue: String) -> AudioStreamWAV:
	var takes := _part_takes(kind, cue)
	return takes[0] as AudioStreamWAV if not takes.is_empty() else null


func class_of(kind: String) -> String:
	return String(GUNS[kind][0]) if GUNS.has(kind) else ""


func play_blast() -> void:
	if not silent:
		_start(_next_voice(), blast_clip(), 0.0, randf_range(0.94, 1.04))


## "" is off. idle ticks over, rev is the trigger held in the air, cut is the chain biting.
func saw_state() -> String:
	return _saw_state


func set_saw(state: String) -> void:
	if state == _saw_state:
		return
	_saw_state = state
	if silent:
		return
	if state == "":
		_saw.stop()
		return
	_saw.stream = _clip("saw_" + state)
	_saw.volume_db = linear_to_db(SAW_LEVEL[state])
	_saw.play()


func _clip(clip: String) -> AudioStream:
	if not _clips.has(clip):
		_clips[clip] = _load((SFX_FOLDER if clip == "shot_crossbow" else FOLDER) + clip + ".wav")
		if clip.begins_with("saw_") and _clips[clip]:
			_clips[clip].loop_mode = AudioStreamWAV.LOOP_FORWARD
			_clips[clip].loop_end = int(_clips[clip].get_length() * _clips[clip].mix_rate)
	return _clips[clip]


func _load(path: String) -> AudioStreamWAV:
	return load(path) as AudioStreamWAV if ResourceLoader.exists(path) else null


func _every_take(what: String, group: String) -> Array:
	var clip := what + "_" + group
	if not _clips.has(clip):
		var takes: Array = []
		for i in TAKES[what]:
			takes.append(_load("%s%s_%d.wav" % [SHOTS, clip, i + 1]))
		_clips[clip] = takes
	return _clips[clip]


## Any take but the last one played.
func _take(what: String, group: String) -> AudioStream:
	var takes := _every_take(what, group)
	if takes.is_empty():
		return null
	var clip := what + "_" + group
	var next := randi() % takes.size()
	if next == int(_last_take.get(clip, -1)):
		next = (next + 1) % takes.size()
	_last_take[clip] = next
	return takes[next]


func _next_voice() -> Node:
	_next = (_next + 1) % _voices.size()
	return _voices[_next]


func _play(clip: String, volume: float, pitch: float) -> void:
	_play_db(clip, linear_to_db(clampf(volume, 0.05, 1.0)), pitch)


func _play_db(clip: String, volume_db: float, pitch: float) -> void:
	if silent:
		return
	_start(_next_voice(), _clip(clip), volume_db, pitch)


func _start(voice: Node, stream: AudioStream, volume_db: float, pitch: float) -> void:
	if stream == null:
		return
	voice.stream = stream
	voice.volume_db = volume_db + (FAR_DB if spatial else 0.0)
	voice.pitch_scale = pitch
	voice.play()
