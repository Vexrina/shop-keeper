extends "res://scripts/market/market_mesh.gd"

const STEEL := Color("a9c5cd")
const FRONT := Basis(Vector3.RIGHT,PI/2)
const TOOLS := Vector3(-3.68,1.03,-0.61)
const STONE := Vector3(-4.65,1.15,-0.78)
const FIRE := Vector3(-5.8,1.05,-2.9)
const POSITIONS := [TOOLS,STONE,FIRE]

func hammer(at: Vector3, spin: Basis, size := 1.0, grip := HONEY) -> void:
	origin = Transform3D(spin,at)
	rod(Vector3.DOWN*0.42*size,Vector3.UP*0.05*size,0.028*size,grip)
	block(Vector3.ZERO,Vector3(0.24,0.12,0.112)*size,IRON)
	for side in [-1,1]:
		block(Vector3.RIGHT*0.12*side*size,Vector3(0.026,0.121,0.114)*size,STEEL)
	rod(Vector3.DOWN*0.4*size,Vector3.DOWN*0.31*size,0.033*size,WALNUT)
	cylinder(Vector3.DOWN*0.30*size,0.033*size,0.02*size,GOLD)
	origin = Transform3D.IDENTITY

func tools(gathered: bool, invest: String, pupil: bool) -> void:
	for x in [-4.12,-3.18]:
		block(Vector3(x,1.23,-1.28),Vector3(0.07,0.54,0.075),WALNUT)
	block(Vector3(-3.65,1.38,-1.24),Vector3(1.05,0.18,0.08),OAK)
	for x in [-4.12,-3.18,-3.70]:
		cylinder(Vector3(x,1.38,-1.195),0.018,0.018,GOLD,1,8,FRONT)
	if gathered:
		hammer(Vector3(-3.36,1.4,-1.15),Basis.IDENTITY)
		origin = Transform3D(Basis.IDENTITY,Vector3(-3.67,1.37,-1.155))
	else:
		hammer(TOOLS+Vector3(0.15,-0.011,-0.15),Basis(Vector3.UP,-0.52)*Basis(Vector3.RIGHT,-PI/2))
		origin = Transform3D(Basis(Vector3.UP,0.49)*Basis(Vector3.RIGHT,-PI/2),TOOLS+Vector3(-0.25,-0.043,-0.12))
	for side in [-1,1]:
		rod(Vector3(side*0.08,-0.38,0),Vector3(-side*0.055,0.1,0),0.017,IRON)
		rod(Vector3(-side*0.055,0.1,0),Vector3(-side*0.017,0.17,0),0.018,STEEL)
	cylinder(Vector3.ZERO,0.037,0.05,GOLD,1,12,FRONT)
	origin = Transform3D.IDENTITY
	if invest == "tools":
		hammer(Vector3(-3.97,1.4,-1.15),Basis.IDENTITY,0.92,CRIMSON)
		for i in 3:
			var at := Vector3(-3.22-i*0.068,0.99,-0.66)
			cylinder(at,0.026,0.42,STEEL,1,8,FRONT)
			cylinder(at+Vector3.BACK*0.24,0.034,0.17,JADE,1,8,FRONT)
	if pupil:
		hammer(Vector3(-4.17,1.39,-1.15),Basis.IDENTITY,0.56,JADE)

func wheel(mounted: bool) -> void:
	var basis := FRONT if mounted else Basis.IDENTITY
	var at := STONE+Vector3.UP*(0.105 if mounted else -0.117)
	cylinder(at,0.235,0.145,Color("968f85"),1,28,basis)
	for side in [-1,1]:
		var center: Vector3 = at+basis.y*0.076*side
		hoop(center,0.196,0.009,Color("c5beaa"),basis,28)
		cylinder(center,0.067,0.013,IRON,1,12,basis)
		if mounted:
			block(center+basis.y*side*0.046-Vector3.UP*0.14,Vector3(0.17,0.36,0.07),OAK,Basis.IDENTITY,0.64)
			cylinder(center+basis.y*side*0.087,0.046,0.035,GOLD,1,12,basis)
	if mounted:
		var axle := at+Vector3.BACK*0.21
		rod(at,axle,0.028,IRON)
		beam(axle,axle+Vector3.RIGHT*0.146,0.034,IRON)
		cylinder(axle+Vector3(0.146,0,0.07),0.026,0.15,HONEY,1,10,FRONT)

func neighbors(count: int) -> void:
	if count >= 1:
		var center := Vector3(-1.12,2.035,0.889)
		var prev := center+Vector3.UP.rotated(Vector3.BACK,PI/4)*0.103
		for i in 12:
			var next := center+Vector3.UP.rotated(Vector3.BACK,PI/4+(i+1)*PI/8)*0.103
			beam(prev,next,0.04,STEEL,0.022)
			if i%2: cylinder(next+Vector3.BACK*0.012,0.009,0.009,IRON,1,6,FRONT)
			prev = next
	if count >= 2:
		for x in [-4.8,-3.2]:
			block(Vector3(x,0.899,-0.243),Vector3(0.28,0.113,0.028),IRON)
			for dx in [-0.09,0.09]:
				cylinder(Vector3(x+dx,0.9,-0.222),0.018,0.018,GOLD,1,8,FRONT)
			beam(Vector3(x,0.52,-0.415),Vector3(x+0.36*signf(-4.0-x),0.848,-0.415),0.093,HONEY)
	if count >= 3:
		for i in 3:
			var at := Vector3(-2.39-i*0.24,2.74-0.09*sin(i*2),0.78)
			rod(at,Vector3(at.x,3.1,at.z),0.009,FLAX)
			origin = Transform3D(Basis(Vector3.RIGHT,PI),at)
			leaves(Vector3.ZERO,0.31,13)
			cylinder(Vector3.ZERO,0.04,0.065,CRIMSON)
			origin = Transform3D.IDENTITY

func furnish(setup: int, invest: String, count: int, pupil: bool) -> ArrayMesh:
	tools(setup > 0,invest,pupil)
	wheel(setup > 1)
	if setup < 3:
		for i in 5:
			var at := FIRE+Vector3(0,-0.138+i*0.044,-0.2+0.048*i)
			cylinder(at,0.047,0.73,WALNUT if i%2 else OAK,1,8,Basis(Vector3.BACK,PI/2+sin(i)*0.11))
	if invest == "iron":
		for row in 3:
			for i in 4-row:
				block(Vector3(-6.51+row*0.07+i*0.14,0.68+0.1*row,2.2),Vector3(0.136,0.099,0.44),STEEL,Basis.IDENTITY,0.83)
	neighbors(count)
	return bake()

func highlight(parent: Node3D, at: Vector3) -> void:
	var marker := MeshInstance3D.new()
	marker.name = "HouseTarget"
	for side in [-1,1]:
		beam(Vector3.ZERO,Vector3(0.095*side,0.095,0),0.033,Color("ffcc4f"))
	marker.mesh = bake()
	var paint := marker.mesh.surface_get_material(0) as StandardMaterial3D
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.position = at+Vector3.UP*0.18
	parent.add_child(marker)
	var light := OmniLight3D.new()
	light.light_color = Color("ffdb88")
	light.light_energy = 0.63
	light.omni_range = 0.85
	light.position = Vector3.BACK*0.12
	marker.add_child(light)
	var bob := marker.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(marker,"position:y",at.y+0.26,0.58)
	bob.tween_property(marker,"position:y",at.y+0.18,0.58)

static func rain(parent: Node3D) -> void:
	var shower := CPUParticles3D.new()
	shower.name = "Rain"
	shower.position = Vector3(-4.2,4.0,3.08)
	shower.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	shower.emission_box_extents = Vector3(3.5,0.1,1.88)
	shower.direction = Vector3.DOWN
	shower.spread = 0.0
	shower.initial_velocity_min = 6.5
	shower.initial_velocity_max = 7.5
	shower.amount = 500
	shower.lifetime = 0.51
	shower.preprocess = shower.lifetime
	var streak := BoxMesh.new()
	streak.size = Vector3(0.009,0.18,0.009)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("a5d5e3a8")
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak.material = water
	shower.mesh = streak
	parent.add_child(shower)
