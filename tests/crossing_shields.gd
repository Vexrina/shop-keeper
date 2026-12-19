extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Contract = preload("res://scripts/crossing/crossing_contract.gd")
const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const Craft = preload("res://tests/craft_methods.gd")
const SAVE := "user://crossing_shields_test.json"
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func workshop():
	var game = State.new()
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.level = 3
	game.phase = 1
	game.party_unlocked = true
	game.recruit(game.hero_index("borin"))
	return game

func reload_game(game):
	check(game.save_game(SAVE), "Write shield campaign")
	var loaded = State.new()
	check(loaded.load_game(SAVE), "Read shield campaign")
	return loaded

func click(bench, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = bench.get_global_transform_with_canvas() * (point * bench.size / Vector2(1280,720))
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func test_processing(bench) -> void:
	check(bench.kind == 3 and bench.processing == "standard", "Standard shield remains selectable")
	press(KEY_3)
	check(bench.processing == "light", "Key 3 selects a light shield")
	click(bench, bench.recipe_rect(0).get_center())
	check(bench.kind == 0 and bench.processing == "standard", "Changing recipe clears shield-only processing")
	var draft: Dictionary = bench.export_draft()
	draft.processing = "light"
	bench.restore_draft(draft)
	press(KEY_3)
	check(bench.processing == "standard", "Neither load nor key 3 can create a light sword")
	for kind in 3:
		check(not bench.campaign.craft_reason(kind, 0, "light").is_empty(), "Only shields allow light processing")
	click(bench, bench.recipe_rect(3).get_center())
	for index in 3:
		click(bench, bench.quality_rect(index).get_center())
		check(bench.quality == index and bench.processing == "standard", "Quality controls leave processing unchanged")
		click(bench, bench.processing_rect(index).get_center())
		check(bench.processing == Equipment.SHIELD_PROCESSING[index] and bench.quality == index, "Processing controls leave quality unchanged")
		press(KEY_1)
	press(KEY_2)
	check(bench.processing == "reinforced", "Key 2 selects reinforcement")
	click(bench, bench.processing_rect(2).get_center())

func test_draft(ui) -> void:
	var bench = ui.bench
	var quote: Dictionary = bench.preview()
	var stock := Vector2i(ui.game.iron, ui.game.wood)
	var start_hour: int = ui.game.hours
	check(quote.cost == Vector2i(6,6) and quote.price == 102 and quote.power == 11 and quote.hours == 4, "Q3 light shield has standard costs and stats")
	for i in 3:
		click(bench, bench.tray(i).get_center())
		click(bench, bench.slot(i).get_center())
	press(KEY_2)
	click(bench, bench.processing_rect(0).get_center())
	click(bench, bench.hit_position(0))
	check(bench.stage == "forge" and bench.processing == "light", "Processing locks after assembly")
	ui.navigate_room("workshop")
	ui.trigger("armor_bench")
	check(bench.stage == "forge" and bench.hits[0] == 1, "Returning to the physical bench preserves the first strike")
	ui.game = reload_game(ui.game)
	bench.free()
	ui.bench = null
	ui.refresh()
	bench = ui.bench
	check(bench.kind == 3 and bench.processing == "light" and bench.hits[0] == 1, "Reload keeps the light shield and its first strike")
	check(bench.preview() == quote and Vector2i(ui.game.iron, ui.game.wood) == stock, "The same quote survives reload without any charge")
	for i in [1,2]: click(bench, bench.hit_position(i))
	check(bench.stage == "polish" and not bench.stroke().is_empty(), "Three rivets unlock the boss")
	Craft.finish_work(bench)
	var id: int = ui.game.next_id
	click(bench, Vector2(650,590))
	click(bench, Vector2(650,590))
	var item: Dictionary = ui.game.item_by_id(id)
	check(ui.game.next_id == id + 1 and item.get("processing") == "light" and item.get("visual_variant") == "light", "One real light shield enters stock")
	check(item.get("price") == quote.price and item.get("power") == quote.power, "Finished shield matches the preview")
	check(stock - Vector2i(ui.game.iron, ui.game.wood) == quote.cost and ui.game.hours - start_hour == quote.hours, "Material and time charged once")

func test_ownership(game) -> void:
	var first: int = game.next_id - 1
	game.equip_character("borin", first)
	game = reload_game(game)
	check(Equipment.shield_processing(game.equipment_items("borin")) == "light", "Worn light shield survives reload")
	check(not Contract.first_reason(game, first).is_empty(), "An equipped shield cannot be promised to the son")
	game.unequip_character("borin", "offhand")
	var due: int = game.orders[0].due
	var before: int = game.gold
	Contract.deliver_first(game, first)
	game = reload_game(game)
	var paid: int = game.gold
	Contract.deliver_first(game, first)
	game.sell(first)
	game.equip_character("borin", first)
	check(game.gold == paid and paid == before + Contract.FIRST_PRICE, "First delivery pays once")
	check(game.item_by_id(first).is_empty() and game.equipment_items("borin").is_empty(), "Issued shield cannot be sold, reissued or equipped")
	Contract.second_visit(game)
	Contract.second_visit(game)
	check(game.gold == paid + Contract.DEPOSIT and game.orders[0].due == due, "One deposit leaves regular order deadline intact")
	var iron: int = game.iron
	var id: int = game.next_id
	var sale = reload_game(game)
	for branch in [game, sale]:
		branch.craft(3, 0, "reinforced")
		var item: Dictionary = branch.item_by_id(id)
		check(branch.iron == iron - 3 and item.get("price") == 64 and item.get("power") == 7, "Both branches pay the reinforced price")
	game.equip_character("borin", id)
	game = reload_game(game)
	var gold: int = game.gold
	game.sell(id)
	Contract.deliver_second(game, id)
	check(game.gold == gold and game.crossing.contract.second_shield.is_empty(), "Equipped shield blocks both sales")
	check(Equipment.shield_processing(game.equipment_items("borin")) == "reinforced", "Borin keeps his reinforced shield")
	var buyer: String = sale.current_customer().character_id
	var price: int = sale.sale_quote(sale.item_by_id(id))
	sale.sell(id)
	sale = reload_game(sale)
	sale.sell(id)
	sale.equip_character("borin", id)
	Contract.deliver_second(sale, id)
	check(sale.gold == gold + price and sale.available_items().is_empty() and sale.crossing.contract.second_shield.is_empty(), "A free shield can be sold exactly once")
	var purchases: Array = sale.character(buyer).personal_inventory.filter(func(item): return int(item.id) == id)
	check(purchases.size() == 1 and Equipment.shield_processing(purchases) == "reinforced", "The buyer owns the same shield and its processing")
	Recon.hire_guide(sale)
	check(sale.gold == gold + price - Recon.GUIDE_FEE, "Sale funds the guide")
	check("landing" in Recon.entries(sale.crossing.intel) and "landing" not in Recon.entries(game.crossing.intel), "The guide opens a different approach")
	for branch in [game, sale]:
		var shield: Dictionary = branch.crossing.contract.first_shield
		check(shield.get("id") == first and shield.get("processing") == "light", "Both choices preserve the son's original shield")
	game.unequip_character("borin", "offhand")
	Contract.deliver_second(game, id)
	game = reload_game(game)
	Contract.deliver_second(game, id)
	check(game.gold == paid + Contract.SECOND_PRICE and game.crossing.contract.second_shield.get("id") == id, "Second handover credits only the balance once")

func test_legacy() -> void:
	var game = workshop()
	game.iron = 2
	check(game.craft_reason(3, 0, "light").is_empty() and not game.craft_reason(3, 0, "reinforced").is_empty(), "Two iron suffice for light, not reinforced")
	game.craft(3, 0)
	game.equip_character("borin", game.next_id - 1)
	var data: Dictionary = game.export_data()
	data.version = 6
	data.erase("crossing")
	var copy = State.new()
	check(copy.import_data(JSON.parse_string(JSON.stringify(data))), "Import 0.3 shield")
	check(Equipment.shield_processing(copy.equipment_items("borin")) == "standard", "Old standard shield gains no active ability")
	check(Equipment.shield_processing([{"type_id":"sword", "processing":"reinforced"}]).is_empty(), "Reinforced weapon grants no shield effect")

func run() -> void:
	root.size = Vector2i(1280,720)
	var ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = workshop()
	root.add_child(ui)
	ui.trigger("armor_bench")
	await process_frame
	check(ui.get_global_rect() == Rect2(Vector2.ZERO, Vector2(root.size)), "Shop fills the window without clipping")
	test_processing(ui.bench)
	ui.navigate_room("workshop")
	press(KEY_1)
	ui.navigate_room("bench")
	check(ui.bench.processing == "light", "A hidden bench ignores input")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		for key in [KEY_2, KEY_3]:
			press(key)
			for frame in 4: await process_frame
			await RenderingServer.frame_post_draw
			var path := ProjectSettings.globalize_path("user://crossing_shield_%s.png" % ui.bench.processing)
			print("Capture ", path)
			root.get_texture().get_image().save_png(path)
	test_draft(ui)
	if failures == 0: test_ownership(ui.game)
	test_legacy()
	ui.queue_free()
	await process_frame
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("CROSSING SHIELDS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
