class_name RadioSystem
extends Node3D
## Handheld shortwave radio for the open world.
##
## [N] tap powers the set and cycles Off → 121.5 → 162.4 → 146.5 → Off.
## Hold [N] for the dial: the music stations, the three channels, and Speaker (loud, zombies hear it)
## or Earpiece (quiet). In a vehicle the same key works the vehicle's own radio.
## On the squad channel, [J] [K] ['] [I] send Need backup, Moving to extract,
## Hostiles spotted and All clear.

const Hud := preload("res://scripts/world_gen/radio_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Events := preload("res://scripts/world_gen/world_events.gd")
const PublicEvents := preload("res://scripts/world_gen/public_world_events.gd")
const Extract := preload("res://scripts/world_gen/poi_extract_beacons.gd")
const Stations := preload("res://scripts/radio/radio_stations.gd")
const Tuner := preload("res://scripts/radio/radio_tuner.gd")
const Wheel := preload("res://scripts/radio/radio_wheel.gd")

const RADIO_KEY := KEY_N
const HOLD := 0.26
const GROUP := &"radio_set"
const SMALL_BUS := &"Handset"
const PLAIN := Color("8B98A5")
const CALLOUT_KEYS := {KEY_J: "backup", KEY_K: "extract", KEY_APOSTROPHE: "hostiles", KEY_I: "clear"}
const CALLOUTS := {
	"backup": "Need backup",
	"extract": "Moving to extract",
	"hostiles": "Hostiles spotted",
	"clear": "All clear",
}
const CHANNELS: Array[Dictionary] = [
	{"id": 1, "mhz": 121.5, "name": "EMERGENCY / DISTRESS"},
	{"id": 2, "mhz": 162.4, "name": "WEATHER & RECON"},
	{"id": 3, "mhz": 146.5, "name": "SQUAD / CLAN"},
]
const POINTS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const REPEAT := 11.0
const SPEAKER_IDLE := 9.0
const SPEAKER_SQUELCH := 13.0
const COOLDOWN_MS := 900
## The names of the hosts' lines for each kind of weather and event.
const SKIES := {
	WorldWeather.State.CLEAR: "clear", WorldWeather.State.OVERCAST: "overcast", WorldWeather.State.MIST: "mist",
	WorldWeather.State.LIGHT_RAIN: "rain", WorldWeather.State.THUNDERSTORM: "storm",
}
const NEWS := {PublicEvents.Kind.CRASH_SITE: "crash", PublicEvents.Kind.NIGHT_DROP: "drop", PublicEvents.Kind.BLACKOUT: "blackout"}
const KINDS: Array[String] = ["backup", "extract", "hostiles", "clear"]

var world: Node
var player: Node3D
var zone: Node3D
var hud: Hud

## Music on the handheld. While it is on, the three channels are not.
var tuner: Tuner
var wheel: Wheel

var powered := false
var channel := 1
var speaker := true
var volume := 0.72
var bulletin := "Radio off"
var traffic := "OFF"
var last_callout := ""
var last_from := ""
var squad_line := ""
var heard: Array[Dictionary] = []
var squelches := 0
var stimuli_pulses := 0

## Checks can pin alerts, weather and posts without a live world.
var forced_alerts: Array[Dictionary] = []
var forced_weather: Dictionary = {}
var forced_recon: Dictionary = {}
var forced_night := false
var listen_net := true

var _hold := 0.0
var _held := false
var _pad := -1  # The controller that holds the dial open.
var _wheel_car: Node3D
var _hold_fired := false
var _repeat := 0.0
var _squelch_left := 0.0
var _seen := ""
var _next_ok_ms := 0
var _voice: AudioStreamPlayer
var _squelch: AudioStreamWAV
var _click: AudioStreamWAV


func setup(host: Node, who: Node3D, live_zone: Node3D = null) -> void:
	world = host
	player = who
	zone = live_zone
	name = "RadioSystem"


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.name = "RadioVoice"
	_voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	add_child(_voice)
	_squelch = _make_squelch()
	_click = _make_click()
	_make_small_bus()
	tuner = Tuner.new()
	tuner.bus = SMALL_BUS
	tuner.changed.connect(_music_changed)
	add_child(tuner)
	wheel = Wheel.new()
	wheel.chosen.connect(_choose)
	add_child(wheel)
	add_to_group(GROUP)
	Tuner.world = _tell_hosts
	hud = Hud.new()
	hud.setup(self)
	add_child(hud)
	_refresh_bulletin(true)


func _unhandled_input(event: InputEvent) -> void:
	if not _can_listen():
		return
	if event is InputEventKey and not event.echo and event.physical_keycode == RADIO_KEY:
		if _is_bound(event):
			return
		if event.pressed:
			_held = true
			_hold = 0.0
			_hold_fired = false
		else:
			if _held and not _hold_fired:
				_tap()
			elif _held:
				wheel.close(true)
			_held = false
			_hold = 0.0
		get_viewport().set_input_as_handled()
		return
	if not powered or channel != 3 or tuner.is_on():
		return
	if event is InputEventKey and event.pressed and not event.echo and CALLOUT_KEYS.has(event.physical_keycode):
		if _is_bound(event):
			return
		send_callout(String(CALLOUT_KEYS[event.physical_keycode]))
		get_viewport().set_input_as_handled()


## Someone who has put one of their own controls on N, J, K, ' or I keeps it.
func _is_bound(event: InputEvent) -> bool:
	if event is InputEventKey and (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		return true
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and event.is_action(action):
			return true
	return false


func _process(delta: float) -> void:
	if _held:
		_hold += delta
		if not _hold_fired and _hold >= HOLD:
			_hold_fired = true
			_open_wheel()
	if _held and not _can_listen():
		_drop_wheel()
	_tick_pad(delta)
	_tick_music()
	_squelch_left = maxf(0.0, _squelch_left - delta)
	_repeat -= delta
	_refresh_bulletin(_repeat <= 0.0)
	_tick_stimuli()
	if hud:
		hud.visible = powered and not Boot.map_open


func _can_listen() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if Boot.map_open or player.get("dying") == true or player.get("match_controls_locked") == true and _car() == null:
		return false
	if player.get("chat_controls_locked") == true or player.get("overlay_locked") == true:
		return false
	return true


## The key in a vehicle is for the vehicle's radio: on, then one station further each time.
func _tap() -> void:
	var car := _car()
	if car == null:
		tap_power()
	else:
		car.use_dash("tune%d" % (posmod(car.station + 1, Stations.LIST.size()) if car.radio_on else car.station), player)


func _car() -> Node3D:
	for car: Node in get_tree().get_nodes_in_group("vehicles"):
		if car.has_method("dash_options") and car.seat_of(player) >= 0:
			return car
	return null


## A controller holds the dial open with its own button, in a vehicle.
func hold_with_pad(pad: int) -> void:
	if _held or not _can_listen():
		return
	_pad = pad
	_held = true
	_hold = 0.0
	_hold_fired = false


func _tick_pad(_delta: float) -> void:
	if _pad < 0 or Input.is_joy_button_pressed(_pad, JOY_BUTTON_DPAD_DOWN):
		return
	_pad = -1
	if _hold_fired:
		wheel.close(true)
	elif _held:
		_tap()
	_held = false


func _drop_wheel() -> void:
	wheel.close(false)
	_held = false
	_pad = -1


func _open_wheel() -> void:
	_wheel_car = _car()
	var rows := Wheel.station_rows()
	rows.push_front(["off", "OFF", "OFF", "Silence", PLAIN])
	if _wheel_car:
		wheel.open("CAR RADIO", rows, str(_wheel_car.station) if _wheel_car.radio_on else "off")
		return
	for row in CHANNELS:
		rows.append(["ch%d" % int(row["id"]), "%.1f" % float(row["mhz"]), String(row["name"]), "Two-way channel", Color("AEBBC9")])
	rows.append(["ear", "EAR" if speaker else "LOUD", "EARPIECE" if speaker else "SPEAKER", "Only you hear it" if speaker else "Loud, and zombies hear it", PLAIN])
	wheel.open("HANDHELD", rows, str(tuner.station) if tuner.is_on() else ("ch%d" % channel if powered else "off"))


func _choose(what: String) -> void:
	if is_instance_valid(_wheel_car):
		if what != "off":
			_wheel_car.use_dash("tune" + what, player)
		elif _wheel_car.radio_on:
			_wheel_car.use_dash("radio", player)
	elif what == "off":
		if powered:
			power_off()
	elif what == "ear":
		toggle_speaker()
	elif what.begins_with("ch"):
		power_on(int(what.substr(2)))
	else:
		play_station(int(what))
	_wheel_car = null


func play_station(which: int) -> void:
	powered = true
	tuner.tune(which)
	_refresh_bulletin(false)


func _music_changed() -> void:
	if tuner.is_on():
		_refresh_bulletin(false)


## A car radio drowns the handheld out, so that waits.
func _tick_music() -> void:
	if not tuner.is_on():
		return
	var car := _car()
	tuner.level = -60.0 if car and car.radio_on else (-9.0 if speaker else -13.0)


## A palm-sized speaker has no bass and little treble.
static func _make_small_bus() -> void:
	if AudioServer.get_bus_index(SMALL_BUS) >= 0:
		return
	var at := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(at, SMALL_BUS)
	AudioServer.set_bus_send(at, &"Music" if AudioServer.get_bus_index("Music") >= 0 else &"Master")
	var low := AudioEffectHighPassFilter.new()
	low.cutoff_hz = 260.0
	AudioServer.add_bus_effect(at, low)
	var high := AudioEffectLowPassFilter.new()
	high.cutoff_hz = 5200.0
	AudioServer.add_bus_effect(at, high)


## What the hosts can look out of the window and see.
func _tell_hosts() -> Dictionary:
	var there := {}
	if zone and is_instance_valid(zone) and zone.get("atmosphere"):
		there["hour"] = float(zone.atmosphere.time_of_day)
		if zone.atmosphere.get("climate"):
			there["weather"] = SKIES.get(zone.atmosphere.climate.state, "")
	var events: Variant = world.get("public_events") if is_instance_valid(world) else null
	if events and events.live():
		there["news"] = NEWS.get(events.kind, "")
		there["place"] = PublicEvents.BLACKOUT_POIS.find(events.poi)
	var drops: Node = world.get_node_or_null("SupplyDrops") if is_instance_valid(world) else null
	there["drop"] = drops != null and drops.map_spot().is_finite()
	return there


## Tap: Off → CH1 → CH2 → CH3 → Off.
func tap_power() -> void:
	if not powered:
		powered = true
		channel = 1
		_play(_click, -10.0)
		_refresh_bulletin(true)
		return
	if channel >= 3 or tuner.is_on():
		power_off()
		return
	channel += 1
	_play(_click, -12.0)
	_refresh_bulletin(true)


func power_on(which := 1) -> void:
	powered = true
	tuner.tune(-1)
	channel = clampi(which, 1, 3)
	_refresh_bulletin(true)


func power_off() -> void:
	powered = false
	tuner.tune(-1)
	traffic = "OFF"
	bulletin = "Radio off"
	_squelch_left = 0.0
	_play(_click, -14.0)


func cycle_channel() -> int:
	if not powered:
		power_on(1)
		return channel
	tuner.tune(-1)
	channel = 1 if channel >= 3 else channel + 1
	_refresh_bulletin(true)
	return channel


func toggle_speaker() -> void:
	speaker = not speaker
	volume = 0.72 if speaker else 0.28
	_play(_click, -13.0)
	_refresh_bulletin(false)


func set_speaker(loud: bool) -> void:
	speaker = loud
	volume = 0.72 if speaker else 0.28


func frequency_mhz() -> float:
	return float(CHANNELS[clampi(channel, 1, 3) - 1]["mhz"])


func frequency_label() -> String:
	if tuner.is_on():
		var dial: String = Stations.LIST[tuner.station]["dial"]
		return dial if dial.ends_with("AM") else dial + " FM"
	return "%.1f MHz" % frequency_mhz() if powered else "—.—— MHz"


func channel_label() -> String:
	if not powered:
		return "CH —  STANDBY"
	if tuner.is_on():
		return Stations.LIST[tuner.station]["name"]
	var row: Dictionary = CHANNELS[channel - 1]
	return "CH %d  %s" % [int(row["id"]), String(row["name"])]


func mode_label() -> String:
	if not powered:
		return "OFF"
	return "SPEAKER" if speaker else "EARPIECE"


func volume_label() -> String:
	return "VOL %d" % int(round(volume * 10.0)) if powered else "VOL 0"


func traffic_label() -> String:
	return traffic if powered else "OFF"


func bulletin_text() -> String:
	return bulletin


func hint_label() -> String:
	if not powered:
		return "[N] Power   Hold [N] Stations"
	if tuner.is_on():
		return "[N] Off   Hold [N] Stations"
	if channel == 3:
		return "[N] Cycle   [J] Backup  [K] Extract"
	return "[N] Cycle   Hold [N] Stations and speaker"


func signal_bars() -> int:
	if not powered:
		return 0
	if tuner.is_on():
		return 4
	if channel == 2:
		return 4 if forced_weather.is_empty() or float(forced_weather.get("fog", 0.0)) < 0.7 else 3
	if channel == 3:
		return 4 if Net.is_online() else 3
	var alert := nearest_alert()
	if alert.is_empty():
		return 1
	var gap := float(alert.get("distance", 9999.0))
	if gap < 180.0:
		return 4
	if gap < 520.0:
		return 3
	if gap < 1400.0:
		return 2
	return 1


func nearest_alert() -> Dictionary:
	var rows := scan_alerts()
	var best: Dictionary = {}
	var gap := INF
	for row in rows:
		var here := float(row.get("distance", INF))
		if here < gap:
			gap = here
			best = row
	return best


func scan_alerts() -> Array[Dictionary]:
	if not forced_alerts.is_empty():
		return forced_alerts.duplicate(true)
	var rows: Array[Dictionary] = []
	var here := _here()
	_add_drop(rows, here)
	_add_air_drop(rows, here)
	_add_public(rows, here)
	_add_extracts(rows, here)
	_add_night_siege(rows, here)
	return rows


func distress_broadcast() -> String:
	var rows := scan_alerts()
	if rows.is_empty():
		return "121.5 STATIC — no distress traffic"
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("distance", INF)) < float(b.get("distance", INF)))
	var lines: PackedStringArray = []
	for row in rows:
		lines.append(format_alert(row))
	return "  |  ".join(lines)


func weather_bulletin() -> String:
	var sky := _weather_now()
	var recon := _recon_now()
	var front := String(sky.get("front", "Clear skies"))
	var now := String(sky.get("now", "Clear"))
	var poi := String(recon.get("poi", "No powered POI in range"))
	return "%s. Now: %s. %s." % [front, now, poi]


static func format_alert(row: Dictionary) -> String:
	var title := String(row.get("title", "DISTRESS"))
	var bearing := String(row.get("bearing", "N"))
	var metres := int(round(float(row.get("distance", 0.0))))
	var extra := String(row.get("extra", "")).strip_edges()
	var line := "%s  %s  %d m" % [title, bearing, metres]
	if extra != "":
		line += "  %s" % extra
	return line


static func bearing_of(here: Vector3, there: Vector3) -> String:
	var dx := there.x - here.x
	var dz := there.z - here.z
	if absf(dx) < 0.05 and absf(dz) < 0.05:
		return "HERE"
	var deg := fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)
	return POINTS[int(round(deg / 45.0)) % 8]


static func distance_of(here: Vector3, there: Vector3) -> float:
	return Vector2(there.x - here.x, there.z - here.z).length()


static func alert_row(title: String, here: Vector3, there: Vector3, extra := "") -> Dictionary:
	return {
		"title": title,
		"at": there,
		"bearing": bearing_of(here, there),
		"distance": distance_of(here, there),
		"extra": extra,
	}


func send_callout(kind: String) -> bool:
	kind = clean_kind(kind)
	if kind == "" or not powered or channel != 3 or tuner.is_on():
		return false
	var now := Time.get_ticks_msec()
	if now < _next_ok_ms:
		return false
	_next_ok_ms = now + COOLDOWN_MS
	var line := String(CALLOUTS[kind])
	_hear_callout(_local_name(), line, true)
	last_callout = line
	if listen_net and Net.is_online():
		Net.send({"op": "ow_radio", "t": "ow_radio", "k": kind, "ch": 3})
	return true


func accept(data: Dictionary) -> bool:
	var clean := clean_packet(data)
	if clean.is_empty():
		return false
	var from := int(clean.get("id", 0))
	if from != 0 and from == Net.local_id:
		return false
	if not powered or channel != 3 or tuner.is_on():
		return false
	var who := String(clean.get("name", "Survivor"))
	_hear_callout(who, String(CALLOUTS[String(clean["k"])]), false)
	return true


static func clean_kind(kind: String) -> String:
	return kind if kind in KINDS else ""


static func clean_packet(data: Dictionary) -> Dictionary:
	var kind := clean_kind(String(data.get("k", "")))
	if kind == "":
		return {}
	if int(data.get("ch", 3)) != 3:
		return {}
	return {
		"k": kind,
		"ch": 3,
		"id": int(data.get("id", 0)),
		"name": String(data.get("name", "")).substr(0, 16),
	}


static func server_accept(rec: Dictionary, data: Dictionary, now_ms: int) -> Dictionary:
	if rec.get("downed", false):
		return {}
	var clean := clean_packet(data)
	if clean.is_empty():
		return {}
	if now_ms < int(rec.get("radio_ok", 0)):
		return {}
	rec["radio_ok"] = now_ms + COOLDOWN_MS
	clean["id"] = int(rec.get("id", 0))
	clean["name"] = String(rec.get("name", "Survivor")).substr(0, 16)
	clean["op"] = "ow_radio"
	clean["t"] = "ow_radio"
	return clean


func speaker_emitting() -> bool:
	return powered and speaker


func stimuli_radius() -> float:
	if not speaker_emitting():
		return 0.0
	return SPEAKER_SQUELCH if _squelch_left > 0.0 else SPEAKER_IDLE


func pulse_stimuli() -> void:
	_tick_stimuli()


func _tick_stimuli() -> void:
	if not speaker_emitting() or player == null or not is_instance_valid(player):
		return
	WorldStimuli.radio(player.global_position, stimuli_radius(), self)
	stimuli_pulses += 1


func _hear_callout(who: String, line: String, mine: bool) -> void:
	last_from = who
	squad_line = "%s: %s" % [who, line]
	bulletin = squad_line
	traffic = "TX" if mine else "RX"
	heard.append({"who": who, "line": line, "mine": mine})
	_squelch_left = 0.85
	squelches += 1
	_play(_squelch, -8.0 if speaker else -18.0)
	_tick_stimuli()


func _refresh_bulletin(force_squelch: bool) -> void:
	if not powered:
		traffic = "OFF"
		bulletin = "Radio off"
		return
	if tuner.is_on():
		var on := tuner.now_playing()
		traffic = "LIVE"
		bulletin = " | ".join(on.filter(func(part: String) -> bool: return part != ""))
		return
	var next := ""
	match channel:
		1:
			next = distress_broadcast()
			traffic = "STATIC" if scan_alerts().is_empty() else "RX"
		2:
			next = weather_bulletin()
			traffic = "RX"
		3:
			if squad_line == "":
				next = "146.5 standing by — [J] backup  [K] extract  ['] hostiles  [I] clear"
				traffic = "STATIC"
			else:
				next = squad_line
				if traffic != "TX" and traffic != "RX":
					traffic = "RX"
		_:
			next = "Radio off"
	var traffic_id := _traffic_id(next)
	var fresh := traffic_id != _seen
	bulletin = next
	if force_squelch or fresh:
		_seen = traffic_id
		_repeat = REPEAT
		if channel != 3 or traffic != "STATIC":
			_squelch_left = 0.55
			squelches += 1
			_play(_squelch, -9.0 if speaker else -19.0)


## Range metres change as the player walks. Those ticks update the plate without a new squelch.
func _traffic_id(text: String) -> String:
	var stable := text
	var rx := RegEx.new()
	rx.compile("\\d+ m")
	stable = rx.sub(stable, "m", true)
	return "%d|%s" % [channel, stable]


func _add_drop(rows: Array[Dictionary], here: Vector3) -> void:
	var view: Variant = world.get("_drop_view") if world else null
	if view == null:
		return
	var state: Dictionary = view.get("state") if view.get("state") is Dictionary else {}
	if state.is_empty():
		return
	var phase := int(state.get("phase", Events.DropPhase.IDLE))
	if phase != Events.DropPhase.INCOMING and phase != Events.DropPhase.LANDED:
		return
	var at: Vector3 = state.get("at", Vector3.ZERO)
	var title := "SUPPLY DROP INBOUND" if phase == Events.DropPhase.INCOMING else "SUPPLY DROP LANDED"
	var poi := ""
	var ids := Places.poi_ids()
	var index := int(state.get("poi", 0))
	if index >= 0 and index < ids.size():
		poi = Places.place_name(ids[index])
	rows.append(alert_row(title, here, at, poi))


func _add_air_drop(rows: Array[Dictionary], here: Vector3) -> void:
	if world == null:
		return
	var drops: Node = world.get_node_or_null("SupplyDrops")
	if drops == null:
		return
	if drops.has_method("map_spot") and drops.map_spot().is_finite():
		var at: Vector3 = drops.drop.site if drops.get("drop") else Vector3.ZERO
		rows.append(alert_row("AIRBORNE SUPPLY DROP", here, at, String(drops.get("radio_line"))))
	if drops.has_method("convoy_map_spot") and drops.convoy_map_spot().is_finite():
		var site: Vector3 = drops.convoy.site if drops.get("convoy") else Vector3.ZERO
		rows.append(alert_row("HIGHWAY CONVOY AMBUSH", here, site, "Roadside wreck"))
	if drops.has_method("flare_map_spot") and drops.flare_map_spot().is_finite():
		var mark: Vector3 = drops.flare.site if drops.get("flare") else Vector3.ZERO
		var hint := String(drops.get("radio_line"))
		rows.append(alert_row("HORIZON DISTRESS FLARE", here, mark, hint))


## A world event crackles in even if the set is off; powering it on then shows the same line.
func hear_world(line: String) -> void:
	if line.strip_edges() == "":
		return
	last_callout = line
	if not powered:
		return
	bulletin = line
	traffic = "RX"
	_squelch_left = 0.7
	squelches += 1
	_play(_squelch, -8.0 if speaker else -18.0)


func _add_public(rows: Array[Dictionary], here: Vector3) -> void:
	var events: Variant = world.get("public_events") if world else null
	if events == null or not events.has_method("live") or not events.live():
		return
	var title := String(events.get("title"))
	if title == "":
		title = String(PublicEvents.TITLES.get(events.get("kind"), "PUBLIC EVENT"))
	rows.append(alert_row(title, here, events.get("site"), "PUBLIC EVENT"))


func _add_extracts(rows: Array[Dictionary], here: Vector3) -> void:
	var lifts: Variant = world.get("extract_beacons") if world else null
	if lifts == null:
		return
	var pack: Array = lifts.get("rows") if lifts.get("rows") is Array else []
	for row in pack:
		var phase := int(row.get("phase", Extract.Phase.IDLE))
		if phase != Extract.Phase.LIVE and phase != Extract.Phase.PAUSED:
			continue
		var at: Vector3 = row.get("at", Vector3.ZERO)
		rows.append(alert_row("POI EXTRACTION BEACON", here, at, String(row.get("name", ""))))


func _is_night() -> bool:
	if forced_night:
		return true
	if zone and zone.get("atmosphere") and zone.atmosphere.has_method("is_night"):
		return zone.atmosphere.is_night()
	return PublicEvents.get_night_loot_bonus() > 1.0


func _add_night_siege(rows: Array[Dictionary], here: Vector3) -> void:
	if not _is_night():
		return
	var events: Variant = world.get("public_events") if world else null
	if events and events.has_method("live") and events.live():
		rows.append(alert_row("NIGHT SIEGE / HIGH-THREAT", here, events.get("site"), "Night alert"))
	var bases: Variant = world.get("clan_bases") if world else null
	if bases == null or not bases.has_method("powered"):
		return
	var count := int(bases.call("base_count")) if bases.has_method("base_count") else 0
	for i in count:
		if not bool(bases.call("powered", i)):
			continue
		var pack: Array = bases.get("bases") if bases.get("bases") is Array else []
		if i >= pack.size():
			continue
		var at: Vector3 = pack[i].get("at", Vector3.ZERO)
		rows.append(alert_row("NIGHT SIEGE / HIGH-THREAT", here, at, String(pack[i].get("name", "Clan base"))))


func _weather_now() -> Dictionary:
	if not forced_weather.is_empty():
		return forced_weather
	var climate: WorldWeather = null
	if zone and zone.get("atmosphere") and zone.atmosphere.get("climate"):
		climate = zone.atmosphere.climate
	if climate == null:
		return {"front": "Clear skies", "now": "Clear", "fog": 0.0}
	var now := WorldWeather.state_name(climate.state)
	var coming := WorldWeather.state_name(climate.target_state)
	var front := "Clear skies"
	if climate.transition < 0.98 and climate.target_state != climate.state:
		match climate.target_state:
			WorldWeather.State.THUNDERSTORM, WorldWeather.State.LIGHT_RAIN:
				front = "Storm approaching"
			WorldWeather.State.MIST:
				front = "Fog rolling in"
			WorldWeather.State.OVERCAST:
				front = "Clouds building"
			WorldWeather.State.CLEAR:
				front = "Clear skies returning"
	else:
		match climate.state:
			WorldWeather.State.THUNDERSTORM, WorldWeather.State.LIGHT_RAIN:
				front = "Storm overhead"
			WorldWeather.State.MIST:
				front = "Fog rolling in"
			WorldWeather.State.OVERCAST:
				front = "Overcast"
			_:
				front = "Clear skies"
	return {"front": front, "now": now if climate.transition >= 0.98 else coming, "fog": climate.fog_intensity}


func _recon_now() -> Dictionary:
	if not forced_recon.is_empty():
		return forced_recon
	var here := _here()
	var poi := "No powered POI in range"
	var gens: Variant = world.get("poi_gens") if world else null
	if gens and gens.get("rows") is Array:
		var best := INF
		var named := ""
		for i in gens.rows.size():
			if gens.has_method("powered") and not gens.powered(i):
				continue
			if not bool(gens.rows[i].get("on", false)):
				continue
			var at: Vector3 = gens.rows[i].get("at", Vector3.ZERO)
			var gap := distance_of(here, at)
			if gap < best:
				best = gap
				named = "%s powered, %s %d m" % [String(gens.rows[i].get("name", "POI")), bearing_of(here, at), int(round(gap))]
		if named != "":
			poi = named
	return {"poi": poi}


func _here() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	if zone:
		return zone.to_local(player.global_position)
	return player.global_position


func _local_name() -> String:
	if world and world.has_method("_local_title"):
		return String(world._local_title())
	return "You"


func _play(stream: AudioStream, db: float) -> void:
	if _voice == null or stream == null or DisplayServer.get_name() == "headless":
		return
	_voice.stream = stream
	_voice.volume_db = db + linear_to_db(clampf(volume, 0.05, 1.0))
	_voice.play()


static func _make_squelch() -> AudioStreamWAV:
	var mix := 22050
	var count := int(mix * 0.28)
	var dice := RandomNumberGenerator.new()
	dice.seed = 19
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / mix
		var env := 1.0
		if t < 0.03:
			env = t / 0.03
		elif t > 0.22:
			env = maxf(0.0, (0.28 - t) / 0.06)
		var hiss := dice.randf_range(-1.0, 1.0) * 0.55
		var tone := sin(TAU * 980.0 * t) * 0.12 + sin(TAU * 1420.0 * t) * 0.08
		var value := (hiss + tone) * env
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix
	wav.data = data
	return wav


static func _make_click() -> AudioStreamWAV:
	var mix := 22050
	var count := int(mix * 0.05)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / mix
		var value := sin(TAU * 1800.0 * t) * exp(-t * 90.0) * 0.45
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix
	wav.data = data
	return wav
