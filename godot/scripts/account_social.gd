extends "res://scripts/account.gd"

# Profile and social operations reuse the verified account session.


func rename_player(value: String) -> Dictionary:
	var name_format := RegEx.new()
	name_format.compile("^[A-Za-z0-9][A-Za-z0-9 _-]{1,14}[A-Za-z0-9]$")
	var spaces := RegEx.new()
	spaces.compile("\\s+")
	var new_name := spaces.sub(value, " ", true).strip_edges()
	if not signed_in or _refresh.is_empty():
		return {"ok": false, "message": "Please sign in again to change your username."}
	if name_format.search(new_name) == null:
		return {"ok": false, "message": "Use 3–16 letters, numbers, spaces, _ or -. Start and end with a letter or number."}
	if new_name == player_name:
		return {"ok": true, "message": ""}
	# The account service, not the client, reserves the normalized name.
	var res := await _post("/v1/name", {"refresh": _refresh, "name": new_name})
	var body: Dictionary = res.get("body", {})
	var status := int(res.get("status", 0))
	if status == 200:
		var acct: Variant = body.get("account")
		var returned_id := String(acct.get("id", "")) if acct is Dictionary else ""
		if not returned_id.is_empty() and (account_id.is_empty() or returned_id == account_id) and acct.get("name") == new_name:
			_apply(body)
			return {"ok": true, "message": "Username updated."}
	var message := _message(res)
	match status:
		400:
			message = "That username isn’t allowed. Try another one."
		401:
			message = "Please sign in again to change your username."
		409:
			message = "That username is taken. Try another one."
		429:
			message = "Too many username change attempts. Try again later."
	return {"ok": false, "message": message}


# Party requests use the existing account session; the server decides membership.
func social_request(action: String, fields: Dictionary = {}) -> Dictionary:
	if not signed_in or _refresh.is_empty():
		return {"ok": false, "status": 401, "body": {"error": "signin"}}
	var input := fields.duplicate()
	input["refresh"] = _refresh
	var res := await _post("/v1/" + action, input)
	res["ok"] = int(res.get("status", 0)) == 200
	return res
