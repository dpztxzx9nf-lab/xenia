extends "res://scripts/trade/trade_screen.gd"
## The same screen for two players: what this one has, what lies there from each of them, and one
## button to say yes. The pockets of the other one are theirs to show, so they are not in it.

signal said_yes(ok: bool)

var _their_head: Label


func setup(who: Node) -> void:
	super(who)
	name = "SwapScreen"


func open(on: Table) -> void:
	super(on)
	_their_head.text = "%s Gives" % on.name_of_them


func _lay_out(three: Container) -> void:
	_have = _list(_column(three, "You Have", SIDE))
	var middle := _column(three, "", 0.0)
	_give_worth = _headed(middle, "You Give")
	_give = _list(middle)
	_foot(middle)
	var right := _column(three, "", SIDE)
	_get_worth = _headed(right, "They Give")
	_their_head = _get_worth.get_parent().get_child(0)
	_get = _list(right)
	# Nobody's shelf is on show here.
	_pages = HFlowContainer.new()
	_shelf = VBoxContainer.new()
	for each: Control in [_pages, _shelf]:
		each.visible = false
		right.add_child(each)


func _deal_theirs() -> void:
	pass


func _deal_piles() -> void:
	for id in table.mine:
		var row: Dictionary = table.told(id, table.more_of(id))
		if not row.is_empty():
			_row(_give, "give " + id, row, table.mine[id], _worth_words(table.pays(id) * table.mine[id], 1), "", func(n: int) -> void: table.back(id, n), table.mine[id], "")
	for id in table.theirs:
		_row(_get, "get " + id, table.trader.about.call(id), table.theirs[id], _worth_words(table.asks(id) * table.theirs[id], 1), "", func(_n: int) -> void: pass, table.theirs[id], "")
	if table.mine.is_empty():
		_give.add_child(_note("Nothing yet. Pick from what you have."))
	if table.theirs.is_empty():
		_get.add_child(_note("Nothing yet. %s is still choosing." % table.name_of_them))


## Nobody takes a gun from a stranger without a look at it.
func _brief() -> Array:
	return []


static func _note(words: String) -> Label:
	var made := Sheet.words(words, 14, Glass.SOFT, 500)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return made


func _weigh() -> void:
	_give_worth.text = _told(table.given())
	_get_worth.text = _told(table.asked())
	_bar.queue_redraw()
	var hitch := table.hitch()
	var tint := Glass.SOFT
	if hitch != "":
		_verdict.text = hitch
	elif table.yes:
		_verdict.text = "Waiting for %s to agree" % table.name_of_them
		tint = Glass.GREEN
	else:
		_verdict.text = table.verdict()
		tint = Glass.GREEN if _verdict.text == "Fair" else Glass.GOLD
		if table.they_yes:
			_verdict.text += ". %s agrees" % table.name_of_them
	_verdict.add_theme_color_override("font_color", tint)
	_strike.text = "Take It Back" if table.yes else "Agree"
	_strike.disabled = (hitch != "" or not table.settled()) and not table.yes
	_fair.disabled = table.theirs.is_empty() or table.is_fair() and table.given() <= table.asked() + 0.01
	_clear.disabled = table.mine.is_empty()


func _on_strike() -> void:
	said_yes.emit(not table.yes)
