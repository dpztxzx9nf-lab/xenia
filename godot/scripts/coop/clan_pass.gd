extends RefCounted
class_name ClanPass
## Who this copy of the game is to the others, for clans and dropped kits.
##
## A name can be anybody's, and a clan tag is painted on a banner for all to read. So each game
## makes itself a secret once and keeps it. Others only ever get to see `uid()`, which cannot be
## turned back into the secret. Whoever has to decide something is shown the secret itself: the
## dedicated server, or on the relay the one player who is asked.

const QuietSave := preload("res://scripts/quiet_save.gd")
const DEFAULT := "user://xenia_clan_pass.json"
const LENGTH := 16

static var path := DEFAULT
## True while the file on disk could not be read and could not be moved aside.
static var unread := false
static var _secret := ""
static var _from := ""


static func secret() -> String:
	if _secret != "" and _from == path:
		return _secret
	_from = path
	_secret = ""
	unread = false
	if FileAccess.file_exists(path):
		var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if kept is Dictionary and kept.get("secret") is String and (kept["secret"] as String).length() >= 32:
			_secret = kept["secret"]
		else:
			# A new secret would make this player somebody else. Keep the torn file.
			push_error("The clan pass could not be read. It is kept as it was.")
			var kept_as := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
			unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept_as)) != OK
	if _secret == "":
		_secret = Crypto.new().generate_random_bytes(24).hex_encode()
		# A file that could not be moved stays as it was. This session still needs a secret.
		if not unread:
			QuietSave.put(path, JSON.stringify({"secret": _secret}))
	return _secret


static func uid() -> String:
	return uid_of(secret())


## "" for anything that is no secret at all.
static func uid_of(told: Variant) -> String:
	if told is not String or (told as String).length() < 32 or (told as String).length() > 128:
		return ""
	return (told as String).sha256_text().left(LENGTH)


static func is_uid(told: Variant) -> bool:
	return told is String and (told as String).length() == LENGTH and (told as String).is_valid_hex_number()


## A player's name as others may be shown it.
static func clean_name(told: Variant) -> String:
	var kept := ""
	if told is String:
		for letter: String in (told as String).left(40):
			if letter in " _-" or letter.to_lower() != letter.to_upper() or letter.is_valid_int():
				kept += letter
	kept = kept.strip_edges().left(16)
	return kept if kept != "" else "Survivor"


static func number(told: Variant) -> bool:
	return typeof(told) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(told))


## Three numbers for a place in world metres, or Vector3.INF.
static func place(told: Variant) -> Vector3:
	if told is not Array or (told as Array).size() != 3 or not (told as Array).all(number):
		return Vector3.INF
	var at := WorldNet.vec3(told)
	return at if at.length() < 60000.0 else Vector3.INF
