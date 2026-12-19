extends SceneTree

const Visit = preload("res://scripts/crossing/crossing_visit.gd")
const World = preload("res://scripts/shop/walking_world.gd")
const State = preload("res://scripts/campaign/campaign_state.gd")
const Contract = preload("res://scripts/crossing/crossing_contract.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const VIEW := Rect2(14,32,678,652)

var world := World.new()
var checks := 0
var failures := 0
var initial_camera: Transform3D

func _init() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func workshop():
	var game = State.new()
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.phase = 1
	game.level = 3
	game.wood = 40
	game.iron = 40
	return game

func issue(game, processing: String, quality: int) -> void:
	var id: int = game.next_id
	game.craft(3,quality,processing)
	Contract.deliver_first(game,id)
	check(game.crossing.contract.first_shield == {"id":id,"quality":quality,"processing":processing},"Actual first order")

func return_to_counter(game, rescued: Array) -> void:
	game.crossing.contract.stage = "away"
	var result := {"result_id":"trip/7/1","departed":not rescued.is_empty(),"rescued":rescued,"tools":false}
	game.applied_results.append(result.result_id)
	game.crossing.contract.mission = {"id":7,"roster":["borin"]}
	game.expeditions.append({"purpose":game.Recon.RESCUE,"id":7,"roster_ids":["borin"],"returning":true,"return_left":0,"finished":false,"rescue_result":result})
	Contract.apply_return(game,result)
	game.expeditions.pop_back()
	check(game.crossing.contract.stage == "returned","Actual report")

func capture(visit: Visit, label: String) -> void:
	if label == "" or DisplayServer.get_name() == "headless": return
	RenderingServer.force_draw(false)
	var rendering := RenderingServer.get_current_rendering_method()
	var path := ProjectSettings.globalize_path("user://crossing_visit_%s_%s.png" % [rendering,label])
	var image := world.get_texture().get_image()
	check(image.get_size() == Vector2i(1280,720) and image.save_png(path) == OK,"Captured " + label)
	for face in visit.faces:
		var center := Vector2i(visit.camera.unproject_position(face.to_global(Vector3(0,0,0.14))))
		var clipped := 0
		for x in range(-40,40,4):
			for y in range(-40,40,4):
				var color := image.get_pixel(center.x+x,center.y+y)
				if color.r > 0.99 and color.g > 0.96: clipped += 1
		check(clipped < 80,"Face highlights clipped " + label)
	print("Capture ",path)

func in_frame(visit: Visit, node: Node3D, at: Vector3) -> void:
	var point := visit.camera.unproject_position(node.to_global(at))
	check(VIEW.has_point(point),"%s outside left side: %s" % [node.name,point])

func inspect_shield(visit: Visit, first: Dictionary, dented: bool) -> void:
	var shield := visit.stage.find_child("Item_*",true,false) as Node3D
	check(shield != null,"Shield present")
	if not shield: return
	check(shield.get_meta("item_id") == first.id and shield.get_meta("processing") == first.processing,"First shield ID and processing")
	check(shield.get_meta("quality") == first.quality and shield.find_children("QualityMark*","MeshInstance3D",true,false).size() == first.quality,"Original quality marks")
	check(shield.get_meta("model_path").ends_with("shield_reinforced.glb") == (first.processing == "reinforced"),"Correct local mesh")
	check(shield.get_meta("visual_variant") == first.processing and shield.has_node("LightShieldBand") == (first.processing == "light"),"Same shield markings as the shop")
	var damage := shield.get_node_or_null("DentedBrace") as MeshInstance3D
	check((damage != null) == dented,"Dent belongs only to reinforced full rescue")
	if first.processing == "reinforced":
		var braces := shield.find_children("Rim*face*brace*","MeshInstance3D",true,false)
		check(braces.size() == 2,"Both braces remain independent")
		for brace in braces:
			check(brace.visible == (not dented or brace.position.y < 0),"Dent replaces only the upper brace")
	if damage:
		check(damage.mesh.get_aabb().size.z > 0.03 and damage.mesh.get_aabb().size.x > 0.40,"Physical depth of dented reinforcement")
		in_frame(visit,damage,damage.mesh.get_aabb().get_center())
	for corner in [Vector3(-0.26,0.32,0.05),Vector3(0.26,0.32,0.05),Vector3(0,-0.4,0.05)]:
		in_frame(visit,shield,corner)
	for i in 2:
		var side := -1 if i == 0 else 1
		var eye := visit.camera.unproject_position(visit.faces[i].to_global(Vector3(-side*0.10,0.02,0.135)))
		var rim := visit.camera.unproject_position(shield.to_global(Vector3(side*0.284,0.32,0.055)))
		check((eye.x-rim.x)*side > 8,"Shield clears both faces")

func encounter(game, label: String, gold := 0, son := false, dent := false) -> void:
	var before: Dictionary = game.export_data()
	var room_count := world.room.get_child_count()
	var original := world.get_camera_3d()
	var camera_pose := original.global_transform
	var lights := world.stage_root.find_children("*","Light3D",true,false)
	var energies := lights.map(func(light): return light.light_energy)
	var ambient := world.find_world_3d().environment.ambient_light_energy
	var pose := world.player.global_transform
	var eyes: Transform3D = world.player.eye.transform
	var resident := world.resident
	var visible := resident.visible
	var visit := Visit.new()
	root.add_child(visit)
	visit.present(world,game)
	if label == "offer":
		initial_camera = visit.camera.global_transform
		visit.present(world,game)
		check(world.room.get_child_count() == room_count + 1 and visit.camera.global_transform == initial_camera,"Repeat present replaces previous scene")
	if label == "waiting": check(visit.camera.global_transform == initial_camera,"View independent of player and studio camera")
	check(visit.stage.get_parent() == world.room and world.get_camera_3d() == visit.camera,"Visit lives at real counter")
	check(visit.stage.find_children("*","CollisionObject3D",true,false).is_empty(),"No extra physics bodies")
	check(visit.stage.has_node("Ferrywoman") and visit.stage.has_node("Son") == son,"Correct visitors " + label)
	for face in visit.faces:
		for corner in [Vector3(-0.17,0.22,0.10),Vector3(0.17,-0.18,0.10)]:
			in_frame(visit,face,corner)
	var payment := visit.stage.get_node_or_null("Payment") as Node3D
	check((payment != null) == (gold != 0),"Money presence " + label)
	if payment:
		check(payment.get_meta("gold") == gold and is_equal_approx(payment.global_position.y,1.06),"Expected payment on the counter")
		check(payment.get_child_count() == (8 if gold == Contract.FIRST_PRICE else (3 if label == "waiting" else 2)),"Fewer piles for the deposit")
		for pile in payment.get_children(): in_frame(visit,pile,Vector3.ZERO)
	if son: inspect_shield(visit,game.crossing.contract.first_shield,dent)
	else: check(visit.stage.find_child("Item_*",true,false) == null,"No shield without son")
	if not visit.counting.is_empty():
		visit._process(0.7)
		check(visit.counting.coin.position != visit.counting.start,"Moving a coin")
	for i in 4: await process_frame
	check(not resident.visible and world.resident == resident,"Regular customer hidden in place")
	capture(visit,label)
	root.remove_child(visit)
	visit.queue_free()
	check(world.room.get_child_count() == room_count and world.get_camera_3d() == original,"Camera and room restored on removal")
	check(world.resident == resident and resident.visible == visible,"Previous visibility restored")
	check(lights.map(func(light): return light.light_energy) == energies and world.find_world_3d().environment.ambient_light_energy == ambient,"Lighting restored")
	await process_frame
	check(original.global_transform == camera_pose and world.player.global_transform == pose and world.player.eye.transform == eyes,"No movement " + label)
	check(game.export_data() == before,"No changes to time, customers, inventory or campaign " + label)

func run() -> void:
	root.size = Vector2i(1280,720)
	var game = workshop()
	root.add_child(world)
	world.show_location("workshop",game)
	world.set_active(false)
	await process_frame
	await encounter(game,"offer",Contract.FIRST_PRICE)
	issue(game,"reinforced",2)
	world.player.spawn(Vector3(-3.2,0.10,-2.8),1.2)
	world.show_location("map",game)
	world.resident.hide()
	await encounter(game,"waiting",Contract.DEPOSIT)
	world.resident.show()
	Contract.second_visit(game)
	world.show_location("shop",game)
	await encounter(game,"ready",Contract.DEPOSIT)
	game.craft(3,0,"light")
	Contract.deliver_second(game,game.next_id-1)
	check(game.crossing.contract.second_shield.processing == "light","Distinct second shield")
	await encounter(game,"")
	game.crossing.contract.stage = "away"
	await encounter(game,"")
	return_to_counter(game,Crossing.TRAVELLERS)
	await encounter(game,"full",0,true,true)
	await encounter(game,"",0,true,true)
	return_to_counter(game,["son"])
	await encounter(game,"partial",0,true)
	return_to_counter(game,["passenger_a","passenger_b"])
	await encounter(game,"without_son")
	return_to_counter(game,[])
	await encounter(game,"")
	for processing in ["standard","light"]:
		game = workshop()
		issue(game,processing,1)
		Contract.second_visit(game)
		return_to_counter(game,Crossing.TRAVELLERS)
		await encounter(game,processing,0,true)
	world.queue_free()
	for i in 3: await process_frame
	print("CROSSING VISIT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
