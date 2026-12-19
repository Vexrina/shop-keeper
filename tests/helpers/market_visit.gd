extends RefCounted

static func buy(game, resource: String) -> bool:
	var wait: int = game.Supply.until_open(game.hours)
	if wait: game.wait_hours(wait)
	var before: int = game.get(resource)
	game.buy(resource)
	return game.get(resource) > before

static func stock(game, resource: String, needed: int) -> bool:
	while game.get(resource) < needed:
		if not buy(game,resource): return false
	return true
