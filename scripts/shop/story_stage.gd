extends SubViewport

const Models = preload("res://scripts/common/model_stage.gd")
const Motion = preload("res://scripts/common/character_motion.gd")
const Props = preload("res://scripts/shop/story_props.gd")
const Neighbor = preload("res://scripts/shop/neighbor_props.gd")
const Square = preload("res://scripts/market/market_square.gd")
const CLOTHES := {
	"Перевозчица":Color("266876"),"Эльфийка":Color("568248"),"Заказчица":Color("983e38"),
	"Спасённый":Color("816035"),"Рудокоп":Color("645251"),"Красильщица":Color("702b64"),
	"Конюх":Color("6d7851"),"Плотник":Color("ae6343"),"Резчик клейм":Color("346466"),
	"Хозяин двора":Color("64394a")
}

var camera := Camera3D.new()
var tray := MeshInstance3D.new()
var stone: MeshInstance3D
var workpiece: MeshInstance3D
var samples := {}
var rig: Motion
var elapsed := 0.0

func _init() -> void:
	size = Vector2i(1280,720)
	own_world_3d = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = UPDATE_WHEN_VISIBLE

func setup(scene: Dictionary, mark: String) -> void:
	var kind := str(scene.object)
	if kind == "clue":
		var square := MeshInstance3D.new()
		square.mesh = Square.new().build()
		square.position.z = 0.6
		add_child(square)
	else:
		add_child(Models.load_model("res://assets/models3d/shop.glb"))
	add_child(camera)
	camera.position = Vector3(0,2,3.8)
	camera.rotation.x = -0.285
	camera.fov = 32
	camera.make_current()
	_light()
	if scene.person != "":
		_visitor(scene.person,scene.speaker)
	tray.position = Vector3(-0.365,1.27,1.67)
	tray.rotation.x = -0.72
	tray.mesh = Props.new().tray(kind,mark)
	add_child(tray)
	match kind:
		"horseshoe","sickle":
			workpiece = MeshInstance3D.new()
			tray.add_child(workpiece)
			work(kind,0)
		"fake":
			var replica := Neighbor.new()
			replica.blade(0,mark,true)
			var knife := MeshInstance3D.new()
			knife.mesh = replica.bake()
			tray.add_child(knife)
		"clue":
			camera.environment.background_mode = Environment.BG_COLOR
			camera.environment.background_color = Color("99ccdc")
			var answer := Neighbor.MARKS.find(mark)
			for i in 3:
				var sample := MeshInstance3D.new()
				var id := "clue" if i == answer else ("original" if i == (answer+1)%3 else "other")
				var pattern: String = Neighbor.MARKS[i] if id == "other" else mark
				sample.mesh = Neighbor.new().impression(pattern,id != "original")
				sample.position.x = (i-1)*0.36
				tray.add_child(sample)
				samples[id] = sample
			highlight("")
		"knife":
			stone = MeshInstance3D.new()
			stone.mesh = Props.new().stone()
			tray.add_child(stone)
			sharpen(0)
		"brand","forgery":
			for i in scene.choices.size():
				var id := str(scene.choices[i].id)
				var sample := MeshInstance3D.new()
				if kind == "brand":
					sample.mesh = Props.new().die(id)
					sample.position.x = (i-1)*0.36
				else:
					var knife := Props.new()
					knife.blade(0,mark,id == "lower")
					sample.mesh = knife.bake()
					sample.position.y = 0.098 if id == "upper" else -0.098
				tray.add_child(sample)
				samples[id] = sample
			highlight("")
		"sword","axe","staff","shield":
			var item := Models.build_item(scene.get("item",{"type_id":kind}))
			if kind != "shield": item.rotation.z = -PI/2
			var bounds := item.transform * Models.model_bounds(item)
			item.scale = Vector3.ONE*minf(1.03/bounds.size.x,0.37/bounds.size.y)
			item.position = -(bounds.get_center()*item.scale)
			item.position.z = -bounds.position.z*item.scale.z+0.002
			tray.add_child(item)

func work(kind: String, progress: int) -> void:
	workpiece.mesh = Neighbor.new().shoe(progress) if kind == "horseshoe" else Neighbor.new().sickle(progress)

func job_position(kind: String, progress: int) -> Vector2:
	if kind == "clue": return camera.unproject_position(samples.clue.global_position)
	var at: Vector3 = Neighbor.NAILS[progress] if kind == "horseshoe" else Neighbor.SICKLE[progress]
	return camera.unproject_position(tray.to_global(at))

func _light() -> void:
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("efe7db")
	env.ambient_light_energy = 0.41 if gl else 0.53
	camera.environment = env
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30,32,0)
	key.light_color = Color("ffe1b8")
	key.light_energy = 0.8 if gl else 1.4
	add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.6,2.4,-0.4)
	rim.light_color = Color("ffa55f")
	rim.omni_range = 4
	rim.light_energy = 2 if gl else 4
	add_child(rim)

func _visitor(person: String, speaker: String) -> void:
	var actor := Models.build_character({"id":person})
	actor.position = Vector3(-0.77,0,0.77)
	actor.rotation.y = 0.24
	add_child(actor)
	rig = Motion.new()
	rig.bind(actor)
	var body := actor.find_child("Uniform",true,false) as MeshInstance3D
	if body and CLOTHES.has(speaker):
		var fabric := StandardMaterial3D.new()
		fabric.albedo_color = CLOTHES[speaker]
		body.material_override = fabric

func _process(delta: float) -> void:
	if not rig or not rig.head: return
	elapsed += delta
	var breath := sin(elapsed*2.15)
	rig.lean(Vector3(0.026+breath*0.009,0,0))
	rig.arm(Motion.RIGHT_ELBOW,0.48,1.09+0.05*breath,0.19,0)
	rig.arm(Motion.LEFT_ELBOW,0.35,0.77,0.22,0)

func sharpen(progress: float) -> void:
	stone.position = Props.EDGE_START.lerp(Props.EDGE_END,progress)+Vector3.BACK*0.035

func edge_position(progress: float) -> Vector2:
	return camera.unproject_position(tray.to_global(Props.EDGE_START.lerp(Props.EDGE_END,progress)))

func sample_at(point: Vector2) -> String:
	var ray := camera.project_ray_normal(point)
	for id in samples:
		var sample: MeshInstance3D = samples[id]
		var start := sample.to_local(camera.global_position)
		var end := sample.to_local(camera.global_position+ray*4)
		if sample.get_aabb().intersects_segment(start,end) != null: return id
	return ""

func highlight(id: String) -> void:
	for key in samples:
		samples[key].position.z = 0.05 if key == id else 0.027
