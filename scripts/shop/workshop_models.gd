extends "res://scripts/market/market_mesh.gd"

const RUNE := Color("49e6e9")
const CLOTH := Color("1b4059")
const LEATHER := Color("963b27")

func build(id: String) -> ArrayMesh:
	match id:
		"staff": _rune_table()
		"bellows": _bellows()
		"crate": _crate()
	return bake()

func _rune_table() -> void:
	block(Vector3(0,0.9,0),Vector3(1.42,0.12,0.94),OAK)
	for x in [-0.59,0.59]:
		for z in [-0.33,0.33]:
			block(Vector3(x,0.45,z),Vector3(0.11,0.90,0.11),WALNUT)
			block(Vector3(x,0.12,z),Vector3(0.13,0.055,0.13),GOLD)
		block(Vector3(x,0.25,0),Vector3(0.08,0.10,0.70),OAK)
	block(Vector3(0,0.967,0),Vector3(0.80,0.02,0.96),CLOTH)
	block(Vector3(0,0.76,0.475),Vector3(0.80,0.45,0.025),CLOTH)
	for x in [-0.36,0.36]:
		block(Vector3(x,0.76,0.492),Vector3(0.026,0.45,0.01),GOLD)
	hoop(Vector3(0,0.979,0),0.265,0.006,GOLD,Basis.IDENTITY,24)
	for i in 12:
		var angle := TAU*i/12
		block(Vector3(sin(angle)*0.327,0.98,cos(angle)*0.327),Vector3(0.08,0.01,0.025),RUNE,Basis(Vector3.UP,angle))
	for i in [-1,0,1]:
		var center := Vector3(i*0.52,1.27-0.09*abs(i),-0.035)
		var radius := 0.155 if i == 0 else 0.092
		cylinder(center+Vector3.UP*radius*0.7,radius,1.4*radius,RUNE,0.04,6)
		cylinder(center-Vector3.UP*radius*0.7,radius,1.4*radius,Color("277d97"),0.04,6,Basis(Vector3.RIGHT,PI))

func _bellows() -> void:
	for x in [-0.34,0.26]:
		for z in [-0.21,0.21]:
			block(Vector3(x,0.33,z),Vector3(0.075,0.66,0.075),WALNUT)
	block(Vector3(-0.04,0.65,0),Vector3(0.89,0.11,0.57),OAK)
	rod(Vector3(-0.34,0.8,0),Vector3(-0.77,0.8,0),0.104,IRON,0.6)
	for i in 5:
		var tilt := float(i)*0.103
		origin = Transform3D(Basis(Vector3.BACK,tilt),Vector3(-0.39,0.74+0.026*i,0))
		var timber := i in [0,4]
		oval(Vector3(0.4,0,0),Vector3(0.45,0.055 if timber else 0.102,0.29),HONEY if timber else LEATHER)
		if timber:
			block(Vector3(0.84,0,0),Vector3(0.44,0.069,0.097),OAK)
			block(Vector3(1.0,0,0),Vector3(0.034,0.08,0.11),GOLD)
			for j in 10:
				var a := j*TAU/10
				oval(Vector3(0.4+0.35*cos(a),0.038,0.22*sin(a)),Vector3.ONE*0.019,GOLD)
	origin = Transform3D.IDENTITY

func _crate() -> void:
	for i in 5:
		block(Vector3(0,0.064+i*0.125,0),Vector3(0.85,0.119,0.64),OAK if i%2 else HONEY)
	for x in [-0.312,0.312]:
		block(Vector3(x,0.32,0),Vector3(0.074,0.65,0.665),IRON)
		for y in [0.09,0.55]:
			oval(Vector3(x,y,0.334),Vector3.ONE*0.021,GOLD)
	block(Vector3(0,0.32,0.326),Vector3(0.38,0.24,0.02),FLAX)
	for i in [-1,1]:
		beam(Vector3(-0.12,0.32-i*0.078,0.344),Vector3(0.12,0.32+i*0.078,0.344),0.034,WALNUT)
