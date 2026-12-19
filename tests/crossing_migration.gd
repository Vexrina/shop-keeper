extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const SAVE := "user://crossing_migration_test.json"
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func rejects(game, data: Dictionary, label: String) -> void:
	var before := JSON.stringify(game.export_data())
	check(not game.import_data(JSON.parse_string(JSON.stringify(data))), "Reject " + label)
	check(JSON.stringify(game.export_data()) == before, "Preserve campaign after " + label)

func test_contract() -> void:
	var game = State.new()
	game.finish_work("workstation", {"id":"armor"})
	game.craft(3, 0, "light")
	State.Contract.deliver_first(game, game.next_id - 1)
	State.Contract.second_visit(game)
	game.craft(3, 0)
	var invalid: Dictionary = game.export_data()
	invalid.crossing.contract.deposit += 1
	rejects(game, invalid, "altered deposit")
	invalid = game.export_data()
	invalid.crossing.contract.first_shield.id = game.items.back().id
	rejects(game, invalid, "duplicate shield")
	for count in [-1, 0.1, 1, 2, 4, "3", null]:
		invalid = game.export_data()
		invalid.crossing.intel.people = count
		rejects(game, invalid, "invalid count %s" % str(count))
	for count in [0, 3]:
		game.crossing.intel.people = count
		check(game.import_data(JSON.parse_string(JSON.stringify(game.export_data()))), "Load passenger count %d from JSON" % count)
	invalid = game.export_data()
	invalid.crossing.intel.last_place = "elsewhere"
	rejects(game, invalid, "unknown scout stop")
	invalid = game.export_data()
	invalid.crossing.contract.stage = "away"
	rejects(game, invalid, "missing rescue party")
	invalid = game.export_data()
	invalid.crossing.contract.stage = "returned"
	invalid.crossing.contract.result = {"result_id":"trip/9/1", "rescued":["son"], "tools":false, "departed":true}
	rejects(game, invalid, "unapplied report")

func test_customers_after_reload() -> void:
	var original := State.new()
	original.finish_work("workstation", {"id":"armor"})
	var saved := original.export_data()
	saved.characters.borin.needs.append(3.0)
	var copy := State.new()
	for i in 3:
		check(copy.import_data(JSON.parse_string(JSON.stringify(saved))), "Reload shop with shields")
		saved = copy.export_data()
	for id in original.characters:
		check(copy.character(id).needs == original.character(id).needs, "Stable recipe requests for " + id)
	for i in original.characters.size():
		original.refresh_customer()
		copy.refresh_customer()
		check(original.visitor.character_id == copy.visitor.character_id and original.visitor.kind == copy.visitor.kind, "Same visitor and request after reload")
		original.orders_completed = i
		copy.orders_completed = i
		original.new_orders()
		copy.new_orders()
		check(original.orders == copy.orders, "Same next order after reload")
	saved.characters.oswin.id = "runa"
	rejects(original,saved,"substituted resident")
	saved = original.export_data()
	saved.characters.borin.needs = [0.5]
	rejects(original,saved,"fractional recipe")
	original.craft(3,0)
	for item_id in [-1,0,original.next_id-0.5]:
		saved = original.export_data()
		saved.items.back().id = item_id
		rejects(original,saved,"invalid stock ID %s" % item_id)

func test_interrupted_sale() -> void:
	var game := State.new()
	game.craft(0,0)
	game.craft(1,0)
	var saved := game.export_data()
	var sale := {"item":saved.items.pop_back(),"character_id":"borin","price":50,"rep":1,"name":"Топор"}
	saved.work = {"kind":"sell","remaining":0,"total":1,"data":sale}
	var copy := State.new()
	check(copy.import_data(JSON.parse_string(JSON.stringify(saved))),"Resume sale just before handover")
	var gold: int = copy.gold
	copy.continue_work()
	check(copy.gold == gold+50 and copy.character("borin").personal_inventory.size() == 1,"One sale, one payment")
	check(game.import_data(copy.export_data()),"Can reload completed sale")
	for id in [saved.items[0].id,saved.next_id,-1]:
		var broken := saved.duplicate(true)
		broken.work.data.item.id = id
		rejects(game,broken,"invalid or duplicate item in pending sale")
	saved.work.data.item.type_id = "shield"
	rejects(game,saved,"substituted item in pending sale")

func test_workshop_validation() -> void:
	var game := State.new()
	var saved := game.export_data()
	saved.learned_recipes = []
	rejects(game,saved,"workshop with no available recipe")
	saved = game.export_data()
	saved.orders = [{"kind":0}]
	rejects(game,saved,"incomplete order")
	saved = game.export_data()
	saved.characters.borin.needs = []
	rejects(game,saved,"customer with no recipe needs")
	saved = game.export_data()
	for kind in ["craft","sell","buy","recruit","workstation","supply","quest","siege"]:
		saved.work = {"kind":kind,"total":1,"remaining":0,"data":{}}
		rejects(game,saved,"missing data for interrupted " + kind)
	saved.work = {"kind":"craft","total":3,"remaining":0,"data":{"kind":0,"quality":0,"processing":"light"}}
	rejects(game,saved,"light sword in pending craft")
	saved.work.data.erase("processing")
	check(game.import_data(saved),"Old interrupted craft defaults to standard processing")
	game.continue_work()
	check(game.items.size() == 1 and game.items[0].processing == "standard","Legacy work completes once")

func test_rejected_file() -> void:
	var game := State.new()
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(SAVE)
	check(not game.load_game(SAVE) and game.save_game(SAVE),"First launch can create a save")
	for invalid in ['{"version":99}', '{"version":7}', '{"version":']:
		var file := FileAccess.open(SAVE,FileAccess.WRITE)
		file.store_string(invalid)
		file.close()
		check(not game.load_game(SAVE),"Unsupported or incomplete file rejected")
		check(not game.save_game(SAVE) and FileAccess.get_file_as_string(SAVE) == invalid,
			"Exiting after failed load preserves the original bytes")
		var replacement := State.new()
		check(replacement.save_game(SAVE) and game.load_game(SAVE) and game.save_game(SAVE),
			"Explicit restart and successful reload allow saving again")

func legacy_versions() -> void:
	for version in range(2,7):
		var legacy: Dictionary = State.new().export_data()
		legacy.version = version
		legacy.erase("crossing")
		if version < 6:
			for key in ["battle","known_places","production","applied_results"]: legacy.erase(key)
		if version < 5:
			for person in legacy.characters.values():
				for key in ["class_id","equipment","personal_inventory"]: person.erase(key)
		if version < 4:
			for key in State.WORKSHOP_KEYS: legacy.erase(key)
		if version < 3:
			for key in State.SOCIAL_KEYS: legacy.erase(key)
			for hero in legacy.heroes: hero.erase("character_id")
			for group in legacy.groups: group.erase("member_ids")
		var game = State.new()
		check(game.import_data(JSON.parse_string(JSON.stringify(legacy))),"Read v%d" % version)
		var copy = State.new()
		check(game.save_game(SAVE) and copy.load_game(SAVE), "v%d to current save" % version)
		check(game.crossing == Crossing.initial() and copy.crossing == JSON.parse_string(JSON.stringify(game.crossing)) and copy.applied_results.is_empty(), "No contract on migration")
		check(copy.hours == legacy.hours and copy.gold == legacy.gold and copy.items.is_empty(),"No retroactive charges or rewards")
		check(copy.save_game(SAVE) and game.load_game(SAVE) and game.crossing == copy.crossing,"Second load after v%d" % version)

func _init() -> void:
	legacy_versions()
	test_contract()
	test_customers_after_reload()
	test_interrupted_sale()
	test_workshop_validation()
	test_rejected_file()
	var game = State.new()
	game.craft(0, 0)
	game.sell(game.next_id - 1, true)
	var legacy: Dictionary = game.export_data()
	legacy.version = 6
	legacy.erase("crossing")
	game.crossing.intel.landing = true
	check(game.import_data(legacy), "Read v6")
	check(game.heroes == legacy.heroes, "A customer's purchase stays outside the party before recruitment")
	check(game.crossing == Crossing.initial(), "No previously discovered crossing on v6 migration")
	game.crossing.intel.patrol = true
	check(game.save_game(SAVE), "Write migrated campaign")
	var loaded = State.new()
	check(loaded.load_game(SAVE), "Read migrated campaign")
	check(loaded.crossing.intel.patrol, "Intel survives reload")
	var before := JSON.stringify(loaded.export_data())
	for key in ["crossing", "known_places", "battle", "production", "applied_results"]:
		var broken: Dictionary = loaded.export_data()
		broken.erase(key)
		check(not loaded.import_data(broken), "Reject incomplete save without " + key)
		check(JSON.stringify(loaded.export_data()) == before, "Failure must leave live campaign intact")
	for mask in 8:
		var rescued := []
		for i in Crossing.TRAVELLERS.size():
			if mask & (1 << i): rescued.append(Crossing.TRAVELLERS[i])
		var report := {"result_id":"trip/1/1", "rescued":rescued, "tools":false, "departed":mask != 0}
		check(Crossing.valid_result(report), "Valid rescue subset %d" % mask)
		var expected := "full" if mask == 7 else ("none" if mask == 0 else "partial")
		check(Crossing.outcome(rescued) == expected, "Result for subset %d" % mask)
	for invalid in [["son", "son"], ["unknown"]]:
		check(not Crossing.valid_result({"result_id":"bad","rescued":invalid,"tools":false,"departed":true}), "Reject invalid passenger")
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("CROSSING MIGRATION: %d failures" % failures)
	quit(1 if failures else 0)
