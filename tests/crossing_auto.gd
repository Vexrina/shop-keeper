extends SceneTree

const Auto = preload("res://scripts/battle/crossing_auto.gd")
const State = preload("res://scripts/campaign/campaign_state.gd")
const Captains = preload("res://scripts/crossing/crossing_captains.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const Field = preload("res://scripts/battle/crossing_battle.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const SAVE := "user://crossing_auto_approach.json"
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func fixture(group := 0, entry := "pier", patrol := false, retreat := "careful", trust := 5, road := "ridge_cut") -> Dictionary:
	var game = State.new()
	game.crossing.contract.stage = "ready"
	game.crossing.intel.landing = entry == "landing"
	game.crossing.intel.patrol = patrol
	game.groups[group].trust = trust
	var order := Captains.order(game, group, Region.RESCUE, road, 3, 3, retreat)
	var elapsed: int = Region.itinerary(road).outbound_hours
	var supply := 3 - Region.supply_checks(elapsed)
	check(not order.is_empty(), "Captain issues order")
	var trip := {"id":game.next_expedition, "group":group, "step":1, "order":order,
		"purpose":Region.RESCUE, "road_id":road, "entry":entry, "intel":game.crossing.intel.duplicate(true),
		"elapsed":elapsed, "food":supply, "water":supply, "hunger":0, "thirst":0, "medicine":1, "roster_ids":game.groups[group].member_ids}
	trip.event = Region.event(trip, 0)
	return {"board":game.battle_board(trip), "trip":trip, "game":game}

func run_case(data: Dictionary) -> Dictionary:
	var board: Dictionary = data.board
	var manual := board.duplicate(true)
	var before: Dictionary = data.trip.duplicate(true)
	var campaign: Dictionary = data.game.export_data()
	var result := Auto.resolve(board, data.trip)
	check(not result.is_empty() and result == Tactical.result(board), "Complete result from shared rules")
	check(Crossing.valid_result(result.rescue_result), "Crossing accepts the result")
	check(result.hours == 1 and board.round <= Auto.ROUND_LIMIT, "Bounded tactical rounds in one campaign hour")
	var final := board.duplicate(true)
	var message := Auto.report(board, data.trip)
	check(not message.is_empty() and board == final, "Read-only report")
	check(data.trip == before and data.game.export_data() == campaign, "No campaign, RNG, expenses or clock changes")
	for command in board.commands:
		var option := Tactical.preview(manual, command[0], command[1])
		check(not option.is_empty() and option in Tactical.actions(manual), "Legal manual command " + str(command))
		check(Tactical.act(manual, command[0], command[1]), "Replayed " + str(command))
	check(manual == board and Tactical.result(manual) == result, "Same positions, losses, cargo, expenses and fates")
	return result

func test_groups() -> void:
	var own := fixture()
	own.trip.group = -1
	own.trip.order = Captains.order(own.game, -1, Region.RESCUE, "ridge_cut", 3, 3)
	own.trip.roster_ids = ["borin"]
	own.board = own.game.battle_board(own.trip)
	check(own.trip.order.mode == "manual" and Auto.resolve(own.board, own.trip).is_empty() and own.board.commands.is_empty(),
		"The player's own party always waits for input")
	for group in 2:
		var direct := fixture(group, "pier", false, "careful", 6)
		var original: Dictionary = direct.board.duplicate(true)
		check(direct.trip.order.mode == "manual" and Auto.resolve(direct.board, direct.trip).is_empty() and direct.board == original,
			"Trust six leaves the board to the player")
		for entry in ["pier", "landing"]:
			for patrol in [false, true]:
				var data := fixture(group, entry, patrol)
				check(data.trip.order.mode == "auto" and data.trip.order.captain_id == data.board.units.front().id, "Captain at five")
				var copy: Dictionary = data.board.duplicate(true)
				var result := run_case(data)
				check(Auto.resolve(copy, data.trip) == result and copy.commands == data.board.commands,
					"Same order and field yield identical commands")
				check(Auto.report(copy, data.trip) == Auto.report(data.board, data.trip), "Repeatable captain report")
				var rescue: Dictionary = result.rescue_result
				check(rescue.departed and not rescue.rescued.is_empty(), "Starting kit can evacuate people")
				if entry == "landing" and patrol and group == 0:
					check(rescue.rescued == Crossing.TRAVELLERS and rescue.tools, "Prepared Grey Cloaks rescue everyone and the tools")
				print(data.trip.order.captain_id, " ", entry, " patrol=", patrol, " rounds=", copy.round,
					" rescued=", rescue.rescued, " tools=", rescue.tools)

func test_preparation() -> void:
	var known := fixture(0, "landing", true)
	var blind := fixture(0, "landing")
	run_case(known)
	run_case(blind)
	var take := ["take_tools", Field.TOOLS]
	var pickup: int = known.board.commands.find(take)
	check(pickup >= 0 and take not in blind.board.commands.slice(0, pickup + 1),
		"Send the porter early only when patrol positions are known")
	check(known.board.commands != blind.board.commands, "Scouting changes orders")
	for key in ["food", "water", "hunger", "thirst"]:
		var short := fixture(0, "landing", true, "careful", 5, "river_track")
		short.trip[key] = 0 if key in ["food", "water"] else 1
		var result := run_case(short)
		check(take not in short.board.commands and result.rescue_result.departed, "People take priority over tools with scarce " + key)
		check("припасов" in Auto.report(short.board, short.trip), "Shortage in captain report")
	for hp in [2, 4]:
		for medicine in [0, 1]:
			var wounded := fixture(0, "landing", true)
			wounded.trip.medicine = medicine
			wounded.board.units[2].hp = hp
			run_case(wounded)
			check((take in wounded.board.commands) == (hp == 4 and medicine == 1), "Only spare a fit porter with medical support")

func with_shield(processing: String) -> Dictionary:
	var data := fixture(1)
	var guard: Dictionary = data.game.character("daren")
	guard.personal_inventory.append({"id":11, "owner_id":guard.id, "slot":"offhand", "type_id":"shield", "processing":processing})
	guard.equipment.offhand = 11
	data.board = data.game.battle_board(data.trip)
	return data

func test_equipment() -> void:
	var standard := with_shield("standard")
	var fast := with_shield("light")
	run_case(standard)
	var result := run_case(fast)
	check(fast.board.commands.front() != standard.board.commands.front(), "Light equipment changes the approach")
	check(result.rescue_result.shield_events.any(func(event): return event.kind == "light"), "Light shield bonus used")
	var guard := with_shield("reinforced")
	guard.board.units[0].cell = 29
	guard.board.units[-1].cell = 21
	result = run_case(guard)
	check(guard.board.commands.front() == ["cover", 30], "Protect son against imminent attack")
	check(result.rescue_result.shield_events.any(func(event): return event.kind == "cover" and event.target_id == "son"),
		"Guard took the hit")

func lone_fighter(order: String) -> Dictionary:
	var data := fixture(0, "pier", false, order)
	var board: Dictionary = data.board
	board.units = [board.units.front(), board.units[-2], board.units[-1]]
	board.units[0].cell = Field.ROPE
	board.units[0].hp = 4
	board.units[1].cell = 23
	board.units[1].hp = board.units[0].damage + 1
	board.units[2].hp = 0
	board.ap = 1
	return data

func test_retreat() -> void:
	for order in ["careful", "hold"]:
		var data := lone_fighter(order)
		var result := run_case(data)
		check(result.health.runa == 2 and result.rescue_result.departed == (order == "hold"), "Half health obeys " + order)
		var loss := fixture(0, "pier", false, order)
		loss.board.units[0].cell = Field.ROPE
		loss.board.units[1].hp = 0
		loss.board.travellers.passenger_b.cell = Field.FERRY
		var partial := run_case(loss)
		check(partial.losses == ["oswin"] and partial.rescue_result.departed, "Loss and boarding recorded")
		check((partial.rescue_result.rescued == ["passenger_b"]) == (order == "careful"), "First loss obeys " + order)
		if order == "careful": check("Беречь людей" in Auto.report(loss.board, loss.trip), "Early sailing reason")
	var last := lone_fighter("hold")
	last.board.units[0].hp = 1
	last.board.travellers.son.cell = Field.FERRY
	last.board.tools_carrier = "runa"
	var defeat := run_case(last)
	check(defeat.outcome == "defeat" and not defeat.rescue_result.departed, "Last fighter falls before departure")
	check(defeat.rescue_result.rescued.is_empty() and not defeat.rescue_result.tools, "Nothing delivered without sailing")

func test_boarding() -> void:
	for mask in 8:
		var data := fixture()
		data.board.units[0].cell = Field.ROPE
		var expected := []
		for i in Crossing.TRAVELLERS.size():
			var id: String = Crossing.TRAVELLERS[i]
			if mask & (4 >> i):
				data.board.travellers[id].cell = Field.FERRY
				expected.append(id)
			else:
				data.board.travellers[id].hp = 0
		var result := run_case(data)
		check(result.rescue_result.rescued == expected and (result.outcome == "victory") == (mask == 7), "Fates " + str(mask))
		var text := State.Contract.fates_text(result.rescue_result)
		for id in Crossing.TRAVELLERS:
			check(State.Contract.NAMES[id] + (" отплыл." if id in expected else " остался на берегу.") in text, "Individual fate " + id)

func test_blocked() -> void:
	var clear := fixture()
	clear.board.units[0].cell = Field.ROPE
	clear.board.units[1].cell = Field.GANGWAY - 1
	clear.board.units[-1].hp = 0
	clear.board.units[-2].hp = 0
	clear.board.tools_carrier = "runa"
	var sailed := run_case(clear)
	check(sailed.rescue_result.rescued == Crossing.TRAVELLERS and sailed.rescue_result.tools,
		"Clear the gangway when an ally is already at the rope")
	for boarded in [false, true]:
		var data := lone_fighter("hold")
		data.board.units[0].hp = 1
		data.board.units[1].cell = Field.GANGWAY
		data.board.units[1].goal = Field.GANGWAY
		if boarded: data.board.travellers.passenger_a.cell = Field.FERRY
		var result := run_case(data)
		check(result.rescue_result.departed == boarded and result.rescue_result.rescued == (["passenger_a"] if boarded else []),
			"Sail if anyone reached the ferry, otherwise withdraw")
		check("перекрыт" in Auto.report(data.board, data.trip), "Blocked path in captain report")

func test_saved_approach() -> void:
	var game = State.new()
	preload("res://tests/helpers/story_start.gd").prepare_armor(game)
	game.unlock_workstation("armor")
	preload("res://tests/helpers/story_start.gd").prepare_license(game)
	game.unlock_expeditions()
	game.craft(3, 0)
	State.Contract.deliver_first(game, game.next_id - 1)
	State.Contract.second_visit(game)
	State.Recon.hire_guide(game)
	game.depart(0, 0, 1, 1, 0, Region.SCOUT, "ridge_cut", [], "patrol")
	game.wait_hours(5)
	check(game.crossing.intel.patrol and game.crossing.intel.landing, "Guide and patrol report earned from a new game")
	for road in Region.ROAD_IDS:
		var plan := Region.itinerary(road,game.hours,Region.RESCUE)
		for amount in [plan.provisions,plan.provisions-1]:
			var branch := State.new()
			check(branch.import_data(game.export_data()),"Branch from prepared campaign")
			branch.depart(0,0,amount,amount,0,Region.RESCUE,road,[],"","landing")
			branch.wait_hours(plan.total_hours-1)
			var supplied: bool = amount == plan.provisions
			check(branch.crossing.contract.stage == "returned" and branch.crossing.contract.result.tools == supplied,
				"%s with %d portions follows the map estimate" % [road,amount])
			var shortage := branch.trip_reports.any(func(line): return "нехватки припасов" in line)
			check(shortage != supplied, "Report matches the captain's provisioning decision")
	game.depart(0, 0, 3, 3, 1, Region.RESCUE, "ridge_cut", [], "", "landing")
	game.wait_hours(2)
	var restored = State.new()
	var loaded: bool = game.save_game(SAVE) and restored.load_game(SAVE)
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	check(loaded and restored.expeditions.size() == 1, "Reload one hour before reaching the ferry")
	if not loaded or restored.expeditions.is_empty(): return
	var reports := []
	for state in [game, restored]:
		var trip: Dictionary = state.expeditions.front().duplicate(true)
		check(trip.order.mode == "auto" and trip.step == 1 and trip.next_event == 1, "Auto mode retained")
		trip.event = Region.event(trip, 0)
		var board: Dictionary = state.battle_board(trip)
		var result := run_case({"board":board, "trip":trip, "game":state})
		check(result.rescue_result.rescued == Crossing.TRAVELLERS and result.rescue_result.tools, "Full rescue using hired equipment")
		check(state.battle.is_empty() and state.can_act(), "Resolving a snapshot leaves the workshop available")
		reports.append([board.commands, result, Auto.report(board, trip)])
	check(reports.front() == reports.back(), "Reload preserves the entire report")

func _init() -> void:
	test_groups()
	test_preparation()
	test_equipment()
	test_retreat()
	test_boarding()
	test_blocked()
	test_saved_approach()
	print("CROSSING AUTO: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
