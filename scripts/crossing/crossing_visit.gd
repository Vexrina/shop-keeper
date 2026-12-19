extends Node

const Models = preload("res://scripts/common/model_stage.gd")
const Contract = preload("res://scripts/crossing/crossing_contract.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const COUNTER_TOP := 1.06
const BRASS := Color("c2a15d")
const LINEN := Color("e1cfa6")
const LEATHER := Color("49382b")
const INK := Color("24272a")
const RIVER := Models.LIGHT_BAND
const RUST := Color("a44e32")
const WOOL := Color("683726")

var stage: Node3D
var camera: Camera3D
var previous_camera: Camera3D
var visitors := []
var lights := []
var materials := {}
var faces := []
var counting := {}
var elapsed := 0.0

func present(world, game, siege := false) -> void:
	_clear_visit()
	previous_camera = world.get_camera_3d()
	for actor in world.room.get_children():
		if actor is Node3D and (actor == world.resident or actor.has_meta("route_progress")):
			visitors.append([actor,actor.visible])
			actor.hide()
	stage = Node3D.new()
	stage.name = "CrossingVisit"
	world.room.add_child(stage)
	stage.position = world.VISITOR_ROUTE.back() - Vector3(0,0,0.235)
	stage.rotation.y = PI
	var contract: Dictionary = game.crossing.contract
	var rescued: Array = contract.result.get("rescued",[]) if contract.stage == "returned" else []
	var final: bool = siege and game.phase == 4
	var together := "son" in rescued and not final
	var full: bool = game.ending.get("families",[]).size() == 3 if final else Crossing.outcome(rescued) == "full"
	_frame(world,together)
	var mother := _person(false,full,together)
	if together:
		var son := _person(true,full,true)
		_show_shield(contract.first_shield,full)
		_arm(son,-1,Vector3(-0.36,1.725,0.367),true)
		_arm(son,1,Vector3(0.14,1.12,0.48))
		_arm(mother,-1,Vector3(-0.13,1.12,0.48))
		_arm(mother,1,Vector3(0.25,1.23,0.19))
	elif final and not game.ending.get("families",[]).is_empty():
		_count_coins(mother,false,game.ending.families.size())
	elif not siege and contract.stage in ["offer","waiting"]:
		_count_coins(mother,contract.stage == "offer")
	else:
		_arm(mother,-1,Vector3(-0.055,1.12,0.51))
		_arm(mother,1,Vector3(0.068,1.13,0.49))
		if contract.stage == "ready" and Contract.second_pending(game) and contract.deposit > 0:
			_payment(int(contract.deposit),0.83)
	set_process(true)

func _exit_tree() -> void:
	_clear_visit()

func _clear_visit() -> void:
	set_process(false)
	if is_instance_valid(camera) and camera.is_inside_tree() and camera.is_current():
		if is_instance_valid(previous_camera) and previous_camera.is_inside_tree():
			previous_camera.make_current()
	if is_instance_valid(stage):
		if stage.get_parent(): stage.get_parent().remove_child(stage)
		stage.queue_free()
	for entry in visitors:
		if is_instance_valid(entry[0]): entry[0].visible = entry[1]
	for entry in lights:
		if is_instance_valid(entry[0]): entry[0].light_energy = entry[1]
	stage = null
	camera = null
	previous_camera = null
	visitors.clear()
	lights.clear()
	faces.clear()
	counting.clear()
	elapsed = 0.0

func _frame(world, together: bool) -> void:
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if gl:
		for light in world.stage_root.find_children("*","Light3D",true,false):
			lights.append([light,light.light_energy])
			light.light_energy *= 0.32
	camera = Camera3D.new()
	stage.add_child(camera)
	if gl:
		camera.environment = world.find_world_3d().environment.duplicate()
		camera.environment.ambient_light_energy = 0.43
	camera.fov = 34.0 if together else 31.0
	camera.position = Vector3(0,2.06,3.21 if together else 2.80)
	camera.look_at(stage.to_global(Vector3(0.76,1.36,0) if together else Vector3(0.65,1.27,0)))
	camera.make_current()
	var key := OmniLight3D.new()
	stage.add_child(key)
	key.position = Vector3(-0.8,2.28,1.20)
	key.light_color = Color("ffe4c5")
	key.light_energy = 0.36 if gl else 1.05
	key.omni_range = 3.8
	key.shadow_enabled = true
	var rim := OmniLight3D.new()
	stage.add_child(rim)
	rim.position = Vector3(0.82,2.14,-0.63)
	rim.light_color = Color("cbe4f3")
	rim.light_energy = 0.24 if gl else 0.85
	rim.omni_range = 2.4

func _group(parent: Node3D, title: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = title
	parent.add_child(node)
	node.position = at
	return node

func _material(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.76
		if color == BRASS:
			mat.metallic = 0.55
			mat.roughness = 0.32
		materials[color] = mat
	return materials[color]

func _piece(parent: Node3D, shape: PrimitiveMesh, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	shape.material = _material(color)
	node.mesh = shape
	node.position = at
	parent.add_child(node)
	return node

func _oval(parent: Node3D, at: Vector3, radii: Vector3, color: Color) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 7
	var node := _piece(parent,sphere,at,color)
	node.scale = radii*2.0
	return node

func _bar(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color, taper := 1.0) -> MeshInstance3D:
	var tube := CylinderMesh.new()
	tube.top_radius = radius*taper
	tube.bottom_radius = radius
	tube.radial_segments = 12
	tube.rings = 1
	tube.height = 1.0
	var node := _piece(parent,tube,Vector3.ZERO,color)
	_pose(node,a,b)
	return node

func _pose(node: Node3D, a: Vector3, b: Vector3) -> void:
	node.position = (a+b)*0.5
	node.basis = Basis(Quaternion(Vector3.UP,a.direction_to(b))) * Basis.from_scale(Vector3(1,a.distance_to(b),1))

func _person(son: bool, relieved: bool, together: bool) -> Node3D:
	var actor := _group(stage,"Son" if son else "Ferrywoman",Vector3.ZERO)
	if together: actor.position.x = 0.51 if son else -0.51
	var coat := WOOL if son else RIVER
	var skin := Color("dba47b") if son else Color("c88c66")
	var trim := RIVER if son else RUST
	var shoulder := 1.40 if son else 1.33
	actor.set_meta("skin",skin)
	actor.set_meta("coat",coat)
	actor.set_meta("shoulder",shoulder)
	for side in [-1,1]:
		var foot := Vector3(0.13*side,0.1,0)
		_bar(actor,foot,foot+Vector3.UP*0.68,0.09,Color("494d49"))
		_oval(actor,foot+Vector3(0,0,0.045),Vector3(0.1,0.105,0.17),LEATHER)
	_bar(actor,Vector3(0,0.50,0),Vector3(0,0.98,0),0.31,coat,0.7).scale.z *= 0.65
	_bar(actor,Vector3(0,0.96,0),Vector3(0,shoulder,0),0.215,coat,1.35).scale.z *= 0.62
	_bar(actor,Vector3(0,0.94,0),Vector3(0,1.01,0),0.228,LEATHER).scale.z *= 0.67
	_oval(actor,Vector3(0,shoulder,0),Vector3(0.30,0.093,0.17),coat)
	_bar(actor,Vector3(0,shoulder,0),Vector3(0,shoulder+0.20,0),0.088,skin)
	for i in 3:
		_oval(actor,Vector3(0,shoulder-0.09*i,0.18-0.01*i),Vector3(0.016,0.016,0.009),BRASS)
	for side in [-1,1]:
		_bar(actor,Vector3(side*0.22,shoulder+0.025,0.115),Vector3(0.0,shoulder-0.10,0.18),0.026,LINEN)
		_bar(actor,Vector3(side*0.22,shoulder+0.044,0.083),Vector3(0.0,shoulder-0.086,0.16),0.052,trim)
	_oval(actor,Vector3(0,shoulder+0.05,0.01),Vector3(0.22,0.072,0.168),trim)
	_oval(actor,Vector3(-0.055,shoulder-0.051,0.211),Vector3(0.036,0.036,0.013),BRASS)
	_oval(actor,Vector3(-0.055,shoulder-0.051,0.221),Vector3(0.021,0.021,0.008),RIVER)
	var head := _group(actor,"Head",Vector3(0,shoulder+0.292,0.03))
	head.rotation.y = (-0.22 if son else 0.26) if together else 0.035
	_face(head,skin,son,relieved)
	faces.append(head)
	return actor

func _face(head: Node3D, skin: Color, son: bool, relieved: bool) -> void:
	var hair := Color("472922") if son else Color("54352c")
	_oval(head,Vector3.ZERO,Vector3(0.161,0.204,0.149),skin)
	_oval(head,Vector3(0,-0.034,0.144),Vector3(0.028,0.037,0.034),skin.darkened(0.055))
	_oval(head,Vector3(0,0.114,-0.035),Vector3(0.178,0.115,0.17),hair)
	for side in [-1,1]:
		_oval(head,Vector3(side*0.159,-0.012,0.0),Vector3(0.033,0.051,0.032),skin)
		_oval(head,Vector3(side*0.145,0.065,0.048),Vector3(0.025,0.09,0.057),hair)
		var eye := _group(head,"Eye",Vector3(side*0.063,0.016,0.135))
		eye.rotation.y = side*0.31
		_oval(eye,Vector3.ZERO,Vector3(0.035,0.020,0.011),Color("eee3cf"))
		_oval(eye,Vector3(-side*0.003,0,0.009),Vector3(0.016,0.018,0.007),Color("57382b"))
		_oval(eye,Vector3(-side*0.003,0,0.014),Vector3(0.010,0.012,0.005),INK)
		_oval(eye,Vector3(-0.006,0.006,0.019),Vector3(0.0035,0.0035,0.002),Color.WHITE)
		_bar(eye,Vector3(-0.033,0.014,0.006),Vector3(0.033,0.014,0.006),0.004,hair)
		_bar(head,Vector3(side*0.029,0.061,0.139),Vector3(side*0.101,0.054 if relieved else 0.043,0.107),0.009,hair,0.55)
		_bar(head,Vector3(0,-0.099,0.132),Vector3(side*0.041,-0.088 if relieved else -0.106,0.121),0.006,Color("864539"),0.64)
		for i in 3:
			_oval(head,Vector3(side*(0.059+0.012*i),-0.028-0.008*(i%2),0.136-i*0.006),Vector3.ONE*0.004,Color("a96e50"))
		if not son:
			_oval(head,Vector3(side*0.17,-0.063,0.014),Vector3(0.012,0.024,0.014),BRASS)
	if son:
		for i in 6:
			var curl := _oval(head,Vector3(-0.13+i*0.053,0.139+0.015*sin(i*1.6),0.106-absf(i-2.5)*0.017),Vector3(0.059,0.068,0.055),hair.lightened(0.03*(i%3)))
			curl.rotation.z = -0.55
	else:
		_oval(head,Vector3(0,0.03,-0.186),Vector3(0.116,0.107,0.079),RUST)
		_oval(head,Vector3(0,0.138,-0.04),Vector3(0.19,0.127,0.192),RUST)
		for side in [-1,1]:
			_bar(head,Vector3(0,0.18,0.135),Vector3(0.17*side,0.084,0.053),0.036,RUST)
			_bar(head,Vector3(0,0.171,0.166),Vector3(0.173*side,0.076,0.082),0.006,LINEN)
			_oval(head,Vector3(side*0.07,0.113,0.105),Vector3(0.087,0.032,0.036),hair).rotation.z = -side*0.43
		_oval(head,Vector3(0,0.173,0.147),Vector3(0.035,0.033,0.026),WOOL)
		_oval(head,Vector3(0,0.173,0.17),Vector3(0.018,0.018,0.01),BRASS)
		for i in 7:
			_oval(head,Vector3(-0.158-0.019*(i%2),-0.066-i*0.047,-0.048+i*0.032),Vector3(0.041,0.050,0.042),hair)
		_oval(head,Vector3(-0.157,-0.363,0.151),Vector3(0.042,0.018,0.044),BRASS)

func _arm(actor: Node3D, side: int, wrist: Vector3, raised := false) -> Dictionary:
	var coat: Color = actor.get_meta("coat")
	var skin: Color = actor.get_meta("skin")
	var shoulder := Vector3(side*0.265,actor.get_meta("shoulder"),0)
	var elbow := Vector3(side*0.342,1.115,0.207) if not raised else Vector3(side*0.296,1.39,0.225)
	_oval(actor,shoulder,Vector3(0.112,0.103,0.131),coat)
	_bar(actor,shoulder,elbow,0.105,coat,0.83)
	_oval(actor,elbow,Vector3.ONE*0.087,coat)
	var sleeve := _bar(actor,elbow,wrist,0.086,coat.lightened(0.075),0.71)
	var hand := _group(actor,"Hand",wrist)
	hand.rotation.y = -side*0.41
	_bar(hand,Vector3(0,0,-0.05),Vector3.ZERO,0.067,LINEN,0.94)
	_oval(hand,Vector3(0,-0.011,0.043),Vector3(0.058,0.043,0.066),skin)
	for i in 4:
		var length := 0.046-absf(i-1.6)*0.006
		_oval(hand,Vector3(-0.039+i*0.026,-0.033,0.099),Vector3(0.014,0.018,length),skin)
	_oval(hand,Vector3(-side*0.054,-0.022,0.057),Vector3(0.022,0.023,0.039),skin)
	return {"hand":hand,"sleeve":sleeve,"origin":wrist,"elbow":elbow}

func _coin(parent: Node3D, at: Vector3) -> Node3D:
	var coin := _group(parent,"Coin",at)
	_bar(coin,Vector3.ZERO,Vector3.UP*0.008,0.031,BRASS)
	_bar(coin,Vector3.UP*0.008,Vector3.UP*0.009,0.025,Color("a27234"))
	_bar(coin,Vector3.UP*0.009,Vector3.UP*0.011,0.011,BRASS,0.8)
	return coin

func _payment(amount: int, depth: float, families := 0) -> Node3D:
	var payment := _group(stage,"Payment",Vector3(0,COUNTER_TOP,depth))
	payment.set_meta("gold",amount)
	var stacks := 7 if amount == Contract.FIRST_PRICE else 2
	if families > 0: stacks = families
	for i in stacks:
		var x := (i-(stacks-1)*0.5)*0.102
		var pile := _group(payment,"Stack%d" % i,Vector3(x,0,0.04*(i%2)))
		for j in 5: _coin(pile,Vector3(0.003*sin(j*4),j*0.011,0.0))
	return payment

func _count_coins(mother: Node3D, first: bool, families := 0) -> void:
	var amount := Contract.FIRST_PRICE if first else Contract.DEPOSIT
	var payment := _payment(0 if families else amount,0.70,families)
	var stack := payment.get_child(-1) as Node3D
	var coin := stack.get_child(-1) as Node3D
	coin.reparent(payment)
	var destination := coin.position
	coin.position += Vector3(0.074,-destination.y,-0.084)
	_arm(mother,-1,Vector3(-0.316,1.12,0.445))
	counting = _arm(mother,1,Vector3(coin.position.x+0.054,1.12,0.50))
	counting.coin = coin
	counting.start = coin.position
	counting.end = destination

func _show_shield(first: Dictionary, full: bool) -> void:
	var item := first.duplicate()
	item.type_id = "shield"
	var shield := Models.build_item(item)
	stage.add_child(shield)
	shield.position = Vector3(0,1.39,0.54)
	shield.rotation.x = -0.46
	shield.scale = Vector3.ONE*0.91
	shield.set_meta("processing",first.processing)
	if full and first.processing == "reinforced": _dent_brace(shield)

func _dent_brace(shield: Node3D) -> void:
	# Only the upper strap of this display instance is replaced. Imported meshes are shared.
	for part in shield.find_children("*","MeshInstance3D",true,false):
		if str(part.name).replace("_"," ").begins_with("Rim face brace") and shield.to_local(part.global_position).y > 0:
			part.hide()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 11:
		for col in 37:
			var x := (col-18)*0.012
			var y := (row-5)*0.009
			var distance := Vector2((x-0.053-y*0.46)/0.064,y/0.042).length()
			var depth := 1.0-smoothstep(0.12,0.87,distance)
			var lip := maxf(0.0,1.0-absf(distance-0.92)*5)
			var bevel := 0.012 if col in [0,36] or row in [0,10] else 0.0
			var z := 0.084 - 0.03*depth + 0.011*lip - bevel
			var tint := Color("9caeae").darkened(depth*0.65).lightened(lip*0.37)
			surface.set_color(tint)
			surface.add_vertex(Vector3(x,0.205+y,z))
			if row and col:
				var i := row*37+col
				for index in [i-38,i-1,i,i-38,i,i-37]: surface.add_index(index)
	surface.generate_normals()
	var steel := StandardMaterial3D.new()
	steel.vertex_color_use_as_albedo = true
	steel.vertex_color_is_srgb = true
	steel.metallic = 0.57
	steel.roughness = 0.38
	surface.set_material(steel)
	var brace := MeshInstance3D.new()
	brace.name = "DentedBrace"
	brace.mesh = surface.commit()
	shield.add_child(brace)
	for x in [-0.185,0.185]:
		_oval(brace,Vector3(x,0.205,0.084),Vector3(0.012,0.012,0.009),BRASS)

func _process(delta: float) -> void:
	elapsed += delta
	var lift := smoothstep(0.32,1.0,elapsed)
	for i in faces.size():
		var head: Node3D = faces[i]
		head.rotation.x = 0.025*sin(elapsed*1.7+i) + (0.18*(1.0-lift) if not counting.is_empty() else 0.0)
	if not counting.is_empty():
		var arc := sin(lift*PI)
		var coin: Node3D = counting.coin
		var hand: Node3D = counting.hand
		coin.position = counting.start.lerp(counting.end,lift) + Vector3.UP*0.043*arc
		hand.position = counting.origin + coin.position - counting.start
		hand.position -= Vector3(0,0.044,0.11)*smoothstep(1.0,1.58,elapsed)
		_pose(counting.sleeve,counting.elbow,hand.position)
