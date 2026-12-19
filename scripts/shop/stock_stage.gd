extends SubViewport

const Models = preload("res://scripts/common/model_stage.gd")
const ANGLE := 0.19
const PAGE := 8
const WOOD := Color("68391f")
const EDGE := Color("93582f")
const DARK := Color("39211a")
const BRASS := Color("e4b466")
const CLOTH := Color("22544b")

var scene := Node3D.new()
var turntable: Node3D
var featured: Node3D
var customer: Node3D
var shelf_models := {}
var highlight: MeshInstance3D
var materials := {}

func _init() -> void:
	size = Vector2i(1280,720)
	own_world_3d = true
	transparent_bg = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = UPDATE_ONCE

func _ready() -> void:
	add_child(scene)
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.2
	camera.position = Vector3(0,sin(ANGLE),cos(ANGLE)) * 20
	camera.rotation.x = -ANGLE
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.TRANSPARENT
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("d5ddec")
	camera.environment.ambient_light_energy = 0.41 if gl else 0.68
	add_child(camera)
	camera.make_current()
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-37,-34,0)
	key.light_energy = 0.9 if gl else 1.55
	key.light_color = Color("ffe6bc")
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 28
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18,112,0)
	rim.light_color = Color("b0d8f6")
	rim.light_energy = 0.72 if gl else 1.25
	add_child(rim)

static func slot(index: int) -> Rect2:
	return Rect2(64 + index % 4 * 154,116 + index / 4 * 233,150,219)

func _point(x: float, y: float, depth: float) -> Vector3:
	return Vector3(x - 640,(360 - y + depth * sin(ANGLE)) / cos(ANGLE),depth) * 0.01

func _part(mesh: Mesh, x: float, y: float, depth: float, color: Color) -> MeshInstance3D:
	if not materials.has(color):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = color
		surface.roughness = 0.48 if color == BRASS else 0.87
		surface.metallic = 0.3 if color == BRASS else 0.0
		materials[color] = surface
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = materials[color]
	part.position = _point(x,y,depth)
	scene.add_child(part)
	return part

func _box(x: float, y: float, depth: float, width: float, height: float, length: float, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width,height / cos(ANGLE),length) * 0.01
	return _part(mesh,x,y,depth,color)

func _disc(x: float, y: float, depth: float, radius: float, height: float, color: Color, upright := false) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.01
	mesh.bottom_radius = radius * 0.01
	mesh.height = height * 0.01
	mesh.radial_segments = 24
	var part := _part(mesh,x,y,depth,color)
	if upright: part.rotation.x = PI * 0.5

func _frame(center: float, top: float, bottom: float, width: float) -> void:
	var height := bottom - top
	var mid := top + height * 0.5
	var side := width * 0.5
	_box(center,mid,-60,width,height,10,DARK)
	for i in 10:
		var x := center - side + (i + 0.5) * width / 10
		_box(x,mid,-51,width / 10 - 2,height,10,WOOD.darkened((i * 3 % 5) * 0.055))
	for x in [center - side,center + side]:
		_box(x,mid,-20,22,height,70,WOOD)
		_box(x,mid,16,6,height,4,EDGE)
		for y in [top + 18,bottom - 18]:
			_box(x,y,17,26,28,5,DARK)
			_disc(x,y,22,6,6,BRASS,true)
	for y in [top,bottom]:
		_box(center,y,-18,width + 46,18,85,EDGE)
		_box(center,y,26,width + 42,11,4,WOOD)
		_box(center,y,30,width + 36,3,6,BRASS)

func _plinth(x: float, y: float, radius: float) -> void:
	_disc(x,y,0,radius,15,WOOD)
	_disc(x,y - 6,0,radius + 1,4,BRASS)
	_disc(x,y - 10,0,radius - 5,6,DARK)
	_disc(x,y - 14,0,radius - 12,5,CLOTH)

func _place(model: Node3D, parent: Node3D, height: float, width: float) -> void:
	var bounds := Models.model_bounds(model)
	var factor := minf(height / bounds.size.y,width / maxf(bounds.size.x,bounds.size.z)) * 0.01
	model.scale = Vector3.ONE * factor
	model.position = -bounds.get_center() * factor
	parent.add_child(model)

func _reset() -> void:
	for child in scene.get_children(): child.free()
	shelf_models.clear()
	turntable = Node3D.new()
	scene.add_child(turntable)
	highlight = null
	customer = null
	featured = null
	render_target_update_mode = UPDATE_ONCE

func stock(items: Array) -> void:
	_reset()
	_frame(370,100,575,652)
	for y in [318,551]:
		_box(370,y,-15,634,16,86,EDGE)
		_box(370,y + 1,29,632,27,5,DARK)
		for x in [62,216,370,524,678]: _disc(x,y + 1,34,3,4,BRASS,true)
	for index in PAGE:
		var area := slot(index)
		var x := area.get_center().x
		var y := area.position.y
		_box(x,y + 94,-42,132,178,5,Color("422b22"))
		_box(x,y + 94,-37,126,172,5,Color("18332e"))
		for dx in [-42,42]:
			_disc(x + dx,y + 37,-26,4,18,BRASS,true)
		if index >= items.size(): continue
		var item: Dictionary = items[index]
		var mount := Node3D.new()
		mount.position = _point(x,y + 94,0)
		mount.rotation_degrees = Vector3(-6,-14,0 if Models.type_id(item) == "shield" else -12)
		scene.add_child(mount)
		var model := Models.build_item(item)
		_place(model,mount,158,109)
		shelf_models[int(item.id)] = model
	highlight = _box(0,0,-34,134,178,1,BRASS)
	var cloth := _box(0,0,-32,126,170,1,CLOTH)
	cloth.reparent(highlight,false)
	cloth.position = Vector3(0,0,0.02)
	highlight.hide()
	_plinth(981,398,138)
	turntable.position = _point(981,258,0)

func commission(person: Dictionary, equipment: Array) -> void:
	_reset()
	_frame(553,112,543,312)
	_box(553,326,-38,278,384,6,DARK)
	_box(553,326,-32,270,376,6,CLOTH)
	for x in [430,676]:
		_box(x,326,-27,2,350,2,BRASS)
		for y in [151,501]: _disc(x,y,-24,5,4,BRASS,true)
	_box(553,137,-22,82,16,12,DARK)
	_box(553,134,-13,70,6,6,BRASS)
	_box(653,172,-12,14,55,3,Color("962a20")).rotation.z = -0.15
	_disc(650,159,-7,18,7,Color("a73120"),true)
	_disc(650,159,-1,11,3,Color("75291c"),true)
	_box(650,159,3,10,10,4,BRASS).rotation.z = PI / 4
	turntable.position = _point(553,316,96)
	if person.is_empty(): return
	_plinth(198,554,166)
	var mount := Node3D.new()
	mount.position = _point(198,321,0)
	mount.rotation_degrees.y = 13
	scene.add_child(mount)
	customer = Models.build_character(person,equipment)
	_place(customer,mount,448,316)

func exhibit(item: Dictionary, index := -1) -> void:
	if is_instance_valid(featured): featured.free()
	featured = Models.build_item(item)
	var shield := Models.type_id(item) == "shield"
	turntable.rotation_degrees = Vector3(-6,-19,-4 if shield else -19)
	var height := (234 if shield else 258) if highlight else (263 if shield else 298)
	_place(featured,turntable,height,225)
	if highlight:
		highlight.visible = index >= 0
		var area := slot(index)
		highlight.position = _point(area.get_center().x,area.position.y + 94,-34)
	render_target_update_mode = UPDATE_ONCE

func turn(delta: float) -> void:
	turntable.rotation.y += delta
	render_target_update_mode = UPDATE_ONCE
