extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const Display = preload("res://scripts/shop/shop_display.gd")
const VIEW := Rect2(0,0,1280,720)
var ui
var game
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(valid: bool, words: String) -> void:
	checks += 1
	if valid: return
	failures += 1
	push_error(words)

func fresh() -> void:
	if is_instance_valid(ui): ui.free()
	game = State.new()
	preload("res://tests/helpers/story_start.gd").house(game)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.game = game
	ui.save_enabled = false
	root.add_child(ui)
	await settle()

func settle() -> void:
	for frame in 3: await process_frame

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	root.push_input(event)
	await settle()

func display() -> Display:
	return ui.find_child("ShopDisplay",true,false)

func button(prefix: String) -> Button:
	for node in ui.find_children("*","Button",true,false):
		if node.is_visible_in_tree() and node.text.begins_with(prefix): return node
	return null

func mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event)
	await process_frame

func click(prefix: String) -> void:
	await settle()
	var target := button(prefix)
	check(target != null and not target.disabled,"Expected " + prefix)
	if not target or target.disabled: return
	var pos := target.get_global_rect().get_center()
	await mouse(pos,true)
	await mouse(pos,false)
	await settle()

func capture(label: String) -> void:
	await settle()
	var screen := display()
	check(screen != null and screen.size == VIEW.size,"Full screen " + label)
	if not screen: return
	for child in screen.find_children("*","Control",true,false):
		if not child.is_visible_in_tree(): continue
		check(VIEW.encloses(child.get_global_rect()),"Off screen %s %s" % [child.name,child.get_global_rect()])
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var filename := "shop_display_%s_%s.png" % [RenderingServer.get_current_rendering_method(),label]
	var file := ProjectSettings.globalize_path("user://" + filename)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): file = arg.trim_prefix("--shots=").path_join(filename)
	check(image.get_size() == Vector2i(1280,720) and image.save_png(file) == OK,"Captured " + label)
	print(file)

func check_model_bounds() -> void:
	var stage := display().stage
	var camera := stage.get_camera_3d()
	var box := stage.Models.model_bounds(stage.featured)
	for i in 8:
		var point := camera.unproject_position(stage.featured.to_global(box.get_endpoint(i)))
		check(point.y >= 120 and point.y <= 416,"Item touches title or actions " + str(point))

func board() -> bool:
	await fresh()
	var start: int = game.hours
	await key(KEY_J)
	check(ui.modal == "overview" and not ui.world_view.walk_active,"J opens orders")
	await capture("01_board")
	check(display().stage.customer.get_meta("character_id") == game.orders[0].character_id,"Real customer")
	check(display().stage.featured.get_meta("item_id") == -1 and not button("Передать "),"Order sample cannot be delivered")
	await key(KEY_J)
	check(ui.modal == "" and game.hours == start,"J closes without advancing time")
	await key(KEY_J)
	await click("Склад изделий")
	await capture("02_empty")
	check(not button("Предложить") and game.available_items().is_empty(),"No stock sale")
	await click("Доска заказов")
	await click("Изготовить")
	check(ui.scene == "bench" and ui.bench.kind == game.orders[0].kind and game.hours == start,"Direct workbench without payment")
	ui.navigate_room("workshop")
	game.iron = 0
	ui.trigger("orders")
	await settle()
	check(button("Изготовить").disabled and "железо" in button("Изготовить").tooltip_text,"Missing iron")
	await capture("03_shortage")
	game.orders.clear()
	ui.trigger("orders")
	await settle()
	check(not button("Изготовить") and not button("Передать ") and button("Посмотреть склад") != null,"Empty order list")
	await key(KEY_ESCAPE)
	check(ui.modal == "","Escape closes board")
	return true

func stock() -> bool:
	await fresh()
	game.level = 3
	game.iron = 80
	game.wood = 80
	game.salts = 1
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	for kind in [0,1,3,2,1,3,0,2,0]:
		var processing := "reinforced" if game.items.size() % 2 else "standard"
		game.craft(kind,game.items.size()%3,"light" if game.items.size() == 2 else processing)
	var shield: Dictionary = game.items[5]
	var before: Dictionary = game.export_data()
	ui.trigger("inventory")
	await capture("04_shelf")
	check_model_bounds()
	check(display().stage.shelf_models.size() == 8,"Eight physical pieces on the first shelf")
	await click("Щит №%d" % game.items[2].id)
	var light: Node3D = display().stage.featured
	check(light.get_meta("visual_variant") == "light" and light.has_node("LightShieldBand"),"Light shield on the turntable")
	check(display().stage.shelf_models[game.items[2].id].has_node("LightShieldBand"),"Shelf matches the selected shield")
	await capture("04_light")
	await click("Щит №%d" % shield.id)
	check(ui.selected_item == shield.id and ui.modal == "inspect","Selected instance")
	check(display().stage.featured.get_meta("item_id") == shield.id and display().stage.featured.get_meta("visual_variant") == "reinforced","Reinforced model")
	var current: Vector3 = display().stage.turntable.rotation
	var pos: Vector2 = display().find_child("Turntable",true,false).get_global_rect().get_center()
	await mouse(pos,true)
	var motion := InputEventMouseMotion.new()
	motion.position = pos + Vector2(59,0)
	motion.relative = Vector2(59,0)
	root.push_input(motion)
	await mouse(motion.position,false)
	check(current != display().stage.turntable.rotation,"Mouse rotates the physical model")
	check(game.export_data() == before,"Inspection without spending")
	await capture("05_inspect")
	check_model_bounds()
	await click("Обработать солями")
	check(game.salts == 0 and shield.treated and button("Обработать солями") == null,"One salt treatment")
	await click("Дальше")
	check(display().stage.shelf_models.size() == 1 and display().current_id == game.items.back().id,"Last shelf")
	await click("‹  Назад")
	await click("Щит №%d" % shield.id)
	var price: int = game.sale_quote(shield)
	var gold: int = game.gold
	await click("Предложить покупателю")
	check(ui.modal == "" and game.gold == gold + price and shield not in game.available_items(),"Exact sale quote")
	ui.selected_item = shield.id
	ui.modal = "inspect"
	ui.refresh()
	await settle()
	check(not button("Предложить") and not button("Обработать солями"),"No stale sale")
	await click("Меч №1")
	check(not button("Показать изделия") and display().current_id == 1,"Recover after expired inspection")
	game.party_unlocked = true
	game.recruit(0)
	game.equip_character("mira",1)
	ui.trigger("inventory")
	await settle()
	check(not display().stage.shelf_models.has(1) and not button("Меч №1"),"Equipped weapon is not available")
	var chosen: int = display().current_id
	await click("Выдать герою")
	check(ui.modal == "ledger" and ui.section == 4 and ui.selected_item == chosen,"Selected item sent to roster")
	return true

func draft() -> bool:
	await fresh()
	game.level = 2
	ui.begin_recipe(0)
	ui.bench.quality = 1
	ui.bench.select_processing(1)
	ui.bench.place_part(0,ui.bench.slot(0).get_center())
	var before: Dictionary = game.manual_draft.duplicate(true)
	await key(KEY_J)
	var expected: Dictionary = ui.bench.preview()
	check(display()._recipe(0).cost == expected.cost and button("Изготовить · %d ч" % expected.hours) != null,"Draft price and time")
	await click("Изготовить")
	check(ui.bench.visible and ui.bench.placed[0] and before == game.manual_draft,"Preserve unfinished weapon")
	await key(KEY_J)
	await click("Мастерство")
	check(ui.modal == "upgrade","Mastery link")
	return true

func delivery() -> bool:
	await fresh()
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.level = 2
	game.orders[0].kind = 3
	game.craft(3,0,"light")
	game.craft(3,1,"reinforced")
	var first: Dictionary = game.items[0]
	var second: Dictionary = game.items[1]
	var gold: int = game.gold
	var quote: int = game.sale_quote(second,true)
	ui.trigger("orders")
	await settle()
	check(button("Передать Щит №%d" % first.id) != null,"First order option")
	await click("›")
	await capture("06_delivery")
	check(button("Передать Щит №%d" % second.id) != null and display().stage.featured.get_meta("item_id") == second.id,"Cycle order candidates")
	await click("Передать Щит")
	check(game.orders_completed == 1 and game.gold == gold + quote and game.available_items() == [first],"Correct ID and reward")
	await click("Люди у переправы")
	check(ui.modal == "crossing","Ferrywoman")
	ui.trigger("inventory")
	await click("Закрыть")
	check(ui.modal == "","Close")
	return true

func unavailable() -> bool:
	await fresh()
	game.phase = 1
	game.reputation = 12
	game.craft(0,0)
	game.orders[0].character_id = "runa"
	game.orders[0].name = game.character("runa").name
	game.depart(0,0,3,3,0,"gather","river_track")
	ui.trigger("orders")
	await settle()
	var deliver := button("Передать Меч")
	check(deliver != null and deliver.disabled and "заказчика" in deliver.tooltip_text,"Customer away")
	await click("Склад изделий")
	check(button("Передать по заказу").disabled and not button("Предложить покупателю").disabled,"Only delivery blocked")
	return true

func run() -> void:
	root.size = Vector2i(1280,720)
	check(await board(),"Board finished")
	if not failures: check(await stock(),"Shelf finished")
	if not failures: check(await delivery(),"Delivery finished")
	if not failures: check(await draft(),"Draft finished")
	if not failures: check(await unavailable(),"Customer availability finished")
	if is_instance_valid(ui): ui.queue_free()
	await settle()
	print("SHOP DISPLAY ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
