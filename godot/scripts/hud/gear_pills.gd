extends RefCounted
## The small gear plates in the bottom left corner: light and flares, grapple, drone. Each is up only
## while it has something to say, or for a moment after that changed. They stack up from the
## corner without gaps. The backpack lists every key of theirs.

const GROUP := &"above_health"
const LAST := &"gear_news"
const UNTIL := &"gear_until"
const PLACE := &"gear_place"
const LINGER := 5000  # Milliseconds.
const LOWEST := -72.0
const STEP := 36.0


## Called every frame by the owner. `news` is anything that is worth a moment when it changes.
static func present(pill: Control, place: int, busy: bool, news := "") -> void:
	if news != "" and pill.get_meta(LAST, "") != news:
		# What holds from the start is no news.
		if pill.has_meta(LAST):
			pill.set_meta(UNTIL, Time.get_ticks_msec() + LINGER)
		pill.set_meta(LAST, news)
	var want: bool = busy or Time.get_ticks_msec() < int(pill.get_meta(UNTIL, 0))
	if pill.visible == want and pill.has_meta(PLACE):
		return
	pill.set_meta(PLACE, place)
	pill.visible = want
	if pill.is_inside_tree():
		_stack(pill.get_tree())


static func _stack(tree: SceneTree) -> void:
	var up := tree.get_nodes_in_group(GROUP).filter(func(pill: Control) -> bool: return pill.visible and pill.has_meta(PLACE))
	up.sort_custom(func(a: Control, b: Control) -> bool: return a.get_meta(PLACE) < b.get_meta(PLACE))
	for i in up.size():
		up[i].position.y = LOWEST - STEP * i
