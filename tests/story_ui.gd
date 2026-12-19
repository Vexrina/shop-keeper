extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Start = preload("res://tests/helpers/story_start.gd")
const Craft = preload("res://tests/craft_methods.gd")
var ui
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func capture(stage: String) -> void:
	for frame in 4: await process_frame
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var path := "user://story_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	check(root.get_texture().get_image().save_png(path) == OK,"Save " + stage)

func click(prefix: String) -> void:
	for node in ui.find_children("*","Button",true,false):
		if node.text.begins_with(prefix) and node.is_visible_in_tree() and not node.disabled:
			node.pressed.emit()
			return
	check(false,"Missing " + prefix)

func job(count: int) -> void:
	var view = ui.get_node("StoryVisit")
	for hit in count:
		var press := InputEventMouseButton.new()
		press.pressed = true
		press.button_index = MOUSE_BUTTON_LEFT
		press.position = view.job_position()
		view._input(press)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.game = State.new()
	ui.save_enabled = false
	root.add_child(ui)
	var game: State = ui.game
	ui.input_paused = false
	ui.refresh()
	var world = ui.world_view
	ui.trigger("bench")
	check(ui.scene == "workshop" and ui.modal == "","Find tools before crafting")
	await capture("yard")
	for id in State.Story.Prologue.SETUP:
		var target: Dictionary = world.house_target(game)
		if target.get("id") != id:
			check(false,"Missing " + id)
			quit(1)
			return
		var at: Vector3 = target.position
		world.player.spawn(Vector3(at.x,0.12,at.z+1.35),0)
		for frame in 3: await physics_frame
		ui.trigger("story")
		await capture(id)
		check(world.aimed_interaction(game).get("id") == id,"Look at " + id)
		check(ui.interact(),"Interact with " + id)
	check(game.story.step == "knife" and world.room.get_node("Embers").visible,"The forge is lit")
	ui.trigger("story")
	await capture("knife")
	var view = ui.get_node("StoryVisit")
	var press := InputEventMouseButton.new()
	press.pressed = true
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = view.edge_position(0)
	view._input(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = view.edge_position(1)
	view._input(drag)
	await capture("boards")
	check(game.story.step == "boards","Stone reaches the tip")
	click("Полка")
	await capture("brand")
	click("Волна")
	check(game.story.mark == "wave" and game.story.boards == "shelf","Player's sign and shelf")
	await capture("horseshoe")
	job(3)
	await capture("axe")
	click("Выковать топор")
	await process_frame
	check(ui.scene == "bench" and ui.bench.kind == 1,"Carpenter opens the axe recipe")
	Craft.assemble(ui.bench)
	Craft.finish_work(ui.bench)
	check(ui.bench.stage == "ready","Axe assembled and finished, stage " + ui.bench.stage)
	Craft.click(ui.bench,ui.bench.TAKE.get_center())
	if game.Supply.tools(game).is_empty():
		check(false, "Collect axe for carpenter " + ui.bench.work_blocker())
		ui.queue_free()
		await process_frame
		quit(1)
		return
	ui.navigate_room("workshop")
	ui.trigger("story")
	click("Отдать топор")
	await capture("sickle")
	job(3)
	await capture("rent")
	click("Починить ворота")
	await capture("letter")
	click("Отправить оттиск")
	await capture("invest")
	click("Запас")
	await capture("rain")
	ui.trigger("story")
	click("Перенести заготовки")
	Start.prepare_armor(game)
	game.unlock_workstation("armor")
	ui.trigger("story")
	await capture("forgery")
	click("Верхний")
	click("Потребовать")
	if game.Supply.until_open(game.hours): click("Дождаться")
	await capture("clue")
	job(1)
	await capture("nim")
	click("Прощаю")
	await capture("dinner")
	click("Разделить хлеб")
	ui.trigger("story")
	click("Дойти пешком")
	Start.orders(game,6)
	Start.craft(game,0)
	Start.craft(game,1)
	ui.trigger("story")
	for day in 4:
		if not game.Story.Prologue.until_fair(game.hours): break
		click("Отдохнуть")
	click("Расставить товары")
	await capture("fair")
	var lot = ui.find_child("Fair_show_*",true,false)
	if not lot:
		check(false,"Missing goods at fair")
		quit(1)
		return
	lot.pressed.emit()
	click("Запросить")
	await capture("bargain")
	click("Отдать за")
	click("Свернуть")
	await capture("invitation")
	click("Обсудить договор")
	check(ui.modal == "chapter" and game.story.step == "merchant","Chapter transition")
	await create_timer(0.65).timeout
	await capture("chapter")
	await create_timer(2.0).timeout
	check(ui.modal == "" and ui.world_view.walk_active,"Fade restores walking")
	ui.trigger("story")
	await capture("merchant")
	for i in 3: Start.craft(game,3)
	ui.trigger("story")
	click("Щит №")
	await capture("license")
	click("Получить лицензию")
	await capture("thylis")
	click("◆  Обратный рейс")
	await capture("dispatch")
	click("Отправить · 25")
	await capture("wagon")
	ui.act(game.wait_hours(5))
	await capture("flood")
	click("Спасти всех и груз")
	ui.act(game.continue_work())
	ui.act(game.wait_hours(6))
	click("◆  Серые плащи")
	await capture("home")
	click("Оставить щит")
	ui.trigger("story")
	check(game.story.journeys.stage == "companion" and not game.story.journeys.parcel,"Witnesses directly after the wagon")
	await capture("companion")
	preload("res://tests/helpers/market_visit.gd").stock(game,"wood",2)
	ui.refresh()
	click("В лощину за тремя")
	click("Карта")
	await capture("pass")
	click("Отправить · подготовка")
	ui.act(game.wait_hours(17))
	ui.trigger("story")
	await capture("witness")
	click("Записать свидетельство")
	await capture("warning")
	click("Предупредить город")
	check(State.Journeys.complete(game) and ui.section == 0,"Visit the city after the search")
	ui.queue_free()
	await process_frame
	await process_frame
	print("STORY UI: %d failures" % failures)
	quit(1 if failures else 0)
