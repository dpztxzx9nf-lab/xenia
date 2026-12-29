extends RefCounted
## The few of a long list of standing things that are near, for whoever would otherwise go through the
## whole list again and again. The list is gone through afresh only once its length changes, after a
## move of a few metres, and now and then for the sake of what may have been moved by hand.
##
## Keep one of these for each list and reach. What it gives may hold things a little out of reach, so
## the asker still measures.

const MOVED := 6.0
const AFRESH := 1500  # Milliseconds.

var _found: Array = []
var _size := -1
var _from := Vector3.INF
var _asked := 0
var _reach := 0.0
var _spot: Callable


## `spot` tells where one of them stands, in the space that is asked in. Left out, that is its global_position.
func _init(reach: float, spot := Callable()) -> void:
	_reach = reach
	_spot = spot


func of(list: Array, at: Vector3) -> Array:
	if list.size() == _size and not due(at):
		return _found
	_size = list.size()
	_from = at
	_asked = Time.get_ticks_msec()
	var far := (_reach + MOVED) * (_reach + MOVED)
	var found: Array = []
	if _spot.is_valid():
		for thing: Variant in list:
			if at.distance_squared_to(_spot.call(thing)) < far:
				found.append(thing)
	else:
		for thing: Variant in list:
			if at.distance_squared_to(thing.global_position) < far:
				found.append(thing)
	_found = found
	return found


## Whether the list has to be gone through again for this place, its length aside. For an asker to whom
## the list itself is dear; until then found() still holds.
func due(at: Vector3) -> bool:
	return _size < 0 or at.distance_squared_to(_from) >= MOVED * MOVED or Time.get_ticks_msec() - _asked >= AFRESH \
			or _found.any(_gone)


## Freed since. Some lists hold plain records instead of nodes, and those are never freed.
static func _gone(thing: Variant) -> bool:
	return typeof(thing) == TYPE_OBJECT and not is_instance_valid(thing)


func found() -> Array:
	return _found


## Look again at the next question, whatever has or has not moved.
func forget() -> void:
	_size = -1
