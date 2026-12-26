extends Node

# Player accounts: email, then a 6-digit code sent by email, then a name for a new
# account. The device keeps a refresh token in user:// so the next launch signs in
# on its own. Talks to the Xenia accounts service (Cloudflare Worker + Email Sending).

signal changed

const API := "https://xenia-api.thinkcore.io"
const SAVE_PATH := "user://xenia_account.cfg"
const TIMEOUT := 12.0

var signed_in := false
var player_name := ""
var email_hint := ""
var account_id := ""
var ticket := ""
var checked := false  # the saved device has been checked once this launch
var busy := false

var _refresh := ""
var _http := HTTPRequest.new()
var _waiting := false
var _result: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http.timeout = TIMEOUT
	add_child(_http)
	_http.request_completed.connect(_on_done)
	_load()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_refresh = String(cfg.get_value("account", "refresh", ""))
		player_name = String(cfg.get_value("account", "name", ""))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "refresh", _refresh)
	cfg.set_value("account", "name", player_name)
	cfg.save(SAVE_PATH)


func _forget() -> void:
	_refresh = ""
	signed_in = false
	player_name = ""
	email_hint = ""
	account_id = ""
	ticket = ""
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	changed.emit()


func _on_done(_result_code: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	_result = {"status": code, "body": parsed if typeof(parsed) == TYPE_DICTIONARY else {}}
	if _result_code != HTTPRequest.RESULT_SUCCESS:
		_result = {"status": 0, "body": {}}
	_waiting = false


func _post(path: String, data: Dictionary) -> Dictionary:
	while busy:
		await get_tree().process_frame
	busy = true
	_waiting = true
	_result = {}
	var err := _http.request(API + path, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(data))
	if err != OK:
		busy = false
		return {"status": 0, "body": {}}
	while _waiting:
		await get_tree().process_frame
	busy = false
	return _result


func _apply(body: Dictionary) -> void:
	if body.has("refresh"):
		_refresh = String(body["refresh"])
	var acct = body.get("account", {})
	if typeof(acct) == TYPE_DICTIONARY:
		account_id = String(acct.get("id", account_id))
		player_name = String(acct.get("name", player_name))
		email_hint = String(acct.get("email", email_hint))
	ticket = String(body.get("ticket", ticket))
	signed_in = _refresh != ""
	_save()
	changed.emit()


static func _message(res: Dictionary) -> String:
	var status := int(res.get("status", 0))
	var e := String((res.get("body", {}) as Dictionary).get("error", ""))
	if status == 0:
		return "Could not reach the sign-in server. Check your internet and try again."
	match e:
		"email":
			return "That email address does not look right."
		"code":
			return "That code is wrong or has expired. Try again or send a new code."
		"slow_down":
			return "Too many tries. Wait a minute and try again."
		"name_bad":
			return "Use 3 to 16 letters, numbers, spaces, _ or -."
		"name_taken":
			return "That name is taken. Try another one."
		"signin":
			return "Please sign in again."
	return "Something went wrong. Try again."


## Whether this device has a session that restore() can bring back.
func has_saved_session() -> bool:
	return not _refresh.is_empty()


# On launch: trade the saved device token for a fresh ticket. Returns true when signed in.
func restore() -> bool:
	if _refresh == "":
		checked = true
		return false
	var res := await _post("/v1/refresh", {"refresh": _refresh})
	checked = true
	var status := int(res.get("status", 0))
	if status == 200:
		_apply(res["body"])
		return true
	if status == 401:
		_forget()
		return false
	# Offline or server trouble: keep the saved device and let the player in with the saved name.
	signed_in = true
	changed.emit()
	return true


func request_code(email: String) -> Dictionary:
	var res := await _post("/v1/code", {"email": email.strip_edges().to_lower()})
	var ok := int(res.get("status", 0)) == 200
	return {"ok": ok, "message": "" if ok else _message(res)}


# Returns {"ok": bool, "need_name": bool, "message": String}.
func verify(email: String, code: String, name: String = "") -> Dictionary:
	var data := {"email": email.strip_edges().to_lower(), "code": code.strip_edges(), "device": "PC"}
	if name.strip_edges() != "":
		data["name"] = name.strip_edges()
	var res := await _post("/v1/verify", data)
	var body: Dictionary = res.get("body", {})
	if int(res.get("status", 0)) == 200:
		if bool(body.get("needName", false)):
			return {"ok": false, "need_name": true, "message": ""}
		_apply(body)
		return {"ok": true, "need_name": false, "message": ""}
	return {"ok": false, "need_name": false, "message": _message(res)}


func sign_out() -> void:
	if _refresh != "":
		await _post("/v1/signout", {"refresh": _refresh})
	_forget()
