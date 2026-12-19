extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
const Craft = preload("res://tests/craft_methods.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func find_button(node: Node, prefix: String) -> Button:
	if node is Button and node.text.begins_with(prefix): return node
	for child in node.get_children():
		var found := find_button(child,prefix)
		if found: return found
	return null

func manual_craft(ui, kind: int, reinforced: bool = false, quality := 0) -> void:
	ui.navigate_room("bench")
	var bench = ui.bench
	Craft.click(bench,bench.recipe_rect(kind).get_center())
	Craft.click(bench,bench.quality_rect(quality).get_center())
	if reinforced: Craft.click(bench,bench.processing_rect(1).get_center())
	Craft.assemble(bench)
	Craft.finish_work(bench)
	check(bench.stage == "ready","Mouse crafting reaches the ready state")
	Craft.click(bench,bench.TAKE.get_center())

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://screenshots/workshop_unlocks_%s.png" % name)

func run() -> void:
	root.size = Vector2i(1280,720)
	var state = State.new()
	var start_gold: int = state.gold
	state.craft(3,0)
	check(state.items.is_empty() and state.gold == start_gold,"Locked shield cannot be crafted directly")
	preload("res://tests/helpers/story_start.gd").prepare_armor(state)
	var level: int = state.level
	check(state.craft_reputation >= 3 and state.orders_completed == 3,"Three varied orders build craft and trading history")
	check(state.workstation_reason("armor") == "","Starting orders finance and unlock the first new station")
	var before: int = state.gold
	state.unlock_workstation("armor")
	check(state.workstations.armor and state.recipe_available(3) and state.gold == before-90,"Armor station unlocks independently of quality")
	check(state.level == level,"Station does not grant quality levels")
	check(int(state.orders[0].kind) == 3,"The unlocked shield introduces an achievable new order")
	MarketVisit.stock(state,"iron",3)
	MarketVisit.stock(state,"wood",2)
	var old_iron: int = state.iron
	state.craft(3,0,"reinforced")
	var shield: Dictionary = state.item_by_id(state.next_id-1)
	check(int(shield.power) == int(State.RECIPES[3].power)+2 and shield.processing == "reinforced","Processing changes the actual resulting item")
	check(state.iron == old_iron-int(State.RECIPES[3].iron)-1,"Processing consumes its quoted extra iron once")
	before = state.gold
	state.sell(int(shield.id),true)
	check(state.gold > before and state.orders_completed == 4,"The first shield order is sold profitably")
	check(state.save_game("user://workshop_unlocks_test.json"),"Workshop save writes to disk")
	var copy = State.new()
	check(copy.load_game("user://workshop_unlocks_test.json") and copy.workstations.armor and copy.recipe_available(3),"Disk reload preserves station and learned recipes")
	DirAccess.remove_absolute("user://workshop_unlocks_test.json")
	var legacy: Dictionary = state.export_data()
	legacy.version = 2
	for key in State.SOCIAL_KEYS + State.WORKSHOP_KEYS: legacy.erase(key)
	legacy.level = 3
	check(copy.import_data(legacy) and copy.level == 3 and copy.workstations.armor,"Legacy mastery is preserved and grants the first station")
	var ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	preload("res://tests/helpers/story_start.gd").house(ui.game)
	root.add_child(ui)
	ui.navigate_room("bench")
	await process_frame
	ui.bench.place_part(0,ui.bench.slot(0).get_center())
	ui.store_manual_draft()
	var draft_copy = State.new()
	check(draft_copy.import_data(JSON.parse_string(JSON.stringify(ui.game.export_data()))),"Manual draft serializes with the campaign")
	check(draft_copy.iron == 12 and draft_copy.items.is_empty(),"Unfinished manual work reserves no materials")
	ui.bench.queue_free()
	ui.bench = null
	await process_frame
	ui.game = draft_copy
	ui.refresh()
	check(ui.bench.kind == 1 and ui.bench.placed[0] and ui.bench.stage == "forge","Loaded axe draft restores the placed head")
	# A fresh player completes the whole opening through real controls, without grants.
	ui.game = State.new()
	preload("res://tests/helpers/story_start.gd").house(ui.game)
	ui.bench.queue_free()
	ui.bench = null
	await process_frame
	ui.navigate_room("shop")
	ui.trigger("customer")
	await capture("customer")
	for i in 3:
		if i == 1:
			preload("res://tests/helpers/story_start.gd").install(ui.game,"bellows")
			ui.trigger("upgrade")
			find_button(ui,"Улучшить мастерскую").pressed.emit()
		manual_craft(ui,int(ui.game.orders[0].kind),false,1 if i == 1 else 0)
		ui.navigate_room("shop")
		ui.trigger("orders")
		var deliver := find_button(ui,"Передать ")
		check(deliver != null and not deliver.disabled,"Order delivery is available through the board")
		if deliver: deliver.pressed.emit()
	ui.navigate_room("workshop")
	ui.trigger("upgrade")
	await capture("unlock")
	var unlock := find_button(ui,"Установить бронный верстак")
	check(unlock != null and not unlock.disabled,"Three varied commissions enable the station button")
	if unlock: unlock.pressed.emit()
	check(ui.game.workstations.armor,"The station is unlocked through the actual interface")
	ui.navigate_room("workshop")
	await capture("armor_station")
	ui.trigger("armor_bench")
	check(ui.bench.kind == 3,"The new physical station selects the shield recipe")
	manual_craft(ui,3,true)
	check(ui.game.items.size() == 1 and ui.game.items[0].processing == "reinforced","Manual shield keeps the selected processing")
	ui.navigate_room("bench")
	ui.bench.reset_recipe(3)
	await capture("shield_bench")
	ui.navigate_room("shop")
	ui.trigger("orders")
	await capture("shield_order")
	var deliver := find_button(ui,"Передать Щит")
	check(deliver != null,"The new item can be delivered through the order board")
	if deliver: deliver.pressed.emit()
	check(ui.game.orders_completed == 4,"The UI opening completes the fourth commission")
	# Refusal preserves a finished draft and displays the reason on the bench itself.
	ui.navigate_room("bench")
	ui.bench.stage = "ready"
	ui.game.iron = 0
	ui.bench.take_item()
	check(ui.bench.stage == "ready" and ui.game.manual_draft.get("stage") == "ready","Failed take preserves the finished manual draft")
	check("материал" in ui.bench.instruction,"Failed take explains the refusal on the crafting surface")
	ui.queue_free()
	await process_frame
	print("WORKSHOP UNLOCKS: %d checks, %d failures; progression day %d, gold %d" % [checks,failures,int(state.hours/24)+1,state.gold])
	quit(0 if failures == 0 else 1)
