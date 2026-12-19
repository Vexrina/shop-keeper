extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Start = preload("res://tests/helpers/story_start.gd")
const Fair = preload("res://scripts/market/fair_rules.gd")
const SAVE := "user://prologue_fair_test.json"
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func reload_game(game: State) -> State:
	var copy := State.new()
	check(game.save_game(SAVE) and copy.load_game(SAVE),"Reload fair")
	check(game.story == copy.story,"Retain fair progress")
	return copy

func _init() -> void:
	var game := State.new()
	Start.fair(game)
	if game.story.step != "fair" or game.available_items().is_empty():
		push_error("Fair starts with free stock")
		quit(1)
		return
	var item: Dictionary = game.available_items()[0]
	var show := "show:%d" % item.id
	var gold := game.gold
	var start := game.hours
	game.story_choice("show:%d" % game.next_id)
	check(Fair.displayed(game).is_empty(),"Reject missing lot")
	game.story_choice(show)
	game.story_choice("swap")
	check(Fair.displayed(game).is_empty(),"Swapping does not commit stock")
	game.story_choice(show)
	game.story_choice("premium")
	game = reload_game(game)
	check(Fair.displayed(game).id == item.id and game.story.prologue.fair.price == "premium","Retain quoted lot")
	var bad := game.export_data()
	bad.story.prologue.fair.sold = 2
	check(not game.import_data(bad),"Reject unearned sales")
	var sold_elsewhere := reload_game(game)
	sold_elsewhere.sell(item.id)
	var after := sold_elsewhere.export_data()
	sold_elsewhere.story_choice("accept")
	check(after == sold_elsewhere.export_data(),"Cannot resell a lot sold in the shop")
	reload_game(sold_elsewhere)
	var refusal := reload_game(game)
	refusal.story_choice("pass_buyer")
	check(refusal.hours == start+1 and refusal.gold == gold and refusal.available_items().any(func(lot): return lot.id == item.id),"Decline leaves item")
	refusal.story_choice(show)
	refusal.story_choice("premium")
	refusal.story_choice("bargain")
	check(refusal.story.prologue.fair.round == 2 and refusal.story.prologue.fair.sold == 0,"Herbalist refuses costly sword")
	refusal.story_choice(show)
	refusal.story_choice("standard")
	refusal.story_choice("accept")
	check(refusal.story.prologue.fair.sold == 1 and refusal.story_scene().person == "","Three visitors complete the fair")
	game.wait_hours(Fair.CLOSE-start%24)
	after = game.export_data()
	game.story_choice("accept")
	check(after == game.export_data() and game.story_scene().person == "","No trade after closing")
	game.story_choice("morning")
	check(game.hours%24 == Fair.OPEN,"Open next morning")
	gold = game.gold
	game.story_choice("accept")
	var fair: Dictionary = game.story.prologue.fair
	check(fair.sold == 1 and fair.earned > 0 and game.gold == gold+fair.earned,"Pay agreed price")
	check(game.character("borin").personal_inventory.any(func(lot): return lot.id == item.id),"Buyer owns sword")
	game = reload_game(game)
	after = game.export_data()
	game.story_choice("accept")
	check(after == game.export_data(),"One payment only")
	game.story_choice("finish")
	check(game.story.step == "invitation" and game.hours%24 == Fair.CLOSE,"Evening invitation")
	reload_game(game)
	DirAccess.remove_absolute(SAVE)
	print("PROLOGUE FAIR: %d failures" % failures)
	quit(1 if failures else 0)
