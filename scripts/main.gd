extends Control

const State = preload("res://scripts/game_state.gd")
const LocationArt = preload("res://scripts/location_art.gd")
const INK = Color("eee2cb")
const MUTED = Color("b1a48c")
const GOLD = Color("e9b969")
var game = State.new()
var page: int = 0
var recipe: int = 0
var quality: int = 0
var content: VBoxContainer
var message: String = "Добро пожаловать. Начните с верстака в мастерской."

func _ready() -> void:
	game.load_game()
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 17
	ui_theme.set_color("font_color", "Label", INK)
	ui_theme.set_color("font_color", "Button", INK)
	ui_theme.set_color("font_hover_color", "Button", GOLD)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("342d25") if state == "normal" else Color("4e4030")
		if state == "disabled":
			style.bg_color = Color("24221e")
		style.border_color = Color("6e5738") if state != "focus" else GOLD
		style.set_border_width_all(1)
		style.set_corner_radius_all(6)
		style.content_margin_left = 16
		style.content_margin_right = 16
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		ui_theme.set_stylebox(state, "Button", style)
	theme = ui_theme
	render()

func text(parent: Node, value: String, font_size: int = 17, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func button(parent: Node, caption: String, action: Callable, disabled: bool = false) -> Button:
	var control := Button.new()
	control.text = caption
	control.disabled = disabled
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.pressed.connect(action)
	parent.add_child(control)
	return control

func row(parent: Node) -> HBoxContainer:
	var control := HBoxContainer.new()
	control.add_theme_constant_override("separation", 12)
	parent.add_child(control)
	return control

func card(parent: Node) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("252720")
	style.border_color = Color("464437")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	return box

func act(result: String) -> void:
	message = result
	game.save_game()
	render()

func navigate(index: int) -> void:
	page = index
	render()

func illustration(location: int) -> void:
	var art := LocationArt.new()
	art.location = location
	content.add_child(art)

func confirm_restart() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Новая лавка"
	dialog.dialog_text = "Начать заново? Текущее сохранение будет заменено."
	dialog.ok_button_text = "Начать заново"
	dialog.cancel_button_text = "Отмена"
	dialog.confirmed.connect(func():
		game = State.new()
		quality = 0
		page = 0
		act("Открыта новая лавка. Начните с ковки первого меча."))
	add_child(dialog)
	dialog.popup_centered()

func render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var background := ColorRect.new()
	background.color = Color("141b19")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 16)
	margin.add_child(shell)
	var header := row(shell)
	text(header, "УГОЛЬ И СЛАВА", 30, GOLD)
	text(header, "Лавка оружейника / игровой прототип", 16, MUTED)
	var stats := row(shell)
	text(stats, "День %d    •    %d золота    •    Железо %d    /    Дерево %d" % [game.day, game.gold, game.iron, game.wood], 19)
	button(stats, "Следующий день  →", func(): act(game.advance_day()))
	var tabs := row(shell)
	var titles := ["01  Мастерская", "02  Торговля", "03  Город", "04  Отряд", "05  Экспедиции", "06  Журнал"]
	for index in titles.size():
		var tab := button(tabs, titles[index], navigate.bind(index))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if index == page:
			tab.add_theme_color_override("font_color", GOLD)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 16)
	scroll.add_child(content)
	match page:
		0: workshop()
		1: shop()
		2: city()
		3: party()
		4: expeditions()
		5: logbook()
	var footer := card(shell)
	text(footer, message, 17, GOLD)
	text(footer, "Автосохранение после действий  ·  Победы приносят оружию титулы  ·  Цель: победить дракона", 14, MUTED)

func workshop() -> void:
	text(content, "Мастерская", 28)
	text(content, "Верстак, склад и развитие ремесла. Выберите рецепт и качество — характеристики и расход видны до ковки.", 17, MUTED)
	var layout := row(content)
	var forge := card(layout)
	text(forge, "КУЗНЕЧНЫЙ ВЕРСТАК", 16, GOLD)
	var recipes := row(forge)
	for index in State.RECIPES.size():
		button(recipes, State.RECIPES[index].name, func(): recipe = index; render())
	var qualities := row(forge)
	for index in game.level:
		button(qualities, "Качество %d" % (index + 1), func(): quality = index; render())
	var data: Dictionary = State.RECIPES[recipe]
	text(forge, "%s / качество %d" % [data.name, quality + 1], 26)
	text(forge, "Сила %d    ·    Цена от %d золота" % [data.power + quality * 3, data.price + quality * 24], 19, GOLD)
	text(forge, "Материалы: %d железа + %d дерева" % [data.iron * (quality + 1), data.wood * (quality + 1)])
	button(forge, "Выковать предмет", func(): act(game.craft(recipe, quality)), game.iron < data.iron * (quality + 1) or game.wood < data.wood * (quality + 1))
	var upgrade_box := card(layout)
	text(upgrade_box, "МАСТЕРСТВО", 16, GOLD)
	text(upgrade_box, "Уровень %d / 3" % game.level, 26)
	text(upgrade_box, "Каждый уровень открывает следующее качество. Сильное оружие требует больше материалов.")
	button(upgrade_box, "Улучшить · %d золота" % (game.level * 80) if game.level < 3 else "Максимальный уровень", func(): act(game.upgrade()), game.level >= 3 or game.gold < game.level * 80)
	illustration(0)
	text(content, "Склад готовых предметов", 23)
	inventory(false)

func inventory(trading: bool) -> void:
	var available: Array = game.available_items()
	if available.is_empty():
		text(card(content), "Склад пуст. Создайте предмет на верстаке; выданное героям оружие находится в отряде.", 17, MUTED)
	for item in available:
		var box := card(content)
		var line := row(box)
		text(line, game.item_name(item), 21)
		text(line, "Сила %d  ·  Подвиги %d" % [item.power, item.kills], 17, GOLD)
		if trading:
			button(line, "Продать · %d" % (item.price + game.reputation * 2), func(): act(game.sell(int(item.id))))
			if not game.orders.is_empty() and item.kind == game.orders[0].kind:
				button(line, "Сдать заказ · %d" % (game.orders[0].reward + item.quality * 15), func(): act(game.sell(int(item.id), true)))

func shop() -> void:
	text(content, "Торговый зал", 28)
	illustration(1)
	text(content, "Доска заказов слева, витрина в центре, выход в город — во вкладке «Город».", 17, MUTED)
	var order := card(content)
	text(order, "ДОСКА ЗАКАЗОВ  /  Репутация заказчиков: %d" % game.reputation, 17, GOLD)
	if game.orders.is_empty():
		text(order, "Все заказы выполнены. Новый заказ появится завтра.")
	else:
		var data: Dictionary = game.orders[0]
		text(order, "%s: требуется %s" % [data.name, State.RECIPES[int(data.kind)].name], 23)
		text(order, "Награда от %d золота + 2 репутации. Срок: до конца дня %d. За просрочку −2 репутации." % [data.reward, data.due])
	text(content, "Витрина / покупатель готов купить любой свободный предмет", 22)
	inventory(true)

func city() -> void:
	text(content, "Карта города", 28)
	text(content, "Торговый квартал снабжает мастерскую; гильдия собирает отряд, а городские ворота ведут в экспедиции.", 17, MUTED)
	var places := row(content)
	var merchant := card(places)
	text(merchant, "ТОРГОВЫЙ КВАРТАЛ", 18, GOLD)
	text(merchant, "Склад рудокопа и лесоруба", 23)
	text(merchant, "Любая партия: 5 материалов за 20 золота.")
	button(merchant, "Купить железо · 20", func(): act(game.buy("iron")), game.gold < 20)
	button(merchant, "Купить дерево · 20", func(): act(game.buy("wood")), game.gold < 20)
	var guild := card(places)
	text(guild, "ГИЛЬДИЯ И ВОРОТА", 18, GOLD)
	text(guild, "Репутация у жителей: %d" % game.residents, 23)
	text(guild, "Успешный поход: +2 отношения. Отступление: −1. Подвиги оружия сохраняются при смене владельца.")
	button(guild, "Снарядить героев →", navigate.bind(3))
	button(guild, "Открыть карту экспедиций →", navigate.bind(4))

func party() -> void:
	text(content, "Отряд", 28)
	text(content, "Суммарная сила: %d. Все три героя участвуют в походе. Во время экспедиции снаряжение заблокировано." % game.party_power(), 17, MUTED)
	for index in game.heroes.size():
		var hero: Dictionary = game.heroes[index]
		var box := card(content)
		text(box, "%s  /  %s  /  базовая сила %d" % [hero.name, hero.role, hero.power], 22)
		var equipped: Dictionary = game.item_by_id(int(hero.item))
		text(box, "Без оружия" if equipped.is_empty() else "%s  ·  сила %d" % [game.item_name(equipped), equipped.power], 18, GOLD)
		var options := OptionButton.new()
		options.add_item("Выберите предмет со склада…", -1)
		for item in game.available_items():
			options.add_item("%s / сила %d" % [game.item_name(item), item.power], int(item.id))
		options.disabled = not game.expedition.is_empty()
		options.item_selected.connect(func(selected):
			if selected > 0: act(game.equip(index, options.get_item_id(selected))))
		box.add_child(options)
		button(box, "Вернуть оружие на склад", func(): act(game.equip(index, -1)), equipped.is_empty() or not game.expedition.is_empty())

func expeditions() -> void:
	text(content, "Земли за городскими воротами", 28)
	illustration(4)
	text(content, "ГОРОД  ───  Гоблинская тропа  ───  Шахта  ───  Логово дракона", 21, GOLD)
	text(content, "Исход предсказуем: сила отряда должна быть не меньше силы врага. Время идёт по кнопке «Следующий день».", 17, MUTED)
	if not game.expedition.is_empty():
		var active := card(content)
		text(active, "АКТИВНАЯ МИССИЯ", 16, GOLD)
		text(active, "%s / возвращение: день %d / осталось %d дн." % [State.MISSIONS[int(game.expedition.mission)].name, game.expedition.return_day, game.expedition.return_day - game.day], 23)
	for index in State.MISSIONS.size():
		var mission: Dictionary = State.MISSIONS[index]
		var box := card(content)
		var line := row(box)
		text(line, mission.name, 23)
		text(line, "%d дн.  /  Враг %d  /  Отряд %d" % [mission.days, mission.power, game.party_power()], 18, GOLD)
		text(box, "Награда: %d золота, %d железа, %d дерева. Титул оружия: «%s» (+%d силы)." % [mission.gold, mission.iron, mission.wood, mission.trait, mission.bonus])
		button(box, "Отправить отряд" if game.party_power() >= mission.power else "Отправить с риском отступления", func(): act(game.depart(index)), not game.expedition.is_empty())

func logbook() -> void:
	text(content, "Летопись лавки", 28)
	button(content, "Начать новую игру…", confirm_restart)
	text(content, "Успешных походов: %d  /  Репутация заказчиков: %d  /  Жители: %d" % [game.completed, game.reputation, game.residents], 18, GOLD)
	for entry in game.journal:
		text(card(content), entry)
