extends Control

signal action_taken(result: String)
signal section_requested(index: int)
signal contract_requested(group_index: int)
signal crossing_requested(destination: String)
signal story_requested
signal restart_requested
signal roster_mode_requested(mode: String)
signal hero_requested(index: int)

const PartyView = preload("res://scripts/expeditions/party_view.gd")

const State = preload("res://scripts/campaign/campaign_state.gd")
const MapTheme = preload("res://scripts/common/map_theme.gd")
const ExpeditionMap = preload("res://scripts/expeditions/expedition_map.gd")
const CrossingPanel = preload("res://scripts/crossing/crossing_panel.gd")
const Contract = State.Contract
const Siege = State.Siege
const Recon = State.Recon
const LocationArt = preload("res://scripts/common/location_art.gd")
const CharacterArt = preload("res://scripts/common/model_preview.gd")
const ItemArt = preload("res://scripts/common/model_preview.gd")
const INK = Color("392b1e")
const MUTED = Color("79664c")
const GOLD = Color("805124")
const RED = Color("a2482f")
const GREEN = Color("51673f")
const SAVE_WARNING := "Сохранение не загрузилось. Автосохранение отключено. Начать заново можно в летописи."
var game = State.new()
var page: int = 0
var recipe: int = 0
var quality: int = 0
var processing: String = "standard"
var planning := false
var local_map := false
var selected_zone: int = 0
var selected_group: int = 0
var selected_purpose: int = 0
var packed_food: int = 8
var packed_water: int = 8
var packed_medicine: int = 1
var content: VBoxContainer
var message: String = "Новая лавка во дворе. Начните с ковки и заказов."
var save_enabled: bool = true
var embedded: bool = false
var load_on_ready: bool = true
var roster_mode: String = "own"
var preferred_item: int = -1
var focused_hero: int = -1

func _ready() -> void:
	if load_on_ready: game.load_game()
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 16
	ui_theme.set_color("font_color", "Label", INK)
	ui_theme.set_color("font_color", "Button", INK)
	ui_theme.set_color("font_hover_color", "Button", GOLD)
	ui_theme.set_color("font_disabled_color", "Button", Color("715c40"))
	ui_theme.set_color("font_pressed_color", "Button", INK)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("d9c397") if state == "normal" else Color("eddbb2")
		if state == "disabled": style.bg_color = Color("c5b48f")
		style.border_color = Color("ad9264") if state != "focus" else GOLD
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 9
		style.content_margin_bottom = 9
		ui_theme.set_stylebox(state, "Button", style)
	theme = ui_theme
	render()

func text(parent: Node, value: String, font_size: int = 16, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func button(parent: Node, caption: String, action: Callable, disabled: bool = false, hint: String = "") -> Button:
	var control := Button.new()
	control.text = caption
	control.disabled = disabled
	control.tooltip_text = hint
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.pressed.connect(action)
	parent.add_child(control)
	return control

func row(parent: Node) -> HBoxContainer:
	var control := HBoxContainer.new()
	control.add_theme_constant_override("separation", 12)
	parent.add_child(control)
	return control

func flow(parent: Node) -> HFlowContainer:
	var control := HFlowContainer.new()
	control.add_theme_constant_override("h_separation", 8)
	control.add_theme_constant_override("v_separation", 8)
	parent.add_child(control)
	return control

func card(parent: Node, accent: bool = false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e8d2a4") if accent else Color("ecdab7")
	style.border_color = Color("9c8252") if accent else Color("b59c71")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 15
	style.content_margin_bottom = 15
	panel.add_theme_stylebox_override("panel", style)
	if embedded and page == 5: panel.theme = theme
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	return box

func heading(title: String, subtitle: String) -> void:
	text(content, title, 29, GOLD)
	text(content, subtitle, 16, MUTED)

func act(result: String) -> void:
	if embedded:
		action_taken.emit(result)
		return
	message = result
	if save_enabled and not game.save_game(): message += "  Не удалось записать сохранение."
	if game.has_event(): page = 5
	elif game.phase == 4: page = 6
	render()

func navigate(index: int) -> void:
	if embedded:
		section_requested.emit(index)
		return
	page = index
	render()

func illustration(location: int) -> void:
	var art := LocationArt.new()
	art.location = location
	art.zones = game.zones
	art.phase = game.phase
	content.add_child(art)

func confirm_restart() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Новая кампания"
	dialog.dialog_text = "Начать новую кампанию? Текущее сохранение будет заменено."
	dialog.ok_button_text = "Начать заново"
	dialog.cancel_button_text = "Отмена"
	dialog.confirmed.connect(func():
		if embedded:
			restart_requested.emit()
			return
		game = State.new()
		quality = 0
		page = 0
		act("Открыта новая лавка во дворе."))
	add_child(dialog)
	dialog.popup_centered()

func render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if embedded:
		render_embedded()
		return
	var background := ColorRect.new()
	background.color = Color("141e1a")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var outer := row(margin)
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = 185
	sidebar.add_theme_constant_override("separation", 10)
	outer.add_child(sidebar)
	text(sidebar, "УГОЛЬ\nИ СЛАВА", 28, GOLD)
	text(sidebar, "КАЛАЙОН  /  " + str(ProjectSettings.get_setting("application/config/version","")), 13, MUTED)
	var separator := HSeparator.new()
	sidebar.add_child(separator)
	var titles: Array = ["01   Кампания", "02   Мастерская", "03   Торговля", "04   Город", "05   Отряды", "06   Экспедиции", "07   Летопись"]
	for index in titles.size():
		var tab := button(sidebar, titles[index], navigate.bind(index))
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if index == page: tab.add_theme_color_override("font_color", GOLD)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(spacer)
	text(sidebar, "Мастерская\nРемесло · торговля · дороги", 13, MUTED)
	var shell := VBoxContainer.new()
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.add_theme_constant_override("separation", 12)
	outer.add_child(shell)
	var top := card(shell)
	var headline := row(top)
	text(headline, game.clock_text(), 20, GOLD)
	text(headline, State.PHASES[game.phase], 18, GREEN)
	text(top, "Золото %d   /   Железо %d   Дерево %d   Соли %d   /   Известность %d · Ремесло %d · Торговля %d" % [game.gold, game.iron, game.wood, game.salts, game.reputation, game.craft_reputation, game.trade_reputation], 16)
	var actions := flow(top)
	button(actions, "Отдохнуть · 1 ч", func(): act(game.wait_hours(1)), not game.can_act())
	button(actions, "6 ч", func(): act(game.wait_hours(6)), not game.can_act())
	button(actions, "24 ч", func(): act(game.wait_hours(24)), not game.can_act())
	if not game.work.is_empty():
		button(actions, "Продолжить дело · %d ч" % game.work.remaining if int(game.work.remaining) > 0 else "Завершить дело", func(): act(game.continue_work()), game.has_event())
	if game.has_event(): button(actions, "! Донесение с дороги", navigate.bind(5))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	scroll.add_child(content)
	match page:
		0: campaign()
		1: workshop()
		2: shop()
		3: city()
		4: party()
		5: expeditions_page()
		6: logbook()
	var footer := card(shell)
	var notice := SAVE_WARNING if game.save_blocked() else message
	var toast := text(footer, notice, 15, GOLD)
	toast.max_lines_visible = 2
	toast.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	toast.tooltip_text = notice
	if not game.save_blocked():
		text(footer, "Время идёт только при действиях · Смерть и утрата экипировки постоянны · Автосохранение", 12, MUTED)

func render_embedded() -> void:
	if page == 4:
		party()
		return
	if page == 5:
		var atlas := ExpeditionMap.new()
		add_child(atlas)
		atlas.populate(self)
		return
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	if not game.work.is_empty() and not game.has_event():
		button(content, "Продолжить дело · %d ч" % game.work.remaining if int(game.work.remaining) > 0 else "Завершить прерванное дело", func(): act(game.continue_work()))
	match page:
		0: campaign()
		2: shop()
		3: city()
		6: logbook()

func campaign() -> void:
	heading("Дела мастерской", "Выполняйте просьбы знакомых, развивайте лавку и узнавайте новости с дорог.")
	var stages := flow(content)
	for index in mini(game.phase + 1, State.PHASES.size()):
		button(stages, "%02d  %s" % [index + 1, State.PHASES[index]], func(): pass, index != game.phase)
	var next := card(content, true)
	match game.phase:
		0:
			text(next, "ЗАРАБОТАЙТЕ ИМЯ", 15, GOLD)
			var reason: String = game.license_reason()
			if reason != "": text(next, reason)
			if embedded and game.story.step != "license" and not game.story_marker().is_empty():
				button(next, game.story_marker().label, story_requested.emit)
			button(next, "Получить лицензию · 40 золота · 2 ч", func(): act(game.unlock_expeditions()), reason != "", reason)
			button(next, "К верстаку →", navigate.bind(1))
		1:
			text(next, "ДОРОГИ ОТКРЫТЫ", 15, GOLD)
			text(next, "Готовые группы добывают ресурсы. При репутации 8 можно открыть свой отряд и принять личное поручение мэра.")
			if not game.party_unlocked:
				button(next, "Открыть свой отряд · 60 золота · 2 ч", func(): act(game.unlock_party()), not game.can_act() or game.reputation < 8 or game.gold < 60)
			button(next, "Выбрать готовую группу →", navigate.bind(4))
			if game.personal_done:
				text(next, "Мэр ожидает известий: известность %d/12 · успешные походы %d/2." % [game.reputation, game.completed], 16, GREEN)
				var reason: String = game.war_reason()
				if not reason.is_empty(): text(next,reason)
				button(next, "Принять известие мэра · 2 ч", func(): act(game.start_war()), reason != "", reason)
		2:
			text(next, "УДЕРЖАТЬ НУЖНЫЕ ДОРОГИ", 15, RED)
			text(next, "С начала вторжения прошло %d ч. Обозы и операции задерживают фронт максимум на 36 ч. в каждой зоне. Оккупированную зону ещё можно вернуть; окончательно потерянную — уже нельзя." % (game.hours - game.war_start))
			front_cards(next)
		3:
			siege(next)
		4:
			ending_card(next)
	crossing_record()
	illustration(4)
	var lore := card(content)
	text(lore, "ЗАПИСИ МАСТЕРА", 15, GOLD)
	text(lore, "Снабжайте жителей полезными изделиями. Знакомства и удачные заказы открывают новые возможности мастерской.", 16, MUTED)
	text(lore, "Все цены, пороги и сроки в этой короткой кампании — начальный баланс для проверки игрового цикла.", 13, MUTED)

func workshop() -> void:
	heading("Мастерская", "Рабочее место открывает ассортимент, качество определяет мастерство, а обработка меняет результат.")
	if not game.recipe_available(recipe): recipe = int(game.available_recipes()[0])
	quality = clampi(quality, 0, game.level - 1)
	var forge := card(content, true)
	var recipes := flow(forge)
	for index in State.RECIPES.size():
		button(recipes, State.RECIPES[index].name + (" · закрыто" if not game.recipe_available(index) else ""), func(): recipe = index; render(), not game.recipe_available(index), game.recipe_reason(index))
	var qualities := flow(forge)
	for index in game.level: button(qualities, "Качество %d" % (index + 1), func(): quality = index; render())
	var finishes := flow(forge)
	button(finishes, "Обычная обработка" + (" ✓" if processing == "standard" else ""), func(): processing = "standard"; render())
	button(finishes, "Усиленная обработка" + (" ✓" if processing == "reinforced" else ""), func(): processing = "reinforced"; render())
	var data: Dictionary = State.RECIPES[recipe]
	text(forge, "%s · Q%d" % [data.name, quality + 1], 25)
	text(forge, "Сила %d · Цена от %d золота · %d железа + %d дерева" % [int(data.power) + quality * 3 + (2 if processing == "reinforced" else 0), int(data.price) + quality * 24 + (10 if processing == "reinforced" else 0), int(data.iron) * (quality + 1) + (1 if processing == "reinforced" else 0), int(data.wood) * (quality + 1)], 17, GOLD)
	text(forge, "Усиленная обработка: +1 железо, +2 силы, +10 к базовой цене." if processing == "reinforced" else "Обычная обработка: базовые затраты и характеристики.", 15, MUTED)
	var craft_blocked: String = game.craft_reason(recipe, quality, processing)
	if not craft_blocked.is_empty(): text(forge, craft_blocked, 15, RED)
	button(forge, "Выковать · %d ч" % (game.craft_plan(recipe,quality,processing).hours), func(): act(game.craft(recipe, quality, processing)), not craft_blocked.is_empty(), craft_blocked)
	illustration(0)
	workstation_card(content)
	var mastery := card(content)
	text(mastery, "Мастерство %d / 3" % game.level, 20)
	button(mastery, "Улучшить · %d золота · 6 ч" % (game.level * 80) if game.level < 3 else "Максимальный уровень", func(): act(game.upgrade()), not game.can_act() or game.level >= 3 or game.gold < game.level * 80)
	text(mastery, "Соли Красного источника из дальнего перевала позволяют однократно обработать оружие: +2 силы и +20 к стоимости.", 15, MUTED)
	inventory(false)

func workstation_card(parent: Node) -> void:
	var box := card(parent, true)
	text(box, "РАБОЧИЕ МЕСТА", 15, GOLD)
	text(box, "Оружейный верстак · топоры", 18, GREEN)
	for id in State.Workshop.FITTINGS:
		var part: Dictionary = State.Workshop.FITTINGS[id]
		var status := "установлено" if game.workstations[id] else ("ящик во дворе" if id in game.crates else "рынок · %d зол." % part.cost)
		text(box,"%s · %s · %s" % [part.name,part.product,status],17,GREEN if game.workstations[id] else GOLD)
	if bool(game.workstations.get("armor", false)):
		text(box, "Бронный верстак · открыт: новый ассортимент и заказы", 18, GREEN)
	else:
		text(box, "Бронный верстак · 90 золота · 4 ч", 18)
		text(box, "Нужно: ремесленная репутация 3, два выполненных заказа и знакомый с отношениями 2. Сначала выполняйте доступные оружейные заказы.", 15, MUTED)
		var reason: String = game.workstation_reason("armor")
		text(box, reason if not reason.is_empty() else "Можно обустроить рабочее место", 15, RED if not reason.is_empty() else GREEN)
		button(box, "Открыть бронный верстак · 90 золота · 4 ч", func(): act(game.unlock_workstation("armor")), not reason.is_empty(), reason)

func inventory(trading: bool) -> void:
	text(content, "Свободные предметы", 21)
	if game.available_items().is_empty(): text(card(content), "Склад пуст. Выкуйте предмет или верните оружие героя на склад.", 16, MUTED)
	for item in game.available_items():
		var box := card(content)
		text(box, game.item_name(item), 21)
		var art := ItemArt.new()
		art.item = item
		art.custom_minimum_size = Vector2(120,100)
		box.add_child(art)
		text(box, game.item_material(item), 15, MUTED)
		text(box, "Сила %d · Подвиги %d%s" % [item.power, item.kills, " · Обработано солями" if item.get("treated", false) else ""], 16, GOLD)
		var actions := flow(box)
		if trading:
			var customer: Dictionary = game.current_customer()
			var matches: bool = not customer.is_empty() and int(customer.kind) == int(item.kind)
			button(actions, "Предложить посетителю · %d золота · 1 ч" % game.sale_quote(item), func(): act(game.sell(int(item.id))), not game.can_act() or customer.is_empty(), "Запасное снаряжение: без прироста личных отношений." if not matches else "")
			if not game.orders.is_empty() and int(item.kind) == int(game.orders[0].kind):
				button(actions, "Сдать заказ · %d золота · 1 ч" % game.sale_quote(item, true), func(): act(game.sell(int(item.id), true)), not game.can_act())
		else:
			button(actions, "Обработать · 1 соль · 2 ч", func(): act(game.treat(int(item.id))), not game.can_act() or game.salts < 1 or item.get("treated", false))

func shop() -> void:
	heading("Торговый зал", "Сделка занимает час. Личные отношения растут у заказчика; известность, торговый опыт и доверие групп учитываются отдельно.")
	var visitor := card(content, true)
	var customer: Dictionary = game.current_customer()
	if not customer.is_empty():
		portrait(visitor, str(customer.id))
		text(visitor, "%s · Отношения %d" % [customer.name, customer.relationship], 23, GOLD)
		text(visitor, game.customer_request_text(), 17)
		text(visitor, "Занятия: %s" % ", ".join(customer.occupations), 15, MUTED)
	else: text(visitor, game.customer_request_text())
	if game.last_customer_reaction != "": text(visitor, game.last_customer_reaction,15,MUTED)
	var order := card(content, true)
	text(order, "ДОСКА ЗАКАЗОВ", 15, GOLD)
	if game.orders.is_empty():
		text(order, "Сделка в процессе. Новый заказ появится после её завершения.")
	else:
		var data: Dictionary = game.orders[0]
		text(order, "%s: %s" % [data.name, State.RECIPES[int(data.kind)].name], 23)
		var person: Dictionary = game.character(str(data.get("character_id", "")))
		if not person.is_empty(): text(order, "Личные отношения с заказчиком: %d" % person.relationship, 16, GREEN)
		text(order, "От %d золота · Осталось %d ч. · Просрочка: −2 репутации" % [data.reward, maxi(0, int(data.due) - game.hours)], 16, MUTED)
	illustration(1)
	workstation_card(content)
	inventory(true)

func city() -> void:
	heading("Город", "Снабжение мастерской и просьбы знакомых жителей.")
	var wait := State.Supply.until_open(game.hours)
	if wait:
		text(content,State.Supply.closed_text(),19,GOLD)
		if game.can_act(): button(content,"Ждать открытия · %d ч" % wait,func(): act(game.wait_hours(wait)))
		return
	var merchant := card(content, true)
	text(merchant, "РЫНОК И ПРИПАСЫ", 15, GOLD)
	text(merchant, "На складе: еда %d · вода %d · лекарства %d" % [game.food, game.water, game.medicine], 19)
	text(merchant, "Покупка любой партии занимает 1 ч.%s" % (" Во время войны цены выросли на 5 золота." if game.phase >= 2 else ""), 15, MUTED)
	var goods := flow(merchant)
	for key in State.GOODS:
		var data: Dictionary = State.GOODS[key]
		var price: int = game.goods_price(key)
		button(goods, "%d %s · %d золота" % [data.amount, data.name, price], func(): act(game.buy(key)), not game.can_act() or game.gold < price)
	var quests := card(content)
	text(quests, "ПРОСЬБЫ ГОРОЖАН", 15, GOLD)
	text(quests, "Каждое поручение: 3 ч., +25 золота, +1 репутация, +2 отношения жителей. Жители запомнят вашу помощь.", 15, MUTED)
	for data in [{"id": "residents", "name": "Жители: хлеб для квартала · 4 еды", "resource": "food"}, {"id": "traders", "name": "Торговцы: ремонт повозок · 4 дерева", "resource": "wood"}, {"id": "guard", "name": "Стража: укрепить ворота · 4 железа", "resource": "iron"}]:
		button(quests, ("Выполнено · " if data.id in game.quest_flags else "") + data.name, func(): act(game.town_quest(data.id)), not game.can_act() or data.id in game.quest_flags or int(game.get(data.resource)) < 4)
	if game.party_unlocked and game.phase in [1, 2]:
		var personal := card(content)
		text(personal, "ЛИЧНАЯ ПРОСЬБА МЭРА", 15, GOLD)
		text(personal, "Пропавший гонец. Мэр не хочет огласки: отправить можно только собственный отряд. В экспедициях выберите цель «Спасти гонца» и Степной тракт.")
		text(personal, "Гонец спасён" if game.personal_done else "Доступно своему отряду", 16, GREEN)
		button(personal, "К городским воротам →", navigate.bind(5))
	if game.phase == 2: front_cards(content)

func portrait(parent: Node, character_id: String) -> Control:
	var art := CharacterArt.new()
	art.person = game.character(character_id)
	art.equipment = game.equipment_items(character_id)
	art.custom_minimum_size = Vector2(150, 195)
	parent.add_child(art)
	return art

func party() -> void:
	var scene := PartyView.new()
	if embedded:
		add_child(scene)
	else:
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.add_child(scene)
	scene.populate(self)

func switch_roster(mode: String) -> void:
	roster_mode = mode
	if embedded: roster_mode_requested.emit(mode)
	else: render()

func prepare_contract(group_index: int) -> void:
	selected_group = group_index + 1
	selected_purpose = 0
	if embedded:
		contract_requested.emit(group_index)
	else:
		navigate(5)

func spinner(parent: Node, caption: String, value: int, update: Callable) -> void:
	var box := VBoxContainer.new()
	parent.add_child(box)
	text(box, caption, 14, MUTED)
	var input := SpinBox.new()
	input.min_value = 0
	input.max_value = 32
	input.value = value
	input.custom_minimum_size.x = 95 if embedded and page == 5 else 130
	input.value_changed.connect(update)
	box.add_child(input)

func crossing_record(on_map := false) -> void:
	var orders := Contract.orders_text(game)
	if orders.is_empty(): return
	var contract: Dictionary = game.crossing.contract
	var box := card(content,true)
	var title := row(box)
	text(title,"Донесение · Люди у переправы" if contract.stage == "returned" else "Люди у переправы",21,GOLD)
	if embedded:
		button(title,"К перевозчице",func(): crossing_requested.emit("crossing"))
		if contract.stage == "ready":
			button(title,"Разведка и спасение →",func(): crossing_requested.emit("crossing_map"))
	if contract.stage == "returned":
		text(box,Contract.fates_text(contract.result))
		var details := CrossingPanel.report_details(game,contract.result)
		if not details.is_empty(): text(box,details,15)
		text(box,Contract.repair_text(game),16,GREEN if contract.repaired else RED)
		if Contract.medicine_pending(game): text(box,"Перевозчица просит лекарства для спасённых.",16,GOLD)
		if on_map: box.add_child(State.Region.map_view(game))
	if contract.stage == "away": text(box,Contract.scene_text(game))
	text(box,orders,15)

func wait_for_party() -> void:
	var nearest: Dictionary = game.next_expedition_report()
	if not nearest.is_empty() and game.can_act():
		var duration: int = game.trip_hours(nearest)
		if duration > 0:
			var waypoint: bool = nearest.purpose in [Recon.SCOUT,Recon.RESCUE] and not nearest.returning and nearest.step == 0
			var until := "Ждать до ближайшего пункта пути" if waypoint else "Ждать до ближайшего донесения"
			button(content,"%s · %d ч." % [until,duration],func(): act(game.wait_hours(duration)))

func expeditions_page() -> void:
	for trip in game.expeditions:
		if not trip.event.is_empty(): active_expedition(trip)
	if game.crossing.contract.stage == "returned": crossing_record(true)
	heading("За городскими воротами", "Каждый час работы или отдыха продвигает поход. При ходьбе по лавке время стоит. В пути возможны находки, встречи и бои.")
	wait_for_party()
	for trip in game.expeditions:
		if trip.event.is_empty() and trip.purpose in [Recon.SCOUT,Recon.RESCUE]: active_expedition(trip)
	if game.crossing.contract.stage != "returned": crossing_record()
	if not game.trip_reports.is_empty():
		var reports := card(content,game.unread_reports > 0)
		text(reports,"Донесения с дороги",22,GOLD)
		text(reports,str(game.trip_reports.front()),17)
		var history := VBoxContainer.new()
		reports.add_child(history)
		history.hide()
		if game.trip_reports.size() > 1:
			button(reports,"История донесений · %d" % game.trip_reports.size(),func(): history.visible = not history.visible)
			for entry in game.trip_reports.slice(1): text(history,str(entry),15,MUTED)
		if game.unread_reports > 0:
			button(reports,"Отметить прочитанным",func():
				game.unread_reports = 0
				act("Донесения прочитаны."))
	if game.phase == 0:
		text(card(content), "Загляните под навес за поручительством, затем получите лицензию в гильдии.", 18, GOLD)
		return
	for expedition in game.expeditions:
		if expedition.event.is_empty() and expedition.purpose not in [Recon.SCOUT,Recon.RESCUE]: active_expedition(expedition)
	illustration(4)
	text(content, "Каждые 4 ч. группа расходует 1 еду и 1 воду, в том числе на обратном пути. Без припасов снижается сила; третья проверка без еды или воды приводит к смерти. Лекарства спасают раненого при поражении в бою.", 15, MUTED)
	if game.phase >= 3:
		text(card(content), "Город осаждён. Дальние походы закрыты; возвращающиеся группы ещё расходуют припасы. Оборона — на странице кампании.", 17, RED)
		return
	expedition_setup()

func expedition_setup() -> void:
	var launch := card(content, true)
	if not embedded:
		text(launch, "ПОДГОТОВКА ПОХОДА", 15, GOLD)
		if game.crossing.contract.stage != "returned": launch.add_child(State.Region.map_view(game))
	var choices := OptionButton.new()
	choices.add_item("Собственный отряд · сила %d" % game.party_power())
	for group in game.groups: choices.add_item("%s · %d золота за контракт" % [group.name, group.fee])
	choices.select(selected_group)
	choices.item_selected.connect(func(index): selected_group = index; render())
	launch.add_child(choices)
	var purposes := OptionButton.new()
	var search := embedded and State.Journeys.pending(game,selected_zone)
	purposes.add_item(game.story_marker().label if search else "Добыть ресурсы", 0)
	if not local_map and game.party_unlocked and not game.personal_done: purposes.add_item("Спасти гонца · только свой отряд", 1)
	if not local_map and game.phase == 2:
		purposes.add_item("Оборонительная операция", 2)
		purposes.add_item("Вернуть занятую зону", 3)
	if purposes.get_item_index(selected_purpose) == -1: selected_purpose = 0
	purposes.select(purposes.get_item_index(selected_purpose))
	purposes.item_selected.connect(func(index): selected_purpose = purposes.get_item_id(index); render())
	launch.add_child(purposes)
	purposes.visible = not local_map
	var packing := flow(launch)
	spinner(packing, "Еда / склад %d" % game.food, packed_food, func(value): packed_food = int(value); render())
	spinner(packing, "Вода / склад %d" % game.water, packed_water, func(value): packed_water = int(value); render())
	spinner(packing, "Лекарства / склад %d" % game.medicine, packed_medicine, func(value): packed_medicine = int(value); render())
	var capacity := text(launch, "Груз %d/32 · По 1 еде и воде каждые 4 ч" % [packed_food+packed_water+packed_medicine], 14, MUTED)
	capacity.mouse_filter = Control.MOUSE_FILTER_STOP
	capacity.tooltip_text = "Снабжение в пути доступно у колодца или караванной станции. Третья проверка без еды или воды смертельна."
	if local_map:
		var ferry := card(content)
		text(ferry,"Путь к переправе",21,GOLD)
		ferry_routes(ferry)
		return
	for index in State.ZONES.size():
		if embedded and index != selected_zone: continue
		var zone: Dictionary = State.ZONES[index]
		var status: String = zone_status(index)
		var box := card(content)
		text(box, zone.name if embedded and game.zones[index].control == "friendly" else "%s  /  %s" % [zone.name, status], 22, GOLD if game.zones[index].control == "friendly" else RED)
		if not embedded: text(box, zone.description, 15, MUTED)
		text(box, "%d событий · %d ч. туда + %d ч. обратно · Враг %d · До %d золота, %d железа, %d дерева%s" % [zone.events, zone.hours, int(int(zone.hours) / 2), zone.power, zone.gold, zone.iron, zone.wood, ", 2 соли" if index == 2 else ""], 16)
		var purposes_keys: Array = ["gather", "personal", "defend", "reclaim"]
		var purpose: String = purposes_keys[selected_purpose]
		var reason: String = game.departure_reason(index, selected_group - 1, packed_food, packed_water, packed_medicine, purpose)
		text(box, "Можно отправляться" if reason.is_empty() else reason, 15, GREEN if reason.is_empty() else RED)
		if not embedded and index == 0 and purpose == "gather": ferry_routes(box)
		button(box, "Отправить · подготовка 1 ч", func(): act(game.depart(index, selected_group - 1, packed_food, packed_water, packed_medicine, purpose)), not reason.is_empty(), reason)

func ferry_routes(box: VBoxContainer) -> void:
	for road_id in State.Region.ROAD_IDS:
		var road := State.Region.road(road_id)
		var travel := State.Region.itinerary(road_id)
		var reason: String = game.departure_reason(0,selected_group-1,packed_food,packed_water,packed_medicine,"gather",road_id)
		var hint := State.Region.summary(road_id,game.known_places)
		var risk := "повышенный" if road.enemy_bonus > 0 else "обычный"
		var goods := "железо" if road.loot.has("iron") else "дерево"
		text(box,"%d ч туда и обратно · %s · риск %s" % [travel.total_hours,goods,risk],14,MUTED)
		var send := func(): act(game.depart(0,selected_group-1,packed_food,packed_water,packed_medicine,"gather",road_id))
		button(box,"Отправить · " + road.name,send,not reason.is_empty(),hint).set_meta("road_id",road_id)
		if not reason.is_empty(): text(box,reason,14,RED)

func zone_status(index: int) -> String:
	match str(game.zones[index].control):
		"lost": return "Потеряна окончательно"
		"occupied": return "Занята врагом"
	return "Дорога открыта"

func active_expedition(expedition: Dictionary) -> void:
	var on_map := embedded and page == 5
	var box := content if on_map else card(content, not expedition.event.is_empty())
	var id: int = int(expedition.id)
	if expedition.purpose == "delivery":
		text(box, "Серые плащи → Тилис", 20, MapTheme.GOLD if on_map else GOLD)
		if expedition.event.is_empty():
			text(box,game.trip_status(expedition),17,MapTheme.IVORY if on_map else INK)
		else: event_card(box,expedition)
		return
	var destination: String = State.Region.road(expedition.road_id).name if expedition.has("road_id") else State.ZONES[int(expedition.zone)].name
	text(box, "%s → %s" % [game.expedition_name(expedition), destination], 20, MapTheme.GOLD if on_map else GOLD)
	if not on_map or expedition.event.is_empty():
		text(box,game.trip_status(expedition),17,MapTheme.IVORY if on_map else INK)
	if expedition.purpose in [Recon.SCOUT,Recon.RESCUE]:
		crossing_trip(box,expedition)
		return
	if on_map:
		if expedition.hunger > 0 or expedition.thirst > 0:
			text(box,"Голод %d/3 · Жажда %d/3. Третья проверка смертельна." % [expedition.hunger,expedition.thirst],16,MapTheme.CORAL)
		if not expedition.event.is_empty(): event_card(box,expedition)
		var details := card(box)
		details.get_parent().hide()
		button(box,"Отряд и груз  ·  %d/32" % game.capacity_used(expedition),func(): details.get_parent().visible = not details.get_parent().visible)
		box = details
	text(box,"В пути %d ч · Сила %d" % [expedition.elapsed,game.expedition_power(expedition)],17)
	var control: int = game.control_level(expedition)
	text(box,["Встречи и бои отряд решает самостоятельно.","Встречи и бои отряд решает самостоятельно.","На встречах решаете вы. В боях отряд действует самостоятельно.","На встречах и в боях решение за вами."][control],15,MUTED)
	if expedition.has("last_auto_event"): text(box,"Последняя самостоятельная встреча: %s" % expedition.last_auto_event,15)
	text(box, "Еда %d · Вода %d · Лекарства %d / Железо %d · Дерево %d · Соли %d / Золото %d" % [expedition.food, expedition.water, expedition.medicine, expedition.iron, expedition.wood, expedition.salts, expedition.gold], 15, MUTED)
	if int(expedition.hunger) > 0 or int(expedition.thirst) > 0:
		text(box, "Голод %d/3 · Жажда %d/3. Пополните припасы в точке интереса или возвращайтесь; смерть постоянна." % [expedition.hunger, expedition.thirst], 16, RED)
	if not on_map and not expedition.event.is_empty(): event_card(box, expedition)
	var controls := flow(box)
	button(controls, "Вернуться с текущим грузом", func(): act(game.return_early(id)), expedition.returning or game.control_level(expedition) < 1)
	if game.control_level(expedition) >= 1:
		for key in ["iron", "wood", "food", "water", "medicine", "salts"]:
			if int(expedition[key]) > 0:
				var names: Dictionary = {"iron": "железо", "wood": "дерево", "food": "еду", "water": "воду", "medicine": "лекарство", "salts": "соль"}
				button(controls, "Выбросить %s · 1" % names[key], func(): act(game.discard(id, key)))
		if not expedition.returning and expedition.event.is_empty() and expedition.purpose == "gather" and not State.Journeys.assigned(game,expedition):
			var routes := flow(box)
			for index in State.ZONES.size():
				if index != int(expedition.zone) and game.zones[index].control == "friendly": button(routes, "Цель: %s" % State.ZONES[index].name, func(): act(game.retarget(id, index)))
	else:
		text(box, "Группа пока действует самостоятельно. Успешное возвращение: +1 доверие. При доверии 2 вы сможете менять маршрут и груз.", 14, MUTED)

func crossing_trip(box: Node, trip: Dictionary) -> void:
	var members := PackedStringArray()
	for id in trip.roster_ids: members.append(game.character(id).name)
	text(box,"%s · Еда %d · Вода %d · Лекарства %d" % [", ".join(members),trip.food,trip.water,trip.medicine])
	if trip.purpose == Recon.SCOUT:
		text(box,Recon.QUESTIONS[trip.question] + " Сведения поступят по возвращении.",16,GREEN)
	else:
		var command: Dictionary = trip.order
		var mode := "Ручной бой" if command.mode == "manual" else "Автобой"
		if command.captain_id != "":
			mode += " · Капитан %s · Доверие %d" % [game.character(command.captain_id).name,command.trust]
		text(box,Recon.ENTRIES[trip.entry] + " · " + mode,16,GREEN)
		if command.mode == "auto": text(box,State.Captains.retreat_text(command.retreat),15)
		if trip.has("rescue_result"):
			text(box,Contract.fates_text(trip.rescue_result))
			text(box,"Ящик на пароме." if trip.rescue_result.tools else "Ящик остался на берегу.")
		if not trip.event.is_empty():
			text(box,trip.event.body + " Сын и оба пассажира идут сами. Защитите всех троих. До решения часы остановлены.",17)
			if command.mode == "manual":
				var choices := flow(box)
				button(choices,"Выйти к парому",func(): act(game.resolve_event(trip.id,"tactical")))
				button(choices,"Вернуться без боя",func(): act(game.resolve_event(trip.id,"return")))
			return
	if trip.hunger > 0 or trip.thirst > 0:
		text(box,"Голод %d/3 · Жажда %d/3. Третья проверка смертельна." % [trip.hunger,trip.thirst],16,RED)
	if not trip.returning:
		button(box,"Отозвать отряд · %d ч до дома" % Recon.return_hours(trip),func(): act(game.return_early(trip.id)))

func event_card(parent: Node, expedition: Dictionary) -> void:
	var event: Dictionary = expedition.event
	var id: int = int(expedition.id)
	var on_map := embedded and page == 5
	text(parent,event.title,20,MapTheme.IVORY if on_map else RED)
	var intro: String = event.body
	if on_map and event.kind in ["well","spirit"]: intro = intro.get_slice(".",0) + "."
	text(parent,intro,16,MapTheme.SAGE if on_map else INK)
	var choices := flow(parent)
	match str(event.kind):
		"flood":
			for answer in State.Story.RESPONSES:
				button(choices,State.Story.RESPONSES[answer],func(): act(game.resolve_event(id,answer)),answer == "detour" and game.gold < 25,"Обход спасёт и людей, и зерно." if answer == "detour" else "")
		"battle":
			var tint := MapTheme.IVORY if on_map else MUTED
			text(parent,"Сила %d  ·  Противник %d\nОсторожный бой — враг %d, награда 65%%. При поражении тратится лекарство или погибает боец." % [game.expedition_power(expedition),event.enemy,ceili(float(event.enemy)*0.8)],15,tint)
			button(choices,"Вступить в бой",func(): act(game.resolve_event(id,"tactical")),false,"1 час · 2 железа за победу. Павшие теряют снаряжение.")
			button(choices, "Осторожный бой", func(): act(game.resolve_event(id, "careful")))
			button(choices, "Атаковать", func(): act(game.resolve_event(id, "attack")))
			button(choices, "Обойти и уйти домой", func(): act(game.resolve_event(id, "avoid")))
		"cart":
			button(choices, "Забрать материалы", func(): act(game.resolve_event(id, "salvage")))
			button(choices, "Помочь · 1 еда", func(): act(game.resolve_event(id, "help")), int(expedition.food) < 1)
			button(choices, "Пройти мимо", func(): act(game.resolve_event(id, "pass")))
		"well":
			button(choices, "+4 еды, +4 воды · 10 золота", func(): act(game.resolve_event(id, "refill")), game.gold < 10 or game.capacity_used(expedition) > 24)
			button(choices, "Продолжить без пополнения", func(): act(game.resolve_event(id, "pass")))
		"spirit":
			button(choices, "Дар · 1 еда за 2 лекарства", func(): act(game.resolve_event(id, "gift")), int(expedition.food) < 1 or game.capacity_used(expedition) > 31)
			button(choices, "Пройти мимо", func(): act(game.resolve_event(id, "pass")))
	if not on_map: text(parent, "После решения продолжите прерванное дело кнопкой вверху. Время до решения не движется.", 14, GOLD)

func front_cards(parent: Node) -> void:
	if game.phase != 2: return
	for index in State.ZONES.size():
		var data: Dictionary = game.zones[index]
		var zone: Dictionary = State.ZONES[index]
		var box := card(parent)
		text(box, "%s · %s" % [zone.name, zone_status(index)], 20, GOLD)
		var age: int = game.hours - game.war_start
		text(box, "До оккупации: %d ч. · До окончательной потери: %d ч. · Задержка: %d/36 ч." % [maxi(0, int(data.fall_at) + int(data.delay) - age), maxi(0, int(zone.fall) + 54 - age), data.delay], 15, MUTED)
		var actions := flow(box)
		button(actions, "Обоз · 3 железа + 4 еды · 4 ч", func(): act(game.supply_zone(index)), not game.can_act() or data.control != "friendly" or int(data.delay) >= 36 or game.iron < 3 or game.food < 4)
		button(actions, "Назначить операцию →", navigate.bind(5), data.control == "lost")

func siege(parent: Node) -> void:
	if game.phase != 3: return
	text(parent, "КАЛАЙОН В ОСАДЕ", 16, RED)
	if not game.expeditions.is_empty():
		text(parent, "Отряды возвращаются к воротам. Оставшееся время видно на карте.", 16, GOLD)
		return
	if game.siege_round < Siege.LINES.size():
		text(parent, "Рубеж %d/3 · %s" % [game.siege_round + 1, Siege.LINES[game.siege_round]], 24, GOLD)
		text(parent, "Враг %d · Отряд с поддержкой %d · Вывели %d жителей" % [Siege.enemy_power(game.siege_round), game.party_power() + game.defense * 2, game.evacuation], 16)
		var choices := flow(parent)
		var actions := {"fight":"Вступить в бой · 4 ч", "supply":"Снабдить стражу · 4 железа + 4 еды · 4 ч", "evacuate":"Вывести 12 жителей · 4 ч"}
		for action in actions:
			var reason := Siege.defense_reason(game,action)
			button(choices,actions[action],func(): act(game.siege_action(action)),not reason.is_empty(),reason)
		text(parent, "Поражение в оборонительном бою убивает одного героя вместе с его оружием. На втором рубеже успешный бой или эвакуация спасают мэра.", 15, RED)
	else:
		text(parent, "ВЫБЕРИТЕ ПУТЬ ИСХОДА", 23, GOLD)
		text(parent, "Перевозчица вывезет %d жителей и 60%% золота. Караван заберёт всё золото. Оба пути занимают 6 ч." % (Siege.crew(game).size()*Siege.FAMILY_SIZE))
		var routes := flow(parent)
		button(routes, "Уйти по реке · завершить кампанию", func(): act(game.escape("river")), not game.can_act())
		button(routes, "Уйти с караваном · завершить кампанию", func(): act(game.escape("pass")), not game.can_act())

func ending_card(parent: Node) -> void:
	if game.phase != 4 or game.ending.is_empty(): return
	text(parent, "КАЛАЙОН ПАЛ. ИСТОРИЯ ПРОДОЛЖАЕТСЯ.", 22, GOLD)
	text(parent, "%s · Спасено %d жителей · Вывезено %d золота" % [game.ending.route, game.ending.saved, game.ending.gold], 20)
	for id in game.ending.get("families",[]): text(parent,Siege.Ferry.NAMES[id] + " на том берегу",17,GREEN)
	text(parent, "Мэр ушёл вместе с вами." if game.ending.mayor else "Мэр остался в захваченном городе.", 17, GREEN if game.ending.mayor else RED)
	text(parent, "Спутники: %s" % (", ".join(game.ending.heroes) if not game.ending.heroes.is_empty() else "никто не выжил"))
	text(parent, "С вами уходят: %s" % (", ".join(game.ending.factions) if not game.ending.factions.is_empty() else "разрозненные беженцы"))
	text(parent, "Репутация %d · Сохранено предметов %d. Итоги записаны в сохранение для возможного продолжения." % [game.ending.reputation, game.ending.weapons], 15, MUTED)

func logbook() -> void:
	heading("Летопись лавки", "Решения, донесения и последствия. Сохранение новой кампании хранится отдельно от версии 0.1.")
	if game.phase == 4: ending_card(card(content, true))
	crossing_record()
	text(content, "Успешные походы %d · Отношения жителей %d · Репутация %d" % [game.completed, game.residents, game.reputation], 17, GOLD)
	button(content, "Начать новую кампанию…", confirm_restart)
	for entry in game.journal: text(card(content), entry, 15)
