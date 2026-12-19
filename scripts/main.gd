extends Control
## The primary interface is a room. Books and maps are opened through objects in it.

const State = preload("res://scripts/campaign/campaign_state.gd")
const MapTheme = preload("res://scripts/common/map_theme.gd")
const Ledger = preload("res://scripts/campaign/ledger.gd")
const Bench = preload("res://scripts/crafting/craft_bench.gd")
const Board = preload("res://scripts/battle/tactical_board.gd")
const Mastery = preload("res://scripts/players/mastery_view.gd")
const Display = preload("res://scripts/shop/shop_display.gd")
const SupplyView = preload("res://scripts/market/supply_view.gd")
const STALLS := {"ironworks":"iron","timberyard":"wood","bakery":"food"}
const ShopWorld = preload("res://scripts/shop/walking_world.gd")
const CrossingPanel = preload("res://scripts/crossing/crossing_panel.gd")
const Dialogue = preload("res://scripts/npc/counter_dialogue.gd")
const CrossingVisit = preload("res://scripts/crossing/crossing_visit.gd")
const SiegeVisit = preload("res://scripts/campaign/siege_visit.gd")
const Contract = State.Contract
const Recon = State.Recon
const INK = Color("382b20")
const CREAM = Color("ecddbd")
const GOLD = Color("d5b375")
var game = State.new()
var scene: String = "workshop"
var modal: String = ""
var overview_return: String = ""
var section: int = 0
var planned_zone := 0
var selected_contract_group: int = -1
var prepare_expedition := false
var roster_mode: String = "own"
var hover: int = -1
var pointer := Vector2.ZERO
var drag_item: int = -1
var selected_item: int = -1
var supply_selection := "iron"
var focused_hero := -1
var practice: Dictionary = {}
var save_enabled: bool = true
var message: String = "Соберите инструменты у верстака. H — найти, E — подобрать."
var message_time: float = 12.0
var bench: Control
var sound: AudioStreamPlayer
var world_view: SubViewport
var reveal_hotspots: bool = false
var input_paused: bool = false
var return_location: String = "workshop"
var aim: Dictionary = {}

func _ready() -> void:
	if save_enabled and game.load_game(): message = "Калайон · " + game.clock_text()
	if game.has_event() or not game.work.is_empty(): modal = "ledger"; section = 5
	elif game.phase >= 3: modal = "ledger"; section = 0
	world_view = ShopWorld.new()
	world_view.customer_arrived.connect(func():
		if modal == "customer": refresh(),CONNECT_DEFERRED)
	add_child(world_view)
	sound = AudioStreamPlayer.new()
	sound.volume_db = -16
	add_child(sound)
	restore_spatial_state()
	setup_theme()
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(save_and_exit)
	resized.connect(func():
		if modal not in ["practice","battle","chapter"]: refresh())
	if "--battle-demo" in OS.get_cmdline_user_args() and modal == "" and game.battle.is_empty():
		start_practice()
	else: refresh()

func setup_theme() -> void:
	var parchment := Theme.new()
	parchment.default_font_size = 17
	parchment.set_color("font_color","Label",INK)
	parchment.set_color("font_color","Button",INK)
	parchment.set_color("font_hover_color","Button",INK)
	parchment.set_color("font_pressed_color","Button",INK)
	parchment.set_color("font_disabled_color","Button",Color("715c40"))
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
	if index == 4 and modal == "inspect":
		roster_mode = "own"
		focused_hero = -1
	section = index
	modal = "ledger"
	play_sound("page")
	refresh()

func visit_stall(resource: String) -> void:
	supply_selection = resource
	open_ledger(3)

func navigate(index: int) -> void:
	# Compatibility with the scene tests and physical book links.
	match index:
		1: trigger("bench")
		2: navigate_room("shop")
		_: open_ledger(index)

func save_action(result: String) -> void:
	message = result
	message_time = 10
	store_spatial_state()
	if save_enabled and not game.save_game(): message += " Не удалось записать сохранение."

func act(result: String) -> void:
	save_action(result)
	if modal == "battle" and game.battle.is_empty(): modal = "ledger"; section = 5
	if game.has_event():
		modal = "ledger"
		section = 5
	elif game.phase == 4:
		modal = "ledger"
		section = 0
	refresh()

func fitting_market() -> void:
	if not game.crates.is_empty():
		find_crate(game.crates.front())
		return
	for id in State.Workshop.FITTINGS:
		if not game.workstations[id]:
			supply_selection = id
			break
	open_ledger(3)

func find_crate(id: String) -> void:
	navigate_room("workshop")
	if game.story.step == "house" and game.phase == 0:
		world_view.face_house_target(game)
	else:
		world_view.face_point(world_view.fitting_point(id))

func buy_fitting(id: String) -> void:
	var result: String = game.buy_fitting(id)
	if id in game.crates: find_crate(id)
	act(result)

func begin_recipe(kind: int) -> void:
	if game.phase == 0 and game.story.step == "house":
		trigger("story")
		return
	if not game.recipe_available(kind):
		trigger("upgrade")
		return
	if State.Apprentice.bench_reserved(game,State.RECIPES[kind].bench_id):
		trigger("apprentice")
		return
	navigate_room("bench")
	if bench.kind != kind: bench.reset_recipe(kind)

func story_choice(id: String) -> void:
	if modal != "story": return
	if id == "make_axe" and game.story.step == "neighbors":
		begin_recipe(1)
		return
	if id == "stock" and game.story.step == "prepare":
		trigger("bench")
		return
	if id == "map":
		var target: String = game.story_marker().get("place","")
		if target in ["zone1","zone2"] and game.story.journeys.trip_id == 0:
			planned_zone = 1 if target == "zone1" else 2
			selected_contract_group = 0
			prepare_expedition = true
		open_ledger(5)
		return
	var result: String = game.story_choice(id)
	if game.story.step == "rain":
		world_view.face_point(world_view.StoryProps.NOTICE - Vector3.UP*0.6)
	if id == "chapter" and game.story.step == "merchant":
		modal = "chapter"
		act(result)
		show_chapter()
		return
	if id == "warn_city":
		modal = "ledger"
		section = 0
	elif game.story.step in ["voyage","dispatch"]:
		modal = "ledger"
		section = 5
	elif game.story_scene().is_empty() or game.story.step == "rain" or id in ["decline","settle","license","keep_parcel","guest","hosts","share","dry","cover","soak","walk","cart"]:
		modal = ""
	act(result)

func show_chapter() -> void:
	var curtain := ColorRect.new()
	curtain.color = Color("100c09")
	curtain.modulate.a = 0
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(curtain)
	var title := Label.new()
	title.text = "Акт I  ·  Обратный рейс"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color",GOLD)
	title.add_theme_font_size_override("font_size",36)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.add_child(title)
	var fade := curtain.create_tween()
	fade.tween_property(curtain,"modulate:a",1.0,0.45)
	fade.tween_interval(1.35)
	fade.tween_property(curtain,"modulate:a",0.0,0.55)
	fade.tween_callback(close_modal)

func trigger(id: String) -> void:
	if id.begins_with("install_") and id.trim_prefix("install_") in State.Workshop.FITTINGS:
		act(game.unlock_workstation(id.trim_prefix("install_")))
		return
	match id:
		"house_tools","house_stone","house_fire": act(game.story_choice(id))
		"story":
			if game.story.step == "house" and game.phase == 0:
				navigate_room("workshop")
				world_view.face_house_target(game)
				return
			if game.story_scene().is_empty():
				if game.has_event() or not game.work.is_empty() or game.story.step == "voyage": open_ledger(5)
				elif game.phase == 0: trigger("orders")
				return
			input_paused = false
			modal = id
			refresh()
		"armor_bench": begin_recipe(3)
		"staff_bench": begin_recipe(2)
		"bench":
			var kind := int(game.manual_draft.get("kind",0))
			begin_recipe(kind if kind in [0,1] and game.recipe_available(kind) else (0 if game.recipe_available(0) else 1))
		"workshop","shop": navigate_room(id)
		"crossing_map":
			if game.crossing.contract.stage != "ready":
				trigger("crossing")
				return
			var known: int = game.crossing.captains.size()
			for index in game.groups.size(): State.Captains.meet(game,index)
			if game.crossing.captains.size() > known: save_action("В книгу внесены имена капитанов.")
			modal = id
			play_sound("page")
			refresh()
		"inventory","orders","repairs","customer","upgrade","apprentice","ironworks","timberyard","bakery","crossing":
			if STALLS.has(id): supply_selection = STALLS[id]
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
		bench.kind = bench.available_recipes.front()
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
	if scene == "bench": world_view.focus_bench(bench.kind)
	var opaque: bool = not game.battle.is_empty() or modal in ["practice","story"] or uses_fullscreen_map() or at_market()
	world_view.render_target_update_mode = SubViewport.UPDATE_DISABLED if opaque else SubViewport.UPDATE_ALWAYS
	management_toolbar()
	if not game.battle.is_empty():
		modal = "battle"
		var board := Board.new()
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.bind(game.battle)
		board.changed.connect(save_battle)
		board.save_requested.connect(save_battle)
		board.finished.connect(func(result): act(game.finish_battle(result)))
		add_child(board)
	elif modal == "practice":
		var board := Board.new()
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.practice = true
		board.bind(practice)
		board.leave_practice.connect(close_modal)
		board.restart_practice.connect(start_practice)
		board.finished.connect(finish_practice.bind(board))
		add_child(board)
		if practice.outcome != "": finish_practice(Board.Rules.result(practice),board)
	elif modal != "": show_modal()
	sync_walk_input()
	queue_redraw()

func save_battle() -> void:
	if save_enabled and game.battle.get("outcome","") == "": game.save_game()

func finish_craft(kind: int, quality: int) -> void:
	var reason: String = game.craft_reason(kind,quality,bench.processing,bench.stock_material)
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
	act(game.craft(kind,quality,bench.processing,bench.stock_material))

func start_practice() -> void:
	if not game.battle.is_empty(): return
	input_paused = false
	modal = "practice"
	practice = Board.training_battle()
	refresh()

func finish_practice(result: Dictionary, board: Board) -> void:
	board.layout.show()
	for child in board.layout.get_children():
		if child != board.chart: child.hide()
	board.chart.enabled = false
	var center := CenterContainer.new()
	center.theme = MapTheme.create()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := board.panel(center,Board.BACK,26)
	box.add_theme_constant_override("separation",14)
	var rescue: Dictionary = result.rescue_result
	board.label(box,"Тренировка завершена",25,GOLD)
	board.label(box,"Спасено %d из 3    ·    %s" % [rescue.rescued.size(),"Ящик вывезен" if rescue.tools else "Ящик на берегу"],18)
	button(box,"Ещё раз",start_practice)
	button(box,"В лавку  ·  Esc",close_modal)

func management_toolbar() -> void:
	if modal != "" or not input_paused or not world_view.is_walking(): return
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.theme = MapTheme.create()
	add_child(center)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 340
	body.add_theme_constant_override("separation",8)
	center.add_child(body)
	button(body,"Продолжить  ·  Esc",func(): input_paused = false; refresh())
	button(body,"Заказы и склад  ·  J",toggle_overview)
	button(body,"Мастерство кузнеца  ·  K",func(): input_paused = false; trigger("upgrade"))
	button(body,"Пробный бой у парома  ·  B",start_practice).tooltip_text = "Тренировка без изменений в кампании"
	if game.save_blocked(): button(body,"Летопись",open_ledger.bind(6))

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
	if modal == "practice":
		get_tree().quit()
		return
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
	if scene == "bench" and modal == "": world_view.focus_bench(bench.kind)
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

func uses_fullscreen_map() -> bool:
	return modal == "crossing_map" or (modal == "ledger" and section in [4,5])

func at_market() -> bool:
	return STALLS.has(modal) or (modal == "ledger" and section == 3)

func show_modal() -> void:
	if modal == "chapter": return
	if modal == "story":
		var path := "res://scripts/market/fair_view.gd" if game.story.step == "fair" else "res://scripts/shop/story_visit.gd"
		var visit = load(path).new()
		add_child(visit)
		visit.present(self)
		return
	if modal == "ledger" and section == 0 and (game.phase == 3 or game.ending.has("families")):
		var siege := SiegeVisit.new()
		add_child(siege)
		siege.present(self)
		return
	if at_market():
		var market := SupplyView.new()
		add_child(market)
		market.present(self)
		return
	if modal in ["inventory","overview","inspect","orders","repairs"]:
		var display := Display.new()
		add_child(display)
		display.present(self)
		return
	if modal in ["upgrade","apprentice"]:
		var mastery := Mastery.new()
		add_child(mastery)
		world_view.focus_forge()
		mastery.present(self)
		return
	if modal in ["crossing","customer"]:
		show_dialogue()
		return
	var map_page := uses_fullscreen_map()
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("101917") if map_page else Color(0.055,0.04,0.025,0.68)
	add_child(shade)
	var panel := PanelContainer.new()
	var rect: Rect2 = scaled_rect(Rect2(150,65,980,570))
	if map_page: rect = scaled_rect(Rect2(12,10,1256,700))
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
	if map_page:
		paper.bg_color = Color("192522")
		paper.border_color = Color("756548")
		paper.set_border_width_all(1)
		panel.theme = MapTheme.create()
	panel.add_theme_stylebox_override("panel",paper)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",14)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var titles: Dictionary = {"ledger":["Письма и поручения","","","Городские дела","Люди и снаряжение","Карта походов и донесения","Летопись"][section]}
	titles["crossing_map"] = "Люди у переправы  ·  " + game.clock_text()
	if modal == "ledger" and section == 5: titles["ledger"] = "Приграничье    ·    " + game.clock_text()
	label(header,titles.get(modal,"Записи"),24,MapTheme.GOLD if map_page else INK)
	if modal == "crossing_map": button(header,"К перевозчице",trigger.bind("crossing"))
	button(header,"Закрыть  ×",close_modal)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",12)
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
			book.preferred_item = selected_item
			book.focused_hero = focused_hero
			book.hero_requested.connect(func(index: int): focused_hero = index)
			book.selected_zone = planned_zone
			planned_zone = 0
			book.selected_group = selected_contract_group + 1
			book.planning = prepare_expedition
			prepare_expedition = false
			book.size_flags_vertical = Control.SIZE_EXPAND_FILL
			book.action_taken.connect(act)
			book.story_requested.connect(trigger.bind("story"))
			book.crossing_requested.connect(trigger)
			book.section_requested.connect(navigate)
			book.roster_mode_requested.connect(func(mode: String): roster_mode = mode; refresh())
			book.contract_requested.connect(func(group_index: int):
				selected_contract_group = group_index
				prepare_expedition = true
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
		"crossing_map":
			var plan := CrossingPanel.new()
			plan.game = game
			plan.departed.connect(func(result):
				modal = "ledger"
				section = 5
				act(result))
			plan.guide_hired.connect(save_action)
			body.add_child(plan)

func close_modal() -> void:
	if modal == "practice": practice = {}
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

func show_dialogue() -> void:
	var dialogue := Dialogue.new()
	if modal == "crossing":
		var visit := CrossingVisit.new()
		add_child(visit)
		visit.present(world_view,game)
		add_child(dialogue)
		crossing_contract(dialogue)
	else:
		world_view.focus_customer()
		add_child(dialogue)
		customer_panel(dialogue)
	dialogue.choice("Попрощаться",close_modal)

func deliver_shield(id: int, first: bool) -> void:
	if not first:
		act(Contract.deliver_second(game,id))
		return
	var result := Contract.deliver_first(game,id)
	if game.crossing.contract.stage == "waiting": modal = "customer"
	act(result)

func crossing_contract(dialogue: Dialogue) -> void:
	if game.phase == 3:
		dialogue.choice("Последний рейс" if State.Siege.ready(game) else "К обороне",open_ledger.bind(0))
	var contract: Dictionary = game.crossing.contract
	var stage: String = contract.stage
	var son: bool = stage == "returned" and State.Crossing.outcome(contract.result.rescued) == "full"
	dialogue.say("Сын перевозчицы" if son else "Перевозчица",Contract.speech(game))
	if stage == "returned":
		if Contract.medicine_pending(game):
			dialogue.choice("Передать лекарство  ·  %d из %d" % [Contract.MEDICINE_COST,game.medicine],
				func(): act(Contract.give_medicine(game)),Contract.medicine_reason(game))
		if Contract.repair_pending(game):
			dialogue.choice("Починить нижний настил  ·  %d дер.  %d жел." % [Contract.REPAIR_COST.y,Contract.REPAIR_COST.x],
				func(): act(Contract.repair(game)),Contract.repair_reason(game))
		elif contract.repaired:
			dialogue.note("Нижний настил починен")
	if stage == "waiting":
		dialogue.choice("Принять поручение  ·  +%d золота" % Contract.DEPOSIT,
			func(): act(Contract.second_visit(game)),Contract.visit_reason(game))
		if not game.crossing.intel.landing:
			dialogue.choice("Проводник к настилу  ·  −%d золота" % Recon.GUIDE_FEE,
				func(): act(Recon.hire_guide(game)),Recon.guide_reason(game))
	if stage == "ready" and game.phase < 3:
		dialogue.choice("Разведка и спасение",trigger.bind("crossing_map"))
	if stage in ["away","returned"] or (stage == "ready" and not game.expeditions.is_empty()):
		dialogue.choice("Карта и донесения",open_ledger.bind(5))
	if stage == "offer" or Contract.second_pending(game):
		var first := stage == "offer"
		var shields: Array = game.available_items().filter(func(item): return item.kind == Contract.SHIELD_KIND)
		var price := Contract.FIRST_PRICE if first else Contract.second_balance(game)
		if not first: dialogue.note("Второй щит  ·  задаток %d  ·  к оплате %d" % [contract.deposit,price])
		if shields.is_empty():
			if first: dialogue.note("Щит для сына  ·  %d золота" % price)
			dialogue.note(Contract.first_reason(game,-1) if first else Contract.second_reason(game,-1),Dialogue.AMBER)
		else:
			dialogue.shields(shields,price,func(id): return Contract.first_reason(game,id) if first else Contract.second_reason(game,id),deliver_shield.bind(first))
	if stage != "returned": dialogue.choice("К обычным заказам",trigger.bind("orders"))

func customer_panel(dialogue: Dialogue) -> void:
	var customer: Dictionary = game.current_customer()
	if is_instance_valid(world_view.resident) and world_view.resident.get_meta("route_progress",0.0) < world_view.VISITOR_ROUTE.size()-1:
		dialogue.say("","Посетитель идёт к прилавку.")
	elif customer.is_empty():
		dialogue.say("","Сейчас у прилавка никого нет.")
	else:
		var item: String = State.RECIPES[int(customer.kind)].name.to_lower()
		var request := "У тебя найдётся %s? Могу дать до %d золота." % [item,customer.budget]
		if customer.has("overdue"): request = "В прошлый раз пришлось долго ждать. А %s уже есть?" % item
		elif customer.has("last_repair"): request = "Твоя починка держится. Теперь нужен %s." % item
		dialogue.say(customer.name,request)
		dialogue.speaker.mouse_filter = Control.MOUSE_FILTER_STOP
		dialogue.speaker.tooltip_text = "%s · Отношения %d\n%s" % [", ".join(customer.occupations),customer.relationship,customer.preference]
		dialogue.choice("Показать изделия",trigger.bind("inventory"))
	if not State.Returns.pending(game).is_empty(): dialogue.choice("Принять в ремонт",trigger.bind("repairs"))
	if not Contract.orders_text(game).is_empty():
		dialogue.choice("Люди у переправы  ·  Перевозчица",trigger.bind("crossing"))
	dialogue.choice("К обычным заказам",trigger.bind("orders"))

func sell_item(id: int, as_order: bool = false) -> void:
	var result: String = game.sell(id,as_order)
	play_sound("done")
	modal = "orders" if as_order else ""
	act(result)

func _input(event: InputEvent) -> void:
	if not world_view or not game.battle.is_empty(): return
	if modal == "practice":
		if practice.outcome != "" and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and world_view.walk_active:
		world_view.player.look(event.relative)
		return
	if not event is InputEventKey or not event.pressed or event.echo: return
	var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if modal == "chapter":
		if code in [KEY_ESCAPE,KEY_SPACE,KEY_ENTER]: close_modal()
		get_viewport().set_input_as_handled()
		return
	if code == KEY_J and modal == "story": return
	if code == KEY_H and modal == "" and world_view.is_walking() and not game.story_marker().is_empty():
		trigger("story")
		get_viewport().set_input_as_handled()
		return
	if code == KEY_B and modal == "" and (world_view.is_walking() or scene == "bench"):
		start_practice()
		get_viewport().set_input_as_handled()
		return
	if code == KEY_K and modal in ["","upgrade","apprentice","overview","orders","inventory","inspect","repairs"]:
		if modal == "upgrade": close_modal()
		else:
			input_paused = false
			trigger("upgrade")
		get_viewport().set_input_as_handled()
		return
	if code == KEY_P and modal == "" and world_view.is_walking():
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
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(world_view) and modal == "":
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
	if world_view and world_view.walk_active:
		var target: Dictionary = world_view.aimed_interaction(game)
		if aim != target:
			aim = target
			queue_redraw()
	elif not aim.is_empty():
		aim = {}
		queue_redraw()
	if message_time > 0:
		message_time = maxf(0,message_time-delta)
		if message_time == 0: queue_redraw()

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
	if modal != "": return
	plaque(Rect2(18,16,260,62))
	caption("УГОЛЬ И СЛАВА",Vector2(35,44),22,GOLD)
	var locations: Dictionary = {"workshop":"Лавка и двор", "shop":"Лавка и двор", "bench":"Работа у верстака", "map":"Окрестные дороги"}
	caption(locations.get(scene,"Город"),Vector2(35,65),14)
	plaque(Rect2(818,16,444,50))
	caption("%s    ·    %d золота    ·    Реп. %d" % [game.clock_text(),game.gold,game.reputation],Vector2(835,47),16)
	if game.unread_reports > 0:
		plaque(Rect2(818,70,444,36))
		caption("Новых донесений · %d     P — открыть карту" % game.unread_reports,Vector2(835,94),16,GOLD)
	elif not game.expeditions.is_empty():
		var trip: Dictionary = game.next_expedition_report()
		plaque(Rect2(818,70,444,62))
		caption("P · Походы   |   " + game.expedition_name(trip),Vector2(835,94),16,GOLD)
		caption(game.trip_status(trip),Vector2(835,118),16)
	if world_view.is_walking():
		var marker: Dictionary = game.story_marker()
		if not marker.is_empty() and not input_paused:
			plaque(Rect2(18,84,290,36))
			caption("H  ·  " + marker.label,Vector2(35,108),16,GOLD)
		if modal == "" and not input_paused:
			draw_circle(Vector2(640,360),2.5,Color(1,1,1,0.9))
			if not aim.is_empty():
				plaque(Rect2(390,405,500,40))
				caption("E  ·  " + str(aim.name),Vector2(410,432),19,GOLD)
		plaque(Rect2(18,661,1244,40))
		caption("WASD  ходьба     Shift  бег     E  действие     Esc  пауза     J  заказы и склад     K  мастерство кузнеца     B  пробный бой у парома",Vector2(30,687),15)
		if game.save_blocked() or message_time > 0:
			plaque(Rect2(18,610,1240,34))
			caption(Ledger.SAVE_WARNING if game.save_blocked() else message.left(135),Vector2(30,633),14)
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
	caption("Мышь  работа с предметом     J  заказы и склад     K  мастерство кузнеца",Vector2(335,690),15)

func play_sound(kind: String) -> void:
	if not sound or DisplayServer.get_name() == "headless": return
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
