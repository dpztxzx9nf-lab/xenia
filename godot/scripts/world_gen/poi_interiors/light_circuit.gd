extends Node3D
## The lights of one room or one floor, the switches that work them, and what of that light
## can be seen outside.
##
## After dark a lit room draws whoever is near, but only by what gets out: nothing past planks,
## a little through whole glass, and all of it through a broken window, an open door or a bay
## that never had one.

signal flipped(on: bool)

const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Switch := preload("res://scripts/world_gen/poi_interiors/light_switch.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

## Dark enough for a lamp to be seen from outside, as WorldStimuli.darkness counts.
const DARK_FROM := 0.25
## Metres that light carries out of an open hole, before WorldStimuli.CARRY has its say.
const CARRIES := 20.0
const THROUGH_GLASS := 0.55
const TELL_EVERY := 0.5
const PLANKS_WITHIN := 0.9
const MEND_SECONDS := 300.0

var on := false
var at_first := false  # As the place was left, before anybody saw to the switch.
var powered := true
var fixtures: Array[Fixture] = []
var switches: Array[Switch] = []
## Holes that nothing ever closes, in this node's space.
var gaps: Array[Vector3] = []
## The part of the building that this lights, in this node's space.
var zone := AABB()

var _lists: Array[Array] = []  # Where its panes and doors are found.
var _known := -1
var _ways: Array[Node3D] = []
var _wait := 0.0


func setup(plan: Dictionary, starts_on: bool) -> void:
	name = "LightCircuit"
	zone = plan["zone"]
	for spot: Vector3 in plan.get("gaps", []):
		gaps.append(spot)
	for spot: Vector3 in plan["lights"]:
		var made := Fixture.new()
		made.setup(plan.get("style", &"strip"), spot, plan.get("rod", 0.0), plan.get("tint", Fixture.WARM), plan.get("reach", 7.0), plan.get("energy", 1.35), plan.get("turned", 0.0))
		made.burst.connect(_on_burst)
		add_child(made)
		fixtures.append(made)
	for row: Array in plan["switches"]:
		var made := Switch.new()
		made.setup(self, row[0], deg_to_rad(row[1]))
		add_child(made)
		switches.append(made)
	on = starts_on
	at_first = starts_on
	refresh()


## Arrays of doors and panes that may still be filling up. Those inside `zone` are this one's.
func watch(lists: Array[Array]) -> void:
	_lists = lists
	_known = -1


## Where it is, for coop/prop_desk.gd: the circuits of one room all have their place in the same spot.
func middle() -> Vector3:
	return global_transform * zone.get_center()


## A friend has seen to the switch.
func turn(to: bool) -> void:
	if on != to:
		on = to
		refresh()
		_wait = TELL_EVERY
		tell()


func flip() -> void:
	on = not on
	refresh()
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, global_transform * zone.get_center(), 6.0, self)
	# At once, not at the next tick: this is the moment that a dark window lights up.
	_wait = TELL_EVERY
	tell()
	flipped.emit(on)


func set_powered(has: bool) -> void:
	if has != powered:
		powered = has
		refresh()


func refresh() -> void:
	for fixture in fixtures:
		fixture.set_lit(on and powered)
	for switch in switches:
		switch.show_state(on, powered)
	if not is_lit():
		_hide_light()


func working() -> int:
	return fixtures.filter(func(fixture: Fixture) -> bool: return not fixture.broken).size()


func is_lit() -> bool:
	return on and powered and working() > 0


func words() -> String:
	if working() == 0:
		return "Flip Light Switch (Lights Broken)"
	if not powered:
		return "Flip Light Switch (No Power)"
	return "Turn Light Off" if on else "Turn Light On"


## This light of it broke before anybody here could see or hear that.
func lose(fixture: Fixture) -> void:
	fixture.go_dark()
	_on_burst(fixture, Vector3.ZERO)


func _on_burst(fixture: Fixture, _at: Vector3) -> void:
	fixture.left = MEND_SECONDS
	if not is_lit():
		_hide_light()


## A light that was put back takes after the others.
func settle() -> void:
	for fixture in fixtures:
		if not fixture.broken and fixture.lit != (on and powered):
			fixture.set_lit(on and powered)


# Seen from outside

## Every physics step while the player is anywhere near.
func tick(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = TELL_EVERY
		tell()


## Tell the zombies, if there is anything for them to see.
func tell() -> void:
	var out := leak()
	if out["share"] <= 0.0:
		_hide_light()
		return
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, out["at"], CARRIES * float(out["share"]), _voice())


## {share, at}: how much of the light gets out by the best way it has, and where that is.
func leak() -> Dictionary:
	var best := {"share": 0.0, "at": global_position}
	if not is_lit() or WorldStimuli.darkness < DARK_FROM:
		return best
	_find_ways()
	var planks := get_tree().get_nodes_in_group(&"plank_barricades")
	for spot in gaps:
		_weigh(best, 1.0, global_transform * spot, planks)
	for way in _ways:
		if not is_instance_valid(way):
			continue
		if way is Pane:
			_weigh(best, 1.0 if way.broken else THROUGH_GLASS, way.aim_center(), planks)
		elif way.get("sealed") != null:
			if not way.sealed:
				_weigh(best, 1.0, way.aim_center(), planks)
		elif way.state != Door.State.SHUT:
			_weigh(best, 1.0, way.aim_center(), planks)
	return best


func _weigh(best: Dictionary, share: float, at: Vector3, planks: Array[Node]) -> void:
	if share <= best["share"]:
		return
	for boards: Node in planks:
		if not boards.gone and boards.aim_center().distance_to(at) < PLANKS_WITHIN:
			return
	best["share"] = share
	best["at"] = at


func _find_ways() -> void:
	var count := 0
	for list in _lists:
		count += list.size()
	if count == _known:
		return
	_known = count
	_ways.clear()
	var into := global_transform.affine_inverse()
	for list in _lists:
		for thing: Node3D in list:
			if zone.has_point(into * thing.global_position):
				_ways.append(thing)


## The glow is told in the name of the first light, so that turning it off does not hush the
## click of the switch.
func _voice() -> Object:
	return fixtures[0]


func _hide_light() -> void:
	for noise in WorldStimuli.listed_sounds():
		if noise.kind == WorldStimuli.Kind.GLOW and noise.source == _voice().get_instance_id():
			noise.until = -INF
