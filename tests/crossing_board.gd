extends SceneTree

const Board = preload("res://scripts/battle/tactical_board.gd")
const State = preload("res://scripts/campaign/campaign_state.gd")
const Field = preload("res://scripts/battle/crossing_battle.gd")
const Rules = preload("res://scripts/battle/tactical_rules.gd")
const People = preload("res://scripts/npc/character_catalog.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")

var board := Board.new()
var checks := 0
var failures := 0
var changes := 0
var saves := 0
var reports := []

func _init() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func start(entry := "pier", shield := "reinforced", roster := ["borin","mira","elian"]) -> Dictionary:
	var people := People.create()
	var intel: Dictionary = Crossing.initial().intel
	intel.landing = entry == "landing"
	var members := []
	for id in roster:
		var person: Dictionary = people[id]
		person.hp = 12
		person.equipment_items = []
		if id == "borin" and shield != "":
			person.equipment_items.append({"id":11,"type_id":"shield","processing":shield})
		members.append(person)
	return Rules.start({"encounter_id":"trip/7/1","purpose":Field.PURPOSE,"control":"player",
		"members":members,"enemy":9,"entry":entry,"intel":intel})

func settle() -> void:
	for i in 3: await process_frame

func mount(battle: Dictionary) -> void:
	reports.clear()
	board.bind(battle)
	await settle()

func screenshot(stage: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var rendering := RenderingServer.get_current_rendering_method()
	var path := ProjectSettings.globalize_path("user://crossing_board_%s_%s.png" % [rendering,stage])
	var image := root.get_texture().get_image()
	check(image.get_size() == Vector2i(1280,720) and image.save_png(path) == OK,"Capture " + stage)
	print("Capture ",path)

func labels() -> String:
	if board.warning: return visible_labels()
	board.toggle_plans()
	var words := visible_labels()
	board.toggle_plans()
	return words

func visible_labels() -> String:
	var values := PackedStringArray()
	for item in board.find_children("*","Label",true,false):
		if item.is_visible_in_tree(): values.append(item.text)
	return "\n".join(values)

func option(title: String) -> Button:
	var scope: Control = board.warning if board.warning else board.layout
	for item in scope.find_children("*","Button",true,false):
		if item.is_visible_in_tree() and item.text.begins_with(title): return item
	return null

func click(item: Button) -> void:
	check(item != null and item.is_visible_in_tree() and not item.disabled,"Missing or disabled button")
	if item == null: return
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = item.get_global_transform_with_canvas() * (item.size * 0.5)
	check(Rect2(Vector2.ZERO,root.size).has_point(event.position),"Outside viewport " + item.text)
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await settle()

func press(title: String) -> void:
	if title in ["Сохранить бой","Уйти отрядом"]: await press("Бой  ·")
	var button := option(title)
	check(button != null,"No button " + title)
	if button: await click(button)

func select(cell: int) -> void:
	var before := board.battle.duplicate(true)
	var map_rect := board.chart.get_global_rect()
	var button: Button = board.chart.targets.get(cell)
	check(button != null,"Missing target " + board.coord(cell))
	if not button: return
	var command: Dictionary = button.get_meta("command")
	await click(button)
	check(board.chart.get_global_rect() == map_rect,"Selecting a cell must not shift the board")
	check(board.battle == before and board.chart.selection == command,"Preview only " + board.coord(cell))
	check(board.execute.visible and board.execute.text.ends_with("%d ОД" % command.cost),"Command cost")

func step(cell: int) -> void:
	await select(cell)
	if not board.execute.visible: return
	var count := changes
	await click(board.execute)
	check(changes == count + 1 and board.battle.commands.back()[1] == cell,"Apply exactly one step")

func end_round() -> void:
	var b := board.battle
	var prediction := Rules.forecast(b)
	var current: int = b.round
	for i in b.units.size():
		if b.outcome != "" or b.round != current: break
		await press("Завершить ход")
	for id in Crossing.TRAVELLERS:
		var plan: Dictionary = prediction.travellers[id]
		check(b.travellers[id].cell == plan.next and b.travellers[id].hp == plan.hp,"Forecast " + id)

func check_layout() -> void:
	var bounds := Rect2(Vector2.ZERO,root.size)
	check(board.get_global_rect() == bounds,"Board fills the window")
	var buttons := []
	var scope: Control = board.warning if board.warning else board.layout
	for node in scope.find_children("*","Control",true,false):
		if not node.is_visible_in_tree() or not (node is Button or node is Label): continue
		check(bounds.encloses(node.get_global_rect()),"Clipped %s %s" % [node.text,node.get_global_rect()])
		if node is Button:
			for previous in buttons:
				check(not previous.get_global_rect().intersects(node.get_global_rect()),"Overlapping %s %s and %s %s" % [previous.text,previous.get_global_rect(),node.text,node.get_global_rect()])
			buttons.append(node)

func test_shields() -> void:
	var b := board.battle
	check(board.chart.camera.projection == Camera3D.PROJECTION_PERSPECTIVE and board.chart.get_global_rect() == board.get_global_rect(),"Perspective field fills window")
	check("Первый пассажир" not in visible_labels() and not board.fight_menu.is_visible_in_tree(),"Forecast and menu hidden by default")
	check("Обычная пристань" in labels() and "Борин" in labels(),"Pier and active guard")
	for foe in Field.PATROL:
		check(foe.intent in labels(),"Patrol intent " + foe.id)
		var actor: Node3D = board.chart.actors[foe.id]
		var uniform := actor.find_child("Uniform",true,false) as MeshInstance3D
		var head := actor.find_child("HeadPivot",true,false) as MeshInstance3D
		check(actor.find_child("GuardKit",true,false) is MeshInstance3D,"Helmet and cloak for "+foe.id)
		check(uniform and uniform.material_override and head and not head.material_override,"Patrol tint leaves face untouched")
	check(not board.chart.actors.borin.find_child("GuardKit",true,false),"Patrol gear stays off allied models")
	for id in Crossing.TRAVELLERS:
		var plan: Dictionary = board.chart.forecast.travellers[id]
		check(Field.NAMES[id] in labels() and plan.path.back() == Field.FERRY,"Route " + id)
		check(board.coord(plan.cell)+" → "+board.coord(plan.next) in labels(),"Visible next step " + id)
	check(not option("Отчалить") and not option("Забрать"),"No remote interactions")
	check_layout()
	await screenshot("pier")
	await press("Прогноз")
	check_layout()
	await screenshot("forecast")
	await press("Прогноз")
	await step(28)
	await press("Завершить ход")
	await step(19)
	await step(20)
	await end_round()
	await step(29)
	await select(30)
	check("Прикрыть · 1 ОД" == board.execute.text and "Первый пассажир" in board.details.text and "Борин −1 зд." in board.details.text,"Cover target and receiver before spending last AP")
	check_layout()
	await screenshot("preview")
	await click(board.execute)
	check("Борин → Первый пассажир" in labels() and "прикрывает Борин  −1 зд." in labels(),"Shield receiver")
	await press("Сохранить бой")
	check(saves == 1,"Save requested")
	await mount(JSON.parse_string(JSON.stringify(b)))
	check("Борин → Первый пассажир" in labels(),"Active cover survives rebind")
	check_layout()
	await screenshot("cover")
	await end_round()
	check(board.battle.units[0].hp == 11 and board.battle.travellers.passenger_a.hp == 4,"Cover damage")
	check(board.last_damage.get("borin") == 1 and not board.pieces.find_children("*","Label3D",true,false).is_empty(),"Actual damage")
	await mount(start("pier","standard"))
	check(not board.chart.targets.has(18) and not board.chart.targets.has(21),"No shield action")
	await mount(start("pier","light"))
	await select(21)
	check("B3 → C3 → D3" in board.details.text,"Light shield path")
	check_layout()
	await click(board.execute)
	check(not board.chart.targets.has(19) and board.battle.ap == 1,"Bonus spent")
	b = start("pier","light")
	b.units[0].cell = 46
	b.travellers.passenger_b.cell = 39
	await mount(b)
	await select(38)
	check(board.chart.selection.path == [37,38],"Preview avoids fire on cell 47")
	board.execute_selected()
	var movement: Tween = board.chart.animations.borin
	movement.pause()
	movement.custom_step(0.22)
	check(board.chart.actors.borin.position.is_equal_approx(board.chart.location(37)) and b.units[0].hp == 12,
		"Light shield follows the safe step shown in the preview")
	b = start("pier","light")
	b.units[0].cell = Field.ROPE
	b.units[1].cell = 33
	await mount(b)
	check(not board.chart.targets.has(Field.GANGWAY) and not board.chart.targets.has(25),"No bonus through water or ally")
	await mount(start())
	await step(18)
	await select(20)
	check("Снимается прикрытие" in board.details.text,"Moving the guard breaks cover")
	await end_round()
	check(not board.battle.units[0].has("covering") and "Борин → Мира" not in labels(),"Cover expires before the guard acts")
	b = start()
	b.units[0].cell = 28
	b.units[-2].cell = 20
	b.units[-1].cell = 38
	b.travellers.passenger_b.cell = 39
	await mount(b)
	await step(29)
	check("прикрывает Борин  −1 зд." in labels() and "Первый пассажир  −2 зд." in labels(),"Only first direct hit redirected")
	await end_round()
	check(b.units[0].hp == 11 and b.travellers.passenger_a.hp == 2,"Both hits match forecast")
	b = start()
	b.units[0].cell = 37
	b.units[1].cell = 46
	await mount(b)
	await step(46)
	await press("Завершить ход")
	await select(47)
	check("Мира  −2 зд." in board.details.text and "Снимается прикрытие" in board.details.text,"Fire preview")
	await click(board.execute)
	check(b.units[1].hp == 10 and not b.units[0].has("covering"),"Fire breaks cover")

func test_paths() -> void:
	for enemy in [false,true]:
		var b := start()
		b.travellers.son.cell = 32
		b.units[-2].hp = 0
		b.units[-1].hp = 3 if enemy else 0
		b.units[-1].cell = 33
		b.units[0].cell = Field.ROPE if enemy else 33
		await mount(b)
		check("F4 · ждёт" in labels() and board.chart.forecast.travellers.son.path.is_empty(),"Blocked gangway")
		await end_round()
		check(b.travellers.son.cell == 32,"Son waits at blocked gangway")
		await step(33 if enemy else Field.ROPE)
		check("F4 → G4" in labels() and "Путь свободен от дозора" in labels(),"Movement resumes without patrol")
		for i in 3: await end_round()
		check("son" in Field.aboard(b) and reports.is_empty(),"Boarding continues after last opponent")

func test_landing() -> void:
	var b := start("landing","",["mira","borin","elian"])
	await mount(b)
	check("Нижний настил" in labels(),"Landing entry")
	await step(41)
	await step(32)
	await step(23)
	await step(50)
	await press("Забрать ящик")
	check(b.tools_carrier == "borin" and "Ящик несёт Борин" in labels(),"Tools recovered")
	await end_round()
	await select(14)
	check("Налётчик  −2 зд." in board.details.text,"Attack preview")
	await click(board.execute)
	await step(14)
	await step(14)
	for i in 4: await end_round()
	await step(15)
	await step(24)
	check("На борту 1/3" in labels() and Field.aboard(b) == ["son"],"First passenger on board")
	check_layout()
	await screenshot("boarding")
	var saved := b.duplicate(true)
	var count := changes
	await press("Отчалить")
	check("На борту   ·   Сын перевозчицы" in labels() and "Останутся на берегу   ·   Первый пассажир, Второй пассажир" in labels(),"Early warning")
	var underneath := board.choices.find_children("*","Button",true,false).filter(func(item): return item.text.begins_with("Завершить ход"))
	await click(underneath.front())
	check(b == saved and changes == count and not board.pending.is_empty(),"Warning blocks underlying buttons")
	check_layout()
	await screenshot("early")
	await press("Отмена")
	check(b == saved and changes == count and reports.is_empty(),"Cancel has no effects")
	await press("Отчалить")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	escape.pressed = false
	root.push_input(escape)
	await settle()
	check(board.pending.is_empty() and b == saved,"Escape returns control")
	await press("Отчалить")
	await mount(JSON.parse_string(JSON.stringify(b)))
	check(board.pending.is_empty() and board.battle.outcome == "" and option("Завершить ход") != null,"Loading cancels confirmation")
	await press("Отчалить")
	await press("Отчалить")
	board.confirm_departure()
	check(reports.size() == 1 and reports[0].rescue_result.rescued == ["son"] and not reports[0].rescue_result.tools,"Early result once")
	await mount(saved)
	await press("Завершить ход")
	await step(41)
	await step(32)
	await end_round()
	await press("Завершить ход")
	await step(23)
	await end_round()
	check("Готов к погрузке" in labels() and Field.aboard(saved).size() == 3,"Crate and everyone ready")
	await press("Отчалить")
	await press("Отчалить")
	check(reports.size() == 1 and reports[0].outcome == "victory" and reports[0].rescue_result.tools,"Full success with live patrol")

func test_outcomes() -> void:
	for mask in 8:
		var b := start()
		b.units[0].cell = Field.ROPE
		var aboard := []
		var shore := []
		for i in 3:
			var id: String = Crossing.TRAVELLERS[i]
			if mask & (4 >> i):
				aboard.append(id)
				b.travellers[id].cell = Field.FERRY
			else: shore.append(id)
		await mount(b)
		await press("Отчалить")
		check("На борту   ·   "+board.list_people(aboard) in labels(),"Aboard %d" % mask)
		var title := "На берегу" if shore.is_empty() else "Останутся на берегу"
		check(title+"   ·   "+board.list_people(shore) in labels(),"Ashore %d" % mask)
		await press("Отчалить")
		check(reports.size() == 1 and reports[0].rescue_result.rescued == aboard and (reports[0].outcome == "victory") == (mask == 7),"Sailed %d" % mask)
	var b := start()
	b.units[0].cell = Field.ROPE
	b.tools_carrier = "borin"
	b.travellers.passenger_b.cell = Field.FERRY
	b.ap = 0
	await mount(b)
	check(not option("Отчалить") and board.chart.targets.is_empty(),"No commands without AP")
	b.ap = 1
	await mount(b)
	await press("Уйти отрядом")
	check("Никого не вывезут" in labels(),"Land retreat warning")
	await press("Уйти без парома")
	check(reports.size() == 1 and not reports[0].rescue_result.departed and reports[0].rescue_result.rescued.is_empty() and not reports[0].rescue_result.tools,"Retreat without ferry")
	b = start("pier","",["borin"])
	b.units[0].cell = Field.ROPE
	b.units[0].hp = 1
	b.units[-2].cell = 15
	b.travellers.son.cell = Field.GANGWAY
	await mount(b)
	await end_round()
	check(reports.size() == 1 and reports[0].outcome == "defeat" and Field.aboard(b).is_empty(),"Last guard lost before boarding")

func run() -> void:
	root.size = Vector2i(1280,720)
	var host = preload("res://scripts/main.gd").new()
	host.save_enabled = false
	host.game = State.new()
	host.game.battle = start()
	host.setup_theme()
	board.theme = host.theme
	board.bind(host.game.battle)
	host.free()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.changed.connect(func(): changes += 1)
	board.save_requested.connect(func(): saves += 1)
	board.finished.connect(func(result): reports.append(result))
	root.add_child(board)
	await settle()
	await test_shields()
	if not failures: await test_paths()
	if not failures: await test_landing()
	if not failures: await test_outcomes()
	board.queue_free()
	await settle()
	print("CROSSING BOARD: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
