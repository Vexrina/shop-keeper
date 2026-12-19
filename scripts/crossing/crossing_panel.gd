extends VBoxContainer

signal departed(message: String)
signal guide_hired(message: String)

const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")
const DepartureRules = preload("res://scripts/expeditions/departure_rules.gd")
const Captains = preload("res://scripts/crossing/crossing_captains.gd")
const CrossingBattle = preload("res://scripts/battle/crossing_battle.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Preview = preload("res://scripts/crossing/crossing_preview.gd")
const ModelPreview = preload("res://scripts/common/model_preview.gd")
const MapTheme = preload("res://scripts/common/map_theme.gd")
const INK := MapTheme.IVORY
const GOLD := MapTheme.GOLD
const RED := MapTheme.CORAL
const GREEN := MapTheme.SAGE
const DARK := Color("192522")

var game
var group := -1
var roster := []
var road := "river_track"
var purpose := Recon.SCOUT
var question := "landing"
var entry := "pier"
var retreat := Captains.DEFAULT_RETREAT
var pack := [3,3,0]
var feedback: Label
var launch: Button
var map: Control
var preview: Preview
var itinerary: Label
var command: Label
var cargo: Label
var wallet: Label
var mission: HBoxContainer
var roads: HBoxContainer
var party: VBoxContainer
var intel: HBoxContainer
var members := {}

func _ready() -> void:
	name = "CrossingPanel"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",12)
	var columns := row(self)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",16)
	var left := column(columns,1.58)
	mission = row(left)
	map = Region.map_view(game)
	map.name = "RegionMap"
	map.selected_road = road
	map.custom_minimum_size = Vector2(600,300)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.gui_input.connect(map_input)
	left.add_child(map)
	roads = row(left)
	var right := column(columns,1.0)
	party = column(right,1.0)
	party.size_flags_vertical = Control.SIZE_EXPAND_FILL
	intel = row(right)
	intel.custom_minimum_size.y = 182
	provisions()
	render()

static func report_details(state, result: Dictionary) -> String:
	var lines := PackedStringArray()
	if result.get("losses") is Array:
		var losses := PackedStringArray()
		for id in result.losses: losses.append(state.character(id).get("name",id))
		lines.append("Потери отряда — " + (", ".join(losses) if not losses.is_empty() else "нет") + ".")
	if result.get("shield_events") is Array:
		for event in result.shield_events:
			if not event is Dictionary or not event.has_all(["id","kind","round"]): continue
			var fighter: String = state.character(event.id).get("name",event.id)
			if event.kind == "light":
				lines.append("Ход %d · %s — дополнительный шаг с лёгким щитом." % [event.round,fighter])
			if event.kind == "cover" and event.has_all(["target_id","damage"]):
				var target: String = CrossingBattle.NAMES.get(event.target_id,state.character(event.target_id).get("name",event.target_id))
				lines.append("Ход %d · %s под прикрытием. %s принял удар на щит, урон %d." % [event.round,target,fighter,event.damage])
	return "\n".join(lines)

func line(parent: Node, words: String, color := INK, height := 16) -> Label:
	var label := Label.new()
	label.text = words
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",height)
	label.add_theme_color_override("font_color",color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(label)
	return label

func row(parent: Node) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",8)
	parent.add_child(box)
	return box

func column(parent: Node, ratio: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = ratio
	box.add_theme_constant_override("separation",8)
	parent.add_child(box)
	return box

func option(parent: Node, caption: String, callback: Callable, selected := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(callback)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size",15)
	style_button(button,selected)
	parent.add_child(button)
	return button

func style_button(button: Button, selected: bool, primary := false, portrait := false) -> void:
	for state in ["normal","hover","pressed","disabled"]:
		var style := get_theme_stylebox(state,"Button").duplicate() as StyleBoxFlat
		style.set_content_margin_all(5)
		if portrait: style.content_margin_top = maxf(0,button.get_parent().size.y - 36)
		if (primary or selected) and state != "disabled":
			style.bg_color = GOLD if primary else Color("364e43")
			style.border_color = GOLD
			if state == "hover": style.bg_color = style.bg_color.lightened(0.13)
			if state == "pressed": style.bg_color = style.bg_color.darkened(0.12)
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		button.remove_theme_color_override(key)
		if primary and state != "disabled": button.add_theme_color_override(key,DARK)
		elif selected and state == "normal": button.add_theme_color_override(key,GOLD)
		button.add_theme_stylebox_override(state,style)
	button.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	button.add_theme_color_override("font_focus_color",DARK if primary else GOLD)

func clear_choices(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func render() -> void:
	route_choices(mission)
	party_choices(party)

func road_at(point: Vector2) -> String:
	var pins: Dictionary = map.positions()
	if point.distance_to(pins.shop) < 20 or point.distance_to(pins.crossing) < 20: return ""
	var closest := 10.0
	var road_id := ""
	for id in Region.ROAD_IDS:
		if point.distance_to(pins[Region.road(id).via]) <= 26: return id
		var path: PackedVector2Array = map.tracks.get(id,PackedVector2Array())
		for i in range(1,path.size()):
			var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point,path[i-1],path[i]))
			if distance < closest:
				closest = distance
				road_id = id
	return road_id

func map_input(event: InputEvent) -> void:
	if not event is InputEventMouse: return
	var id := road_at(event.position)
	map.mouse_default_cursor_shape = Control.CURSOR_ARROW if id == "" else Control.CURSOR_POINTING_HAND
	map.tooltip_text = Region.road(id).get("name","")
	if id != "" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		choose_road(id)

func preview_input(event: InputEvent) -> void:
	if not event is InputEventMouse: return
	var id := preview.entrance_at(event.position)
	preview.mouse_default_cursor_shape = Control.CURSOR_ARROW if id == "" else Control.CURSOR_POINTING_HAND
	if id != "" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		entry = id
		route_choices(mission)

func route_choices(box: Node) -> void:
	clear_choices(box)
	clear_choices(roads)
	clear_choices(intel)
	var scout := purpose == Recon.SCOUT
	var info := CrossingBattle.preview(game.crossing.intel)
	var goals := row(box)
	goals.add_theme_constant_override("separation",2)
	goals.custom_minimum_size.x = 218
	option(goals,"Разведка",func(): purpose = Recon.SCOUT; route_choices(box),scout)
	option(goals,"Спасение",func(): purpose = Recon.RESCUE; route_choices(box),not scout)
	if scout:
		for id in Recon.questions(road):
			var ask := option(box,Recon.QUESTIONS[id],func(): question = id; route_choices(box),question == id)
			ask.tooltip_text = Recon.summary(road,game.hours,id)
	else:
		for id in info.entries:
			option(box,Recon.ENTRIES[id],func(): entry = id; route_choices(box),entry == id)
	map.selected_road = road
	for id in Region.ROAD_IDS:
		var path := Region.itinerary(id,game.hours,purpose)
		var choice := option(roads,"%s · %d ч" % [Region.road(id).name,path.total_hours],choose_road.bind(id),road == id)
		choice.tooltip_text = "Туда %d ч, обратно %d ч" % [path.outbound_hours,path.return_hours]
		if not scout: choice.tooltip_text += ", бой %d ч" % Region.BATTLE_HOURS
	var arrival: int = Region.itinerary(road,game.hours,purpose).return_at
	itinerary = line(roads,"Возврат · день %d, %02d:00" % [int(arrival / 24) + 1,arrival % 24],GOLD)
	itinerary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	itinerary.tooltip_text = Recon.summary(road,game.hours,question if scout else "")
	show_intel(info)
	update_quote()

func show_intel(info: Dictionary) -> void:
	preview = Preview.new(info,entry)
	preview.name = "CrossingPreview"
	preview.tooltip_text = "Паром · " + coordinate(info.ferry)
	if purpose == Recon.RESCUE: preview.gui_input.connect(preview_input)
	intel.add_child(preview)
	var legend := column(intel,1.0)
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := line(legend,"Паром  " + coordinate(info.ferry),GOLD,19)
	if info.people: title.text += "  ·  ждут %d" % info.people
	var patrol := PackedStringArray()
	for cell in info.patrol_positions: patrol.append(coordinate(cell))
	if patrol.is_empty():
		line(legend,"Дозор не изучен").tooltip_text = "Разведайте тропу по гряде."
	else:
		line(legend,"Дозор  " + " · ".join(patrol),RED)
	if game.crossing.intel.last_place != "":
		line(legend,Region.PLACES[game.crossing.intel.last_place],INK,15).tooltip_text = "Разведка дошла до этой точки."
	if "landing" not in info.entries:
		var reason := Recon.guide_reason(game)
		var guide := option(legend,"Нанять проводника · %d" % Recon.GUIDE_FEE,hire_guide)
		guide.tooltip_text = "Открыть нижний настил за %d золота. Этот путь также знают лесорубы." % Recon.GUIDE_FEE
		guide.disabled = not reason.is_empty()
		if guide.disabled:
			line(legend,reason,RED,14).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func coordinate(cell: int) -> String:
	var width: int = CrossingBattle.ROWS[0].length()
	return "%s%d" % [char(65 + cell % width),1 + cell / width]

func choose_road(id: String) -> void:
	road = id
	var available := Recon.questions(road)
	if question not in available: question = available.front()
	route_choices(mission)

func hire_guide() -> void:
	guide_hired.emit(Recon.hire_guide(game))
	route_choices(mission)

func party_choices(box: Node) -> void:
	clear_choices(box)
	members.clear()
	var groups := row(box)
	option(groups,"Свой отряд",func(): group = -1; party_choices(box),group == -1)
	for index in game.groups.size():
		var data: Dictionary = game.groups[index]
		var choice := option(groups,"%s · %d" % [data.name,data.fee],func(): group = index; party_choices(box),group == index)
		choice.tooltip_text = "%s\n%d золота · известность %d" % [data.build,data.fee,data.rep]
	var card := Captains.preview(game,group,retreat)
	var portraits := row(box)
	portraits.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if group == -1:
		own_team(portraits,box)
	else:
		for id in game.groups[group].member_ids:
			if game.character(id).alive: hired_member(portraits,id)
		if card.blocked != "":
			command = line(box,card.blocked,RED,15)
			command.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			captain_choices(column(box,1.0),card)
	update_quote()

func own_team(portraits: Node, box: Node) -> void:
	var available := DepartureRules.available_ids(game)
	var busy := PackedStringArray()
	for hero in game.heroes:
		var id: String = hero.character_id
		if game.occupation(id) in ["apprentice","battle","expedition"]:
			busy.append(DepartureRules.member_reason(game,id))
		if not hero.hired or not hero.alive: continue
		var tile := Control.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.custom_minimum_size = Vector2(78,128)
		portraits.add_child(tile)
		var choice := option(tile,"",toggle_member.bind(id))
		choice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tile.resized.connect(func(): style_button(choice,id in roster,false,true))
		choice.disabled = id not in available
		choice.tooltip_text = member_gear(id) if not choice.disabled else DepartureRules.member_reason(game,id)
		var portrait := show_member(choice,id)
		portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		portrait.offset_bottom = -36
		portrait.offset_top = 4
		if choice.disabled: portrait.modulate.a = 0.45
		members[id] = choice
	if members.is_empty():
		for index in 3:
			var id: String = game.heroes[index].character_id
			if game.character(id).alive: hired_member(portraits,id).modulate.a = 0.45
	command = line(box,"",GREEN)
	command.tooltip_text = "Выберите бойцов по порядку. Повторный щелчок отменяет выбор. Отход — по вашему решению."
	if not busy.is_empty():
		line(box," ".join(busy),GOLD,15).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	update_members()

func show_member(parent: Node, id: String) -> ModelPreview:
	var model := ModelPreview.new()
	model.person = game.character(id)
	model.equipment = game.equipment_items(id)
	model.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(model)
	return model

func hired_member(parent: Node, id: String) -> VBoxContainer:
	var tile := column(parent,1.0)
	tile.tooltip_text = member_gear(id)
	var model := show_member(tile,id)
	var caption := line(tile,game.character(id).name)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not game.character_available(id):
		model.modulate.a = 0.45
		tile.tooltip_text = game.character_status(id)
	return tile

func captain_choices(box: Node, card: Dictionary) -> void:
	clear_choices(box)
	var mode := "Автобой" if card.mode == "auto" else "Ручной бой"
	var title := "Командует %s" % card.name if card.replacement != "" else "Капитан %s" % card.name
	command = line(box,"%s   ·   Доверие %d/%d   ·   %s" % [title,card.trust,card.threshold,mode],GOLD)
	var details := PackedStringArray([card.reason,card.retreat_text])
	if card.replacement != "": details.append(card.replacement)
	if card.promise != "": details.append(card.promise)
	details.append_array(PackedStringArray(card.reasons))
	command.tooltip_text = "\n".join(details)
	if card.mode == "auto":
		var options := row(box)
		for key in Captains.RETREATS:
			var choice := option(options,Captains.RETREATS[key].name,choose_retreat.bind(key,box),key == retreat)
			choice.tooltip_text = Captains.retreat_text(key)
		var rule: Dictionary = Captains.RETREATS[retreat]
		line(box,"Отход · потери ≥ %d или здоровье ≤ %d%%" % [rule.loss_limit,rule.hp_percent],INK,15).tooltip_text = card.retreat_text

func choose_retreat(key: String, box: Node) -> void:
	retreat = key
	captain_choices(box,Captains.preview(game,group,retreat))
	update_quote()

func member_gear(id: String) -> String:
	var items := PackedStringArray()
	for item in game.equipment_items(id): items.append(game.item_name(item))
	var role: String = Equipment.CLASSES[game.character(id).class_id].name
	return "%s · %s" % [role,", ".join(items) if not items.is_empty() else "без снаряжения"]

func toggle_member(id: String) -> void:
	if id in roster: roster.erase(id)
	elif id in DepartureRules.available_ids(game): roster.append(id)
	update_members()
	update_quote()

func update_members() -> void:
	for id in members:
		var choice: Button = members[id]
		var place := roster.find(id)
		choice.text = ("%d · " % (place + 1) if place >= 0 else "+ ") + game.character(id).name
		choice.add_theme_font_size_override("font_size",14 if members.size() > 4 else 16)
		style_button(choice,place >= 0,false,true)
	command.text = "Ручной бой   ·   Выбрано %d" % roster.size() if not members.is_empty() else "Нет нанятых бойцов"

func provisions() -> void:
	var stock := row(self)
	stock.add_theme_constant_override("separation",12)
	var goods := ["food","water","medicine"]
	var names := ["Еда","Вода","Лекарства"]
	for i in pack.size():
		var supply := row(stock)
		supply.add_theme_constant_override("separation",2)
		var icon := TextureRect.new()
		icon.texture = load("res://assets/art/materials/%s.svg" % goods[i])
		icon.custom_minimum_size.x = 42
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = names[i]
		supply.add_child(icon)
		var amount := SpinBox.new()
		amount.max_value = 32
		amount.value = pack[i]
		amount.tooltip_text = names[i]
		amount.add_theme_color_override("up_icon_modulate",INK)
		amount.add_theme_color_override("down_icon_modulate",INK)
		amount.custom_minimum_size.x = 82
		amount.value_changed.connect(func(value): pack[i] = int(value); update_quote())
		supply.add_child(amount)
		line(supply," / %d" % game.get(goods[i]),INK,15).tooltip_text = names[i] + " на складе"
	var totals := column(stock,1.0)
	totals.add_theme_constant_override("separation",1)
	cargo = line(totals,"",INK,15)
	wallet = line(totals,"",GOLD,15)
	feedback = line(stock,"",INK,15)
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.size_flags_stretch_ratio = 2.0
	launch = option(stock,"",send_party)
	launch.size_flags_horizontal = Control.SIZE_SHRINK_END
	launch.custom_minimum_size = Vector2(286,52)
	launch.add_theme_font_size_override("font_size",17)
	style_button(launch,false,true)

func order_args() -> Array:
	return [0,group,pack[0],pack[1],pack[2],purpose,road,roster if group == -1 else [],
		question if purpose == Recon.SCOUT else "",entry,retreat]

func update_quote() -> void:
	var reason: String = game.departure_reason.callv(order_args())
	launch.disabled = not reason.is_empty()
	var fee := DepartureRules.fee(game,group)
	launch.text = "Отправить разведку" if purpose == Recon.SCOUT else "Начать спасение"
	if fee: launch.text += " · %d золота" % fee
	launch.tooltip_text = reason if launch.disabled else "Припасы и плата спишутся сразу. Подготовка займёт 1 ч пути."
	cargo.text = "Груз %d/32" % (pack[0] + pack[1] + pack[2])
	wallet.text = "%d золота" % game.gold
	var needed: int = Region.itinerary(road,game.hours,purpose).provisions
	var short := mini(pack[0],pack[1]) < needed
	feedback.text = reason if launch.disabled else "На путь · еда %d, вода %d" % [needed,needed]
	if short and not launch.disabled: feedback.text = "Мало припасов! Нужно по %d ед. еды и воды." % needed
	feedback.add_theme_color_override("font_color",RED if launch.disabled or short else INK)

func send_party() -> void:
	departed.emit(game.depart.callv(order_args()))
