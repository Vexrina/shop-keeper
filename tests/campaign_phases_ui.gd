extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Ledger = preload("res://scripts/campaign/ledger.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func find_button(node: Node, prefix: String) -> Button:
	if node is Button and node.text.begins_with(prefix): return node
	for child in node.get_children():
		var found := find_button(child, prefix)
		if found: return found
	return null

func visible_text(node: Node) -> String:
	var result: String = ""
	if node is Label or node is Button: result += node.text + "\n"
	if node is OptionButton:
		for i in node.item_count: result += node.get_item_text(i) + "\n"
	for child in node.get_children(): result += visible_text(child)
	return result

func run() -> void:
	var ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	root.add_child(ui)
	var standalone := Ledger.new()
	standalone.load_on_ready = false
	standalone.save_enabled = false
	standalone.page = 1
	root.add_child(standalone)
	await process_frame
	check(not visible_text(standalone).contains("фронт") and not visible_text(standalone).contains("осад"), "Standalone workshop hides future military information")
	standalone.queue_free()
	for section in [0, 2, 3, 4, 5, 6]:
		ui.open_ledger(section)
		await process_frame
		var words: String = visible_text(ui)
		for spoiler in ["Приближение фронта", "Осада Арброда", "Исход", "До известия о войне", "ЛИЧНАЯ ПРОСЬБА МЭРА"]:
			check(not words.contains(spoiler), "Fresh section %d hides %s" % [section, spoiler])
	ui.navigate_room("map")
	check(ui.scene == "map", "Ordinary geographical map remains accessible")
	ui.trigger("zone0")
	check(ui.section == 5 and find_button(ui, "Отправить") == null, "Direct route cannot bypass guild licence")
	ui.game.phase = 1
	ui.game.reputation = 8
	ui.open_ledger(4)
	await process_frame
	var contract := find_button(ui, "Подготовить контракт: Серые плащи")
	check(contract != null, "Ready group has contract entry without a personal party")
	if contract: contract.pressed.emit()
	await process_frame
	check(ui.section == 5 and ui.selected_contract_group == 0, "Contract entry retains selected ready group across modal recreation")
	check(not visible_text(ui).contains("Оборонительная операция") and not visible_text(ui).contains("Спасти гонца"), "Peaceful purposes hide unreceived and military missions")
	var launch := find_button(ui, "Отправить")
	check(launch != null and not launch.disabled, "Ready group can launch before own party unlock")
	var before_gold: int = ui.game.gold
	if launch: launch.pressed.emit()
	check(ui.game.expeditions.size() == 1 and int(ui.game.expeditions[0].group) == 0, "Launch button dispatches selected ready group")
	check(ui.game.gold == before_gold - 25, "Contract fee is charged once")
	ui.open_ledger(5)
	launch = find_button(ui, "Отправить")
	check(launch != null and launch.disabled and visible_text(ui).contains("Эта группа уже в походе"), "Busy group shows concrete refusal")
	ui.game.depart(0, 0)
	check(ui.game.gold == before_gold - 25, "Repeated departure cannot charge busy group")
	var restored = State.new()
	check(restored.import_data(ui.game.export_data()), "Active contract loads")
	check(restored.expeditions.size() == 1 and not restored.party_unlocked, "Saved contract does not require a personal party")
	ui.game = restored
	for step in 40:
		if ui.game.expeditions.is_empty(): break
		if ui.game.has_event():
			var expedition: Dictionary = ui.game.expeditions[0]
			ui.game.resolve_event(int(expedition.id), "careful" if expedition.event.kind == "battle" else "pass")
		elif not ui.game.work.is_empty(): ui.game.continue_work()
		else: ui.game.wait_hours(1)
	check(ui.game.expeditions.is_empty() and int(ui.game.groups[0].trust) >= 1, "Ready group autonomously returns and earns trust")
	ui.open_ledger(4)
	contract = find_button(ui, "Подготовить контракт: Серые плащи")
	if contract: contract.pressed.emit()
	launch = find_button(ui, "Отправить")
	check(launch != null and not launch.disabled, "Returned group offers another contract")
	ui.game.phase = 2
	ui.game.war_start = ui.game.hours
	ui.open_ledger(0)
	check(visible_text(ui).contains("До оккупации"), "War reveals military reports")
	ui.game.phase = 3
	ui.open_ledger(0)
	check(visible_text(ui).contains(State.Siege.LINES[ui.game.siege_round]), "Siege reveals current defence")
	var parallel = State.new()
	parallel.phase = 1
	parallel.party_unlocked = true
	parallel.reputation = 12
	parallel.gold = 500
	parallel.food = 40
	parallel.water = 40
	parallel.heroes[0].hired = true
	parallel.depart(0,0)
	parallel.depart(1,1)
	parallel.depart(0,-1)
	check(parallel.expeditions.size() == 3,"Two ready groups and the own party travel independently at once")
	var three = State.new()
	var three_loaded: bool = three.import_data(JSON.parse_string(JSON.stringify(parallel.export_data())))
	check(three_loaded and three.expeditions.size() == 3 and three.own_expedition().group == -1,"Reload keeps all three independent expeditions")
	ui.queue_free()
	await process_frame
	print("CAMPAIGN PHASES UI: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
