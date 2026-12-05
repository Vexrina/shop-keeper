extends Control
## The primary interface is a room. Books and maps are opened through objects in it.

const State = preload("res://scripts/campaign_state.gd")
const Ledger = preload("res://scripts/ledger.gd")
const Bench = preload("res://scripts/craft_bench.gd")
const ModelPreview = preload("res://scripts/model_preview.gd")
const ShopWorld = preload("res://scripts/walking_world.gd")
const INK = Color("382b20")
const CREAM = Color("ecddbd")
const GOLD = Color("d5b375")
var game = State.new()
var scene: String = "workshop"
var modal: String = ""
var overview_return: String = ""
var section: int = 0
var selected_contract_group: int = -1
var roster_mode: String = "own"
var hover: int = -1
var pointer := Vector2.ZERO
var drag_item: int = -1
var selected_item: int = -1
var save_enabled: bool = true
var message: String = "Утро в новой мастерской. Осмотритесь и подойдите к верстаку."
var message_time: float = 12.0
var animation_time: float = 0.0
var bench: Control
var sound: AudioStreamPlayer
var world_view: SubViewport
var reveal_hotspots: bool = false
var input_paused: bool = false
var return_location: String = "workshop"
var aim: Dictionary = {}

func _ready() -> void:
	game.load_game()
	if game.has_event(): modal = "ledger"; section = 5
	elif game.phase == 4: modal = "ledger"; section = 0
	world_view = ShopWorld.new()
	world_view.customer_arrived.connect(func():
		if modal == "customer": refresh.call_deferred())
	add_child(world_view)
	sound = AudioStreamPlayer.new()
	sound.volume_db = -16
	add_child(sound)
	restore_spatial_state()
	setup_theme()
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(save_and_exit)
	resized.connect(refresh)
	refresh()

func setup_theme() -> void:
	var parchment := Theme.new()
	parchment.default_font_size = 17
	parchment.set_color("font_color","Label",INK)
	parchment.set_color("font_color","Button",INK)
	parchment.set_color("font_disabled_color","Button",Color("99886e"))
	for state in ["normal","hover","pressed","disabled","focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("d2b786") if state == "normal" else Color("e8d5a7")
		if state == "disabled": style.bg_color = Color("c3b18d")
		style.border_color = Color("997746")
		style.set_border_width_all(1)
		style.set_corner_radius_all(2)
		style.content_margin_left = 16
		style.content_margin_right = 16
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		parchment.set_stylebox(state,"Button",style)
	theme = parchment

func scaled_rect(rect: Rect2) -> Rect2:
	return Rect2(rect.position * size / Vector2(1280,720), rect.size * size / Vector2(1280,720))

func local_point(position: Vector2) -> Vector2:
	return position / size * Vector2(1280,720)

func room_hotspots() -> Array:
	return world_view.hotspots(game) if world_view and is_instance_valid(world_view) else []

func navigate_room(destination: String) -> void:
	if destination == "shop": destination = "workshop" # Legacy UI alias; the sales floor is now physically connected.
	if destination == "bench" and scene in ["workshop","shop"]: return_location = scene
	store_manual_draft()
	input_paused = false
	if scene == "bench" and bench and is_instance_valid(bench) and bench.stage not in ["assembly","finished"]:
		message = "Незавершённая работа останется на верстаке."
	scene = destination
	modal = ""
	hover = -1
	play_sound("page")
	refresh()

func open_ledger(index: int) -> void:
	section = index
	modal = "ledger"
	play_sound("page")
	refresh()

func navigate(index: int) -> void:
	# Compatibility with the scene tests and physical book links.
	match index:
		1: navigate_room("bench")
		2: navigate_room("shop")
		_: open_ledger(index)

func act(result: String) -> void:
	message = result
	message_time = 10
	store_spatial_state()
	if save_enabled and not game.save_game(): message += " Не удалось записать сохранение."
	if modal == "battle" and game.battle.is_empty(): modal = "ledger"; section = 5
	if game.has_event():
		modal = "ledger"
		section = 5
	elif game.phase == 4:
		modal = "ledger"
		section = 0
	refresh()

func trigger(id: String) -> void:
	match id:
		"armor_bench":
			if game.recipe_available(3):
				navigate_room("bench")
				bench.reset_recipe(3)
		"bench":
			if State.Apprentice.bench_reserved(game,"weapon"): modal = "upgrade"; refresh()
			else: navigate_room(id)
		"workshop","shop": navigate_room(id)
		"inventory","orders","customer","upgrade","ironworks","timberyard","bakery":
			modal = id
			play_sound("page")
			refresh()
		"party": open_ledger(4)
		"city": open_ledger(3)
		"map": open_ledger(5)
		"journal": open_ledger(0)
		"wait": act(game.wait_hours(6))
		"event": open_ledger(5)
		"zone0","zone1","zone2": open_ledger(5)

func refresh() -> void:
	if not is_inside_tree(): return
	for child in get_children():
		if child == sound or child == bench or child == world_view: continue
		remove_child(child)
		child.queue_free()
	if bench and is_instance_valid(bench): bench.visible = scene == "bench" and modal == ""
	if scene == "bench" and (not bench or not is_instance_valid(bench)):
		bench = Bench.new()
		bench.campaign = game
		bench.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bench.max_quality = game.level
		bench.available_recipes = game.available_recipes()
		bench.restore_draft(game.manual_draft)
		bench.completed.connect(finish_craft)
		bench.draft_changed.connect(store_manual_draft)
		bench.sound_requested.connect(play_sound)
		add_child(bench)
	if bench and is_instance_valid(bench):
		bench.max_quality = game.level
		bench.available_recipes = game.available_recipes()
		bench.visible = scene == "bench" and modal == ""
		if scene == "bench" and bench.stage == "finished" and game.can_act(): bench.reset_recipe(bench.kind)
	world_view.show_location(scene,game)
	management_toolbar()
	stock_previews()
	if not game.battle.is_empty():
		modal = "battle"
		var board := preload("res://scripts/tactical_board.gd").new()
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.bind(game.battle)
		board.changed.connect(save_battle)
		board.save_requested.connect(save_battle)
		board.finished.connect(func(result): act(game.finish_battle(result)))
		add_child(board)
	elif modal != "": show_modal()
	sync_walk_input()
	queue_redraw()

func save_battle() -> void:
	if save_enabled and game.battle.get("outcome","") == "": game.save_game()

func finish_craft(kind: int, quality: int) -> void:
	var reason: String = game.craft_reason(kind,quality,bench.processing)
	if reason != "":
		message = reason + " Работа остаётся на верстаке."
		bench.stage = "ready"
		bench.instruction = message
		bench.queue_redraw()
		store_manual_draft()
		message_time = 10
		queue_redraw()
		return
	play_sound("done")
	game.manual_draft = {}
	act(game.craft(kind,quality,bench.processing))

func management_toolbar() -> void:
	if modal != "" or not input_paused or not world_view.is_walking(): return
	var panel := PanelContainer.new()
	panel.position = scaled_rect(Rect2(430,250,420,150)).position
	panel.size = scaled_rect(Rect2(430,250,420,150)).size
	add_child(panel)
	var body := VBoxContainer.new()
	panel.add_child(body)
	label(body,"Лавка · управление приостановлено",20)
	button(body,"Заказы и склад · J",toggle_overview)
	button(body,"Продолжить · Esc",func(): input_paused = false; refresh())

func stock_previews() -> void:
	pass # Inventory is opened at a physical warehouse, not from a remote toolbar.

func sync_walk_input() -> void:
	if not world_view: return
	world_view.set_active(modal == "" and not input_paused)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if world_view.walk_active else Input.MOUSE_MODE_VISIBLE

func interact() -> bool:
	if modal != "" or input_paused or not world_view.is_walking(): return false
	var target: Dictionary = world_view.aimed_interaction(game)
	if target.is_empty(): return false
	trigger(str(target.id))
	return true

func store_spatial_state() -> void:
	if world_view: game.spatial_state = world_view.export_pose_state(scene,return_location)

func save_and_exit() -> void:
	store_spatial_state()
	if bench and is_instance_valid(bench): game.manual_draft = bench.export_draft()
	if save_enabled: game.save_game()
	get_tree().quit()

func restore_spatial_state() -> void:
	if game.spatial_state.is_empty(): return
	world_view.restore_pose_state(game.spatial_state)
	scene = str(game.spatial_state.get("room","workshop"))
	if scene not in ["workshop","bench"]: scene = "workshop"
	return_location = "workshop"

func store_manual_draft() -> void:
	if not bench or not is_instance_valid(bench): return
	game.manual_draft = bench.export_draft()
	store_spatial_state()
	if save_enabled: game.save_game()

func label(parent: Node, value: String, font_size: int = 18, color: Color = INK) -> Label:
	var control := Label.new()
	control.text = value
	control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control.add_theme_font_size_override("font_size",font_size)
	control.add_theme_color_override("font_color",color)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(control)
	return control

func button(parent: Node, caption: String, callback: Callable, disabled: bool = false) -> Button:
	var control := Button.new()
	control.text = caption
	control.disabled = disabled
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.pressed.connect(callback)
	parent.add_child(control)
	return control

func show_modal() -> void:
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.055,0.04,0.025,0.68)
	add_child(shade)
	var panel := PanelContainer.new()
	var rect: Rect2 = scaled_rect(Rect2(150,65,980,570))
	panel.position = rect.position
	panel.size = rect.size
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("e4d0a6")
	paper.border_color = Color("775736")
	paper.set_border_width_all(5)
	paper.shadow_color = Color(0,0,0,0.55)
	paper.shadow_size = 18
	paper.content_margin_left = 28
	paper.content_margin_right = 28
	paper.content_margin_top = 18
	paper.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel",paper)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",14)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var titles: Dictionary = {"overview":"Заказы и склад", "bakery":"Пекарня", "ironworks":"Дом железоторговца", "timberyard":"Дом лесоторговца", "inventory":"Склад изделий", "orders":"Заказы горожан", "customer":"У прилавка", "upgrade":"Мастерство кузнеца", "inspect":"Осмотр предмета", "ledger":["Письма и поручения","","","Городские дела","Люди и снаряжение","Карта походов и донесения","Летопись"][section]}
	label(header,titles.get(modal,"Записи"),24)
	button(header,"Закрыть  ×",close_modal)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",12)
	if modal in ["upgrade","customer","orders","inspect","overview"]:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(scroll)
		scroll.add_child(body)
	else:
		box.add_child(body)
	match modal:
		"ledger":
			var book := Ledger.new()
			book.embedded = true
			book.load_on_ready = false
			book.save_enabled = false
			book.game = game
			book.page = section
			book.roster_mode = roster_mode
			book.selected_group = selected_contract_group + 1
			book.size_flags_vertical = Control.SIZE_EXPAND_FILL
			book.action_taken.connect(act)
			book.section_requested.connect(navigate)
			book.roster_mode_requested.connect(func(mode: String): roster_mode = mode; refresh())
			book.contract_requested.connect(func(group_index: int):
				selected_contract_group = group_index
				open_ledger(5))
			book.restart_requested.connect(func():
				game = State.new()
				world_view.room_positions.clear()
				world_view.location = ""
				if bench and is_instance_valid(bench):
					remove_child(bench)
					bench.queue_free()
					bench = null
				scene = "workshop"
				modal = ""
				act("Открыта новая мастерская во дворе."))
			body.add_child(book)
			if section == 0: button(body,"Открыть летопись",func(): open_ledger(6))
		"ironworks","timberyard","bakery":
			var resource: String = {"ironworks":"iron","timberyard":"wood","bakery":"food"}[modal]
			var goods: Dictionary = State.GOODS[resource]
			var price: int = game.goods_price(resource)
			label(body,"В кошельке: %d золота · На складе: %d %s" % [game.gold,game.get(resource),goods.name])
			button(body,"Купить %d %s · %d золота · 1 ч" % [goods.amount,goods.name,price],func(): act(game.buy(resource)),not game.can_act() or game.gold < price)
		"overview": overview_panel(body)
		"inventory": inventory_panel(body)
		"orders": order_panel(body)
		"customer": customer_panel(body)
		"upgrade":
			upgrade_panel(body)
			preload("res://scripts/apprentice_panel.gd").populate(body,game,func(): act(str(game.journal.front())))
		"inspect": inspect_panel(body)

func close_modal() -> void:
	modal = overview_return if modal == "overview" else ""
	overview_return = ""
	refresh()

func toggle_overview() -> void:
	if modal == "overview":
		close_modal()
		return
	overview_return = modal
	modal = "overview"
	refresh()

const MATERIAL_NAMES = {"iron":"Железо","wood":"Дерево","food":"Еда","water":"Вода","medicine":"Лекарства","salts":"Соли"}

func item_grid(parent: Node) -> HFlowContainer:
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	parent.add_child(grid)
	return grid

func inventory_slot(grid: Control, title: String, amount: String, material_id: String, kind: int = -1, missing: bool = false) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f3dfb9")
	style.border_color = Color("a64730") if missing else Color("ad9064")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel",style)
	panel.custom_minimum_size.x = 142
	grid.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var icon: Control
	if kind >= 0:
		var weapon := preload("res://scripts/weapon_art.gd").new()
		weapon.kind = kind
		icon = weapon
	else:
		var picture := TextureRect.new()
		picture.texture = load("res://assets/art/materials/%s.svg" % material_id)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon = picture
	icon.custom_minimum_size = Vector2(114,48)
	box.add_child(icon)
	label(box,title,15).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label(box,amount,15,Color("903d2b") if missing else INK).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func material_grid(body: Node) -> void:
	var grid := item_grid(body)
	for key in MATERIAL_NAMES:
		inventory_slot(grid,MATERIAL_NAMES[key],"×%d" % game.get(key),key)

func overview_panel(body: Node) -> void:
	var stock: Array = game.available_items()
	label(body,"Текущие заказы",22)
	if game.orders.is_empty(): label(body,"Сейчас заказов нет.",16)
	for order in game.orders:
		var kind := int(order.kind)
		var count := stock.filter(func(item): return int(item.kind) == kind).size()
		label(body,"%s · Награда от %d золота · Осталось %d ч." % [order.name,order.reward,maxi(0,int(order.due)-game.hours)],17)
		var grid := item_grid(body)
		inventory_slot(grid,State.RECIPES[kind].name,"На складе %d / нужен 1" % count,"",kind,count == 0)
		if count == 0:
			var cost: Vector2i = game.material_cost(kind,0)
			for key in ["iron","wood"]:
				var need := cost.x if key == "iron" else cost.y
				var have: int = game.get(key)
				var amount := "Есть %d / нужно %d" % [have,need]
				if have < need: amount += "\nНе хватает %d" % (need-have)
				inventory_slot(grid,MATERIAL_NAMES[key]+" · Q1",amount,key,-1,have < need)
		else: label(body,"Можно передать готовое изделие.",16)
	label(body,"Материалы и припасы",22)
	material_grid(body)
	for category in ["weapon","armor"]:
		label(body,"Оружие на складе" if category == "weapon" else "Броня на складе",22)
		var counts := {}
		var kinds := {}
		for item in stock:
			if State.RECIPES[int(item.kind)].category == category:
				var title: String = game.item_name(item)
				kinds[title] = int(item.kind)
				counts[title] = int(counts.get(title,0)) + 1
		if counts.is_empty(): label(body,"Пока нет.",16)
		var grid := item_grid(body)
		for title in counts: inventory_slot(grid,title,"×%d" % counts[title],"",kinds[title])

func inventory_panel(body: Node) -> void:
	label(body,"Железо %d · Дерево %d · Еда %d · Вода %d · Лекарства %d · Соли %d" % [game.iron,game.wood,game.food,game.water,game.medicine,game.salts],16)
	if game.available_items().is_empty(): label(body,"Здесь пока нет готовых изделий. Подойдите к сборочному верстаку.")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",12)
	scroll.add_child(grid)
	for item in game.available_items():
		var tile := VBoxContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		var art := ModelPreview.new()
		art.item = item
		art.custom_minimum_size = Vector2(180,70)
		tile.add_child(art)
		button(tile,game.item_name(item),func(): selected_item = int(item.id); modal = "inspect"; refresh())
	if not game.can_act(): label(body,game.blocked_reason(),15)

func order_panel(body: Node) -> void:
	if game.orders.is_empty():
		label(body,"Сделка ещё не завершена.")
		return
	var order: Dictionary = game.orders[0]
	label(body,order.name,23)
	label(body,"Требуется: %s" % State.RECIPES[int(order.kind)].name,25)
	var matching := []
	for item in game.available_items():
		if int(item.kind) == int(order.kind): matching.append(item)
	if matching.is_empty():
		var cost: Vector2i = game.material_cost(int(order.kind),0)
		label(body,"На складе нет изделия. Для обычного Q1 (есть / нужно): железо %d / %d, дерево %d / %d." % [game.iron,cost.x,game.wood,cost.y],16)
		var shortage: String = game.material_shortage(cost)
		label(body,shortage if shortage != "" else "Материалов достаточно.",16)
	var art := ModelPreview.new()
	art.item = {"kind":int(order.kind),"type_id":State.RECIPES[int(order.kind)].id,"visual_variant":"standard"}
	art.custom_minimum_size = Vector2(0,135)
	body.add_child(art)
	label(body,"Награда от %d золота · +2 репутации · Срок: ещё %d ч." % [order.reward, maxi(0,int(order.due)-game.hours)],17)
	button(body,"Вернуться в лавку",func(): modal = ""; refresh())
	for item in matching:
		button(body,"Передать %s · 1 ч" % game.item_name(item),func(): sell_item(int(item.id),true),not game.can_act())

func customer_panel(body: Node) -> void:
	if is_instance_valid(world_view.resident) and world_view.resident.get_meta("route_progress",0.0) < world_view.VISITOR_ROUTE.size()-1:
		label(body,"Посетитель идёт к прилавку.",20)
		return
	var customer: Dictionary = game.current_customer()
	if customer.is_empty():
		label(body,"Сейчас у прилавка никого нет. Доступные жители вернутся после отдыха.",20)
		return
	label(body,"%s · Отношения %d" % [customer.name,customer.relationship],23)
	var portrait := ModelPreview.new()
	portrait.person = customer
	portrait.equipment = game.equipment_items(str(customer.id))
	portrait.custom_minimum_size = Vector2(220,280)
	body.add_child(portrait)
	label(body,", ".join(customer.occupations),16)
	label(body,game.customer_request_text(),18)
	if game.last_customer_reaction != "": label(body,game.last_customer_reaction,16)
	label(body,"Выберите изделие со склада, чтобы предложить его посетителю или передать по заказу.",17)
	button(body,"Показать изделия",func(): modal = "inventory"; refresh())
	if game.phase == 0: label(body,"Стража ищет надёжное оружие. Сдавайте заказы с доски слева, чтобы заработать имя.",17)

func inspect_panel(body: Node) -> void:
	var item: Dictionary = game.item_by_id(selected_item)
	if item.is_empty():
		label(body,"Предмет уже передан другому владельцу.")
		return
	label(body,game.item_name(item),24)
	var art := ModelPreview.new()
	art.item = item
	art.custom_minimum_size = Vector2(0,180)
	body.add_child(art)
	label(body,"Сила %d · Подвиги %d · Предложение %d золота" % [item.power,item.kills,game.sale_quote(item)],18)
	label(body,game.item_material(item),17)
	if not game.current_customer().is_empty():
		button(body,"Предложить покупателю · %d золота · 1 ч" % game.sale_quote(item),func(): sell_item(selected_item),not game.can_act() or game.current_customer().is_empty())
		if not game.orders.is_empty() and int(item.kind)==int(game.orders[0].kind):
			button(body,"Передать по заказу · %d золота · 1 ч" % (int(game.orders[0].reward)+int(item.quality)*15),func(): sell_item(selected_item,true),not game.can_act())
	else:
		button(body,"Выдать герою",func(): open_ledger(4),not game.party_unlocked)
	button(body,"Обработать солями · 1 соль · 2 ч",func(): act(game.treat(selected_item)),not game.can_act() or game.salts < 1 or item.get("treated",false))

func upgrade_panel(body: Node) -> void:
	label(body,"Известность %d · Ремесло %d · Торговля %d" % [game.reputation,game.craft_reputation,game.trade_reputation],19)
	label(body,"Оружейный верстак: мечи, топоры, посохи. Качество и новые рабочие места развиваются отдельно.",17)
	if not game.workstations.armor:
		label(body,"Следующая цель — бронный верстак: щиты",22)
		var reason: String = game.workstation_reason("armor")
		label(body,reason if reason != "" else "Все условия выполнены: можно установить бронный верстак.",16)
		button(body,"Установить бронный верстак · 90 золота · 4 ч",func(): act(game.unlock_workstation("armor")),reason != "")
	else:
		label(body,"Бронный верстак открыт · Рецепт: щит",22)
	label(body,"Уровень мастерства %d из 3" % game.level,26)
	label(body,"Более точный инструмент и хорошая печь открывают следующее качество. На верстаке можно выбрать Q1–Q3; высокое качество требует больше материалов.",19)
	button(body,"Улучшить мастерскую · %d золота · 6 ч" % (game.level*80),func(): act(game.upgrade()),not game.can_act() or game.level>=3 or game.gold < game.level*80)
	button(body,"Вернуться к рабочему месту",func(): modal = ""; refresh())

func sell_item(id: int, as_order: bool = false) -> void:
	var result: String = game.sell(id,as_order)
	play_sound("done")
	modal = "orders" if as_order else ""
	act(result)

func _input(event: InputEvent) -> void:
	if not world_view or not game.battle.is_empty(): return
	if event is InputEventMouseMotion and world_view.walk_active:
		world_view.player.look(event.relative)
		return
	if not event is InputEventKey or not event.pressed or event.echo: return
	if (event.physical_keycode == KEY_P or event.keycode == KEY_P) and (not game.expeditions.is_empty() or not game.trip_reports.is_empty()) and modal == "":
		open_ledger(5)
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_J or event.keycode == KEY_J:
		toggle_overview()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		if modal != "": close_modal()
		elif scene in ["bench","map"]: navigate_room(return_location)
		else: input_paused = not input_paused; refresh()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_E or event.keycode == KEY_E:
		interact()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(world_view):
		input_paused = true
		world_view.set_active(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		call_deferred("refresh")

func _gui_input(event: InputEvent) -> void:
	if modal != "" or world_view.is_walking(): return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = local_point(event.position)
		if Rect2(18,665,280,39).has_point(at): navigate_room(return_location)

func _process(delta: float) -> void:
	animation_time += delta
	if world_view and world_view.walk_active: aim = world_view.aimed_interaction(game)
	else: aim = {}
	message_time = maxf(0,message_time-delta)
	queue_redraw()

func plaque(rect: Rect2, color: Color = Color(0.09,0.075,0.055,0.85)) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(0.65,0.5,0.3,0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	draw_style_box(style,rect)

func caption(value: String, position: Vector2, font_size: int = 17, color: Color = CREAM) -> void:
	draw_string(ThemeDB.fallback_font,position,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func _draw() -> void:
	if not world_view: return
	draw_set_transform(Vector2.ZERO,0,size/Vector2(1280,720))
	draw_texture_rect(world_view.get_texture(),Rect2(0,0,1280,720),false)
	plaque(Rect2(18,16,260,62))
	caption("УГОЛЬ И СЛАВА",Vector2(35,44),22,GOLD)
	var locations: Dictionary = {"workshop":"Лавка и двор", "shop":"Лавка и двор", "bench":"Работа у верстака", "map":"Окрестные дороги"}
	caption(locations.get(scene,"Город"),Vector2(35,65),14)
	plaque(Rect2(818,16,444,50))
	caption("%s    ·    %d золота    ·    Реп. %d" % [game.clock_text(),game.gold,game.reputation],Vector2(835,47),16)
	if modal == "" and game.unread_reports > 0:
		plaque(Rect2(818,70,444,62))
		caption("Новое донесение · P — прочитать",Vector2(835,94),16,GOLD)
		caption(str(game.trip_reports.front()).left(48),Vector2(835,118),15)
	elif modal == "" and not game.expeditions.is_empty():
		var trip: Dictionary = game.next_expedition_report()
		plaque(Rect2(818,70,444,62))
		caption("P · Походы   |   " + game.expedition_name(trip),Vector2(835,94),16,GOLD)
		caption(game.trip_status(trip),Vector2(835,118),16)
	if world_view.is_walking():
		if modal == "" and not input_paused:
			draw_circle(Vector2(640,360),2.5,Color(1,1,1,0.9))
			if not aim.is_empty():
				plaque(Rect2(390,405,500,40))
				caption("E  ·  " + str(aim.name),Vector2(410,432),19,GOLD)
		plaque(Rect2(18,661,890,40))
		caption("WASD — ходьба   Shift — быстрее   Мышь — обзор   E — действие   Esc — курсор   J — заказы и склад",Vector2(30,687),15)
		if message_time > 0:
			plaque(Rect2(18,610,1240,34))
			caption(message.left(135),Vector2(30,633),14)
		return
	if message_time > 0 and scene != "bench":
		plaque(Rect2(20,605,1240,38),Color(0.1,0.08,0.055,0.88))
		caption(message.left(138) + ("…" if message.length()>138 else ""),Vector2(36,630),15)
	elif hover >= 0 and hover < room_hotspots().size() and scene != "bench":
		var hotspot: Dictionary = room_hotspots()[hover]
		plaque(Rect2(430,605,420,37))
		caption(hotspot.name,Vector2(452,630),17,GOLD)
	draw_rect(Rect2(0,653,1280,67),Color(0.075,0.055,0.04,0.96))
	draw_line(Vector2(0,653),Vector2(1280,653),GOLD.darkened(0.5),2)
	plaque(Rect2(18,665,280,39),Color("30261c"))
	caption("Отойти от верстака · Esc",Vector2(30,690),16,GOLD)
	caption("Мышь — работа с предметом   J — заказы и склад",Vector2(335,690),15)

func play_sound(kind: String) -> void:
	if not sound: return
	var duration: float = 0.16 if kind == "hammer" else 0.09
	if kind == "done": duration = 0.32
	var frequency: float = {"hammer":230.0,"place":490.0,"polish":1050.0,"page":330.0,"done":660.0}.get(kind,330.0)
	var samples := PackedByteArray()
	var count: int = int(duration*22050)
	samples.resize(count*2)
	for index in count:
		var t: float = float(index)/22050.0
		var envelope: float = exp(-t*(28 if kind == "hammer" else 16))
		var wave: float = sin(TAU*frequency*t)*0.6 + sin(TAU*frequency*2.76*t)*0.25
		if kind in ["polish","page"]: wave = sin(index*71.13)*sin(index*13.7)*0.2
		var value: int = int(clampf(wave*envelope,-1,1)*20000)
		samples.encode_s16(index*2,value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.data = samples
	sound.stream = stream
	sound.play()
