extends SceneTree
const Bench = preload("res://scripts/crafting/craft_bench.gd")
const Models = preload("res://scripts/common/model_stage.gd")
const Craft = preload("res://tests/craft_methods.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func run() -> void:
	root.size = Vector2i(1280,720)
	var bench := Bench.new()
	bench.size = Vector2(1280,720)
	bench.available_recipes = [0,1,2,3]
	root.add_child(bench)
	for kind in 4:
		for processing in ["standard","reinforced"]:
			var source: Node3D = Models.build_item({"kind":kind,"processing":processing})
			var bounds: AABB = Models.model_bounds(source)
			check(bounds.size.length() < 2.5 and source.find_child("Floorboard*",true,false) == null, "Item export contains only its own geometry")
			source.free()
			bench.processing = processing
			bench.reset_recipe(kind)
			bench.model_view.sync(bench)
			await process_frame
			check(bench.model_view is SubViewport and bench.model_view.own_world_3d, "Bench has an independent real 3D viewport")
			var stage = bench.model_view
			var expected_parts := 2 if kind in [1,2] else 3
			check(stage.rendered_parts == expected_parts and stage.loose.size() == Bench.Strokes.PARTS[kind].size(), "Each loose part and fixed base has visible geometry: %d %s" % [kind,processing])
			check(stage.pieces.has_node("RuneTable") == (kind == 2), "Only the staff uses the rune table")
			if processing == "reinforced" and "--capture" in OS.get_cmdline_user_args():
				for frame in 4: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://screenshots/bench_3d_%d_assembly.png" % kind)
			Craft.assemble(bench)
			bench.model_view.sync(bench)
			check(bench.stage == "forge" and bench.model_view.rendered_parts == 1, "Assembly produces one real 3D workpiece")
			check(stage.pieces.has_node("Wedge") == (kind == 1), "Only the axe has a physical wedge")
			for i in (2 if kind == 1 else 3): Craft.next_action(bench)
			var draft: Dictionary = JSON.parse_string(JSON.stringify(bench.export_draft()))
			bench.restore_draft(draft)
			check(bench.stage == ("forge" if kind == 1 else "polish") and bench.processing == processing, "3D work restores the same recipe, variant and crafting stage")
			Craft.finish_work(bench)
			bench.model_view.sync(bench)
			check(bench.stage == "ready", "The recipe finishes on its own 3D workpiece")
			bench.take_item()
	if "--capture" in OS.get_cmdline_user_args():
		bench.spark_time = 0
		bench.queue_redraw()
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://screenshots/bench_3d.png")
	bench.queue_free()
	await process_frame
	print("BENCH 3D: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
