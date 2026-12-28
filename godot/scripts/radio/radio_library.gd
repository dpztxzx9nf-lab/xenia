extends Node
## Fetches songs from the download server, keeps them on this computer and knows the right time.
## There is one, made by the first radio that needs it.

const Songs := preload("res://scripts/radio/radio_songs.gd")
const Stations := preload("res://scripts/radio/radio_stations.gd")

const HOST := "https://dl.thinkcore.io/xenia/radio/v1/"
const FOLDER := "user://radio/"
const DISK := 700 * 1024 * 1024
const LARGEST := 24 * 1024 * 1024
const IN_MEMORY := 6
const AT_ONCE := 2
const RETRY: Array[float] = [6.0, 15.0, 45.0, 120.0]
const AGENT := "User-Agent: XeniaRadio"
const MONTHS := "JanFebMarAprMayJunJulAugSepOctNovDec"

static var _one: Node

## Tests put songs here instead of on a server, and can stop the clock.
var source := HOST
var folder := FOLDER
var clock: Callable

var _offset := 0.0  # Server time less this computer's.
var _songs := {}  # Key -> stream, the last used at the end.
var _jobs := {}  # Key -> HTTPRequest, or null while it is being unpacked.
var _wait := {}  # Key -> [tries, when to try again].
var _voices := {}
var _answers: Array[Array] = []
var _lock := Mutex.new()


static func of(tree: SceneTree) -> Node:
	if not is_instance_valid(_one):
		_one = new()
		_one.name = "RadioLibrary"
		_one.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_one)
	return _one


func _ready() -> void:
	if not _is_offline():
		_ask_time()


## Test runs without a screen leave the server alone.
func _is_offline() -> bool:
	return source == HOST and DisplayServer.get_name() == "headless"


## Any answer from the server carries its time.
func _ask_time() -> void:
	var job := HTTPRequest.new()
	job.timeout = 10.0
	add_child(job)
	job.request_completed.connect(func(result: int, _code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
		job.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS:
			_read_clock(headers))
	job.request(source, [AGENT], HTTPClient.METHOD_HEAD)


## Seconds of UTC, the same in every game even when the clock of a computer is wrong.
func now() -> float:
	return clock.call() if clock.is_valid() else Time.get_unix_time_from_system() + _offset


## The song, or null while it is on its way. Asking is what sends for it.
func song(key: String) -> AudioStream:
	if _songs.has(key):
		var stream: AudioStream = _songs[key]
		_songs.erase(key)
		_songs[key] = stream
		return stream
	_fetch(key)
	return null


func has_failed(key: String) -> bool:
	return _wait.has(key)


## A song of this list that needs no connection, for someone who has none.
func kept(keys: Array, turn: int) -> String:
	for i in keys.size():
		var key: String = keys[posmod(turn * 7 + i, keys.size())]
		if _songs.has(key) or FileAccess.file_exists(_path(key)):
			return key
	return ""


## All the lines of one host. Null until they are loaded.
func voices(id: String) -> AudioStream:
	if _voices.has(id):
		return _voices[id]
	var path := Stations.FOLDER + id + ".ogg"
	match ResourceLoader.load_threaded_get_status(path):
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(path)
		ResourceLoader.THREAD_LOAD_LOADED:
			_voices[id] = ResourceLoader.load_threaded_get(path)
			return _voices[id]
	return null


func _path(key: String) -> String:
	return folder + key + ".ogg"


func _fetch(key: String) -> void:
	if _jobs.has(key) or not Songs.ALL.has(key) or not is_inside_tree():
		return
	if _wait.has(key) and Time.get_ticks_msec() < _wait[key][1]:
		return
	if FileAccess.file_exists(_path(key)):
		_jobs[key] = null
		WorkerThreadPool.add_task(_unpack.bind(key, PackedByteArray()))
		return
	if _is_offline() or _jobs.size() >= AT_ONCE:
		return
	var job := HTTPRequest.new()
	job.use_threads = true
	job.timeout = 90.0
	job.body_size_limit = LARGEST
	add_child(job)
	_jobs[key] = job
	job.request_completed.connect(_arrived.bind(key, job))
	if job.request(source + key + ".ogg", [AGENT]) != OK:
		_failed(key)


func _arrived(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, key: String, job: HTTPRequest) -> void:
	job.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_failed(key)
		return
	_jobs[key] = null
	WorkerThreadPool.add_task(_unpack.bind(key, body))


func _failed(key: String) -> void:
	if _jobs.get(key) is HTTPRequest:
		_jobs[key].queue_free()
	_jobs.erase(key)
	var tries: int = _wait[key][0] + 1 if _wait.has(key) else 0
	_wait[key] = [tries, Time.get_ticks_msec() + int(RETRY[mini(tries, RETRY.size() - 1)] * 1000.0)]


## On another thread, because a song takes a moment to take apart.
func _unpack(key: String, body: PackedByteArray) -> void:
	var path := _path(key)
	var fresh := not body.is_empty()
	if not fresh:
		body = FileAccess.get_file_as_bytes(path)
	var stream: AudioStreamOggVorbis = null
	# A file that was cut short would only be an error message in the log.
	if body.size() > 1000 and body.slice(0, 4).get_string_from_ascii() == "OggS":
		stream = AudioStreamOggVorbis.load_from_buffer(body)
	if stream and absf(stream.get_length() - float(Songs.ALL[key][2])) > 3.0:
		stream = null
	if stream and fresh:
		DirAccess.make_dir_recursive_absolute(folder)
		var file := FileAccess.open(path + ".part", FileAccess.WRITE)
		if file:
			file.store_buffer(body)
			file.close()
			DirAccess.rename_absolute(path + ".part", path)
			_make_room(path)
	elif stream == null and not fresh:
		DirAccess.remove_absolute(path)
	_lock.lock()
	_answers.append([key, stream])
	_lock.unlock()


## The songs that came first go first.
func _make_room(newest: String) -> void:
	var files: Array[Array] = []
	var sum := 0
	for title in DirAccess.get_files_at(folder):
		var path := folder + title
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			sum += file.get_length()
			files.append([FileAccess.get_modified_time(path), path, file.get_length()])
	files.sort()
	for row in files:
		if sum <= DISK:
			return
		if row[1] != newest and DirAccess.remove_absolute(row[1]) == OK:
			sum -= int(row[2])


func _process(_delta: float) -> void:
	_lock.lock()
	var answers := _answers
	_answers = []
	_lock.unlock()
	for answer in answers:
		_jobs.erase(answer[0])
		if answer[1] == null:
			_failed(answer[0])
			continue
		_wait.erase(answer[0])
		_songs[answer[0]] = answer[1]
		while _songs.size() > IN_MEMORY:
			_songs.erase(_songs.keys()[0])


## "Date: Mon, 28 Dec 2026 05:44:39 GMT"
func _read_clock(headers: PackedStringArray) -> void:
	for header in headers:
		if not header.to_lower().begins_with("date:"):
			continue
		var words := header.substr(5).strip_edges().split(" ", false)
		if words.size() < 5 or MONTHS.find(words[2]) < 0:
			return
		var time := words[4].split(":")
		if time.size() != 3:
			return
		var there := Time.get_unix_time_from_datetime_dict({
			"year": int(words[3]), "month": MONTHS.find(words[2]) / 3 + 1, "day": int(words[1]),
			"hour": int(time[0]), "minute": int(time[1]), "second": int(time[2]),
		})
		_offset = there + 0.5 - Time.get_unix_time_from_system()
		return
