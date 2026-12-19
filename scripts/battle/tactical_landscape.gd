extends Node3D

const Rules = preload("res://scripts/battle/tactical_rules.gd")
const Ferry = Rules.CrossingBattle
const Models = preload("res://scripts/common/model_stage.gd")
const SPACING := 1.65
const WOOD := Color("9a633f")
const OAK := Color("542e21")
const GOLD := Color("e6ad58")
const SHORE := Color("807054")
const GRASS := Color("737e40")
const PINE := Color("255445")

var battle: Dictionary
var random := RandomNumberGenerator.new()
var materials := {}
var scenery := Scenery.new()
var pines := {}
var block := BoxMesh.new()
var stone_mesh := SphereMesh.new()
var grass_mesh: CylinderMesh
var reed_mesh: CylinderMesh
var boat: Node3D
var chest: Node3D
var flames: Array[Node3D] = []
var trees: Array[Node3D] = []
var elapsed := 0.0

class Scenery:
	var surface := SurfaceTool.new()
	var sources := {}
	var vertex_count := 0

	func _init() -> void:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	func add(shape: PrimitiveMesh, pos: Vector3, dimensions: Vector3, color: Color, orientation := Basis.IDENTITY) -> void:
		if not sources.has(shape): sources[shape] = shape.get_mesh_arrays()
		var data: Array = sources[shape]
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		surface.set_color(color)
		for i in vertices.size():
			surface.set_normal(orientation * (normals[i] / dimensions).normalized())
			surface.add_vertex(pos + orientation * (vertices[i] * dimensions))
		for index in data[Mesh.ARRAY_INDEX]: surface.add_index(vertex_count + index)
		vertex_count += vertices.size()

	func bake() -> ArrayMesh:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.88
		surface.set_material(material)
		return surface.commit()

func location(cell: int) -> Vector3:
	var w := Rules.width(battle)
	var terrain := Rules.terrain(battle,cell)
	var y := 0.54 if terrain == "^" else 0.0
	if terrain in ["p","l","T","g","F","r"]: y = 0.09
	return Vector3(cell % w * SPACING,y,cell / w * SPACING)

func solid(parent: Node3D, shape: PrimitiveMesh, at: Vector3, color: Color) -> MeshInstance3D:
	if not materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.88
		materials[color] = material
	shape.material = materials[color]
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = at
	parent.add_child(node)
	return node

func box(parent: Node3D, at: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = dimensions
	return solid(parent,shape,at,color)

func cylinder(radius: float, height: float, taper: float, sides: int) -> CylinderMesh:
	var shape := CylinderMesh.new()
	shape.radial_segments = sides
	shape.rings = 1
	shape.height = height
	shape.top_radius = radius * taper
	shape.bottom_radius = radius
	return shape

func post(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, taper := 1.0, sides := 9) -> MeshInstance3D:
	return solid(parent,cylinder(radius,height,taper,sides),at,color)

func beam(parent: Node3D, a: Vector3, b: Vector3, thickness: float, color: Color) -> void:
	var link := box(parent,(a+b)*0.5,Vector3(thickness,thickness,a.distance_to(b)),color)
	link.look_at(parent.to_global(b),Vector3.FORWARD if is_equal_approx(a.x,b.x) and is_equal_approx(a.z,b.z) else Vector3.UP)

func pebble(pos: Vector3, dimensions: Vector3, color: Color) -> void:
	scenery.add(stone_mesh,pos,dimensions,color,Basis(Vector3.UP,random.randf_range(0,PI)))

func tree(pos: Vector3, height: float) -> void:
	var tint := PINE.lightened(0.04 * random.randi_range(0,3))
	if random.randf() < 0.18: tint = Color("ac632a")
	if not pines.has(tint):
		var model := Scenery.new()
		model.add(cylinder(0.04,0.58,0.65,9),Vector3.UP*0.29,Vector3.ONE,OAK)
		for i in 3:
			model.add(cylinder(0.245-0.045*i,0.48,0.03,7),Vector3.UP*(0.39+0.205*i),Vector3.ONE,tint.lightened(0.07*i))
		pines[tint] = model.bake()
	var pine := MeshInstance3D.new()
	pine.mesh = pines[tint]
	pine.position = pos
	pine.scale = Vector3.ONE*height
	add_child(pine)
	trees.append(pine)

func clear_sight(eye: Vector3, focus: Vector3) -> void:
	var direction := Vector3(eye.x-focus.x,0,eye.z-focus.z).normalized()
	for pine in trees:
		var offset := pine.position-focus
		pine.visible = offset.dot(direction) < 3.8 or absf(offset.dot(direction.cross(Vector3.UP))) > 6.5

func river() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(130,130)
	var water := solid(self,plane,Vector3(6,-0.36,5),Color("25586b"))
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
varying vec2 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float hash(vec2 p) { return fract(sin(dot(p,vec2(152.37,78.13))) * 9694.53); }
void fragment() {
	vec2 p = world + vec2(0.0,TIME*0.36);
	vec2 band = vec2(p.x*0.75+sin(p.y*1.6)*0.18,p.y*5.0);
	float phase = hash(floor(band));
	vec2 local = (fract(band)-vec2(0.5))*vec2(1.0,1.8);
	float wave = sin(TIME*1.8 + phase*36.0 + world.x*0.8);
	float crest = (1.0-smoothstep(0.14,0.32,length(local)))*smoothstep(0.72,1.0,wave);
	float depth = clamp(abs(world.x - 10.0)*0.15+sin(world.y*1.4)*0.06,0.0,1.0);
	ALBEDO = mix(vec3(0.035,0.32,0.30),vec3(0.012,0.09,0.17),depth) + crest*vec3(0.24,0.44,0.43);
	ROUGHNESS = 0.45;
}
"""
	water.material_override = mat

func build(state: Dictionary) -> void:
	battle = state
	random.seed = 4267
	stone_mesh.radial_segments = 6
	stone_mesh.rings = 2
	grass_mesh = cylinder(1,1,0,4)
	reed_mesh = cylinder(1,1,0.08,4)
	river()
	var crossing := Rules.is_crossing(battle)
	var last := Rules.width(battle)*Rules.rows(battle).size()
	for cell in last:
		var terrain := Rules.terrain(battle,cell)
		if terrain in [" ","~","F"]: continue
		var pos := location(cell)
		if terrain in ["p","l","T","g","r"]:
			dock(pos,terrain)
		else:
			ground(pos,terrain)
	if crossing:
		build_ferry()
		if Rules.is_last_ferry(battle): siege()
		else: tools()
		banks()
		for z in [-4.3,14.4]:
			scenery.add(block,Vector3(1,-0.62,z),Vector3(18,1.14,7.2),GRASS.darkened(0.08))
		scenery.add(block,Vector3(-5.4,-0.64,5),Vector3(9.4,1.1,14),GRASS.darkened(0.16))
		for z in [-1.6,11.8]:
			for i in 11:
				var x := i*1.22-2.0
				pebble(Vector3(x,-0.27,z),Vector3(2.4,1.2,2.4),SHORE)
				tree(Vector3(x,0,z+signf(z)*random.randf_range(0.4,3.8)),random.randf_range(2.5,5.4))
		for i in 10: tree(Vector3(-2.2-random.randf()*3,-0.08,i*1.43-1.6),random.randf_range(3.0,6.0))
		for i in 12:
			var stone := Vector3(10.55+random.randf()*0.5,-0.38,i*1.15-1.36)
			if battle.layout == Rules.LastFerry.LANDING and stone.z >= location(Rules.LastFerry.LOWER_GATE).z-0.8: continue
			if absf(stone.z - location(Ferry.GANGWAY).z) > 1.0:
				pebble(stone,Vector3(1.6,0.7,1.4),Color("695e4a"))
				tuft(stone+Vector3.UP*0.29,1.3)
	for i in 52:
		var theta := TAU*i/52
		var pos := Vector3(cos(theta)*20,0,sin(theta)*19)+Vector3(6,-0.5,5)
		pebble(pos,Vector3(11,2.5+random.randf()*4,10),Color("526448"))
		tree(pos+Vector3.UP,random.randf_range(3,6))
	if not crossing:
		for i in 15:
			var point := Vector3(i*1.14-2,-0.1,-1.7)
			tree(point,random.randf_range(2.2,3.6))
			pebble(point,Vector3(3.0,1.15,2.0),SHORE)
	var land := MeshInstance3D.new()
	land.mesh = scenery.bake()
	add_child(land)
	scenery = null

func tools() -> void:
	chest = Node3D.new()
	chest.name = "Tools"
	add_child(chest)
	chest.position = location(Ferry.TOOLS)
	box(chest,Vector3(0,0.35,0),Vector3(1,0.7,0.73),WOOD)
	for x in [-0.38,0.38]:
		box(chest,Vector3(x,0.35,0),Vector3(0.095,0.75,0.78),GOLD)
	box(chest,Vector3(0,0.79,0),Vector3(0.32,0.12,0.09),OAK)

func siege() -> void:
	var repaired: bool = battle.layout == Rules.LastFerry.LANDING
	if battle.son:
		var gear := []
		if not battle.first_shield.is_empty():
			var shield: Dictionary = battle.first_shield.duplicate()
			shield.type_id = "shield"
			gear.append(shield)
		var son := Models.build_character({"id":"nim"},gear)
		son.name = "FerryGuide"
		add_child(son)
		son.position = location(Ferry.ROPE) + Vector3(1.74,0,-0.36)
		son.rotation.y = -0.97
		son.scale *= 0.88
		post(son,Vector3(0,1.37,0),0.23,0.105,Color("ffcf68"),0.87,10)
		for i in 7:
			scenery.add(block,son.position+Vector3((i-3)*0.27,-0.08,0),Vector3(0.26,0.16,1.08),WOOD)
		post(self,son.position-Vector3.UP*0.49,0.16,0.85,OAK)
	board_marker(Ferry.GANGWAY,0.0)
	if repaired:
		board_marker(Rules.LastFerry.LOWER_GATE,0.45)
	else:
		var end := location(50)
		for i in 5:
			var length := 0.46+0.31*sin(i*5.0)
			var offset := Vector3(0.81+length/2,-0.2,(i-1)*0.27)
			scenery.add(block,end+offset,Vector3(length,0.12,0.24),WOOD,Basis(Vector3.BACK,-0.43))
		post(self,end+Vector3(1.17,-0.21,1.56),0.14,0.95,OAK).rotation.z = 0.43
	for at in [Vector3(-1.6,0,2.1),Vector3(-1.6,0,7.8),Vector3(3.1,0,-1.7)]:
		for i in 7:
			var offset := Vector3(0,0.68,(i-3)*0.34)
			var angle := sin(i*1.95)*0.20
			scenery.add(block,at+offset,Vector3(0.35,1.35,0.27),OAK,Basis(Vector3.BACK,angle))
		scenery.add(block,at+Vector3(0.22,0.91,0),Vector3(0.14,0.24,2.7),WOOD)
		for i in 6:
			var fire := post(self,at+Vector3(-0.2,1.1,(i-2)*0.28),0.32,1.45+0.38*cos(i*2),Color("ff761c"),0.02,6)
			flames.append(fire)
			post(self,fire.position+Vector3(0.19,0.18,0),0.16,0.97,Color("ffbd28"),0.02,5)

func board_marker(cell: int, angle: float) -> void:
	var marker := Node3D.new()
	marker.name = "Boarding_%d" % cell
	add_child(marker)
	marker.position = location(cell)
	marker.rotation.y = angle
	for i in 2:
		for sign_z in [-1,1]:
			var x := 0.43-i*0.48
			beam(marker,Vector3(x-0.3,0.025,sign_z*0.37),Vector3(x,0.025,0),0.076,Color("f9d775"))

func banks() -> void:
	for side in [-1,1]:
		for i in 12:
			var z: float = 5.0 + side*(14.5+sin(i*0.52)*2.0)
			var pos := Vector3(i*1.52-0.8,-0.6,z)
			pebble(pos,Vector3(6,1.8,5),SHORE)
			tree(pos+Vector3.UP*0.91,3.8+1.6*cos(i))
	for i in 30:
		var z := i*0.54-3.1
		if battle.layout == Rules.LastFerry.LANDING and z > 5: continue
		if absf(z-5.0)<2.05: continue
		var point := Vector3(11.02+cos(i*1.3)*0.46,-0.34,z)
		for j in 3:
			scenery.add(reed_mesh,point+Vector3(j*0.07,0.23,0),Vector3(0.03,0.54+0.19*sin(i+j),0.03),
				Color("839446"),Basis(Vector3.BACK,0.26*cos(j*2.2+i)))
	var edge := 8.31 if battle.layout == Rules.LastFerry.PIER else 9.95
	for z in [8.98,10.48]:
		for x in [6.05,edge]:
			var pos := Vector3(x,0,z)
			post(self,pos,0.1,0.78,OAK)
			post(self,pos+Vector3.UP*0.32,0.115,0.095,Color("d3b075"))
	beam(self,Vector3(6.05,0.31,10.48),Vector3(8,0.22,10.48),0.045,GOLD)
	beam(self,Vector3(8,0.22,10.48),Vector3(edge,0.31,10.48),0.045,GOLD)

func tuft(at: Vector3, factor: float) -> void:
	for i in 3:
		scenery.add(grass_mesh,at+Vector3((i-1)*0.08,0.12,0)*factor,Vector3(0.045,0.33,0.045)*factor,
			Color("98a344"),Basis(Vector3.BACK,(i-1)*0.48))

func ground(pos: Vector3, terrain: String) -> void:
	var turf := GRASS
	if terrain == "^": turf = Color("978550")
	if terrain in ["f","m"]: turf = Color("76452f")
	if terrain == "#": turf = SHORE
	scenery.add(block,pos-Vector3.UP*0.69,Vector3(1.65,1.08,1.65),SHORE)
	scenery.add(block,pos-Vector3.UP*0.108,Vector3(1.653,0.21,1.653),turf.darkened(random.randi_range(0,3)*0.018))
	for i in 3:
		var patch := pos+Vector3(random.randf_range(-0.75,0.75),0.003,random.randf_range(-0.7,0.7))
		pebble(patch,Vector3(0.41,0.017,0.25),turf.lightened(0.08))
	if terrain == "#":
		pebble(pos,Vector3(1.8,2.35,1.7),Color("796c5b"))
	elif terrain == "^":
		for x in [-0.5,0.0,0.57]:
			pebble(pos+Vector3(x,-0.36,0.68),Vector3(0.78,0.65,0.47),Color("817360"))
	elif terrain == "b":
		for i in 5:
			pebble(pos+Vector3(sin(i*1.26),0.23,cos(i*1.26))*0.54,Vector3(0.83,0.87,0.83),PINE.lightened(0.045*i))
	elif terrain == "f":
		for i in 6:
			var fire := post(self,pos+Vector3(cos(i),0.30,sin(i))*0.51,0.23,0.94,Color("ff732a"),0.05,5)
			flames.append(fire)
			beam(self,pos+Vector3(cos(i),0.22,sin(i))*0.75,pos+Vector3.UP*0.25,0.135,OAK)
		post(self,pos+Vector3.UP*0.54,0.39,1.05,Color("ffd337"),0.0,6)
		var firelight := OmniLight3D.new()
		add_child(firelight)
		firelight.light_color = Color("ff7c37")
		firelight.position = pos+Vector3.UP*0.94
		firelight.light_energy = 1.65 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 2.8
		firelight.omni_range = 3.6
	elif terrain == "m":
		pebble(pos,Vector3(1.53,0.035,1.33),Color("513829"))
	else:
		tuft(pos + Vector3(0.61,0,0.53),0.85)
		pebble(pos+Vector3(-0.64,0,0.56),Vector3(0.32,0.17,0.29),SHORE)

func dock(pos: Vector3, terrain: String) -> void:
	var deck := Node3D.new()
	add_child(deck)
	deck.position = pos
	if terrain == "l": deck.rotation.y = PI*0.5
	scenery.add(block,pos+Vector3(0,-0.23,0),Vector3(SPACING,0.28,SPACING),OAK)
	for i in 6:
		scenery.add(block,deck.transform*Vector3((i-2.5)*0.275,-0.05,0),Vector3(0.26,0.1,1.63),
			WOOD.lightened(0.042*random.randi_range(0,4)),deck.basis)
	for z in [-0.68,0.68]:
		if terrain == "g":
			post(deck,Vector3(0.51,0,z),0.105,1.16,OAK)
			post(deck,Vector3(0.51,0.43,z),0.115,0.08,GOLD)
			beam(deck,Vector3(0.51,0.4,z),Vector3(-1.14,0.4,z),0.044,Color("d9b677"))
		elif terrain == "p":
			post(deck,Vector3(-0.65,-0.15,z),0.08,0.55,OAK)
	if terrain == "r":
		post(deck,Vector3(0.47,0.28,0),0.17,0.72,OAK)
		for i in 3: post(deck,Vector3(0.47,0.22+0.12*i,0),0.23,0.095,GOLD)
		beam(self,pos+Vector3(0.47,0.5,0),location(Ferry.FERRY)+Vector3(-0.75,0.4,-1.2),0.07,GOLD)

func build_ferry() -> void:
	boat = Node3D.new()
	boat.name = "Ferry"
	add_child(boat)
	boat.position = location(Ferry.FERRY)
	box(boat,Vector3(0.41,-0.28,0),Vector3(2.46,0.46,3.8),OAK)
	for i in 11:
		box(boat,Vector3(-0.69+i*0.223,-0.055,0),Vector3(0.21,0.11,3.88),WOOD.lightened((i%3)*0.06))
	for side in [-1,1]:
		var z := float(side)*1.94
		box(boat,Vector3(0.42,0.03,z),Vector3(2.5,0.56,0.16),WOOD)
		for x in [-0.77,1.57]:
			post(boat,Vector3(x,0.13,z),0.105,0.74,OAK)
			beam(boat,Vector3(x,0.16,z),Vector3(0.42,0.34,z+side*0.44),0.17,OAK)
			if x < 0 and not (z > 0 and battle.layout == Rules.LastFerry.LANDING):
				box(boat,Vector3(x,0.09,z*0.7),Vector3(0.14,0.3,1.27),OAK)
	box(boat,Vector3(1.59,0.01,0),Vector3(0.15,0.48,4.0),WOOD)
	post(boat,Vector3(1.37,1.65,-1.57),0.085,3.44,OAK)
	beam(boat,Vector3(1.36,3.18,-1.57),Vector3(2.6,3.18,-1.57),0.064,GOLD)
	for i in 7:
		var flap := box(boat,Vector3(1.49+i*0.166,2.77,-1.57+sin(i*0.98)*0.09),Vector3(0.18,0.82,0.05),GOLD if i == 1 else Color("ad3c2c"))
		flap.rotation.y = -cos(i*0.98)*0.43
	for z in [1.32,-1.37]:
		box(boat,Vector3(0.46,0.24,z),Vector3(2.34,0.08,0.42),WOOD.lightened(0.2))

func _process(delta: float) -> void:
	elapsed += delta
	if boat: boat.position.y = 0.09+0.028*sin(2.1*elapsed)
	for i in flames.size():
		flames[i].scale.y = 0.95+0.28*sin(7.7*elapsed+i*1.72)
		flames[i].rotation.z = 0.2*sin(4*elapsed+i)
