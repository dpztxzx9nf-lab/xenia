extends RefCounted
## How a trade leans, in words. The worth in trade/goods.gd stays hidden and only balances the table.


## Fair when the piles are close, a good deal when the other side gives more, lopsided otherwise.
static func lean(given: float, asked: float, fair: bool) -> String:
	if asked <= 0.0 and given <= 0.0:
		return ""
	if not fair:
		return "Lopsided"
	if asked > given * 1.15 and asked - given >= 8.0:
		return "Good deal"
	if given > asked * 1.25 and given - asked >= 12.0:
		return "Lopsided"
	return "Fair"
