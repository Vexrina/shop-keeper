extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const Bench = preload("res://scripts/crafting/craft_bench.gd")
const SAVE := "user://craft_methods_test.json"
var failures := 0
var checks := 0
var ui
var capture_prefix := ""

static func mouse(bench, point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = bench.get_global_transform_with_canvas() * (point * bench.size / Vector2(1280,720))
	event.pressed = down
	bench.get_viewport().push_input(event)

static func click(bench, point: Vector2) -> void:
	mouse(bench,point,true)
	mouse(bench,point,false)

static func move_to(bench, point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = bench.get_global_transform_with_canvas() * (point * bench.size / Vector2(1280,720))
	bench.get_viewport().push_input(event)

static func drag(bench, start: Vector2, end: Vector2) -> void:
	mouse(bench,start,true)
	for i in range(1,9): move_to(bench,start.lerp(end,i/8.0))
	mouse(bench,end,false)

static func assemble(bench) -> void:
	for i in Bench.Strokes.PARTS[bench.kind]:
		if not bench.placed[i]: drag(bench,bench.tray(i).get_center(),bench.slot(i).get_center())

static func next_action(bench) -> void:
	if bench.stage == "forge" and bench.kind in [0,3]:
		click(bench,bench.hit_position(bench.hits.find(0)))
	elif bench.stage == "polish" and bench.kind == 0:
		click(bench,bench.patches.front())
	else:
		var path: PackedVector2Array = bench.stroke()
		if not path.is_empty(): drag(bench,path[0],path[1])

static func finish_work(bench) -> void:
	for i in 6:
		if bench.stage not in ["forge","polish"]: return
		next_action(bench)

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func capture(suffix: String) -> void:
	if capture_prefix.is_empty() or DisplayServer.get_name() == "headless": return
	for frame in 4: await process_frame
	await RenderingServer.frame_post_draw
	var filename := "%s_%d_%s.png" % [capture_prefix,ui.bench.kind,suffix]
	check(root.get_texture().get_image().save_png(filename) == OK,"Save " + filename)

func reload_draft() -> void:
	var before: Dictionary = ui.bench.export_draft()
	check(ui.game.manual_draft == before, "Every action reaches campaign draft")
	var game = State.new()
	check(ui.game.save_game(SAVE) and game.load_game(SAVE),"Save and reload campaign at " + before.stage)
	ui.bench.free()
	ui.bench = null
	ui.game = game
	ui.refresh()
	check(ui.bench.export_draft() == before,"Keep exact stage and progress at " + before.stage)

func test_recipe(kind: int) -> void:
	var game = State.new()
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.level = 2
	ui.game = game
	if is_instance_valid(ui.bench):
		ui.bench.free()
		ui.bench = null
	ui.navigate_room("bench")
	click(ui.bench,ui.bench.recipe_rect(kind).get_center())
	click(ui.bench,ui.bench.processing_rect(1).get_center())
	click(ui.bench,ui.bench.quality_rect(1).get_center())
	var stats: Dictionary = ui.bench.preview()
	var initial := Vector2i(game.iron,game.wood)
	var hour: int = game.hours
	check(ui.bench.kind == kind and ui.bench.quality == 1 and ui.bench.processing == "reinforced","Settings via mouse")
	await capture("assembly")
	reload_draft()
	for i in Bench.Strokes.PARTS[kind]:
		drag(ui.bench,ui.bench.tray(i).get_center(),ui.bench.slot(i).get_center())
		check(ui.bench.placed[i],"Place component %d of %d" % [i,kind])
		reload_draft()
		if failures: return
	check(ui.bench.stage == "forge","Assembly completes")
	await capture("forge")
	var before: Dictionary = ui.bench.export_draft()
	click(ui.bench,ui.bench.recipe_rect((kind+1)%4).get_center())
	check(ui.bench.pending_recipe >= 0 and ui.bench.export_draft() == before,"Changing a working recipe requires confirmation")
	click(ui.bench,Bench.KEEP.get_center())
	check(ui.bench.pending_recipe == -1 and ui.bench.export_draft() == before,"Continue keeps work")
	if kind in [1,2]:
		var path: PackedVector2Array = ui.bench.stroke()
		drag(ui.bench,path[1],path[0])
		drag(ui.bench,path[0],path[0]+Vector2(0,105))
		click(ui.bench,path[1])
		check(before == ui.bench.export_draft() and not ui.bench.hammer(path[1]),"No reverse, off-path, clicking or hammer shortcuts")
	for turn in 6:
		if ui.bench.stage == "ready": break
		before = ui.bench.export_draft()
		if turn == 3:
			await capture("polish")
			if kind == 3:
				click(ui.bench,ui.bench.patches[0])
				drag(ui.bench,ui.bench.stroke()[0],Bench.Strokes.BOSS)
				check(before == ui.bench.export_draft(),"Boss does not lock by tapping or cutting through the centre")
		next_action(ui.bench)
		check(before != ui.bench.export_draft(),"Recipe %d advances at action %d" % [kind,turn])
		reload_draft()
		if failures: return
	check(ui.bench.stage == "ready","Finished recipe " + str(kind))
	check(Vector2i(ui.game.iron,ui.game.wood) == initial and ui.game.items.is_empty(),"No cost before taking work")
	await capture("ready")
	click(ui.bench,Bench.TAKE.get_center())
	click(ui.bench,Bench.TAKE.get_center())
	check(ui.game.items.size() == 1 and ui.game.items[0].kind == kind and ui.game.items[0].processing == "reinforced","Exactly one matching item")
	check(initial-Vector2i(ui.game.iron,ui.game.wood) == stats.cost and ui.game.hours == hour+stats.hours,"Single cost matches quote")

func test_legacy() -> void:
	var bench := Bench.new()
	bench.available_recipes = [0,1,2,3]
	bench.size = Vector2(1280,720)
	root.add_child(bench)
	var draft := {"quality":0,"placed":[true,true,true],"hits":[1,1,1],"stage":"polish","processing":"standard"}
	for i in [1,2]:
		draft.kind = i
		draft.stage = "forge"
		draft.hits = [0,1,1]
		bench.restore_draft(JSON.parse_string(JSON.stringify(draft)))
		next_action(bench)
		check(bench.stage == ("ready" if i == 1 else "polish"), "Old unordered strikes advance the new tool")
	draft.stage = "polish"
	draft.hits = [1,1,1]
	for i in 4:
		draft.kind = i
		draft.patches = [[[775,330],[885,330]],[[932,335],[964,320]],[[972,330],[994,330]],[[640,330],[695,330]]][i]
		bench.restore_draft(JSON.parse_string(JSON.stringify(draft)))
		next_action(bench)
		check(bench.stage != "ready","Two old marks leave two actions")
		next_action(bench)
		check(bench.stage == "ready","Legacy polish can finish " + str(i))
	click(bench,bench.recipe_rect(2).get_center())
	click(bench,Bench.DISCARD.get_center())
	check(bench.kind == 2 and bench.stage == "assembly" and not bench.placed.has(true),"Explicit discard starts new project")
	assemble(bench)
	mouse(bench,Bench.Strokes.RUNES[0],true)
	for i in range(1,7): move_to(bench,Bench.Strokes.RUNES[i])
	mouse(bench,Bench.Strokes.RUNES[6],false)
	check(bench.stage == "ready","A single continuous spell connects all runes")
	bench.take_item()
	bench.reset_recipe(0)
	drag(bench,bench.tray(1).get_center(),bench.slot(1).get_center())
	click(bench,bench.recipe_rect(3).get_center())
	check(bench.pending_recipe == 3 and bench.placed[1] and bench.kind == 0,"A single installed part protects the draft")
	click(bench,Bench.KEEP.get_center())
	assemble(bench)
	for i in 3: next_action(bench)
	drag(bench,Bench.Strokes.BLADE.front(),Bench.Strokes.BLADE.back())
	check(bench.stage == "ready","A single whetstone pass follows the whole edge")
	bench.free()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): capture_prefix = arg.trim_prefix("--out=")
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	root.add_child(ui)
	await process_frame
	for i in 4:
		await test_recipe(i)
		if failures: break
	ui.free()
	test_legacy()
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	await process_frame
	print("CRAFT METHODS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
