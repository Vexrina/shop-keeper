extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const Board = preload("res://scripts/battle/tactical_board.gd")
const Craft = preload("res://tests/craft_methods.gd")
const SAVE := "user://workshop_shortcuts.json"
var ui
var checks := 0
var failures := 0

class IsolatedState extends State:
	func save_blocked(path: String = SAVE_PATH) -> bool:
		return super.save_blocked(SAVE if path == SAVE_PATH else path)

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func frames() -> void:
	for i in 4: await process_frame

func key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)
	await frames()

func capture(stage: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await frames()
	await RenderingServer.frame_post_draw
	var filename := "user://workshop_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	check(root.get_texture().get_image().save_png(filename) == OK,"Captured " + stage)

func button(title: String) -> Button:
	for node in ui.find_children("*","Button",true,false):
		if node.is_visible_in_tree() and node.text.begins_with(title): return node
	return null

func mouse(at: Vector2, code: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = code
	event.pressed = down
	root.push_input(event)

func click_at(at: Vector2) -> void:
	mouse(at,MOUSE_BUTTON_LEFT,true)
	mouse(at,MOUSE_BUTTON_LEFT,false)
	await frames()

func click(title: String) -> void:
	var target := button(title)
	check(target != null and not target.disabled, "Clickable " + title)
	if not target: return
	check(Rect2(Vector2.ZERO,root.size).encloses(target.get_global_rect()),"Fits window " + title)
	await click_at(target.get_global_rect().get_center())

func board() -> Board:
	for child in ui.get_children():
		if child is Board: return child
	return null

func practice() -> void:
	var game = ui.game
	var before: Dictionary = game.export_data().duplicate(true)
	await key(KEY_B)
	check(ui.modal == "practice" and board() and board().practice and not ui.world_view.walk_active,"B starts isolated practice")
	if not board(): return
	check(button("Сохранить бой") == null and board().battle != game.battle,"No campaign save action")
	var chart = board().chart
	check(board().plans_panel.get_child_count() == 0,"Hidden forecast is built on demand")
	check(chart.actors.size() == 8 and chart.ground.boat != null,"Three heroes, two opponents, three travellers and a real ferry")
	await capture("pier")
	await key(KEY_TAB)
	check(chart.show_plans and board().plans_panel.is_visible_in_tree(),"Tab forecast")
	await key(KEY_ESCAPE)
	check(not chart.show_plans and board() != null,"Escape closes forecast")
	var center := Vector2(640,360)
	var initial: Transform3D = chart.camera.transform
	mouse(center,MOUSE_BUTTON_RIGHT,true)
	var turn := InputEventMouseMotion.new()
	turn.relative = Vector2(56,-18)
	turn.position = center+turn.relative
	turn.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(turn)
	mouse(turn.position,MOUSE_BUTTON_RIGHT,false)
	check(chart.yaw < -0.65 and chart.pitch < 0.5 and chart.camera.transform != initial,"Rotate and tilt by dragging over the field")
	var distance_before: float = chart.distance
	for i in 3:
		mouse(chart.point(30),MOUSE_BUTTON_WHEEL_UP,true)
		mouse(chart.point(30),MOUSE_BUTTON_WHEEL_UP,false)
	await frames()
	check(chart.distance < distance_before and chart.distance > 10,"Wheel closes in")
	await capture("close")
	var dest: Vector2 = chart.point(28)
	check(chart.pick(dest) == 28,"Target still matches perspective projection")
	await click_at(dest)
	check(chart.selection.get("cell") == 28 and board().battle.commands.is_empty(),"First click is preview")
	var portrait_id: int = board().portrait.model.get_instance_id()
	await key(KEY_ENTER)
	check(board().battle.commands.size() == 1 and board().battle.units[0].cell == 28,"Confirm one step after changing angle")
	check(board().portrait.model.get_instance_id() == portrait_id,"Moving the same hero keeps the portrait model")
	await key(KEY_TAB)
	check(board().plans_panel.is_visible_in_tree() and not board().plans_dirty,"Tab refreshes the forecast after moving")
	await key(KEY_TAB)
	await key(KEY_HOME)
	check(chart.camera.transform.is_equal_approx(initial),"Home restores view")
	await key(KEY_SPACE)
	check(board().battle.active == 1,"Pass the turn")
	check(board().portrait.model.get_meta("character_id") == "mira","Portrait follows the active fighter")
	await key(KEY_ESCAPE)
	await click("Начать заново")
	check(board().battle.commands.is_empty() and ui.practice == board().battle,"Practice restart")
	var cell: Vector2 = board().chart.point(28)
	await click_at(cell)
	await click_at(cell)
	check(board().battle.commands.size() == 1 and board().battle.units[0].cell == 28,"Click twice to move")
	await key(KEY_ESCAPE)
	await click("Уйти отрядом")
	check(board().warning != null and not board().chart.enabled,"Retreat asks for confirmation")
	await click("Уйти без парома")
	check(button("Ещё раз") != null and board().battle.outcome != "","Practice result")
	await click("Ещё раз")
	await click("В лавку")
	check(ui.modal == "" and ui.world_view.walk_active and ui.practice.is_empty(),"Walk immediately after practice")
	check(before == game.export_data(),"No effects on time, stock, expeditions or campaign")
	await key(KEY_ESCAPE)
	await click("Пробный бой")
	check(board() != null,"Pause shortcut")
	await click("В лавку")
	check(before == game.export_data(),"Direct exit preserves campaign")

func mastery() -> void:
	var game = ui.game
	var hours: int = game.hours
	await key(KEY_K)
	check(ui.modal == "upgrade" and not ui.world_view.walk_active,"Mastery from K")
	check(button("Установить бронный верстак").disabled,"Station has separate objectives")
	await capture("mastery")
	await click("Улучшить мастерскую")
	check(game.level == 2 and game.hours == hours+6 and game.gold == 40,"Q2 costs 80 and six hours")
	check(button("Улучшить мастерскую").disabled and "120" in button("Улучшить мастерскую").tooltip_text,"Missing money")
	game.gold = 160
	ui.refresh()
	await frames()
	await click("Улучшить мастерскую")
	check(game.level == 3 and game.hours == hours+12 and game.gold == 0 and not button("Улучшить мастерскую"),"Q3 costs 160 and six hours")
	check(not game.workstations.armor,"Quality does not unlock armor")
	await click("Подмастерье")
	check(ui.modal == "apprentice" and button("Получить звание") != null,"Apprentice management")
	await capture("apprentice")
	await key(KEY_K)
	check(ui.modal == "upgrade","K returns to mastery from Nim")
	await key(KEY_ESCAPE)
	check(ui.world_view.get_camera_3d() == ui.world_view.player.camera,"Return to first person")
	check(game.save_game(SAVE) and State.new().load_game(SAVE),"Save at maximum quality")
	ui.trigger("staff_bench")
	check(ui.bench.kind == 2 and ui.bench.max_quality == 3,"Quality visible at enchanting table")
	await key(KEY_K)
	await key(KEY_K)
	check(ui.bench.visible and ui.bench.kind == 2,"Return to correct bench")
	await key(KEY_ESCAPE)

func station() -> void:
	var game := State.new()
	preload("res://tests/helpers/story_start.gd").house(game)
	game.craft(0,0)
	game.craft(1,0)
	game.sell(1,true)
	game.production.specialization = "blades"
	game.gold = 500
	game.wood = 35
	game.iron = 35
	ui.game = game
	ui.bench.free()
	ui.bench = null
	ui.navigate_room("workshop")
	ui.trigger("staff_bench")
	await frames()
	Craft.assemble(ui.bench)
	Craft.next_action(ui.bench)
	var draft: Dictionary = game.manual_draft.duplicate(true)
	check(draft.kind == 2 and draft.stage == "forge","Enchantment started at dedicated table")
	await key(KEY_ESCAPE)
	State.Apprentice.enqueue(game,0)
	check(game.production.queue.size() == 1 and game.craft_reason(2,0).is_empty() and not game.craft_reason(0,0).is_empty(),"Nim can forge while master enchants")
	game.story.step = "legacy"
	game.phase = 1
	game.reputation = 12
	game.depart(0,0)
	check(game.expeditions.size() == 1,"Expedition in progress")
	await practice()
	check(game.save_game(SAVE),"Save while two workstations are active")
	var restored := State.new()
	check(restored.load_game(SAVE) and restored.production.queue.size() == 1,"Reload production and expedition")
	var overlap: Dictionary = restored.export_data().duplicate(true)
	overlap.manual_draft.kind = 0
	check(not restored.import_data(overlap) and restored.manual_draft.kind == 2,"Reject a simultaneous weapon draft on Nim's station")
	ui.bench.free()
	ui.bench = null
	ui.game = restored
	ui.trigger("staff_bench")
	await frames()
	check(ui.bench.export_draft() == draft,"Enchantment progress survives practice and reload")
	await key(KEY_ESCAPE)
	ui.trigger("bench")
	check(ui.modal == "apprentice","Nim reserved only the weapons bench")
	ui.close_modal()
	ui.trigger("staff_bench")
	await frames()
	var before := Vector2i(restored.iron,restored.wood)
	var cost: Vector2i = ui.bench.preview().cost
	var next := restored.next_id
	Craft.finish_work(ui.bench)
	check(ui.bench.take_item(),"Finish the staff while the apprentice is busy")
	check(before - Vector2i(restored.iron,restored.wood) == cost and restored.manual_draft.get("stage","assembly") == "assembly","Only the quoted materials are consumed")
	var loaded := State.new()
	check(loaded.import_data(JSON.parse_string(JSON.stringify(restored.export_data()))),"Reload with two workstations after payment")
	for i in 6:
		if loaded.work.is_empty(): break
		if loaded.has_event(): loaded.resolve_event(loaded.expeditions[0].id,"pass")
		else: loaded.continue_work()
	check(loaded.next_id == next+1 and loaded.item_by_id(next).kind == 2,"One finished staff")
	check(loaded.import_data(JSON.parse_string(JSON.stringify(loaded.export_data()))) and loaded.next_id == next+1,"No duplicate on reload")

func failed_load() -> void:
	var file := FileAccess.open(SAVE,FileAccess.WRITE)
	file.store_string('{"version":99}')
	file.close()
	var failed := IsolatedState.new()
	check(not failed.load_game(SAVE) and failed.save_blocked(),"Unrecognized save stays protected")
	ui.game = failed
	ui.navigate_room("workshop")
	ui.message_time = 0
	await key(KEY_ESCAPE)
	await capture("protected")
	await click("Летопись")
	await click("Начать новую кампанию")
	var dialogs: Array = ui.find_children("*","ConfirmationDialog",true,false)
	check(dialogs.size() == 1 and ui.game == failed,"Restart requires confirmation")
	if dialogs.size() == 1:
		dialogs[0].confirmed.emit()
		await frames()
		check(ui.game != failed and not ui.game.save_blocked(),"Confirmed new campaign can save")
	check(FileAccess.get_file_as_string(SAVE) == '{"version":99}',"Disabled UI autosave leaves test file intact")

func run() -> void:
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	preload("res://tests/helpers/story_start.gd").house(ui.game)
	root.add_child(ui)
	await frames()
	ui.input_paused = false
	ui.refresh()
	await capture("shop")
	for section in [4,5]:
		ui.open_ledger(section)
		check(ui.world_view.render_target_update_mode == SubViewport.UPDATE_DISABLED,"Opaque panels suspend the shop renderer")
		ui.close_modal()
		check(ui.world_view.render_target_update_mode == SubViewport.UPDATE_ALWAYS,"Shop renderer resumes after closing the panel")
	await practice()
	await mastery()
	await station()
	await failed_load()
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(SAVE)
	ui.queue_free()
	await frames()
	print("WORKSHOP SHORTCUTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
