extends SceneTree

const Campaign = preload("res://scripts/campaign/campaign_state.gd")
const Market = preload("res://scripts/market/supply_view.gd")
const SCREEN := Rect2(0,0,1280,720)
var game := Campaign.new()
var ui
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func settle() -> void:
	for i in 4: await process_frame
	var view := market()
	if view and view.stage.move and view.stage.move.is_running():
		await view.stage.move.finished
		await process_frame

func market() -> Market:
	return ui.find_child("SupplyView",true,false)

func button(prefix: String) -> Button:
	for node in ui.find_children("*","Button",true,false):
		if node.is_visible_in_tree() and node.text.begins_with(prefix): return node
	return null

func click(prefix: String) -> void:
	var node := button(prefix)
	check(node and not node.disabled,"Available button "+prefix)
	if not node or node.disabled: return
	await click_at(node.get_global_rect().get_center())

func click_at(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event)
		await process_frame
	await settle()

func capture(stage: String) -> void:
	await settle()
	if market():
		check(market().find_children("*","ScrollContainer",true,false).is_empty(),"No scrolling: "+stage)
		for node in market().find_children("*","Control",true,false):
			if node.is_visible_in_tree(): check(SCREEN.encloses(node.get_global_rect()),"Off screen %s %s" % [stage,node.name])
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var file := "user://supply_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	check(image.get_size() == Vector2i(SCREEN.size) and image.save_png(file) == OK,"Captured "+stage)
	print(ProjectSettings.globalize_path(file))

func select_model(id: String, model: MeshInstance3D) -> void:
	var point := market().stage.camera.unproject_position(model.to_global(model.get_aabb().get_center()))
	var tag := market().tags.get_node("Select_"+id) as Button
	check(tag.get_global_rect().has_point(point),"Projected model inside its target "+id)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion)
	await process_frame
	check(market().stage.hover == id,"Hovering over "+id)
	await click_at(point)
	check(market().focus == id,"Clicked model "+id)

func meet(id: String) -> void:
	var stage := market().stage
	var head: MeshInstance3D = stage.rigs[id].head
	var distance := stage.camera.global_position.distance_to(head.global_position)
	await select_model(id,head)
	check(not market().heading.visible and not market().tags.visible and not market().card.visible,"No market controls during dialogue "+id)
	check(market().dialogue.speaker.text == Market.Supply.REQUESTS[id].who,"Selected speaker "+id)
	var portrait := stage.camera.unproject_position(head.to_global(head.mesh.get_aabb().get_center()))
	check(portrait.x < 700 and stage.camera.global_position.distance_to(head.global_position) < distance,"Portrait left of responses "+id)
	await capture("neighbor" if id == "guard" else id)

func test_shared_clock() -> void:
	var arrival: int = game.supply.wood.due
	game.depart(0,1,1,1)
	ui.open_ledger(5)
	await settle()
	check(button("Ждать до ближайшего") != null and not button("Ждать рейса"),"Only wait for the nearest expedition")
	var trip: Dictionary = game.expeditions[0]
	trip.event = {"kind":"cart","title":"Обоз","body":"Материалы","loot":{"wood":5}}
	ui.refresh()
	await settle()
	check(not button("Ждать"),"No waiting while there is an event")
	trip.event = {}
	game.work = {"kind":"wait","data":{},"remaining":1,"total":1}
	ui.refresh()
	await settle()
	check(not button("Ждать") and button("Продолжить дело"),"No waiting during interrupted tasks")
	game.work = {}
	game.expeditions.clear()
	check(game.supply.wood.due == arrival,"Refresh preserves timing")

func test_closed_market() -> void:
	var before := game.export_data()
	check(market().stage.closed and game.hours%24 == 2,"Market closes while waiting for the caravan")
	check(not button("Заключить договор") and not button("Купить"),"Cannot trade at night")
	await click("Закрыть")
	ui.trigger("bakery")
	await settle()
	check(market().stage.closed and not button("Хлеб"),"Bakery also closed")
	await click("Закрыть")
	ui.visit_stall("wood")
	await capture("night")
	check(market().stage.people.is_empty() and market().stage.lots.is_empty() and market().tags.get_child_count() == 0,"No traders, lots or hidden targets")
	check(market().stage.find_children("*","OmniLight3D",true,false).size() > 0,"Lanterns lit at night")
	check(game.export_data() == before,"Visiting closed stalls doesn't skip time")
	await click("Ждать открытия")
	check(game.hours%24 == 6 and not market().stage.closed and market().focus == "wood","Opening returns to original lot")
	check(game.supply.wood.mode == "offer" and button("Заключить договор") != null,"Offer waits until morning")
	await capture("dawn")

func test_shortage() -> void:
	var stock := game.food
	game.food = 1
	ui.visit_stall("water")
	await settle()
	await click("Жители")
	check(button("Отдать").disabled and button("Отдать").tooltip_text != "","Shortage explained before committing")
	await click("К товару")
	check(market().focus == "food" and market().tags.visible and game.food == 1,"Return to missing goods without buying")
	game.food = stock
	await click("Закрыть")

func run() -> void:
	root.size = Vector2i(SCREEN.size)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.game = game
	ui.save_enabled = false
	root.add_child(ui)
	ui.trigger("city")
	await capture("opening")
	check(button("К верстаку") != null and button("Купить") != null,"Purchase and crafting available without an axe")
	await click("Закрыть")
	game.phase = 1
	game.reputation = 12
	game.craft(1,0)
	ui.trigger("city")
	await capture("market")
	check(market().stage.camera.projection == Camera3D.PROJECTION_PERSPECTIVE,"Perspective market")
	check(market().stage.own_world_3d and market().stage.people.size() == 3 and market().stage.lots.size() == 5,"Physical people and stock")
	var preview = market().find_child("ToolPreview",true,false)
	check(preview and preview.model.get_meta("item_id") == game.items[0].id,"The selected axe is visible before handover")
	for key in Campaign.GOODS:
		await select_model(key,market().stage.lots[key])
		var stock: int = game.get(key)
		var gold: int = game.gold
		var hour: int = game.hours
		var price: int = game.goods_price(key)
		await click("Купить")
		check(game.get(key) == stock+Campaign.GOODS[key].amount and game.gold == gold-price and game.hours == hour+1,"One quoted purchase "+key)
	var selected: String = market().focus
	for speaker in ["traders","residents"]:
		await meet(speaker)
		await click("К прилавку")
		check(market().focus == selected and market().tags.visible and market().stage.camera.position.is_equal_approx(Market.Stage.EYE),"Return to the selected goods")
	await meet("guard")
	var defense := game.defense
	await click("Отдать")
	check(game.defense == defense+1 and not button("Отдать"),"One guard request")
	await click("К прилавку")
	check(market().focus == selected,"Previous lot remembered after donation")
	await click("Дерево")
	await click("›")
	check(market().group == 0,"Selected escort")
	await capture("escort")
	await click("Передать топор")
	check(game.supply.has("wood") and game.supply.wood.group == 0,"Escort leaves")
	await click("Карта")
	var atlas = ui.find_child("ExpeditionMap",true,false)
	check(atlas and atlas.region.markers.size() == 1,"Caravan visible without expeditions")
	check(button("Ждать рейса") != null,"Map waits for a supply run")
	await capture("map")
	await test_shared_clock()
	await click("К поставкам")
	await click("Подождать")
	await test_closed_market()
	await click("Заключить договор")
	await capture("agreement")
	await click("Приостановить")
	await click("Возобновить")
	await click("Расторгнуть договор")
	await click("Расторгнуть")
	check(game.supply.is_empty(),"Agreement cancelled after confirmation")
	await test_shortage()
	game.phase = 2
	game.party_unlocked = true
	game.war_start = game.hours
	game.gold = 0
	ui.trigger("city")
	await settle()
	check(button("Купить").disabled and button("Купить").tooltip_text != "","Unaffordable purchase explained")
	await click("Снабдить фронт")
	await capture("front")
	await click("Обоз")
	check(game.zones[0].delay == 12,"Supply first zone")
	await click("Просьба мэра")
	check(button("К походам") != null,"Mayor mission remains accessible")
	await click("Закрыть")
	check(ui.modal == "","Exit to shop")
	ui.queue_free()
	await process_frame
	print("SUPPLY VIEW: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
