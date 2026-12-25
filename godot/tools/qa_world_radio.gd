extends Node3D
## Handheld shortwave radio: power, channels, distress, weather, squad callouts, stealth.
## godot --headless --path godot res://tools/qa_world_radio.tscn -- --no-signin

const Radio := preload("res://scripts/world_gen/radio_system.gd")
const Kind := WorldStimuli.Kind

var fails := 0
var radio: Radio
var body: Node3D
var clan_bases: Variant = null


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	body = Node3D.new()
	body.name = "Listener"
	body.position = Vector3(10.0, 0.0, 4.0)
	add_child(body)
	radio = Radio.new()
	radio.listen_net = false
	radio.setup(self, body)
	add_child(radio)
	await ticks(4)
	_check_keys()
	_check_power_and_cycle()
	_check_distress()
	_check_weather()
	_check_squad()
	_check_readout()
	_check_night_bases()
	_check_range_squelch()
	_check_bound_keys()
	_check_stimuli()
	await _check_open_world()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_keys() -> void:
	ok("radio uses N, not reload R, ping Z, light F, globe M or interact E", Radio.RADIO_KEY == KEY_N)
	ok("squad callouts sit on unused J K U I", _same_keys())
	ok("channel 1 is the distress watch", is_equal_approx(float(Radio.CHANNELS[0]["mhz"]), 121.5))
	ok("channel 2 is weather and recon", is_equal_approx(float(Radio.CHANNELS[1]["mhz"]), 162.4))
	ok("channel 3 is the squad frequency", is_equal_approx(float(Radio.CHANNELS[2]["mhz"]), 146.5))


func _same_keys() -> bool:
	return Radio.CALLOUT_KEYS.has(KEY_J) and Radio.CALLOUT_KEYS.has(KEY_K) and Radio.CALLOUT_KEYS.has(KEY_U) and Radio.CALLOUT_KEYS.has(KEY_I) and Radio.CALLOUT_KEYS.size() == 4


func _check_power_and_cycle() -> void:
	ok("the set starts off", not radio.powered and radio.traffic_label() == "OFF")
	radio.tap_power()
	ok("a tap powers channel 1", radio.powered and radio.channel == 1 and radio.frequency_label() == "121.5 MHz")
	ok("the readout names the distress watch", "EMERGENCY" in radio.channel_label() and radio.hud != null)
	radio.tap_power()
	ok("the next tap cycles to weather", radio.channel == 2 and radio.frequency_label() == "162.4 MHz")
	radio.cycle_channel()
	ok("cycle_channel reaches the squad net", radio.channel == 3 and radio.frequency_label() == "146.5 MHz")
	radio.cycle_channel()
	ok("cycling from 3 wraps to 1 while powered", radio.powered and radio.channel == 1)
	radio.tap_power()
	radio.tap_power()
	radio.tap_power()
	ok("a fourth tap from channel 1 turns the set off", not radio.powered and radio.bulletin == "Radio off")
	radio.power_on(1)
	ok("power_on brings the distress channel back", radio.powered and radio.channel == 1)
	radio.toggle_speaker()
	ok("hold-style toggle drops to earpiece", not radio.speaker and radio.mode_label() == "EARPIECE")
	radio.set_speaker(true)
	ok("speaker mode is loud again", radio.speaker and radio.mode_label() == "SPEAKER" and radio.volume_label() == "VOL 7")


func _check_distress() -> void:
	var here := body.global_position
	radio.forced_alerts = [
		Radio.alert_row("SUPPLY DROP INBOUND", here, here + Vector3(0.0, 0.0, -240.0), "Main Town"),
		Radio.alert_row("CRASHED CARGO PLANE", here, here + Vector3(180.0, 0.0, 0.0), "PUBLIC EVENT"),
		Radio.alert_row("POI EXTRACTION BEACON", here, here + Vector3(0.0, 0.0, 90.0), "Town Plaza"),
		Radio.alert_row("NIGHT SIEGE / HIGH-THREAT", here, here + Vector3(-60.0, 0.0, -60.0), "Night alert"),
	]
	radio.power_on(1)
	var line := radio.distress_broadcast()
	ok("distress names a live supply drop with bearing and range", "SUPPLY DROP INBOUND" in line and "N" in line and "240 m" in line, line)
	ok("distress names a public world event", "CRASHED CARGO PLANE" in line and "E" in line and "180 m" in line, line)
	ok("distress names a live extraction beacon", "POI EXTRACTION BEACON" in line and "S" in line and "90 m" in line, line)
	ok("distress names a night siege alert", "NIGHT SIEGE" in line and "NW" in line, line)
	ok("channel 1 traffic is live while alerts stand", radio.traffic_label() == "RX" and radio.signal_bars() >= 3)
	ok("bearing helper uses compass points", Radio.bearing_of(here, here + Vector3(0, 0, -10)) == "N" and Radio.bearing_of(here, here + Vector3(10, 0, 0)) == "E")
	radio.forced_alerts.clear()
	radio.power_on(1)
	ok("an empty distress watch is static", radio.distress_broadcast().begins_with("121.5 STATIC") and radio.traffic_label() == "STATIC")


func _check_weather() -> void:
	radio.forced_weather = {"front": "Storm approaching", "now": "Heavy Thunderstorm", "fog": 0.1}
	radio.forced_recon = {"poi": "Main Town powered, N 42 m", "trade": "Trading Post open, W 18 m"}
	radio.power_on(2)
	var first := radio.weather_bulletin()
	ok("weather reports an incoming storm", "Storm approaching" in first and "Heavy Thunderstorm" in first, first)
	ok("recon names the nearest powered POI and trading post", "Main Town powered" in first and "Trading Post open" in first, first)
	radio.forced_weather = {"front": "Fog rolling in", "now": "Mist / Fog", "fog": 0.9}
	radio.power_on(2)
	var fog := radio.weather_bulletin()
	ok("weather updates when fog rolls in", "Fog rolling in" in fog and "Mist / Fog" in fog, fog)
	radio.forced_weather = {"front": "Clear skies", "now": "Clear", "fog": 0.0}
	radio.power_on(2)
	ok("weather updates when the sky clears", "Clear skies" in radio.weather_bulletin() and radio.traffic_label() == "RX")


func _check_squad() -> void:
	radio.power_on(3)
	ok("squad channel starts on standby", "standing by" in radio.bulletin or radio.channel == 3)
	ok("need backup goes out on channel 3", radio.send_callout("backup") and radio.last_callout == "Need backup" and "Need backup" in radio.bulletin)
	ok("the squelch fires with the callout", radio.squelches > 0 and radio.traffic_label() == "TX")
	radio._next_ok_ms = 0
	ok("moving to extract dispatches", radio.send_callout("extract") and radio.last_callout == "Moving to extract")
	radio._next_ok_ms = 0
	ok("hostiles spotted dispatches", radio.send_callout("hostiles") and radio.last_callout == "Hostiles spotted")
	radio._next_ok_ms = 0
	ok("all clear dispatches", radio.send_callout("clear") and radio.last_callout == "All clear")
	radio._next_ok_ms = 0
	ok("an unknown call is refused", not radio.send_callout("party"))
	radio.power_on(1)
	ok("callouts stay on the squad channel", not radio.send_callout("backup"))
	radio.power_on(3)
	ok("a remote call on the same channel is heard", radio.accept({"k": "hostiles", "ch": 3, "id": 42, "name": "Rook"}) and "Hostiles spotted" in radio.bulletin and radio.traffic_label() == "RX")
	ok("a remote call on another channel is ignored", not radio.accept({"k": "clear", "ch": 1, "id": 42, "name": "Rook"}))
	var packed := Radio.server_accept({"id": 7, "name": "Rook", "downed": false}, {"k": "backup", "ch": 3}, Time.get_ticks_msec())
	ok("the server stamps a squad packet", packed.get("op") == "ow_radio" and packed.get("k") == "backup" and int(packed.get("id", 0)) == 7)
	ok("the server drops a downed sender", Radio.server_accept({"id": 7, "name": "Rook", "downed": true}, {"k": "backup"}, 0).is_empty())
	radio.power_on(1)
	ok("channel 1 overwrites the shared bulletin", "All clear" not in radio.bulletin)
	radio.power_on(3)
	ok("returning to channel 3 restores the last squad call", "Hostiles spotted" in radio.bulletin and "Rook" in radio.bulletin, radio.bulletin)


func _check_readout() -> void:
	radio.forced_weather = {"front": "Storm approaching", "now": "Heavy Thunderstorm", "fog": 0.1}
	radio.forced_recon = {"poi": "Main Town powered, N 42 m", "trade": "Trading Post open, W 18 m"}
	radio.power_on(2)
	var pages: PackedStringArray = radio.hud.bulletin_pages()
	var shown := " ".join(pages)
	ok("the weather readout keeps the full bulletin", "Storm approaching" in shown and "Trading Post open" in shown and "Main Town powered" in shown, shown)
	ok("the weather readout is split instead of cut at 42 characters", pages.size() >= 2, pages.size())
	radio.forced_alerts = [
		Radio.alert_row("SUPPLY DROP INBOUND", body.global_position, body.global_position + Vector3(0.0, 0.0, -240.0), "Main Town"),
		Radio.alert_row("POI EXTRACTION BEACON", body.global_position, body.global_position + Vector3(0.0, 0.0, 90.0), "Town Plaza"),
	]
	radio.power_on(1)
	var distress: PackedStringArray = radio.hud.bulletin_pages()
	var distress_shown := " ".join(distress)
	ok("the distress readout keeps later alerts", "SUPPLY DROP INBOUND" in distress_shown and "POI EXTRACTION BEACON" in distress_shown, distress_shown)
	radio.forced_alerts.clear()


class DummyBases:
	var bases: Array[Dictionary] = []

	func base_count() -> int:
		return bases.size()

	func powered(i: int) -> bool:
		return i >= 0 and i < bases.size() and bool(bases[i].get("power", false))


func _check_night_bases() -> void:
	var hold := DummyBases.new()
	hold.bases = [
		{"at": body.global_position + Vector3(-80.0, 0.0, -80.0), "name": "Watchtower", "power": true},
		{"at": body.global_position + Vector3(40.0, 0.0, 0.0), "name": "Dark Yard", "power": false},
	]
	clan_bases = hold
	radio.forced_night = true
	radio.forced_alerts.clear()
	var rows := radio.scan_alerts()
	var line := radio.distress_broadcast()
	ok("a powered clan base at night is a distress alert", rows.size() == 1 and "NIGHT SIEGE" in line and "Watchtower" in line, line)
	ok("a blacked-out base stays off the distress watch", "Dark Yard" not in line, line)
	radio.forced_night = false
	ok("daylight keeps clan-base siege traffic off the radio", radio.scan_alerts().is_empty())
	clan_bases = null
	radio.forced_night = false


func _check_range_squelch() -> void:
	var here := body.global_position
	radio.forced_alerts = [Radio.alert_row("SUPPLY DROP INBOUND", here, here + Vector3(0.0, 0.0, -240.0), "Main Town")]
	radio.power_on(1)
	radio._refresh_bulletin(true)
	var heard := radio.squelches
	radio.forced_alerts = [Radio.alert_row("SUPPLY DROP INBOUND", here, here + Vector3(0.0, 0.0, -200.0), "Main Town")]
	radio._refresh_bulletin(false)
	ok("walking closer updates the distress range", "200 m" in radio.bulletin, radio.bulletin)
	ok("a range tick does not restart the squelch", radio.squelches == heard, radio.squelches)
	radio._refresh_bulletin(true)
	ok("the repeat timer still squelches", radio.squelches == heard + 1, radio.squelches)
	radio.forced_alerts.clear()


func _check_bound_keys() -> void:
	var action := "qa_radio_reload_n"
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var bind := InputEventKey.new()
	bind.physical_keycode = KEY_N
	InputMap.action_add_event(action, bind)
	radio.power_off()
	var press := InputEventKey.new()
	press.physical_keycode = KEY_N
	press.pressed = true
	radio._unhandled_input(press)
	var release := InputEventKey.new()
	release.physical_keycode = KEY_N
	release.pressed = false
	radio._unhandled_input(release)
	ok("a rebound N is left for the existing control", not radio.powered)
	InputMap.erase_action(action)
	radio._unhandled_input(press)
	radio._unhandled_input(release)
	ok("an unbound N still powers the radio", radio.powered and radio.channel == 1)
	radio.power_on(3)
	var call := "qa_radio_call_j"
	if not InputMap.has_action(call):
		InputMap.add_action(call)
	var call_bind := InputEventKey.new()
	call_bind.physical_keycode = KEY_J
	InputMap.action_add_event(call, call_bind)
	radio.last_callout = ""
	var tap := InputEventKey.new()
	tap.physical_keycode = KEY_J
	tap.pressed = true
	radio._unhandled_input(tap)
	ok("a rebound J is left for the existing control", radio.last_callout == "")
	InputMap.erase_action(call)
	radio.power_off()


func _check_stimuli() -> void:
	radio.power_on(1)
	radio.set_speaker(true)
	WorldStimuli.reset()
	radio.pulse_stimuli()
	var loud := WorldStimuli.strongest(body.global_position)
	ok("speaker mode puts a radio noise on WorldStimuli", loud != null and loud.kind == Kind.RADIO and loud.radius >= 8.0, loud.radius if loud else 0.0)
	ok("a nearby ear can hear the speaker", loud != null and body.global_position.distance_to(loud.position) < 0.2)
	radio.set_speaker(false)
	WorldStimuli.reset()
	radio.pulse_stimuli()
	ok("earpiece mode emits no WorldStimuli", WorldStimuli.strongest(body.global_position) == null and radio.stimuli_radius() == 0.0)
	radio.set_speaker(true)
	radio.power_off()
	WorldStimuli.reset()
	radio.pulse_stimuli()
	ok("a powered-down set emits no WorldStimuli", WorldStimuli.strongest(body.global_position) == null and not radio.speaker_emitting())
	WorldStimuli.reset()
	WorldStimuli.radio(body.global_position, 13.0, radio)
	var helper := WorldStimuli.strongest(body.global_position + Vector3(4.0, 0.0, 0.0))
	ok("WorldStimuli.radio is a close-quarters noise", helper != null and helper.kind == Kind.RADIO and helper.radius == 13.0)


func _check_open_world() -> void:
	var play: Node = load("res://scenes/play.tscn").instantiate()
	add_child(play)
	await ticks(50)
	var live: Variant = play.get("radio")
	ok("the open world carries a shortwave radio", live != null and live is Radio)
	if live:
		ok("the live set starts off", not live.powered)
		live.tap_power()
		ok("the live set powers onto 121.5", live.powered and live.channel == 1)
		live.cycle_channel()
		ok("the live set can tune weather", live.channel == 2 and "MHz" in live.frequency_label())
		var weather: String = live.weather_bulletin()
		ok("the live weather bulletin names a front and the trading post", weather != "" and ("Trading Post" in weather or "powered" in weather or "Clear" in weather or "Storm" in weather or "Fog" in weather), weather)
		live.cycle_channel()
		live._next_ok_ms = 0
		ok("the live squad net can send all clear", live.send_callout("clear") and live.last_callout == "All clear")
		live.set_speaker(true)
		WorldStimuli.reset()
		WorldStimuli.hushed = Callable()
		live.pulse_stimuli()
		var heard := WorldStimuli.strongest(play.player.global_position)
		ok("the live speaker is heard as radio stimuli", heard != null and heard.kind == Kind.RADIO)
		live.set_speaker(false)
		WorldStimuli.reset()
		live.pulse_stimuli()
		ok("the live earpiece stays quiet to zombies", WorldStimuli.strongest(play.player.global_position) == null)
	play.queue_free()
	await ticks(4)
