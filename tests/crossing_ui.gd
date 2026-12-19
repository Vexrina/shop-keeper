extends SceneTree

const Craft = preload("res://tests/craft_methods.gd")

const State = preload("res://scripts/campaign/campaign_state.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
const Recon = State.Recon
const Contract = State.Contract
const Tactical = State.Tactical
const MapView = preload("res://scripts/expeditions/region_map_view.gd")
const SAVE := "user://crossing_ui_test.json"
var ui
var game
var checks := 0
var failures := 0
var captures := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, words: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(words)

func show_game(state) -> void:
	if ui: ui.free()
	game = state
	ui = load("res://scenes/main.tscn").instantiate()
	ui.game = game
	ui.save_enabled = false
	root.add_child(ui)

func reload_game() -> void:
	var restored = State.new()
	check(game.save_game(SAVE) and restored.load_game(SAVE),"Save and reload " + game.crossing.contract.stage)
	show_game(restored)

func find_button(prefix: String) -> Button:
	var match_button: Button
	for control in ui.find_children("*","Button",true,false):
		if control.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE: continue
		if control.is_visible_in_tree() and control.text.begins_with(prefix):
			if not control.disabled: return control
			match_button = control
	return match_button

func words() -> String:
	var lines := PackedStringArray()
	for label in ui.find_children("*","Label",true,false):
		if label.is_visible_in_tree(): lines.append(label.text)
	return "\n".join(lines)

func visible_hints() -> String:
	var hints := PackedStringArray()
	for node in ui.find_children("*","Control",true,false):
		if node.is_visible_in_tree() and node.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			hints.append(node.tooltip_text)
	return "\n".join(hints)

func check_outcome(result: Dictionary) -> void:
	var atlas = ui.find_child("ExpeditionMap",true,false)
	check(atlas != null and not atlas.archive.visible,"Report starts with map, detailed records closed")
	if atlas == null: return
	check(atlas.region.size.x >= 650 and atlas.region.size.y >= 300,"Regional map dominates outcome")
	for id in State.Crossing.TRAVELLERS:
		var row = atlas.summary.get_node_or_null(id)
		var status := "На пароме" if id in result.rescued else "На берегу"
		check(row != null and row.is_visible_in_tree() and row.get_child(1).text == Contract.NAMES[id] and row.get_child(2).text == status,"Individual outcome " + id)
	check(Contract.orders_text(game) not in words(),"Transactions stay in the archive")

func click(prefix: String) -> void:
	for i in 2: await process_frame
	var control := find_button(prefix)
	check(control != null and not control.disabled,"Available button " + prefix)
	if control == null or control.disabled: return
	var parent := control.get_parent()
	while parent:
		if parent is ScrollContainer: parent.ensure_control_visible(control)
		parent = parent.get_parent()
	await process_frame
	control = find_button(prefix)
	if not control or control.disabled:
		check(false,"Button changed during scrolling " + prefix)
		return
	var rect := control.get_global_rect()
	check(Rect2(Vector2.ZERO,Vector2(1280,720)).encloses(rect),"Reachable " + prefix + " " + str(rect))
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = rect.get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)
		await process_frame

func capture(filename: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for frame in 4: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == Vector2i(1280,720),"Viewport size " + str(image.get_size()))
	check(image.save_png(captures.path_join(filename + ".png")) == OK,"Captured " + filename)

func stock(iron: int, wood: int) -> void:
	MarketVisit.stock(game,"iron",iron)
	MarketVisit.stock(game,"wood",wood)
	check(game.iron >= iron and game.wood >= wood,"Supplies bought with earned gold")

func check_dialogue(who: String) -> void:
	var dialogue = ui.get_node_or_null("CounterDialogue")
	check(dialogue != null and dialogue.speaker.text == who,"Active speaker is visible")
	if not dialogue: return
	check(dialogue.subtitle.text == Contract.speech(game) and Contract.orders_text(game) not in words(),"Only spoken text and choices, no ledger")
	check(dialogue.subtitle.global_position.y >= 580 and dialogue.subtitle.get_line_count() <= 2,"Short subtitles at bottom")
	for button in dialogue.find_children("*","Button",true,false):
		var rect: Rect2 = button.get_global_rect()
		check(rect.position.x >= 760 and rect.end.x <= 1280 and rect.end.y < dialogue.subtitle.global_position.y,"Response to the right of the scene " + button.text)

func select_shield() -> void:
	show_game(State.new())
	game.finish_work("workstation",{"id":"armor"})
	for variant in ["standard","light","reinforced"]: game.craft(3,0,variant)
	var chosen: int = game.next_id - 2
	var before: Dictionary = game.export_data()
	ui.trigger("crossing")
	await click("‹")
	check(find_button("Передать щит №%d" % (chosen+1)) != null,"Wrap to the last shield")
	await click("›")
	await click("›")
	check_dialogue("Перевозчица")
	check("Лёгкий" in words() and before == game.export_data(),"Cycling shields changes only preview")
	await click("Передать щит №%d" % chosen)
	check(game.crossing.contract.first_shield.get("id") == chosen and game.available_items().size() == 2,"Only the selected shield leaves the shelf")

func opening() -> void:
	if DisplayServer.get_name() != "headless":
		for i in 12: await process_frame
	show_game(State.new())
	preload("res://tests/helpers/story_start.gd").house(game)
	ui.trigger("customer")
	check(not find_button("Люди у переправы"),"First visit waits for shield recipe")
	for i in 3:
		if i == 1:
			preload("res://tests/helpers/story_start.gd").install(game,"bellows")
			game.upgrade()
		game.craft(game.orders[0].kind,1 if i == 1 else 0)
		ui.trigger("orders")
		await click("Передать ")
	ui.trigger("upgrade")
	await click("Установить бронный верстак")
	check(game.recipe_available(3) and game.orders_completed == 3,"Ordinary orders unlocked the station")
	stock(6,5)
	reload_game()
	ui.trigger("customer")
	check(ui.world_view.get_camera_3d() == ui.world_view.studio_camera,"Counter camera is active")
	await capture("01_counter")
	await click("Люди у переправы")
	check(ui.world_view.room.has_node("CrossingVisit/Ferrywoman") and not ui.world_view.resident.visible,"Ferrywoman at the 3D counter")
	check(Contract.first_reason(game,-1) in words(),"No free shield explained")
	check_dialogue("Перевозчица")
	game.craft(3,0,"reinforced")
	var id: int = game.next_id - 1
	var due: int = game.orders[0].due
	var cash: int = game.gold
	ui.trigger("orders")
	check(find_button("Передать Щит") != null,"Ordinary shield order still offered")
	await click("Люди у переправы")
	check_dialogue("Перевозчица")
	await capture("02_shield")
	await click("Передать щит №%d" % id)
	check(not ui.world_view.room.has_node("CrossingVisit") and ui.world_view.resident.visible,"Regular customer returns after order")
	check(game.crossing.contract.first_shield.get("id") == id and game.gold == cash + Contract.FIRST_PRICE,"Exact shield issued")
	check(find_button("Передать щит") == null and game.orders[0].due == due,"First delivery consumed once, deadline unchanged")
	reload_game()
	ui.toggle_overview()
	await click("Люди у переправы")
	await capture("02_advance")
	await click("Принять поручение")
	check(Contract.second_pending(game) and game.gold == cash + Contract.FIRST_PRICE + Contract.DEPOSIT,"Advance once on the second visit")
	check("не вернулся" in words() and "к оплате 60" in words() and find_button("Принять поручение") == null,"Second visit receipt")
	await click("Разведка и спасение")
	check("лицензия" in words() and find_button("Отправить разведку").disabled,"No departure before the licence")
	ui.trigger("armor_bench")
	ui.bench.select_processing(2)
	var cost: Vector2i = ui.bench.preview().cost
	var before := Vector2i(game.iron,game.wood)
	Craft.assemble(ui.bench)
	ui.bench.hammer(ui.bench.hit_position(0))
	ui.navigate_room("workshop")
	reload_game()
	ui.trigger("armor_bench")
	check(ui.bench.processing == "light" and ui.bench.hits[0] == 1,"Armour station keeps draft after reload")
	for i in [1,2]: ui.bench.hammer(ui.bench.hit_position(i))
	Craft.finish_work(ui.bench)
	ui.bench.take_item()
	check(before - Vector2i(game.iron,game.wood) == cost,"Light shield charged as shown")
	ui.navigate_room("workshop")
	ui.trigger("customer")
	await click("Люди у переправы")
	await click("Передать щит №")
	check(not Contract.second_pending(game) and game.gold == cash + Contract.FIRST_PRICE + Contract.SECOND_PRICE,"Remaining balance, no double advance")
	await click("К обычным заказам")
	check(game.orders[0].due == due and game.orders[0].name in words(),"Ordinary order retained")
	for i in 5:
		stock(3,3)
		game.craft(game.orders[0].kind,0)
		game.sell(game.next_id - 1,true)
	preload("res://tests/helpers/story_start.gd").prepare_license(game)
	ui.trigger("journal")
	await click("Получить лицензию")
	await click("Открыть свой отряд")
	for i in 3: game.recruit(i)
	stock(5,4)
	check(game.alive_party().size() == 3 and game.phase == 1,"Own team recruited without grants")
	ui.trigger("map")
	var goals: Array = ui.find_children("*","OptionButton",true,false)
	check(goals.size() >= 2 and goals[1].get_item_text(1).contains("Спасти гонца"),"Messenger contract remains accessible")

func map_plan() -> void:
	ui.trigger("map")
	await click("Разведка и спасение")
	check(ui.modal == "crossing_map","Planner opens from the map")

func scouting() -> void:
	game.groups[0].trust = 5
	game.crossing.captains.clear()
	await map_plan()
	check(game.crossing.captains.size() == 2 and game.crossing.captains.runa.trust == 5,"Met both captains on opening")
	await click("Сколько людей")
	check("Возврат · день" in words() and Recon.summary("river_track",game.hours,"people") in visible_hints(),"Different question changes preview")
	await click("Где удобно")
	await capture("03_scout")
	var before: Dictionary = game.export_data()
	await click("Спасение")
	check(find_button("Нижний настил") == null and "Дозор не изучен" in words(),"Only pier before scouting")
	await capture("03_no_intel")
	await click("Серые плащи")
	await click("Удерживать проход")
	var inputs: Array = ui.find_children("*","SpinBox",true,false)
	inputs[0].value = 32
	check(find_button("Начать спасение").disabled and "превышает" in words(),"Overweight crew cannot leave")
	inputs[0].value = 3
	check("Автобой" in words() and "Доверие 5" in words() and "25%" in words(),"Low trust command and retreat visible")
	check(find_button("Начать спасение · 25") != null and before == game.export_data(),"Preview shows fee and has no side effects")
	await capture("04_captain")
	game.groups[0].trust = 0
	reload_game()
	await map_plan()
	await click("Серые плащи")
	await click("Тропа по гряде")
	check("Доверие 5" in words() and "золота" in words(),"Personal trust survives group change")
	var cash: int = game.gold
	var food: int = game.food
	var path := State.Region.itinerary("ridge_cut",game.hours)
	check("Возврат · день" in words() and Recon.summary("ridge_cut",game.hours,"patrol") in visible_hints(),"Quoted itinerary and return time")
	await click("Отправить разведку")
	check(game.gold == cash - game.groups[0].fee and game.food == food - 3 and not game.crossing.intel.patrol,"Fee and supplies charged before report")
	if game.expeditions.is_empty(): return
	check(game.expeditions[0].roster_ids == game.groups[0].member_ids,"Whole hired group")
	for i in 3: await click("Ждать до ближайшего")
	check(game.hours == path.return_at and game.crossing.intel.patrol and game.crossing.captains.runa.trust == 6,"Report on time, earned trust")
	await map_plan()
	await click("Серые плащи")
	check("Доверие 6" in words() and "Ручной бой" in words() and "+1 за обещанные" in visible_hints(),"Manual command and reason at threshold")
	await click("Свой отряд")
	await click("+ Мира")
	await click("Отправить разведку")
	await map_plan()
	check(find_button("+ Мира").disabled and "Мира уже в походе" in words(),"Scout unavailable")
	await click("+ Борин")
	await click("Спасение")
	check(not find_button("Начать спасение").disabled,"Free fighter can leave while scouting")
	await click("К перевозчице")
	await click("Карта и донесения")
	await click("Ждать до ближайшего")
	await click("Отозвать отряд")
	await click("Ждать до ближайшего")
	reload_game()
	await map_plan()
	await click("Спасение")
	check("Лесозаготовка" in words() and game.crossing.intel.last_place == "woodlot","Early scout reports last waypoint")
	check("F2" in words() and "D2" in words() and find_button("Нижний настил") != null,"Real patrol and landing coexist")
	await capture("05_intel")
	game.character("runa").alive = false
	game.sync_character_lives()
	await map_plan()
	await click("Серые плащи")
	check(game.crossing.captains.has("oswin") and "Командует" in words() and "Доверие 0" in words(),"Replacement gets own trust")

func board():
	for child in ui.get_children():
		if child.has_signal("finished") and child.has_signal("save_requested"): return child
	return null

func act(action: String, cell := -1) -> void:
	var count: int = game.battle.commands.size()
	board().play(action,cell)
	check(game.battle.commands.size() == count + 1,"%s %d" % [action,cell])

func end_round() -> void:
	var current: int = game.battle.round
	for i in 3:
		if current != game.battle.round: break
		act("wait")

func sail(early: bool) -> void:
	for cell in [41,32,23,50]: act("move",cell)
	act("take_tools",51)
	end_round()
	act("attack",14)
	act("move",14)
	for i in 4: end_round()
	act("move",15)
	act("move",24)
	if not early:
		act("wait")
		act("move",41)
		act("move",32)
		end_round()
		act("move",23)
		act("wait")
		act("move",33)
		end_round()
	check(Tactical.CrossingBattle.tools_ready(game.battle) == (not early),"Carrier beside the rope for tool delivery")
	check(Tactical.CrossingBattle.aboard(game.battle).size() == (1 if early else 3),"People on the ferry")

func rescue(early: bool) -> void:
	game.craft(3,0,"reinforced")
	var id: int = game.next_id - 1
	ui.trigger("inventory")
	await click("Щит")
	await click("Предложить покупателю")
	var cash: int = game.gold
	await map_plan()
	await click("Спасение")
	await click("Нанять проводника")
	check(game.gold == cash - Recon.GUIDE_FEE and game.crossing.intel.guide,"Guide unlocks one entry")
	await click("Нижний настил")
	await click("Тропа по гряде")
	for hero in ["Борин","Мира"]: await click("+ " + hero)
	await click("1 · Борин")
	for id_name in ["borin","elian"]: await click("+ " + game.character(id_name).name)
	var forecast: int = game.hours + 7
	check("Возврат · день %d, %02d:00" % [int(forecast / 24)+1,forecast % 24] in words(),"Shown return includes ferry battle")
	await click("Начать спасение")
	if game.expeditions.is_empty(): return
	var trip: Dictionary = game.expeditions[0]
	check(trip.entry == "landing" and trip.roster_ids == ["mira","borin","elian"] and trip.order.mode == "manual","Entry and member order retained")
	await click("Ждать до ближайшего")
	await click("Ждать до ближайшего")
	check(game.has_event() and not find_button("Осторожный бой") and find_button("Вернуться без боя"),"Dedicated encounter, no generic combat")
	await capture("06_event")
	await click("Выйти к парому")
	if game.battle.is_empty(): return
	reload_game()
	check(board() != null and ui.modal == "battle" and not ui.world_view.walk_active,"Battle opens on load")
	if not board(): return
	var hour: int = game.hours
	sail(early)
	check(game.hours == hour,"Battle froze the campaign clock")
	await capture("06_boarding" if early else "06_aboard")
	await click("Отчалить")
	if early:
		check("Останутся на берегу" in words(),"Early departure warning")
		await capture("06_warning")
	await click("Отчалить")
	check(game.hours == hour + 1 and game.battle.is_empty() and ui.modal == "ledger","One hour and control restored")
	await click("Завершить прерванное дело")
	await click("Ждать до ближайшего")
	var contract: Dictionary = game.crossing.contract
	check(contract.stage == "returned" and not game.has_event(),"Arrival after resuming work")
	check(game.hours == forecast,"Arrival matches the time shown before payment")
	if contract.stage != "returned": return
	print("Arrival ",contract.result)
	check_outcome(contract.result)
	check(contract.repaired == (not early),"Automatic repair requires tools")
	await capture("07_partial" if early else "08_full")
	await click("История донесений")
	check(Contract.fates_text(contract.result) in words() and Contract.orders_text(game) in words(),"Full report and orders are still available")
	await click("На карте")
	await click("К перевозчице")
	check_dialogue("Перевозчица" if early else "Сын перевозчицы")
	var visit = ui.world_view.room.get_node_or_null("CrossingVisit")
	var shield = visit.find_child("Item_*",true,false) if visit else null
	check(visit != null and visit.has_node("Son") and shield != null and shield.get_meta("item_id") == contract.first_shield.id,"Son presents the same shield at the counter")
	check(visit != null and (visit.find_child("DentedBrace",true,false) != null) == not early,"Reinforcement shows the dent for full rescue")
	if early:
		await capture("07_medicine")
		var medicine: int = game.medicine
		var materials := Vector2i(game.iron,game.wood)
		await click("Передать лекарство")
		await click("Починить нижний настил")
		check(game.medicine == medicine - Contract.MEDICINE_COST and materials - Vector2i(game.iron,game.wood) == Contract.REPAIR_COST,"Actual medicine and repair costs")
		check(not find_button("Починить") and not find_button("Передать лекарство"),"No duplicate payment")
	else:
		check("вмятину" in words() and contract.result.tools and not find_button("Починить"),"Tools and reinforced shield")
	await capture("09_repaired" if early else "10_son")
	await click("Попрощаться")
	check(ui.world_view.walk_active and ui.world_view.get_camera_3d() == ui.world_view.player.camera,"Return to first person after visit")
	reload_game()
	ui.trigger("map")
	await process_frame
	check_outcome(contract.result)
	ui.find_child("ExpeditionMap",true,false).region.buttons.crossing.pressed.emit()
	await process_frame
	var maps: Array = ui.find_children("*","Control",true,false).filter(func(node): return node.get_script() == MapView)
	check(maps.size() == 1 and maps[0].landing_status() == "Настил починен","Map marks the repaired landing")
	if early: await capture("11_map_repaired")
	await click("Закрыть")
	check(ui.world_view.walk_active,"Walking restored")
	if early: await siege_memory()

func siege_memory() -> void:
	var saved: Dictionary = game.crossing.contract.duplicate(true)
	game.depart(0,-1,5,5,1,"personal")
	game.depart(0,0,5,5,1,"gather")
	for i in 48:
		if game.has_event():
			for trip in game.expeditions:
				if not trip.event.is_empty(): game.resolve_event(trip.id,"careful" if trip.event.kind == "battle" else "pass")
		elif not game.work.is_empty(): game.continue_work()
		elif game.expeditions.is_empty(): break
		else: game.wait_hours(1)
	check(game.personal_done and game.completed >= 2,"Courier mission after repairs")
	preload("res://tests/helpers/story_routes.gd").finish_journeys(game)
	game.start_war()
	for i in 10:
		if game.phase != 2: break
		game.wait_hours(24)
	reload_game()
	ui.trigger("map")
	check(game.phase == 3 and game.crossing.contract == saved,"Siege reload keeps first shield, people, crate and repairs")
	await process_frame
	check_outcome(saved.result)
	check(not find_button("Разведка и спасение"),"No new crossing event during siege")

func interrupted_craft() -> void:
	game.craft(3,0,"reinforced")
	var shield: int = game.next_id - 1
	ui.trigger("party")
	await click("Надеть #%d" % shield)
	check(game.character("borin").equipment.offhand == shield and game.crossing.contract.first_shield.id != shield,"A separate shield for Borin")
	if game.visitor.character_id == "nim":
		stock(3,1)
		game.craft(0,0)
		game.sell(game.next_id - 1)
	for i in 2: MarketVisit.buy(game,"iron")
	stock(8,4)
	State.Apprentice.specialize(game)
	for i in 2: State.Apprentice.enqueue(game,0)
	check(game.production.queue.size() == 2,"Two paid commissions for Nim")
	if game.production.queue.is_empty(): return
	game.depart(0,0,3,3,0,"gather","river_track")
	await map_plan()
	await click("Спасение")
	await click("Тропа по гряде")
	for id in ["borin","mira","elian"]: await click("+ " + game.character(id).name)
	check("Ним занят" in words(),"Workshop assignment visible to dispatcher")
	await click("Начать спасение")
	check(game.expeditions.size() == 2,"Two parties on different roads")
	if game.expeditions.size() != 2: return
	game.wait_hours(2)
	ui.trigger("armor_bench")
	Craft.assemble(ui.bench)
	for i in 3: ui.bench.hammer(ui.bench.hit_position(i))
	Craft.finish_work(ui.bench)
	ui.bench.take_item()
	check(game.work.get("remaining") == 1 and game.has_event(),"Manual shield interrupted with an hour left")
	await click("Выйти к парому")
	if game.battle.is_empty(): return
	var hour: int = game.hours
	var elapsed: int = game.expeditions.front().elapsed
	var remaining: int = game.production.queue.front().remaining
	act("move",28)
	act("wait")
	act("move",19)
	act("move",20)
	end_round()
	act("move",29)
	act("cover",30)
	await capture("12_cover")
	end_round()
	check(game.hours == hour and game.production.queue.front().remaining == remaining and game.expeditions.front().elapsed == elapsed,"Nim and second party paused")
	await click("Бой  ·")
	await click("Уйти отрядом без парома")
	await click("Уйти без парома")
	check(game.hours == hour + 1 and game.production.queue.front().remaining == remaining - 1 and game.expeditions.front().elapsed == elapsed + 1,"One battle hour")
	check(game.work.get("remaining") == 1,"Work unconsumed by the encounter")
	reload_game()
	var item: int = game.next_id
	await click("Продолжить дело · 1 ч")
	check(game.hours == hour + 2 and game.work.is_empty() and game.item_by_id(item).get("kind") == 3,"Finish interrupted craft on reload")
	await click("Ждать до ближайшего")
	check("Паром не отчалил" in words() and "под прикрытием" in visible_hints(),"Actual shield event recorded despite no rescue")
	await click("К перевозчице")
	check("Никого не вывезли" in words() and not find_button("Передать лекарство"),"No false rescue or medicine request")
	await capture("13_retreat")
	await click("Попрощаться")
	check(ui.scene == "bench" and ui.bench.visible and ui.bench.stage == "assembly","Control returns to the bench")

func restore_branch(data: Dictionary) -> void:
	var fresh = State.new()
	check(fresh.import_data(data.duplicate(true)),"Restore same start")
	show_game(fresh)

func hired_team() -> void:
	var before: int = game.gold
	for i in State.Captains.THRESHOLD:
		await map_plan()
		await click("Серые плащи")
		await click("Тропа по гряде")
		check("Автобой" in words(),"Captain leads before threshold %d" % i)
		await click("Отправить разведку")
		if game.expeditions.is_empty(): return
		game.wait_hours(Recon.hours_left(game.expeditions[0]))
		check(game.crossing.captains.runa.trust == i + 1,"Trust earned through paid scouting")
	check(game.gold == before - State.Captains.THRESHOLD * game.groups[0].fee,"One fee per mission")
	reload_game()
	await map_plan()
	await click("Серые плащи")
	await click("Тропа по гряде")
	await click("Спасение")
	check("Ручной бой" in words() and "Доверие 6" in words(),"Player commands hired rescue after six missions")
	await capture("14_trust")
	await click("Начать спасение")
	for i in 2: await click("Ждать до ближайшего")
	check(game.has_event() and find_button("Выйти к парому") != null,"Manual event of hired crew")
	await click("Вернуться без боя")
	await click("Завершить прерванное дело")
	await click("Ждать до ближайшего")
	check(game.crossing.contract.stage == "ready" and game.applied_results.is_empty(),"Return without entering the scene permits another attempt")

func automatic_rescue() -> void:
	await map_plan()
	await click("Серые плащи")
	await click("Тропа по гряде")
	await click("Спасение")
	await click("Удерживать проход")
	await click("Начать спасение")
	if game.expeditions.is_empty(): return
	check(game.expeditions[0].order.mode == "auto" and game.expeditions[0].order.retreat == "hold","Automatic order preserved")
	var start: int = game.hours
	var level: int = game.level
	ui.trigger("upgrade")
	await click("Улучшить мастерскую")
	check(ui.modal == "upgrade" and game.hours == start + 6 and game.level == level + 1 and game.work.is_empty(),"Autobattle did not interrupt the upgrade")
	check(game.crossing.contract.stage == "returned" and not game.has_event() and game.applied_results.size() == 1,"Automatic mission returned once")
	if game.crossing.contract.stage != "returned": return
	reload_game()
	ui.trigger("map")
	await process_frame
	check_outcome(game.crossing.contract.result)
	check("Отряд без потерь" in words() or "Потери отряда" in words(),"Automatic report names losses")
	await capture("15_auto")
	await click("История донесений")
	check("Автобой." in words(),"Captain's decision available in report history")

func run() -> void:
	root.size = Vector2i(1280,720)
	if DisplayServer.get_name() != "headless":
		captures = ProjectSettings.globalize_path("user://crossing_ui_" + RenderingServer.get_current_rendering_method())
		DirAccess.make_dir_recursive_absolute(captures)
		print("Screenshots ",captures)
	await opening()
	var ready: Dictionary = game.export_data()
	if not failures: await scouting()
	for early in [true,false]:
		if failures: break
		restore_branch(ready)
		await rescue(early)
	for scenario in [interrupted_craft,hired_team,automatic_rescue]:
		if failures: break
		restore_branch(ready)
		await scenario.call()
	if not failures: await select_shield()
	ui.queue_free()
	await process_frame
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("CROSSING UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
