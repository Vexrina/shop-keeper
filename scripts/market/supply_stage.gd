extends SubViewport

const Models = preload("res://scripts/common/model_stage.gd")
const Motion = preload("res://scripts/common/character_motion.gd")
const Square = preload("res://scripts/market/market_square.gd")
const FittingModels = preload("res://scripts/shop/workshop_models.gd")
const Goods = preload("res://scripts/market/market_goods.gd")
const People = preload("res://scripts/market/market_people.gd")
const Supply = preload("res://scripts/market/supply_rules.gd")
const STALLS := ["iron","wood","food","water","medicine"]
const NEIGHBORS := ["guard","traders","residents"]
const EYE := Vector3(0.55,1.94,3.43)
const PITCH := -0.193
const TABLE := 0.932

var camera := Camera3D.new()
var people := {}
var lots := {}
var rigs := {}
var cloths := {}
var necklace: MeshInstance3D
var fittings := []
var hour := 12
var closed := false
var focus := ""
var hover := ""
var elapsed := 0.0
var move: Tween
var cloth_tint := StandardMaterial3D.new()

func _init() -> void:
	size = Vector2i(1280,720)
	own_world_3d = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = UPDATE_WHEN_VISIBLE

func _ready() -> void:
	add_child(camera)
	camera.position = EYE
	camera.rotation.x = PITCH
	camera.fov = 39
	camera.make_current()
	_light()
	closed = Supply.until_open(hour) > 0
	_mesh(self,Square.new().build(closed),Vector3.ZERO)
	if closed:
		camera.position = Vector3(-2.04,1.87,4.32)
		camera.look_at(Vector3(0.92,1.46,0.12))
		set_process(false)
		return
	_person("guard","daren",Vector3(-1.51,0,-1.19),0.59,1.02,Color("284969"))
	_person("residents","teya",Vector3(1.28,0,-1.06),-0.42,0.96,Color("a95133"))
	_person("traders","vera",Vector3(-0.015,0,0.161),0.06,1.006,Color("1c655f"))
	_goods()
	_pose()

func _light() -> void:
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var daylight := smoothstep(4,8,hour)*(1.0-smoothstep(16,21,hour))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("233560").lerp(Color("bededb"),daylight)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("829de3").lerp(Color("d3def0"),daylight)
	env.ambient_light_energy = lerpf(0.21,0.33,daylight) if gl else lerpf(0.28,0.45,daylight)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 4.85
	env.fog_depth_end = 25.0
	env.fog_depth_curve = 0.94
	env.fog_density = 0.92
	env.fog_light_color = Color("293657").lerp(Color("9bb9c0"),daylight)
	camera.environment = env
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42,-127,0)
	key.light_color = Color("83b9fc").lerp(Color("ffe1af"),daylight)
	key.light_energy = lerpf(0.39,0.91,daylight) if gl else lerpf(0.62,1.64,daylight)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 15
	key.shadow_bias = 0.038
	key.shadow_normal_bias = 0.85
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-22,-30,0)
	fill.light_color = Color("c3ceff").lerp(Color("ffe2bf"),daylight)
	fill.light_energy = lerpf(0.29,0.74,daylight) if gl else lerpf(0.35,1.1,daylight)
	add_child(fill)
	_lamps(1.0-daylight,gl)

func _lamps(darkness: float, gl: bool) -> void:
	var glass := CylinderMesh.new()
	glass.top_radius = 0.084
	glass.bottom_radius = 0.084
	glass.height = 0.174
	glass.radial_segments = 6
	var pane := StandardMaterial3D.new()
	pane.albedo_color = Color("ffc06e")
	pane.emission_enabled = true
	pane.emission = Color("ffc067")
	pane.emission_energy_multiplier = darkness*1.6
	glass.material = pane
	for at in Square.LANTERNS:
		_mesh(self,glass,at).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if darkness == 0: continue
		var flame := OmniLight3D.new()
		flame.light_color = Color("ffaf5d")
		flame.light_energy = darkness*(1.15 if gl else 1.9)
		flame.omni_range = 3.25
		flame.omni_attenuation = 0.58
		flame.position = at
		add_child(flame)

func _mesh(parent: Node, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part

func _person(role: String, skin: String, at: Vector3, yaw: float, height: float, tint: Color) -> void:
	var person := Models.build_character({"id":skin},[{"kind":3,"processing":"reinforced"}] if role == "guard" else [])
	person.name = "Market_"+role
	person.scale = Vector3.ONE*height
	person.position = at
	person.rotation.y = yaw
	add_child(person)
	var body: MeshInstance3D = person.find_child("Uniform",true,false)
	if body:
		var fabric := StandardMaterial3D.new()
		fabric.albedo_color = tint
		body.material_override = fabric
	var rig := Motion.new()
	rig.bind(person)
	(rig.head as MeshInstance3D).mesh = People.new().build(role)
	people[role] = person
	rigs[role] = rig
	match role:
		"guard":
			_mesh(rig.weapon,People.new().build("pike"),Vector3.ZERO)
			rig.shield.get_child(0).position.z = 0.19
		"residents":
			_mesh(person,People.new().build("harvest"),Vector3(0,0.97,0.356))
		"traders":
			necklace = _mesh(person,People.new().build("chain"),Vector3.ZERO)

func _shadow() -> PlaneMesh:
	var texture := GradientTexture2D.new()
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5)
	texture.fill_to = Vector2(1.0,0.5)
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color("180c0aee"),Color("180c0a00")])
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_texture = texture
	var shadow := PlaneMesh.new()
	shadow.size = Vector2(0.55,0.65)
	shadow.material = shade
	return shadow

func _goods() -> void:
	cloth_tint.vertex_color_use_as_albedo = true
	cloth_tint.vertex_color_is_srgb = true
	cloth_tint.emission_enabled = true
	cloth_tint.emission = Color("d68020")
	cloth_tint.emission_energy_multiplier = 0.26
	var shadow := _shadow()
	if not fittings.is_empty():
		for i in fittings.size():
			var id: String = fittings[i]
			var lot := Node3D.new()
			lot.name = "Lot_"+id
			lot.position = Vector3(0.06+(i-0.5)*0.92,TABLE+0.006,0.969)
			add_child(lot)
			var model := _mesh(lot,FittingModels.new().build(id),Vector3.ZERO)
			model.scale = Vector3.ONE*0.49
			model.rotation.y = -0.32 if i else 0.21
			_mesh(lot,shadow,Vector3.UP*0.001).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lots[id] = lot
		return
	for i in STALLS.size():
		var id: String = STALLS[i]
		var x := (i-2)*0.433+0.08
		cloths[id] = _mesh(self,Goods.new().build("cloth"),Vector3(x,TABLE,1.013))
		var lot := _mesh(self,Goods.new().build(id),Vector3(x,TABLE+0.005,0.969))
		_mesh(self,shadow,lot.position+Vector3.UP*0.001).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lot.name = "Lot_"+id
		lot.rotation.y = [0.24,0.12,0.0,-0.18,-0.11][i]
		lots[id] = lot

func target(id: String) -> Rect2:
	if id in people:
		var actor: Node3D = people[id]
		var head := camera.unproject_position(actor.to_global(Vector3(0,1.93,0)))
		return Rect2(roundf(head.x)-110,roundf(head.y)-42,220,425-roundf(head.y))
	var middle := camera.unproject_position(lots[id].position)
	if id in fittings: return Rect2(roundf(middle.x)-151,330,302,274)
	return Rect2(roundf(middle.x)-83,397,166,255)

func choose(id: String) -> void:
	var close := id in people
	var goal := Transform3D(Basis(Vector3.RIGHT,PITCH),EYE)
	if close:
		var actor: Node3D = people[id]
		var offset: Vector3 = {"guard":Vector3(1.1,1.68,1.84),"traders":Vector3(-0.55,1.77,1.96),"residents":Vector3(-0.51,1.61,1.92)}[id]
		var spin := Basis(Vector3.UP,atan2(offset.x,offset.z)-0.185)*Basis(Vector3.RIGHT,-0.144)
		goal = Transform3D(spin,actor.position+offset)
	if move: move.kill()
	if not focus.is_empty() and (close or focus in people) and focus != id:
		move = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		move.tween_property(camera,"transform",goal,0.32 if close else 0.24)
	else:
		camera.transform = goal
	focus = id
	hover = ""
	for key_name in cloths:
		cloths[key_name].material_override = cloth_tint if id == key_name else null

func _process(delta: float) -> void:
	elapsed += delta
	_pose(1.0-exp(-delta*8))
	for id in lots:
		var lot: Node3D = lots[id]
		var expand := 1.065 if id == focus or id == hover else 1.0
		lot.scale = lot.scale.lerp(Vector3.ONE*expand,1.0-exp(-delta*14.0))

func _pose(weight := 1.0) -> void:
	var active := hover if hover != "" else focus
	for i in NEIGHBORS.size():
		var id: String = NEIGHBORS[i]
		var actor: Node3D = people[id]
		var rig: Motion = rigs[id]
		var t := elapsed+2.2*i
		var breath := sin(t*2.35)
		var aim := actor.to_local(camera.position)
		var nod := -0.05
		if id == "traders" and active in lots:
			aim = actor.to_local(lots[active].position)
			nod = 0.16
		var before := rig.head.rotation
		rig.lean(Vector3(0.011*breath+(0.055 if id == "traders" else 0.0),0,0))
		match id:
			"guard":
				rig.arm(Motion.RIGHT_ELBOW,0.28,1.1,0.23,0)
				rig.arm(Motion.LEFT_ELBOW,0.23,0.73,0.53,0)
			"residents":
				rig.arm(Motion.RIGHT_ELBOW,0.68,0.77,0.63,0)
				rig.arm(Motion.LEFT_ELBOW,0.68,0.77,0.63,0)
			"traders":
				necklace.transform = rig.head.transform.translated_local(Vector3.DOWN*1.44)
				rig.arm(Motion.RIGHT_ELBOW,0.44,0.24,0.19,0)
				rig.arm(Motion.LEFT_ELBOW,0.36,0.36,0.32,0)
		var facing := clampf(atan2(aim.x,aim.z)*0.6,-0.44,0.44)
		rig.head.rotation = Vector3(lerp_angle(before.x,nod+0.026*breath,weight),
			lerp_angle(before.y,facing+0.049*sin(t*1.12),weight),0.018*cos(t*1.42))
