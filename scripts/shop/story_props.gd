extends "res://scripts/market/market_mesh.gd"

const FRONT := Basis(Vector3.RIGHT,PI/2)
const STEEL := Color("a9c5cd")
const INK := Color("201d26")
const EDGE_START := Vector3(-0.15,-0.052,0.041)
const EDGE_END := Vector3(0.47,-0.052,0.041)

func stamp(at: Vector3, kind: String, radius: float, copy := false) -> void:
	var center := at+Vector3.UP*radius*0.14
	var stroke := radius*0.14
	match kind:
		"peak":
			for side in [-1,1]:
				beam(center+Vector3(0,0.58,0)*radius,center+Vector3(side*0.72,-0.5,0)*radius,stroke,INK)
			beam(center+Vector3(-0.64,-0.48,0)*radius,center+Vector3(0.64,-0.48,0)*radius,stroke,INK)
		"wave":
			for i in 12:
				var a := i*PI/6.0
				var b := (i+1)*PI/6.0
				beam(center+Vector3(i/8.0-0.75,sin(a)*0.41,0)*radius,center+Vector3((i+1)/8.0-0.75,sin(b)*0.41,0)*radius,stroke,INK)
		_:
			cylinder(center,radius*0.35,stroke,INK,1,16,FRONT)
			for i in 8:
				var ray := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/8)*radius
				beam(center+ray*0.47,center+ray*0.72,stroke,INK)
	for x in ([-0.22,0.22] if copy else [0.0]):
		block(at+Vector3(x,-0.78,0)*radius,Vector3(0.17,0.35,0.08)*radius,INK)

func blade(y: float, mark := "", copy := false) -> void:
	var at := Vector3(0,y,0.03)
	var h := 0.06 if mark.is_empty() else 0.08
	block(at+Vector3(-0.343,0,0),Vector3(0.34,0.078,0.055),WALNUT)
	for x in [-0.46,-0.36,-0.26]:
		cylinder(at+Vector3(x,0,0.028),0.012,0.005,GOLD,1,10,FRONT)
	block(at+Vector3(-0.195,0,0),Vector3(0.036,h*2.15,0.06),GOLD)
	block(at+Vector3(0.087,h*0.14,0),Vector3(0.53,h*1.72,0.017),STEEL)
	var low := at+Vector3(-0.178,-h,0.009)
	var tip := at+Vector3(0.52,-h,0.009)
	face(low,tip,at+Vector3(0.35,h,0.009),STEEL,at+Vector3(-0.178,h,0.009))
	face(low+Vector3.BACK*0.001,tip+Vector3.BACK*0.001,at+Vector3(0.495,-h*0.7,0.01),CREAM,at+Vector3(-0.178,-h*0.7,0.01))
	if not mark.is_empty():
		stamp(at+Vector3(-0.075,0.006,0.011),mark,0.066,copy)

func letter(at: Vector3) -> void:
	block(at,Vector3(0.386,0.238,0.018),FLAX)
	face(at+Vector3(-0.193,0.119,0.01),at+Vector3(0,-0.027,0.02),at+Vector3(0.193,0.119,0.01),CREAM)
	block(at+Vector3(0,0,0.021),Vector3(0.034,0.24,0.005),CRIMSON)
	cylinder(at+Vector3(0,-0.02,0.028),0.045,0.012,CRIMSON,1,12,FRONT)
	hoop(at+Vector3(0,-0.02,0.035),0.032,0.004,GOLD,FRONT)

func tray(kind: String, mark := "") -> ArrayMesh:
	block(Vector3(0,0,-0.034),Vector3(1.18,0.465,0.052),OAK)
	block(Vector3(0,0,-0.007),Vector3(1.135,0.426,0.014),Color("173937"))
	for x in [-0.55,0.55]:
		for y in [-0.195,0.195]:
			cylinder(Vector3(x,y,0),0.012,0.009,GOLD,1,8,FRONT)
	match kind:
		"knife": blade(0)
		"boards":
			for i in 2:
				var at := Vector3(0,0.095-i*0.19,0.03)
				block(at,Vector3(1,0.17,0.052),HONEY if i else Color("da9757"))
				for j in 4:
					var grain := at+Vector3(-0.38+j*0.07,0.055-j*0.034,0.027)
					beam(grain,grain+Vector3(0.59+sin(j)*0.13,0.005,0),0.004,OAK)
				oval(at+Vector3(0.38-i*0.74,0,0.028),Vector3(0.04,0.016,0.003),OAK)
		"parcel": parcel(Vector3(0,0,0.07))
		"letter","watch":
			letter(Vector3(0,0,0.01))
			if not mark.is_empty(): stamp(Vector3(0,-0.02,0.047),mark,0.027)
			if kind == "watch":
				cylinder(Vector3(0.31,0,0.02),0.097,0.035,GOLD,1,8,FRONT)
				hoop(Vector3(0.31,0,0.039),0.076,0.007,CREAM,FRONT)
				stamp(Vector3(0.31,0,0.04),"peak",0.06)
		"rain","rent":
			var rain := kind == "rain"
			oval(Vector3(-0.19,-0.022,0.08),Vector3(0.18,0.13,0.085),FLAX if rain else HONEY)
			cylinder(Vector3(-0.19,0.11,0.08),0.05,0.09,FLAX if rain else HONEY,1.8)
			hoop(Vector3(-0.19,0.089,0.08),0.064,0.013,CRIMSON)
			if rain:
				cylinder(Vector3(0.21,0,0.07),0.104,0.14,OAK,1.3,14,FRONT)
				cylinder(Vector3(0.21,0,0.143),0.128,0.006,Color("4793ac"),1,14,FRONT)
				hoop(Vector3(0.21,0,0.145),0.135,0.014,STEEL,FRONT)
				hoop(Vector3(0.22,-0.03,0.148),0.049,0.004,CREAM,FRONT)
			else:
				for i in 6:
					var at := Vector3(0.12+0.12*(i%3),0.067 if i<3 else -0.067,0.015)
					cylinder(at,0.053,0.02,GOLD,1,12,FRONT)
					hoop(at+Vector3.BACK*0.011,0.042,0.004,CREAM,FRONT)
					stamp(at+Vector3.BACK*0.012,"peak",0.027)
		"invest":
			for i in 3:
				block(Vector3(0.24,0.099*(i-1),0.05),Vector3(0.304,0.084,0.095),STEEL,FRONT,0.8)
			beam(Vector3(-0.44,-0.11,0.06),Vector3(-0.11,0.05,0.06),0.06,HONEY)
			beam(Vector3(-0.16,0.15,0.06),Vector3(-0.06,-0.07,0.06),0.11,IRON)
		"dinner":
			oval(Vector3(-0.22,0,0.07),Vector3(0.21,0.12,0.083),HONEY)
			for x in [-0.31,-0.23,-0.15]:
				beam(Vector3(x,-0.047,0.141),Vector3(x+0.032,0.042,0.149),0.018,FLAX)
			var bowl := Vector3(0.22,0,0.08)
			cylinder(bowl,0.086,0.12,OAK,1.7,18,FRONT)
			cylinder(bowl+Vector3.BACK*0.061,0.138,0.005,Color("d97131"),1,18,FRONT)
			hoop(bowl+Vector3.BACK*0.066,0.145,0.012,FLAX,FRONT)
			for i in 10:
				var at := bowl+Vector3(0.085*cos(i*4.2),0.088*sin(i*3),0.064)
				oval(at,Vector3(0.017,0.012,0.01),CREAM if i%2 else JADE)
	return bake()

func parcel(at: Vector3) -> void:
	block(at,Vector3(0.82,0.17,0.116),FLAX)
	for x in [-0.3,0.25]:
		block(at+Vector3.RIGHT*x,Vector3(0.035,0.18,0.128),CRIMSON)
	block(at,Vector3(0.83,0.024,0.13),CRIMSON)
	cylinder(at+Vector3(0.25,0,0.07),0.042,0.016,GOLD,1,12,FRONT)

func die(kind: String) -> ArrayMesh:
	cylinder(Vector3.ZERO,0.145,0.054,IRON,1,16,FRONT)
	cylinder(Vector3.BACK*0.034,0.127,0.022,GOLD,1,16,FRONT)
	hoop(Vector3.BACK*0.047,0.117,0.004,FLAX,FRONT,20)
	stamp(Vector3.BACK*0.048,kind,0.102)
	return bake()

func stone() -> ArrayMesh:
	var tilt := Basis(Vector3.BACK,-0.25)
	block(Vector3.ZERO,Vector3(0.069,0.142,0.05),IRON,tilt)
	block(Vector3.BACK*0.025,Vector3(0.068,0.14,0.012),Color("8a999d"),tilt)
	for y in [0.04,0.052]:
		block(tilt*Vector3(0,y,0.032),Vector3(0.068,0.005,0.003),GOLD,tilt)
	return bake()

const NOTICE := Vector3(-1.41,1.52,0.957)
const BUCKET := Vector3(-1.54,0,0.67)

func yard(boards: String, mark: String, notice: bool, unclaimed: bool, invest := "") -> ArrayMesh:
	if notice:
		block(NOTICE-Vector3(0,0,0.043),Vector3(0.82,0.34,0.068),OAK)
		for y in [-0.12,0.12]:
			cylinder(NOTICE+Vector3(0.29,y,0),0.025,0.025,GOLD,1,8,FRONT)
		letter(NOTICE-Vector3.RIGHT*0.1)
	if not mark.is_empty():
		for x in [-1.7,-1.15]:
			rod(Vector3(x,3,0.82),Vector3(x,2.6,0.82),0.02,IRON)
		var sign_at := Vector3(-1.425,2.42,0.88)
		block(sign_at,Vector3(0.74,0.45,0.09),OAK)
		cylinder(sign_at+Vector3.BACK*0.05,0.2,0.03,GOLD,1,16,FRONT)
		stamp(sign_at+Vector3.BACK*0.07,mark,0.16)
	if boards == "roof" or invest == "roof":
		for x in [-1.85,-1.46]:
			block(Vector3(x,2.96,0.38),Vector3(0.37,0.075,1.32),HONEY,Basis(Vector3.RIGHT,0.043))
			for z in [-0.1,0.9]:
				cylinder(Vector3(x,2.89,z),0.031,0.036,IRON)
	else:
		cylinder(BUCKET+Vector3.UP*0.172,0.155,0.34,OAK,1.23)
		cylinder(BUCKET+Vector3.UP*0.343,0.18,0.005,Color("65b9c9"))
		for i in 12:
			var dir := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/12)
			rod(BUCKET+dir*0.155,BUCKET+dir*0.19+Vector3.UP*0.35,0.014,HONEY)
		for y in [0.05,0.27,0.35]:
			hoop(BUCKET+Vector3.UP*y,0.16+y*0.1,0.018,IRON)
	if unclaimed:
		block(Vector3(-1.43,1.14,0.96),Vector3(0.97,0.055,0.35),OAK)
		parcel(Vector3(-1.43,1.26,1.025))
	if boards == "shelf" or invest == "shelf":
		for y in [0.98,1.65]:
			block(Vector3(2.84,y,5.25),Vector3(1.86,0.085,0.45),HONEY)
			for x in [2.12,3.56]:
				beam(Vector3(x,y-0.31,5.03),Vector3(x,y-0.055,5.37),0.078,OAK)
				var at := Vector3(x,y+0.16,5.22)
				block(at,Vector3(0.3,0.23,0.24),FLAX)
				block(at,Vector3(0.027,0.235,0.245),CRIMSON)
			origin = Transform3D(Basis.IDENTITY,Vector3(2.84,y+0.14,5.24))
			blade(0)
			origin = Transform3D.IDENTITY
			for x in [2.55,3.1]:
				block(Vector3(x,y+0.086,5.26),Vector3(0.04,0.089,0.14),WALNUT)
	return bake()
