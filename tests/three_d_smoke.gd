extends SceneTree
## Asset and presentation acceptance; fixtures do not modify the user's save.
const State = preload("res://tests/helpers/equipped_workshop.gd")
const Stage = preload("res://scripts/common/model_stage.gd")
const Preview = preload("res://scripts/common/model_preview.gd")
const TEST_SAVE = "user://three_d_smoke_test.json"
var checks: int = 0
var failures: int = 0
var capture_images: bool = false

func _initialize() -> void:
	capture_images = "--capture" in OS.get_cmdline_user_args()
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func mesh_count(node: Node) -> int:
	var result: int = 1 if node is MeshInstance3D and node.mesh != null else 0
	for child in node.get_children(): result += mesh_count(child)
	return result

func item_ids(node: Node) -> Array:
	var result: Array = []
	if node.has_meta("item_id"): result.append(int(node.get_meta("item_id")))
	for child in node.get_children(): result.append_array(item_ids(child))
	return result

func find_button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption: return node
	for child in node.get_children():
		var found: Button = find_button(child,caption)
		if found: return found
	return null

func capture(name: String) -> void:
	for frame in 5: await process_frame
	if not capture_images: return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://screenshots/three_d_%s.png" % name)

func test_assets() -> void:
	var files: Array[String] = []
	for asset in ["lavka","workshop","shop","workbench","map","patrol"]: files.append("res://assets/models3d/%s.glb" % asset)
	for id in State.Characters.create(): files.append("res://assets/models3d/characters/%s.glb" % id)
	for type in Stage.ITEM_TYPES:
		for variant in ["standard","reinforced"]: files.append("res://assets/models3d/items/%s_%s.glb" % [type,variant])
	check(files.size() == 26,"3D assets include the courtyard, patrol gear and reusable character/item models")
	for path in files:
		check(FileAccess.file_exists(path) and ResourceLoader.exists(path),"Exported and imported model exists: " + path)
		var model: Node3D = Stage.load_model(path)
		check(mesh_count(model) > 0,"Model contains actual mesh geometry: " + path)
		if "/characters/" in path:
			var bounds: AABB = Stage.model_bounds(model)
			check(bounds.position.y > -0.2 and bounds.position.y < 0.25 and bounds.size.y > 1.3 and bounds.size.y < 2.5,"Character uses metre scale and feet origin: " + path)
			var head := model.find_child("HeadPivot",true,false) as MeshInstance3D
			var outfit := model.find_child("Outfit",true,false) as MeshInstance3D
			var uniform := model.find_child("Uniform",true,false) as MeshInstance3D
			check(head and head.mesh and head.position.is_equal_approx(Vector3.UP*1.44),"Head turns at the neck: "+path)
			check(outfit and uniform and mesh_count(model) == 3,"Separate head, uniform and outfit: "+path)
			for grip_name in ["WeaponGrip","OffhandGrip"]:
				var grip := model.find_child(grip_name,true,false) as Node3D
				var offset := Vector3(0.43 if grip_name == "WeaponGrip" else -0.43,0.94,0.04)
				check(grip and head and grip.position.is_equal_approx(offset) and grip.get_parent() == head.get_parent(),"Independent hand anchor "+grip_name+": "+path)
		model.free()

func fixture():
	var game = State.new()
	game.phase = 1
	game.party_unlocked = true
	game.heroes[1].hired = true
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.gold = 500
	game.iron = 50
	game.wood = 50
	game.craft(0,0)
	game.craft(3,0,"reinforced")
	return game

func test_equipment() -> void:
	var game = fixture()
	var weapon: int = game.next_id-2
	var shield: int = game.next_id-1
	game.equip_character("borin",weapon)
	game.equip_character("borin",shield)
	var body: Node3D = Stage.build_character(game.character("borin"),game.equipment_items("borin"))
	check(body.get_meta("character_id") == "borin" and mesh_count(body) > 0,"3D resident uses persistent campaign identity")
	check(item_ids(body).size() == 2 and item_ids(body).has(weapon) and item_ids(body).has(shield),"Both visible 3D layers use the real equipped item IDs")
	var hand: Node = body.find_child("WeaponGrip",true,false)
	var offhand: Node = body.find_child("OffhandGrip",true,false)
	check(hand != null and item_ids(hand).has(weapon) and offhand != null and item_ids(offhand).has(shield),"Weapon and shield are attached to separate exported hand anchors")
	var gold: int = game.gold
	game.sell(weapon)
	game.equip_character("mira",weapon)
	check(game.gold == gold and game.item_by_id(weapon).owner_id == "borin","3D presentation preserves sale and duplicate-ownership restrictions")
	game.craft(1,0,"reinforced")
	var replacement: int = game.next_id-1
	game.equip_character("borin",replacement)
	body.free()
	body = Stage.build_character(game.character("borin"),game.equipment_items("borin"))
	check(item_ids(body).has(replacement) and not item_ids(body).has(weapon) and item_ids(body).has(shield),"Replacing the real item replaces the 3D layer while retaining other slot")
	game.unequip_character("borin","offhand")
	body.free()
	body = Stage.build_character(game.character("borin"),game.equipment_items("borin"))
	check(item_ids(body) == [replacement],"Removing a slot removes its actual 3D mesh layer")
	body.free()
	check(game.save_game(TEST_SAVE),"3D campaign fixture saves to an isolated file")
	var copy = State.new()
	check(copy.load_game(TEST_SAVE),"3D campaign fixture reloads")
	body = Stage.build_character(copy.character("borin"),copy.equipment_items("borin"))
	check(item_ids(body) == [replacement],"Reload rebuilds the same visible equipment instance")
	body.free()
	copy.depart(0,-1)
	check(not copy.own_expedition().is_empty(),"Equipped resident enters an existing expedition")
	copy.unequip_character("borin","weapon")
	check(copy.character("borin").equipment.weapon == replacement,"Expedition prevents remote 3D equipment changes")
	if not copy.expeditions.is_empty(): copy.kill_member(copy.expeditions[0],"3D test")
	body = Stage.build_character(copy.character("borin"),copy.equipment_items("borin"))
	check(not body.get_meta("alive") and item_ids(body).is_empty() and not copy.character_available("borin"),"Death removes gear and availability while preserving the resident's identity")
	body.free()
	if FileAccess.file_exists(TEST_SAVE): DirAccess.remove_absolute(TEST_SAVE)

func test_interface() -> void:
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	ui.save_enabled = false
	ui.game = fixture()
	ui.message_time = 0
	for location in ["workshop","shop"]:
		ui.navigate_room(location)
		if location == "shop": ui.world_view.player.spawn(Vector3(4.6,0.12,2.4),0)
		await capture("fps_"+location)
		check(ui.world_view is SubViewport and mesh_count(ui.world_view.room) > 0,"First-person location uses real 3D geometry: " + location)
		check(ui.world_view.player is CharacterBody3D and ui.world_view.camera.projection == Camera3D.PROJECTION_PERSPECTIVE,"Walking perspective camera belongs to a physical player")
		check(not ui.world_view.interaction_points(ui.game).is_empty(),"Walking room has physical interactions")
	ui.navigate_room("workshop")
	await process_frame
	var before: Transform3D = ui.world_view.camera.global_transform
	var snapshot: String = JSON.stringify(ui.game.export_data())
	ui.world_view.player.look(Vector2(70,20))
	check(ui.world_view.camera.global_transform != before and JSON.stringify(ui.game.export_data()) == snapshot,"Mouse look changes the first-person view without advancing campaign")
	check(find_button(ui,"Торговля") == null and find_button(ui,"Изготовить") == null,"Remote overview toolbar is absent from first-person walking")
	ui.navigate_room("shop")
	check(ui.world_view.resident != null,"Trading room contains a real 3D customer")
	var person: Dictionary = ui.game.current_customer()
	check(str(ui.world_view.resident.get_meta("character_id","")) == str(person.id),"Trading room and campaign refer to the same person")
	ui.open_ledger(4)
	await capture("roster")
	ui.navigate_room("bench")
	await capture("craft_assembly")
	for i in 3: ui.bench.place_part(i,ui.bench.slot(i).get_center())
	for i in 3: ui.bench.hammer(ui.bench.hit_position(i))
	for point in ui.bench.patches.duplicate(): ui.bench.polish(point)
	await capture("craft_ready")
	check(mesh_count(ui.world_view.room) > 0 and ui.bench.model_view.rendered_parts > 0,"Crafting close-up combines a 3D workbench and an actual assembled item")
	ui.queue_free()
	await process_frame

func run() -> void:
	root.size = Vector2i(1280,720)
	test_assets()
	test_equipment()
	await test_interface()
	print("THREE D SMOKE: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
