extends Control

const State = preload("res://scripts/campaign/campaign_state.gd")
const StockStage = preload("res://scripts/shop/stock_stage.gd")
const RepairView = preload("res://scripts/crafting/repair_view.gd")
const Palette = preload("res://scripts/common/map_theme.gd")
const GOLD := Palette.GOLD
const IVORY := Palette.IVORY
const MINT := Palette.SAGE
const CORAL := Palette.CORAL
const DARK := Color("10201d")
const VIEW := Vector2(1280,720)
const GOODS := {"iron":"Железо","wood":"Дерево","food":"Еда","water":"Вода","medicine":"Лекарства","salts":"Соли"}

var ui
var game
var canvas := Control.new()
var stage := StockStage.new()
var content := Control.new()
var items := []
var matches := []
var page := 0
var dragging := false
var current_id := -1

func present(host) -> void:
	ui = host
	game = ui.game
	name = "ShopDisplay"
	theme = Palette.create()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade(self,Rect2(Vector2.ZERO,size),Color("0a1413c5")).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(canvas)
	canvas.size = VIEW
	resized.connect(_fit)
	_fit()
	add_child(stage)
	var picture := TextureRect.new()
	picture.texture = stage.get_texture()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_place(canvas,picture,Rect2(Vector2.ZERO,VIEW))
	items = game.available_items()
	var inventory: bool = ui.modal in ["inventory","inspect"]
	_navigation(inventory)
	_materials()
	_place(canvas,content,Rect2(0,77,1280,567))
	if ui.modal == "repairs":
		var repairs := RepairView.new()
		content.add_child(repairs)
		repairs.present(self)
	elif inventory:
		var selected := _index(items,ui.selected_item)
		if selected >= 0: page = selected / StockStage.PAGE
		_stock(selected,ui.modal == "inspect" and selected < 0)
	else:
		_orders()

func _fit() -> void:
	var zoom := minf(size.x / VIEW.x,size.y / VIEW.y)
	canvas.scale = Vector2.ONE * zoom
	canvas.position = (size - VIEW * zoom) * 0.5

func _place(parent: Control, control: Control, rect: Rect2) -> void:
	parent.add_child(control)
	control.position = rect.position
	control.size = rect.size

func _shade(parent: Control, rect: Rect2, tint := Color("10201de6")) -> ColorRect:
	var shade := ColorRect.new()
	shade.color = tint
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(parent,shade,rect)
	return shade

func _label(parent: Control, rect: Rect2, words: String, font := 18, tint := IVORY, centered := false) -> Label:
	var label := Label.new()
	label.size = rect.size
	label.text = words
	label.add_theme_font_size_override("font_size",font)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_outline_color",Color("0a120fbc"))
	label.add_theme_constant_override("outline_size",4)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(parent,label,rect)
	return label

func _button(parent: Control, rect: Rect2, title: String, action: Callable, mode := "", reason := "") -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW if button.disabled else Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",19 if mode in ["gold","tab"] else 17)
	for key in ["normal","pressed","hover","disabled"]:
		var style := StyleBoxFlat.new()
		style.set_content_margin_all(3)
		var active: bool = key in ["pressed","hover"]
		style.bg_color = Color("395047f2") if active else Color("1f3531e0")
		if mode in ["tab","plain"]:
			style.bg_color = Color("395047b0") if active else Color.TRANSPARENT
			style.border_width_bottom = 3 if mode == "tab" or active else 0
			style.border_color = GOLD
		if mode == "gold":
			style.bg_color = Color("ffdda3") if active else GOLD
		if mode == "shelf":
			style.bg_color = Color("ffe6a724") if active else Color.TRANSPARENT
			style.content_margin_top = rect.size.y - 33
		if key == "disabled": style.bg_color = Color("21302ed9")
		button.add_theme_stylebox_override(key,style)
		if mode == "gold" and key != "disabled":
			button.add_theme_color_override("font_color" if key == "normal" else "font_" + key + "_color",DARK)
	button.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	button.add_theme_color_override("font_focus_color",DARK if mode == "gold" else GOLD)
	_place(parent,button,rect)
	return button

func _navigation(inventory: bool) -> void:
	var bar := _shade(canvas,Rect2(0,0,1280,76))
	bar.name = "Navigation"
	var repairs: bool = ui.modal == "repairs"
	_button(bar,Rect2(16,9,181,55),"Доска заказов",func(): ui.trigger("orders"),"plain" if inventory or repairs else "tab")
	_button(bar,Rect2(200,9,186,55),"Склад изделий",func(): ui.trigger("inventory"),"tab" if inventory else "plain")
	var count := State.Returns.pending(game).size()
	if count or repairs:
		_button(bar,Rect2(393,9,150,55),"Ремонт · %d" % count,func(): ui.trigger("repairs"),"tab" if repairs else "gold")
	var crossing := State.Contract.orders_text(game)
	if game.phase == 3:
		var title := "Последний рейс" if State.Siege.ready(game) else "Оборона города"
		_button(bar,Rect2(570,14,272,46),title+"  →",ui.open_ledger.bind(0),"gold")
	elif not crossing.is_empty() and game.phase < 3:
		var ferry := _button(bar,Rect2(570,14,272,46),"Люди у переправы  →",func(): ui.trigger("crossing"))
		ferry.add_theme_color_override("font_color",GOLD)
		ferry.tooltip_text = crossing
	_button(bar,Rect2(865,14,198,46),"Мастерство · K",func(): ui.trigger("upgrade"),"plain")
	_button(bar,Rect2(1096,14,160,46),"Закрыть ×",ui.close_modal)

func _icon(parent: Control, rect: Rect2, key: String) -> void:
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture = load("res://assets/art/materials/%s.svg" % key)
	art.tooltip_text = GOODS[key]
	_place(parent,art,rect)

func _materials() -> void:
	var bar := _shade(canvas,Rect2(0,644,1280,76))
	bar.name = "Materials"
	var x := 31
	for key in GOODS:
		_icon(bar,Rect2(x,12,56,52),key)
		_label(bar,Rect2(x + 62,9,92,24),GOODS[key],15,MINT)
		_label(bar,Rect2(x + 62,29,92,36),str(game.get(key)),22)
		if key in State.GOODS and game.phase < 4:
			var stall := _button(bar,Rect2(x-5,4,144,68),"",ui.visit_stall.bind(key),"plain")
			stall.name = "Market_"+key
			stall.tooltip_text = State.Supply.closed_text() if State.Supply.until_open(game.hours) else "На рынок · " + GOODS[key]
		x += 148
	_label(bar,Rect2(926,15,146,46),"%d золота" % game.gold,20,GOLD,true)
	_label(bar,Rect2(1080,15,179,46),game.clock_text(),17,IVORY,true)

func _materials_refresh() -> void:
	for key in ["Materials","Navigation"]:
		var bar := canvas.get_node(key)
		canvas.remove_child(bar)
		bar.queue_free()
	_navigation(false)
	_materials()

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
	dragging = false

func _index(stock: Array, id: int) -> int:
	for i in stock.size():
		if stock[i].id == id: return i
	return -1

func _rotate(rect: Rect2) -> void:
	var handle := Control.new()
	handle.name = "Turntable"
	handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
	handle.tooltip_text = "Потяните мышью, чтобы повернуть изделие."
	handle.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		if event is InputEventMouseMotion and dragging:
			stage.turn(event.relative.x * 0.017))
	_place(content,handle,rect)
	for direction in [-1,1]:
		var x := rect.position.x if direction < 0 else rect.end.x - 42
		var arrow := _button(content,Rect2(x,rect.get_center().y - 27,42,54),"↶" if direction < 0 else "↷",stage.turn.bind(direction * PI * 0.25),"plain")
		arrow.add_theme_font_size_override("font_size",30)
		arrow.tooltip_text = "Повернуть изделие"

func _stock(selected: int, missing := false) -> void:
	_clear(content)
	var start := page * StockStage.PAGE
	var visible_items := items.slice(start,start + StockStage.PAGE)
	stage.stock(visible_items)
	for index in visible_items.size():
		var item: Dictionary = visible_items[index]
		var rect := StockStage.slot(index)
		rect.position.y -= content.position.y
		var title := "%s №%d" % [State.RECIPES[item.kind].name,item.id]
		var slot := _button(content,rect,title,_select_stock.bind(index),"shelf")
		slot.tooltip_text = game.item_name(item)
		slot.name = "ShelfItem%d" % item.id
	if items.size() > StockStage.PAGE:
		var pages := ceili(float(items.size()) / StockStage.PAGE)
		_button(content,Rect2(130,516,152,42),"‹  Назад",_turn_page.bind(-1))
		_label(content,Rect2(282,516,176,42),"%d  /  %d" % [page+1,pages],18,GOLD,true)
		_button(content,Rect2(458,516,152,42),"Дальше  ›",_turn_page.bind(1))
	if missing or items.is_empty():
		_empty_stock(missing)
	else:
		_select_stock(maxi(selected - start,0),false)

func _turn_page(delta: int) -> void:
	page = posmod(page + delta,ceili(float(items.size()) / StockStage.PAGE))
	_stock(page * StockStage.PAGE)

func _empty_stock(missing: bool) -> void:
	var kind := int(game.available_recipes().front()) if game.orders.is_empty() else int(game.orders[0].kind)
	var plan := _recipe(kind)
	var reason: String = plan.reason
	var empty := Control.new()
	empty.name = "Empty"
	_place(content,empty,Rect2(723,0,526,561))
	_label(empty,Rect2(19,352,488,54),"Вещь уже передана" if missing else "На полках пока пусто",25,IVORY,true)
	if missing and not items.is_empty():
		_button(empty,Rect2(68,419,390,50),"Показать изделия",func(): ui.trigger("inventory"),"gold")
		return
	stage.exhibit(plan.sample)
	_rotate(Rect2(768,38,426,262))
	_label(content,Rect2(750,0,462,44),"Образец · " + State.RECIPES[kind].name,22,GOLD,true)
	_button(content,Rect2(791,419,390,50),"К верстаку",func(): ui.begin_recipe(kind),"gold",reason)
	if reason != "": _label(content,Rect2(756,473,460,60),reason,16,CORAL,true)

func _select_stock(index: int, clicked := true) -> void:
	var empty := content.get_node_or_null("Empty")
	if empty: empty.free()
	var item: Dictionary = items[page * StockStage.PAGE + index]
	current_id = int(item.id)
	ui.selected_item = current_id
	if clicked: ui.modal = "inspect"
	stage.exhibit(item,index)
	for child in content.get_children():
		if child.name.begins_with("ShelfItem"):
			child.add_theme_color_override("font_color",GOLD if child.name == "ShelfItem%d" % current_id else IVORY)
	var details := content.get_node_or_null("Details")
	if details:
		content.remove_child(details)
		details.queue_free()
	else:
		_rotate(Rect2(768,36,426,266))
	var view := Control.new()
	view.name = "Details"
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(content,view,Rect2(723,0,526,561))
	var title := "%s  ·  №%d" % [game.item_name(item),item.id]
	_label(view,Rect2(0,0,526,51),title,21 if title.length() < 40 else 16,GOLD,true)
	_shade(view,Rect2(0,340,526,218))
	_label(view,Rect2(6,344,514,31),"Сила %d   ·   Подвиги %d   ·   Цена %d" % [item.power,item.kills,item.price],18,IVORY,true)
	var line: String = game.item_material(item)
	if item.kind == State.Contract.SHIELD_KIND: line = State.Equipment.SHIELD_EFFECTS[item.processing]
	var effect := _label(view,Rect2(10,374,506,46),line,15,MINT,true)
	effect.mouse_filter = Control.MOUSE_FILTER_STOP
	effect.tooltip_text = game.item_material(item)
	var id := int(item.id)
	var blocked: String = "" if game.can_act() else game.blocked_reason()
	var visitor := _sale_reason(false)
	var offer := "Предложить покупателю · %d золота · 1 ч" % game.sale_quote(item)
	_button(view,Rect2(10,422,506,42),offer,ui.sell_item.bind(id,false),"gold",visitor)
	if not game.orders.is_empty() and item.kind == game.orders[0].kind:
		var payment := "Передать по заказу · %d золота · 1 ч" % game.sale_quote(item,true)
		_button(view,Rect2(10,469,506,38),payment,ui.sell_item.bind(id,true),"",_sale_reason(true))
	else:
		var details_text: String = visitor if visitor != "" else game.current_customer().name + " у прилавка"
		_label(view,Rect2(10,469,506,38),details_text,16,CORAL if visitor != "" else IVORY,true)
	var salt: String = blocked
	if item.get("treated",false): salt = "Изделие уже обработано."
	elif game.salts < 1: salt = "Нужна соль перевала."
	var caption := "Уже обработано" if item.get("treated",false) else "Обработать солями · 1 соль · 2 ч"
	_button(view,Rect2(10,512,328,38),caption,func(): ui.act(game.treat(id)),"",salt)
	var locked: String = blocked if game.party_unlocked else "Сначала откройте свой отряд."
	_button(view,Rect2(344,512,172,38),"Выдать герою",_equip,"",locked)

func _equip() -> void:
	ui.modal = "inspect"
	ui.open_ledger(4)

func _sale_reason(as_order: bool) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.current_customer().is_empty(): return "Сейчас нет доступного покупателя."
	if as_order and not game.character_available(game.orders[0].character_id): return "Дождитесь возвращения заказчика."
	return ""

func _orders() -> void:
	if game.orders.is_empty():
		stage.commission({},[])
		_label(content,Rect2(430,179,246,104),"Новых заказов\nпока нет",24,IVORY,true)
		_button(content,Rect2(806,228,384,52),"Посмотреть склад",func(): ui.trigger("inventory"),"gold")
		return
	var order: Dictionary = game.orders[0]
	stage.commission(game.character(order.character_id),game.equipment_items(order.character_id))
	matches = items.filter(func(item): return item.kind == order.kind)
	_show_order(maxi(0,_index(matches,ui.selected_item)))

func _show_order(index: int) -> void:
	_clear(content)
	var order: Dictionary = game.orders[0]
	var kind := int(order.kind)
	var recipe: Dictionary = State.RECIPES[kind]
	var plan := _recipe(kind)
	var ready := not matches.is_empty()
	var item: Dictionary = matches[index] if ready else plan.sample
	current_id = int(item.get("id",-1))
	stage.exhibit(item)
	_rotate(Rect2(386,96,334,275))
	_label(content,Rect2(14,498,364,55),order.name,27,GOLD,true)
	_label(content,Rect2(405,387,296,45),recipe.name,27,IVORY,true)
	if matches.size() > 1:
		_button(content,Rect2(384,489,76,45),"‹",_show_order.bind(posmod(index-1,matches.size()))).tooltip_text = "Предыдущее изделие"
		_label(content,Rect2(459,489,188,45),"№%d   ·   %d/%d" % [current_id,index+1,matches.size()],19,IVORY,true)
		_button(content,Rect2(647,489,76,45),"›",_show_order.bind((index+1)%matches.size())).tooltip_text = "Следующее изделие"
	else:
		_label(content,Rect2(384,489,339,45),"Со склада · №%d" % current_id if ready else "Образец",20,GOLD,true)
	var panel := _shade(content,Rect2(765,28,478,505))
	var reward := int(game.sale_quote(item,true)) if ready else int(order.reward)
	var remaining := maxi(0,int(order.due)-game.hours)
	_label(panel,Rect2(26,16,426,50),"+%d золота" % reward if ready else "От %d золота" % reward,32,GOLD)
	_label(panel,Rect2(28,66,424,32),"Срок · ещё %d ч      +2 известности" % remaining,19,CORAL if remaining <= plan.hours else IVORY)
	_shade(panel,Rect2(28,113,422,2),Color("b8986366"))
	_cost(panel,plan,ready)
	var reason: String = _sale_reason(true) if ready else plan.reason
	var delivery := "Передать %s №%d · 1 ч" % [recipe.name,current_id]
	var make_item := "Изготовить · %d ч" % plan.hours
	if ready:
		_label(panel,Rect2(26,115,426,57),game.item_name(item) if reason == "" else reason,18,MINT if reason == "" else CORAL)
		_button(panel,Rect2(26,179,426,53),delivery,ui.sell_item.bind(current_id,true),"gold",reason)
		_button(panel,Rect2(26,352,426,45),make_item,func(): ui.begin_recipe(kind),"plain",plan.reason)
	else:
		_button(panel,Rect2(26,259,426,53),make_item,func(): ui.begin_recipe(kind),"gold",reason)
		if reason == "" and remaining < plan.hours: reason = "На изготовление не хватит времени."
		if reason != "": _label(panel,Rect2(20,316,438,53),reason,16,CORAL,true)
	_summary(panel,"weapon","Оружие на складе",20)
	_summary(panel,"armor","Броня на складе",249)

func _recipe(kind: int) -> Dictionary:
	var draft: Dictionary = game.manual_draft
	var quality := clampi(int(draft.get("quality",0)),0,game.level - 1)
	var processing := State.Equipment.normalize_processing(kind,draft.get("processing","standard"))
	var material: String = draft.get("material","") if draft.get("kind") == kind else ""
	var stats: Dictionary = game.craft_plan(kind,quality,processing,material)
	stats.reason = game.craft_reason(kind,quality,processing,material)
	stats.sample = {"kind":kind,"quality":quality,"processing":processing}
	if material != "": stats.sample.material_id = material
	return stats

func _cost(panel: Control, plan: Dictionary, ready: bool) -> void:
	var cost: Vector2i = plan.cost
	var y := 292 if ready else 184
	var heading := "Материалы для Q%d" % (plan.sample.quality+1)
	if plan.sample.has("material_id"): heading = "%s · %d зол." % [game.item_material(plan.sample),plan.gold]
	if plan.sample.processing != "standard": heading += " · " + State.Equipment.VARIANTS[plan.sample.processing]
	_label(panel,Rect2(26,y - 48,426,43),heading,18,IVORY)
	var x := 26
	for key in ["iron","wood"]:
		var have: int = game.get(key)
		var need := cost.x if key == "iron" else cost.y
		_icon(panel,Rect2(x,y + 2,65,57),key)
		var amount := _label(panel,Rect2(x + 76,y,132,58),"%d / %d" % [have,need],22,MINT if have >= need else CORAL)
		amount.mouse_filter = Control.MOUSE_FILTER_STOP
		amount.tooltip_text = GOODS[key] + " · есть / нужно"
		x += 220

func _summary(panel: Control, category: String, title: String, x: int) -> void:
	var stock := items.filter(func(item): return State.RECIPES[item.kind].category == category)
	var open := func():
		ui.selected_item = stock.front().id if not stock.is_empty() else -1
		ui.trigger("inventory")
	var tile := _button(panel,Rect2(x,425,209,59),"",open)
	tile.tooltip_text = "Открыть склад"
	_label(tile,Rect2(0,0,209,30),title,15,MINT,true)
	_label(tile,Rect2(0,26,209,31),str(stock.size()),19,IVORY,true)
