extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Start = preload("res://tests/helpers/story_start.gd")
const SAVE := "user://prologue_test.json"
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func reload_game(game: State) -> State:
	var copy := State.new()
	if not game.save_game(SAVE) or not copy.load_game(SAVE):
		check(false, "Cannot load " + game.story.step)
		return game
	check(copy.story == game.story and copy.hours == game.hours and copy.gold == game.gold, "Restore " + game.story.step)
	return copy

func choose(game: State, id: String) -> State:
	var before := game.export_data()
	game.story_choice(id)
	var after := game.export_data()
	check(before != after,"Apply " + id)
	game.story_choice(id)
	check(game.export_data() == after,"Do not repeat " + id)
	return reload_game(game)

func neighbors() -> State:
	var game := State.new()
	var old := game.export_data()
	game.story_choice("house_fire")
	game.story_choice("sharpen")
	check(game.export_data() == old,"Start with tools")
	for id in ["house_tools","house_stone","house_fire","sharpen","shelf","peak","horseshoe"]:
		game = choose(game,id)
	game.iron = 0
	game.wood = 0
	old = game.export_data()
	game.story_choice("axe")
	check(game.export_data() == old,"Carpenter requires a real axe")
	game = choose(game,"salvage")
	Start.craft(game,1)
	game = choose(game,"axe")
	check(game.items.is_empty() and game.wood == 4,"Carpenter takes one axe")
	for id in ["sickle","cash","reply"]: game = choose(game,id)
	return game

func decisions() -> void:
	var game := neighbors()
	var roof := choose(reload_game(game),"roof")
	check(roof.wood == game.wood + 6,"Roof protects timber")
	roof = choose(roof,"share")
	check(roof.food == game.food + 2,"Shelter for the neighbour's supplies")
	var duration: int = game.craft_plan(0,0).hours
	game = choose(game,"tools")
	check(game.craft_plan(0,0).hours == duration - 1 and game.craft_plan(2,0).hours == State.RECIPES[2].hours,"Tools speed up weapons")
	game = choose(game,"cover")
	var before := game.export_data()
	game.story_choice("upper")
	check(before == game.export_data() and game.story_scene().is_empty(),"Three orders before the copy")
	Start.orders(game,3)
	game = choose(game,"lower")
	game = choose(game,"refund")
	check(not game.story.identified and game.story.prologue.refunded,"Mistake and repayment")
	if not game.Supply.until_open(game.hours): game.wait_hours(game.Supply.CLOSE_HOUR-game.hours%24)
	game.story_choice("clue")
	check(game.story.step == "market_clue","Closed market")
	game = choose(game,"wait_market")
	game = choose(game,"clue")
	var report := choose(reload_game(game),"report")
	check(report.reputation == game.reputation + 1 and report.production.skill == 0,"Report the copy")
	game = choose(game,"teach")
	check(game.production.specialization == "blades" and game.production.skill == 1,"Nim joins")
	for id in ["hosts","cart"]: game = choose(game,id)
	check(game.story_scene().is_empty(),"Six orders before the fair")
	Start.orders(game,6)
	Start.craft(game,1)
	for day in 4:
		if game.Story.Prologue.until_fair(game.hours) == 0: break
		game.story_choice("wait_fair")
	game = choose(game,"open_fair")
	check(game.story.step == "fair" and game.hours >= 80,"Opening day with axes alone")

func version_nine(game: State) -> Dictionary:
	var old := game.export_data()
	old.version = 9
	old.story.erase("prologue")
	old.story.journeys.erase("parcel")
	return old

func migrations() -> void:
	var game := State.new()
	var old := version_nine(game)
	old.story.step = "forgery"
	old.story.boards = "shelf"
	old.story.mark = "sun"
	check(game.import_data(old) and game.story.step == "neighbors" and game.story.mark == "sun","Keep established workshop")
	game = reload_game(game)
	var bad := game.export_data()
	bad.story.prologue.neighbors = 4
	check(not game.import_data(bad),"Invalid neighbor index")
	bad = game.export_data()
	bad.story.prologue.erase("fair")
	check(not game.import_data(bad),"Missing fair")
	old.story.journeys = {}
	check(not game.import_data(old),"Damaged v9")
	game = State.new()
	Start.journeys(game)
	check(game.import_data(version_nine(game)) and game.story.journeys.stage == "companion" and not game.story.journeys.parcel,"Skip unstarted search")
	game.story_choice("seek_captive")
	check(game.story.journeys.stage == "companion","No old quest in new route")
	game = State.new()
	Start.journeys(game)
	game.reputation = 12
	game.story_choice("seek_captive")
	game.depart(1,0,3,3,0)
	var trip := int(game.story.journeys.trip_id)
	check(trip > 0 and game.import_data(version_nine(game)) and game.story.journeys.trip_id == trip,"Keep v9 search in progress")
	game = reload_game(game)
	game.wait_hours(12)
	game.story_choice("track")
	game.story_choice("keep_parcel")
	check(game.story.journeys.parcel and game.story.journeys.stage == "companion","Finish old search")
	reload_game(game)
	game = State.new()
	Start.prepare_license(game)
	game.story_choice("license")
	check(game.story.step == "journeys" and game.story.journeys.stage == "companion" and not game.story.journeys.parcel,"Witnesses after alternative contract")
	reload_game(game)

func _init() -> void:
	decisions()
	migrations()
	DirAccess.remove_absolute(SAVE)
	print("PROLOGUE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
