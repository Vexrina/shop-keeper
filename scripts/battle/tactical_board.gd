extends PanelContainer

const Rules = preload("res://scripts/battle/tactical_rules.gd")
const Field = Rules.CrossingBattle
const CrossingMap = preload("res://scripts/battle/crossing_board.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Palette = preload("res://scripts/common/map_theme.gd")
const People = preload("res://scripts/npc/character_catalog.gd")
const Portrait = preload("res://scripts/common/model_preview.gd")
const INK := Palette.IVORY
const TEAL := Palette.SAGE
const RED := Palette.CORAL
const CREAM := Palette.IVORY
const BACK := Color("10201ee6")

signal changed()
signal finished(result: Dictionary)
signal save_requested()
signal leave_practice()
signal restart_practice()

var practice := false
var battle: Dictionary
var status: Label
var heading: Label
var last_damage := {}
var details: Label
var execute: Button
var choices: HBoxContainer
var layout: Control
var chart: CrossingMap
var viewport: SubViewport
var pieces: Node3D
var warning: PanelContainer
var pending: Dictionary
var roster := {}
var plans_panel: VBoxContainer
var plans_dirty := true
var fight_menu: VBoxContainer
var rounds: Label
var objective: Label
var portrait: Control
var hints: Label
var pickup: Button
var sail: Button
var turn: Button
var actions: HBoxContainer
var bars: Control
var hp_at_start := {}
var camera_tips: Label
var show_camera_help := true

static func training_battle() -> Dictionary:
	var characters := People.create()
	var members := []
	for id in ["borin","mira","elian"]:
		var unit: Dictionary = characters[id]
		unit.hp = 12
		var type: String = {"borin":"sword","mira":"axe","elian":"staff"}[id]
		unit.equipment_items = [{"id":members.size()+1,"type_id":type,"power":4}]
		if id == "borin": unit.equipment_items.append({"id":4,"type_id":"shield","processing":"reinforced"})
		members.append(unit)
	return Rules.start({"encounter_id":"practice","purpose":Field.PURPOSE,"control":"player",
		"members":members,"enemy":9,"entry":"pier"})

func bind(state: Dictionary) -> void:
	battle = state
	if is_node_ready(): build()

func _ready() -> void:
	theme = Palette.create()
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	build()

func coord(cell: int) -> String:
	return "%s%d" % [char(65 + cell % Rules.width(battle)),1 + cell / Rules.width(battle)]

func place(node: Control, anchor: Vector2, rect: Rect2) -> void:
	node.anchor_left = anchor.x
	node.anchor_right = anchor.x
	node.anchor_top = anchor.y
	node.anchor_bottom = anchor.y
	node.offset_left = rect.position.x
	node.offset_top = rect.position.y
	node.offset_right = rect.end.x
	node.offset_bottom = rect.end.y

func build() -> void:
	cancel_warning()
	if layout:
		remove_child(layout)
		layout.queue_free()
	layout = Control.new()
	add_child(layout)
	if battle.is_empty(): return
	roster.clear()
	hp_at_start.clear()
	for person in battle.units + battle.get("travellers",{}).values():
		roster[person.id] = person
		hp_at_start[person.id] = int(person.hp)
	chart = CrossingMap.new()
	layout.add_child(chart)
	chart.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chart.selected.connect(show_command)
	chart.activate.connect(execute_selected)
	chart.hovered.connect(func(info: String):
		hints.text = info
		hints.visible = not info.is_empty() and not execute.visible)
	chart.mouse_exited.connect(func():
		chart.mouse_position = Vector2(-1,-1)
		chart.set_hover(-1))
	viewport = chart.viewport
	pieces = chart.pieces
	gradient(Vector2.DOWN,0.17)
	gradient(Vector2.UP,0.23)
	var mission := VBoxContainer.new()
	layout.add_child(mission)
	place(mission,Vector2.ZERO,Rect2(28,20,400,64))
	mission.mouse_filter = MOUSE_FILTER_IGNORE
	rounds = label(mission,"",15,Palette.GOLD)
	objective = label(mission,"",22,CREAM)
	var controls := row(layout)
	controls.alignment = BoxContainer.ALIGNMENT_END
	place(controls,Vector2.RIGHT,Rect2(-520,20,496,40))
	control(controls,"Прогноз  ·  Tab" if Rules.is_crossing(battle) else "Отряд  ·  Tab",toggle_plans)
	control(controls,"Бой  ·  Esc",toggle_menu)
	if practice: control(controls,"В лавку",func(): leave_practice.emit())
	var hero := Control.new()
	layout.add_child(hero)
	hero.mouse_filter = MOUSE_FILTER_IGNORE
	place(hero,Vector2.DOWN,Rect2(24,-121,256,106))
	portrait = Portrait.new()
	update_portrait(battle.units[int(battle.active)])
	hero.add_child(portrait)
	place(portrait,Vector2.ZERO,Rect2(0,0,72,108))
	status = label(hero,"",22)
	place(status,Vector2.ZERO,Rect2(78,20,198,30))
	bars = Control.new()
	bars.mouse_filter = MOUSE_FILTER_IGNORE
	hero.add_child(bars)
	place(bars,Vector2.ZERO,Rect2(79,57,117,10))
	bars.draw.connect(draw_vitals)
	camera_tips = label(layout,"ПКМ  обзор   ·   Q / E  поворот   ·   Колесо  масштаб   ·   WASD  сдвиг   ·   Home  центр",14,Color("d8e6db"))
	camera_tips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(camera_tips,Vector2(0.5,1),Rect2(-382,-39,764,25))
	hints = label(layout,"",17,CREAM)
	place(hints,Vector2(0.5,1),Rect2(-360,-94,720,38))
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hints.hide()
	actions = row(layout)
	place(actions,Vector2(0.5,1),Rect2(-340,-106,680,56))
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	details = label(actions,"",16,CREAM)
	details.custom_minimum_size.x = 416
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	execute = control(actions,"",execute_selected,Palette.GOLD)
	choices = row(layout)
	choices.alignment = BoxContainer.ALIGNMENT_END
	place(choices,Vector2.ONE,Rect2(-439,-83,415,56))
	pickup = control(choices,"Забрать ящик · 1 ОД",play.bind("take_tools",Field.TOOLS),Palette.GOLD)
	sail = control(choices,"Отчалить · 1 ОД",play.bind("depart",Field.ROPE),Palette.GOLD)
	turn = control(choices,"Завершить ход",play.bind("wait",-1))
	turn.tooltip_text = "Пробел — передать ход"
	plans_panel = panel(layout,BACK,14)
	place(plans_panel.get_parent(),Vector2.RIGHT,Rect2(-446,74,422,0))
	plans_panel.get_parent().hide()
	fight_menu = panel(layout,BACK,14)
	place(fight_menu.get_parent(),Vector2.RIGHT,Rect2(-354,74,330,0))
	fight_menu.get_parent().hide()
	control(fight_menu,"Продолжить",toggle_menu)
	if practice:
		control(fight_menu,"Начать заново",func(): restart_practice.emit())
		control(fight_menu,"Выйти из тренировки",func(): leave_practice.emit())
	else:
		control(fight_menu,"Сохранить бой",func(): save_requested.emit(); toggle_menu())
	control(fight_menu,"Уйти отрядом без парома" if Rules.is_crossing(battle) else "Отступить",play.bind("retreat",-1),RED)
	refresh()

func gradient(direction: Vector2, amount: float) -> void:
	var shade := TextureRect.new()
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("081818f5"),Color("08181800")])
	fade.fill_from = Vector2(0,1 if direction == Vector2.UP else 0)
	fade.fill_to = fade.fill_from+direction*amount
	shade.texture = fade
	layout.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func draw_vitals() -> void:
	var unit: Dictionary = battle.units[int(battle.active)]
	bars.draw_rect(Rect2(0,0,132,5),Color("0c1917"))
	bars.draw_rect(Rect2(0,0,132*float(unit.hp)/maxi(1,hp_at_start[unit.id]),5),TEAL)
	var font := get_theme_default_font()
	bars.draw_string(font,Vector2(140,8),str(unit.hp),HORIZONTAL_ALIGNMENT_LEFT,-1,15,TEAL)
	for i in (3 if unit.class_id == "scout" else 2):
		var pos := Vector2(6+i*20,24)
		bars.draw_colored_polygon(PackedVector2Array([pos+Vector2.UP*6,pos+Vector2.RIGHT*6,pos+Vector2.DOWN*6,pos+Vector2.LEFT*6]),Palette.GOLD if i < battle.ap else Color("4a5d59"))
	bars.draw_string(font,Vector2(71,29),"%d ОД" % battle.ap,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Palette.GOLD)

func toggle_menu() -> void:
	plans_panel.get_parent().hide()
	fight_menu.get_parent().visible = not fight_menu.get_parent().visible
	sync_overlay()

func toggle_plans() -> void:
	fight_menu.get_parent().hide()
	if not plans_panel.get_parent().visible and plans_dirty: update_plans()
	plans_panel.get_parent().visible = not plans_panel.get_parent().visible
	sync_overlay()

func sync_overlay() -> void:
	camera_tips.visible = fight_menu.get_parent().visible or show_camera_help
	chart.show_plans = plans_panel.get_parent().visible
	chart.overlay.queue_redraw()
	chart.enabled = not fight_menu.get_parent().visible and pending.is_empty()

func play(action: String, cell: int) -> void:
	if not pending.is_empty() or battle.is_empty() or battle.outcome != "": return
	if action == "retreat" or action == "depart":
		var command := Rules.preview(battle,action,cell)
		if not command.is_empty(): ask_departure(command)
		return
	if chart.enabled: apply_command(action,cell)

func apply_command(action: String, cell: int) -> void:
	var before := {}
	for id in roster: before[id] = int(roster[id].hp)
	var strikes := []
	if not Rules.act(battle,action,cell,strikes): return
	show_camera_help = false
	var result := Rules.result(battle)
	show_damage(before)
	if result.is_empty():
		refresh()
		chart.play_strikes(strikes)
	else:
		chart.clear_highlights()
		layout.hide()
	changed.emit()
	if not result.is_empty(): finished.emit(result)

func refresh() -> void:
	if battle.is_empty() or battle.outcome != "":
		layout.hide()
		return
	var active: Dictionary = battle.units[int(battle.active)]
	var crossing := Rules.is_crossing(battle)
	camera_tips.visible = show_camera_help
	chart.show_turn(battle,Rules.forecast(battle),Rules.actions(battle))
	rounds.text = ("ТРЕНИРОВКА    /    " if practice else "")+"РАУНД  %d" % battle.round
	objective.text = "Одолейте пауков" if battle.units.back().name == Rules.SPIDER else "Одолейте дозор"
	if Rules.is_last_ferry(battle):
		rounds.text = "ПОСЛЕДНИЙ РЕЙС    /    " + rounds.text
		var order := "Прикройте посадку"
		if not battle.travellers.values().any(func(p): return p.hp > 0 and p.cell != Field.FERRY):
			order = "Отчальте у каната"
		elif not Rules.LastFerry.guided(battle,Field.ROPE):
			order = "Займите круг у каната"
		elif battle.son: order = "Сын ведёт семьи к воде"
		objective.text = "Семей на борту %d/3    ·    %s" % [Field.aboard(battle).size(),order]
	elif crossing:
		var count := Field.aboard(battle).size()
		objective.text = "На борту %d/3    ·    %s" % [count,"К канату" if count == 3 else "Защитите путь к парому"]
	status.text = active.name
	update_portrait(active)
	bars.queue_redraw()
	pickup.visible = crossing and Rules.legal(battle,"take_tools",Field.TOOLS)
	sail.visible = crossing and Rules.legal(battle,"depart",Field.ROPE)
	execute.hide()
	details.hide()
	hints.hide()
	plans_dirty = true
	if plans_panel.get_parent().visible: update_plans()

func update_portrait(active: Dictionary) -> void:
	if is_same(portrait.person,active): return
	portrait.person = active
	portrait.equipment = active.equipment_items

func update_plans() -> void:
	plans_dirty = false
	var crossing := Rules.is_crossing(battle)
	for child in plans_panel.get_children():
		plans_panel.remove_child(child)
		child.queue_free()
	var title := "Отряд"
	if Rules.is_last_ferry(battle):
		title = "Пристань и нижний настил" if battle.layout == Rules.LastFerry.LANDING else "Только пристань"
	elif crossing: title = Field.Recon.ENTRIES[battle.entry]
	heading = label(plans_panel,title,19,Palette.GOLD)
	for unit in battle.units:
		if unit.hp <= 0 or unit.enemy: continue
		var gear: String = Equipment.CLASSES[unit.class_id].name
		var shield := Equipment.shield_processing(unit.equipment_items)
		if shield != "": gear += "  ·  %s щит" % Equipment.VARIANTS[shield]
		label(plans_panel,"%s  ·  %s   %d зд.     %s" % [unit.name,coord(unit.cell),unit.hp,gear],15)
	if crossing:
		show_passengers(chart.forecast)
		show_patrol(chart.forecast)
		label(plans_panel,"Канат  ·  %s      %s" % [coord(Field.ROPE),pier_message()],14,Palette.GOLD)
	var hint := label(plans_panel,"Высота +1 к удару вниз    ·    Кусты −1 к урону\nВязкая земля 2 ОД    ·    Огонь −2 зд.",14,TEAL)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plans_panel.get_parent().reset_size()

func label(parent: Control, value: String, font_size := 16, color := INK) -> Label:
	var line := Label.new()
	line.text = value
	line.add_theme_font_size_override("font_size",font_size)
	line.add_theme_color_override("font_color",color)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_color_override("font_outline_color",Color("071211d4"))
	line.add_theme_constant_override("outline_size",4)
	parent.add_child(line)
	return line

func panel(parent: Control, color: Color, margin := 10) -> VBoxContainer:
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	for edge in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: style.set_content_margin(edge,margin)
	frame.add_theme_stylebox_override("panel",style)
	parent.add_child(frame)
	var box_layout := VBoxContainer.new()
	frame.add_child(box_layout)
	return box_layout

func row(parent: Control) -> HBoxContainer:
	var box_layout := HBoxContainer.new()
	box_layout.add_theme_constant_override("separation",8)
	box_layout.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(box_layout)
	return box_layout

func control(parent: Control, title: String, callback: Callable, color := INK) -> Button:
	var option := Button.new()
	option.text = title
	option.focus_mode = FOCUS_NONE
	option.custom_minimum_size.y = 40
	option.add_theme_font_size_override("font_size",16)
	for state in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
		option.add_theme_color_override(state,color)
	parent.add_child(option)
	option.pressed.connect(callback)
	return option

func show_passengers(plans: Dictionary) -> void:
	var people := panel(plans_panel,Color("214039"),10)
	var header := row(people)
	label(header,"После дозора · шаг к парому",17,CREAM).size_flags_horizontal = SIZE_EXPAND_FILL
	label(header,"На борту %d/3" % Field.aboard(battle).size(),16,Color("ffd582"))
	for id in Field.traveller_ids(battle):
		var person: Dictionary = battle.travellers[id]
		var plan: Dictionary = plans.travellers[id]
		var line := row(people)
		label(line,CrossingMap.MARKS[id],16,CrossingMap.TRACKS[id]).custom_minimum_size.x = 24
		label(line,person.name,16,CREAM).size_flags_horizontal = SIZE_EXPAND_FILL
		var hp := "%d" % person.hp
		if plan.hp != person.hp: hp += " → %d" % plan.hp
		label(line,hp+" зд.",15,CREAM)
		var step := coord(person.cell)
		if plan.aboard: step = "На борту"
		elif person.hp <= 0: step = "Выбыл"
		elif plan.hp <= 0: step += " · выбудет"
		elif plan.will_board: step += " → борт"
		elif plan.next == plan.cell: step += " · ждёт"
		else: step += " → " + coord(plan.next)
		var next := label(line,step,16,CrossingMap.TRACKS[id])
		next.custom_minimum_size.x = 102
		next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func show_patrol(plans: Dictionary) -> void:
	var patrol := panel(plans_panel,Color("252a26"))
	label(patrol,"Дозор после хода отряда",18,RED)
	if plans.enemies.is_empty(): label(patrol,"Путь свободен от дозора. Продолжайте посадку.")
	for order in plans.enemies:
		label(patrol,"%s  ·  %s" % [roster[order.id].name,order.intent],16)
		var action := "Ждёт на " + coord(order.cell)
		if order.action == "move": action = "Шаг на " + coord(order.cell)
		elif order.action == "attack":
			action = "Удар по %s" % coord(order.cell)
			if order.guard_id != "": action += "  ·  прикрывает " + roster[order.guard_id].name
			else: action += "  ·  " + roster[order.receiver_id].name
			action += "  −%d зд." % order.damage
		label(patrol,action,16,RED)
	for unit in battle.units:
		if unit.has("covering"):
			label(patrol,"Щит  ·  %s → %s" % [unit.name,roster[unit.covering].name],16,TEAL)

func pier_message() -> String:
	if Rules.is_last_ferry(battle):
		return "Сын ведёт очередь" if battle.son else "Для посадки держите бойца у каната"
	if battle.tools_carrier == "": return "Ящик на %s  ·  Донесите его до каната." % coord(Field.TOOLS)
	var carrier: Dictionary = roster[battle.tools_carrier]
	if carrier.hp <= 0: return "Ящик потерян."
	return "Ящик несёт %s  ·  %s" % [carrier.name,"Готов к погрузке" if Field.tools_ready(battle) else "Донесите до каната"]

func show_command(command: Dictionary) -> void:
	details.visible = not command.is_empty()
	execute.visible = details.visible
	hints.hide()
	pickup.visible = command.is_empty() and Rules.is_crossing(battle) and Rules.legal(battle,"take_tools",Field.TOOLS)
	sail.visible = command.is_empty() and Rules.is_crossing(battle) and Rules.legal(battle,"depart",Field.ROPE)
	if command.is_empty(): return
	if plans_panel.get_parent().visible: toggle_plans()
	var active: Dictionary = battle.units[int(battle.active)]
	execute.tooltip_text = ""
	var title: String = {"move":"Шаг","attack":"Удар","cover":"Прикрыть"}[command.action]
	execute.text = "%s · %d ОД" % [title,command.cost]
	execute.show()
	var lines := PackedStringArray()
	match command.action:
		"move":
			var path := PackedStringArray([coord(active.cell)])
			for cell in command.path: path.append(coord(cell))
			lines.append("%s  ·  %s" % [" → ".join(path),chart.terrain_name(command.cell)])
			if Rules.is_last_ferry(battle) and not battle.son and command.cell == Field.ROPE:
				lines.append("Семьи начнут посадку")
		"cover":
			lines.append("Под защитой · %s     Удар примет %s" % [roster[command.target_id].name,active.name])
			var projected := battle.duplicate(true)
			Rules.act(projected,command.action,command.cell)
			var damage := intercepted_damage(projected,active.id)
			if damage: lines[0] += " −%d зд." % damage
			execute.tooltip_text = "Один прямой удар до хода стража, пока стоят рядом."
		"attack": lines.append("Удар по " + coord(command.cell))
	if command.damage:
		var receiver: Dictionary = roster[command.receiver_id]
		lines.append("%s  −%d зд.  (%d → %d)" % [receiver.name,command.damage,receiver.hp,maxi(0,receiver.hp-command.damage)])
	for guard in command.breaks_cover: lines.append("Снимается прикрытие · " + roster[guard].name)
	details.text = "   ".join(lines)

func intercepted_damage(projected: Dictionary, guard_id: String) -> int:
	for event in projected.shield_events.slice(battle.shield_events.size()):
		if event.id == guard_id: return event.damage
	if projected.round == battle.round and projected.outcome == "":
		for order in Rules.forecast(projected).enemies:
			if order.guard_id == guard_id: return order.damage
	return 0

func execute_selected() -> void:
	if chart.selection.is_empty(): return
	play(chart.selection.action,chart.selection.cell)

func show_damage(before: Dictionary) -> void:
	last_damage.clear()
	for person in roster.values():
		var lost := int(before[person.id]) - int(person.hp)
		if lost <= 0: continue
		last_damage[person.id] = lost
		chart.show_hit(person.id,lost)

func ask_departure(command: Dictionary) -> void:
	if fight_menu.get_parent().visible: toggle_menu()
	if plans_panel.get_parent().visible: toggle_plans()
	pending = command
	sync_overlay()
	layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	layout.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	warning = PanelContainer.new()
	var shade := StyleBoxFlat.new()
	shade.bg_color = Color.TRANSPARENT if Rules.is_last_ferry(battle) else Color("102726d9")
	warning.add_theme_stylebox_override("panel",shade)
	add_child(warning)
	if Rules.is_last_ferry(battle):
		confirm_last_ferry(command)
		return
	var center := CenterContainer.new()
	warning.add_child(center)
	var dialog := panel(center,Color("152a27"),28)
	dialog.add_theme_constant_override("separation",14)
	var depart: bool = command.action == "depart"
	if not Rules.is_crossing(battle):
		label(dialog,"Отступить с поля боя?",22,RED)
		var exits := row(dialog)
		control(exits,"Отмена",cancel_warning,TEAL)
		control(exits,"Отступить",confirm_departure,RED)
		return
	var aboard := Field.aboard(battle)
	var shore := Field.Crossing.TRAVELLERS.filter(func(id): return id not in aboard)
	var title := "Отчалить сейчас?" if depart else "Уйти по суше без парома?"
	if depart and not shore.is_empty(): title = "Отчалить до конца посадки?"
	label(dialog,title,24,RED)
	label(dialog,"На борту   ·   " + list_people(aboard),18,TEAL)
	var shore_title := "Останутся на берегу" if depart and not shore.is_empty() else "На берегу"
	label(dialog,shore_title+"   ·   " + list_people(shore),18,RED if not shore.is_empty() else INK)
	if not depart: label(dialog,"Паром останется у причала. Никого не вывезут.",17,RED)
	elif not shore.is_empty(): label(dialog,"После отплытия вернуться за ними в этом рейсе нельзя.",17)
	else: label(dialog,"Все трое отплывут.",17,TEAL)
	label(dialog,"Ящик отправится с паромом." if command.rescue_result.tools else "Ящик останется на берегу.",17)
	var buttons := row(dialog)
	var cancel := control(buttons,"Отмена",cancel_warning,TEAL)
	var decision := "Отчалить · %d ОД" % command.cost if depart else "Уйти без парома"
	control(buttons,decision,confirm_departure,RED)
	cancel.focus_mode = FOCUS_ALL
	cancel.grab_focus()

func confirm_last_ferry(command: Dictionary) -> void:
	var dock := VBoxContainer.new()
	dock.alignment = BoxContainer.ALIGNMENT_END
	warning.add_child(dock)
	var prompt := row(panel(dock,Color("152a27"),28))
	var summary := VBoxContainer.new()
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	prompt.add_child(summary)
	var depart: bool = command.action == "depart"
	var aboard: Array = command.rescue_result.rescued
	if depart:
		var shore := Field.traveller_ids(battle).filter(func(id): return id not in aboard)
		label(summary,"На борту %d/3   ·   %s" % [aboard.size(),list_people(aboard)],18,TEAL)
		if not shore.is_empty(): label(summary,"Останутся на берегу   ·   " + list_people(shore),18,RED)
		else: label(summary,"Все семьи готовы к отплытию.",18,CREAM)
	else:
		label(summary,"Отступить к каравану?",20,RED)
		label(summary,"Паром останется у причала. Семьи не отплывут.",18,CREAM)
	var cancel := control(prompt,"Отмена",cancel_warning,TEAL)
	var action := "Отчалить · %d ОД" % command.cost if depart else "Уйти без парома"
	control(prompt,action,confirm_departure,Palette.GOLD if depart and aboard.size() == battle.travellers.size() else RED)
	cancel.focus_mode = FOCUS_ALL
	cancel.grab_focus()

func list_people(ids: Array) -> String:
	return "никого" if ids.is_empty() else ", ".join(ids.map(func(id): return roster[id].name))

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not layout.visible or battle.get("outcome","") != "": return
	var host := get_viewport()
	var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if code == KEY_ESCAPE:
		if warning: cancel_warning()
		elif plans_panel.get_parent().visible: toggle_plans()
		elif fight_menu.get_parent().visible: toggle_menu()
		elif not chart.selection.is_empty(): chart.select({})
		else: toggle_menu()
	elif not pending.is_empty() or fight_menu.get_parent().visible: return
	elif code == KEY_TAB: toggle_plans()
	elif code == KEY_HOME: chart.reset_camera()
	elif code == KEY_SPACE: play("wait",-1)
	elif code in [KEY_ENTER,KEY_KP_ENTER]: execute_selected()
	else: return
	host.set_input_as_handled()

func cancel_warning() -> void:
	pending = {}
	if not warning: return
	remove_child(warning)
	warning.queue_free()
	warning = null
	sync_overlay()
	layout.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	layout.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED

func confirm_departure() -> void:
	if pending.is_empty(): return
	var command := pending
	cancel_warning()
	if Rules.preview(battle,command.action,command.cell) == command:
		apply_command(command.action,command.cell)
