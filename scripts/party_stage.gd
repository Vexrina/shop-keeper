extends Control

signal picked(id: String)

const Models = preload("res://scripts/model_stage.gd")
const Palette = preload("res://scripts/map_theme.gd")
const OAK := Color("754b32")
const POST := Color("462d24")
const GILT := Color("d3a65c")
const PINE := Color("224842")
const CENTER := 0.69

var viewport := SubViewport.new()
var camera := Camera3D.new()
var actors := {}
var names := {}
var shadows := {}
var targets := {}
var heads := {}
var groups := []
var focus := ""
var placards := []
var clock := 0.0
var materials := {}
var shade: StandardMaterial3D

func _ready() -> void:
	name = "PartyStage"
	viewport.own_world_3d = true
	viewport.gui_disable_input = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	viewport.add_child(camera)
	camera.position = Vector3(0,1.02,5)
	camera.fov = 32
	camera.make_current()
	_hall()
	_light()
	resized.connect(_arrange)

func populate(game, sets: Array, selected: String) -> void:
	groups = sets
	for team in groups:
		for id in team:
			var person: Dictionary = game.character(id)
			var model := Models.build_character(person,game.equipment_items(id))
			viewport.add_child(model)
			actors[id] = model
			var hand := model.find_child("WeaponGrip",true,false)
			if hand and hand.get_child_count() > 0:
				var weapon: Node3D = hand.get_child(0)
				weapon.position.z = 0.045
				if weapon.get_meta("type_id","") == "axe": weapon.rotation_degrees = Vector3(-24,-159,-3)
				if weapon.get_meta("type_id","") == "sword": weapon.rotation.z = 0.11
			var other := model.find_child("OffhandGrip",true,false)
			if other and other.get_child_count() > 0:
				other.get_child(0).position = Vector3(0.048,0,0.12)
			if person.alive and hand: _rig_head(hand.get_parent(),id)
			shadows[id] = _shadow()
			var tag := _tag(person.name,id)
			tag.tooltip_text = game.class_description(id) + "\n" + game.character_status(id)
			if not person.alive: tag.text += "  †"
			elif game.character_on_expedition(id): tag.text += "  →"
			elif game.hero_index(id) in game.alive_party(): tag.text += "  ✓"
			names[id] = tag
	if groups.size() > 1:
		for i in groups.size():
			placards.append(_tag(game.groups[i].name,groups[i][0]))
	select(selected)

func _tag(title: String, id: String) -> Button:
	var tag := Button.new()
	var banner := names.has(id)
	tag.name = "Select_" + id + ("_team" if banner else "")
	tag.text = title
	tag.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tag.add_theme_font_size_override("font_size",18 if banner else 16)
	tag.add_theme_constant_override("outline_size",4)
	tag.add_theme_color_override("font_outline_color",Color("101713dc"))
	for state in ["normal","hover","focus","pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("101e1bdd") if banner else Color("101e1b14")
		if state != "normal": style.bg_color = Color("425043f5")
		style.set_content_margin_all(5)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.set_corner_radius_all(3)
		tag.add_theme_stylebox_override(state,style)
	tag.pressed.connect(func(): picked.emit(id))
	add_child(tag)
	return tag

func select(id: String) -> void:
	focus = id
	_arrange()

func _arrange() -> void:
	if size.x < 2 or size.y < 2: return
	viewport.size = Vector2i(size.round())
	targets.clear()
	var own := groups.size() == 1
	for i in groups.size():
		var selected: bool = focus in groups[i]
		var line: Array = groups[i].duplicate()
		var lead: String = focus if selected else line.front()
		line.erase(lead)
		line.insert(2 if own else 1,lead)
		for j in line.size():
			var id: String = line[j]
			var x: float = [0.087,0.265,0.5,0.735,0.913][j] if own else (0.25+0.5*i)+(j-1)*0.172
			var height: float = [0.375,0.415,0.646,0.415,0.375][j] if own else [0.318,0.463,0.318][j]
			if not selected and j == 1: height *= 0.86
			_place(id,x,height)
		if not own:
			_label(placards[i],Vector2((0.25+0.5*i)*size.x*CENTER,size.y*0.89),selected)
	queue_redraw()

func _place(id: String, x: float, height: float) -> void:
	var model: Node3D = actors[id]
	var pixels := minf(height*size.y,size.x*height*0.57)/1.85
	var distance := size.y/(2*tan(deg_to_rad(camera.fov)*0.5)*pixels)
	var across := x*size.x*CENTER
	model.position = Vector3((across-size.x*0.5)/pixels,0,camera.position.z-distance)
	model.rotation.y = atan2(-model.position.x,distance)+(0.5-x)*0.38
	var feet := camera.unproject_position(model.position)
	var head := camera.unproject_position(model.position+Vector3.UP*1.9)
	var span := minf(pixels*1.04,size.x*CENTER*0.163)
	targets[id] = Rect2(feet.x-span*0.5,head.y,span,feet.y-head.y)
	shadows[id].position = model.position+Vector3.UP*0.015
	_label(names[id],Vector2(feet.x,feet.y+21),id == focus)

func _label(tag: Button, center: Vector2, selected: bool) -> void:
	tag.add_theme_color_override("font_color",Palette.GOLD if selected else Palette.IVORY)
	var style: StyleBoxFlat = tag.get_theme_stylebox("normal")
	style.border_width_bottom = 2 if selected else 0
	style.border_color = Palette.GOLD
	tag.size = tag.get_combined_minimum_size()
	tag.position = (center-tag.size*0.5).round()

func _at(point: Vector2) -> String:
	for id in targets:
		if targets[id].has_point(point): return id
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse_default_cursor_shape = CURSOR_ARROW if _at(event.position).is_empty() else CURSOR_POINTING_HAND
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := _at(event.position)
		if id != "":
			accept_event()
			picked.emit(id)

func _draw() -> void:
	if viewport.is_inside_tree():
		draw_texture_rect(viewport.get_texture(),Rect2(Vector2.ZERO,size),false)

func _rig_head(model: Node3D, id: String) -> void:
	var joint := Node3D.new()
	joint.position.y = 1.44
	model.add_child(joint)
	for part in model.get_children():
		if not part is MeshInstance3D: continue
		var bounds: AABB = part.transform*part.get_aabb()
		if bounds.get_center().y > 1.44 or part.name.begins_with("Braid"):
			part.reparent(joint)
	heads[id] = joint

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	clock += delta
	for id in heads:
		var t: float = clock + (id.hash()%127)*0.3
		var joint: Node3D = heads[id]
		joint.rotation.y = sin(t*0.71)*0.115
		joint.rotation.x = sin(t*1.65)*0.035
		actors[id].scale.y = 1.0+0.004*sin(t*2.7)

func _light() -> void:
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ccddea")
	env.ambient_light_energy = 0.40 if gl else 0.72
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32,-32,0)
	sun.light_energy = 0.59 if gl else 1.45
	sun.light_color = Color("ffe6bc")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 15
	viewport.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20,145,0)
	rim.light_color = Color("b1dcff")
	rim.light_energy = 0.31 if gl else 0.8
	viewport.add_child(rim)
	for x in [-5.0,-0.4,3.8]:
		var fire := OmniLight3D.new()
		fire.light_color = Color("ffac56")
		fire.light_energy = 0.42 if gl else 1.65
		fire.omni_range = 2.3
		fire.position = Vector3(x,2.4,-5.7)
		viewport.add_child(fire)

func _shadow() -> MeshInstance3D:
	if not shade:
		var texture := GradientTexture2D.new()
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5,0.5)
		texture.fill_to = Vector2(1,0.5)
		texture.gradient = Gradient.new()
		texture.gradient.colors = PackedColorArray([Color("110d0ce5"),Color("110d0c00")])
		shade = StandardMaterial3D.new()
		shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shade.albedo_texture = texture
	var disk := MeshInstance3D.new()
	disk.mesh = PlaneMesh.new()
	disk.mesh.size = Vector2(1.42,0.86)
	disk.material_override = shade
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(disk)
	return disk

func _block(at: Vector3, dimensions: Vector3, color: Color, tilt := 0.0) -> void:
	var box := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	box.mesh = shape
	if not materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		if color == Color("ffd27c"):
			material.emission_enabled = true
			material.emission = color
		materials[color] = material
	box.material_override = materials[color]
	box.position = at
	box.rotation.z = tilt
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(box)

func _hall() -> void:
	for i in 30:
		_block(Vector3((i-15)*0.51,-0.068,-1),Vector3(0.502,0.13,15),OAK.darkened((i%3)*0.055))
	_block(Vector3(-0.88,0.002,-0.8),Vector3(1.98,0.009,11.5),Color("54302e"))
	for x in [-1.76,0.0]:
		_block(Vector3(x,0.009,-0.8),Vector3(0.038,0.004,11.5),GILT)
	_block(Vector3(0,2.35,-6.67),Vector3(18,4.7,0.34),Color("675247"))
	for i in 22:
		_block(Vector3(i*0.8-8.4,0.72,-6.42),Vector3(0.77,1.44,0.17),OAK.darkened((i%3)*0.08))
	for y in [0.1,1.39,3.8]:
		_block(Vector3(0,y,-6.29),Vector3(18,0.14,0.14),POST)
	for x in [-7.3,-5.0,-2.7,-0.4,1.7,3.8,5.9]:
		_block(Vector3(x,2.3,-6.18),Vector3(0.21,4.6,0.28),POST)
		for side in [-1,1]:
			_block(Vector3(x+side*0.44,3.27,-6.1),Vector3(0.135,1.32,0.165),POST,-side*0.81)
		for y in [0.36,2.98]:
			_block(Vector3(x,y,-6.15),Vector3(0.24,0.09,0.32),GILT)
	for x in [-5.0,-0.4,3.8]:
		_block(Vector3(x,2.4,-5.93),Vector3(0.22,0.36,0.20),Color("ffd27c"))
		for y in [2.18,2.62]:
			_block(Vector3(x,y,-5.93),Vector3(0.30,0.09,0.28),POST)
		for side in [-1,1]:
			_block(Vector3(x+side*0.1,2.4,-5.82),Vector3(0.024,0.37,0.02),POST)
			_block(Vector3(x+side*0.05,2.71,-5.93),Vector3(0.035,0.15,0.035),GILT,side*0.83)
	for x in [-6.15,-3.85,-1.55,0.66,2.75]:
		_banner(x,PINE if x in [-6.15,-1.55,2.75] else Color("712f27"))

func _banner(x: float, dye: Color) -> void:
	_block(Vector3(x,3.63,-6.04),Vector3(1.23,0.055,0.075),GILT)
	_block(Vector3(x,2.86,-6.03),Vector3(0.96,1.48,0.05),dye)
	_block(Vector3(x,2.12,-6.03),Vector3(0.678,0.678,0.051),dye,PI/4)
	for side in [-1,1]:
		_block(Vector3(x+0.4*side,2.87,-5.99),Vector3(0.022,1.44,0.02),GILT)
		_block(Vector3(x+0.2*side,1.96,-5.99),Vector3(0.024,0.59,0.02),GILT,-side*PI/4)
	if dye == PINE:
		_block(Vector3(x,2.93,-5.98),Vector3(0.36,0.36,0.02),GILT,PI/4)
		_block(Vector3(x,2.93,-5.96),Vector3(0.24,0.24,0.02),dye,PI/4)
	else:
		for side in [-1,1]:
			for y in [2.82,3.04]:
				_block(Vector3(x+side*0.13,y,-5.98),Vector3(0.06,0.37,0.02),GILT,side*PI/4)
