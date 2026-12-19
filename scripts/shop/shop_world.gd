extends SubViewport
## A real 3D management diorama; campaign state remains outside the presentation.
const ModelStage = preload("res://scripts/common/model_stage.gd")
var location: String = ""
var stage_root: Node3D
var room: Node3D
var camera: Camera3D
var resident: Node3D
var resident_signature: String = ""
var orbit: float = 0.0
var zoom: float = 8.5

func _init() -> void:
	size = Vector2i(1280,720)
	own_world_3d = true
	transparent_bg = false
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

func _ready() -> void:
	stage_root = Node3D.new()
	add_child(stage_root)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("b8c2bd")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("e8e1cf")
	settings.ambient_light_energy = 0.65
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = settings
	stage_root.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_color = Color("fff0d5")
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	stage_root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30,130,0)
	fill.light_color = Color("b9d1ea")
	fill.light_energy = 0.45
	stage_root.add_child(fill)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	stage_root.add_child(camera)
	update_camera()

func update_camera() -> void:
	if not camera: return
	var target := Vector3(0,0.65,0)
	camera.position = target + Vector3(7.5,8,11).rotated(Vector3.UP,orbit)
	camera.size = zoom
	camera.look_at(target)

func turn(amount: float) -> void:
	orbit = clampf(orbit + amount,-0.4,0.4)
	update_camera()

func magnify(amount: float) -> void:
	zoom = clampf(zoom + amount,6.0,11.0)
	update_camera()

func show_location(value: String, game) -> void:
	if not is_inside_tree() or not stage_root: return
	if value != location:
		location = value
		if room:
			stage_root.remove_child(room)
			room.queue_free()
		var path: String = "res://assets/models3d/%s.glb" % {"bench":"workbench"}.get(value,value)
		room = ModelStage.load_model(path)
		stage_root.add_child(room)
		resident = null
		resident_signature = ""
		orbit = 0.0
		zoom = 8.5 if value != "bench" else 5.0
		update_camera()
		if value == "bench":
			camera.position = Vector3(0,5.5,4)
			camera.look_at(Vector3(0,0.6,0))
	var armor: Node3D = room.find_child("Hotspot_armor_bench",true,false) as Node3D
	if armor: armor.visible = bool(game.workstations.armor)
	if value == "shop":
		var person: Dictionary = game.current_customer()
		var gear: Array = game.equipment_items(str(person.get("id","")))
		var signature: String = JSON.stringify([person.get("id",""),gear])
		if signature != resident_signature:
			if resident:
				room.remove_child(resident)
				resident.queue_free()
			resident_signature = signature
			if not person.is_empty():
				resident = ModelStage.build_character(person,gear)
				room.add_child(resident)
				resident.position = Vector3(1.5,0,0.3)
				resident.rotation.y = -0.25

func hotspots(game) -> Array:
	if not room or not camera: return []
	var labels: Dictionary = {"bench":"Изготовить", "armor_bench":"Щиты", "inventory":"Склад", "upgrade":"Мастерская", "party":"Отряды", "shop":"Торговля", "orders":"Заказы", "customer":"Посетитель", "city":"Город", "workshop":"Мастерская", "zone0":"Степной тракт", "zone1":"Старая штольня", "zone2":"Красный перевал"}
	var result: Array = []
	for node in room.find_children("Hotspot_*","Node3D",true,false):
		var id: String = str(node.get_meta("hotspot_id",str(node.name).trim_prefix("Hotspot_").get_slice(".",0)))
		if id == "armor_bench" and not game.workstations.armor: continue
		if location == "bench": continue
		var position: Vector2 = camera.unproject_position(node.global_position + Vector3(0,0.8,0))
		var dimensions := Vector2(150,90)
		if id == "customer": dimensions = Vector2(110,170)
		result.append({"id":id,"name":labels.get(id,id),"rect":Rect2(position-dimensions/2,dimensions)})
	return result

func _process(_delta: float) -> void:
	if resident:
		resident.position.y = sin(Time.get_ticks_msec()*0.0015)*0.008
