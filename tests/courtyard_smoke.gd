extends SceneTree
## Acceptance for one continuous courtyard/shop level, with a physical doorway.
const State = preload("res://scripts/campaign/campaign_state.gd")
const World = preload("res://scripts/shop/walking_world.gd")
const Models = preload("res://scripts/common/model_stage.gd")
const SAVE = "user://courtyard_smoke.json"
var checks: int = 0
var failures: int = 0
var ui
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
	root.get_texture().get_image().save_png("res://screenshots/courtyard_%s.png" % name)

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
			var position := Vector3(at.x+sin(angle)*distance,0.12,at.z+cos(angle)*distance)
			if absf(position.x) > 7.65 or absf(position.z) > 4.65: continue
			player.spawn(position,0)
			await frames(3)
			player.eye.look_at(at,Vector3.UP)
			var chosen: Dictionary = ui.world_view.aimed_interaction(ui.game)
			if str(chosen.get("id","")) == id: return true
	return false

func bounds_named(node: Node, terms: Array[String]) -> Array[AABB]:
	var result: Array[AABB] = []
	if node is MeshInstance3D and node.mesh:
		for term in terms:
			if term.to_lower() in str(node.name).to_lower().replace("_"," "):
				result.append(node.global_transform * node.get_aabb())
				break
	for child in node.get_children(): result.append_array(bounds_named(child,terms))
	return result

func run() -> void:
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.save_enabled = false
	ui.game = State.new()
	root.add_child(ui)
	ui.game.phase = 1
	ui.game.party_unlocked = true
	ui.game.reputation = 12
	ui.game.workstations.armor = true
	ui.game.learned_recipes.append("shield")
	ui.modal = ""
	ui.input_paused = false
	ui.navigate_room("workshop")
	await frames(5)
	var world = ui.world_view
	var player = world.player
	var room_id: int = world.room.get_instance_id()
	var player_id: int = player.get_instance_id()
	var camera_id: int = player.camera.get_instance_id()
	check(FileAccess.file_exists("res://assets/models3d/lavka.glb"),"Continuous courtyard/shop geometry is exported as one reusable level")
	check(str(world.location) == "workshop" and point("shop").is_empty() and point("workshop").is_empty(),"There are no teleport-style shop/workshop interaction markers")
	# Check the full customer route at both edges of a character-sized corridor.
	var street_clear := true
	for i in range(1,world.VISITOR_ROUTE.size()):
		var start: Vector3 = world.VISITOR_ROUTE[i-1] + Vector3.UP
		var end: Vector3 = world.VISITOR_ROUTE[i] + Vector3.UP
		var side := (end-start).normalized().cross(Vector3.UP)*0.28
		for offset in [side,-side]:
			var ray := PhysicsRayQueryParameters3D.create(start+offset,end+offset)
			ray.exclude = [world.resident.get_node("ResidentCollision").get_rid(),player.get_rid()]
			if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): street_clear = false
	check(street_clear,"Customer can pass through the street entrance and reach the public side of the counter")
	player.spawn(Vector3(5.92,0.12,3.8),0)
	player.move_input(Vector2.DOWN)
	await frames(105)
	check(player.position.z > 8.4 and player.is_on_floor(),"Player leaves the shop and walks beyond the street paving")
	player.move_input(Vector2.UP)
	await frames(105)
	check(player.position.z < 4.2 and player.is_on_floor(),"Player can walk from street ground back through the front door")
	var hours: int = ui.game.hours
	key(KEY_J)
	check(ui.modal == "overview" and not player.enabled,"Orders and stock open from the street")
	var overview_text := PackedStringArray()
	for line in ui.find_children("*","Label",true,false): overview_text.append(line.text)
	check("Оружие на складе" in overview_text and "Броня на складе" in overview_text and ui.game.orders[0].name in "\n".join(overview_text),"Overview lists the current order and both equipment categories")
	key(KEY_J)
	check(ui.modal == "" and player.enabled and ui.game.hours == hours,"Closing the overview resumes walking without spending time")
	player.spawn(Vector3(-1,0.12,-2.4),0)
	player.move_input(Vector2(1,0))
	await frames(60)
	check(player.position.x > 1.8 and absf(player.position.z+2.4) < 0.1,"Player physically walks from yard through the doorway into the shop")
	check(player.is_on_floor() and player.position.y > -0.05 and player.position.y < 0.25,"Door threshold is on the same walkable floor instead of floating above it")
	check(world.room.get_instance_id() == room_id and player.get_instance_id() == player_id and player.camera.get_instance_id() == camera_id,"Walking indoors keeps the same level, player and eye camera instances")
	player.move_input(Vector2.ZERO)
	await capture("indoors")
	player.move_input(Vector2(-1,0))
	await frames(60)
	check(player.position.x < -0.8 and world.room.get_instance_id() == room_id,"Player walks back into the yard without teleport or room reload")
	player.move_input(Vector2.ZERO)
	check(ui.game.hours == hours,"Moving through the continuous level leaves campaign time unchanged")
	player.spawn(Vector3(-1,0.12,0),0)
	player.move_input(Vector2(1,0))
	await frames(60)
	check(player.position.x < 0.35,"The dividing wall is solid outside its actual doorway")
	player.move_input(Vector2.ZERO)
	var bench: Dictionary = point("bench")
	var roofs: Array[AABB] = bounds_named(world.room,["awning","canopy"])
	var shelter: bool = false
	for roof in roofs:
		if roof.position.y > 2.0 and roof.has_point(Vector3(bench.position.x,roof.get_center().y,bench.position.z)): shelter = true
	check(shelter,"Outdoor workbench stands beneath actual canopy roof geometry")
	var doors: Array[AABB] = bounds_named(world.room,["door leaf","doorleaf","door plank","doorplank","door open leaf plank"])
	var grounded_door: bool = false
	for door in doors:
		if door.position.y > -0.15 and door.position.y < 0.2 and door.size.y > 1.8: grounded_door = true
	check(grounded_door,"Physical door leaf is mounted at ground level")
	var reachable: bool = await approach("bench")
	check(reachable,"Canopy workbench can be approached for actual first-person interaction")
	if reachable:
		var at: Vector3 = player.position
		await capture("workshop")
		key(KEY_E)
		check(ui.scene == "bench" and not player.enabled and world.room.get_instance_id() == room_id,"Workbench close-up freezes the player while retaining the same physical level")
		await capture("bench")
		key(KEY_ESCAPE)
		await frames(3)
		check(player.enabled and player.position.distance_to(at) < 0.1 and world.room.get_instance_id() == room_id and world.camera == player.camera,"Leaving crafting restores the same player's eye camera and position")
	for id in ["inventory","upgrade","staff_bench","armor_bench","party","orders","customer","city","map","journal","wait"]:
		reachable = await approach(id)
		check(reachable,"Management station is physically reachable in the unified level: " + id)
		if reachable and id in ["armor_bench","staff_bench"]:
			key(KEY_E)
			check(ui.scene == "bench" and ui.bench.kind == (2 if id == "staff_bench" else 3),"Dedicated station opens the right recipe " + id)
			key(KEY_ESCAPE)
		elif reachable and id not in ["map","wait"]:
			key(KEY_E)
			check(world.room.get_instance_id() == room_id and ui.modal != "" and not player.enabled,"Opening a station interface retains the level instance: " + id)
			key(KEY_ESCAPE)
	player.spawn(Vector3(-1.4,0.12,3.8),-0.9)
	player.eye.look_at(Vector3(0.5,1.15,2.3),Vector3.UP)
	await capture("door")
	player.spawn(Vector3(2,0.12,2.4),0.25)
	player.move_input(Vector2.ZERO)
	await frames(5)
	var saved_at: Vector3 = player.position
	ui.store_spatial_state()
	check(ui.game.spatial_state.get("layout","") == "courtyard_v1","Spatial save identifies the unified courtyard layout")
	check(ui.game.save_game(SAVE),"Unified-level position saves to isolated disk file")
	var copy = State.new()
	check(copy.load_game(SAVE),"Unified-level campaign reloads from disk")
	var recovered = World.new()
	root.add_child(recovered)
	recovered.restore_pose_state(copy.spatial_state)
	recovered.show_location("workshop",copy)
	check(recovered.player.position.distance_to(saved_at) < 0.15,"Fresh level instance restores the same saved physical position")
	recovered.queue_free()
	await process_frame
	var campaign: String = JSON.stringify(copy.export_data())
	for old_room in ["shop","workshop"]:
		var legacy := World.new()
		root.add_child(legacy)
		legacy.restore_pose_state({"room":old_room,"return_location":old_room,"poses":{old_room:{"position":[3,0.12,2.7],"yaw":0.0,"pitch":0.0}}})
		legacy.show_location("workshop",copy)
		var position: Vector3 = legacy.player.position
		check(position.x > 0.5 if old_room == "shop" else position.x < 0.5,"Former room pose migrates to the matching safe area: " + old_room)
		check(JSON.stringify(copy.export_data()) == campaign,"Pose migration does not mutate campaign history, gear or progress: " + old_room)
		legacy.queue_free()
		await process_frame
	for shop in ["ironworks","timberyard","bakery"]:
		var window := point(shop)
		check(not window.is_empty(),"Supplier house has a trade window: " + shop)
		if window.is_empty(): continue
		var window_at: Vector3 = window.position
		player.spawn(window_at+Vector3(0,-1.52,-1.25),PI)
		await frames(4)
		player.eye.look_at(window_at)
		key(KEY_E)
		check(ui.modal == shop,"Trade window opens the supplier: " + shop)
		var resource: String = {"ironworks":"iron","timberyard":"wood","bakery":"food"}[shop]
		var stock: int = ui.game.get(resource)
		var coins: int = ui.game.gold
		for action in ui.find_children("*","Button",true,false):
			if action.text.begins_with("Купить "):
				action.pressed.emit()
				break
		check(ui.game.get(resource) == stock+int(State.GOODS[resource].amount) and ui.game.gold == coins-ui.game.goods_price(resource),"Supplier exchanges gold for stock: " + shop)
		key(KEY_ESCAPE)
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(SAVE)
	player.clear_move_input()
	ui.queue_free()
	await process_frame
	print("COURTYARD: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
