extends HBoxContainer

const State = preload("res://scripts/campaign/campaign_state.gd")
const Contract = State.Contract
const Recon = State.Recon
const Palette = preload("res://scripts/common/map_theme.gd")
const CrossingPanel = preload("res://scripts/crossing/crossing_panel.gd")
const WorldMap = preload("res://scripts/expeditions/world_map_view.gd")

var ledger
var game
var sidebar: VBoxContainer
var summary: VBoxContainer
var archive: VBoxContainer
var launch: VBoxContainer
var region
var tabs: HBoxContainer

func populate(book) -> void:
	name = "ExpeditionMap"
	ledger = book
	game = book.game
	theme = Palette.create()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_constant_override("separation",24)
	var world := VBoxContainer.new()
	world.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world.add_theme_constant_override("separation",14)
	add_child(world)
	if ledger.local_map:
		region = State.Region.map_view(game)
		var back: Button = ledger.button(region,"‹  Окрестности Калайона",_zoom)
		back.name = "BackToDistrict"
		back.position = Vector2(8,8)
	else:
		region = WorldMap.new(game)
		region.zone_picked.connect(_plan)
		region.local_requested.connect(_zoom)
		region.story_requested.connect(func(): ledger.story_requested.emit())
	region.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world.add_child(region)
	tabs = ledger.row(world)
	var edge := VBoxContainer.new()
	edge.custom_minimum_size.x = 392
	edge.add_theme_constant_override("separation",10)
	add_child(edge)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	edge.add_child(scroll)
	sidebar = VBoxContainer.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sidebar)
	summary = page()
	archive = page()
	launch = page()
	ledger.content = summary
	if not game.work.is_empty() and not game.has_event():
		var continue_label := "Продолжить дело · %d ч" % game.work.remaining if int(game.work.remaining) > 0 else "Завершить прерванное дело"
		ledger.button(summary,continue_label,func(): ledger.act(game.continue_work()))
	for trip in game.expeditions:
		if not trip.event.is_empty(): expedition(trip)
	if State.Supply.has_caravan(game): _caravans()
	else: ledger.wait_for_party()
	for trip in game.expeditions:
		if trip.event.is_empty(): expedition(trip)
	var contract: Dictionary = game.crossing.contract
	if contract.stage == "returned":
		outcome(contract.result,true)
	elif contract.stage != "away" and not Contract.orders_text(game).is_empty():
		line(summary,"Люди у переправы",Palette.GOLD,22)
		if contract.stage == "ready" and game.phase < 3:
			ledger.button(summary,"Разведка и спасение",func(): ledger.crossing_requested.emit("crossing_map"))
	if not Contract.orders_text(game).is_empty():
		ledger.button(summary,"К перевозчице",func(): ledger.crossing_requested.emit("crossing"))
	if game.phase == 0:
		line(summary,"Для походов нужна лицензия гильдии.")
		ledger.button(summary,"В гильдию",func(): ledger.navigate(0))
	elif game.phase >= 3:
		line(summary,"Дальние походы закрыты.",Palette.CORAL)
		ledger.button(summary,"К обороне города",func(): ledger.navigate(0))
	else:
		build_launch()
	if not game.trip_reports.is_empty() or contract.stage == "returned":
		build_archive()
	if summary.get_child_count() == 0:
		line(summary,"Дороги открыты",Palette.GOLD,22)
		line(summary,"Отрядов в пути нет.")
	tabs.visible = launch.get_child_count() > 0 or archive.get_child_count() > 0
	tab("На карте",summary)
	if launch.get_child_count(): tab("Новый поход",launch)
	if archive.get_child_count():
		var count: String = "  ·  %d" % game.unread_reports if game.unread_reports else ""
		tab("История донесений" + count,archive)
	var show_launch: bool = launch.get_child_count() > 0 and ledger.planning and game.can_act()
	select(launch if show_launch else summary)

func _plan(index: int) -> void:
	if game.phase not in [1,2] or not game.can_act():
		select(summary)
		return
	ledger.selected_zone = index
	ledger.planning = true
	ledger.render()

func _zoom() -> void:
	ledger.local_map = not ledger.local_map
	if ledger.local_map:
		ledger.selected_zone = 0
		ledger.selected_purpose = 0
		ledger.planning = game.phase in [1,2] and game.can_act()
	else:
		ledger.planning = false
	ledger.render()

func _caravans() -> void:
	var earliest := State.Supply.PERIOD
	for resource in State.Supply.ARTELS:
		if not game.supply.get(resource,{}).has("due"): continue
		var cargo := State.Supply.shipment(game,resource)
		earliest = mini(earliest,cargo.hours)
		line(summary,"%s  ·  %d ч" % [State.Supply.ARTELS[resource].name,cargo.hours],Palette.GOLD,19)
		var load_text := "%s  ·  %d %s" % [cargo.carrier,cargo.amount,State.GOODS[resource].name]
		if cargo.price: load_text += "  ·  %d зол." % cargo.price
		line(summary,load_text)
		if not cargo.reason.is_empty(): line(summary,cargo.reason,Palette.CORAL,15)
	var nearest: Dictionary = game.next_expedition_report()
	if not nearest.is_empty() and game.trip_hours(nearest) <= earliest: ledger.wait_for_party()
	elif game.can_act():
		ledger.button(summary,"Ждать рейса  ·  %d ч" % earliest,func(): ledger.act(game.wait_hours(earliest)))
	ledger.button(summary,"К поставкам",func(): ledger.navigate(3))

func page() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",12)
	sidebar.add_child(box)
	return box

func tab(title: String, target: VBoxContainer) -> void:
	var button: Button = ledger.button(tabs,title,select.bind(target))
	target.visibility_changed.connect(func(): button.disabled = target.visible)
	button.disabled = target.visible

func line(parent: Node, words: String, tint := Palette.IVORY, font_size := 17) -> Label:
	return ledger.text(parent,words,font_size,tint)

func select(box: VBoxContainer) -> void:
	ledger.planning = box == launch
	if not ledger.local_map: region.selected_zone = ledger.selected_zone if ledger.planning else -1
	for pane in sidebar.get_children(): pane.visible = pane == box
	sidebar.get_parent().scroll_vertical = 0
	if box == archive and not archive.has_meta("loaded"):
		archive.set_meta("loaded",true)
		for entry in game.trip_reports:
			line(archive,str(entry),Palette.IVORY,16)
			archive.add_child(HSeparator.new())

func build_archive() -> void:
	line(archive,"Донесения",Palette.GOLD,22)
	if game.unread_reports > 0:
		ledger.button(archive,"Отметить прочитанным",func():
			game.unread_reports = 0
			ledger.act("Донесения прочитаны."))
	var contract: Dictionary = game.crossing.contract
	if contract.stage == "returned":
		line(archive,Contract.fates_text(contract.result))
		line(archive,CrossingPanel.report_details(game,contract.result))
		line(archive,Contract.repair_text(game),Palette.SAGE)
		line(archive,Contract.orders_text(game),Palette.GOLD,16)
		archive.add_child(HSeparator.new())

func expedition(trip: Dictionary) -> void:
	if trip.purpose not in [Recon.SCOUT,Recon.RESCUE]:
		ledger.active_expedition(trip)
		return
	line(summary,game.expedition_name(trip),Palette.GOLD,20)
	var members := PackedStringArray()
	for id in trip.roster_ids: members.append(game.character(id).name)
	line(summary,", ".join(members) + "  ·  " + State.Region.road(trip.road_id).name)
	if trip.purpose == Recon.SCOUT:
		line(summary,Recon.QUESTIONS[trip.question],Palette.SAGE)
	else:
		var mode := "Автобой" if trip.order.mode == "auto" else "Ручной бой"
		if trip.order.captain_id != "": mode += " · " + game.character(trip.order.captain_id).name
		var command := line(summary,Recon.ENTRIES[trip.entry] + "  ·  " + mode,Palette.SAGE)
		if trip.order.mode == "auto":
			command.mouse_filter = Control.MOUSE_FILTER_STOP
			command.tooltip_text = State.Captains.retreat_text(trip.order.retreat)
		if trip.has("rescue_result"): outcome(trip.rescue_result,false)
		if not trip.event.is_empty():
			line(summary,"Защитите путь троих к парому.",Palette.GOLD)
			ledger.button(summary,"Выйти к парому",func(): ledger.act(game.resolve_event(trip.id,"tactical")))
			ledger.button(summary,"Вернуться без боя",func(): ledger.act(game.resolve_event(trip.id,"return")))
			return
	var status := line(summary,game.trip_status(trip))
	status.mouse_filter = Control.MOUSE_FILTER_STOP
	status.tooltip_text = "Еда %d · Вода %d · Лекарства %d" % [trip.food,trip.water,trip.medicine]
	if trip.hunger > 0 or trip.thirst > 0:
		line(summary,"Голод %d/3 · Жажда %d/3. Третья проверка смертельна." % [trip.hunger,trip.thirst],Palette.CORAL)
	if not trip.returning:
		ledger.button(summary,"Отозвать отряд · %d ч до дома" % Recon.return_hours(trip),func(): ledger.act(game.return_early(trip.id)))
	summary.add_child(HSeparator.new())

func outcome(result: Dictionary, returned: bool) -> void:
	var title := "Спасены  ·  %d из 3" % result.rescued.size() if result.departed else "Паром не отчалил"
	line(summary,title,Palette.GOLD,25)
	for id in State.Crossing.TRAVELLERS:
		var aboard: bool = id in result.rescued
		var row: HBoxContainer = ledger.row(summary)
		row.name = id
		var marker := Control.new()
		marker.custom_minimum_size = Vector2(36,38)
		marker.draw.connect(draw_person.bind(marker,id,aboard))
		row.add_child(marker)
		line(row,Contract.NAMES[id]).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var fate := line(row,"На пароме" if aboard else "На берегу",Palette.SAGE if aboard else Palette.CORAL)
		fate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		fate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary.add_child(HSeparator.new())
	var cargo := "Ящик доставлен" if returned else "Ящик на пароме"
	line(summary,cargo if result.tools else "Ящик остался на берегу",Palette.SAGE if result.tools else Palette.CORAL)
	var losses := PackedStringArray()
	for id in result.get("losses",[]): losses.append(game.character(id).name)
	line(summary,"Отряд без потерь" if losses.is_empty() else "Потери отряда  ·  " + ", ".join(losses),Palette.SAGE if losses.is_empty() else Palette.CORAL)
	if not result.get("shield_events",[]).is_empty():
		var shield := line(summary,"Щит в бою  ·  %d" % result.shield_events.size(),Palette.GOLD)
		shield.mouse_filter = Control.MOUSE_FILTER_STOP
		shield.tooltip_text = CrossingPanel.report_details(game,result)
	if returned and Contract.medicine_pending(game): line(summary,"Спасённым нужны лекарства.",Palette.GOLD)

func draw_person(marker: Control, id: String, aboard: bool) -> void:
	var tint := Palette.SAGE if aboard else Palette.CORAL
	marker.draw_circle(Vector2(18,19),17,Color("2d423b") if aboard else Color("4a3429"),true,-1,true)
	marker.draw_circle(Vector2(18,13),5,tint,true,-1,true)
	marker.draw_arc(Vector2(18,28),7,PI,TAU,20,tint,6,true)
	if id == "son":
		marker.draw_line(Vector2(12,12),Vector2(23,10),Color("714533"),2,true)
	elif id == "passenger_a":
		marker.draw_line(Vector2(10,11),Vector2(26,11),tint,2,true)
	else:
		marker.draw_circle(Vector2(24,12),3,tint,true,-1,true)
	if aboard: marker.draw_polyline(PackedVector2Array([Vector2(25,28),Vector2(28,31),Vector2(35,24)]),tint,2,true)

func build_launch() -> void:
	line(launch,"Новый поход",Palette.GOLD,21)
	ledger.content = launch
	ledger.expedition_setup()
	ledger.content = summary
	if not ledger.local_map: return
	for button in launch.find_children("*","Button",true,false):
		if not button.has_meta("road_id"): continue
		var id: String = button.get_meta("road_id")
		button.mouse_entered.connect(func(): region.selected_road = id)
		button.mouse_exited.connect(func(): region.selected_road = "")
