extends RefCounted
## The sounds of things in the world, out of res://audio/world (made by make_world.py in it). Most
## come in several takes, and nobody hears the same one twice running.

const FOLDER := "res://audio/world/"

static var _takes: Dictionary[String, Array] = {}
static var _loops: Dictionary[String, AudioStreamWAV] = {}
static var _last: Dictionary[String, int] = {}


## Any take of that sound but the last one played, or null where there is no such sound.
static func take(title: String) -> AudioStreamWAV:
	var found := takes(title)
	if found.is_empty():
		return null
	var next := randi() % found.size()
	if next == int(_last.get(title, -1)):
		next = (next + 1) % found.size()
	_last[title] = next
	return found[next]


static func takes(title: String) -> Array:
	if not _takes.has(title):
		var found: Array = []
		if ResourceLoader.exists(FOLDER + title + ".wav"):
			found.append(load(FOLDER + title + ".wav"))
		while ResourceLoader.exists("%s%s_%d.wav" % [FOLDER, title, found.size() + 1]):
			found.append(load("%s%s_%d.wav" % [FOLDER, title, found.size() + 1]))
		_takes[title] = found
	return _takes[title]


## A sound that goes on for as long as it is wanted. It meets its own start without a seam.
static func loop(title: String) -> AudioStreamWAV:
	if not _loops.has(title):
		var found := takes(title)
		if found.is_empty():
			return null
		var wav: AudioStreamWAV = found[0].duplicate()
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
		_loops[title] = wav
	return _loops[title]


## Reads all of them on another thread, so that the first glass to break costs no frame.
static func warm() -> void:
	WorkerThreadPool.add_task(_read_all, false, "Sounds of the world")


static func _read_all() -> void:
	var kept: Array[Resource] = []
	for file in ResourceLoader.list_directory(FOLDER):
		if file.ends_with(".wav"):
			kept.append(load(FOLDER + file))
	_keep.call_deferred(kept)


# For as long as these are held, load() hands out the ones that are already here.
static var _kept: Array[Resource] = []


static func _keep(read: Array[Resource]) -> void:
	_kept = read
