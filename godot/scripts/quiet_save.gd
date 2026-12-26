extends RefCounted
## Writes a save only when it says something new.
##
## Much of the open world saves every few seconds, mostly the same words again. Making and renaming
## a file is slow on Windows, above all with a virus scanner looking on, and several of them on one
## frame were a visible hitch. Reading what is there already is cheap.


## False if the file could not be written. With `draft`, it is written beside the old one first,
## so a crash half way cannot lose both.
static func put(path: String, words: String, draft := true) -> bool:
	if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == words:
		return true
	var to := path + ".tmp" if draft else path
	var file := FileAccess.open(to, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(words)
	file.close()
	return not draft or DirAccess.rename_absolute(ProjectSettings.globalize_path(to), ProjectSettings.globalize_path(path)) == OK
