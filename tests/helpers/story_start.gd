extends RefCounted

static func journeys(game) -> void:
	game.story.prologue.setup = 3
	game.phase = 1
	game.story.boards = "roof"
	game.story.mark = "sun"
	game.story.step = "journeys"

const Market = preload("res://tests/helpers/market_visit.gd")

static func install(game,id: String) -> void:
	if game.workstations[id]: return
	var wait: int = game.Supply.until_open(game.hours)
	if wait: game.wait_hours(wait)
	game.buy_fitting(id)
	game.unlock_workstation(id)

static func craft(game,kind: int) -> void:
	var recipe: Dictionary = game.RECIPES[kind]
	Market.stock(game,"iron",recipe.iron)
	Market.stock(game,"wood",recipe.wood)
	game.craft(kind,0)

static func house(game) -> void:
	for id in game.Story.Prologue.SETUP: game.story_choice(id)

static func orders(game, count: int) -> void:
	while game.orders_completed < count:
		var before: int = game.orders_completed
		craft(game,game.orders[0].kind)
		game.sell(game.next_id-1,true)
		if game.orders_completed == before: return

static func prepare_armor(game) -> void:
	if game.story.step == "house": house(game)
	if game.recipe_available(2):
		orders(game,3)
		return
	orders(game,1)
	install(game,"bellows")
	game.upgrade()
	game.craft(1,1)
	game.sell(game.next_id-1,true)
	orders(game,3)

static func fair(game) -> void:
	if game.story.step == "house": house(game)
	if game.story.step == "knife":
		for id in ["sharpen","roof","sun"]: game.story_choice(id)
	if game.story.step == "neighbors":
		game.story_choice("horseshoe")
		craft(game,1)
		for id in ["axe","sickle","work","reply","iron","share"]: game.story_choice(id)
	orders(game,3)
	if game.story.step == "forgery": game.story_choice("upper")
	if game.story.step == "compensation": game.story_choice("dispute")
	if game.story.step == "market_clue":
		if game.Supply.until_open(game.hours): game.story_choice("wait_market")
		game.story_choice("clue")
	for id in ["forgive","guest","walk"]: game.story_choice(id)
	orders(game,game.Story.ORDER_GOAL)
	install(game,"bellows")
	craft(game,0)
	for day in 4:
		if not game.Story.Prologue.until_fair(game.hours): break
		game.story_choice("wait_fair")
	game.story_choice("open_fair")

static func merchant(game) -> void:
	if game.story.step == "merchant": return
	fair(game)
	if game.story.step != "fair": return
	for id in ["show:%d" % (game.next_id-1),"premium","accept","finish","chapter"]:
		game.story_choice(id)

static func prepare_license(game) -> void:
	merchant(game)
	game.story_choice("decline")
	game.story_choice("nurse")
