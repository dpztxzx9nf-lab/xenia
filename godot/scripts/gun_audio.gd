extends Node

## One weapon's voice: shots and their echoes, the action, reloads and the empty click, and the few
## match cues made here in code. Gunfire, suppressed shots, tails, dry clicks and reload seats are
## synthesised per class so automatic fire never repeats a frozen take. Hit feedback, steps and
## the world are in world_sfx.gd.

const MIX := 22050
const HitFeedback := preload("res://scripts/hit_feedback.gd")

const FOLDER := "res://audio/weapons/"
const SFX_FOLDER := "res://audio/sfx/"
const VOICES := 18
const VOICES_FAR := 10  # For everyone but the player.
const SAW_LEVEL := {"idle": 0.30, "rev": 0.62, "cut": 0.70}
const FAR_DB := -2.2
const TAKES := {"shot": 4, "quiet": 3, "tail": 3, "dry": 2}

## Loudness in dB of the shot, of the echo after it and of the shot through a suppressor, then which
## empty click it has. Faster guns sit lower, so that stacked shots stay under the limiter.
const CLASSES := {
	"pistol": {"shot": -7.0, "tail": -18.0, "quiet": -13.0, "dry": "light"},
	"magnum": {"shot": -5.2, "tail": -15.0, "quiet": -11.5, "dry": "heavy"},
	"revolver": {"shot": -5.2, "tail": -15.0, "dry": "heavy"},  # Nothing quiets a gap at the cylinder.
	"smg": {"shot": -8.6, "tail": -21.0, "quiet": -14.5, "dry": "light"},
	"rifle": {"shot": -7.4, "tail": -18.0, "quiet": -13.0, "dry": "rifle"},
	"battle": {"shot": -6.6, "tail": -17.0, "quiet": -12.5, "dry": "rifle"},
	"lmg": {"shot": -7.4, "tail": -18.5, "quiet": -13.5, "dry": "heavy"},
	"shotgun": {"shot": -5.0, "tail": -14.0, "quiet": -11.0, "dry": "heavy"},
	"marksman": {"shot": -5.6, "tail": -13.5, "quiet": -11.5, "dry": "rifle"},
	"sniper": {"shot": -4.2, "tail": -11.5, "quiet": -11.0, "dry": "heavy"},
}

## Per-class synthesis: crack, body, boom, length, mechanical delay. Faster guns stay shorter
## so stacked shots stay under the limiter.
const PROFILES := {
	"pistol": {"crack": 0.78, "body": 0.42, "boom": 0.18, "hz": 210.0, "len": 0.15, "tail": 0.28, "mech": 0.0, "mech_hz": 920.0},
	"magnum": {"crack": 0.70, "body": 0.50, "boom": 0.34, "hz": 150.0, "len": 0.20, "tail": 0.34, "mech": 0.0, "mech_hz": 640.0},
	"revolver": {"crack": 0.68, "body": 0.52, "boom": 0.36, "hz": 142.0, "len": 0.21, "tail": 0.36, "mech": 0.0, "mech_hz": 580.0},
	"smg": {"crack": 0.74, "body": 0.38, "boom": 0.16, "hz": 240.0, "len": 0.11, "tail": 0.20, "mech": 0.0, "mech_hz": 1100.0},
	"rifle": {"crack": 0.62, "body": 0.55, "boom": 0.40, "hz": 128.0, "len": 0.20, "tail": 0.32, "mech": 0.028, "mech_hz": 780.0},
	"battle": {"crack": 0.58, "body": 0.58, "boom": 0.46, "hz": 112.0, "len": 0.22, "tail": 0.36, "mech": 0.030, "mech_hz": 700.0},
	"lmg": {"crack": 0.54, "body": 0.60, "boom": 0.50, "hz": 104.0, "len": 0.23, "tail": 0.34, "mech": 0.026, "mech_hz": 660.0},
	"shotgun": {"crack": 0.40, "body": 0.62, "boom": 0.78, "hz": 78.0, "len": 0.30, "tail": 0.42, "mech": 0.0, "mech_hz": 420.0},
	"marksman": {"crack": 0.56, "body": 0.58, "boom": 0.52, "hz": 108.0, "len": 0.26, "tail": 0.40, "mech": 0.034, "mech_hz": 620.0},
	"sniper": {"crack": 0.48, "body": 0.60, "boom": 0.82, "hz": 72.0, "len": 0.38, "tail": 0.52, "mech": 0.046, "mech_hz": 480.0},
}

## Roster id -> its class, and how high the shot and the moving parts sit within it.
const GUNS := {
	"glock": ["pistol", 1.03, 1.08], "deagle": ["magnum", 1.0, 0.94], "revolver": ["revolver", 1.0, 1.0],
	"mpx": ["smg", 1.04, 1.06], "uzi": ["smg", 0.91, 0.95],
	"m4": ["rifle", 1.0, 1.03], "rattler": ["rifle", 0.90, 1.08],
	"scar": ["battle", 0.97, 0.96], "ak": ["battle", 1.05, 0.92], "ak47": ["battle", 1.05, 0.92],
	"lmg_tan": ["lmg", 1.0, 0.88],
	"mossberg": ["shotgun", 1.0, 0.98], "mac1014": ["shotgun", 1.07, 1.04], "sawed_off": ["shotgun", 0.90, 1.0],
	"svch": ["marksman", 1.0, 1.0], "bolt": ["sniper", 1.07, 1.02], "cal50": ["sniper", 0.86, 0.84],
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
	blast_clip()
	_clips["round"] = _chime([196.0, 233.0, 294.0], 0.34)
	_clips["buy"] = _chime([660.0, 990.0])
	_clips["deny"] = _chime([220.0, 175.0])
	_clips["shutter"] = _mech(0.55, 130.0, 0.9)


## Sounds only the open world uses.
func ready_world() -> void:
	if silent:
		return
	_clips["run_start"] = _chime([392.0, 523.0, 659.0], 0.15)
	_clips["pickup"] = _chime([523.0, 784.0], 0.08)
	_clips["put_down"] = _thud(0.12, 150.0, 0.55, 30.0)
	_clips["ally_down"] = _chime([330.0, 247.0], 0.17)
	_clips["revive"] = _chime([440.0, 554.0, 659.0], 0.1)
	_clips["extract"] = _chime([523.0, 659.0, 784.0, 1047.0], 0.13)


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
			_play(_waiting[i][1], 0.75, _parts_pitch(_kind) * randf_range(0.97, 1.03))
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
		for what: String in ["shot", "quiet", "tail"]:
			if CLASSES[group].has(what):
				_every_take(what, group)
		_every_take("dry", CLASSES[group]["dry"])
		_clip("reload_mag_out")
		_clip("reload_mag_in")
	elif kind != "chainsaw":
		_clip("shot_" + kind)
	for cue in WeaponHandling.plan(kind, true)["cues"] + WeaponHandling.plan(kind, false)["cues"] + WeaponHandling.cycle_cues(kind):
		_clip(cue[1])
	_play("grab", 0.6, randf_range(0.95, 1.05))


## The shot and its echo, then the bolt or pump that follows. No two in a row are quite alike: the
## take, the pitch and the echo all change, each by too little to notice on its own.
func play_shot(kind: String, suppressed: bool = false, loud: bool = false) -> void:
	if silent:
		return
	_kind = kind
	if GUNS.has(kind):
		var group: String = GUNS[kind][0]
		var level: Dictionary = CLASSES[group]
		var pitch: float = GUNS[kind][1]
		suppressed = suppressed and level.has("quiet")
		var what := "quiet" if suppressed else "shot"
		var bark := 2.4 if loud and not suppressed else 0.0
		_start(_next_voice(), _take(what, group), float(level[what]) + bark + randf_range(-0.85, 0.25), pitch * randf_range(0.972, 1.028))
		_next_echo = (_next_echo + 1) % _echoes.size()
		_start(_echoes[_next_echo], _take("tail", group), float(level["tail"]) - (13.0 if suppressed else 0.0) + bark * 0.4 + randf_range(-1.6, 1.1), pitch * randf_range(0.91, 1.08))
	else:
		_play_db("shot_" + kind, (-5.2 if kind == "crossbow" else -1.7) + randf_range(-0.35, 0.0), randf_range(0.975, 1.025))
	for cue in WeaponHandling.cycle_cues(kind):
		_waiting.append([float(cue[0]), cue[1]])


## Play every contact the reload has passed since the last frame.
func follow_reload(kind: String, before: float, after: float, dry: bool) -> void:
	if silent:
		return
	for cue in WeaponHandling.plan(kind, dry)["cues"]:
		if before < float(cue[0]) and after >= float(cue[0]):
			var name := String(cue[1])
			var pitch := _parts_pitch(kind) * randf_range(0.97, 1.03)
			# The magazine's own metal or polymer, over the weight of a real one going home.
			if name.begins_with("mag_out_"):
				_play_db("reload_mag_out", -10.2, pitch)
				_play_db(name, -4.0, pitch)
			elif name.begins_with("mag_in_"):
				_play_db("reload_mag_in", -8.2, pitch)
				_play_db(name, -3.0, pitch)
			else:
				_play(name, 0.8, pitch)


func _parts_pitch(kind: String) -> float:
	return GUNS[kind][2] if GUNS.has(kind) else 1.0


## Bots walk through here. The player's own steps go straight to WorldSfx.
func play_footstep(_left: bool, pace: float, crouching: bool, sprinting: bool) -> void:
	var walker := get_parent() as CharacterBody3D
	if walker and spatial_movement:
		WorldSfx.other_step(walker.global_position, WorldSfx.surface_under(walker), pace, crouching, sprinting)


func play_landing(weight: float) -> void:
	var walker := get_parent() as CharacterBody3D
	if walker and spatial_movement:
		WorldSfx.other_land(walker.global_position, lerpf(3.0, 8.5, weight), WorldSfx.surface_under(walker))


func play_dry() -> void:
	if silent:
		return
	var group := String(GUNS[_kind][0]) if GUNS.has(_kind) else "pistol"
	_start(_next_voice(), _take("dry", CLASSES[group]["dry"]), -8.0, _parts_pitch(_kind) * randf_range(0.97, 1.03))


func play_cue(name: String) -> void:
	if WorldSfx.MARKS.has(name):
		if not spatial:
			WorldSfx.mark(name)
			_play_confirm(name)
		return
	_play(name, 0.6, randf_range(0.98, 1.02))


## A short procedural confirm on top of the recorded mark, so body, armor, headshot and kill
## stay distinct even when several land in one burst.
func _play_confirm(name: String) -> void:
	if silent or not Settings.get_value("hit_sounds"):
		return
	var kind: int = HitFeedback.kind_of_cue(name)
	var clip: AudioStreamWAV = HitFeedback.confirm_clip(kind)
	var level := -11.5
	match kind:
		HitFeedback.Kind.HEAD:
			level = -8.4
		HitFeedback.Kind.ARMOR, HitFeedback.Kind.CRACK:
			level = -10.0
		HitFeedback.Kind.KILL:
			level = -8.5
	_start(_next_voice(), clip, level, randf_range(0.98, 1.02))


func blast_clip() -> AudioStream:
	if not _clips.has("blast"):
		_clips["blast"] = _blast()
	return _clips["blast"]


## First take of a class profile, for checks that compare weapons without a speaker.
func profile_clip(kind: String, suppressed: bool = false) -> AudioStreamWAV:
	var group := String(GUNS[kind][0]) if GUNS.has(kind) else "pistol"
	var what := "quiet" if suppressed and CLASSES.get(group, {}).has("quiet") else "shot"
	var takes := _every_take(what, group)
	return takes[0] as AudioStreamWAV if not takes.is_empty() else null


func reload_clip(which: String) -> AudioStreamWAV:
	return _clip(which) as AudioStreamWAV


func class_of(kind: String) -> String:
	return String(GUNS[kind][0]) if GUNS.has(kind) else ""


func play_blast() -> void:
	_play("blast", 1.0, randf_range(0.94, 1.04))


## "" is off. idle ticks over, rev is the trigger held in the air, cut is the chain biting.
func set_saw(state: String) -> void:
	if silent or state == _saw_state:
		return
	_saw_state = state
	if state == "":
		_saw.stop()
		return
	_saw.stream = _clip("saw_" + state)
	_saw.volume_db = linear_to_db(SAW_LEVEL[state])
	_saw.play()


## The firearm clips recorded for every gun are in one folder, the parts of each gun in another.
func _clip(clip: String) -> AudioStream:
	if not _clips.has(clip):
		if clip.begins_with("saw_"):
			var folder := FOLDER
			_clips[clip] = _load(folder + clip + ".wav")
			if clip != "saw_start" and _clips[clip]:
				_clips[clip].loop_mode = AudioStreamWAV.LOOP_FORWARD
				_clips[clip].loop_end = int(_clips[clip].get_length() * _clips[clip].mix_rate)
		else:
			var made := _synth_part(clip)
			if made:
				_clips[clip] = made
			else:
				var folder := SFX_FOLDER if clip in ["shot_crossbow", "reload_mag_out", "reload_mag_in"] else FOLDER
				_clips[clip] = _load(folder + clip + ".wav")
	return _clips[clip]


func _load(path: String) -> AudioStreamWAV:
	return load(path) as AudioStreamWAV if ResourceLoader.exists(path) else null


func _every_take(what: String, group: String) -> Array:
	var clip := what + "_" + group
	if not _clips.has(clip):
		var takes: Array = []
		for i in TAKES[what]:
			takes.append(_synth_take(what, group, i + 1))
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


func _blast() -> AudioStreamWAV:
	var n := int(MIX * 0.55)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var prev := 0.0
	for i in n:
		var t := float(i) / float(MIX)
		var env := exp(-t * 6.5)
		var noise := rng.randf() * 2.0 - 1.0
		prev = prev * 0.7 + noise * 0.3
		var boom := sin(t * 58.0 * TAU) * exp(-t * 5.5)
		samples[i] = (prev * 0.55 + boom * 0.62) * env
	return _wav(samples, false)


func _thud(seconds: float, hz: float, gain: float, decay: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * seconds))
	var rng := RandomNumberGenerator.new()
	rng.seed = 113
	var body := 0.0
	for i in samples.size():
		var t := float(i) / MIX
		body = lerpf(body, rng.randf_range(-1.0, 1.0), 0.25)
		samples[i] = (sin(t * hz * TAU) * 0.55 + body * 0.6) * exp(-t * decay) * gain
	return _wav(samples, false)


func _chime(notes: Array, length: float = 0.11) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * (length * notes.size() + 0.15)))
	for n in notes.size():
		var start := int(MIX * length * n)
		for i in range(start, samples.size()):
			var t := float(i - start) / MIX
			samples[i] += sin(t * float(notes[n]) * TAU) * exp(-t * 11.0) * minf(t / 0.004, 1.0) * 0.32
	return _wav(samples, false)


func _mech(seconds: float, hz: float, gain: float) -> AudioStreamWAV:
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	for i in n:
		var t := float(i) / float(MIX)
		var env := 0.0
		if t < 0.04:
			env = exp(-t * 40.0)
		elif t > seconds * 0.45 and t < seconds * 0.45 + 0.05:
			env = exp(-(t - seconds * 0.45) * 38.0)
		var noise := rng.randf() * 2.0 - 1.0
		samples[i] = (sin(t * hz * TAU) * 0.45 + noise * 0.25) * env * gain
	return _wav(samples, false)


func _synth_take(what: String, group: String, take: int) -> AudioStreamWAV:
	if what == "dry":
		return _synth_dry(group, take)
	var spec: Dictionary = PROFILES.get(group, PROFILES["rifle"])
	var quiet := what == "quiet"
	var tail := what == "tail"
	var seconds: float = float(spec["tail"] if tail else spec["len"])
	if quiet:
		seconds *= 0.94
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + take * 97 + group.hash() + what.hash()
	var crack: float = float(spec["crack"]) * (0.28 if quiet else 1.0) * (0.22 if tail else 1.0)
	var body: float = float(spec["body"]) * (0.42 if quiet else 1.0) * (0.55 if tail else 1.0)
	var boom: float = float(spec["boom"]) * (0.18 if quiet else 1.0) * (0.70 if tail else 1.0)
	var hz: float = float(spec["hz"]) * (1.0 + 0.018 * float(take - 2))
	var mech_at: float = float(spec["mech"])
	var mech_hz: float = float(spec["mech_hz"])
	var prev := 0.0
	var hiss := 0.0
	for i in n:
		var t := float(i) / float(MIX)
		var noise := rng.randf() * 2.0 - 1.0
		prev = prev * (0.42 if quiet else 0.18) + noise * (0.58 if quiet else 0.82)
		hiss = hiss * 0.72 + noise * 0.28
		var snap_env := exp(-t * (92.0 if quiet else (70.0 if group == "smg" else 54.0)))
		var body_env := exp(-t * (18.0 if tail else (14.0 if group in ["shotgun", "sniper"] else 22.0)))
		var boom_env := exp(-t * (7.5 if tail else (9.0 if group in ["shotgun", "sniper"] else 13.0)))
		var crack_s := prev * snap_env * crack
		var body_s := (sin(t * hz * TAU) * 0.62 + hiss * 0.38) * body_env * body
		var boom_s := sin(t * hz * 0.48 * TAU) * boom_env * boom
		var puff := hiss * exp(-t * (11.0 if quiet else 16.0)) * (0.34 if quiet else 0.08)
		var mech := 0.0
		if mech_at > 0.0 and not quiet and t >= mech_at:
			var mt := t - mech_at
			mech = (sin(mt * mech_hz * TAU) * 0.55 + noise * 0.35) * exp(-mt * 48.0) * 0.28
		var sample := crack_s + body_s + boom_s + puff + mech
		if tail:
			sample *= 0.55 + 0.45 * exp(-t * 4.0)
		samples[i] = sample
	return _wav(samples, false)


func _synth_dry(group: String, take: int) -> AudioStreamWAV:
	var heavy := group == "heavy"
	var rifle := group == "rifle"
	var seconds := 0.09 if heavy else (0.07 if rifle else 0.055)
	var hz := 420.0 if heavy else (780.0 if rifle else 1240.0)
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 440 + take * 13 + group.hash()
	for i in n:
		var t := float(i) / float(MIX)
		var noise := rng.randf() * 2.0 - 1.0
		var env := exp(-t * (38.0 if heavy else 56.0))
		samples[i] = (sin(t * hz * TAU) * 0.55 + noise * 0.32) * env * (0.85 if heavy else 0.7)
	return _wav(samples, false)


func _synth_part(clip: String) -> AudioStreamWAV:
	if clip in ["reload_mag_out"] or clip.begins_with("mag_out_"):
		return _synth_mag(false, clip)
	if clip in ["reload_mag_in"] or clip.begins_with("mag_in_"):
		return _synth_mag(true, clip)
	if clip.begins_with("shot_"):
		return _synth_take("shot", "rifle" if "rpg" in clip or "crossbow" in clip else "pistol", 1)
	match clip:
		"bolt_open":
			return _mech(0.09, 540.0, 0.85)
		"bolt_close":
			return _mech(0.08, 720.0, 0.9)
		"pump_back":
			return _mech(0.11, 280.0, 0.95)
		"pump_forward":
			return _mech(0.10, 340.0, 1.0)
		"grab", "belt", "round_in", "shell_in", "dry":
			return _mech(0.07, 860.0 if clip != "dry" else 1180.0, 0.7)
		"charge_back_light", "charge_back_slide", "charge_back_heavy":
			return _mech(0.08, 640.0 if "heavy" in clip else 900.0, 0.8)
		"charge_forward_light", "charge_forward_slide", "charge_forward_heavy":
			return _mech(0.07, 780.0 if "heavy" in clip else 1040.0, 0.85)
		"cover_open", "cover_close", "cylinder_open", "cylinder_close", "cylinder_eject", "cylinder_load":
			return _mech(0.10, 380.0, 0.8)
		"crossbow_draw", "crossbow_latch", "crossbow_seat", "cord_pull", "rocket_lock", "rocket_slide":
			return _mech(0.12, 240.0, 0.75)
		_:
			return _mech(0.08, 700.0, 0.65)


func _synth_mag(seating: bool, clip: String) -> AudioStreamWAV:
	var pistol := "pistol" in clip
	var steel := "steel" in clip or "heavy" in clip
	var seconds := 0.11 if seating else 0.09
	var n := int(MIX * seconds)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 220 + clip.hash()
	var click_hz := 1480.0 if pistol else (860.0 if steel else 1120.0)
	var seat_hz := 160.0 if seating else 240.0
	if not pistol:
		seat_hz *= 0.86
	for i in n:
		var t := float(i) / float(MIX)
		var noise := rng.randf() * 2.0 - 1.0
		var click := 0.0
		if t < 0.018:
			click = (sin(t * click_hz * TAU) * 0.6 + noise * 0.4) * exp(-t * 90.0)
		var scrape := noise * 0.18 * exp(-t * 22.0) if not seating else 0.0
		var seat := 0.0
		if seating and t > 0.028:
			var st := t - 0.028
			seat = (sin(st * seat_hz * TAU) * 0.7 + noise * 0.22) * exp(-st * 28.0)
		samples[i] = click * 0.85 + scrape + seat * (0.95 if seating else 0.0)
	return _wav(samples, false)


func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	# Too loud is turned down as a whole: cutting off the tips would crackle.
	var peak := 0.0
	for sample in samples:
		peak = maxf(peak, absf(sample))
	var gain := minf(1.0, 0.9 / maxf(peak, 0.001))
	for i in samples.size():
		var s := int(samples[i] * gain * 32767.0)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
