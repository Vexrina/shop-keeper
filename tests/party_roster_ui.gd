extends SceneTree
const Craft = preload("res://tests/craft_methods.gd")
const State = preload("res://tests/helpers/equipped_workshop.gd")
const Art = preload("res://scripts/common/character_art.gd")
const Preview = preload("res://scripts/common/model_preview.gd")
var failures: int = 0
var checks: int = 0
var ui
var capture_images: bool = false

func _initialize() -> void:
	capture_images = "--capture" in OS.get_cmdline_user_args()
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func find_button(node: Node, prefix: String) -> Button:
	if node is Button and node.text.begins_with(prefix): return node
	for child in node.get_children():
		var found: Button = find_button(child, prefix)
		if found: return found
	return null

func held(id: String, grip: String) -> Node3D:
	var stage = ui.find_child("PartyStage",true,false)
	if stage == null or not stage.actors.has(id): return null
	var hand: Node3D = stage.actors[id].find_child(grip,true,false)
	if hand and hand.get_child_count() == 1: return hand.get_child(0)
	return null

func press(prefix: String) -> void:
	for frame in 3: await process_frame
	var control: Button = find_button(ui, prefix)
	check(control != null and not control.disabled, "Available UI action: " + prefix)
	if control == null or control.disabled: return
	var ancestor: Node = control.get_parent()
	while ancestor:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(control)
		ancestor = ancestor.get_parent()
	for frame in 3: await process_frame
	var event := InputEventMouseButton.new()
	event.position = control.get_global_rect().get_center()
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)
	for frame in 3: await process_frame

func capture(name: String) -> void:
	for frame in 4: await process_frame
	if not capture_images or DisplayServer.get_name() == "headless": return
	RenderingServer.force_draw(false)
	var path := "user://party_roster_%s_%s.png" % [RenderingServer.get_current_rendering_method(),name]
	check(root.get_texture().get_image().save_png(path) == OK,"Captured "+name)
	print(ProjectSettings.globalize_path(path))

func craft_ui(kind: int, reinforced: bool = false) -> void:
	ui.navigate_room("bench")
	var bench = ui.bench
	Craft.click(bench,bench.recipe_rect(kind).get_center())
	Craft.click(bench,bench.processing_rect(int(reinforced)).get_center())
	Craft.assemble(bench)
	Craft.finish_work(bench)
	check(bench.kind == kind and bench.stage == "ready", "Mouse crafting reaches finished item")
	Craft.click(bench,bench.TAKE.get_center())

func issue_shield() -> void:
	await press("Свой отряд")
	await press("Борин")
	check(ui.focused_hero == ui.game.hero_index("borin"),"Focus passes to the host without recreating the roster")
	await press("Нанять")
	craft_ui(3,true)
	var shield: int = ui.game.next_id-1
	ui.trigger("party")
	var equip := find_button(ui,"Надеть #%d" % shield)
	check(equip != null and not equip.disabled,"Freshly forged shield is available in the party scene")
	ui.navigate_room("shop")
	ui.selected_item = shield
	ui.modal = "inspect"
	ui.refresh()
	await press("Выдать герою")
	var view = ui.find_child("PartyView",true,false)
	check(view != null and view.selected == "borin","Warehouse selects a compatible hero")
	await press("Надеть #%d" % shield)
	var in_hand := held("borin","OffhandGrip")
	check(in_hand != null and in_hand.get_meta("item_id") == shield and ui.game.character("borin").equipment.offhand == shield,"Same shield in stock, campaign and hand")
	await capture("borin_shield")
	await press("Закрыть")
	check(ui.modal == "" and ui.world_view.walk_active,"Closing returns to the shop")

func run() -> void:
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	root.add_child(ui)
	ui.message_time = 0
	ui.navigate_room("shop")
	await capture("resident_shop")
	ui.trigger("party")
	await capture("first_visit")
	var coins: int = ui.game.gold
	check(ui.game.reputation == 0 and find_button(ui,"В гильдию") != null,"Guild route is visible to a new player")
	await press("Дозор перевала")
	await press("Подготовить контракт: Дозор перевала")
	check(ui.section == 5 and ui.selected_contract_group == 1 and ui.game.gold == coins and ui.game.expeditions.is_empty(),"No fee or departure before the licence")
	# tests/campaign_progression.gd covers the economy without these grants.
	ui.game.phase = 1
	ui.game.party_unlocked = true
	ui.game.gold = 500
	ui.game.iron = 30
	ui.game.wood = 30
	ui.game.workstations.armor = true
	ui.game.learned_recipes.append("shield")
	ui.open_ledger(4)
	await press("Нанять")
	check(ui.game.heroes[0].hired, "Hire button uses the persistent Mira identity")
	check(ui.game.current_customer().id != "mira", "Hired hero does not remain a customer")
	craft_ui(0)
	var first: int = ui.game.next_id - 1
	ui.open_ledger(4)
	await press("Надеть #%d" % first)
	check(ui.game.character("mira").equipment.weapon == first, "UI equips the actual inventory instance")
	craft_ui(1,true)
	var replacement: int = ui.game.next_id - 1
	ui.open_ledger(4)
	await press("Надеть #%d" % replacement)
	check(ui.game.character("mira").equipment.weapon == replacement and ui.game.item_by_id(first).owner_id == "", "UI replacement releases original instance")
	var worn: Array = Art.visual_layers(ui.game.equipment_items("mira"))
	check(worn.size() == 1 and worn[0].item_id == replacement and worn[0].variant == "reinforced", "Renderer consumes real equipped variant")
	var axe := held("mira","WeaponGrip")
	check(axe != null and axe.get_meta("item_id") == replacement and axe.get_meta("visual_variant") == "reinforced","Reinforced axe is held by Mira in the group scene")
	await capture("roster_equipped")
	root.size = Vector2i(960,540)
	await capture("roster_small")
	root.size = Vector2i(1280,720)
	var serialized: String = JSON.stringify(ui.game.export_data())
	var restored = State.new()
	check(restored.import_data(JSON.parse_string(serialized)), "UI campaign round trip imports")
	ui.game = restored
	ui.open_ledger(4)
	await press("Снять")
	check(held("mira","WeaponGrip") == null,"Removed from Mira's hand")
	check(ui.game.character("mira").equipment.weapon == -1 and Art.visual_layers(ui.game.equipment_items("mira")).is_empty(), "UI removal also removes visual layer")
	ui.navigate_room("shop")
	ui.selected_item = replacement
	ui.modal = "inspect"
	ui.refresh()
	await press("Предложить покупателю")
	check(ui.game.available_items().filter(func(item): return int(item.id) == replacement).is_empty(), "UI sale removes the released item from workshop stock")
	ui.open_ledger(4)
	await press("Отпустить из отряда")
	check(not ui.game.heroes[0].hired, "UI dismissal makes roster editable")
	# Same resident data and equipment in shop and roster views.
	ui.game.visitor = {"character_id":"runa","kind":1,"budget":100,"preference":""}
	ui.navigate_room("shop")
	await capture("runa_shop")
	ui.open_ledger(4)
	await press("Готовые группы")
	await capture("ready_residents")
	var runa := held("runa","WeaponGrip")
	check(runa != null and runa.get_meta("item_id") == ui.game.character("runa").equipment.weapon,"Ready roster uses the same resident's real gear as the shop")
	await press("Дозор перевала")
	check(find_button(ui,"Подготовить контракт: Дозор перевала") != null,"Second group's contract action")
	await press("Руна")
	check(find_button(ui,"Подготовить контракт: Серые плащи") != null,"First group's contract action")
	await capture("runa_roster")
	check(Art.identity_look("mira") != Art.identity_look("borin") and Art.identity_look("runa") != Art.identity_look("mira"), "Resident silhouettes and palettes are distinct")
	await issue_shield()
	# Full sheet verifies each type/variant and simultaneous layers at two supported sizes.
	ui.queue_free()
	await process_frame
	var sheet := Control.new()
	root.add_child(sheet)
	for i in 12:
		var portrait := Preview.new()
		var id: String = str(Art.LOOKS.keys()[i])
		portrait.person = restored.character(id)
		portrait.position = Vector2((i % 6) * 210, int(i / 6) * 350)
		portrait.size = Vector2(200,280)
		portrait.equipment = [{"id":100+i,"type_id":["sword","axe","staff"][i%3],"material_id":"iron","visual_variant":"reinforced" if i%2 else "standard","quality":i%3}, {"id":200+i,"type_id":"shield","visual_variant":"reinforced" if i%2 else "standard","quality":i%3}]
		sheet.add_child(portrait)
		var name_label := Label.new()
		name_label.text = str(restored.character(id).name)
		name_label.position = portrait.position + Vector2(70,280)
		sheet.add_child(name_label)
	await capture("resident_equipment_sheet")
	sheet.queue_free()
	print("PARTY ROSTER UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
