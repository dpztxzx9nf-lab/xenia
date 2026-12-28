extends RefCounted
## What each holdout site has paid this player lately. A site pays every wave once and then rests,
## so the next holdout worth doing is always at another place.
##
## Walking out half way keeps the waves already paid on the books: a second try pays from there on.
## It goes by the clock on the wall and is kept on disk, so leaving the game is no way round it.

const QuietSave := preload("res://scripts/quiet_save.gd")
const WalletSave := preload("res://scripts/world_gen/wallet_save.gd")
const PATH := "user://xenia_holdout_rests.json"

const REST := 20 * 60  # Seconds.
const HELD := 100  # In place of a wave: all of it, and the crate.

static var path := PATH

var rows: Dictionary = {}  # Site -> [the last wave paid, when]
var ahead := 0  # Seconds. For checks, which cannot wait that long.
var _owner := ""


## The last wave that needs no paying again, or 0.
func paid(site: StringName) -> int:
	_follow_owner()
	return int(rows[String(site)][0]) if _since(site) < REST else 0


## Seconds until a site that was held can be held again, or 0.
func left(site: StringName) -> int:
	return maxi(0, REST - _since(site)) if paid(site) >= HELD else 0


func note(site: StringName, wave: int) -> void:
	if wave <= paid(site):
		return
	rows[String(site)] = [wave, _now()]
	_save()


static func words(seconds: int) -> String:
	return "%d min" % ceili(seconds / 60.0) if seconds > 60 else "%d s" % seconds


func _now() -> int:
	return int(Time.get_unix_time_from_system()) + ahead


func _since(site: StringName) -> int:
	var row: Array = rows.get(String(site), [])
	# A clock that was set back must not make anybody wait longer.
	return maxi(0, _now() - int(row[1])) if not row.is_empty() else REST


## Everybody who signs in on this computer has rests of their own.
func _follow_owner() -> void:
	var now := WalletSave.owner_key()
	if now == _owner:
		return
	_owner = now
	rows = {}
	var mine: Variant = _all().get(_owner)
	if mine is Dictionary:
		for site: Variant in mine:
			var row: Variant = mine[site]
			if row is Array and row.size() == 2 and ClanPass.number(row[0]) and ClanPass.number(row[1]):
				rows[String(site)] = [int(row[0]), mini(int(row[1]), _now())]


## As with the wallet, a run without a screen leaves the player's own file alone.
static func _allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


static func _all() -> Dictionary:
	if not _allowed() or not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or parser.data is not Dictionary:
		return {}
	return parser.data


func _save() -> void:
	if not _allowed():
		return
	var all := _all()
	var kept := {}
	for site: String in rows:
		if _since(site) < REST:
			kept[site] = rows[site]
	all[_owner] = kept
	QuietSave.put(path, JSON.stringify(all))
