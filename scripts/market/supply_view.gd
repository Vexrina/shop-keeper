extends Control

const Stage = preload("res://scripts/market/supply_stage.gd")
const Preview = preload("res://scripts/common/model_preview.gd")
const Supply = preload("res://scripts/market/supply_rules.gd")
const Palette = preload("res://scripts/common/map_theme.gd")
const Dialogue = preload("res://scripts/npc/counter_dialogue.gd")
const TITLES := {"iron":"Железо","wood":"Дерево","food":"Хлеб","water":"Вода","medicine":"Лекарства"}
const VIEW := Vector2(1280,720)
const DARK := Color("10201d")
const INK := Color("142624f5")
const BRASS := Color("edc078")
const LINE := Color("dbb97575")

var ui
var game
var stage := Stage.new()
var canvas := Control.new()
var heading := HBoxContainer.new()
var actions := VBoxContainer.new()
var card := PanelContainer.new()
var tags := Control.new()
var dialogue: Dialogue
var focus := ""
var tool := 0
var group := -1
var limit := 20

func present(host) -> void:
	ui = host
	game = host.game
	name = "SupplyView"
	theme = Palette.create()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = DARK
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(canvas)
	canvas.size = VIEW
	resized.connect(_fit)
	_fit()
	stage.hour = game.hours%24
	if ui.supply_selection in game.Workshop.FITTINGS: stage.fittings = game.Workshop.FITTINGS.keys()
	add_child(stage)
	var picture := TextureRect.new()
	picture.texture = stage.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	_put(picture,Rect2(Vector2.ZERO,VIEW))
	_fade(Rect2(0,0,1280,139),Vector2.DOWN)
	_fade(Rect2(0,553,1280,167),Vector2.UP)
	_fade(Rect2(838,0,442,720),Vector2.LEFT)
	_put(tags,Rect2(Vector2.ZERO,VIEW))
	_card()
	_header()
	if stage.closed:
		_closed_market()
		return
	if not stage.fittings.is_empty():
		for id in stage.fittings: _target(id,game.Workshop.FITTINGS[id].name)
		_select(ui.supply_selection)
		return
	for id in Stage.NEIGHBORS:
		_target(id,Supply.REQUESTS[id].who)
	for id in Stage.STALLS:
		_target(id,TITLES[id])
	var choice: String = ui.supply_selection
	_select(choice if choice in Stage.STALLS or choice in Stage.NEIGHBORS else "iron")

func _fit() -> void:
	var ratio := minf(size.x/VIEW.x,size.y/VIEW.y)
	canvas.scale = Vector2.ONE*ratio
	canvas.position = (size-VIEW*ratio)*0.5

func _put(control: Control, area: Rect2) -> void:
	canvas.add_child(control)
	control.position = area.position
	control.size = area.size

func _fade(area: Rect2, direction: Vector2) -> void:
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color("091716ee"),Color("09171600")])
	ramp.fill_from = (Vector2.ONE-direction)*0.5
	ramp.fill_to = ramp.fill_from+direction
	var strip := TextureRect.new()
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.texture = ramp
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	_put(strip,area)

func _header() -> void:
	heading.add_theme_constant_override("separation",16)
	_put(heading,Rect2(31,17,1222,44))
	_text("Городской рынок",Palette.IVORY,25,heading)
	_text("◆",BRASS,11,heading)
	_text(game.clock_text(),Palette.IVORY,17,heading)
	var coin := Control.new()
	coin.custom_minimum_size.x = 21
	heading.add_child(coin)
	coin.draw.connect(func():
		var at := coin.size*0.5
		coin.draw_circle(at+Vector2.DOWN*2,11,Color("8a5226"),true,-1,true)
		coin.draw_circle(at,11,BRASS,true,-1,true)
		coin.draw_circle(at,8,Color("b76f29"),true,-1,true)
		coin.draw_colored_polygon(PackedVector2Array([at+Vector2.UP*6,at+Vector2.RIGHT*4,at+Vector2.DOWN*6,at+Vector2.LEFT*4]),Color("ffeaad")))
	_text("%d золота" % game.gold,BRASS,19,heading).size_flags_horizontal = SIZE_EXPAND_FILL
	if not stage.closed:
		if stage.fittings.is_empty(): _button("Оснащение",ui.visit_stall.bind(game.Workshop.FITTINGS.keys().front()),"",heading)
		else: _button("К товарам",ui.visit_stall.bind("iron"),"",heading)
	if stage.fittings.is_empty() and not stage.closed and game.party_unlocked and game.phase in [1,2]:
		_button("Гонец спасён  ✓" if game.personal_done else "Просьба мэра",_mayor,"",heading)
	if stage.fittings.is_empty() and not stage.closed and game.phase == 2: _button("Снабдить фронт",_front,"",heading)
	_button("Карта",ui.open_ledger.bind(5),"",heading)
	_button("Закрыть  ×",ui.close_modal,"",heading)

func _closed_market() -> void:
	tags.hide()
	_text("Рынок закрыт",Palette.IVORY,26)
	_text("Торговля с %02d:00 до %02d:00" % [Supply.OPEN_HOUR,Supply.CLOSE_HOUR],BRASS)
	if _resume_work(): return
	if not game.can_act():
		_text(game.blocked_reason(),Palette.CORAL,15)
		return
	var wait := Supply.until_open(game.hours)
	if not game.orders.is_empty() and game.orders[0].due < game.hours+wait:
		_text("До утра истечёт срок заказа.",Palette.CORAL,15)
	_button("Ждать открытия  ·  %d ч" % wait,func(): ui.act(game.wait_hours(wait)),"",actions,true)

func _card() -> void:
	var frame := VBoxContainer.new()
	frame.alignment = BoxContainer.ALIGNMENT_CENTER
	_put(frame,Rect2(912,76,342,626))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10201df0")
	style.border_color = LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(18)
	style.shadow_color = Color("0d0e0e64")
	style.shadow_size = 12
	card.add_theme_stylebox_override("panel",style)
	frame.add_child(card)
	card.add_child(actions)
	actions.add_theme_constant_override("separation",9)

func _target(id: String, title: String) -> void:
	var area := stage.target(id)
	var tag := Button.new()
	tag.name = "Select_"+id
	tag.text = title
	tag.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tag.pressed.connect(_select.bind(id))
	tag.mouse_entered.connect(func(): stage.hover = id)
	tag.mouse_exited.connect(func():
		if stage.hover == id: stage.hover = "")
	for state in ["normal","hover","focus","pressed","hover_pressed"]:
		tag.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",Color.TRANSPARENT)
		tag.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	tags.add_child(tag)
	tag.position = area.position
	tag.size = area.size
	tag.draw.connect(_draw_target.bind(tag,id))

func _draw_target(tag: Button, id: String) -> void:
	var over := tag.is_hovered() or tag.has_focus()
	var person := id in Stage.NEIGHBORS
	var text := tag.text
	var chosen := focus == id
	var font := tag.get_theme_default_font()
	var tint := BRASS if chosen or over else Palette.IVORY
	if person:
		var done: bool = id in game.quest_flags
		var point := Vector2(tag.size.x*0.5,20)
		if not over:
			var fill := Palette.SAGE if done else BRASS
			var shape := PackedVector2Array([point+Vector2.UP*17,point+Vector2.RIGHT*15,point+Vector2.DOWN*17,point+Vector2.LEFT*15])
			tag.draw_colored_polygon(shape,INK)
			shape.append(shape[0])
			tag.draw_polyline(shape,fill,1.8,true)
			tag.draw_string(font,point+Vector2(-13,6),"✓" if done else "!",HORIZONTAL_ALIGNMENT_CENTER,26,17,fill)
			return
	elif id not in stage.fittings:
		text += "  ·  %d" % game.get(id)
	var width := ceilf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)+26
	var box := Rect2(roundf((tag.size.x-width)/2),3 if person else 213,width,34)
	var style := StyleBoxFlat.new()
	style.bg_color = BRASS if chosen else INK
	style.border_color = BRASS if over else LINE
	style.set_corner_radius_all(4)
	style.set_border_width_all(1)
	tag.draw_style_box(style,box)
	tag.draw_string(font,box.position+Vector2(0,23),text,HORIZONTAL_ALIGNMENT_CENTER,width,16,DARK if chosen else tint)
	if chosen:
		var tip := Vector2(box.get_center().x,box.position.y)
		tag.draw_colored_polygon(PackedVector2Array([tip+Vector2(-8,0),tip+Vector2(0,-8),tip+Vector2(8,0)]),BRASS)

func _button(title: String, callback: Callable, reason := "", parent: Node = actions, main := false) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason
	button.mouse_default_cursor_shape = CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size",16)
	for mode in ["normal","pressed","hover","focus"]:
		var active: bool = mode != "normal"
		var style := StyleBoxFlat.new()
		style.set_content_margin_all(10)
		style.set_corner_radius_all(4)
		style.bg_color = Color("344c43") if active else Color("1c322ef0")
		if main: style.bg_color = Color("ffdfa2") if active else BRASS
		style.border_color = BRASS if active or main else Color("6b89796e")
		style.set_border_width_all(1)
		button.add_theme_stylebox_override(mode,style)
		if main: button.add_theme_color_override("font_color" if mode == "normal" else "font_"+mode+"_color",DARK)
	parent.add_child(button)
	if button.disabled: _text(reason,Palette.CORAL,15)
	return button

func _text(words: String, tint := Palette.IVORY, font := 17, parent: Node = actions) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size",font)
	label.add_theme_color_override("font_color",tint)
	if parent == actions: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _divider(title: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	actions.add_child(row)
	_text(title,Palette.GOLD,19,row)
	var line := ColorRect.new()
	line.color = LINE
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	line.custom_minimum_size.y = 1
	row.add_child(line)
	_text("◆",BRASS,10,row)

func _clear() -> void:
	for node in actions.get_children():
		actions.remove_child(node)
		node.queue_free()
	if dialogue:
		canvas.remove_child(dialogue)
		dialogue.queue_free()
		dialogue = null
	heading.show()
	tags.show()
	card.show()
	_resume_work()

func _resume_work() -> bool:
	if game.work.is_empty() or game.has_event(): return false
	_button("Продолжить дело  ·  %d ч" % game.work.remaining,func(): ui.act(game.continue_work()))
	return true

func _select(id: String) -> void:
	if focus != id and id in Supply.ARTELS:
		var total: int = game.get(id)+game.GOODS[id].amount
		limit = int(game.supply.get(id,{}).get("limit",40 if total > 20 else 20))
	if focus != "" and focus != id: ui.play_sound("place")
	focus = id
	_clear()
	stage.choose(id)
	if id in Stage.NEIGHBORS:
		_request()
	else:
		ui.supply_selection = id
		if stage.move and stage.move.is_running():
			tags.hide()
			stage.move.finished.connect(tags.show)
		for tag in tags.get_children(): tag.queue_redraw()
		if id in stage.fittings: _fitting()
		else: _offer()

func _fitting() -> void:
	var part: Dictionary = game.Workshop.FITTINGS[focus]
	_text(part.name,BRASS,24)
	_text("Откроется рецепт · " + part.product,Palette.IVORY,18)
	if game.workstations[focus]:
		_text("Уже установлено",Palette.SAGE)
	elif focus in game.crates:
		_button("Найти ящик во дворе",ui.find_crate.bind(focus))
	else:
		_text("Ящик доставят во двор",Palette.SAGE)
		_text("Установка %s · %d ч" % [part.place,part.hours],Palette.IVORY,15)
		var reason: String = game.Workshop.buy_reason(game,focus)
		_button("Купить · %d зол." % part.cost,ui.buy_fitting.bind(focus),reason,actions,true)

func _request() -> void:
	heading.hide()
	card.hide()
	tags.hide()
	dialogue = Dialogue.new()
	canvas.add_child(dialogue)
	var request: Dictionary = Supply.REQUESTS[focus]
	var done: bool = focus in game.quest_flags
	dialogue.say(request.who,"Спасибо, мастер. Мы помним твою помощь." if done else request.line)
	if not done:
		dialogue.note(request.name,BRASS)
		var key: String = request.goods
		var title := "Отдать %d %s  ·  %d ч" % [Supply.DONATION,game.GOODS[key].name,Supply.QUEST_HOURS]
		dialogue.choice(title,_deliver,Supply.quest_reason(game,focus))
		dialogue.note("+25 золота  ·  +1 известность  ·  +2 к отношениям",Palette.SAGE)
		if focus == "guard": dialogue.note("+1 к обороне",Palette.SAGE)
		if game.get(key) < Supply.DONATION: dialogue.choice("К товару",_select.bind(key))
	dialogue.choice("К прилавку",_back_to_goods)
	dialogue.choice("Покинуть рынок",ui.close_modal)

func _deliver() -> void:
	var goods: String = ui.supply_selection
	ui.supply_selection = focus
	ui.act(game.town_quest(focus))
	ui.supply_selection = goods

func _back_to_goods() -> void:
	_select(ui.supply_selection)

func _offer() -> void:
	var goods: Dictionary = game.GOODS[focus]
	var price: int = game.goods_price(focus)
	var title := HBoxContainer.new()
	actions.add_child(title)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(51,48)
	icon.texture = load("res://assets/art/materials/%s.svg" % focus)
	title.add_child(icon)
	title.add_theme_constant_override("separation",12)
	_text(TITLES[focus],Palette.IVORY,27,title)
	_text("На складе  %d  →  %d" % [game.get(focus),game.get(focus)+goods.amount],Palette.SAGE)
	_button("Купить ×%d  ·  %d зол.  ·  1 ч" % [goods.amount,price],func(): ui.act(game.buy(focus)),Supply.buy_reason(game,focus),actions,true)
	if focus not in Supply.ARTELS: return
	_divider("Обмен  ·  "+Supply.ARTELS[focus].name if not game.supply.has(focus) else Supply.ARTELS[focus].name)
	if game.phase >= 3:
		_text("Артель покинула тракт.",Palette.CORAL)
		return
	var deal: Dictionary = game.supply.get(focus,{})
	match deal.get("mode",""):
		"": _barter()
		"exchange":
			var cargo := Supply.shipment(game,focus)
			_text("%s  ·  %d %s" % [cargo.carrier,cargo.amount,goods.name])
			_wait(deal)
		_: _agreement(deal)

func _stepper(title: String, step: Callable) -> void:
	var row := HBoxContainer.new()
	actions.add_child(row)
	_button("‹",step.bind(-1),"",row)
	var label := _text(title,Palette.IVORY,16,row)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("›",step.bind(1),"",row)

func _barter() -> void:
	var blocked := Supply.route_reason(game)
	if blocked != "":
		_text(blocked,Palette.CORAL)
		return
	var tools := Supply.tools(game)
	var id := -1
	if tools.is_empty():
		_text(Supply.ARTELS[focus].job)
	else:
		var item: Dictionary = tools[tool]
		id = item.id
		_show_tool(item,tools.size())
	_stepper("Без охраны" if group < 0 else game.groups[group].name,
		func(delta): group = posmod(group+1+delta,game.groups.size()+1)-1; _select(focus))
	var quote := Supply.quote(game,focus,id,group)
	var cart := "В обход" if group < 0 else "Телегой"
	_text("%s  ·  %d %s через %d ч" % [cart,quote.amount,game.GOODS[focus].name,quote.hours],Palette.SAGE)
	if group >= 0:
		_text("%d зол.  ·  %d еды  ·  %d воды" % [quote.fee,quote.meal,quote.meal])
		_text("Охрана занята до возвращения.",Palette.IVORY,15)
	if game.phase == 2: _text("Закрытие тракта отнимет полгруза.",Palette.CORAL,15)
	if id >= 0:
		_button("Передать топор №%d" % id,func(): ui.act(Supply.exchange(game,focus,id,group)),quote.reason)
		return
	var draft: Dictionary = game.manual_draft
	var unfinished: bool = draft.get("kind",1) != 1 and (true in draft.get("placed",[]) or draft.get("stage","assembly") != "assembly")
	if unfinished: _button("Закончить начатое изделие",ui.begin_recipe.bind(draft.kind))
	else: _button("К верстаку  ·  топор",ui.begin_recipe.bind(1))

func _show_tool(item: Dictionary, count: int) -> void:
	var row := HBoxContainer.new()
	actions.add_child(row)
	var choose := func(delta): tool = posmod(tool+delta,count); _select(focus)
	if count > 1: _button("‹",choose.bind(-1),"",row)
	var model := Preview.new()
	model.name = "ToolPreview"
	model.custom_minimum_size = Vector2(63,58)
	model.item = item
	row.add_child(model)
	var material: String = "Усиленный" if item.material_id == "steel" else game.item_material(item)
	var details := _text("Топор №%d   ·   Q%d\n%s  ·  +%d" % [item.id,item.quality+1,material,item.power],Palette.IVORY,16,row)
	details.mouse_filter = MOUSE_FILTER_STOP
	details.tooltip_text = game.item_name(item)
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	if count > 1: _button("›",choose.bind(1),"",row)

func _agreement(deal: Dictionary) -> void:
	var goods: Dictionary = game.GOODS[focus]
	_text("%d %s за %d зол. каждые %d ч" % [goods.amount,goods.name,Supply.ARTELS[focus].price,Supply.PERIOD])
	var reason: String = "" if game.can_act() else game.blocked_reason()
	if deal.mode == "active":
		_text("Запас до %d" % deal.limit,Palette.SAGE)
		var cargo := Supply.shipment(game,focus)
		if not cargo.reason.is_empty(): _text(cargo.reason+" Без списания.",Palette.CORAL,15)
		_wait(deal)
		_button("Приостановить",_manage.bind("pause"),reason)
	else:
		if deal.mode == "paused": _text("Поставки приостановлены",Palette.CORAL)
		_stepper("Запас до %d" % limit,func(delta):
			limit = Supply.LIMITS[posmod(Supply.LIMITS.find(limit)+delta,Supply.LIMITS.size())]
			_select(focus))
		_text("Нет денег или места — пропускаем рейс без оплаты.",Palette.SAGE,15)
		var title := "Заключить договор" if deal.mode == "offer" else "Возобновить со следующего дня"
		_button(title,_manage.bind("start"),Supply.route_reason(game))
	if reason.is_empty(): _button("Расторгнуть договор",_confirm_cancel)

func _wait(deal: Dictionary) -> void:
	var hours: int = deal.due-game.hours
	_text("Рейс  ·  День %d, %02d:00" % [int(deal.due/24)+1,int(deal.due)%24])
	if game.can_act(): _button("Подождать %d ч" % hours,func(): ui.act(game.wait_hours(hours)))

func _manage(action: String) -> void:
	ui.act(Supply.manage(game,focus,action,limit))

func _confirm_cancel() -> void:
	_clear()
	_text(Supply.ARTELS[focus].name,Palette.GOLD,22)
	_text("Для нового договора потребуется ещё один топор.")
	_button("Расторгнуть",_manage.bind("cancel"))
	_button("Оставить",_select.bind(focus))

func _mayor() -> void:
	_clear()
	_text("Пропавший гонец",Palette.GOLD,22)
	if game.personal_done:
		_text("Гонец спасён  ✓",Palette.SAGE)
	else:
		_text("Степной тракт  ·  Свой отряд")
		_button("К походам",ui.open_ledger.bind(5))
	_button("К прилавку",_back_to_goods)

func _front() -> void:
	_clear()
	for i in game.zones.size():
		var zone: Dictionary = game.zones[i]
		var left: int = zone.fall_at+zone.delay-game.hours+game.war_start
		var status := "До захвата %d ч" % maxi(0,left) if zone.control == "friendly" else ("Занята" if zone.control == "occupied" else "Потеряна")
		_divider(game.ZONES[i].name)
		_text(status+"  ·  Задержка %d/36 ч" % zone.delay,Palette.SAGE,15)
		_button("Обоз  ·  3 железа, 4 еды  ·  4 ч",func(): ui.act(game.supply_zone(i)),Supply.zone_reason(game,i))
	_button("К операциям",ui.open_ledger.bind(5))
