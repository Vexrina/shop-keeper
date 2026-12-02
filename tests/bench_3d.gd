extends SceneTree
const Bench = preload("res://scripts/craft_bench.gd")
const Models = preload("res://scripts/model_stage.gd")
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
			check(bench.model_view.rendered_parts == 3, "All three actual component meshes appear in trays: %d %s" % [kind,processing])
			if processing == "reinforced" and "--capture" in OS.get_cmdline_user_args():
				for frame in 4: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://screenshots/bench_3d_%d_assembly.png" % kind)
			for i in 3: bench.place_part(i,bench.slot(i).get_center())
			bench.model_view.sync(bench)
			check(bench.stage == "forge" and bench.model_view.rendered_parts == 1, "Assembly produces one real 3D workpiece")
			for i in 3: bench.hammer(bench.hit_position(i))
			var draft: Dictionary = JSON.parse_string(JSON.stringify(bench.export_draft()))
			bench.restore_draft(draft)
			check(bench.stage == "polish" and bench.processing == processing, "3D work restores the same recipe, variant and crafting stage")
			for point in bench.patches.duplicate(): bench.polish(point)
			bench.model_view.sync(bench)
			check(bench.stage == "ready", "Polishing completes the 3D workpiece")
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
