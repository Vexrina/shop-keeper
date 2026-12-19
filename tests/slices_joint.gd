extends "res://tests/courtyard_smoke.gd"

const Apprentice = preload("res://scripts/npc/apprentice_rules.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const Board = preload("res://scripts/battle/tactical_board.gd")
const JOINT_SAVE := "user://slices_joint_test.json"

func round_trip(state):
	check(state.save_game(JOINT_SAVE), "Write joint acceptance save")
	var restored = State.new()
	var ok: bool = restored.load_game(JOINT_SAVE)
	if not ok:
		var data = JSON.parse_string(FileAccess.get_file_as_string(JOINT_SAVE))
		print("Load diagnostics: production valid=", Apprentice.valid(data.production), " job=", data.production)
	check(ok, "Read joint acceptance save")
	return restored

func supply(state, kind: int) -> bool:
	for resource in ["wood", "iron"]:
		if not MarketVisit.stock(state,resource,State.RECIPES[kind][resource]): return false
	return true

func commission(state) -> bool:
	var kind := int(state.orders[0].kind)
	if not supply(state, kind): return false
	var count := int(state.orders_completed)
	state.craft(kind, 0)
	state.sell(state.next_id-1, true)
	return int(state.orders_completed) > count

func button_named(fragment: String) -> Button:
	for node in ui.find_children("*", "Button", true, false):
		if node is Button and node.is_visible_in_tree() and not node.disabled and node.text.contains(fragment):
			return node
	return null

func legacy_work(state) -> void:
	var branch = State.new()
	check(branch.import_data(JSON.parse_string(JSON.stringify(state.export_data()))), "Fork campaign before old-format trip")
	if not supply(branch, 0):
		check(false, "Legacy trip has materials")
		return
	branch.depart(0, -1, 3, 3, 0)
	var item_id := int(branch.next_id)
	branch.craft(0, 0)
	check(branch.has_event() and branch.work.get("kind") == "craft", "Old voyage interrupts paid smithing")
	var old: Dictionary = JSON.parse_string(JSON.stringify(branch.export_data()))
	old.version = 5
	for field in ["production", "known_places", "battle", "applied_results"]: old.erase(field)
	var imported = State.new()
	check(imported.import_data(old), "Import active v5 expedition and interrupted craft")
	if imported.expeditions.is_empty(): return
	check(imported.has_event() and imported.work.get("remaining") == branch.work.remaining, "V5 import preserves report and remaining work")
	var ore := int(imported.iron)
	imported.resolve_event(imported.expeditions[0].id, "pass")
	imported.continue_work()
	check(imported.next_id == item_id+1 and imported.iron == ore, "Migrated paid craft produces once")
	imported = round_trip(imported)
	check(imported.next_id == item_id+1 and imported.work.is_empty(), "Completed legacy craft stays closed")

func defeat_branch(state) -> void:
	var branch = State.new()
	check(branch.import_data(JSON.parse_string(JSON.stringify(state.export_data()))), "Defeat branch restores the same mid-battle save")
	if branch.battle.is_empty(): return
	var heroes: Array = []
	var weapons: Array = []
	for unit in branch.battle.units:
		if unit.enemy: continue
		heroes.append(unit.id)
		for item in unit.equipment_items: weapons.append(int(item.id))
	for i in 200:
		if branch.battle.outcome != "": break
		Tactical.act(branch.battle, "wait")
	var result := Tactical.result(branch.battle)
	check(result.get("outcome") == "defeat", "Passing turns until the party falls yields defeat")
	branch.finish_battle(result)
	for id in heroes:
		check(branch.occupation(id) == "dead" and not branch.character_available(id) and not branch.recruit_reason(branch.hero_index(id)).is_empty(), "Casualty unavailable to shop and party: "+str(id))
	for item_id in weapons:
		check(branch.item_by_id(item_id).is_empty(), "Lost equipment removed once")
	branch = round_trip(branch)
	check(branch.alive_party().is_empty() and branch.own_expedition().is_empty(), "Defeated party and equipment stay lost after reload")

func play(legacy: bool) -> void:
	var state = State.new() if legacy else preload("res://scripts/campaign/campaign_state.gd").new()
	if not legacy:
		preload("res://tests/helpers/story_start.gd").house(state)
		preload("res://tests/helpers/story_start.gd").install(state,"bellows")
	if legacy:
		var old: Dictionary = state.export_data()
		old.version = 5
		for field in ["production", "battle", "applied_results", "known_places"]: old.erase(field)
		state = State.new()
		check(state.import_data(JSON.parse_string(JSON.stringify(old))), "Import v5 before economic playthrough")
	for i in 45:
		if state.gold >= 450 and state.reputation >= 12: break
		if not commission(state): break
	preload("res://tests/helpers/story_start.gd").prepare_license(state)
	state.unlock_expeditions()
	state.unlock_party()
	for i in 3:
		state.recruit(i)
		check(supply(state, 0), "Purchase equipment materials")
		state.craft(0, 0)
		state.equip(i, state.next_id-1)
	check(state.alive_party().size() == 3, "Commissions finance three recruits")
	if legacy: legacy_work(state)
	for i in 12:
		if state.visitor.get("character_id", "") != "nim": break
		if not commission(state): break
	if not supply(state, 0):
		check(false, "Purchase job materials")
		return
	state.depart(0, 0, 3, 3, 0, "gather", "river_track")
	check(state.expeditions.size() == 1 and state.groups[0].trust == 0, "Independent party departs on the alternate road")
	ui.game = state
	ui.modal = ""
	ui.input_paused = false
	ui.navigate_room("workshop")
	await frames(3)
	check(await approach("map"), "Map table reachable in first person")
	key(KEY_E)
	await process_frame
	check(ui.modal == "ledger" and ui.section == 5, "Physical map opens expedition ledger")
	var prepare := button_named("Новый поход")
	check(prepare != null, "Map offers ordinary expeditions")
	if prepare == null: return
	prepare.pressed.emit()
	await process_frame
	var ferry := button_named("Переправа")
	check(ferry != null and button_named("Тропа по гряде") == null, "Ferry roads belong to the local map")
	if ferry == null: return
	ferry.pressed.emit()
	await process_frame
	var launch := button_named("Тропа по гряде")
	if launch == null:
		check(false, "Physical map provides ridge departure control")
		return
	launch.pressed.emit()
	await process_frame
	check(state.expeditions.size() == 2, "Map dispatched second simultaneous expedition")
	if state.expeditions.is_empty(): return
	if state.own_expedition().is_empty(): return
	var id := int(state.own_expedition().id)
	check(state.expedition_by_id(id).get("road_id") == "ridge_cut", "Map selection survives dispatch")
	var iron_before := int(state.iron)
	var item_before := int(state.next_id)
	key(KEY_ESCAPE)
	await frames(2)
	check(await approach("upgrade"), "Forge ledger reachable on foot")
	key(KEY_E)
	await process_frame
	var apprentice := button_named("Подмастерье")
	check(apprentice != null, "Apprentice opens from mastery screen")
	if not apprentice: return
	apprentice.pressed.emit()
	await process_frame
	var title := button_named("Получить звание")
	check(title != null, "Earned specialization accessible at physical forge")
	if title == null: return
	title.pressed.emit()
	await process_frame
	var job := button_named("Поручить: Меч")
	check(job != null, "Real forge offers learned sword to apprentice " + Apprentice.job_reason(state,0))
	if job == null: return
	job.pressed.emit()
	key(KEY_ESCAPE)
	await frames(2)
	check(state.iron == iron_before-3 and state.production.queue.size() == 1, "Job reserves one sword's materials")
	check(not state.character_available("nim") and state.visitor.get("character_id")!="nim", "Workshop assignment excludes visitor and recruitment")
	state = round_trip(state)
	check(state.expedition_by_id(id).get("road_id") == "ridge_cut", "Road survives reload")
	state.wait_hours(1)
	check("quarry" in state.known_places and "woodlot" not in state.known_places, "Arrival reveals only the reached stop")
	check(state.has_event() and state.production.queue.size() == 1, "Encounter interrupts apprentice work")
	state = round_trip(state)
	check(state.iron == iron_before-3, "Loading reserved job costs nothing")
	state.resolve_event(id, "salvage")
	if not state.work.is_empty(): state.continue_work()
	for i in 5:
		if state.has_event(): break
		state.wait_hours(1)
	ui.game = state
	ui.open_ledger(5)
	var fight := button_named("Вступить в бой")
	check(fight != null, "Controlled battle accessible from expedition report")
	if fight == null: return
	fight.pressed.emit()
	await process_frame
	check(not state.battle.is_empty(), "Controlled force enters tactical encounter")
	if state.battle.is_empty(): return
	var other: Dictionary = state.expeditions[0]
	var other_elapsed := int(other.elapsed)
	check(not state.production.queue.is_empty(), "Job remains in progress when battle begins")
	if state.production.queue.is_empty(): return
	var remaining_before := int(state.production.queue.front().remaining)
	var hours_before := int(state.hours)
	var field: Control
	for child in ui.get_children():
		if child is Board: field = child
	check(field != null,"Main scene embeds tactical board")
	if not field: return
	check(field.chart.targets.has(1), "Isolated tactical board offers a first move")
	if not field.chart.targets.has(1): return
	field.chart.targets[1].pressed.emit()
	field.execute.pressed.emit()
	var board: Dictionary = JSON.parse_string(JSON.stringify(state.battle))
	state = round_trip(state)
	check(JSON.parse_string(JSON.stringify(state.battle)) == board, "Mid-turn units, HP and actions restored")
	if not legacy: defeat_branch(state)
	ui.game = state
	ui.refresh()
	await process_frame
	check(button_named("Завершить ход") != null, "Saved board reopens through main scene")
	for turn in 100:
		if state.battle.outcome != "": break
		var attacked := false
		for foe in state.battle.units:
			if foe.enemy and Tactical.act(state.battle, "attack", int(foe.cell)):
				attacked = true
				break
		if not attacked: Tactical.act(state.battle, "wait")
	check(state.hours == hours_before and state.production.queue.front().remaining == remaining_before and state.expeditions[0].elapsed == other_elapsed, "Tactical turns freeze production and both expedition clocks")
	var outcome := Tactical.result(state.battle)
	check(outcome.get("outcome") == "victory", "Equipped recruits survive and win")
	state.finish_battle(outcome)
	state = round_trip(state)
	var snapshot := JSON.stringify(state.export_data())
	state.finish_battle(outcome)
	check(snapshot == JSON.stringify(state.export_data()), "Replayed battle result causes no mutations")
	for i in 25:
		if state.expeditions.is_empty() and state.production.queue.is_empty() and state.work.is_empty(): break
		if state.work.is_empty(): state.wait_hours(1)
		else: state.continue_work()
	check(state.expeditions.is_empty() and state.groups[0].trust > 0 and state.iron >= iron_before+2, "Recovered regional ore returns home")
	check(state.production.queue.is_empty() and state.production.skill == 1 and state.next_id == item_before+1, "One reserved job produced exactly one item")
	state = round_trip(state)
	state.wait_hours(1)
	check(state.next_id == item_before+1 and state.iron>=iron_before+2, "Repeated reload and tick leave job closed")
	var ore := int(state.iron)
	state.craft(0, 0)
	check(state.iron == ore-3 and state.next_id == item_before+2, "Return cargo supplies another real sword")

func run() -> void:
	root.size = Vector2i(1280, 720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	root.add_child(ui)
	await play(false)
	await play(true)
	print("JOINT SLICES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
