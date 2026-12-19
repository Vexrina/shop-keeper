extends SceneTree

const Bench = preload("res://scripts/crafting/craft_bench.gd")
var failures: int = 0

func check(value: bool, description: String) -> void:
	if not value:
		failures += 1
		push_error(description)

func click(bench, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	bench._gui_input(event)
	event.pressed = false
	bench._gui_input(event)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var bench = Bench.new()
	bench.size = Vector2(1280,720)
	root.add_child(bench)
	bench.reset_recipe(3)
	check(bench.kind == 0,"Closed recipe cannot be selected directly")
	click(bench,bench.processing_rect(1).get_center())
	check(bench.processing == "reinforced","Mouse selects reinforced processing")
	for index in 3:
		click(bench,bench.tray(index).get_center())
		click(bench,bench.slot(index).get_center())
	check(bench.stage == "forge","Mouse assembly reaches forge")
	click(bench,bench.hit_position(0))
	var draft: Dictionary = JSON.parse_string(JSON.stringify(bench.export_draft()))
	var restored = Bench.new()
	restored.size = Vector2(1280,720)
	root.add_child(restored)
	restored.restore_draft(draft)
	check(restored.stage == "forge" and restored.processing == "reinforced" and int(restored.hits[0]) == 1,"JSON restores forge progress and processing")
	for index in [1,2]: click(restored,restored.hit_position(index))
	check(restored.stage == "polish" and restored.patches.size() == 3,"Only three total strikes and three polishing marks")
	var polish_draft: Dictionary = JSON.parse_string(JSON.stringify(restored.export_draft()))
	bench.restore_draft(polish_draft)
	check(bench.patches[0] is Vector2,"JSON points restored as vectors")
	for point in bench.patches.duplicate(): click(bench,point)
	check(bench.stage == "ready","Mouse polishing completes")
	click(bench,Vector2(650,585))
	check(bench.stage == "finished" and bench.export_draft().is_empty(),"Taking item clears reusable draft")
	restored.restore_draft({"stage":"finished","kind":0})
	check(restored.stage == "polish","Finished draft never restores as ready")
	if Bench.RECIPES.size() > 3:
		bench.available_recipes.append(3)
		bench.reset_recipe(3)
		check(bench.kind == 3,"Unlocked shield recipe is selectable")
	await process_frame
	print("Bench draft checks: ", failures, " failures")
	quit(1 if failures else 0)
