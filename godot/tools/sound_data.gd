extends RefCounted
## The 16-bit samples of a sound, for checks that look into one. An imported sound is packed, and its source file is not.


static func of(wav: AudioStreamWAV) -> PackedByteArray:
	if wav.format == AudioStreamWAV.FORMAT_16_BITS:
		return wav.data
	var path := wav.resource_path
	if path == "":  # A loop is a copy, which has no file of its own.
		for file in DirAccess.get_files_at("res://audio/world"):
			if file.ends_with("_loop.wav") and absf(load("res://audio/world/" + file).get_length() - wav.get_length()) < 0.0001:
				path = "res://audio/world/" + file
	return AudioStreamWAV.load_from_file(path).data
