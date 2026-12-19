extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const Contract = preload("res://scripts/crossing/crossing_contract.gd")
const SAVE := "user://crossing_contract_test.json"
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func reload_disk(game):
	check(game.save_game(SAVE), "Write isolated save")
	check(Contract.valid_save(JSON.parse_string(FileAccess.get_file_as_string(SAVE))), "Validate JSON contract")
	var loaded = State.new()
	check(loaded.load_game(SAVE), "Load isolated save")
	return loaded

func shield(game, processing: String = "standard", quality: int = 0) -> int:
	var id: int = game.next_id
	game.craft(3, quality, processing)
	check(not game.item_by_id(id).is_empty(), "Craft a real shield")
	return id

func open_workshop(game) -> void:
	for i in 3:
		game.craft(int(game.orders.front().kind), 0)
		game.sell(game.next_id - 1, true)
	game.unlock_workstation("armor")

func test_visits() -> void:
	var game = State.new()
	check(Contract.scene_text(game).is_empty() and Contract.first_reason(game, 1) != "", "No offer before armor")
	open_workshop(game)
	check(game.recipe_available(3) and "сына" in Contract.scene_text(game), "Offer alongside first regular shield order")
	check("70 золота" in Contract.orders_text(game), "Show first price")
	var second := shield(game)
	var first := shield(game, "reinforced")
	var due: int = game.orders[0].due
	var visitor: Dictionary = game.visitor.duplicate(true)
	var cursor: int = game.visitor_cursor
	var gold: int = game.gold
	var hours: int = game.hours
	var before: Dictionary = game.export_data()
	Contract.second_visit(game)
	Contract.deliver_second(game, second)
	Contract.deliver_first(game, -1)
	check(game.export_data() == before, "Out-of-order transactions are inert")
	check(Contract.first_reason(game, first) == "", "Selected free shield is eligible")
	Contract.deliver_first(game, first)
	check(game.gold == gold + 70 and game.crossing.contract.stage == "waiting", "Pay first shield once")
	check(game.crossing.contract.first_shield == {"id":first, "processing":"reinforced", "quality":0}, "Remember only the selected shield")
	check(game.item_by_id(first).is_empty() and game.available_items() == [game.item_by_id(second)], "First shield leaves stock")
	check(game.orders == before.orders and game.characters == before.characters, "No regular sale, visitor change or new character")
	game = reload_disk(game)
	check(game.crossing.contract.first_shield.id == first and game.crossing.contract.deposit == 0, "Identity persists between visits")
	check("щит №%d" % first in Contract.orders_text(game), "First receipt stays in ledger")
	before = game.export_data()
	Contract.deliver_first(game, second)
	Contract.deliver_second(game, second)
	game.sell(first)
	game.sell(first, true)
	check(game.export_data() == before, "Second click or sale cannot transfer either shield")
	check(Contract.visit_reason(game) == "" and "задаток" in Contract.scene_text(game), "Separate second visit")
	Contract.second_visit(game)
	check(game.crossing.contract.stage == "ready" and "не вернулся" in Contract.scene_text(game), "Rescue opens without fulfilling second order")
	check(game.gold == gold + 90 and game.crossing.contract.deposit == 20 and Contract.second_balance(game) == 60, "Deposit and balance")
	check("цена 80, задаток 20, к оплате 60" in Contract.orders_text(game), "Show full price, advance and outstanding amount")
	game = reload_disk(game)
	before = game.export_data()
	Contract.second_visit(game)
	Contract.deliver_second(game, first)
	check(game.export_data() == before, "No duplicate deposit or reused first shield")
	Contract.deliver_second(game, second)
	check(game.gold == gold + 150 and Contract.second_balance(game) == 0 and not Contract.second_pending(game), "Deduct deposit exactly once")
	check(game.crossing.contract.second_shield.id == second and game.items.is_empty(), "Second history is separate")
	game = reload_disk(game)
	before = game.export_data()
	Contract.deliver_second(game, second)
	game.sell(second)
	check(game.export_data() == before and game.gold == gold + 150, "Closed order stays closed")
	check("оплачен полностью" in Contract.orders_text(game), "Show final payment")
	check(game.hours == hours and game.orders[0].due == due and game.orders_completed == 3, "Preserve time and ordinary order deadline")
	check(game.visitor.character_id == visitor.character_id and game.visitor_cursor == cursor, "Keep customer and queue")
	MarketVisit.buy(game,"wood")
	MarketVisit.buy(game,"iron")
	game.sell(shield(game), true)
	preload("res://tests/helpers/story_start.gd").prepare_license(game)
	game.unlock_expeditions()
	game.unlock_party()
	game.recruit(1)
	check(game.phase == 1 and game.heroes[1].hired, "Ordinary commission, license and recruitment remain available")
	check(game.departure_reason(0, -1, 5, 5, 1, "personal") == "", "Messenger still accessible")

func test_rejections() -> void:
	var game = State.new()
	game.finish_work("workstation", {"id":"armor"})
	game.heroes[1].hired = true
	var id := shield(game)
	game.equip_character("borin", id)
	game.craft(0, 0)
	var before: Dictionary = game.export_data()
	for invalid in [id, game.next_id - 1, game.next_id, -100]:
		var reason := Contract.first_reason(game, invalid)
		check(reason != "" and Contract.deliver_first(game, invalid) == reason, "Reject equipped, wrong or absent item")
	check(game.export_data() == before, "No ownership change on rejection")
	game.unequip_character("borin", "offhand")
	game.work = {"kind":"wait", "remaining":1, "total":1, "data":{}}
	before = game.export_data()
	check(Contract.deliver_first(game, id) == game.blocked_reason() and game.export_data() == before, "Busy workshop blocks shop actions")
	game.continue_work()
	game.phase = 2
	before = game.export_data()
	Contract.deliver_first(game, id)
	check(game.export_data() == before and Contract.scene_text(game) == "", "No first visit during war")

func ready_game(processing: String):
	var game = State.new()
	open_workshop(game)
	game.upgrade()
	preload("res://tests/helpers/story_start.gd").prepare_license(game)
	game.unlock_expeditions()
	MarketVisit.buy(game,"wood")
	MarketVisit.buy(game,"iron")
	Contract.deliver_first(game, shield(game, processing, 1))
	Contract.second_visit(game)
	check(game.phase == 1 and game.crossing.contract.stage == "ready" and Contract.second_pending(game), "Ready with license and an open order")
	return game

func test_return(mask: int, tools: bool, processing: String) -> void:
	var game = ready_game(processing)
	var first_id: int = game.crossing.contract.first_shield.id
	var rescued := []
	for i in Crossing.TRAVELLERS.size():
		if mask & (1 << i): rescued.append(Crossing.TRAVELLERS[i])
	var result := {"result_id":"trip/1/1", "rescued":rescued, "departed":tools or mask != 0, "tools":tools}
	var before: Dictionary = game.export_data()
	Contract.apply_return(game, result)
	check(game.export_data() == before, "No return before departure")
	game.crossing.contract.stage = "away"
	game.crossing.contract.mission = {"id":1,"roster":["borin"]}
	game.next_expedition = 2
	game.applied_results.append(result.result_id)
	if mask == 7:
		Contract.deliver_second(game, shield(game, "standard" if processing == "reinforced" else "reinforced"))
	before = game.export_data()
	Contract.apply_return(game, {"result_id":"trip/1/1", "rescued":["son"], "departed":false, "tools":false})
	Contract.repair(game)
	Contract.give_medicine(game)
	check(game.export_data() == before, "Reject impossible report or early settlement")
	game.expeditions.append({"purpose":State.Recon.RESCUE,"id":1,"roster_ids":["borin"],"returning":true,"return_left":0,"finished":false,"rescue_result":result.duplicate(true)})
	var report := Contract.apply_return(game, result)
	game.expeditions.pop_back()
	var contract: Dictionary = game.crossing.contract
	check(contract.stage == "returned" and contract.result == result, "Store all individual fates, tools and departure")
	result.rescued = []
	result.tools = not tools
	check(contract.result.rescued == rescued and contract.result.tools == tools, "Stable snapshot independent of trip")
	check(game.gold == before.gold and game.medicine == before.medicine and game.iron == before.iron and game.wood == before.wood, "No automatic expense or payout")
	check(game.items.is_empty() and contract.repaired == tools, "No duplicate shields, automatic repair only with tools")
	var scene := Contract.scene_text(game)
	check(scene in report and Contract.repair_text(game) in report, "Shop and return report agree")
	for i in Crossing.TRAVELLERS.size():
		var line: String = ["Сын", "Первый пассажир", "Второй пассажир"][i]
		line += " отплыл." if mask & (1 << i) else " остался на берегу."
		check(line in scene, "Individual fate %d for mask %d" % [i, mask])
	if mask == 7:
		check("щит №%d" % first_id in scene and "качество 2" in scene and not "щит №%d" % contract.second_shield.id in scene, "Son shows the original shield")
		check(("вмятину" in scene) == (processing == "reinforced"), "Dent only on first shield reinforcement")
	elif mask == 0:
		check(("Паром не отчалил" in scene) == not result.departed, "Distinguish departure without passengers from no departure")
		check("Никого" in scene and not "спасибо" in scene.to_lower(), "No false gratitude")
	else:
		check("искать" in scene and "Дай лекарство" in scene, "Continue search and request medicine")
	if mask in [4, 7]:
		game = reload_disk(game)
		check(Contract.scene_text(game) == scene, "Reload the return before fulfilling requests")
	var partial := mask > 0 and mask < 7
	check(Contract.medicine_pending(game) == partial, "Medicine only for partial rescue")
	if partial:
		game.medicine = 0
		before = game.export_data()
		check(Contract.medicine_reason(game) != "", "Explain missing medicine")
		Contract.give_medicine(game)
		check(game.export_data() == before, "Shortage leaves medicine request open")
		game.medicine = 2
		Contract.give_medicine(game)
		check(game.medicine == 1 and game.crossing.contract.medicine_given and not "Дай лекарство" in Contract.scene_text(game), "Fulfill request with one dose")
	check(Contract.repair_pending(game) == not tools, "Only one city order if toolbox missing")
	if not tools:
		game.iron = 1
		game.wood = 1
		before = game.export_data()
		check("дерево" in Contract.repair_reason(game), "Missing repair material")
		Contract.repair(game)
		check(game.export_data() == before, "No partial charge for repair")
		game.wood = 2
		Contract.repair(game)
		check(game.iron == 0 and game.wood == 0 and game.crossing.contract.repaired, "Manual repair consumes exactly two wood and one iron")
	check("почин" in Contract.repair_text(game) and not Contract.repair_pending(game), "Repaired state for map and ledger")
	if mask in [4, 7]:
		game = reload_disk(game)
		check(game.crossing.contract.repaired and game.crossing.contract.medicine_given == partial, "Reload completed requests")
	before = game.export_data()
	Contract.apply_return(game, game.crossing.contract.result)
	Contract.repair(game)
	Contract.give_medicine(game)
	Contract.second_visit(game)
	check(game.export_data() == before, "Repeated visit, return, medicine and repair are inert")
	if mask == 4:
		if not tools:
			MarketVisit.buy(game,"wood")
			MarketVisit.buy(game,"iron")
		var balance: int = game.gold
		Contract.deliver_second(game, shield(game))
		check(game.gold == balance + 60 and game.crossing.contract.stage == "returned", "Second shield payable after return")

func test_invalid_saves() -> void:
	var game = ready_game("reinforced")
	var stock := shield(game)
	var data: Dictionary = game.export_data()
	check(Contract.valid_save(data), "Open second order is valid")
	for field in ["id", "quality", "processing"]:
		var broken: Dictionary = data.duplicate(true)
		broken.crossing.contract.first_shield.erase(field)
		check(not Contract.valid_save(broken), "Reject missing " + field)
	for id in [-1, 0, 0.5, stock, game.next_id, "1"]:
		var broken: Dictionary = data.duplicate(true)
		broken.crossing.contract.first_shield.id = id
		check(not Contract.valid_save(broken), "Reject invalid or owned shield ID")
	var record: Dictionary = data.crossing.contract.first_shield
	record.owner_id = "son"
	check(not Contract.valid_save(data), "Shield record is not a second owner")
	record.erase("owner_id")
	record.processing = "unknown"
	check(not Contract.valid_save(data), "Reject unknown processing")
	data = game.export_data()
	data.crossing.contract.first_shield.quality = data.level
	check(not Contract.valid_save(data), "Reject unavailable quality")
	data = game.export_data()
	data.crossing.contract.stage = "waiting"
	check(not Contract.valid_save(data), "No deposit before second visit")
	data = game.export_data()
	data.crossing.contract.deposit = 19
	check(not Contract.valid_save(data), "Reject altered deposit")
	data = game.export_data()
	data.crossing.contract.second_shield = data.crossing.contract.first_shield.duplicate()
	check(not Contract.valid_save(data), "Reject duplicate delivery")
	data = game.export_data()
	data.characters.borin.personal_inventory.append(data.crossing.contract.first_shield)
	check(not Contract.valid_save(data), "Reject private copy")
	data = game.export_data()
	data.characters.borin.equipment.offhand = data.crossing.contract.first_shield.id
	check(not Contract.valid_save(data), "Reject equipment reference")
	data = game.export_data()
	data.work = {"kind":"sell", "data":{"item":data.crossing.contract.first_shield}}
	check(not Contract.valid_save(data), "Reject simultaneous interrupted sale")
	data = game.export_data()
	data.crossing.contract.stage = "returned"
	data.crossing.contract.result = {"result_id":"trip/1/1", "rescued":[], "departed":true, "tools":true}
	check(not Contract.valid_save(data), "Tools imply completed repair")
	data.crossing.contract.repaired = true
	data.crossing.contract.medicine_given = true
	check(not Contract.valid_save(data), "No medicine when nobody rescued")

func _init() -> void:
	test_visits()
	test_rejections()
	for mask in 8:
		test_return(mask, false, "reinforced")
		test_return(mask, true, "light")
	test_return(7, true, "standard")
	test_invalid_saves()
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("CROSSING CONTRACT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
