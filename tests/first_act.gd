extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Start = preload("res://tests/helpers/story_start.gd")
const Routes = preload("res://tests/helpers/story_routes.gd")
const SAVE := "user://first_act_test.json"
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func reload_game(game: State) -> State:
	var copy := State.new()
	check(game.save_game(SAVE) and copy.load_game(SAVE), "Reload " + game.story.step)
	check(game.story == copy.story,"Story after reload " + game.story.step)
	return copy

func voyage(choice: String) -> void:
	var game := State.new()
	Start.prepare_armor(game)
	game.unlock_expeditions()
	check(game.phase == 0,"Reputation alone does not unlock combat")
	game.unlock_workstation("armor")
	Start.merchant(game)
	check(game.story.step == "merchant" and game.orders_completed == 6,"Workshop and neighbour lead to merchant")
	game = reload_game(game)
	for i in 2: Start.craft(game,3)
	var before := game.export_data()
	game.story_choice("accept")
	check(before == game.export_data(),"Missing shield cannot take a partial batch")
	Start.craft(game,3)
	var price := game.gold
	var first := int(game.available_items()[0].id)
	game.story_choice("accept")
	game.story_choice("accept")
	check(game.gold == price + 120 and game.available_items().is_empty(),"One payment, one shipment")
	check(game.story.guard == first and game.character("oswin").equipment.offhand == first,"Oswin wears the smith's shield")
	game = reload_game(game)
	game.story_choice("license")
	check(game.phase == 1 and game.story.step == "dispatch","Ready to deliver")
	game.depart(1,0)
	check(game.expeditions.is_empty(),"First contract precedes other missions")
	game.story_choice("sail")
	check(game.expeditions.size() == 1 and game.story.step == "voyage","Delivery leaves")
	if game.expeditions.is_empty(): return
	var id := int(game.story.trip)
	game = reload_game(game)
	game.wait_hours(6)
	check(game.has_event() and game.work.remaining == 1,"Flood interrupts work")
	game = reload_game(game)
	var bad := game.export_data()
	bad.story.trip += 1
	check(not game.import_data(bad),"Reject a different delivery")
	var balance := game.gold
	game.resolve_event(id,choice)
	game.resolve_event(id,choice)
	check(game.gold == balance - (25 if choice == "detour" else 0),"Detour payment is final")
	game = reload_game(game)
	bad = game.export_data()
	bad.expeditions[0].gold += 40
	check(not game.import_data(bad),"Cannot duplicate payment in transit")
	game.continue_work()
	game.wait_hours(5 if choice == "detour" else 2)
	check(game.story.step == "home" and game.completed == 1,"Wagon returns on time")
	check(game.residents == (2 if choice == "cargo" else 4),"Families follow the wagon")
	check(game.gold == balance + {"cargo":40,"people":0,"detour":15}[choice],"Settle on return")
	game = reload_game(game)
	game.story_choice("settle")
	check(game.story.step == "journeys","Post-voyage visit")
	if choice == "detour":
		Routes.finish_journeys(game)
		check(State.Journeys.complete(game),"Campaign reaches warning without resource grants")
		reload_game(game)

func _init() -> void:
	for choice in State.Story.RESPONSES: voyage(choice)
	var game := State.new()
	var invalid := game.export_data()
	invalid.story.mark = "sun"
	check(not game.import_data(invalid),"No mark before the first visit")
	invalid = game.export_data()
	invalid.story.step = "license"
	check(not game.import_data(invalid),"Cannot bypass merchant")
	var old := game.export_data()
	old.version = 8
	old.erase("story")
	check(game.import_data(old) and game.story.step == "knife","Unlicensed v8 starts at the neighbour")
	old.phase = 1
	check(game.import_data(old) and game.story.step == "legacy" and game.story_marker().is_empty(),"Licensed v8 keeps open roads")
	reload_game(game)
	DirAccess.remove_absolute(SAVE)
	print("FIRST ACT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
