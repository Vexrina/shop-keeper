extends SceneTree
const State = preload("res://scripts/campaign/campaign_state.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
const TEST_SAVE = "user://campaign_progression_test.json"
var checks: int = 0
var failures: int = 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func reload_disk(state):
	check(state.save_game(TEST_SAVE), "Isolated campaign save writes")
	var copy = State.new()
	check(copy.load_game(TEST_SAVE), "Isolated campaign save loads")
	return copy

func resolve_reports(state) -> void:
	for expedition in state.expeditions.duplicate():
		if expedition.event.is_empty(): continue
		var choice: String = "pass"
		match str(expedition.event.kind):
			"battle": choice = "careful"
			"cart": choice = "salvage"
		state.resolve_event(int(expedition.id), choice)

func finish_trips(state) -> void:
	var guard: int = 0
	while (not state.expeditions.is_empty() or not state.work.is_empty()) and guard < 200:
		if state.has_event(): resolve_reports(state)
		elif not state.work.is_empty(): state.continue_work()
		else: state.wait_hours(4)
		guard += 1
	check(guard < 200, "Expeditions and interrupted work finish")

func stock_for(state, kind: int) -> bool:
	var recipe: Dictionary = State.RECIPES[kind]
	for resource in ["iron", "wood"]:
		if not MarketVisit.stock(state,resource,recipe[resource]): return false
	return true

func commission(state) -> bool:
	var kind: int = int(state.orders[0].kind)
	if not stock_for(state, kind): return false
	var before: int = state.orders_completed
	state.craft(kind, 0)
	state.sell(state.next_id - 1, true)
	return state.orders_completed == before + 1

func earn(state, fame: int, cash: int = 0) -> void:
	var guard: int = 0
	while (state.reputation < fame or state.gold < cash) and guard < 80:
		if not commission(state): break
		guard += 1
	check(state.reputation >= fame and state.gold >= cash, "Achievable commissions finance progression without resource grants")

func test_campaign(legacy_version: int = 0) -> void:
	# No assignments to economic/progression fields in this end-to-end path.
	var state = State.new()
	if legacy_version > 0:
		var legacy: Dictionary = preload("res://tests/helpers/equipped_workshop.gd").new().export_data()
		legacy.version = legacy_version
		for person in legacy.characters.values():
			for key in ["class_id","equipment","personal_inventory"]: person.erase(key)
		if legacy_version == 2:
			for key in State.SOCIAL_KEYS + State.WORKSHOP_KEYS: legacy.erase(key)
		var imported = State.new()
		check(imported.import_data(JSON.parse_string(JSON.stringify(legacy))), "Legacy starting campaign imports before unassisted playthrough")
		state = imported
	preload("res://tests/helpers/story_start.gd").prepare_armor(state)
	check(state.orders_completed == 3,"Three opening commissions")
	check(state.workstation_reason("armor") == "", "Three starting commissions meet armor prerequisites")
	state.unlock_workstation("armor")
	state = reload_disk(state)
	check(state.workstations.armor and state.recipe_available(3), "Armor survives first milestone reload")
	check(int(state.orders[0].kind) == 3 and commission(state), "First shield commission is achievable")
	preload("res://tests/helpers/story_start.gd").prepare_license(state)
	state.unlock_expeditions()
	check(state.phase == 1, "Workshop progression still finances guild license")
	state.depart(0, 0)
	check(state.expeditions.size() == 1, "Ready group departs before personal party unlock")
	state = reload_disk(state)
	finish_trips(state)
	check(state.completed == 1 and state.groups[0].trust == 1, "Group returns and retains its separate trust")
	earn(state, 12, 240)
	state.unlock_party()
	for i in 3:
		if state.gold < int(state.heroes[i].cost): earn(state, 12, int(state.heroes[i].cost) + 40)
		state.recruit(i)
		check(stock_for(state, 0), "Trade finances party equipment materials")
		state.craft(0, 0)
		state.equip(i, state.next_id - 1)
	check(state.alive_party().size() == 3, "Trade finances three equipped permanent heroes")
	MarketVisit.stock(state,"food",5)
	MarketVisit.stock(state,"water",5)
	MarketVisit.stock(state,"medicine",1)
	state.depart(0, -1, 5, 5, 1, "personal")
	finish_trips(state)
	check(state.personal_done and state.completed >= 2, "Personal mission remains completable after workshop expansion")
	earn(state, 12)
	preload("res://tests/helpers/story_routes.gd").finish_journeys(state)
	state.start_war()
	state = reload_disk(state)
	check(state.phase == 2 and state.personal_done, "War milestone reload retains peaceful progression")
	var guard: int = 0
	while state.phase == 2 and guard < 10:
		state.wait_hours(24)
		guard += 1
	check(state.phase == 3, "Calendar reaches siege")
	for i in 3: state.siege_action("evacuate")
	state.escape("river")
	state = reload_disk(state)
	check(state.phase == 4 and state.ending.saved >= 71 and state.ending.mayor, "Expanded economy reaches a saved campaign ending")
	print("CAMPAIGN ECONOMY: ending day %d, gold %d, orders %d, craft %d, trade %d" % [int(state.hours / 24) + 1, state.gold, state.orders_completed, state.craft_reputation, state.trade_reputation])

func interruption_fixture():
	# Grants are confined to isolated interruption/migration fixtures.
	var state = preload("res://tests/helpers/equipped_workshop.gd").new()
	state.phase = 1
	state.gold = 500
	state.reputation = 8
	state.craft_reputation = 3
	state.orders_completed = 3
	state.character("borin").relationship = 2
	state.groups[0].trust = 6
	state.depart(0, 0)
	return state

func test_interruptions() -> void:
	var state = interruption_fixture()
	state.expeditions[0].next_event = 4
	var gold: int = state.gold
	state.unlock_workstation("armor")
	check(state.has_event() and int(state.work.remaining) == 0 and not state.workstations.armor, "Report on station's last hour defers completion")
	check(state.gold == gold - 90, "Interrupted station pays construction cost once")
	state = reload_disk(state)
	resolve_reports(state)
	state.continue_work()
	var after: int = state.gold
	check(state.workstations.armor and state.learned_recipes.count("shield") == 1, "Resumed station learns recipe exactly once")
	state.continue_work()
	check(state.gold == after and state.learned_recipes.count("shield") == 1, "Repeated continue cannot charge or unlock twice")
	state.expeditions[0].next_event = 3
	var iron: int = state.iron
	var count: int = state.items.size()
	state.craft(0, 0, "reinforced")
	check(state.has_event() and int(state.work.remaining) == 0 and state.items.size() == count, "Report on reinforced craft's last hour defers item")
	check(state.iron == iron - 4, "Reinforced craft reserves exactly four iron")
	state = reload_disk(state)
	resolve_reports(state)
	state.continue_work()
	var item: Dictionary = state.item_by_id(state.next_id - 1)
	check(state.items.size() == count + 1 and item.processing == "reinforced" and int(item.power) == int(State.RECIPES[0].power) + 2, "Reloaded craft produces one item with one processing effect")
	state.continue_work()
	state = reload_disk(state)
	check(state.items.size() == count + 1 and state.iron == iron - 4, "Reload and repeated continue neither repay materials nor duplicate item")

func test_legacy() -> void:
	var state = interruption_fixture()
	state.party_unlocked = true
	state.heroes[0].hired = true
	state.heroes[1].hired = true
	state.heroes[1].alive = false
	state.groups[0].members = 2
	state.groups[0].trust = 5
	# Active group is deliberately kept, but postpone its event while making equipment.
	state.expeditions[0].next_event = 100
	state.craft(0, 0)
	state.equip(0, state.next_id - 1)
	var legacy: Dictionary = state.export_data()
	legacy.version = 2
	legacy.level = 3
	for key in State.SOCIAL_KEYS + State.WORKSHOP_KEYS: legacy.erase(key)
	for hero in legacy.heroes: hero.erase("character_id")
	for group in legacy.groups: group.erase("member_ids")
	for item in legacy.items:
		item.erase("recipe_id")
		item.erase("processing")
	var copy = State.new()
	check(copy.import_data(JSON.parse_string(JSON.stringify(legacy))), "Actual v2-shaped fixture imports without new nested fields")
	check(copy.heroes[0].item == state.heroes[0].item and copy.items.size() == 1 and copy.items[0].recipe_id == "sword", "Legacy equipment ownership and recipe survive migration")
	check(copy.expeditions.size() == 1 and copy.groups[0].members == 2 and copy.groups[0].trust == 5, "Legacy active group, casualties and trust survive")
	check(not copy.heroes[1].alive and not copy.character_available("borin") and not copy.character_available("lina"), "Legacy casualties and deployed participants cannot visit")
	check(copy.level == 3 and copy.recipe_available(3) and copy.characters.size() == State.Characters.create().size(), "Legacy quality access survives without duplicate people")
	copy = reload_disk(copy)
	check(copy.expeditions.size() == 1 and copy.items.size() == 1 and copy.groups[0].trust == 5, "Migrated campaign survives disk reload")

func run() -> void:
	test_campaign()
	test_campaign(2)
	test_campaign(4)
	test_interruptions()
	test_legacy()
	if FileAccess.file_exists(TEST_SAVE): DirAccess.remove_absolute(TEST_SAVE)
	print("CAMPAIGN PROGRESSION: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
