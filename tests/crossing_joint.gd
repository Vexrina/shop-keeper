extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
const Rules = preload("res://scripts/battle/tactical_rules.gd")
const Field = preload("res://scripts/battle/crossing_battle.gd")
const Contract = preload("res://scripts/crossing/crossing_contract.gd")
const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const SAVE := "user://crossing_joint_test.json"
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func reload_game(game):
	var restored = State.new()
	if not game.save_game(SAVE) or not restored.load_game(SAVE):
		check(false, "Reload in " + game.crossing.contract.stage)
		return game
	check(restored.hours == game.hours and restored.gold == game.gold, "Time and cash preserved")
	return restored

func reject(game, data: Dictionary, label: String) -> void:
	var before: Dictionary = game.export_data()
	check(not game.import_data(data) and before == game.export_data(), "Atomic rejection of " + label)

func craft(game, kind: int, processing := "standard") -> void:
	var cost: Vector2i = game.material_cost(kind,0,processing)
	MarketVisit.stock(game,"iron",cost.x)
	MarketVisit.stock(game,"wood",cost.y)
	check(game.craft_reason(kind,0,processing) == "", "Available recipe")
	game.craft(kind,0,processing)

func prepare():
	var game = State.new()
	preload("res://tests/helpers/story_start.gd").prepare_armor(game)
	for i in range(3,16):
		if i >= 4 and game.gold >= 360 and game.iron >= 5 and game.wood >= 4: break
		if i == 3: game.unlock_workstation("armor")
		craft(game,game.orders[0].kind)
		game.sell(game.next_id - 1,true)
		if i >= 4 and game.gold >= 360:
			MarketVisit.stock(game,"wood",4)
			MarketVisit.stock(game,"iron",5)
	preload("res://tests/helpers/story_start.gd").prepare_license(game)
	game.unlock_expeditions()
	game.unlock_party()
	for i in 3: game.recruit(i)
	craft(game,3)
	Contract.deliver_first(game,game.next_id - 1)
	game = reload_game(game)
	Contract.second_visit(game)
	check(game.crossing.contract.stage == "ready" and game.alive_party().size() == 3, "Ready from new game")
	return reload_game(game)

func arrive(game, entry: String, group := -1) -> bool:
	var roster := ["mira","borin","elian"] if entry == "landing" else ["borin","mira","elian"]
	if group != -1: roster.clear()
	var reason: String = game.departure_reason(0,group,3,3,0,Recon.RESCUE,"ridge_cut",roster,"",entry)
	check(reason == "", "Rescue available " + reason)
	if reason != "": return false
	game.depart(0,group,3,3,0,Recon.RESCUE,"ridge_cut",roster,"",entry)
	game.wait_hours(3)
	check(game.has_event(), "Player receives encounter")
	if not game.has_event(): return false
	var trip: Dictionary = game.expeditions.back()
	var before: Dictionary = game.export_data()
	for old in ["attack","avoid","careful"]:
		game.resolve_event(trip.id,old)
		check(before == game.export_data(), "No ordinary encounter shortcut")
	game.resolve_event(trip.id,"tactical")
	check(Rules.is_crossing(game.battle), "Manual crossing")
	return Rules.is_crossing(game.battle)

func play(game, commands: Array) -> void:
	for step in commands:
		var action: String = "move" if step is int else step[0]
		var cell: int = step if step is int else step[1]
		check(Rules.act(game.battle,action,cell), "Legal turn %s %d" % [action,cell])

func end_round(game) -> void:
	var current: int = game.battle.round
	for i in 3:
		if current != game.battle.round: break
		check(Rules.act(game.battle,"wait"), "End turn")

func pier(game):
	play(game,[28,["wait",-1],19,20])
	end_round(game)
	play(game,[29,["cover",30]])
	game = reload_game(game)
	check(Rules.forecast(game.battle).enemies[1].receiver_id == "borin", "Cover still active")
	end_round(game)
	play(game,[30,["wait",-1],["attack",21],29])
	end_round(game)
	play(game,[31,["attack",32],38,39,40])
	end_round(game)
	play(game,[["wait",-1],41,50,["take_tools",51]])
	end_round(game)
	play(game,[["wait",-1],51])
	end_round(game)
	end_round(game)
	check(Field.aboard(game.battle).size() == 1, "One passenger on ferry")
	game = reload_game(game)
	play(game,[["wait",-1],42])
	end_round(game)
	play(game,[["wait",-1],33,24])
	end_round(game)
	play(game,[["wait",-1],["depart",24]])
	return game

func landing(game, early: bool):
	play(game,[41,32,23,50,["take_tools",51]])
	end_round(game)
	play(game,[["attack",14],14])
	for i in 4: end_round(game)
	play(game,[15,24])
	if not early:
		play(game,[["wait",-1],41,32])
		end_round(game)
		play(game,[["wait",-1],23])
		end_round(game)
		game = reload_game(game)
	play(game,[["depart",24]])
	return game

func manual(game, entry: String, early := false) -> void:
	print(entry, " before ", [game.gold,game.iron,game.hours])
	var first: Dictionary = game.crossing.contract.first_shield.duplicate(true)
	craft(game,3,"reinforced")
	if entry == "landing":
		game.sell(game.next_id - 1)
		Recon.hire_guide(game)
	else:
		game.equip_character("borin",game.next_id - 1)
	if not arrive(game,entry): return
	check(not game.equipment_items("mira").is_empty(), "Mira retains gear bought before recruitment")
	game = reload_game(game)
	var start: int = game.hours
	var bad: Dictionary = game.export_data()
	if entry == "pier":
		bad.items.back().owner = game.hero_index("mira")
		reject(game,bad,"second owner of Borin's shield")
		bad = game.export_data()
		bad.heroes[game.hero_index("borin")].alive = false
		reject(game,bad,"inconsistent hero life")
		for change in [{"food":32},{"medicine":1},{"gold":500},{"elapsed":0},{"capacity":33}]:
			bad = game.export_data()
			bad.expeditions[0].merge(change,true)
			reject(game,bad,"invalid trip data " + str(change))
		bad = game.export_data()
	bad.battle.travellers.son.cell = Field.FERRY
	reject(game,bad,"premature boarding")
	bad = game.export_data()
	bad.expeditions[0].event.encounter_id = "trip/9/1"
	reject(game,bad,"foreign encounter")
	game.advance_hour()
	check(start == game.hours, "Active battle pauses clock")
	game = pier(game) if entry == "pier" else landing(game,early)
	var result := Rules.result(game.battle)
	check(not result.is_empty(), "Sailing completes encounter")
	if result.is_empty(): return
	var fake := result.duplicate(true)
	fake.rescue_result.result_id = "trip/9/1"
	var before: Dictionary = game.export_data()
	game.finish_battle(fake)
	check(before == game.export_data(), "Foreign result refused")
	game.finish_battle(result)
	check(game.hours == start + 1 and game.battle.is_empty(), "One encounter hour")
	if not game.battle.is_empty(): return
	check(game.crossing.contract.stage == "away" and not game.crossing.contract.repaired, "Wait for delivery")
	game = reload_game(game)
	if game.expeditions.is_empty() or not game.expeditions[0].has("rescue_result"):
		check(false,"Missing return report")
		return
	bad = game.export_data()
	bad.expeditions[0].rescue_result.result_id = "trip/9/1"
	reject(game,bad,"foreign return")
	for forged in [{"losses":["son"]},{"losses":["borin"]},{"shield_events":[{"kind":"cover","id":"borin","round":1,"damage":"1","target_id":"son"}]}]:
		bad = game.export_data()
		bad.expeditions[0].rescue_result.merge(forged,true)
		reject(game,bad,"invalid losses or shield event")
	var trip: Dictionary = game.expeditions[0]
	before = game.export_data()
	game.finish_battle(result)
	game.return_to_city(trip)
	Contract.apply_return(game,trip.rescue_result)
	Contract.apply_return(game,fake.rescue_result)
	check(before == game.export_data(), "No duplicate result or premature delivery")
	game.continue_work()
	game.wait_hours(2)
	check(game.crossing.contract.stage == "returned" and game.expeditions.is_empty(), "Return completed")
	var report: Dictionary = game.crossing.contract.result
	if report.is_empty(): return
	bad = game.export_data()
	bad.applied_results.append("trip/2/1")
	bad.next_expedition = 3
	bad.crossing.contract.result.result_id = "trip/2/1"
	reject(game,bad,"already applied encounter unrelated to the ferry")
	check(report.rescued == (["son"] if early else State.Crossing.TRAVELLERS), "Identities on arrival")
	check(report.tools == (not early) and game.crossing.contract.repaired == report.tools, "Tool delivery")
	check(first == game.crossing.contract.first_shield, "Son keeps original shield")
	if entry == "pier": check(report.shield_events.size() == 1 and report.shield_events[0].id == "borin", "Cover recorded")
	if early:
		check(Contract.medicine_pending(game) and Contract.repair_pending(game), "Follow-up orders")
		Contract.give_medicine(game)
		Contract.repair(game)
	game = reload_game(game)
	check(game.crossing.contract.repaired, "Repair retained")
	before = game.export_data()
	game.return_to_city(trip)
	game.finish_battle(result)
	Contract.repair(game)
	Contract.give_medicine(game)
	check(before == game.export_data(), "No repeat settlement")
	print(entry, " after ", [game.gold,game.iron,game.hours], " ", report)
	if entry == "pier": siege(game)

func finish_old_trip(game) -> void:
	for i in 48:
		if game.has_event():
			var trip: Dictionary = game.expeditions.front()
			game.resolve_event(trip.id, "careful" if trip.event.kind == "battle" else "pass")
		elif not game.work.is_empty(): game.continue_work()
		elif not game.expeditions.is_empty(): game.wait_hours(2)
		else: return
	check(false, "Old expedition should finish")

func siege(game) -> void:
	var contract: Dictionary = game.crossing.contract.duplicate(true)
	game.depart(0,0,3,3,1)
	finish_old_trip(game)
	for id in ["mira","elian","borin"]:
		craft(game,0)
		game.equip_character(id,game.next_id - 1)
	game.depart(0,-1,5,5,1,"personal")
	finish_old_trip(game)
	check(game.personal_done and game.completed >= 2, "Messenger still available")
	for i in 6:
		if game.reputation >= 12: break
		craft(game,game.orders[0].kind)
		game.sell(game.next_id - 1,true)
	preload("res://tests/helpers/story_routes.gd").finish_journeys(game)
	game.start_war()
	check(game.phase == 2, "War begins after crossing")
	for i in 7:
		if game.phase != 2: break
		game.wait_hours(24)
	game = reload_game(game)
	check(game.phase == 3 and game.crossing.contract == contract, "Siege retains all passenger, shield and repair data")
	check(not game.departure_reason(0,0,3,3,0,Recon.RESCUE,"ridge_cut").is_empty(), "No wartime replay")
	for i in 3: game.siege_action("evacuate")
	game.escape("river")
	game = reload_game(game)
	check(game.phase == 4 and game.crossing.contract == contract and game.ending.mayor, "Original ending still accessible")

func captain(game) -> void:
	game.groups[0].trust = 6
	State.Captains.meet(game,0)
	game.groups[0].trust = 0
	if not arrive(game,"pier",0): return
	game = reload_game(game)
	check(game.expeditions[0].order.mode == "manual" and game.groups[0].trust == 0, "Personal trust controls rescue")
	play(game,[["retreat",-1]])
	game.finish_battle(Rules.result(game.battle))
	game.continue_work()
	game.wait_hours(2)
	check(game.crossing.contract.stage == "returned" and not game.crossing.contract.result.departed, "Land retreat")

func automatic(game, group: int) -> void:
	Recon.hire_guide(game)
	game.depart(0,-1,2,2,0,Recon.SCOUT,"ridge_cut",["mira"],"patrol")
	game.wait_hours(5)
	check(game.crossing.intel.patrol and game.crossing.intel.landing, "Scout and guide before automatic rescue")
	if game.visitor.character_id == "nim":
		craft(game,0)
		game.sell(game.next_id - 1)
	for i in 2: MarketVisit.buy(game,"iron")
	MarketVisit.buy(game,"wood")
	State.Apprentice.specialize(game)
	for i in 2: State.Apprentice.enqueue(game,0)
	check(game.production.queue.size() == 2, "Two paid commissions for Nim")
	if game.production.queue.size() != 2: return
	game.groups[group].trust = 5
	State.Captains.meet(game,group)
	game.groups[group].trust = 6
	var start: int = game.hours
	var cash: int = game.gold
	game.orders[0].due = start + 6
	var reputation: int = game.reputation
	var food: int = game.food
	var water: int = game.water
	var medicine: int = game.medicine
	var next_item: int = game.next_id
	game.depart(0,group,3,3,1,Recon.RESCUE,"ridge_cut",[],"","landing","hold")
	game = reload_game(game)
	check(game.expeditions.size() == 1, "Stored automatic trip")
	if game.expeditions.is_empty(): return
	var order: Dictionary = game.expeditions[0].order
	check(order.mode == "auto" and order.trust == 5 and order.retreat == "hold", "Captain controls the party at five")
	game.wait_hours(2)
	var saved: Dictionary = game.export_data()
	game.craft(3,0)
	check(game.hours == start + 5 and game.work.is_empty() and not game.has_event() and game.battle.is_empty(), "Autoplay does not interrupt work")
	check(game.next_id == next_item + 2 and game.production.queue.size() == 1 and game.production.queue[0].remaining == 3, "Concurrent apprentice and smith")
	var trip: Dictionary = game.expeditions.front()
	check(trip.returning and trip.return_left == 2 and trip.elapsed == 5 and trip.has("rescue_result"), "One battle hour and two hours left")
	if not trip.has("rescue_result"): return
	check(game.trip_reports.front().contains("Автобой") and trip.rescue_result.rescued == State.Crossing.TRAVELLERS and trip.rescue_result.tools, "Prepared captain saves three and recovers crate")
	var repeat = State.new()
	check(repeat.import_data(saved), "Restore before contact")
	repeat.craft(3,0)
	check(repeat.trip_reports == game.trip_reports and repeat.expeditions[0].rescue_result == trip.rescue_result, "Repeatable automatic report")
	game = reload_game(game)
	game.craft(3,0)
	check(game.hours == start + 7 and game.work.is_empty() and game.next_id == next_item + 3, "Last hour of work and report coincide")
	check(game.reputation == maxi(0,reputation-2) and game.orders[0].due > game.hours, "Replace expired order on the same hour")
	check(game.crossing.contract.repaired and game.crossing.contract.stage == "returned" and game.expeditions.is_empty(), "Automatic delivery")
	check(game.gold == cash - order.fee and game.food == food - 1 and game.water == water - 1 and game.medicine == medicine, "Payment and spent supplies once")
	check(game.crossing.captains[order.captain_id].trust == 5 and game.applied_results.count(trip.rescue_result.result_id) == 1, "No scout credit for rescue")
	game = reload_game(game)
	var before: Dictionary = game.export_data()
	game.return_to_city(trip)
	game.settle_rescue(trip)
	check(game.export_data() == before, "Detached trip cannot settle twice")
	game.wait_hours(1)
	check(game.reputation == maxi(0,reputation-2), "Expiry applied once")
	check(game.production.queue.is_empty() and game.next_id == next_item + 4, "Both commissions and shields issued once")

func homeward_losses(game, group: int, roster: Array) -> void:
	var start: int = game.hours
	game.depart(0,group,0,3,1,Recon.RESCUE,"river_track",roster)
	game.wait_hours(7)
	var trip: Dictionary = game.expeditions.front()
	var last: String = trip.roster_ids.back()
	if group == -1:
		game.resolve_event(trip.id,"tactical")
		play(game,[["retreat",-1]])
		game.finish_battle(Rules.result(game.battle))
		game.continue_work()
	check(trip.rescue_result.losses.is_empty(),"No losses at the ferry")
	game = reload_game(game)
	game.wait_hours(start+12-game.hours)
	check(not game.character(last).alive,"Third missed meal on the way home")
	if not game.expeditions.is_empty():
		check(game.expeditions[0].rescue_result.losses == [last],"Report includes lost member in transit")
		var bad: Dictionary = game.export_data()
		bad.expeditions[0].rescue_result.losses.clear()
		reject(game,bad,"missing loss during return")
		game = reload_game(game)
		game.wait_hours(1)
	game = reload_game(game)
	check(game.expeditions.is_empty() and game.crossing.contract.result.get("losses") == [last],"Loss kept exactly once at the counter")

func _init() -> void:
	var game = prepare()
	manual(reload_game(game),"pier")
	manual(reload_game(game),"landing")
	manual(reload_game(game),"landing",true)
	captain(reload_game(game))
	for group in 2:
		automatic(reload_game(game),group)
		homeward_losses(reload_game(game),group,[])
	homeward_losses(reload_game(game),-1,["borin"])
	homeward_losses(reload_game(game),-1,["borin","mira","elian"])
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("CROSSING JOINT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
