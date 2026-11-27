extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280, 800)
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	DirAccess.make_dir_recursive_absolute("res://screenshots")
	for index in [0, 1, 3, 4]:
		ui.navigate(index)
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png("res://screenshots/screen_%d.png" % index)
	print("VISUAL SMOKE: captured workshop, shop, party, expeditions")
	quit()
