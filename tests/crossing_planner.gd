extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const Planner = preload("res://scripts/crossing/crossing_panel.gd")
const Battle = preload("res://scripts/battle/crossing_battle.gd")
const BOUNDS := Rect2(40,75,1200,570)
var game
var panel: Planner
var host: VBoxContainer
var checks := 0
var failures := 0
var signals := []
var shots := ""

class TestState extends State:
	func save_game(_path: String = "") -> bool:
		push_error("Unexpected save from planner")
		return false

func _initialize() -> void:
	call_deferred("run")

func check(valid: bool, message: String) -> void:
	checks += 1
	if valid: return
	failures += 1
	push_error(message)

func setup() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Planner.DARK
	backdrop.size = Vector2(1280,720)
	root.add_child(backdrop)
	host = VBoxContainer.new()
	host.position = BOUNDS.position
	host.theme = Planner.MapTheme.create()
	backdrop.add_child(host)
	shots = "user://planner_04_" + RenderingServer.get_current_rendering_method() + "_"

func fresh() -> void:
	game = TestState.new()
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.craft(3,0)
	State.Contract.deliver_first(game,game.next_id - 1)
	State.Contract.second_visit(game)
	check(game.crossing.contract.stage == "ready","Contract fixture")
	game.phase = 1
	game.party_unlocked = true
	game.reputation = 12
	for i in 3: game.heroes[i].hired = true
	game.refresh_customer()
	game.groups[0].trust = 5
	for i in game.groups.size(): State.Captains.meet(game,i)
	signals.clear()

func open_plan() -> void:
	if is_instance_valid(panel): panel.free()
	host.size = BOUNDS.size
	panel = Planner.new()
	panel.game = game
	panel.departed.connect(func(message): signals.append(message))
	panel.guide_hired.connect(func(message): signals.append(message))
	host.add_child(panel)
	for i in 3: await process_frame
	check(is_instance_valid(panel.map) and is_instance_valid(panel.map.landscape),"Loaded 3D map")
	layout()

func layout() -> void:
	check(BOUNDS.encloses(panel.get_global_rect()),"Planner overflows: " + str(panel.get_global_rect()))
	check(panel.map.size.x >= 600 and panel.map.size.y >= 300,"Small map " + str(panel.map.size))
	check(panel.map.selected_road == panel.road,"Route highlighted")
	check(panel.preview.info == Battle.preview(game.crossing.intel),"Preview only contains known intel")
	check(panel.find_children("*","ScrollContainer",true,false).is_empty(),"No scrolling")
	for choice in panel.members.values():
		var model: Control = choice.get_child(0)
		var top: float = choice.get_theme_stylebox("normal").content_margin_top
		check(model.get_rect().end.y <= top,"Portrait overlaps caption: " + choice.text)
	for node in panel.find_children("*","Control",true,false):
		if not (node is Button or node is SpinBox or node is Label) or not node.is_visible_in_tree(): continue
		check(BOUNDS.encloses(node.get_global_rect()),"Out of bounds: %s %s" % [node,node.get_global_rect()])

func button(prefix: String) -> Button:
	for node in panel.find_children("*","Button",true,false):
		if node.text.begins_with(prefix): return node
	return null

func click(prefix: String) -> void:
	var target := button(prefix)
	check(target != null and not target.disabled,"Button missing or disabled: " + prefix)
	if not target or target.disabled: return
	await click_at(target.get_global_rect().get_center())
	if not prefix.begins_with("Отправить") and not prefix.begins_with("Начать"): layout()

func click_at(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event)
		await process_frame
	for i in 2: await process_frame

func choose_entrance(id: String) -> void:
	var cell: int = Battle.ENTRIES[id].front()
	await click_at(panel.preview.global_position + panel.preview.tile_rect(cell).get_center())

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := shots + label + ".png"
	check(image.get_size() == Vector2i(1280,720) and image.save_png(path) == OK,"Capture " + path)
	print(ProjectSettings.globalize_path(path)," map ",panel.map.size)

func hired_scouts() -> bool:
	fresh()
	var before: Dictionary = game.export_data()
	await open_plan()
	check(panel.launch.disabled and panel.preview.info.entries == ["pier"] and panel.preview.info.people == 0,"Unknown entrance and passengers")
	check(panel.preview.info.patrol_positions.is_empty() and panel.preview.info.ferry == Battle.FERRY,"Ferry only")
	var original_map := panel.map
	await click_at(panel.map.global_position + panel.map.positions().quarry)
	check(panel.road == "ridge_cut" and panel.question == "patrol","Select road on map")
	await click_at(panel.map.global_position + panel.map.positions().woodlot)
	check(panel.road == "river_track" and panel.question == "landing","Return to river on map")
	for id in State.Region.ROAD_IDS:
		var path: PackedVector2Array = panel.map.tracks.get(id,PackedVector2Array())
		check(not path.is_empty(),"Visible route " + id)
		if path.is_empty(): continue
		await click_at(panel.map.global_position + path[path.size()/4])
		check(panel.road == id,"Select track " + id)
	await click("Сколько людей")
	check(panel.itinerary.tooltip_text == State.Recon.summary(panel.road,game.hours,"people"),"Question details")
	await click("Где удобно")
	await click("+ Мира")
	await capture("01_scout")
	await click("Спасение")
	await choose_entrance("landing")
	check(not button("Нижний настил") and panel.entry == "pier","Hidden landing not selectable")
	await click("Серые плащи")
	await click("Удерживать проход")
	check("Автобой" in panel.command.text and "Доверие 5/6" in panel.command.text and "25%" in panel.command.tooltip_text,"Auto and retreat")
	check(button("Начать спасение · 25") != null,"Fee")
	var food: SpinBox = panel.find_children("*","SpinBox",true,false).front()
	await click_at(food.global_position + Vector2(food.size.x - 7,10))
	check(panel.pack[0] == 4,"Adjust food by mouse")
	food.value = 32
	check(panel.launch.disabled and "превышает" in panel.feedback.text,"Overload")
	food.value = 3
	await capture("02_captain")
	await click("Разведка")
	await click("Тропа по гряде")
	check(panel.map == original_map and panel.map.selected_road == "ridge_cut","Retain map on selection")
	check(panel.question == "patrol" and panel.itinerary.tooltip_text == State.Recon.summary(panel.road,game.hours,"patrol"),"Ridge route")
	check(before == game.export_data(),"No charges or campaign changes on preview")
	await click("Отправить разведку")
	check(signals.size() == 1 and game.gold == before.gold - game.groups[0].fee and game.food == before.food - 3,"Scout charged once")
	check(not game.crossing.intel.patrol,"No early intel")
	game.wait_hours(State.Region.itinerary("ridge_cut").total_hours - 1)
	await open_plan()
	await click("Серые плащи")
	check("Ручной бой" in panel.command.text and "+1 за обещанные" in panel.command.tooltip_text,"Captain history")
	check(panel.preview.info.patrol_positions == Battle.patrol_positions(),"Real patrol")
	await click("Спасение")
	var cash: int = game.gold
	await click("Нанять проводника")
	check(game.gold == cash - State.Recon.GUIDE_FEE and signals.size() == 2 and not button("Нанять проводника"),"Guide hired once")
	await click("Нижний настил")
	await choose_entrance("pier")
	check(panel.entry == "pier","Select pier on miniature")
	await choose_entrance("landing")
	check(panel.entry == "landing","Select discovered landing on miniature")
	await click("Тропа по гряде")
	await click("Свой отряд")
	for name in ["Борин","Мира"]: await click("+ " + name)
	await click("1 · Борин")
	await click("+ Борин")
	await click("+ " + game.character("elian").name)
	check(panel.roster == ["mira","borin","elian"] and panel.preview.entry == "landing","Order and entrance")
	await capture("03_intel")
	await click("Начать спасение")
	check(signals.size() == 3 and game.expeditions.size() == 1,"Rescue sent")
	if not game.expeditions.is_empty():
		var trip: Dictionary = game.expeditions.front()
		check(trip.entry == "landing" and trip.roster_ids == panel.roster and trip.order.mode == "manual","Rescue snapshot")
	return true

func other_groups() -> bool:
	fresh()
	game.phase = 0
	game.gold = 10
	for hero in game.heroes: hero.hired = false
	await open_plan()
	check(panel.launch.disabled and "лицензия" in panel.feedback.text and button("Нанять проводника").disabled,"No license or guide fee")
	await capture("04_locked")
	fresh()
	game.craft(0,0)
	game.production.specialization = "blades"
	State.Apprentice.enqueue(game,0)
	game.depart(0,-1,3,3,0,State.Recon.SCOUT,"river_track",["mira"],"landing")
	await open_plan()
	var words := ""
	for label in panel.find_children("*","Label",true,false): words += label.text
	check(button("+ Мира").disabled and "Мира уже в походе" in words and "Ним занят" in words,"Busy workshop and expedition")
	await click("Спасение")
	await click("+ Борин")
	check(not panel.launch.disabled,"Different hero available")
	await capture("05_busy")
	fresh()
	for hero in game.heroes: hero.hired = true
	game.depart(0,-1,3,3,0,State.Recon.SCOUT,"river_track",["mira"],"people")
	game.wait_hours(State.Region.itinerary("river_track").total_hours - 1)
	game.depart(0,-1,1,1,0,State.Recon.SCOUT,"ridge_cut",["mira"],"patrol")
	game.wait_hours(State.Region.itinerary("ridge_cut").total_hours - 1)
	State.Recon.hire_guide(game)
	await open_plan()
	await click("Спасение")
	await click("Нижний настил")
	for hero in game.heroes: await click("+ " + hero.name)
	check(panel.roster.size() == 5 and panel.preview.info.people == 3,"All five members and known people")
	check(panel.preview.info.patrol_positions == Battle.patrol_positions() and panel.entry == "landing","Full crossing intelligence")
	await capture("06_party")
	await click("Дозор перевала")
	check(panel.group == 1 and game.character("daren").name in panel.command.text and "45" in panel.launch.text,"Second company")

	game.character("runa").alive = false
	game.groups[0].members -= 1
	game.groups[0].trust = 0
	State.Captains.meet(game,0)
	await open_plan()
	await click("Серые плащи")
	check("Командует" in panel.command.text and "Доверие 0" in panel.command.text,"Replacement commands with own trust")
	return true

func run() -> void:
	root.size = Vector2i(1280,720)
	setup()
	check(await hired_scouts(),"Scout and rescue scenario completed")
	check(await other_groups(),"Availability and group scenario completed")
	print("Planner checks ",checks,", failures ",failures)
	quit(1 if failures else 0)
