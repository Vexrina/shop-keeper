extends SceneTree
const State = preload("res://scripts/campaign_state.gd")
const Art = preload("res://scripts/character_art.gd")
const Preview = preload("res://scripts/model_preview.gd")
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

func find_portrait(node: Node, id: String) -> Control:
	if node.get_script() == Preview and str(node.person.get("id","")) == id: return node
	for child in node.get_children():
		var found: Control = find_portrait(child,id)
		if found: return found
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
	if not capture_images: return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://screenshots/three_d_%s.png" % name)

func bench_click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	ui.bench._gui_input(event)
	event.pressed = false
	ui.bench._gui_input(event)

func craft_ui(kind: int, reinforced: bool = false) -> void:
	ui.navigate_room("bench")
	ui.bench.reset_recipe(kind)
	bench_click(Vector2(620 if reinforced else 320,200))
	for index in 3:
		bench_click(ui.bench.tray(index).get_center())
		bench_click(ui.bench.slot(index).get_center())
	for index in 3: bench_click(ui.bench.hit_position(index))
	for point in ui.bench.patches.duplicate(): bench_click(point)
	check(ui.bench.stage == "ready", "Mouse crafting reaches finished item")
	bench_click(Vector2(650,585))

func run() -> void:
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	ui.save_enabled = false
	ui.game = State.new()
	ui.message_time = 0
	ui.navigate_room("shop")
	await capture("resident_shop")
	# Isolated UI fixture; the unassisted economy is verified by iteration3_campaign.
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
	await capture("roster_equipped")
	root.size = Vector2i(960,540)
	await capture("roster_small")
	root.size = Vector2i(1280,720)
	var serialized: String = JSON.stringify(ui.game.export_data())
	var restored = State.new()
	check(restored.import_data(JSON.parse_string(serialized)), "UI campaign round trip imports")
	ui.game = restored
	ui.open_ledger(4)
	await press("Снять: Оружие")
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
	var runa: Control = find_portrait(ui,"runa")
	check(runa != null and Art.visual_layers(runa.equipment) == Art.visual_layers(ui.game.equipment_items("runa")), "Ready roster uses the same resident and real gear as shop")
	if runa:
		var ancestor: Node = runa.get_parent()
		while ancestor:
			if ancestor is ScrollContainer: ancestor.ensure_control_visible(runa)
			ancestor = ancestor.get_parent()
		await capture("runa_roster")
	check(Art.identity_look("mira") != Art.identity_look("borin") and Art.identity_look("runa") != Art.identity_look("mira"), "Resident silhouettes and palettes are distinct")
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
	print("ITERATION3 ROSTER UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
