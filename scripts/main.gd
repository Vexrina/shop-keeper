extends Control
## The primary interface is a room. Books and maps are opened through objects in it.

const State = preload("res://scripts/campaign_state.gd")
const Ledger = preload("res://scripts/ledger.gd")
const Bench = preload("res://scripts/craft_bench.gd")
const Art = preload("res://scripts/weapon_art.gd")
const INK = Color("382b20")
const CREAM = Color("ecddbd")
const GOLD = Color("d5b375")
var game = State.new()
var scene: String = "workshop"
var modal: String = ""
var section: int = 0
var selected_contract_group: int = -1
var hover: int = -1
var pointer := Vector2.ZERO
var drag_item: int = -1
var selected_item: int = -1
var save_enabled: bool = true
var message: String = "Арброд. Утро в новой мастерской. Осмотритесь и подойдите к верстаку."
var message_time: float = 12.0
var animation_time: float = 0.0
var bench: Control
var sound: AudioStreamPlayer
var textures: Dictionary = {}
var reveal_hotspots: bool = false

func _ready() -> void:
	game.load_game()
	if game.has_event(): modal = "ledger"; section = 5
	elif game.phase == 4: modal = "ledger"; section = 0
	for name in ["workshop","shop","workbench"]:
		textures[name] = load("res://assets/art/%s.png" % name)
	sound = AudioStreamPlayer.new()
	sound.volume_db = -16
	add_child(sound)
	setup_theme()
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
	match scene:
		"workshop":
			var hotspots: Array = [
			{"id":"bench","name":"Сборочный верстак","rect":Rect2(40,435,565,200)},
			{"id":"inventory","name":"Склад и материалы","rect":Rect2(235,175,240,270)},
			{"id":"upgrade","name":"Печь и наковальня","rect":Rect2(550,240,245,280)},
			{"id":"party","name":"Снаряжение отряда","rect":Rect2(795,170,240,225)},
			{"id":"shop","name":"В торговый зал →","rect":Rect2(1100,170,180,460)}]
			if game.workstations.armor: hotspots.append({"id":"armor_bench","name":"Бронный верстак · щиты","rect":Rect2(35,270,190,145)})
			return hotspots
		"shop": return [
			{"id":"orders","name":"Доска заказов","rect":Rect2(20,120,225,320)},
			{"id":"inventory","name":"Витрина изделий","rect":Rect2(280,160,390,320)},
			{"id":"customer","name":"Поговорить с покупателем","rect":Rect2(685,135,345,385)},
			{"id":"city","name":"Выйти в город","rect":Rect2(1050,120,230,405)},
			{"id":"workshop","name":"← Вернуться в мастерскую","rect":Rect2(12,455,240,175)}]
		"map": return [
			{"id":"zone0","name":"Степной тракт","rect":Rect2(400,230,180,160)},
			{"id":"zone1","name":"Старая штольня","rect":Rect2(700,340,180,160)},
			{"id":"zone2","name":"Красный перевал","rect":Rect2(955,175,170,160)},
			{"id":"party","name":"Собрать отряд","rect":Rect2(140,445,200,120)}]
	return []

func navigate_room(destination: String) -> void:
	store_manual_draft()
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
	if save_enabled and not game.save_game(): message += " Не удалось записать сохранение."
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
		"bench","workshop","shop": navigate_room(id)
		"inventory","orders","customer","upgrade":
			modal = id
			play_sound("page")
			refresh()
		"party": open_ledger(4)
		"city": open_ledger(3)
		"map": navigate_room("map")
		"journal": open_ledger(0)
		"wait": act(game.wait_hours(6))
		"event": open_ledger(5)
		"zone0","zone1","zone2": open_ledger(5)

func refresh() -> void:
	if not is_inside_tree(): return
	for child in get_children():
		if child == sound or child == bench: continue
		remove_child(child)
		child.queue_free()
	if bench and is_instance_valid(bench): bench.visible = scene == "bench" and modal == ""
	if scene == "bench" and (not bench or not is_instance_valid(bench)):
		bench = Bench.new()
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
	if modal != "": show_modal()
	queue_redraw()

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

func store_manual_draft() -> void:
	if not bench or not is_instance_valid(bench): return
	game.manual_draft = bench.export_draft()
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
	var rect: Rect2 = scaled_rect(Rect2(150,65,980,570) if modal != "customer" else Rect2(230,210,820,425))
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
	var titles: Dictionary = {"inventory":"Склад изделий", "orders":"Заказы горожан", "customer":"У прилавка", "upgrade":"Мастерство кузнеца", "inspect":"Осмотр предмета", "ledger":["Письма и поручения","","","Городские дела","Люди и снаряжение","Карта походов и донесения","Летопись"][section]}
	label(header,titles.get(modal,"Записи"),24)
	button(header,"Закрыть  ×",func(): modal = ""; refresh())
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",12)
	if modal in ["upgrade","customer","orders","inspect"]:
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
			book.selected_group = selected_contract_group + 1
			book.size_flags_vertical = Control.SIZE_EXPAND_FILL
			book.action_taken.connect(act)
			book.section_requested.connect(navigate)
			book.contract_requested.connect(func(group_index: int):
				selected_contract_group = group_index
				open_ledger(5))
			book.restart_requested.connect(func():
				game = State.new()
				if bench and is_instance_valid(bench):
					remove_child(bench)
					bench.queue_free()
					bench = null
				scene = "workshop"
				modal = ""
				act("Открыта новая мастерская в Арброде."))
			body.add_child(book)
			if section == 0: button(body,"Открыть летопись",func(): open_ledger(6))
		"inventory": inventory_panel(body)
		"orders": order_panel(body)
		"customer": customer_panel(body)
		"upgrade": upgrade_panel(body)
		"inspect": inspect_panel(body)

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
		var art := Art.new()
		art.kind = int(item.kind)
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
	var art := Art.new()
	art.kind = int(order.kind)
	art.custom_minimum_size = Vector2(0,135)
	body.add_child(art)
	label(body,"Награда от %d золота · +2 репутации · Срок: ещё %d ч." % [order.reward, maxi(0,int(order.due)-game.hours)],17)
	button(body,"К верстаку",func(): navigate_room("bench"))
	for item in game.available_items().slice(0,3):
		if int(item.kind) == int(order.kind): button(body,"Передать %s · 1 ч" % game.item_name(item),func(): sell_item(int(item.id),true),not game.can_act())

func customer_panel(body: Node) -> void:
	var customer: Dictionary = game.current_customer()
	if customer.is_empty():
		label(body,"Сейчас у прилавка никого нет. Доступные жители вернутся после отдыха.",20)
		return
	label(body,"%s · Отношения %d" % [customer.name,customer.relationship],23)
	label(body,", ".join(customer.occupations),16)
	label(body,game.customer_request_text(),18)
	if game.last_customer_reaction != "": label(body,game.last_customer_reaction,16)
	label(body,"Выберите изделие на складе или перетащите его из нижней полосы прямо на покупателя.",17)
	button(body,"Показать изделия",func(): modal = "inventory"; refresh())
	if game.phase == 0: label(body,"Стража ищет надёжное оружие. Сдавайте заказы с доски слева, чтобы заработать имя.",17)

func inspect_panel(body: Node) -> void:
	var item: Dictionary = game.item_by_id(selected_item)
	if item.is_empty():
		label(body,"Предмет уже передан другому владельцу.")
		return
	label(body,game.item_name(item),24)
	var art := Art.new()
	art.kind = int(item.kind)
	art.custom_minimum_size = Vector2(0,180)
	body.add_child(art)
	label(body,"Сила %d · Подвиги %d · Предложение %d золота" % [item.power,item.kills,game.sale_quote(item)],18)
	if scene == "shop":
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
	button(body,"Подойти к верстаку",func(): navigate_room("bench"))

func sell_item(id: int, as_order: bool = false) -> void:
	var result: String = game.sell(id,as_order)
	play_sound("done")
	modal = "customer"
	act(result)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SPACE:
		reveal_hotspots = event.pressed
		queue_redraw()
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
		if modal != "": modal = ""; refresh()
		elif scene != "workshop": navigate_room("workshop")

func _gui_input(event: InputEvent) -> void:
	if modal != "": return
	if event is InputEventMouseMotion:
		pointer = local_point(event.position)
		hover = -1
		var hotspots: Array = room_hotspots()
		for index in hotspots.size():
			if hotspots[index].rect.has_point(pointer): hover = index
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover >= 0 or pointer.y >= 655 else Control.CURSOR_ARROW
		queue_redraw()
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return
	pointer = local_point(event.position)
	if event.pressed:
		if pointer.y >= 655:
			if pointer.x < 165:
				if scene in ["bench","map","shop"]: navigate_room("workshop")
				else: open_ledger(0)
			elif pointer.x < 300: navigate_room("map")
			elif pointer.x < 415: modal = "inventory"; refresh()
			elif pointer.x < 535: act(game.wait_hours(6))
			elif pointer.x >= 1120:
				if game.has_event() or not game.work.is_empty(): open_ledger(5)
			else:
				var index: int = int((pointer.x - 550) / 110)
				var available: Array = game.available_items()
				if index >= 0 and index < mini(5,available.size()):
					drag_item = int(available[index].id)
					selected_item = drag_item
			return
		if scene == "bench": return
		for hotspot in room_hotspots():
			if hotspot.rect.has_point(pointer):
				trigger(hotspot.id)
				break
	elif drag_item != -1:
		selected_item = drag_item
		drag_item = -1
		modal = "inspect"
		if scene == "shop" and Rect2(685,135,345,385).has_point(pointer): message = "Покупатель рассматривает ваше изделие. Выберите обычную продажу или сдачу по заказу."
		refresh()

func _process(delta: float) -> void:
	animation_time += delta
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
	if textures.is_empty(): return
	draw_set_transform(Vector2.ZERO,0,size/Vector2(1280,720))
	var background: String = "workbench" if scene in ["bench","map"] else scene
	draw_texture_rect(textures[background],Rect2(0,0,1280,720),false)
	if scene == "map": draw_map()
	if scene == "workshop":
		if game.workstations.armor:
			plaque(Rect2(35,270,190,145),Color("423a2b"))
			Art.paint(self,Rect2(65,280,130,96),3)
			caption("Бронный верстак",Vector2(49,399),16,GOLD)
		draw_circle(Vector2(660,354),72,Color(1,0.45,0.1,0.025+sin(animation_time*4)*0.008))
		for index in 15:
			var x: float = 40 + fmod(index*71 + sin(animation_time*0.2+index)*20,420)
			var y: float = fmod(index*39+animation_time*6,570)
			draw_circle(Vector2(x,y),1.1,Color(1,0.87,0.57,0.13))
	for index in room_hotspots().size():
		var hotspot: Dictionary = room_hotspots()[index]
		if hover == index or reveal_hotspots:
			draw_rect(hotspot.rect,Color(1,0.8,0.4,0.035))
			draw_rect(hotspot.rect,Color(0.9,0.73,0.46,0.45),false,1.0)
			if reveal_hotspots:
				plaque(Rect2(hotspot.rect.position+Vector2(3,3),Vector2(minf(260,hotspot.rect.size.x-6),30)))
				caption(hotspot.name,hotspot.rect.position+Vector2(12,24),14)
	plaque(Rect2(18,16,260,62))
	caption("УГОЛЬ И СЛАВА",Vector2(35,44),22,GOLD)
	var locations: Dictionary = {"workshop":"Мастерская · Арброд", "shop":"Торговый зал", "bench":"Сборочный верстак", "map":"Дороги Империи"}
	caption(locations.get(scene,"Арброд"),Vector2(35,65),14)
	plaque(Rect2(818,16,444,50))
	caption("%s    ·    %d золота    ·    Реп. %d" % [game.clock_text(),game.gold,game.reputation],Vector2(835,47),16)
	if message_time > 0 and scene != "bench":
		plaque(Rect2(20,605,1240,38),Color(0.1,0.08,0.055,0.88))
		caption(message.left(138) + ("…" if message.length()>138 else ""),Vector2(36,630),15)
	elif hover >= 0 and hover < room_hotspots().size() and scene != "bench":
		var hotspot: Dictionary = room_hotspots()[hover]
		plaque(Rect2(430,605,420,37))
		caption(hotspot.name,Vector2(452,630),17,GOLD)
	draw_rect(Rect2(0,653,1280,67),Color(0.075,0.055,0.04,0.96))
	draw_line(Vector2(0,653),Vector2(1280,653),GOLD.darkened(0.5),2)
	var buttons: Array = ["← Отойти" if scene != "workshop" else "Письма", "Карта", "Склад", "Отдых 6 ч"]
	var rectangles: Array = [Rect2(18,665,140,39),Rect2(173,665,120,39),Rect2(307,665,100,39),Rect2(421,665,110,39)]
	for index in 4:
		plaque(rectangles[index],Color("30261c"))
		caption(buttons[index],rectangles[index].position+Vector2(12,25),16,GOLD)
	var available: Array = game.available_items()
	for index in mini(5,available.size()):
		var rect := Rect2(550+index*110,660,103,52)
		plaque(rect,Color("24221a"))
		Art.paint(self,Rect2(rect.position+Vector2(5,4),Vector2(93,35)),int(available[index].kind))
		caption("Q%d" % (int(available[index].quality)+1),rect.position+Vector2(8,46),11,GOLD)
	if available.is_empty(): caption("Готовые изделия появятся здесь",Vector2(568,691),14,Color("9a886c"))
	if game.has_event() or not game.work.is_empty():
		plaque(Rect2(1120,662,146,45),Color("69422b"))
		caption("! Донесение" if game.has_event() else "Продолжить",Vector2(1131,690),16,GOLD)
	else: caption("Пробел: объекты",Vector2(1120,689),13,Color("9a886c"))
	if drag_item != -1:
		var item: Dictionary = game.item_by_id(drag_item)
		if not item.is_empty(): Art.paint(self,Rect2(pointer-Vector2(140,35),Vector2(280,70)),int(item.kind))

func draw_map() -> void:
	var paper := Rect2(110,110,1055,485)
	plaque(paper,Color("d6bd8d"))
	for index in 12:
		draw_arc(Vector2(730+index*25,485),170+index*4,PI,TAU,50,Color(0.4,0.4,0.2,0.12),1,true)
	var points: Array = [Vector2(240,490),Vector2(490,300),Vector2(785,420),Vector2(1030,245)]
	for index in 3: draw_dashed_line(points[index],points[index+1],Color("8c7044"),3,7,true)
	for index in 4:
		var pos: Vector2 = points[index]
		var color := Color("706847")
		if index>0 and game.zones[index-1].control != "friendly": color = Color("9e5538")
		if index == 0:
			draw_rect(Rect2(pos-Vector2(27,15),Vector2(54,39)),color)
			draw_colored_polygon(PackedVector2Array([pos+Vector2(-38,-15),pos+Vector2(-22,-23),pos+Vector2(0,-39),pos+Vector2(22,-23),pos+Vector2(38,-15)]),Color("815d37"))
		else:
			for offset in [-24,0,24]:
				draw_colored_polygon(PackedVector2Array([pos+Vector2(offset-23,15),pos+Vector2(offset,-35-abs(offset)/2),pos+Vector2(offset+23,15)]),color)
			draw_arc(pos,47,0,TAU,50,Color("886b3e"),1,true)
		var names: Array = ["АРБРОД", "Степной тракт", "Старая штольня", "Красный перевал"]
		caption(names[index],pos+Vector2(-72,70),18,INK)
	caption("КАРТА ОКРЕСТНЫХ ЗЕМЕЛЬ",Vector2(385,155),22,Color("664a2a"))
	caption("Нажмите на дорогу, чтобы подготовить поход или прочитать донесения.",Vector2(265,565),16,Color("745a38"))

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
