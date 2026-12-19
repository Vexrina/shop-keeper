extends "res://scripts/shop/shop_world.gd"
## First-person shop. Rendering assets and campaign rules remain shared.
const Player = preload("res://scripts/players/player_controller.gd")
const Motion = preload("res://scripts/common/character_motion.gd")
const StoryProps = preload("res://scripts/shop/story_props.gd")
const Models = preload("res://scripts/shop/workshop_models.gd")
const HouseStage = preload("res://scripts/shop/house_stage.gd")
const Prologue = preload("res://scripts/campaign/prologue.gd")
const LABELS = {"bakery":"Купить еду", "ironworks":"Купить железо", "timberyard":"Купить древесину", "staff_bench":"Стол чар · посохи", "bench":"Оружейный верстак · мечи и топоры", "armor_bench":"Бронный верстак", "inventory":"Склад изделий", "upgrade":"Мастерство кузнеца · K", "party":"Люди и снаряжение", "shop":"В торговый зал", "workshop":"В мастерскую", "orders":"Доска заказов", "customer":"Поговорить с посетителем", "city":"Поставки и городские дела", "map":"Карта походов", "journal":"Письма и поручения", "wait":"Отдохнуть 6 часов"}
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
var room_targets: Array[Dictionary] = []
var basic_targets: Array[Dictionary] = []
var story_signature := ""
const REACH: float = 2.4
const STAFF_TABLE := Vector3(-1.85,0.9,-0.83)
const FITTING_SPOTS := {"staff":Vector3(-1.85,0,-0.83),"bellows":Vector3(-4.52,0,-2.83)}
var equipment_signature := ""
const FORGE := HouseStage.FIRE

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
		story_signature = ""
		equipment_signature = ""
		prepare_walk_room()
		if room_positions.has("workshop"):
			var saved: Dictionary = room_positions.workshop
			player.spawn(saved.position,float(saved.yaw))
			player.eye.rotation.x = float(saved.pitch)
		else: player.spawn(Vector3(-1.6,0.12,2.8),0.65)
	preload("res://scripts/npc/apprentice_actor.gd").sync(room,game)
	update_fittings(game)
	update_story(game)
	for point in room_targets:
		if point.id == "bench": point.name = LABELS.bench if game.recipe_available(0) else "Оружейный верстак · топоры"
		if point.id in ["ironworks","timberyard","bakery","city"]:
			point.name = game.Supply.closed_text() if game.Supply.until_open(game.hours) else LABELS[point.id]
	view_mode = value
	var fittings := room.get_node_or_null("StoryProps/Workshop") as Node3D
	if fittings: fittings.visible = is_walking()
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
			Motion.new().bind(resident)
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

func house_target(game) -> Dictionary:
	if game.phase != 0 or game.story.step != "house": return {}
	var index := int(game.story.prologue.setup)
	if index >= Prologue.SETUP.size(): return {}
	return {"id":Prologue.SETUP[index],"name":Prologue.TASKS[index],"position":HouseStage.POSITIONS[index]}

func face_house_target(game) -> void:
	var target := house_target(game)
	if not target.is_empty(): face_point(target.position)

func face_point(at: Vector3) -> void:
	var offset: Vector3 = at - player.camera.global_position
	player.rotation.y = atan2(-offset.x,-offset.z)
	player.eye.rotation = Vector3(clampf(atan2(offset.y,Vector2(offset.x,offset.z).length()),-Player.PITCH_LIMIT,Player.PITCH_LIMIT),0,0)

func update_story(game) -> void:
	var scene: Dictionary = game.story_scene()
	var title := str(scene.get("title",""))
	var boards := str(game.story.get("boards",""))
	var mark := str(game.story.get("mark",""))
	var legacy: bool = game.story.step == "legacy"
	var unclaimed: bool = game.story.journeys.parcel
	var target := house_target(game)
	var progress: Dictionary = game.story.get("prologue",{})
	var setup := int(progress.setup) if not target.is_empty() else Prologue.SETUP.size()
	var invest := str(progress.get("invest",""))
	var neighbors := int(progress.get("neighbors",0))
	var pupil: bool = progress.get("nim","") == "teach"
	var rain: bool = game.story.step == "rain"
	var signature := JSON.stringify([title,boards,mark,legacy,unclaimed,setup,invest,neighbors,pupil,rain])
	if signature == story_signature: return
	story_signature = signature
	for light in stage_root.get_children():
		if light is DirectionalLight3D:
			if not light.has_meta("clear_energy"): light.set_meta("clear_energy",light.light_energy)
			light.light_energy = float(light.get_meta("clear_energy")) * (0.25 if rain else 1.0)
		elif light is WorldEnvironment:
			light.environment.ambient_light_color = Color("849ab9") if rain else Color("e8e1cf")
			light.environment.background_energy_multiplier = 0.28 if rain else 1.0
	var props := room.get_node_or_null("StoryProps")
	if props:
		room.remove_child(props)
		props.queue_free()
	room_targets = room_targets.filter(func(point): return point.id != "story" and point.id not in Prologue.SETUP)
	if not target.is_empty():
		room_targets.push_front(target)
	elif not title.is_empty():
		room_targets.append({"id":"story","name":title,"position":StoryProps.NOTICE})
	basic_targets = room_targets.filter(func(point): return point.id != "armor_bench")
	room.get_node("Embers").visible = target.is_empty()
	for coal in room.find_children("Courtyard*forge*coal*","MeshInstance3D",true,false):
		coal.visible = target.is_empty()
	if legacy: return
	var yard := MeshInstance3D.new()
	yard.name = "StoryProps"
	yard.mesh = StoryProps.new().yard(boards,mark,not scene.is_empty() and target.is_empty(),unclaimed,invest)
	room.add_child(yard)
	var fittings := MeshInstance3D.new()
	fittings.name = "Workshop"
	fittings.mesh = HouseStage.new().furnish(setup,invest,neighbors,pupil)
	yard.add_child(fittings)
	if not target.is_empty(): HouseStage.new().highlight(fittings,target.position)
	if rain: HouseStage.rain(yard)
	if boards != "roof" and invest != "roof":
		var drop := MeshInstance3D.new()
		var water := StoryProps.new()
		water.oval(Vector3.ZERO,Vector3(0.021,0.051,0.021),Color("94e5ff"))
		drop.mesh = water.bake()
		yard.add_child(drop)
		var drip := drop.create_tween().set_loops()
		var fall := drip.tween_property(drop,"position",StoryProps.BUCKET+Vector3.UP*0.36,0.73)
		fall.from(StoryProps.BUCKET+Vector3.UP*2.99).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		drip.tween_interval(0.66)

func focus_bench(kind: int) -> void:
	var target: Vector3 = {2:STAFF_TABLE,3:Vector3(-6.5,0.9,-0.8)}.get(kind,Vector3(-4,0.9,-0.8))
	studio_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	studio_camera.fov = [34.0,33.0,25.0,30.0][kind]
	studio_camera.position = target + Vector3(0,2.0,0.84)
	studio_camera.look_at(target)
	studio_camera.make_current()

func focus_forge() -> void:
	studio_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	studio_camera.fov = 54
	studio_camera.position = FORGE + Vector3(0.57,0.56,2.27)
	studio_camera.look_at(FORGE + Vector3(0.95,0.04,0))
	studio_camera.make_current()

func focus_customer() -> void:
	var counter: Vector3 = VISITOR_ROUTE.back()
	studio_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	studio_camera.fov = 34.0
	studio_camera.position = counter + Vector3(0,1.77,-2.65)
	studio_camera.look_at(counter + Vector3(-0.65,1.42,0))
	studio_camera.make_current()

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
	var distance := from.distance_to(actor.position)
	for i in segment: distance += VISITOR_ROUTE[i].distance_to(VISITOR_ROUTE[i+1])
	var motion: Motion = actor.get_node("Motion")
	motion.walk(0.0 if progress == VISITOR_ROUTE.size()-1 else distance*TAU/(1.32 if entering else -1.32))
	var direction := to-from if entering else from-to
	actor.rotation.y = atan2(direction.x,direction.z)
	actor.set_meta("route_progress",progress)

func add_anchor(id: String, at: Vector3) -> void:
	var old: Node3D = room.find_child("Hotspot_"+id,true,false) as Node3D
	if old:
		old.position = at
		return
	var node := Node3D.new()
	node.name = "Hotspot_"+id
	node.position = at
	room.add_child(node)

func station_light(at: Vector3, color: Color, power: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = power
	light.omni_range = 1.65
	room.add_child(light)
	return light

func fitting_point(id: String) -> Vector3:
	return FITTING_SPOTS[id]+Vector3.UP*0.49

func update_fittings(game) -> void:
	var signature := JSON.stringify([game.workstations,game.crates,game.story.step == "house" and game.phase == 0])
	if signature == equipment_signature: return
	equipment_signature = signature
	var old := room.get_node_or_null("Fittings")
	if old:
		room.remove_child(old)
		old.queue_free()
	var fittings := Node3D.new()
	fittings.name = "Fittings"
	room.add_child(fittings)
	room_targets = room_targets.filter(func(point): return not point.id.begins_with("install_") and point.id != "staff_bench")
	for id in FITTING_SPOTS:
		var packed: bool = id in game.crates
		if not packed and not game.workstations[id]: continue
		var model := MeshInstance3D.new()
		model.name = "Crate_"+id if packed else ("RuneTable" if id == "staff" else "Bellows")
		model.position = FITTING_SPOTS[id]
		model.mesh = Models.new().build("crate" if packed else id)
		fittings.add_child(model)
		add_mesh_collisions(model)
		if packed:
			if not house_target(game).is_empty(): continue
			var part: Dictionary = game.Workshop.FITTINGS[id]
			room_targets.push_front({"id":"install_"+id,"name":"%s · установить за %d ч" % [part.name,part.hours],"position":fitting_point(id)})
			HouseStage.new().highlight(fittings,fitting_point(id)+Vector3.UP*0.11)
		elif id == "staff":
			room_targets.append({"id":"staff_bench","name":LABELS.staff_bench,"position":STAFF_TABLE+Vector3.UP*0.25})
			station_light(STAFF_TABLE+Vector3.UP*0.47,Color("3cddea"),1.15).reparent(fittings)
	basic_targets = room_targets.filter(func(point): return point.id != "armor_bench")

func forge_fire() -> void:
	var embers := Node3D.new()
	embers.name = "Embers"
	room.add_child(embers)
	embers.position = FORGE+Vector3(0,-0.13,-0.09)
	station_light(FORGE+Vector3(0,0,0.19),Color("ff7422"),1.1).reparent(embers)
	for i in 11:
		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.radial_segments = 5
		cone.rings = 1
		cone.bottom_radius = 0.078
		cone.top_radius = 0.004
		cone.height = 0.17+0.135*(1.0+sin(4.0*i))
		flame.mesh = cone
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("ffac2b") if i%2 else Color("f65a17")
		flame.material_override = material
		flame.position = Vector3((i-5)*0.075,cone.height*0.5,sin(i*1.3)*0.05)
		flame.rotation.z = cos(i*2.7)*0.3
		embers.add_child(flame)
		var pulse := flame.create_tween().set_loops()
		pulse.tween_property(flame,"scale:y",0.48,0.17+i*0.013)
		pulse.tween_property(flame,"scale:y",1.0,0.22-i*0.009)

func prepare_walk_room() -> void:
	forge_fire()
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
	room_targets.clear()
	for node in room.find_children("Hotspot_*","Node3D",true,false):
		var id := str(node.name).trim_prefix("Hotspot_")
		room_targets.append({"id":id,"name":LABELS.get(id,id),"position":node.global_position})

func add_mesh_collisions(node: Node) -> void:
	if str(node.name) in ["TabletopMap","Embers"]: return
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
	if not room or not is_walking(): return []
	return room_targets if game.workstations.armor else basic_targets

func aimed_interaction(game) -> Dictionary:
	if not walk_active or not player: return {}
	var origin: Vector3 = player.camera.global_position
	var forward: Vector3 = -player.camera.global_basis.z
	var best: Dictionary = {}
	var score: float = 0.90
	for point in interaction_points(game):
		var offset: Vector3 = point.position-origin
		var distance_sq := offset.length_squared()
		if distance_sq > REACH * REACH or distance_sq < 0.05 * 0.05: continue
		var facing: float = forward.dot(offset.normalized())
		if facing <= score: continue
		var query := PhysicsRayQueryParameters3D.create(origin,point.position,1,[player.get_rid()])
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.position.distance_to(point.position) > 0.75: continue
		if (point.id in Prologue.SETUP or point.id.begins_with("install_")) and facing > 0.985: return point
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
