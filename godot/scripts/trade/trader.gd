extends RefCounted
## Somebody who trades: what they are short of, what they have, and how well they think of the
## player. What a thing is worth is not theirs to say, that is trade_bag.gd. trade_table.gd settles
## it, and trade_screen.gd shows it.
##
## To let anybody trade, fill one of these and give it to `trading.market.trade_with(trader, node)`.

signal struck(gave: Dictionary, got: Dictionary, worth: float)

const LIKED := 1.3
const PLENTY := 0.6  # What they pay for what they have enough of,
const CHEAP := 0.8  # and what they let it go for.
const KEEP := 1.35  # Everybody asks for more than they give.

var title := ""
## What they say when you walk up.
var line := ""
## -> how they stand with the player, in words.
var standing: Callable
## Item or category -> how much more or less it is worth to them, see trade_bag.gd for both.
var wants: Dictionary = {}
## -> [{id, n}] of what they have. A row may say more of itself, see `about`.
var shelf: Callable
## -> what they ask, next to what they would ask of a stranger.
var deal: Callable
## (id, n), once a trade is struck: it is no longer on their shelf.
var took: Callable
## For what only they have, which trade_bag.gd does not know: (id) -> {label, detail, worth, page,
## tint, picture, one}, where `worth` is the price as it is; (id) -> why it can't be had, or "";
## and (id) -> whether it was handed over.
var about: Callable
var hindrance: Callable
var hand: Callable


func want(id: String, category: String) -> float:
	return wants.get(id, wants.get(category, 1.0))


func asks() -> float:
	return deal.call() if deal.is_valid() else 1.0


## "Medicine, soap and whiskey": what they would rather have than anything else.
func likes(names: Callable) -> Array:
	return wants.keys().filter(func(id: String) -> bool: return wants[id] > 1.0).map(names)


func has_plenty(names: Callable) -> Array:
	return wants.keys().filter(func(id: String) -> bool: return wants[id] < 1.0).map(names)
