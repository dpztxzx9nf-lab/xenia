extends RefCounted
## What every clan foundry holds between sessions: its tier, its raw salvage, the jobs in line and
## the finished goods in its tray, kept on this computer by signed-in name and by base.
##
## A run without a screen is a test or a server, never a player, so it neither reads nor writes
## the real file. A test that wants to see something saved names a file of its own.

const PATH := "user://xenia_base_foundry.json"
const VERSION := 1

static var path := PATH


static func allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


static func owner_key(name := "") -> String:
	if name == "" and Account.signed_in:
		name = Account.player_name
	name = name.strip_edges()
	return name if name != "" else "local"


## {base id: row}, or {} when there is nothing good.
static func read(owner: String) -> Dictionary:
	var mine: Variant = _owners(_all()).get(owner)
	return mine if mine is Dictionary else {}


static func write(owner: String, rows: Dictionary) -> bool:
	if not allowed():
		return false
	var all := _all()
	all["version"] = VERSION
	var owners := _owners(all)
	owners[owner] = rows
	all["owners"] = owners
	# Written beside the old one first, so a crash half way cannot lose both.
	var draft := path + ".tmp"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(all, "\t"))
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(draft), ProjectSettings.globalize_path(path)) == OK


## Forget one player's foundries, and nobody else's.
static func forget(owner: String) -> void:
	if allowed() and FileAccess.file_exists(path):
		write(owner, {})


static func _owners(all: Dictionary) -> Dictionary:
	var owners: Variant = all.get("owners")
	return owners if owners is Dictionary else {}


static func _all() -> Dictionary:
	if not allowed() or not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or parser.data is not Dictionary:
		return {}
	return parser.data
