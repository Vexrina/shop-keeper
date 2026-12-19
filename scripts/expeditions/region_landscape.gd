extends SubViewport

const Models = preload("res://scripts/common/model_stage.gd")
const FRAME := Vector2(18,9.6)
const ANGLE := 0.84
const WATER := -0.15
const OAK := Color("75452a")
const TIMBER := Color("422b22")
const PINE := Color("1e5040")
const STONE := Color("787873")
const LINEN := Color("eeddb5")
const GOLD := Color("d9a450")
const RED := Color("b74732")
const RIVER := [
	Vector2(0.74,0),Vector2(0.81,0.12),Vector2(0.80,0.23),Vector2(0.88,0.34),
	Vector2(0.87,0.49),Vector2(0.86,0.61),Vector2(0.75,0.70),Vector2(0.67,0.85),
	Vector2(0.54,0.89),Vector2(0.36,0.82),Vector2(0.20,0.74),Vector2(0.11,0.79),Vector2(0,0.78)
]

static var terrain := {}
var camera := Camera3D.new()
var surface: SurfaceTool
var stream := Curve2D.new()
var rng := RandomNumberGenerator.new()
var pieces := {}
var last_state := {}

func _init() -> void:
	size = Vector2i(1050,560)
	own_world_3d = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = UPDATE_ONCE
	gui_disable_input = true

func _ready() -> void:
	_setup_camera()
	_river_path()
	if not terrain.has("crossing"):
		rng.seed = 19231
		_begin()
		_table()
		_valley()
		_highlands()
		_forest()
		_groves()
		_ferry()
		terrain.crossing = _finish()
	_display(terrain.crossing,"BorderDistrict")
	_house("ironworks",Vector2(0.126,0.414),0.31,0.56)
	_house("timberyard",Vector2(0.523,0.692),0.205,-0.51)
	pieces.timberyard.hide()
	for id in ["quarry","woodlot","repair","landing","broken","patrol","people"]:
		_begin()
		match id:
			"quarry": _quarry()
			"woodlot": _woodpile()
			"repair","landing","broken": _landing(id)
			"patrol": _patrol()
			"people": _passengers()
		_display(_finish(),id)
		pieces[id].hide()

func _setup_camera() -> void:
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = FRAME.y
	camera.position = Vector3(0,sin(ANGLE),cos(ANGLE))*24
	camera.rotation.x = -ANGLE
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("b9d1e5")
	camera.environment.ambient_light_energy = 0.38 if gl else 0.68
	camera.make_current()
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-43,-58,0)
	sun.light_energy = 0.82 if gl else 1.75
	sun.light_color = Color("ffe6c1")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 33.0
	sun.shadow_blur = 0.56

func reveal(state: Dictionary) -> void:
	if state == last_state: return
	last_state = state
	for id in state: pieces[id].visible = state[id]
	pieces.timberyard.visible = state.woodlot
	render_target_update_mode = UPDATE_ONCE

func _display(mesh: ArrayMesh, id: String) -> void:
	var model := MeshInstance3D.new()
	model.name = id
	model.mesh = mesh
	add_child(model)
	pieces[id] = model

func _house(id: String, uv: Vector2, factor: float, yaw: float) -> void:
	var house := Models.load_model("res://assets/models3d/%s.glb" % id)
	add_child(house)
	house.scale = Vector3.ONE*factor
	house.rotation.y = PI+yaw
	house.position = _at(uv,0.12)
	pieces[id] = house

# Компенсируем высоту по глубине, чтобы метки не сдвигались при проекции.
func _at(uv: Vector2, height: float) -> Vector3:
	var xy := (uv-Vector2.ONE*0.5)*FRAME
	return Vector3(xy.x,height,(xy.y+height*cos(ANGLE))/sin(ANGLE))

func _river_path(path := RIVER) -> void:
	stream.bake_interval = 0.1
	for i in path.size():
		var tangent: Vector2 = (path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)])*FRAME/6
		stream.add_point(path[i]*FRAME,-tangent,tangent)

func _bank(uv: Vector2) -> float:
	var pos := uv*FRAME
	return stream.get_closest_point(pos).distance_to(pos)

func _height(uv: Vector2, distance: float) -> float:
	var ridge := 0.31*exp(-pow((uv.y-0.18)*7,2))
	var meadow := 0.12 + 0.048*sin(uv.x*33+uv.y*13) + 0.04*cos(uv.y*32)
	return lerpf(WATER,ridge+meadow,smoothstep(0.47,0.74,distance))

func _ground(uv: Vector2) -> Vector3:
	return _at(uv,_height(uv,_bank(uv)))

func _begin() -> void:
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func _finish() -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.82
	surface.set_material(mat)
	return surface.commit()

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_face(a,b,c,color,color,color)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a,b,c,color)
	_tri(a,c,d,color)

func _beam(a: Vector3, b: Vector3, radius: float, color: Color, sides := 4, taper := 1.0) -> void:
	var basis := Basis(Quaternion(Vector3.UP,a.direction_to(b)))
	var spread := radius*sqrt(2) if sides == 4 else radius
	for i in sides:
		var angle := TAU*(i+0.5)/sides
		var next := angle+TAU/sides
		var p := basis * Vector3(cos(angle),0,sin(angle))*spread
		var q := basis * Vector3(cos(next),0,sin(next))*spread
		_quad(a+q,b+q*taper,b+p*taper,a+p,color)
		_tri(b,b+p*taper,b+q*taper,color)
		_tri(a,a+q,a+p,color)

func _table() -> void:
	for i in 13:
		var z := -7.8+i*1.2
		_beam(Vector3(-10,-1.34,z),Vector3(10,-1.34,z),0.59,Color("69412a").darkened((i%3)*0.12))
		for j in 6:
			var start := Vector3(rng.randf_range(-10,6),-0.75,z+rng.randf_range(-0.49,0.49))
			_beam(start,start+Vector3.RIGHT*rng.randf_range(1.0,5.0),0.012,Color("99633c"))
	for x in [-8.67,8.67]:
		_beam(Vector3(x,-0.22,-5.70),Vector3(x,-0.22,5.81),0.28,TIMBER)
		_beam(Vector3(x,0.06,-5.70),Vector3(x,0.06,5.81),0.026,GOLD)
	for z in [-5.70,5.81]:
		_beam(Vector3(-8.94,-0.22,z),Vector3(8.94,-0.22,z),0.28,TIMBER)
		_beam(Vector3(-8.7,0.06,z),Vector3(8.7,0.06,z),0.026,GOLD)
		for x in [-8.67,8.67]:
			var nail := Vector3(x,0.06,z)
			_beam(nail,nail+Vector3.UP*0.12,0.155,GOLD,8,0.6)

func _valley(glints := 97) -> void:
	var previous := []
	var previous_colors := []
	for row in 49:
		var points := []
		var colors := []
		for col in 85:
			var u: float = col if col in [0,84] else col+rng.randf_range(-0.31,0.31)
			var v: float = row if row in [0,48] else row+rng.randf_range(-0.31,0.31)
			var uv := Vector2(0.032+0.936*u/84.0,0.07+0.82*v/48.0)
			var distance := _bank(uv)
			var vertex := _at(uv,_height(uv,distance))
			points.append(vertex)
			var shade := 0.48+0.20*sin(vertex.x*1.4)+0.16*cos(vertex.z*2)+rng.randf_range(-0.1,0.1)
			var color := Color("39705a").lerp(Color("acac5e"),shade)
			color = color.lerp(Color("977f58"),(1.0-smoothstep(0.10,0.31,uv.y))*0.82)
			if distance < 0.75: color = color.lerp(Color("b6975b"),1.0-smoothstep(0.55,0.75,distance))
			if distance < 0.51: color = Color("125579").lerp(Color("58cfc3"),clampf(distance*1.55+0.18*shade,0,1))
			colors.append(color)
			if col and row:
				_face(previous[col-1],previous[col],vertex,previous_colors[col-1],previous_colors[col],color)
				_face(previous[col-1],vertex,points[col-1],previous_colors[col-1],color,colors[col-1])
			if col and row == 48: _bank_edge(points[col-1],vertex)
			if row and col == 0: _bank_edge(vertex,previous[col])
			if row and col == 84: _bank_edge(previous[col],vertex)
		previous = points
		previous_colors = colors
	for i in glints:
		var at := stream.sample_baked(stream.get_baked_length()*(i+0.5)/glints)/FRAME
		at += Vector2(rng.randf_range(-0.012,0.012),rng.randf_range(-0.019,0.019))
		if at.y < 0.084 or at.x < 0.046 or at.y > 0.879: continue
		var p := _at(at,WATER+0.026)
		_beam(p,p+Vector3.RIGHT*rng.randf_range(0.07,0.29),0.013,Color("98e7d8"))
		if i%6 == 1:
			for axis in [Vector3.RIGHT,Vector3.BACK]:
				_beam(p-axis*0.135,p+axis*0.135,0.019,Color("fff7c0"))

func _face(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	surface.set_normal((c-a).cross(b-a).normalized())
	surface.set_color(ca)
	surface.add_vertex(a)
	surface.set_color(cb)
	surface.add_vertex(b)
	surface.set_color(cc)
	surface.add_vertex(c)

func _bank_edge(a: Vector3,b: Vector3) -> void:
	var low_a := Vector3(a.x,-0.64,a.z)
	var low_b := Vector3(b.x,-0.64,b.z)
	_quad(a,b,low_b,low_a,Color("775034"))

func _peak(uv: Vector2, radius: float, height: float, snow: bool) -> void:
	var base := _ground(uv)-Vector3.UP*0.17
	var top := base+Vector3(radius*0.19,height,0)
	var foot := []
	var cap := []
	for i in 8:
		var angle := TAU*i/8
		var at := base+Vector3(cos(angle),0,0.72*sin(angle))*radius*rng.randf_range(0.85,1.14)
		foot.append(at)
		cap.append(at.lerp(top,rng.randf_range(0.49,0.76)))
	for i in 8:
		var rock := STONE.lightened(0.065*(i%3))
		_quad(foot[i],cap[i],cap[i-1],foot[i-1],rock)
		_tri(cap[i],top,cap[i-1],Color("f4edcf") if snow else rock)

func _highlands() -> void:
	for data in [
		[0.10,0.225,0.76,1.2],[0.174,0.236,0.97,2.1],[0.242,0.245,0.88,1.53],
		[0.309,0.21,0.77,1.55],[0.37,0.183,0.53,1.02],[0.235,0.311,0.54,0.87],
		[0.617,0.177,0.67,1.2],[0.675,0.213,0.85,1.81],[0.737,0.216,0.66,1.15],
		[0.918,0.211,0.71,1.5],[0.948,0.26,0.43,0.79]
	]:
		_peak(Vector2(data[0],data[1]),data[2],data[3],data[3]>1.35)
	for i in 23:
		_peak(Vector2(rng.randf_range(0.35,0.615),rng.randf_range(0.36,0.43)),rng.randf_range(0.11,0.38),rng.randf_range(0.4,0.8),false)

func _fir(uv: Vector2, scale: float) -> void:
	var p := _ground(uv)-Vector3.UP*0.045
	_beam(p,p+Vector3.UP*scale*0.45,0.042,TIMBER)
	var green := PINE.lerp(Color("698743"),rng.randf_range(0.0,0.72))
	for tier in 3:
		var bottom := p+Vector3.UP*scale*(0.2+tier*0.21)
		_beam(bottom,bottom+Vector3.UP*scale*0.43,scale*(0.292-tier*0.048),green.lightened(0.07*tier),7,0.04)

func _forest() -> void:
	for grove in [
		Vector2(0.094,0.675),Vector2(0.21,0.695),Vector2(0.307,0.742),Vector2(0.376,0.782),
		Vector2(0.32,0.513),Vector2(0.404,0.545),Vector2(0.495,0.561),Vector2(0.556,0.48),
		Vector2(0.65,0.504),Vector2(0.69,0.545),Vector2(0.051,0.296),Vector2(0.934,0.709)
	]:
		for i in 15:
			var uv: Vector2 = grove+Vector2(rng.randf_range(-0.04,0.04),rng.randf_range(-0.036,0.036))
			if uv.x > 0.045 and uv.x < 0.96 and _bank(uv) > 0.69: _fir(uv,rng.randf_range(0.46,1.15))

func _groves() -> void:
	for grove in [
		Vector2(0.226,0.362),Vector2(0.065,0.671),Vector2(0.237,0.666),Vector2(0.336,0.564),
		Vector2(0.442,0.51),Vector2(0.569,0.538),Vector2(0.713,0.483),Vector2(0.906,0.737)
	]:
		for i in 4:
			var uv: Vector2 = grove+Vector2(rng.randf_range(-0.02,0.02),rng.randf_range(-0.025,0.025))
			if _bank(uv) < 0.67: continue
			var root := _ground(uv)
			var crown := root+Vector3.UP*rng.randf_range(0.31,0.48)
			var leaf := Color("bd5929").lerp(Color("efc04a"),rng.randf())
			_beam(root,crown,0.032,TIMBER)
			_beam(crown-Vector3.UP*0.15,crown+Vector3.UP*0.11,0.138,leaf,7,1.53)
			_beam(crown+Vector3.UP*0.11,crown+Vector3.UP*0.34,0.21,leaf.lightened(0.06),7,0.27)

func _ferry() -> void:
	for side in [-1,1]:
		var port := _at(Vector2(0.872+side*0.046,0.446),0.17)
		for i in 7:
			var p := port+Vector3((i-3)*0.107,0,0)
			_beam(p+Vector3.FORWARD*0.21,p+Vector3.BACK*0.21,0.05,OAK.lightened(0.09*(i%2)))
		for z in [-0.19,0.19]:
			var post := port+Vector3(-side*0.323,0,z)
			_beam(post-Vector3.UP*0.36,post+Vector3.UP*0.18,0.043,TIMBER)
	var deck := _at(Vector2(0.875,0.412),0.055)
	for i in 7:
		var a := deck+Vector3(-0.32,0,(i-3)*0.134)
		_beam(a,a+Vector3.RIGHT*0.64,0.065,Color("ce8b45").darkened(0.12*(i%2)))
	for side in [-1,1]:
		var beam := deck+Vector3(0.32*side,0.095,-0.48)
		_beam(beam,beam+Vector3.BACK*0.96,0.046,TIMBER)
		for k in 2:
			var cleat: Vector3 = beam+Vector3.BACK*0.9*k
			_beam(cleat,cleat+Vector3.UP*0.18,0.043,LINEN)
	_flag(deck+Vector3(0,0,-0.30),GOLD)

func _flag(at: Vector3, color: Color) -> void:
	var top := at+Vector3.UP*1.03
	_beam(at,top,0.033,TIMBER)
	_tri(top,top+Vector3(0.49,-0.144,0.025),top-Vector3.UP*0.38,color)

func _quarry() -> void:
	var p := _ground(Vector2(0.49,0.204))
	for i in 3:
		var level := p+Vector3(0.18*i,i*0.146,-0.116*i)
		_beam(level-Vector3.UP*0.37,level+Vector3.UP*0.17,0.75-i*0.15,STONE.lightened(i*0.10),8)
	var crane := p+Vector3(-0.41,0.16,0)
	_beam(crane,crane+Vector3.UP*1.21,0.056,TIMBER)
	_beam(crane+Vector3.UP*1.10,crane+Vector3(0.89,1.21,0),0.052,OAK)
	_beam(crane+Vector3.UP*0.57,crane+Vector3(0.49,1.16,0),0.043,TIMBER)
	_beam(crane+Vector3(0.79,1.19,0),crane+Vector3(0.79,0.68,0),0.018,TIMBER)
	_beam(crane+Vector3(0.79,0.66,0),crane+Vector3(0.79,0.84,0),0.13,GOLD)

func _woodpile() -> void:
	var p := _ground(Vector2(0.44,0.692))
	for i in 5:
		var log_end := p+Vector3((i%3)*0.19,0.085+floori(i/3.0)*0.169,0.37)
		if i >= 3: log_end.x += 0.095
		_beam(log_end,log_end+Vector3(-0.45,0,-0.58),0.094,OAK,9)
		_beam(log_end,log_end+Vector3(0.03,0,0.044),0.082,LINEN,9)

func _landing(state: String) -> void:
	var end := _at(Vector2(0.811,0.659),0.075)
	for i in 12:
		if state == "broken" and i in [3,4,8]: continue
		var plank := end+Vector3(i*0.093-0.54,0,i*0.112-0.67)
		var edge := Vector3(0.202,0,-0.166)
		var wood := Color("d6a165") if state == "repair" else OAK
		_beam(plank-edge,plank+edge,0.058,wood.darkened(0.14*(i%2)))
	for i in [0,11]:
		var post := end+Vector3(i*0.093-0.54,0,i*0.112-0.67)
		_beam(post-Vector3.UP*0.28,post+Vector3.UP*0.26,0.05,TIMBER)

func _patrol() -> void:
	var post := _ground(Vector2(0.732,0.313))
	_flag(post,RED)
	for i in 2:
		var base := post+Vector3(0.17+i*0.31,0,0.11-i*0.17)
		_beam(base,base+Vector3.UP*0.46,0.19,RED,6,0.14)

func _passengers() -> void:
	for i in 3:
		var at := _at(Vector2(0.924+0.01*i,0.479+0.025*i),0.2)
		_beam(at,at+Vector3.UP*0.285,0.087,Color("2a646a") if i else RED,8,0.66)
		_beam(at+Vector3.UP*0.25,at+Vector3.UP*0.39,0.067,LINEN,8)
