extends Control

const Stage = preload("res://scripts/expeditions/party_stage.gd")
const Preview = preload("res://scripts/common/model_preview.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Palette = preload("res://scripts/common/map_theme.gd")
const GOLD := Palette.GOLD
const IVORY := Palette.IVORY
const SAGE := Palette.SAGE
const CORAL := Palette.CORAL

var book
var game
var stage: Stage
var actions: VBoxContainer
var mode: String
var selected := ""
var group_index := -1
var stock: Array
var item_index := 0
var details := false

func populate(ledger) -> void:
	name = "PartyView"
	book = ledger
	game = book.game
	theme = Palette.create()
	clip_contents = true
	if book.embedded:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		custom_minimum_size.y = 390
		size_flags_vertical = Control.SIZE_EXPAND_FILL
	mode = book.roster_mode if game.party_unlocked else "groups"
	stock = game.available_items()
	stock.reverse()
	for i in stock.size():
		if stock[i].id == book.preferred_item: item_index = i
	_show_roster()

func _initial_hero() -> String:
	var index: int = book.focused_hero
	if index >= game.heroes.size(): index = -1
	if not stock.is_empty() and (index < 0 or stock[item_index].id == book.preferred_item):
		for candidate in game.alive_party():
			var id: String = game.heroes[candidate].character_id
			if game.equipment_reason(id,stock[item_index].id).is_empty():
				if index < 0 or not game.equipment_reason(game.heroes[index].character_id,stock[item_index].id).is_empty():
					return id
	if index >= 0 and index < game.heroes.size(): return game.heroes[index].character_id
	var hired: Array = game.alive_party()
	return game.heroes[hired[0] if not hired.is_empty() else 0].character_id

func _show_roster() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	stage = Stage.new()
	add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.picked.connect(_select)
	var sets: Array = []
	if mode == "own":
		group_index = -1
		sets.append(game.heroes.map(func(hero): return hero.character_id))
		selected = _initial_hero()
	else:
		group_index = clampi(book.selected_group-1,0,game.groups.size()-1)
		for group in game.groups: sets.append(group.member_ids)
		selected = sets[group_index][0]
	stage.populate(game,sets,selected)
	var tabs := HBoxContainer.new()
	add_child(tabs)
	tabs.position = Vector2(18,16)
	tabs.add_theme_constant_override("separation",4)
	for value in ["own","groups"]:
		var title := "Свой отряд" if value == "own" else "Готовые группы"
		var tab := _button(tabs,title,_switch.bind(value))
		if value == mode:
			tab.add_theme_color_override("font_color",GOLD)
			var style: StyleBoxFlat = tab.get_theme_stylebox("normal").duplicate()
			style.border_color = GOLD
			style.border_width_bottom = 3
			tab.add_theme_stylebox_override("normal",style)
	_sidebar()
	_controls()

func _sidebar() -> void:
	var fade := TextureRect.new()
	var gradient := GradientTexture2D.new()
	gradient.gradient = Gradient.new()
	gradient.gradient.offsets = PackedFloat32Array([0.0,0.66,0.704,1.0])
	gradient.gradient.colors = PackedColorArray([Color("10201d00"),Color("10201d00"),Color("10201df0"),Color("10201dfd")])
	fade.texture = gradient
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	scroll.anchor_left = Stage.CENTER
	scroll.offset_left = 14
	scroll.offset_right = -12
	scroll.offset_top = 8
	scroll.offset_bottom = -8
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	actions = VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation",10)
	scroll.add_child(actions)

func _switch(value: String) -> void:
	if mode == value: return
	if game.party_unlocked:
		book.switch_roster(value)
		return
	mode = value
	details = false
	_show_roster()

func _select(id: String) -> void:
	selected = id
	details = false
	if mode == "own":
		book.focused_hero = game.hero_index(id)
		book.hero_requested.emit(book.focused_hero)
	else:
		for i in game.groups.size():
			if id in game.groups[i].member_ids: group_index = i
		book.selected_group = group_index+1
	stage.select(id)
	_controls()

func _line(words: String, tint := IVORY, height := 17, parent: Node = actions) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size",height)
	label.add_theme_color_override("font_color",tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, title: String, action: Callable, reason := "", hint := "") -> Button:
	var button := Button.new()
	button.text = title
	button.disabled = not reason.is_empty()
	button.tooltip_text = reason if button.disabled else hint
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.pressed.connect(action)
	button.add_theme_font_size_override("font_size",16)
	parent.add_child(button)
	return button

func _action(title: String, action: Callable, reason := "", hint := "") -> void:
	var button := _button(actions,title,action,reason,hint)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_color_override("font_color",GOLD)
	if reason != "": _line(reason,CORAL,15)

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation",8)
	actions.add_child(row)
	return row

func _controls() -> void:
	for child in actions.get_children():
		actions.remove_child(child)
		child.queue_free()
	var person: Dictionary = game.character(selected)
	var own := mode == "own"
	if not game.work.is_empty() and not game.has_event():
		_button(actions,"Продолжить дело · %d ч" % game.work.remaining,func(): book.act(game.continue_work()))
	if own:
		_line("В отряде %d/3    ·    Сила %d    ·    %d золота" % [game.alive_party().size(),game.party_power(),game.gold],SAGE,16)
	else:
		var team: Dictionary = game.groups[group_index]
		_line("%d/3 бойцов   ·   Сила %d   ·   Доверие %d/6" % [team.members,game.group_power(group_index),team.trust],SAGE,16)
	var head := _row()
	_line(person.name,GOLD,29,head)
	var more := _button(head,"Назад" if details else "Подробнее",_toggle)
	more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var job: Dictionary = Equipment.CLASSES[person.class_id]
	var status: String = game.character_status(selected)
	if not own and game.occupation(selected) in ["party","visitor"]: status = ""
	_line("%s  ·  Сила %d" % [job.name,game.character_power(selected)]+("  ·  "+status if status != "" else ""),IVORY,17)
	if details:
		_details(person,job)
		return
	var index: int = game.hero_index(selected)
	var hired: bool = own and game.heroes[index].hired and person.alive
	_slots(hired)
	if not own:
		_contract()
	elif not game.party_unlocked:
		_unlock()
	elif not person.alive:
		_line("Погиб. Снаряжение утрачено.",CORAL)
	elif not hired:
		_action("Нанять · %d золота · 2 ч" % game.recruit_cost(index),func(): book.act(game.recruit(index)),game.recruit_reason(index))
	else:
		_outfit(index)

func _toggle() -> void:
	details = not details
	_controls()

func _details(person: Dictionary, job: Dictionary) -> void:
	_line("Отношения  %d" % person.relationship,SAGE)
	_line(job.effect)
	var compatible := PackedStringArray()
	for recipe in game.RECIPES:
		if recipe.id in job.types: compatible.append(recipe.name)
	_line("Подходит  ·  "+", ".join(compatible),GOLD,16)
	for item in game.equipment_items(selected):
		_line("%s  ·  Сила %d" % [game.item_name(item),item.power],IVORY,16)
		if item.slot == "offhand": _line(Equipment.SHIELD_EFFECTS[item.processing],SAGE,16)
	if mode == "groups":
		_line("Доверие группы",GOLD)
		_line("2 — маршрут и груз\n4 — события в пути\n6 — тактика",IVORY,16)
		_line("Опасный приказ могут отклонить.",SAGE,15)
	else:
		_line("Знакомство даёт скидку до 10 золота при найме.",SAGE,16)

func _slots(editable: bool) -> void:
	var gear: Array = game.equipment_items(selected)
	for slot in Equipment.SLOTS:
		var label := "Оружие" if slot == "weapon" else "Щит"
		var matches := gear.filter(func(item): return item.slot == slot)
		if matches.is_empty():
			if mode == "own": _line(label + "  ·  —",Color("bac6bc"),16)
			continue
		var item: Dictionary = matches[0]
		var line := _row()
		var title: String = game.RECIPES[item.kind].name
		if slot == "offhand": title = Equipment.VARIANTS[item.processing]+" щит"
		if item.id > 0: title += " #%d" % item.id
		var description := _line("%s  ·  +%d" % [title,item.power],IVORY,17,line)
		description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		description.mouse_filter = Control.MOUSE_FILTER_STOP
		description.tooltip_text = game.item_name(item)
		if editable:
			var reason := ""
			if not game.can_act(): reason = game.blocked_reason()
			elif game.character_on_expedition(selected): reason = "Снаряжение в походе."
			_button(line,"Снять",_remove.bind(slot),reason,"Снять: "+label).name = "Remove_"+slot
		if slot == "offhand": description.tooltip_text += "\n" + Equipment.SHIELD_EFFECTS[item.processing]

func _remove(slot: String) -> void:
	book.act(game.unequip_character(selected,slot))

func _unlock() -> void:
	var reason := ""
	if not game.can_act(): reason = game.blocked_reason()
	elif game.phase < 1: reason = "Сначала получите лицензию гильдии."
	elif game.reputation < 8: reason = "Известность %d/8" % game.reputation
	elif game.gold < 60: reason = "Не хватает золота."
	_action("Открыть свой отряд · 60 золота · 2 ч",func(): book.act(game.unlock_party()),reason)
	if game.phase == 0: _button(actions,"В гильдию",book.navigate.bind(0))

func _contract() -> void:
	var team: Dictionary = game.groups[group_index]
	_line("%d золота  ·  Известность %d" % [team.fee,team.rep],GOLD)
	var reason: String = game.departure_reason(0,group_index,book.packed_food,book.packed_water,book.packed_medicine,"gather")
	if reason != "": _line(reason,CORAL,15)
	_action("Подготовить контракт: "+team.name,book.prepare_contract.bind(group_index),"","Плата списывается только при отправке.")
	if game.phase == 0: _button(actions,"В гильдию",book.navigate.bind(0))

func _outfit(index: int) -> void:
	if not stock.is_empty():
		var item: Dictionary = stock[item_index]
		var old: Dictionary = game.item_by_id(game.character(selected).equipment[item.slot])
		var difference := int(item.power)-int(old.get("power",0))
		var picker := _row()
		if stock.size() > 1: _button(picker,"‹",_browse.bind(-1),"","Предыдущий предмет")
		var art := Preview.new()
		art.item = item
		art.custom_minimum_size = Vector2(66,86)
		picker.add_child(art)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		picker.add_child(words)
		var caption := _line(game.item_name(item),IVORY,16,words)
		caption.max_lines_visible = 2
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.mouse_filter = Control.MOUSE_FILTER_STOP
		caption.tooltip_text = game.item_name(item)
		_line("Сила %d  (%+d)" % [item.power,difference],SAGE if difference >= 0 else CORAL,15,words)
		if stock.size() > 1: _button(picker,"›",_browse.bind(1),"","Следующий предмет")
		if item.slot == "offhand": _line(Equipment.SHIELD_EFFECTS[item.processing],SAGE,15)
		_action("Надеть #%d" % item.id,_equip.bind(index,item.id),game.equipment_reason(selected,item.id))
	else:
		_line("На складе нет свободных вещей.",SAGE,16)
	var block := ""
	if not game.can_act(): block = game.blocked_reason()
	elif not game.own_expedition().is_empty(): block = "Дождитесь возвращения своего отряда."
	_button(actions,"Отпустить из отряда",func(): book.act(game.dismiss(index)),block,"Снаряжение вернётся на склад, отношения сохранятся.")

func _browse(step: int) -> void:
	item_index = posmod(item_index+step,stock.size())
	_controls()

func _equip(index: int, item_id: int) -> void:
	book.focused_hero = index
	book.hero_requested.emit(index)
	book.act(game.equip_character(selected,item_id))
