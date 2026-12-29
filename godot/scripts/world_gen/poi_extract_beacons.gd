extends Node3D
## POI extraction beacons and the timed airlift loop.
##
## Seven grounded terminals stand at the major places. [E] calls an airlift: a flare,
## a klaxon, a WorldStimuli pulse that draws zombies, and a 45–60 s hold inside the
## zone. Completing the hold banks carried loot, pays Extraction Survival XP and a
## rarity bonus, both multiplied by PublicWorldEvents.get_night_loot_bonus().

const Places := preload("res://scripts/world_gen/live_places.gd")
const MeshKit := preload("res://scripts/world_gen/poi_extract_mesh.gd")
const Hud := preload("res://scripts/world_gen/poi_extract_hud.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Events := preload("res://scripts/world_gen/public_world_events.gd")

const HOLD := 52.0
const ZONE := 9.0
const REACH := 3.3
const ABORT_OUT := 8.0
const COOLDOWN := 90.0
const STIM_RADIUS := 118.0
const LURE_RADIUS := 86.0
const XP_BASE := 120
const WAVE_GAP := 7.5

## [id, display name, pad, x, z, yaw]
const SITES: Array[Array] = [
	[&"town", "Town Plaza", &"main_street", -7.4, -15.2, 0.0],
	[&"lodge", "Mountain Lodge", &"timber_lodge", 7.6, -11.4, 90.0],
	[&"airfield", "Red Mesa Airfield", &"airfield", 16.8, -68.5, 0.0],
	[&"yard", "Industrial Yard", &"kelp_bay_port", 30.2, 64.0, 90.0],
	[&"harbor", "Kelp Bay Harbor", &"kelp_bay_port", 5.4, 12.6, 180.0],
	[&"city", "Kelp Bay City", &"kelp_bay_city", 60.0, -24.0, 180.0],
	[&"suburb", "Maple Heights", &"maple_heights", 40.0, 46.0, 180.0],
	[&"farms", "Millbrook", &"millbrook", -36.0, 24.0, 180.0],
	[&"mine", "Cinder Ridge", &"cinder_ridge", 22.0, 116.0, -90.0],
	[&"gulch", "Silver Gulch", &"silver_gulch", 2.0, -46.0, 0.0],
	[&"cove", "Gull Cove", &"gull_cove", -38.0, 60.0, 0.0],
]

enum Phase { IDLE, LIVE, PAUSED, COOL }

var hold_seconds := HOLD
var abort_out := ABORT_OUT
var cooldown := COOLDOWN
var zone: Node3D
## Something near the player moves by itself, so present() is wanted in every frame.
var stirs := true
var player: Node3D
var stash
var hud
var rows: Array[Dictionary] = []
var views: Array[Node3D] = []
var last_stimuli := 0
var last_bonus: Dictionary = {}
var completed := 0
var aborted := 0

var _shown := false
var _clock := 0.0
var _klaxon: AudioStream
var _flare_shot: AudioStream
var _wave_wait := 0.0
var _waves: Array[Dictionary] = []
var _pay_wait := -1
var _dice := RandomNumberGenerator.new()


func setup(live_zone: Node3D, who: Node3D, with_view := true) -> void:
	name = "PoiExtractBeacons"
	zone = live_zone
	player = who
	_shown = with_view
	_fill_sites()
	if _shown:
		_klaxon = _tone(0.72, 196.0, 0.22, true)
		_flare_shot = _tone(0.38, 420.0, 0.12, false)


func boot_rules() -> void:
	name = "PoiExtractBeacons"
	_shown = false
	_fill_sites()


func _ready() -> void:
	if rows.is_empty():
		_fill_sites()
	_dice.randomize()
	if not _shown or zone == null:
		return
	hud = Hud.new()
	add_child(hud)
	for i in rows.size():
		views.append(_raise(i))
	present(0.0)


func _fill_sites() -> void:
	if not rows.is_empty():
		return
	for site: Array in SITES:
		var at := Places.stand([site[2], site[3], site[4]])
		rows.append({
			"id": site[0],
			"name": site[1],
			"pad": site[2],
			"at": at,
			"yaw": float(site[5]),
			"phase": Phase.IDLE,
			"left": 0.0,
			"out": 0.0,
			"cool": 0.0,
			"held": 0.0,
		})


func site_count() -> int:
	return SITES.size()


func index_of(id: StringName) -> int:
	for i in rows.size():
		if rows[i]["id"] == id:
			return i
	return -1


func beacon_at(i: int) -> Vector3:
	return rows[i]["at"] if i >= 0 and i < rows.size() else Vector3.ZERO


func phase_of(i: int) -> int:
	return int(rows[i]["phase"]) if i >= 0 and i < rows.size() else Phase.IDLE


func left_of(i: int) -> float:
	return float(rows[i]["left"]) if i >= 0 and i < rows.size() else 0.0


func active(i: int) -> bool:
	var phase := phase_of(i)
	return phase == Phase.LIVE or phase == Phase.PAUSED


func grounded(i: int) -> bool:
	if i < 0 or i >= rows.size():
		return false
	var at: Vector3 = rows[i]["at"]
	return absf(at.y - Places.height_at(at.x, at.z)) < 0.08


func led_energy(i: int) -> float:
	if i < 0 or i >= views.size():
		return MeshKit.LED_GLOW
	var body := views[i].get_node_or_null(^"Beacon") as Node3D
	return MeshKit.led_energy(body)


func near_beacon(spot: Vector3, reach := REACH) -> int:
	var best := -1
	var gap := reach
	for i in rows.size():
		var d := _flat(spot, rows[i]["at"])
		if d <= gap and absf(spot.y - rows[i]["at"].y) < 3.2:
			gap = d
			best = i
	return best


func in_zone(i: int, spot: Vector3) -> bool:
	if i < 0 or i >= rows.size():
		return false
	return _flat(spot, rows[i]["at"]) <= ZONE and absf(spot.y - rows[i]["at"].y) < 4.0


## For aim_use.gd: ["beacon", number].
func weigh(look: RefCounted) -> void:
	for i in views.size():
		look.thing(["beacon", i], views[i])


func offer(i: int, key: String) -> Dictionary:
	var phase := phase_of(i)
	if phase == Phase.COOL:
		return {"text": "BEACON READY IN %d" % ceili(float(rows[i]["cool"])), "act": "", "i": i}
	if phase == Phase.LIVE or phase == Phase.PAUSED:
		return {"text": "HOLD THE EXTRACTION ZONE", "act": "", "i": i}
	return {"text": "%s  Call Airlift" % key, "act": "call", "i": i}


func start(i: int, spot: Vector3, reach := REACH) -> bool:
	if i < 0 or i >= rows.size() or phase_of(i) != Phase.IDLE:
		return false
	if not _near(spot, rows[i]["at"], reach):
		return false
	rows[i]["phase"] = Phase.LIVE
	rows[i]["left"] = hold_seconds
	rows[i]["held"] = hold_seconds
	rows[i]["out"] = 0.0
	_wave_wait = 0.4
	_pulse(i)
	_fire_flare(i)
	_announce_start(i)
	return true


func tick(delta: float, bodies: Array) -> void:
	_clock += delta
	for i in rows.size():
		var row: Dictionary = rows[i]
		match int(row["phase"]):
			Phase.COOL:
				row["cool"] = maxf(0.0, float(row["cool"]) - delta)
				if float(row["cool"]) <= 0.0:
					row["phase"] = Phase.IDLE
					row["cool"] = 0.0
			Phase.LIVE, Phase.PAUSED:
				_tick_live(i, delta, bodies)
	_tick_waves(delta)
	if _pay_wait >= 0:
		_settle(_pay_wait)
		_pay_wait = -1


func present(delta: float) -> void:
	if not _shown or zone == null:
		_refresh_hud()
		return
	var here := player.global_position if player else Vector3.ZERO
	stirs = false
	for i in rows.size():
		if i >= views.size():
			break
		var view := views[i]
		var stands: Vector3 = zone.to_global(rows[i]["at"])
		# Setting it again would move everything that hangs from it.
		if view.global_position.distance_squared_to(stands) > 0.0001:
			view.global_position = stands
		var body := view.get_node(^"Beacon") as Node3D
		MeshKit.set_status(body, _look(i))
		if active(i):
			_pulse(i)
		_klaxon_at(view, active(i), view.global_position.distance_to(here) < 48.0)
		_flare_tick(view, delta, active(i))
		stirs = stirs or active(i) or float(view.get_node(^"Flare").get_meta("life", 0.0)) > 0.0
	_refresh_hud()


func take_waves() -> Array[Dictionary]:
	var out := _waves.duplicate()
	_waves.clear()
	return out


func map_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for row in rows:
		if int(row["phase"]) == Phase.LIVE or int(row["phase"]) == Phase.PAUSED:
			var at: Vector3 = row["at"]
			spots.append(Vector2(at.x, at.z))
	return spots


func pack() -> Array:
	var packed: Array = []
	for row in rows:
		packed.append([int(row["phase"]), snappedf(float(row["left"]), 0.1), snappedf(float(row["cool"]), 0.1), snappedf(float(row["out"]), 0.1)])
	return packed


static func unpack(payload: Variant) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if typeof(payload) != TYPE_ARRAY:
		return found
	for i in mini(payload.size(), SITES.size()):
		var row: Variant = payload[i]
		if typeof(row) != TYPE_ARRAY or row.size() < 3:
			continue
		if typeof(row[0]) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		found.append({
			"phase": clampi(int(row[0]), 0, Phase.COOL),
			"left": maxf(0.0, float(row[1])),
			"cool": maxf(0.0, float(row[2])),
			"out": maxf(0.0, float(row[3]) if row.size() > 3 else 0.0),
		})
	return found


func follow(payload: Variant) -> void:
	var next := unpack(payload)
	for i in mini(rows.size(), next.size()):
		var was := int(rows[i]["phase"])
		rows[i]["phase"] = next[i]["phase"]
		rows[i]["left"] = next[i]["left"]
		rows[i]["cool"] = next[i]["cool"]
		rows[i]["out"] = next[i]["out"]
		if was == Phase.IDLE and active(i):
			_pulse(i)
			_fire_flare(i)
			_announce_start(i)
		elif (was == Phase.LIVE or was == Phase.PAUSED) and int(rows[i]["phase"]) == Phase.COOL:
			_pay_wait = i


func night_risk() -> float:
	return Events.get_night_loot_bonus()


func survival_xp(night_bonus := -1.0) -> int:
	var mult := night_risk() if night_bonus < 0.0 else night_bonus
	return maxi(0, int(round(float(XP_BASE) * mult)))


func rarity_bonus(night := false, night_bonus := -1.0) -> int:
	var mult := night_risk() if night_bonus < 0.0 else night_bonus
	var tier := Rarity.roll("night_bonus" if night or mult > 1.0 else "poi_crate", _dice, night or mult > 1.0)
	if mult > 1.0:
		tier = maxi(tier, Rarity.roll("supply_drop", _dice, true))
		tier = mini(tier + (1 if _dice.randf() < 0.35 * (mult - 1.0) else 0), Rarity.Tier.LEGENDARY)
	return Rarity.clamp_tier(tier)


func bonus_preview(night_bonus: float) -> Dictionary:
	return {"xp": survival_xp(night_bonus), "mult": night_bonus, "night": night_bonus > 1.0}


func shift_world(_by: Vector3) -> void:
	if zone == null:
		return
	for i in views.size():
		views[i].global_position = zone.to_global(rows[i]["at"])


func stimuli_live() -> bool:
	return last_stimuli > 0 and WorldStimuli.count() > 0


func _tick_live(i: int, delta: float, bodies: Array) -> void:
	var row: Dictionary = rows[i]
	var inside := _anyone_in(i, bodies)
	if inside:
		row["phase"] = Phase.LIVE
		row["out"] = 0.0
		row["left"] = maxf(0.0, float(row["left"]) - delta)
		_pulse(i)
		if float(row["left"]) <= 0.0:
			_complete(i)
	else:
		row["phase"] = Phase.PAUSED
		row["out"] = float(row["out"]) + delta
		_pulse(i)
		if float(row["out"]) >= abort_out:
			_abort(i, "Left the extraction zone")


func _anyone_in(i: int, bodies: Array) -> bool:
	for body: Variant in bodies:
		if body is Vector3 and in_zone(i, body):
			return true
	return false


func _complete(i: int) -> void:
	rows[i]["phase"] = Phase.COOL
	rows[i]["left"] = 0.0
	rows[i]["cool"] = cooldown
	rows[i]["out"] = 0.0
	completed += 1
	WorldStimuli.drop_lure(_lure_id(i))
	_pay_wait = i


func _abort(i: int, why: String) -> void:
	rows[i]["phase"] = Phase.IDLE
	rows[i]["left"] = 0.0
	rows[i]["out"] = 0.0
	aborted += 1
	WorldStimuli.drop_lure(_lure_id(i))
	if hud:
		hud.hide_run()
		hud.announce("EXTRACTION ABORTED", why, "bad")
	_stop_klaxon(i)


func _settle(i: int) -> void:
	if player and zone and not in_zone(i, zone.to_local(player.global_position)):
		if hud:
			hud.hide_run()
			hud.announce("AIRLIFT LEFT WITHOUT YOU", "Stay inside the ring until the timer ends", "bad")
		_stop_klaxon(i)
		return
	var night := night_risk() > 1.0
	var xp := survival_xp()
	var tier := rarity_bonus(night)
	var banked := _bank_loot()
	_raise_rarity(tier)
	if Career:
		Career.note_extract(xp)
	last_bonus = {"xp": xp, "tier": tier, "mult": night_risk(), "banked": banked, "name": rows[i]["name"]}
	if hud:
		hud.hide_run()
		hud.announce("AIRLIFT COMPLETE", "%s   +%d XP   x%.1f night risk   %s" % [rows[i]["name"], xp, night_risk(), Rarity.tier_name(tier)], "ok")
	if player and player.get("_audio"):
		player._audio.play_cue("extract")
	_stop_klaxon(i)


func _bank_loot() -> int:
	if stash == null or player == null:
		return 0
	if stash.has_method("secure_extract"):
		return int(stash.secure_extract())
	return 0


func _raise_rarity(tier: int) -> void:
	if player == null or not player.has_method("loot_rarity_of"):
		return
	var kind := String(player.weapon)
	if kind == "" or Weapons.is_melee(kind):
		return
	if player.loot_rarity_of(kind) < tier:
		player.set_loot_rarity(kind, tier)


func _pulse(i: int) -> void:
	var at := _scene_at(i)
	WorldStimuli.horn(at, self)
	WorldStimuli.sound(WorldStimuli.Kind.HORN, at, STIM_RADIUS, self)
	WorldStimuli.lure(_lure_id(i), at, LURE_RADIUS, 2.4)
	last_stimuli = WorldStimuli.count()


func _lure_id(i: int) -> int:
	return 9100 + i


func _tick_waves(delta: float) -> void:
	var live := -1
	var progress := 0.0
	for i in rows.size():
		if active(i):
			live = i
			progress = 1.0 - float(rows[i]["left"]) / maxf(float(rows[i]["held"]), 0.01)
			break
	if live < 0:
		_wave_wait = 0.0
		return
	_wave_wait -= delta
	if _wave_wait > 0.0:
		return
	_wave_wait = lerpf(WAVE_GAP, 3.4, clampf(progress, 0.0, 1.0))
	var count := 2 + int(progress * 4.0)
	_waves.append({"at": rows[live]["at"], "spread": 16.0 + progress * 8.0, "count": count})


func _refresh_hud() -> void:
	if hud == null:
		return
	var shown := -1
	var here := Vector3.ZERO
	if player and zone:
		here = zone.to_local(player.global_position)
	for i in rows.size():
		if active(i) and (player == null or in_zone(i, here) or phase_of(i) == Phase.PAUSED):
			shown = i
			break
	if shown < 0:
		hud.hide_run()
		return
	var paused := phase_of(shown) == Phase.PAUSED
	var note := "RETURN TO THE ZONE" if paused else "STAY IN THE RING"
	if paused:
		note = "PAUSED  ·  RETURN IN %d" % ceili(abort_out - float(rows[shown]["out"]))
	hud.show_run(String(rows[shown]["name"]).to_upper(), float(rows[shown]["left"]), float(rows[shown]["held"]), note, paused)


func _announce_start(i: int) -> void:
	if hud:
		hud.announce("AIRLIFT CALLED", "%s  ·  hold the zone" % rows[i]["name"], "gold")


func _look(i: int) -> String:
	match phase_of(i):
		Phase.LIVE:
			return "live"
		Phase.PAUSED:
			return "paused"
		Phase.COOL:
			return "cool"
		_:
			return "idle"


func _raise(i: int) -> Node3D:
	var root := Node3D.new()
	root.name = "ExtractBeacon%d" % i
	root.add_to_group("extract")
	add_child(root)
	root.global_position = zone.to_global(rows[i]["at"])
	var body := MeshKit.beacon()
	body.rotation.y = deg_to_rad(float(rows[i]["yaw"]))
	root.add_child(body)
	var flare := MeshInstance3D.new()
	flare.name = "Flare"
	var shot := SphereMesh.new()
	shot.radius = 0.16
	shot.height = 0.32
	flare.mesh = shot
	flare.material_override = MeshKit.paint(Color("FF4A2A"), true)
	flare.visible = false
	flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flare)
	var light := OmniLight3D.new()
	light.name = "FlareLight"
	light.light_color = Color("FF6A3A")
	light.light_energy = 0.0
	light.omni_range = 22.0
	light.shadow_enabled = false
	root.add_child(light)
	var voice := AudioStreamPlayer3D.new()
	voice.name = "Klaxon"
	voice.stream = _klaxon
	voice.max_distance = 64.0
	voice.unit_size = 10.0
	voice.volume_db = -7.0
	voice.bus = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"
	root.add_child(voice)
	return root


func _fire_flare(i: int) -> void:
	if i < 0 or i >= views.size():
		return
	var flare := views[i].get_node_or_null(^"Flare") as MeshInstance3D
	if flare:
		flare.visible = true
		flare.position = Vector3(0.52, 1.4, -0.28)
		flare.set_meta("life", 3.6)
	var light := views[i].get_node_or_null(^"FlareLight") as OmniLight3D
	if light:
		light.light_energy = 6.5
		light.position = Vector3(0.52, 2.2, -0.28)
	if _flare_shot and DisplayServer.get_name() != "headless":
		var pop := AudioStreamPlayer3D.new()
		pop.stream = _flare_shot
		pop.max_distance = 80.0
		pop.volume_db = -4.0
		add_child(pop)
		pop.global_position = views[i].global_position + Vector3.UP * 1.6
		pop.finished.connect(pop.queue_free)
		pop.play()


func _flare_tick(view: Node3D, delta: float, live: bool) -> void:
	var flare := view.get_node_or_null(^"Flare") as MeshInstance3D
	var light := view.get_node_or_null(^"FlareLight") as OmniLight3D
	if flare == null:
		return
	var life := float(flare.get_meta("life", 0.0))
	if live:
		life = maxf(life, 0.8)
	life = maxf(0.0, life - delta)
	flare.set_meta("life", life)
	flare.visible = life > 0.0
	if flare.visible:
		flare.position.y += delta * 18.0
	if light:
		light.light_energy = 6.5 * clampf(life / 1.2, 0.0, 1.0) if flare.visible else 0.0
		light.position = flare.position


func _klaxon_at(view: Node3D, on: bool, near: bool) -> void:
	var voice := view.get_node_or_null(^"Klaxon") as AudioStreamPlayer3D
	if voice == null:
		return
	if on and near and DisplayServer.get_name() != "headless":
		if not voice.playing:
			voice.play()
	elif voice.playing:
		voice.stop()


func _stop_klaxon(i: int) -> void:
	if i < 0 or i >= views.size():
		return
	var voice := views[i].get_node_or_null(^"Klaxon") as AudioStreamPlayer3D
	if voice and voice.playing:
		voice.stop()


func _scene_at(i: int) -> Vector3:
	if zone:
		return zone.to_global(rows[i]["at"])
	return rows[i]["at"]


func _near(spot: Vector3, at: Vector3, reach: float) -> bool:
	return _flat(spot, at) <= reach and absf(spot.y - at.y) < 3.2


func _flat(spot: Vector3, at: Vector3) -> float:
	return Vector2(spot.x - at.x, spot.z - at.z).length()


func _tone(seconds: float, freq: float, grit: float, loop: bool) -> AudioStreamWAV:
	var rate := 22050
	var samples := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	for n in samples:
		var t := float(n) / float(rate)
		var env := 1.0
		var tone := freq
		if loop:
			tone = freq * (1.0 if fmod(t, 0.36) < 0.18 else 1.34)
			env = 0.55 + 0.45 * absf(sin(TAU * 2.8 * t))
		else:
			env = clampf(t / 0.04, 0.0, 1.0) * clampf((seconds - t) / 0.1, 0.0, 1.0)
			tone = lerpf(freq, freq * 0.42, t / seconds)
		var wave := sin(TAU * tone * t) * 0.62 + sin(TAU * tone * 2.01 * t) * 0.16
		wave += (rng.randf() * 2.0 - 1.0) * grit * 0.22
		var sample := int(clampf(wave * env, -1.0, 1.0) * 24000.0)
		data[n * 2] = sample & 255
		data[n * 2 + 1] = (sample >> 8) & 255
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples
	return wav
