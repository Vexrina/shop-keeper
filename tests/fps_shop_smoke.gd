extends SceneTree
const State = preload("res://scripts/campaign/campaign_state.gd")
const World = preload("res://scripts/shop/walking_world.gd")
const SAVE = "user://fps_shop_smoke.json"
var ui
var checks: int = 0
var failures: int = 0
var screenshots: bool = false

func _initialize() -> void:
	screenshots = "--capture" in OS.get_cmdline_user_args()
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func frames(count: int) -> void:
	for i in count: await physics_frame

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	ui._input(event)

func capture(name: String) -> void:
	for i in 5: await process_frame
	if not screenshots: return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://screenshots/fps_%s.png" % name)

func point(id: String) -> Dictionary:
	for value in ui.world_view.interaction_points(ui.game):
		if str(value.id) == id: return value
	return {}

func approach(id: String) -> bool:
	var target: Dictionary = point(id)
	if target.is_empty(): return false
	var at: Vector3 = target.position
	var player = ui.world_view.player
	player.move_input(Vector2.ZERO)
	for distance in [1.35,1.8,2.0]:
		for i in 12:
			var angle: float = i * TAU / 12
			var spawn := Vector3(at.x+sin(angle)*distance,0.12,at.z+cos(angle)*distance)
			if absf(spawn.x) > 7.65 or absf(spawn.z) > 4.65: continue
			player.spawn(spawn,0)
			await frames(3)
			player.eye.look_at(at,Vector3.UP)
			var chosen: Dictionary = ui.world_view.aimed_interaction(ui.game)
			if str(chosen.get("id","")) == id: return true
	return false

func fixture() -> void:
	ui.game = State.new()
	ui.game.phase = 1
	ui.game.party_unlocked = true
	ui.game.reputation = 12
	ui.game.workstations.armor = true
	ui.game.learned_recipes.append("shield")
	ui.modal = ""
	ui.input_paused = false
	ui.navigate_room("workshop")

func run() -> void:
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	root.add_child(ui)
	await frames(12)
	fixture()
	await frames(5)
	var player = ui.world_view.player
	check(player is CharacterBody3D and ui.world_view.camera.projection == Camera3D.PROJECTION_PERSPECTIVE,"Game uses a physical first-person character and perspective camera")
	player.spawn(Vector3(-0.8,0.3,4.0),PI)
	player.move_input(Vector2(0,-1))
	await frames(50)
	check(player.is_on_floor() and player.position.y > -0.05 and player.position.y < 0.3,"Actual shop floor supports walking capsule with gravity")
	check(player.position.z > 4.5 and player.position.z < 4.85,"Closed front wall stops real walking rather than letting player leave the diorama")
	player.spawn(Vector3(-1,0.12,3.8),0)
	player.move_input(Vector2(0,-1))
	var start: Vector3 = player.position
	await frames(20)
	check(player.position.distance_to(start) > 0.7,"WASD movement travels across actual room space")
	player.move_input(Vector2.ZERO)
	var hours: int = ui.game.hours
	player.look(Vector2(100,50))
	await frames(5)
	check(ui.game.hours == hours,"Walking and looking do not silently advance campaign hours")
	player.spawn(Vector3(6.6,0.12,3.5),0)
	player.eye.look_at(point("bench").position,Vector3.UP)
	var distant_target: Dictionary = ui.world_view.aimed_interaction(ui.game)
	check(str(distant_target.get("id","")) != "bench" and ui.scene == "workshop","Distant bench cannot be activated by looking at it")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(300,520)
	click.pressed = true
	ui._gui_input(click)
	check(ui.scene == "workshop" and ui.modal == "","Former background pixel clicks do not remotely activate stations")
	var reachable: bool = await approach("bench")
	check(reachable,"Workbench has a reachable unobstructed interaction position")
	if reachable:
		var original: Vector3 = player.position
		await capture("workshop")
		key(KEY_E)
		check(ui.scene == "bench" and ui.bench != null and not player.enabled,"E at the physical bench opens crafting and suspends walking")
		await capture("bench")
		key(KEY_ESCAPE)
		await frames(3)
		check(ui.scene == "workshop" and player.enabled and player.position.distance_to(original) < 0.1,"Leaving the bench restores walking at the same physical position")
	for id in ["inventory","party","upgrade"]:
		reachable = await approach(id)
		check(reachable,"Physical station can be approached: " + id)
		if reachable:
			key(KEY_E)
			check(ui.modal != "" and not player.enabled,"Station opens its interface and releases movement: " + id)
			var frozen: Vector3 = player.position
			player.move_input(Vector2(1,0))
			await frames(10)
			check(player.position == frozen,"Open station interface prevents body drift: " + id)
			player.move_input(Vector2.ZERO)
			key(KEY_ESCAPE)
			check(ui.modal == "" and player.enabled,"Escape restores movement after station: " + id)
	reachable = await approach("bench")
	if reachable:
		var target: Dictionary = point("bench")
		var obstacle := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.7,1.5,0.7)
		collision.shape = shape
		obstacle.add_child(collision)
		ui.world_view.stage_root.add_child(obstacle)
		obstacle.global_position = player.camera.global_position.lerp(target.position,0.3)
		await frames(3)
		check(ui.world_view.aimed_interaction(ui.game).is_empty() and not ui.interact(),"A solid occluder blocks interaction through a wall")
		obstacle.queue_free()
		await frames(3)
	var room_id: int = ui.world_view.room.get_instance_id()
	player.spawn(Vector3(-1,0.12,-2.4),0)
	player.move_input(Vector2(1,0))
	await frames(60)
	check(player.position.x > 1.8 and ui.world_view.room.get_instance_id() == room_id,"Player walks through the actual door into the sales area without a room reload")
	player.spawn(Vector3(4.6,0.12,1.8),0)
	player.move_input(Vector2(0,-1))
	await frames(35)
	check(player.position.z > 0.75,"Actual sales counter blocks movement through its furniture")
	player.move_input(Vector2.ZERO)
	await capture("shop")
	for id in ["inventory","orders","customer","city"]:
		reachable = await approach(id)
		check(reachable,"Sales-room interaction is reachable in first person: " + id)
		if reachable:
			key(KEY_E)
			check(ui.modal != "" and not player.enabled,"Nearby sales-room interaction opens the matching UI: " + id)
			key(KEY_ESCAPE)
	player.spawn(Vector3(2,0.12,-2.4),0)
	player.move_input(Vector2(-1,0))
	await frames(60)
	player.move_input(Vector2.ZERO)
	check(player.position.x < -0.8 and ui.world_view.room.get_instance_id() == room_id,"Player walks back into the yard without teleport or room reconstruction")
	var pose: Vector3 = player.position
	ui.store_spatial_state()
	check(ui.game.save_game(SAVE),"Campaign saves physical room positions to an isolated file")
	var restored = State.new()
	check(restored.load_game(SAVE),"Campaign with physical pose reloads")
	var recovered := World.new()
	root.add_child(recovered)
	recovered.restore_pose_state(restored.spatial_state)
	recovered.show_location("workshop",restored)
	check(recovered.player.position.distance_to(pose) < 0.15,"Disk reload restores physical position in the unified level without duplicating campaign data")
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	recovered.queue_free()
	await process_frame
	var old: Dictionary = restored.export_data()
	old.erase("spatial_state")
	var legacy = State.new()
	check(legacy.import_data(old) and legacy.spatial_state.is_empty(),"Existing v5 saves without walking coordinates still import safely")
	var corrupt: Dictionary = restored.export_data()
	corrupt.spatial_state = {"poses":{"workshop":{"position":[0,"broken",0]}}}
	var untouched: String = JSON.stringify(legacy.export_data())
	check(not legacy.import_data(corrupt) and JSON.stringify(legacy.export_data()) == untouched,"Invalid physical pose is rejected before campaign mutation")
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(SAVE)
	player.clear_move_input()
	ui.queue_free()
	await process_frame
	print("FPS SHOP: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
