extends Node3D
## The radio stations: the schedule, the hosts' lines, one receiver from a folder of songs, the dial
## and a car's radio. godot --headless --path godot res://tools/qa_radio_stations.tscn -- --no-signin

const Stations := preload("res://scripts/radio/radio_stations.gd")
const Schedule := preload("res://scripts/radio/radio_schedule.gd")
const Songs := preload("res://scripts/radio/radio_songs.gd")
const Voices := preload("res://scripts/radio/radio_voices.gd")
const Library := preload("res://scripts/radio/radio_library.gd")
const Tuner := preload("res://scripts/radio/radio_tuner.gd")
const Radio := preload("res://scripts/world_gen/radio_system.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const Server := preload("res://scripts/dedicated_server.gd")

const NOW := 1798436679.0

var fails := 0
var time := NOW


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func _ready() -> void:
	_check_lists()
	_check_schedule()
	_check_talk()
	await _check_receiver()
	await _check_handheld()
	_check_car()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_lists() -> void:
	var missing := []
	for row in Stations.LIST:
		for key: String in Songs.STATIONS[row["id"]]:
			if not Songs.ALL.has(key):
				missing.append(key)
		if not ResourceLoader.exists(Stations.FOLDER + row["id"] + ".ogg"):
			missing.append(row["id"])
	ok("every station has its songs and its host's file", missing.is_empty(), missing)
	ok("there are eleven stations and hundreds of songs", Stations.LIST.size() == 11 and Songs.ALL.size() > 350, Songs.ALL.size())
	var long := []
	for row in Stations.LIST:
		var file: AudioStream = load(Stations.FOLDER + row["id"] + ".ogg")
		for clip: String in Voices.CLIPS[row["id"]]:
			var spot: Array = Voices.CLIPS[row["id"]][clip]
			if spot[0] + spot[1] > file.get_length() + 0.05 or spot[1] <= 0.0:
				long.append(clip)
	ok("every line lies inside its file", long.is_empty(), long)


func _check_schedule() -> void:
	var broken := []
	var doubled := []
	for station in Stations.LIST.size():
		var length := Schedule.round_length(station)
		var turn := floori(NOW / length)
		var seen := {}
		var clock := turn * length
		var end := clock + length
		var last := ""
		while clock < end - 0.01:
			var slot := Schedule.now_on(station, clock + 0.01)
			if slot.is_empty() or absf(slot["from"] - clock) > 0.02 or slot["until"] <= slot["from"]:
				broken.append([station, clock])
				break
			if not slot["talking"]:
				if seen.has(slot["song"]):
					broken.append([station, slot["song"]])
				if last != "" and last == slot["song"]:
					doubled.append(last)
				seen[slot["song"]] = true
				last = slot["song"]
			elif Schedule.now_on(station, slot["until"] + 0.01)["song"] != slot["song"]:
				broken.append([station, "the promised song did not come"])
			clock = slot["until"]
		if seen.size() != Schedule.songs(station).size():
			broken.append([station, "left songs out", seen.size()])
	ok("a round plays every song once, with no hole, and keeps its promises", broken.is_empty(), broken.slice(0, 4))
	ok("nothing plays twice in a row", doubled.is_empty(), doubled)
	var same := 0
	var close := 0
	for station in Stations.LIST.size():
		same += int(Schedule.deck(station, 500) == Schedule.deck(station, 501))
		var size := Schedule.songs(station).size()
		var part := int(size * Schedule.FRESH)
		var late := Schedule.deck(station, 500).slice(size - part)
		for at in Schedule.deck(station, 501).slice(0, part):
			close += int(late.has(at))
	ok("no two rounds have the same order", same == 0)
	ok("what ended one round does not open the next", close == 0, close)
	Schedule._decks.clear()
	var first := Schedule.now_on(3, NOW)
	Schedule._decks.clear()
	ok("two games agree about what is on", first == Schedule.now_on(3, NOW), first)
	var start := Time.get_ticks_usec()
	for i in 1000:
		Schedule.now_on(i % 11, NOW + i * 40.0)
	print("info  one look at a schedule: %d us" % ((Time.get_ticks_usec() - start) / 1000))


func _check_talk() -> void:
	var late := []
	var over := []
	var empty := 0
	var breaks := 0
	var lines := {}
	for station in Stations.LIST.size():
		var id: String = Stations.LIST[station]["id"]
		for at in 40:
			var there := {"hour": fmod(at * 1.7, 24.0), "weather": ["clear", "rain", "storm", "mist", "overcast"][at % 5]}
			if at % 6 == 0:
				there["news"] = ["crash", "drop", "blackout"][at / 6 % 3]
				there["place"] = at % 8
			var turn := 700 + at / 7
			var place := at % Schedule.songs(station).size()
			var plan := Schedule.talk(station, turn, place, there)
			breaks += 1
			empty += int(plan.size() < 2)
			var clock := 0.0
			for item in plan:
				if item[1] < clock - 0.001:
					late.append([id, at, item])
				clock = item[1] + Voices.CLIPS[id][item[0]][1]
				lines[id + item[0]] = true
			if clock > Schedule.gap(station, place) + Schedule.OVER + 0.01:
				over.append([id, at, clock])
	ok("nobody talks over themselves", late.is_empty(), late.slice(0, 3))
	ok("nobody talks far into the song", over.is_empty(), over.slice(0, 3))
	ok("hosts have something to say in most gaps", empty < breaks / 3, "%d of %d gaps have only a jingle" % [empty, breaks])
	print("info  different lines heard: ", lines.size())
	var valley := Stations.LIST.size() - 1
	var told := 0
	for at in 40:
		for item in Schedule.talk(valley, 900, at, {"hour": 12.0, "weather": "clear", "news": "crash", "place": 5}):
			told += int(item[0] == "place_5")
	ok("a crash makes the news, with the place", told > 15, told)
	ok("an empty world is no trouble", Schedule.talk(0, 1, 3, {}).size() > 0)


## Songs of noise in a folder stand in for the server.
func _check_receiver() -> void:
	var library := Library.of(get_tree())
	await get_tree().process_frame
	await get_tree().process_frame
	library.clock = func() -> float: return time
	library.folder = "user://qa_radio/"
	var station := 0
	var length := Schedule.round_length(station)
	var from := floori(NOW / length) * length
	var slot := Schedule.now_on(station, from + 1.0)
	var fake := _tone(float(Songs.ALL[slot["song"]][2]))
	library._songs[slot["song"]] = fake
	time = from + 50.0
	var tuner := Tuner.new()
	add_child(tuner)
	tuner.tune(station)
	for i in 4:
		await get_tree().process_frame
	ok("switching on lands in the middle of the song", tuner._music.playing and absf(tuner._music.get_playback_position() - 50.0) < 1.5, tuner._music.get_playback_position())
	ok("it says what is on", tuner.now_playing()[0] == Songs.ALL[slot["song"]][0], tuner.now_playing())
	time = float(slot["until"]) + 0.5
	for i in 200:
		await get_tree().process_frame
		if tuner._bed.playing:
			break
	ok("then the host is on, over music", tuner._slot["talking"] and tuner._bed.playing and not tuner._music.playing)
	var line: Array = tuner._lines[0]
	time = line[1] + 0.3
	for i in 3:
		await get_tree().process_frame
	ok("the host's line starts on time", tuner._line == line[0] and tuner._voice.playing, tuner._line)
	var gap_end: float = tuner._slot["until"]
	time = gap_end + 0.5
	for i in 3:
		await get_tree().process_frame
	ok("a song that has not arrived is noise, not silence", not tuner._slot["talking"] and tuner._hiss.playing)
	library._wait[tuner._slot["song"]] = [0, Time.get_ticks_msec() + 100000]
	for i in 3:
		await get_tree().process_frame
	ok("without a connection a song from this computer stands in", tuner._music.playing and tuner.song == slot["song"], tuner.song)
	tuner.tune(-1)
	ok("off is silent", not tuner._music.playing and not tuner._hiss.playing and not tuner.is_on())
	tuner.queue_free()
	library._read_clock(PackedStringArray(["Content-Type: x", "Date: Mon, 28 Dec 2026 05:44:39 GMT"]))
	ok("the server's date is read", absf(library._offset + Time.get_unix_time_from_system() - 1798436679.5) < 0.1)
	library._offset = 0.0
	await _check_disk(library, slot["song"])


func _check_disk(library: Node, key: String) -> void:
	library._songs.clear()
	library._wait.clear()
	DirAccess.make_dir_recursive_absolute(library.folder)
	var file := FileAccess.open(library._path(key), FileAccess.WRITE)
	file.store_string("OggS and then nothing of use")
	file.close()
	library.song(key)
	for i in 60:
		await get_tree().process_frame
	ok("a broken file is thrown away", not FileAccess.file_exists(library._path(key)) and library.song(key) == null)


static func _tone(seconds: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(int(seconds * 8000))
	wav.data = data
	return wav


func _check_handheld() -> void:
	var body := Node3D.new()
	add_child(body)
	var radio := Radio.new()
	radio.listen_net = false
	radio.setup(self, body)
	add_child(radio)
	await get_tree().process_frame
	radio._open_wheel()
	ok("the dial has every station, three channels, off and the speaker", radio.wheel.rows.size() == 16 and radio.wheel.is_open)
	radio.wheel.point(Vector2.UP)
	ok("up on the dial is off", radio.wheel.rows[radio.wheel.at][0] == "off")
	radio.wheel.step(3)
	radio.wheel.close(true)
	ok("letting go tunes in", radio.tuner.station == 2 and radio.powered and not radio.wheel.is_open, radio.channel_label())
	ok("the plate shows the station and the song", radio.frequency_label() == "103.3 FM" and radio.traffic_label() == "LIVE" and radio.bulletin != "", radio.bulletin)
	ok("a loud station is heard by zombies", radio.stimuli_radius() > 0.0)
	ok("no callouts while music plays", not radio.send_callout("backup"))
	radio.tap_power()
	ok("a tap turns it off", not radio.powered and not radio.tuner.is_on())
	await _key(true)
	await get_tree().create_timer(0.4).timeout
	ok("holding N opens the dial", radio.wheel.is_open and radio.wheel.visible)
	radio.wheel.step(5)
	await _key(false)
	ok("letting go of N tunes in", not radio.wheel.is_open and radio.tuner.station == 4, radio.tuner.station)
	await _key(true)
	await _key(false)
	ok("a tap of N turns the music off", not radio.powered)
	radio.play_station(4)
	radio.power_on(1)
	ok("a channel takes over from the music", not radio.tuner.is_on() and radio.channel_label() == "CH 1  EMERGENCY / DISTRESS")
	radio.queue_free()


func _key(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_N
	event.keycode = KEY_N
	event.pressed = down
	Input.parse_input_event(event)
	for i in 3:
		await get_tree().process_frame


func _check_car() -> void:
	var car := Buggy.new()
	add_child(car)
	var before: Dictionary = car.get_network_state()
	ok("a car with its radio off says nothing about stations", not before.has("s"))
	car.work("tune6", 1)
	var state: Dictionary = car.get_network_state()
	ok("a car tells the others its station", state.get("s") == 6 and Sync.checked(state).get("s") == 6)
	car.work("tune99", 1)
	ok("there is no station 99", car.station == 6)
	state["s"] = 40
	ok("a station from a later version is left out, not refused", not Sync.checked(state).is_empty() and not Sync.checked(state).has("s"))
	var other := Buggy.new()
	add_child(other)
	other.apply_network_state(car.get_network_state())
	ok("the other game's car plays the same", other.radio_on and other.station == 6)
	ok("the menu names the station", "KELP BAY SOUND" in car.dash_options(0)[4][2], car.dash_options(0)[4])
	car.work("radio", 1)
	ok("off again", not car.radio_on)
