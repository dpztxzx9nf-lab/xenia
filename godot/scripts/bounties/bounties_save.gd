extends RefCounted
## The contracts that a player holds and what they are still owed, kept per signed-in name. A run
## without a screen is a test or a server, so it leaves the real file alone.

const QuietSave := preload("res://scripts/quiet_save.gd")
const Wallet := preload("res://scripts/world_gen/wallet_save.gd")
const PATH := "user://xenia_bounties.json"

static var path := PATH


static func allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


static func read() -> Dictionary:
	var mine: Variant = _all().get(Wallet.owner_key())
	return mine if mine is Dictionary else {}


static func write(data: Dictionary) -> void:
	if not allowed():
		return
	var all := _all()
	all[Wallet.owner_key()] = data
	QuietSave.put(path, JSON.stringify(all, "\t"))


static func _all() -> Dictionary:
	if not allowed() or not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or parser.data is not Dictionary:
		return {}
	return parser.data
