extends Node3D
## Objective rules and visible markers for the local team modes.

const BLUE := Color("73DFFE")
const ORANGE := Color("FFA273")
const NEUTRAL := Color("E4EBD6")
const MUTED := Color("566272")
const GOLD := Color("F8DEA2")
const TAG_AGE := 20.0
const FLAG_AGE := 15.0
const HILL_TIME := 22.0
const LINK_TIME := 18.0
const CONTROL_RADIUS := 2.4
const SITE_RADIUS := 2.1
const PICK_RADIUS := 0.88

var scores: Array[int] = [0, 0]
var winner: int = -2
var round_winner: int = -2
var status := ""
var detail := ""
var _mode := "tdm"
var _target := 30
var _attack := 0
var _zones: Array[Vector3] = []
var _hills: Array[Vector3] = []
var _sites: Array[Vector3] = []
var _homes: Array[Vector3] = []
var _captors: Array[int] = []
var _owners: Array[int] = []
var _capture: Array[float] = []
var _zone_marks: Array[Node3D] = []
var _hill := 0
var _hill_left := HILL_TIME
var _hill_mark: Node3D
var _hill_team := -1
var _point_clock := 0.0
var _tags: Array[Dictionary] = []
var _flags: Array[Dictionary] = []
var _site_marks: Array[Node3D] = []
var _site_index := -1
var _activate_index := -1
var _activate := 0.0
var _interrupt := 0.0
var _link_left := 0.0


func configure(mode: String, target: int, zones: Array[Vector3], hills: Array[Vector3], sites: Array[Vector3], flags: Array[Vector3]) -> void:
	var alias := mode.to_lower().replace("-", "_").replace(" ", "_").replace("&", "and").replace("__", "_")
	match alias:
		"team_deathmatch", "team_death_match": _mode = "tdm"
		"domination": _mode = "dom"
		"hardpoint", "hard_point": _mode = "hp"
		"kill_confirmed": _mode = "kc"
		"capture_the_flag", "capture_flag": _mode = "ctf"
		"search", "search_and_destroy", "search_destroy", "s&d": _mode = "snd"
		_: _mode = alias
	_target = maxi(1, target)
	_zones = zones.duplicate()
	_hills = hills.duplicate()
	_sites = sites.duplicate()
	_homes = flags.duplicate()
	reset_match()


func reset_match() -> void:
	for marker in get_children():
		marker.queue_free()
	scores = [0, 0]
	winner = -2
	round_winner = -2
	_point_clock = 0.0
	_tags.clear()
	_flags.clear()
	_zone_marks.clear()
	_hill_mark = null
	_site_marks.clear()
	_captors.clear()
	_owners.clear()
	_capture.clear()
	_hill = 0
	_hill_left = HILL_TIME
	_hill_team = -1
	_attack = 0
	match _mode:
		"tdm":
			status = "TEAM DEATHMATCH"
			detail = "First team to %d eliminations." % _target
		"dom":
			status = "DOMINATION"
			detail = "Capture and hold A, B and C."
			for i in _zones.size():
				_captors.append(-1)
				_owners.append(-1)
				_capture.append(0.0)
				_zone_marks.append(_marker(_zones[i], _letter(i), NEUTRAL, CONTROL_RADIUS))
		"hp":
			status = "HARDPOINT"
			detail = "Hold the marked hill."
			if not _hills.is_empty():
				_hill_mark = _marker(_hills[0], "HILL 1", GOLD, CONTROL_RADIUS)
		"kc":
			status = "KILL CONFIRMED"
			detail = "Collect enemy tags to score. Recover friendly tags to deny."
		"ctf":
			status = "CAPTURE THE FLAG"
			detail = "Bring the enemy flag home while yours is at base."
			for i in mini(2, _homes.size()):
				var home := _marker(_homes[i], "%s BASE" % _team(i), _tint(i), 1.6)
				_label(home, "%s FLAG" % _team(i), _tint(i), 0.9).hide()
				_flags.append({"carrier": -1, "at": _homes[i], "dropped": false, "age": 0.0, "art": _flag_art(_homes[i], i)})
		"snd":
			status = "SEARCH & DESTROY"
			for i in _sites.size():
				_site_marks.append(_marker(_sites[i], "UPLINK %s" % _letter(i), GOLD, SITE_RADIUS))
			reset_round(0)


func reset_round(attacking_team: int) -> void:
	_attack = clampi(attacking_team, 0, 1)
	round_winner = -2
	_site_index = -1
	_activate_index = -1
	_activate = 0.0
	_interrupt = 0.0
	_link_left = 0.0
	if _mode != "snd":
		return
	status = "SEARCH & DESTROY"
	detail = "%s attacks. Hold a site to start the uplink." % _team(_attack)
	for i in _site_marks.size():
		_paint_marker(_site_marks[i], "UPLINK %s" % _letter(i), GOLD)


func tick(delta: float, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> void:
	if winner != -2 or actors.size() != alive.size() or actors.size() != teams.size():
		return
	match _mode:
		"dom": _tick_dom(delta, actors, alive, teams)
		"hp": _tick_hill(delta, actors, alive, teams)
		"kc": _tick_tags(delta, actors, alive, teams)
		"ctf": _tick_flags(delta, actors, alive, teams)
		"snd": _tick_search(delta, actors, alive, teams)


func on_elimination(killer: int, victim: int, at: Vector3, teams: Array[int]) -> void:
	if winner != -2 or victim < 0 or victim >= teams.size():
		return
	var defeated := teams[victim]
	var scoring := teams[killer] if killer >= 0 and killer < teams.size() else -1
	if _mode == "tdm" and _legal(scoring) and scoring != defeated:
		_point(scoring, 1)
	elif _mode == "kc" and _legal(scoring) and _legal(defeated) and scoring != defeated:
		var ground := _ground_near(at)
		var marker := _marker(ground, "TAG", _tint(defeated), 0.40)
		var chip := _box(marker, Vector3(0.22, 0.09, 0.30), Vector3.UP * 0.18, _tint(defeated))
		chip.rotation.y = PI * 0.25
		marker.get_node("MarkerLabel").position.y = 0.66
		_tags.append({"team": defeated, "node": marker, "age": TAG_AGE})
	elif _mode == "ctf":
		for i in _flags.size():
			if int(_flags[i]["carrier"]) == victim:
				_drop_flag(i, _ground_near(at))


func on_timeout(_alive: Array[bool], _teams: Array[int]) -> void:
	if winner != -2:
		return
	if _mode == "snd":
		if round_winner == -2 and _site_index < 0:
			_finish_round(1 - _attack)
		return
	winner = 0 if scores[0] > scores[1] else (1 if scores[1] > scores[0] else -1)


func goal_for(index: int, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> Vector3:
	if index < 0 or index >= actors.size() or index >= teams.size() or not is_instance_valid(actors[index]):
		return Vector3.INF
	var team := teams[index]
	var from := actors[index].global_position
	match _mode:
		"dom":
			var best := INF
			var spot := Vector3.INF
			for i in _zones.size():
				var cost := from.distance_squared_to(_zones[i]) * (3.7 if _owners[i] == team else 1.0)
				if cost < best:
					best = cost
					spot = _zones[i]
			return spot
		"hp":
			return _hills[_hill] if not _hills.is_empty() else Vector3.INF
		"kc":
			var best := 9.0 * 9.0
			var spot := Vector3.INF
			for tag in _tags:
				var marker := tag["node"] as Node3D
				var distance := from.distance_squared_to(marker.global_position)
				if distance < best:
					best = distance
					spot = marker.global_position
			return spot
		"ctf":
			if _flags.size() != 2 or not _legal(team):
				return Vector3.INF
			var enemy := _flags[1 - team]
			var own := _flags[team]
			if int(enemy["carrier"]) == index:
				return _homes[team]
			var thief := int(own["carrier"])
			if _valid(thief, actors, alive):
				return actors[thief].global_position
			if bool(own["dropped"]):
				return own["at"]
			var carrier := int(enemy["carrier"])
			if _valid(carrier, actors, alive):
				return _homes[team]
			return enemy["at"]
		"snd":
			if _site_index >= 0:
				return _sites[_site_index]
			if _activate_index >= 0:
				return _sites[_activate_index]
			if not _sites.is_empty():
				return _sites[posmod(index + _attack, _sites.size())]
	return Vector3.INF


func _tick_dom(delta: float, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> void:
	_point_clock += delta
	var counts: Array[int] = [0, 0]
	var words := PackedStringArray()
	for i in _zones.size():
		var mask := _team_presence(_zones[i], CONTROL_RADIUS, actors, alive, teams)
		var controller := _one_team(mask)
		if controller != -1 and controller != _owners[i]:
			if _captors[i] != controller:
				_capture[i] = 0.0
				_captors[i] = controller
			_capture[i] += delta
			if _capture[i] >= 2.5:
				_owners[i] = controller
				_capture[i] = 0.0
				_captors[i] = -1
		elif mask != 3:
			_capture[i] = move_toward(_capture[i], 0.0, delta)
		var owner := _owners[i]
		if _legal(owner):
			counts[owner] += 1
		var marker_text := "%s  %s" % [_letter(i), "CONTESTED" if mask == 3 else (_team(owner) if _legal(owner) else "NEUTRAL")]
		if _capture[i] > 0.0 and mask != 3:
			marker_text = "%s  %d%%" % [_letter(i), mini(99, floori(_capture[i] * 40))]
		_paint_marker(_zone_marks[i], marker_text, GOLD if mask == 3 else _tint(owner))
		words.append(_letter(i) + ":" + (_team(owner) if _legal(owner) else "OPEN"))
	while _point_clock >= 1.0 and winner == -2:
		_point_clock -= 1.0
		scores[0] += counts[0]
		scores[1] += counts[1]
		if scores[0] >= _target or scores[1] >= _target:
			winner = 0 if scores[0] > scores[1] else (1 if scores[1] > scores[0] else -1)
	detail = "   ".join(words)


func _tick_hill(delta: float, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> void:
	if _hills.is_empty():
		return
	_hill_left -= delta
	while _hill_left <= 0.0:
		_hill = (_hill + 1) % _hills.size()
		_hill_left += HILL_TIME
		_point_clock = 0.0
		_hill_team = -1
		_hill_mark.global_position = _hills[_hill]
	var mask := _team_presence(_hills[_hill], CONTROL_RADIUS, actors, alive, teams)
	var team := _one_team(mask)
	if team != _hill_team:
		_point_clock = 0.0
		_hill_team = team
	if _legal(team):
		_point_clock += delta
		while _point_clock >= 1.0 and winner == -2:
			_point_clock -= 1.0
			_point(team, 1)
	var condition := "CONTESTED" if mask == 3 else (_team(team) if _legal(team) else "OPEN")
	_paint_marker(_hill_mark, "HILL %d  /  %s" % [_hill + 1, condition], GOLD if mask == 3 else _tint(team))
	detail = "Hill %d/%d   %s   /   moves in %ds" % [_hill + 1, _hills.size(), condition, ceili(_hill_left)]


func _tick_tags(delta: float, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> void:
	for i in range(_tags.size() - 1, -1, -1):
		var tag := _tags[i]
		tag["age"] = float(tag["age"]) - delta
		var marker := tag["node"] as Node3D
		var nearest := -1
		var distance := PICK_RADIUS * PICK_RADIUS
		for j in actors.size():
			if not _valid(j, actors, alive) or not _legal(teams[j]):
				continue
			var d := actors[j].global_position.distance_squared_to(marker.global_position)
			if d < distance:
				distance = d
				nearest = j
		if nearest < 0 and float(tag["age"]) > 0.0:
			continue
		if nearest >= 0:
			var friendly := teams[nearest] == int(tag["team"])
			detail = "Friendly tag denied." if friendly else "%s confirmed an enemy tag." % _team(teams[nearest])
			if not friendly:
				_point(teams[nearest], 1)
		marker.queue_free()
		_tags.remove_at(i)
		if winner != -2:
			break


func _tick_flags(delta: float, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> void:
	if _flags.size() != 2:
		return
	for i in 2:
		var flag := _flags[i]
		var carrier := int(flag["carrier"])
		var art := flag["art"] as Node3D
		if carrier != -1:
			if not _valid(carrier, actors, alive):
				_drop_flag(i, flag["at"])
				continue
			var position_on_floor := actors[carrier].global_position
			flag["at"] = position_on_floor
			art.global_position = position_on_floor + Vector3.UP * 1.20
			var own := _flags[1 - i]
			if int(own["carrier"]) == -1 and not bool(own["dropped"]) and _within(position_on_floor, _homes[1 - i], 1.6):
				detail = "%s captured the enemy flag." % _team(1 - i)
				_send_home(i)
				_point(1 - i, 1)
			continue
		if bool(flag["dropped"]):
			flag["age"] = float(flag["age"]) - delta
			if float(flag["age"]) <= 0.0:
				_send_home(i)
				continue
		for j in actors.size():
			if not _valid(j, actors, alive) or not _legal(teams[j]) or not _within(actors[j].global_position, flag["at"], 1.02):
				continue
			if teams[j] == i:
				if bool(flag["dropped"]):
					detail = "%s returned its flag." % _team(i)
					_send_home(i)
					break
				continue
			flag["carrier"] = j
			flag["dropped"] = false
			detail = "%s took the %s flag." % [_team(teams[j]), _team(i)]
			break
		if winner != -2:
			break


func _drop_flag(index: int, at: Vector3) -> void:
	var flag := _flags[index]
	flag["carrier"] = -1
	flag["at"] = at
	flag["dropped"] = true
	flag["age"] = FLAG_AGE
	(flag["art"] as Node3D).global_position = at
	detail = "%s flag dropped. Return or recover it." % _team(index)


func _send_home(index: int) -> void:
	var flag := _flags[index]
	flag["carrier"] = -1
	flag["at"] = _homes[index]
	flag["dropped"] = false
	flag["age"] = 0.0
	(flag["art"] as Node3D).global_position = _homes[index]


func _tick_search(delta: float, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> void:
	if round_winner != -2:
		return
	var count: Array[int] = [0, 0]
	for i in actors.size():
		if _valid(i, actors, alive) and _legal(teams[i]):
			count[teams[i]] += 1
	if count[0] == 0 and count[1] == 0 and _site_index < 0:
		_finish_round(-1)
		return
	if count[1 - _attack] == 0:
		_finish_round(_attack)
		return
	if count[_attack] == 0 and _site_index < 0:
		_finish_round(1 - _attack)
		return
	if _site_index < 0:
		var candidate := -1
		for i in _sites.size():
			var mask := _team_presence(_sites[i], SITE_RADIUS, actors, alive, teams)
			if mask == 1 << _attack:
				candidate = i
				break
		if candidate != _activate_index:
			_activate_index = candidate
			_activate = 0.0
		if candidate >= 0:
			_activate += delta
			detail = "%s connecting to %s  /  %d%%" % [_team(_attack), _letter(candidate), mini(99, floori(_activate / 2.5 * 100))]
			if _activate >= 2.5:
				_site_index = candidate
				_link_left = LINK_TIME
		else:
			detail = "%s attacks. Hold an uplink site." % _team(_attack)
		for i in _site_marks.size():
			var text := "UPLINK %s" % _letter(i)
			if i == candidate:
				text += "  /  %d%%" % mini(100, floori(_activate / 2.5 * 100))
			_paint_marker(_site_marks[i], text, _tint(_attack) if i == candidate else GOLD)
		return
	_link_left -= delta
	var defenders_mask := 1 << (1 - _attack)
	var present := _team_presence(_sites[_site_index], SITE_RADIUS, actors, alive, teams)
	if present == defenders_mask:
		_interrupt += delta
	else:
		_interrupt = 0.0
	_paint_marker(_site_marks[_site_index], "%s ACTIVE  /  %ds" % [_letter(_site_index), maxi(0, ceili(_link_left))], _tint(_attack))
	detail = "%s uplink at %s  /  %ds" % [_team(_attack), _letter(_site_index), maxi(0, ceili(_link_left))]
	if _interrupt > 0.0:
		detail += "  /  Interrupt %d%%" % mini(100, floori(_interrupt / 3.0 * 100))
	if _interrupt >= 3.0:
		_finish_round(1 - _attack)
	elif _link_left <= 0.0:
		_finish_round(_attack)


func _finish_round(result: int) -> void:
	round_winner = result
	detail = "%s won the round." % _team(result) if _legal(result) else "Round drawn."
	if _legal(result):
		_point(result, 1)


func _point(team: int, count: int) -> void:
	if not _legal(team) or winner != -2:
		return
	scores[team] += count
	if scores[team] >= _target:
		winner = team


func _team_presence(at: Vector3, radius: float, actors: Array[CharacterBody3D], alive: Array[bool], teams: Array[int]) -> int:
	var mask := 0
	for i in actors.size():
		if _valid(i, actors, alive) and _legal(teams[i]) and _within(actors[i].global_position, at, radius):
			mask |= 1 << teams[i]
	return mask


func _within(position: Vector3, at: Vector3, radius: float) -> bool:
	var offset := position - at
	return absf(offset.y) < 1.35 and (offset.x * offset.x + offset.z * offset.z) <= radius * radius


func _valid(index: int, actors: Array[CharacterBody3D], alive: Array[bool]) -> bool:
	return index >= 0 and index < actors.size() and index < alive.size() and alive[index] and is_instance_valid(actors[index])


func _ground_near(at: Vector3) -> Vector3:
	if not is_inside_tree():
		return at
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.45, at - Vector3.UP * 3.4, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or Vector3(hit["normal"]).y < 0.48:
		return at
	return hit["position"]


func _legal(team: int) -> bool:
	return team == 0 or team == 1


func _tint(team: int) -> Color:
	return BLUE if team == 0 else (ORANGE if team == 1 else NEUTRAL)


func _team(team: int) -> String:
	return "BLUE" if team == 0 else "ORANGE"


func _letter(index: int) -> String:
	return char(65 + index)


func _marker(at: Vector3, title: String, color: Color, radius: float) -> Node3D:
	var marker := Node3D.new()
	add_child(marker)
	marker.global_position = at
	var shape := TorusMesh.new()
	shape.inner_radius = radius * 0.95
	shape.outer_radius = radius
	shape.rings = 36
	shape.ring_segments = 5
	var ring := MeshInstance3D.new()
	ring.name = "MarkerRing"
	ring.mesh = shape
	ring.position = Vector3.UP * 0.055
	ring.scale.y = 0.12
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = _ink(color)
	marker.add_child(ring)
	var label := _label(marker, title, color, 1.3)
	label.name = "MarkerLabel"
	marker.set_meta("objective_color", color)
	return marker


func _paint_marker(marker: Node3D, title: String, color: Color) -> void:
	var label := marker.get_node("MarkerLabel") as Label3D
	if label.text != title:
		label.text = title
	if marker.get_meta("objective_color") != color:
		marker.set_meta("objective_color", color)
		label.modulate = color
		var ring := marker.get_node("MarkerRing") as MeshInstance3D
		(ring.material_override as StandardMaterial3D).albedo_color = color


func _flag_art(at: Vector3, index: int) -> Node3D:
	var art := Node3D.new()
	add_child(art)
	art.global_position = at
	_box(art, Vector3(0.075, 1.38, 0.075), Vector3.UP * 0.68, MUTED)
	_box(art, Vector3(0.47, 0.38, 0.08), Vector3(0.25, 1.13, 0), _tint(index))
	_label(art, "%s FLAG" % _team(index), _tint(index), 1.62)
	return art


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = _ink(color)
	node.position = at
	parent.add_child(node)
	return node


func _label(parent: Node3D, title: String, color: Color, height: float) -> Label3D:
	var node := Label3D.new()
	node.position = Vector3.UP * height
	node.text = title
	node.modulate = color
	node.outline_modulate = Color("192532")
	node.outline_size = 8
	node.font_size = 50
	node.pixel_size = 0.0044
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(node)
	return node


func _ink(color: Color) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = color
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return ink


func _one_team(mask: int) -> int:
	return 0 if mask == 1 else (1 if mask == 2 else -1)
