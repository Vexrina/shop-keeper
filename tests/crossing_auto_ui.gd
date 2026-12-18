extends "res://tests/crossing_ui.gd"

func run() -> void:
	root.size = Vector2i(1280,720)
	if DisplayServer.get_name() != "headless":
		captures = ProjectSettings.globalize_path("user://crossing_auto_ui_" + RenderingServer.get_current_rendering_method())
		DirAccess.make_dir_recursive_absolute(captures)
	await opening()
	if not failures: await automatic_trip()
	ui.queue_free()
	await process_frame
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("CROSSING AUTO UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func automatic_trip() -> void:
	await map_plan()
	await click("+ Мира")
	await click("Тропа по гряде")
	await click("Отправить разведку")
	for i in 3: await click("Ждать до ближайшего")
	check(game.crossing.intel.patrol, "Scout returns from ridge")
	await map_plan()
	await click("Спасение")
	await click("Нанять проводника")
	await click("Нижний настил")
	await click("Тропа по гряде")
	await click("Серые плащи")
	await click("Удерживать проход")
	check("Автобой" in words() and "Руна" in words() and "25%" in words(), "Confirmed command before hire")
	var start: int = game.hours
	var gold: int = game.gold
	await click("Начать спасение")
	if game.expeditions.is_empty():
		check(false, "Paid mission in progress")
		return
	check(game.gold == gold - game.groups[0].fee and game.expeditions[0].order.retreat == "hold","Displayed price and instruction applied")
	for i in 2: await click("Ждать до ближайшего")
	check(not board() and not game.has_event() and game.hours == start + 4, "No manual input or extra tick")
	check_outcome(game.expeditions[0].rescue_result)
	check("Автобой" in words() and "Ящик на пароме" in words(),"Autoplay report during return")
	await capture("01_autoplay")
	reload_game()
	ui.trigger("map")
	await click("Ждать до ближайшего")
	var contract: Dictionary = game.crossing.contract
	check(game.hours == start + 7 and contract.stage == "returned" and contract.repaired,"Single return after loading")
	if contract.stage != "returned": return
	check(contract.result.rescued == State.Crossing.TRAVELLERS and contract.result.tools, "All three and tools")
	await click("К перевозчице")
	check("вмятину" in words() and "починен" in words(),"Consequences reach the counter")
	await capture("02_return")
	await click("Попрощаться")
	check(ui.world_view.walk_active,"Walking restored after report")
