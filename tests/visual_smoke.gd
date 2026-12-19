extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280,720)
	var ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	root.add_child(ui)
	ui.message_time = 0
	DirAccess.make_dir_recursive_absolute("res://screenshots")
	ui.navigate_room("workshop")
	await capture("screen_0")
	ui.reveal_hotspots = true
	await capture("hotspots")
	ui.reveal_hotspots = false
	ui.navigate_room("shop")
	await capture("screen_2")
	ui.navigate_room("bench")
	await capture("screen_1")
	for index in 3: ui.bench.place_part(index,ui.bench.slot(index).get_center())
	await capture("bench_forge")
	for index in 3:
		for hit in 2: ui.bench.hammer(ui.bench.hit_position(index))
	for patch in ui.bench.patches.duplicate(): ui.bench.polish(patch)
	await capture("bench_ready")
	ui.bench.take_item()
	ui.navigate_room("shop")
	ui.trigger("orders")
	await capture("orders")
	ui.selected_item = 1
	ui.modal = "inspect"
	ui.refresh()
	await capture("item")
	ui.navigate_room("map")
	await capture("map")
	await capture("screen_4")
	ui.open_ledger(3)
	await capture("screen_3")
	ui.game.phase = 1
	ui.game.party_unlocked = true
	ui.game.reputation = 12
	for index in 3:
		ui.game.heroes[index].hired = true
		ui.game.craft(0,0)
		ui.game.equip(index,ui.game.next_id-1)
	ui.open_ledger(4)
	await capture("party")
	ui.game.depart(0)
	ui.game.wait_hours(2)
	ui.open_ledger(5)
	await capture("event")
	await capture("screen_5")
	ui.game.expeditions = []
	ui.game.work = {}
	ui.game.phase = 2
	ui.game.war_start = ui.game.hours - 40
	ui.game.update_front()
	ui.open_ledger(0)
	await capture("front")
	ui.game.phase = 3
	ui.open_ledger(0)
	await capture("siege")
	for index in 3: ui.game.siege_action("evacuate")
	ui.game.escape("river")
	ui.open_ledger(0)
	await capture("ending")
	print("VISUAL SMOKE: captured shop, manual crafting, orders, map, event and campaign finale")
	quit()

func capture(name: String) -> void:
	for frame in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://screenshots/%s.png" % name)
