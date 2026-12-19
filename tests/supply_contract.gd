extends SceneTree

const Campaign = preload("res://scripts/campaign/campaign_state.gd")
const Supply = Campaign.Supply
const FILE := "user://supply_contract_test.json"
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failures += 1

func reload_game(game):
	var restored := Campaign.new()
	check(game.save_game(FILE) and restored.load_game(FILE),"Supply reload")
	return restored

func ready_game():
	var game := Campaign.new()
	game.phase = 1
	game.reputation = 12
	game.craft(1,0)
	game.craft(1,0)
	return game

func first_delivery() -> void:
	var game = ready_game()
	var old: Dictionary = game.export_data()
	old.version = 7
	old.erase("supply")
	var migrated := Campaign.new()
	check(migrated.import_data(old) and migrated.supply.is_empty(),"No phantom agreement in legacy saves")
	var tool: Dictionary = game.items[0]
	var another: Dictionary = game.items[1]
	game.visitor.character_id = "runa"
	var terms := Supply.quote(game,"wood",tool.id,0)
	check(terms.reason == "" and terms.hours == 8 and terms.meal == 2 and terms.fee == 25 and terms.amount == 20,"Exact price and provision preview")
	var before := Vector3i(game.gold,game.food,game.water)
	var stock: int = game.wood
	Supply.exchange(game,"wood",tool.id,0)
	check(Vector3i(game.gold,game.food,game.water) == before-Vector3i(25,2,2),"Escort paid at departure")
	check(game.items == [another] and game.wood == stock,"Only the selected axe is handed over")
	check(Supply.busy(game,0) and not game.character_available("runa") and game.visitor.get("character_id","") != "runa","Escort absent from shop")
	check(game.departure_reason(0,0).contains("обоз") and game.Captains.preview(game,0).captain_id == "","Other contracts respect the assignment")
	var in_transit: Dictionary = game.export_data()
	Supply.exchange(game,"wood",another.id,-1)
	Supply.exchange(game,"iron",tool.id,1)
	Supply.exchange(game,"iron",another.id,0)
	Supply.manage(game,"wood","cancel")
	check(game.export_data() == in_transit,"No duplicate payment, axe, group or cancellation in flight")
	for key in ["due","group","tool","mode"]:
		var invalid := in_transit.duplicate(true)
		invalid.supply.wood[key] = {"due":game.hours,"group":2,"tool":another.id,"mode":"active"}[key]
		check(not Campaign.new().import_data(invalid),"Reject corrupted "+key)
	var both := in_transit.duplicate(true)
	both.supply.iron = both.supply.wood.duplicate(true)
	check(not Campaign.new().import_data(both),"Cannot double-pledge an axe")
	Supply.exchange(game,"iron",another.id,-1)
	check(Supply.has_caravan(game) and game.supply.size() == 2,"Two independent deliveries")
	var iron: int = game.iron
	game.wait_hours(7)
	check(game.wood == stock and game.iron == iron,"No early delivery")
	game = reload_game(game)
	check(Supply.busy(game,0),"Escort persists after reload")
	game.wait_hours(1)
	check(game.wood == stock+20 and game.iron == iron+10 and not Supply.has_caravan(game),"Full cart and pack horses arrive")
	check(not Supply.busy(game,0) and game.character_available("runa"),"Release crew at the agreed hour")
	check("quarry" in game.known_places and "woodlot" in game.known_places,"Sources discovered")
	game = reload_game(game)
	game.wait_hours(24)
	check(game.wood == stock+20 and game.iron == iron+10,"No repeats before agreement")

func agreement() -> void:
	var game = ready_game()
	Supply.exchange(game,"iron",game.items[0].id,-1)
	game.wait_hours(8)
	check(game.supply.iron.mode == "offer" and Supply.until_open(game.hours) == 10,"Cargo arrives exactly at closing")
	Supply.manage(game,"iron","start",10)
	check(game.supply.iron.mode == "offer","No signing a contract at night")
	game.wait_hours(Supply.until_open(game.hours))
	game.iron = 5
	Supply.manage(game,"iron","start",10)
	var gold: int = game.gold
	game.wait_hours(23)
	game = reload_game(game)
	game.wait_hours(1)
	check(game.iron == 10 and game.gold == gold-14,"One charge on delivery")
	game = reload_game(game)
	game.wait_hours(24)
	check(game.iron == 10 and game.gold == gold-14,"No charge above the reserve threshold")
	Supply.manage(game,"iron","pause")
	game = reload_game(game)
	game.iron = 0
	game.wait_hours(24)
	check(game.iron == 0 and not Supply.has_caravan(game),"Paused orders survive reload")
	game.gold = 13
	Supply.manage(game,"iron","start",10)
	game.wait_hours(24)
	check(game.iron == 0 and game.gold == 13,"Skip an unaffordable load")
	game.gold += 1
	game.wait_hours(24)
	check(game.iron == 5 and game.gold == 0,"Automatically retry on the next day")
	Supply.manage(game,"iron","cancel")
	game.gold = 100
	game = reload_game(game)
	game.wait_hours(24)
	check(game.iron == 5 and game.gold == 100 and game.supply.is_empty(),"Cancellation stops all future charges")

func market_hours() -> void:
	for start in [0,24,240]:
		for hour in 24:
			var delay := Supply.until_open(start+hour)
			var expected := 6-hour if hour < 6 else (30-hour if hour >= 20 else 0)
			check(delay == expected,"Hours until market opens at "+str(start+hour))
	var game = ready_game()
	game.wait_hours(7)
	var tool: int = game.items[0].id
	var iron: int = game.iron
	var wood: int = game.wood
	Supply.exchange(game,"wood",tool,0)
	game.buy("iron")
	check(game.hours == 20 and game.iron == iron+5,"Last daytime purchase finishes at closing")
	game = reload_game(game)
	var before: Dictionary = game.export_data()
	check(game.buy("food") == Supply.closed_text(),"No purchase after closing")
	check(game.town_quest("guard") == Supply.closed_text(),"No requests after closing")
	check(Supply.exchange(game,"iron",game.items[0].id,-1) == Supply.closed_text(),"No new exchange after closing")
	check(game.export_data() == before,"Rejected visits cost no time, stock, gold or tools")
	game.wait_hours(7)
	check(game.hours == 27 and game.wood == wood+20 and not Supply.busy(game,0),"Night delivery releases escort")
	game = reload_game(game)
	game.wait_hours(2)
	check(game.buy("water") == Supply.closed_text() and game.hours == 29,"Still closed at 05:00")
	game.wait_hours(1)
	Supply.manage(game,"wood","start",40)
	check(game.supply.wood.mode == "active","Contract available at 06:00")
	game.wait_hours(14)
	before = game.export_data()
	for action in ["pause","cancel"]:
		check(Supply.manage(game,"wood",action) == Supply.closed_text(),"No contract changes at night")
	check(game.export_data() == before,"Existing contract stays active")
	var gold: int = game.gold
	game.wait_hours(Supply.until_open(game.hours))
	check(game.hours == 54 and game.wood == wood+25 and game.gold == gold-10,"Regular delivery runs once while waiting")

func interrupted_wait() -> void:
	var game = ready_game()
	game.wait_hours(7)
	var food: int = game.food
	game.town_quest("residents")
	check(game.hours == 22 and game.food == food-Supply.DONATION and "residents" in game.quest_flags,"Accepted work finishes after closing")
	game.groups[0].trust = 6
	game.depart(0,0,3,3,0)
	game.wait_hours(Supply.until_open(game.hours))
	check(game.has_event() and game.work.get("kind") == "wait" and game.hours < 30,"Report interrupts the wait before dawn")
	if not game.has_event(): return
	game = reload_game(game)
	check(game.work.remaining == 30-game.hours,"Only unspent hours remain")
	game.resolve_event(game.expeditions[0].id,"return")
	game.continue_work()
	check(game.hours == 30 and game.can_act() and Supply.market_reason(game).is_empty(),"Resume to the same morning after reload")

func restrictions() -> void:
	var game = ready_game()
	game.party_unlocked = true
	game.heroes[0].hired = true
	var tool: int = game.items[0].id
	game.equip_character("mira",tool)
	check(not Supply.quote(game,"iron",tool,-1).reason.is_empty(),"Cannot trade an equipped axe")
	game.depart(0,0)
	tool = game.items.back().id
	check(not Supply.quote(game,"wood",tool,0).reason.is_empty(),"No escort during an expedition")
	var siege = ready_game()
	Supply.exchange(siege,"wood",siege.items[0].id,0)
	var stock: int = siege.wood
	siege.phase = 2
	siege.war_start = siege.hours-143
	siege.wait_hours(1)
	check(siege.phase == 3 and siege.wood == stock+10 and siege.supply.is_empty(),"Recall at siege with half load")
	siege = reload_game(siege)
	check(not Supply.busy(siege,0) and not Supply.quote(siege,"wood",siege.items[0].id,-1).reason.is_empty(),"No stranded escorts or departures")
	siege.wait_hours(12)
	check(siege.wood == stock+10,"No second delivery in siege")

func _initialize() -> void:
	market_hours()
	interrupted_wait()
	first_delivery()
	agreement()
	restrictions()
	if FileAccess.file_exists(FILE): DirAccess.remove_absolute(FILE)
	print("SUPPLY CONTRACT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
