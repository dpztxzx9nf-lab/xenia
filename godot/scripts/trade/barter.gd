extends RefCounted
## How a trade leans, in words. The worth in trade/goods.gd stays hidden and only balances the table.


## Fair when the piles meet. A good deal when they ask less than a stranger would pay for the same
## goods. Lopsided when the pile is short, or when far more is laid down than they asked.
static func lean(given: float, asked: float, fair: bool, saved := 0.0) -> String:
	if asked <= 0.0 and given <= 0.0:
		return ""
	if not fair:
		return "Lopsided"
	var list := asked + saved
	if saved > 0.05 and list > 0.0 and saved / list >= 0.05:
		return "Good deal"
	if given > asked * 1.25 and given - asked >= 12.0:
		return "Lopsided"
	return "Fair"
