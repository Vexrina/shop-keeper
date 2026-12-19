extends SceneTree

const Main = preload("res://scripts/main.gd")
const Models = preload("res://scripts/common/model_stage.gd")
const State = preload("res://tests/helpers/equipped_workshop.gd")
const Siege = State.Siege
const Rules = State.Tactical
const Field = Rules.CrossingBattle
const TEST_SAVE := "user://test_final_shift_05.json"
var checks := 0
var failures := 0
var ui: Control

func _init() -> void:
	call_deferred("run")

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(why)

func reload_disk(game):
	var restored = State.new()
	check(game.save_game(TEST_SAVE) and restored.load_game(TEST_SAVE),"Final shift round trip")
	return restored

func ready_city(rescue: bool):
	var game := State.new()
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.gold = 500
	game.party_unlocked = true
	game.phase = 1
	for i in 3: game.recruit(i)
	game.craft(0,0)
	game.equip_character("borin",1)
	game.craft(2,0,"reinforced")
	game.equip_character("elian",2)
	if rescue:
		game.craft(3,0,"reinforced")
		State.Contract.deliver_first(game,3)
		State.Contract.second_visit(game)
		var contract: Dictionary = game.crossing.contract
		contract.stage = "returned"
		contract.mission = {"id":1,"roster":["borin"]}
		contract.result = {"result_id":"trip/1/1","rescued":["son"],"departed":true,"tools":true}
		contract.repaired = true
		game.applied_results.append("trip/1/1")
		game.next_expedition = 2
	game.phase = 3
	game.siege_round = 3
	return game

func escort(game) -> void:
	var start: int = game.hours
	var b: Dictionary = game.battle
	game.wait_hours(2)
	game.escape("pass")
	check(game.hours == start and game.phase == 3 and not game.can_act(),"Active battle freezes time and evacuation")
	if not b.son: check(Rules.act(b,"move",Field.ROPE),"Assign a guide at the rope")
	check(Rules.act(b,"wait") and Rules.act(b,"attack",12),"Hold the pier")
	check(Rules.act(b,"wait") and Rules.act(b,"move",39) and Rules.act(b,"attack",37),"Stop the patrol")
	check(not Rules.side_alive(b,true),"Patrol cleared")

func siege_modes() -> void:
	for rescued in [false,true]:
		var game = reload_disk(ready_city(rescued))
		for round_index in [-1,0.5,4]:
			var corrupt: Dictionary = game.export_data()
			corrupt.siege_round = round_index
			check(not State.new().import_data(corrupt),"Reject invalid siege round")
		var expected := 3 if rescued else 1
		check(Siege.crew(game).size() == expected,"Restored landing and son help the crew")
		var delegated = reload_disk(game)
		delegated.escape("river")
		delegated = reload_disk(delegated)
		check(delegated.ending.saved == 20+expected*5 and delegated.ending.families.size() == expected,"Crew result matches forecast")
		Siege.start(game)
		check(Rules.is_last_ferry(game.battle) and game.battle.son == rescued,"Siege battle launched")
		if game.battle.is_empty(): return
		escort(game)
		var bad: Dictionary = game.export_data()
		bad.battle.ap += 1
		check(not State.new().import_data(bad),"Reject modified command history")
		var early = reload_disk(game)
		check(Rules.act(early.battle,"retreat"),"Leave by land")
		early.finish_battle(Rules.result(early.battle))
		early = reload_disk(early)
		check(early.route == "pass" and early.ending.families.is_empty() and early.ending.gold < delegated.ending.gold,"Loss leads to smaller land cargo")
		game = reload_disk(game)
		if game.battle.is_empty(): return
		for i in 21:
			if Field.aboard(game.battle).size() == 3: break
			check(Rules.act(game.battle,"wait"),"Protect queue")
		game = reload_disk(game)
		check(Rules.act(game.battle,"depart",Field.ROPE),"Cast off with families after load")
		var time: int = game.hours
		var report := Rules.result(game.battle)
		game.finish_battle(report)
		game = reload_disk(game)
		check(game.phase == 4 and game.ending.saved == 35 and game.hours == time+7,"One battle hour and six hours on the river")
		var snapshot: Dictionary = game.export_data()
		game.finish_battle(report)
		check(snapshot == game.export_data(),"Settlement cannot run twice")
		var invalid := snapshot.duplicate(true)
		invalid.ending.saved += 5
		check(not State.new().import_data(invalid),"Reject inconsistent evacuation totals")
		invalid = snapshot.duplicate(true)
		invalid.ending.families[1] = invalid.ending.families[0]
		check(not State.new().import_data(invalid),"Reject the same family counted twice")
		invalid = snapshot.duplicate(true)
		invalid.ending.families = []
		invalid.ending.saved = 20
		check(not State.new().import_data(invalid),"The ferry cannot leave empty")

func settle() -> void:
	for i in 4: await process_frame

func capture(label: String) -> void:
	await settle()
	for child in ui.find_children("*","Button",true,false):
		if child.is_visible_in_tree():
			check(Rect2(0,0,1280,720).encloses(child.get_global_rect()),"Action fits: "+child.text)
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var filename := "user://shift_%s_%s.png" % [RenderingServer.get_current_rendering_method(),label]
	var shot := root.get_texture().get_image()
	check(shot.get_size() == Vector2i(1280,720) and shot.save_png(filename) == OK,"Captured "+label)

func click(target: String) -> void:
	await settle()
	for button in ui.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and (button.name == target or button.text.begins_with(target)):
			check(not button.disabled,"Active button "+target)
			await click_at(button.get_global_rect().get_center())
			return
	check(false,"Missing action "+target)

func click_at(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event)
		await process_frame
	await settle()

func check_blade(bench, stage: String) -> void:
	var piece: Node = bench.model_view.pieces.get_node("Workpiece")
	var blade := piece.find_child("Blade",true,false) as MeshInstance3D
	check(bench.stage == stage and blade != null,"Sword blade at "+stage)
	if not blade: return
	check(not (blade.material_override and blade.get_surface_override_material(0)),"No hidden blade override at "+stage)
	var surface := blade.get_active_material(0) as StandardMaterial3D
	match stage:
		"assembly": check(surface and surface.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,"Transparent blade guide")
		"forge": check(surface and surface.emission_enabled,"Hot blade during forging")
		"ready": check(surface and surface.albedo_color.is_equal_approx(Models.STOCK_COLORS.fine_steel),"Polished blade shows fine steel")

func visit() -> void:
	ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	preload("res://tests/helpers/story_start.gd").house(ui.game)
	var game = ui.game
	game.craft(0,0)
	game.sell(1,true)
	game.wait_hours(24-game.hours%24)
	root.add_child(ui)
	ui.trigger("orders")
	await click("Market_wood")
	var market = ui.find_child("SupplyView",true,false)
	check(ui.at_market() and ui.supply_selection == "wood" and market.stage.closed,"Midnight stock shortcut reaches closed timber stall")
	await click("Ждать открытия")
	check(ui.find_child("SupplyView",true,false).focus == "wood" and game.hours%24 == 6,"Open timber stall from stock at dawn")
	await click("Закрыть")
	ui.trigger("orders")
	await click("Ремонт")
	await capture("repair")
	await click("RepairTarget")
	await click("RepairTarget")
	check(game.materials.learned.has("fine_steel"),"Two blows finish the trial")
	await capture("trial")
	if not game.materials.learned.has("fine_steel"): return
	await click("К верстаку")
	var bench = ui.bench
	await click_at(bench.sample_rect(1).get_center())
	check(bench.stock_material == "fine_steel","Select 3D sample")
	bench.model_view.sync(bench)
	var blade: MeshInstance3D = bench.model_view.loose[0].find_child("Blade",true,false)
	check(blade.get_surface_override_material(0) != null,"Only blade gets steel color")
	await capture("steel")
	check_blade(bench,"assembly")
	for i in 3:
		bench.place_part(i,bench.slot(i).get_center())
		await settle()
	check_blade(bench,"forge")
	for i in 3:
		bench.hammer(bench.hit_position(i))
		await settle()
	for point in bench.patches.duplicate(): bench.polish(point)
	await settle()
	check_blade(bench,"ready")
	check(bench.take_item() and game.items.back().material_id == "fine_steel","Collect the steel sword")
	ui.navigate_room("workshop")
	ui.game = ready_city(true)
	ui.game.siege_round = 2
	ui.toggle_overview()
	await click("Оборона города")
	await capture("siege")
	await click("Увести")
	ui.toggle_overview()
	await click("Последний рейс")
	await capture("river")
	await click("Защитить паром")
	check(ui.modal == "battle" and Rules.is_last_ferry(ui.game.battle),"Enter field from counter")
	if ui.game.battle.is_empty(): return
	escort(ui.game)
	for i in 15: Rules.act(ui.game.battle,"wait")
	check(Rules.act(ui.game.battle,"depart",Field.ROPE),"Depart UI fixture")
	ui.act(ui.game.finish_battle(Rules.result(ui.game.battle)))
	await capture("epilogue")
	var counter: Node = ui.world_view.room.find_child("Payment",true,false)
	check(counter and counter.find_children("Stack*","Node3D",true,false).size() == 3,"One stack per family")
	await click("Открыть летопись")
	check(ui.section == 6,"Details on demand")

func run() -> void:
	root.size = Vector2i(1280,720)
	siege_modes()
	if not failures: await visit()
	if is_instance_valid(ui): ui.queue_free()
	await settle()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("FINAL SHIFT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
