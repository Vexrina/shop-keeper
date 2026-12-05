extends "res://scripts/shop_world.gd"
## First-person shop. Rendering assets and campaign rules remain shared.
const Player = preload("res://scripts/player_controller.gd")
const LABELS = {"bakery":"Купить еду", "ironworks":"Купить железо", "timberyard":"Купить древесину", "bench":"Рабочий верстак", "armor_bench":"Бронный верстак", "inventory":"Склад изделий", "upgrade":"Печь и улучшение мастерской", "party":"Люди и снаряжение", "shop":"В торговый зал", "workshop":"В мастерскую", "orders":"Доска заказов", "customer":"Поговорить с посетителем", "city":"Поставки и городские дела", "map":"Карта походов", "journal":"Письма и поручения", "wait":"Отдохнуть 6 часов"}
var player: CharacterBody3D
var studio_camera: Camera3D
var room_positions: Dictionary = {}
var walk_active: bool = false
var view_mode: String = "workshop"
# Enter through the street door and stop at the public face of the counter.
const VISITOR_ROUTE = [Vector3(6.5,-0.165,7.7), Vector3(6.5,0,4.95), Vector3(6.5,0,2.3), Vector3(4.6,0,2.3), Vector3(4.6,0,1.22)]
signal customer_arrived
var arrival: Tween
var resident_id := ""
const REACH: float = 2.4

func _ready() -> void:
	super._ready()
	for node in stage_root.get_children():
		if node is WorldEnvironment:
			var sky := Sky.new()
			var sky_material := ProceduralSkyMaterial.new()
			sky_material.sky_top_color = Color("67a1c9")
			sky_material.sky_horizon_color = Color("d0ddd7")
			sky_material.ground_bottom_color = Color("728269")
			sky.sky_material = sky_material
			node.environment.sky = sky
			node.environment.background_mode = Environment.BG_SKY
	studio_camera = camera
	player = Player.new()
	stage_root.add_child(player)
	camera = player.camera

func update_camera() -> void:
	pass # The player's head owns the walking camera, not an orbital view.

func is_walking() -> bool:
	return view_mode not in ["bench","map"]

func set_active(value: bool) -> void:
	walk_active = value and is_walking()
	if player: player.set_active(walk_active)

func show_location(value: String, game) -> void:
	if not player: return
	if not is_instance_valid(room) or location == "":
		if is_instance_valid(room):
			stage_root.remove_child(room)
			room.queue_free()
		room = ModelStage.load_model("res://assets/models3d/lavka.glb")
		stage_root.add_child(room)
		location = "workshop" # One persistent courtyard/shop world; aliases are UI compatibility only.
		resident = null
		resident_signature = ""
		prepare_walk_room()
		if room_positions.has("workshop"):
			var saved: Dictionary = room_positions.workshop
			player.spawn(saved.position,float(saved.yaw))
			player.eye.rotation.x = float(saved.pitch)
		else: player.spawn(Vector3(-1.6,0.12,2.8),0.65)
	preload("res://scripts/apprentice_actor.gd").sync(room,game)
	view_mode = value
	if is_walking():
		camera = player.camera
	else:
		camera = studio_camera
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = 70
		var target := Vector3(-4,0.9,-0.8) if value == "bench" else Vector3(3,1.05,3.7)
		camera.position = target + Vector3(0,1.9,1.25)
		camera.look_at(target)
	camera.current = true
	set_active(walk_active)
	var person: Dictionary = game.current_customer()
	var gear: Array = game.equipment_items(str(person.get("id","")))
	var signature: String = JSON.stringify([person.get("id",""),gear])
	if signature != resident_signature:
		var next_id := str(person.get("id",""))
		var start := float(VISITOR_ROUTE.size()-1) if resident_signature.is_empty() else 0.0
		var delay := 0.0
		if is_instance_valid(resident):
			var progress := float(resident.get_meta("route_progress"))
			if arrival: arrival.kill()
			if next_id == resident_id:
				start = progress
				resident.queue_free()
			else:
				var departure := resident.create_tween()
				move_visitor(departure,resident,progress,0.0)
				departure.tween_callback(resident.queue_free)
				delay = 1.0
		resident = null
		resident_id = next_id
		resident_signature = signature
		if not person.is_empty():
			resident = ModelStage.build_character(person,gear)
			room.add_child(resident)
			set_route_position(start,resident,true)
			arrival = resident.create_tween()
			if delay > 0: arrival.tween_interval(delay)
			move_visitor(arrival,resident,start,float(VISITOR_ROUTE.size()-1))
			arrival.tween_callback(func():
				resident.rotation.y = PI
				customer_arrived.emit())
	if is_instance_valid(resident) and not resident.has_node("ResidentCollision"):
		var body := StaticBody3D.new()
		body.name = "ResidentCollision"
		var collision := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.28
		shape.height = 1.8
		collision.shape = shape
		collision.position.y = 0.9
		body.add_child(collision)
		resident.add_child(body)

func move_visitor(tween: Tween, actor: Node3D, start: float, finish: float) -> void:
	var progress := start
	var entering := finish > start
	while not is_equal_approx(progress,finish):
		var next := minf(floorf(progress)+1,finish) if entering else maxf(ceilf(progress)-1,finish)
		var segment := floori(minf(progress,next))
		var distance: float = VISITOR_ROUTE[segment].distance_to(VISITOR_ROUTE[segment+1]) * absf(next-progress)
		tween.tween_method(set_route_position.bind(actor,entering),progress,next,distance/2.0)
		progress = next

func set_route_position(progress: float, actor: Node3D, entering: bool) -> void:
	var segment := mini(floori(progress),VISITOR_ROUTE.size()-2)
	var from: Vector3 = VISITOR_ROUTE[segment]
	var to: Vector3 = VISITOR_ROUTE[segment+1]
	actor.position = from.lerp(to,progress-segment)
	var direction := to-from if entering else from-to
	actor.rotation.y = atan2(direction.x,direction.z)
	actor.set_meta("route_progress",progress)

func add_box(label: String, at: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	node.material_override = material
	node.position = at
	room.add_child(node)
	return node

func add_anchor(id: String, at: Vector3) -> void:
	var old: Node3D = room.find_child("Hotspot_"+id,true,false) as Node3D
	if old:
		old.position = at
		return
	var node := Node3D.new()
	node.name = "Hotspot_"+id
	node.position = at
	room.add_child(node)

func prepare_walk_room() -> void:
	add_anchor("customer",VISITOR_ROUTE.back() + Vector3.UP*1.45)
	# One imported level contains the yard, grounded doorway and indoor sales area.
	for at in [Vector3(-4,2.7,-1),Vector3(3,2.7,1),Vector3(6.7,2.7,-2)]:
		var light := OmniLight3D.new()
		light.position = at
		light.light_color = Color("ffe5bd")
		light.light_energy = 1.0
		light.omni_range = 7
		room.add_child(light)
	var model: Node3D = ModelStage.load_model("res://assets/models3d/map.glb")
	model.name = "TabletopMap"
	model.position = Vector3(3,0.96,3.7)
	model.scale = Vector3.ONE*0.13
	for marker in model.find_children("Hotspot_*","Node3D",true,false): marker.free()
	room.add_child(model)
	for shop in ["ironworks","timberyard","bakery"]:
		var house := ModelStage.load_model("res://assets/models3d/%s.glb" % shop)
		house.position = Vector3({"ironworks":3,"timberyard":10,"bakery":-4}[shop],-0.18,14)
		room.add_child(house)
	add_mesh_collisions(room)

func add_mesh_collisions(node: Node) -> void:
	if str(node.name) == "TabletopMap": return
	if node is MeshInstance3D and node.mesh:
		var body := StaticBody3D.new()
		body.name = "SolidGeometry"
		var collision := CollisionShape3D.new()
		collision.shape = node.mesh.create_trimesh_shape()
		body.add_child(collision)
		node.add_child(body)
	for child in node.get_children():
		if not child is StaticBody3D: add_mesh_collisions(child)

func interaction_points(game) -> Array:
	var result: Array = []
	if not room or not is_walking(): return result
	for node in room.find_children("Hotspot_*","Node3D",true,false):
		var id: String = str(node.name).trim_prefix("Hotspot_")
		if id == "armor_bench" and not game.workstations.armor: continue
		result.append({"id":id,"name":LABELS.get(id,id),"position":node.global_position})
	return result

func aimed_interaction(game) -> Dictionary:
	if not walk_active or not player: return {}
	var origin: Vector3 = player.camera.global_position
	var forward: Vector3 = -player.camera.global_basis.z
	var best: Dictionary = {}
	var score: float = 0.90
	for point in interaction_points(game):
		var offset: Vector3 = point.position-origin
		if offset.length() > REACH or offset.length() < 0.05: continue
		var facing: float = forward.dot(offset.normalized())
		if facing <= score: continue
		var query := PhysicsRayQueryParameters3D.create(origin,point.position,1,[player.get_rid()])
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.position.distance_to(point.position) > 0.75: continue
		best = point
		score = facing
	return best

func export_pose_state(current_room: String, previous_room: String) -> Dictionary:
	if is_instance_valid(room):
		room_positions["workshop"] = {"position":player.position,"yaw":player.rotation.y,"pitch":player.eye.rotation.x}
	var poses: Dictionary = {}
	if room_positions.has("workshop"):
		var value: Dictionary = room_positions.workshop
		var at: Vector3 = value.position
		poses.workshop = {"position":[at.x,at.y,at.z],"yaw":value.yaw,"pitch":value.pitch}
	return {"layout":"courtyard_v1","room":"bench" if current_room == "bench" else "workshop","return_location":"workshop","poses":poses}

func restore_pose_state(data: Dictionary) -> void:
	room_positions.clear()
	if str(data.get("layout","")) != "courtyard_v1":
		# Previous layouts had isolated rooms. Migrate only the pose to a safe spot.
		var indoors: bool = str(data.get("room","workshop")) == "shop"
		var at := Vector3(2,0.12,2.4) if indoors else Vector3(-1.6,0.12,2.8)
		if str(data.get("room","")) == "bench": at = Vector3(-4,0.12,0.8)
		room_positions.workshop = {"position":at,"yaw":0.65,"pitch":0.0}
	else:
		var value: Dictionary = data.get("poses",{}).get("workshop",{})
		var at: Array = value.get("position",[])
		if at.size() == 3:
			room_positions.workshop = {"position":Vector3(clampf(float(at[0]),-29.5,29.5),clampf(float(at[1]),-0.18,0.3),clampf(float(at[2]),-29.5,29.5)),"yaw":float(value.get("yaw",0)),"pitch":clampf(float(value.get("pitch",0)),-1.39,1.39)}
	if is_instance_valid(room) and room_positions.has("workshop"):
		var saved: Dictionary = room_positions.workshop
		player.spawn(saved.position,float(saved.yaw))
		player.eye.rotation.x = float(saved.pitch)
