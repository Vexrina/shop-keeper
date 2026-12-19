extends "res://scripts/market/market_mesh.gd"

const STEEL := Color("778d9e")
const SILVER := Color("bfced5")
const RED := Color("963625")

static var pieces := {}

func build(id: String) -> ArrayMesh:
	if pieces.has(id): return pieces[id]
	match id:
		"iron": _ingots()
		"wood": _logs()
		"food": _loaves()
		"water": _barrel()
		"medicine": _bottles()
		"cloth": _runner()
	pieces[id] = bake()
	return pieces[id]

func _runner() -> void:
	block(Vector3.ZERO,Vector3(0.412,0.009,0.82),JADE)
	block(Vector3(0,-0.064,0.41),Vector3(0.412,0.136,0.009),JADE)
	for x in [-0.193,-0.181,0.181,0.193]:
		block(Vector3(x,0.005,0),Vector3(0.004,0.002,0.82),GOLD)
		block(Vector3(x,-0.064,0.415),Vector3(0.004,0.136,0.002),GOLD)
	for i in range(-4,5):
		block(Vector3(i*0.038,-0.091,0.415),Vector3(0.016,0.016,0.002),GOLD,Basis(Vector3.BACK,PI/4))

func _ingots() -> void:
	var stamp := Basis(Vector3.RIGHT,-0.515)*Basis(Vector3.BACK,PI/4)
	for level in 3:
		for i in 3-level:
			var center := Vector3((i-1+level*0.5)*0.115,level*0.077,(i%2)*0.008)
			block(center+Vector3.UP*0.009,Vector3(0.106,0.018,0.292),STEEL.darkened(0.23))
			block(center+Vector3.UP*0.046,Vector3(0.106,0.056,0.292),STEEL,Basis.IDENTITY,0.78)
			block(center+Vector3.UP*0.075,Vector3(0.082,0.004,0.228),SILVER)
			var mark := center+Vector3(0,0.04,0.135)
			block(mark,Vector3(0.026,0.026,0.004),IRON,stamp)
			block(mark+stamp.z*0.003,Vector3(0.015,0.015,0.003),GOLD,stamp)

func _logs() -> void:
	var axis := Basis(Vector3.RIGHT,PI/2)
	for level in 3:
		for j in 3-level:
			var at := Vector3((j-1+level*0.5)*0.114,0.057+level*0.098,rng.randf_range(-0.02,0.02))
			cylinder(at,0.057,0.38,Color("824327").lightened(0.025*(level+j)),1.0,11,axis)
			for i in 5:
				var p := at+Vector3.RIGHT.rotated(Vector3.BACK,i*PI/4)*0.055
				rod(p+Vector3.FORWARD*0.18,p+Vector3.BACK*0.18,0.003,WALNUT)
			for r in 5:
				cylinder(at+Vector3.BACK*(0.191+r*0.001),0.049-r*0.01,0.0015,Color("efb769") if r%2 == 0 else Color("d79650"),1.0,11,axis)
	for z in [-0.111,0.1]:
		for side in [-1,1]:
			var shoulder := Vector3(side*0.052,0.285,z)
			var corner := Vector3(side*0.168,0.092,z)
			rod(Vector3(0,0.315,z),shoulder,0.011,FLAX)
			rod(shoulder,corner,0.011,FLAX)
			rod(corner,Vector3(side*0.166,0.016,z),0.011,FLAX)

func _loaves() -> void:
	basket(Vector3.ZERO,0.177,0.121)
	for i in 4:
		var at := Vector3((i-1)*0.105,0.157,0) if i < 3 else Vector3(0,0.24,0)
		var spin := Basis(Vector3.UP,(i-1)*0.18 if i < 3 else 1.98)
		oval(at,Vector3(0.074,0.064,0.137),Color("d67b28"),spin,12,8)
		for j in range(-1,2):
			oval(at+spin*Vector3(0,0.06-0.007*absf(j),j*0.057),Vector3(0.043,0.009,0.012),FLAX,spin*Basis(Vector3.UP,0.22))

func _barrel() -> void:
	cylinder(Vector3.UP*0.085,0.134,0.17,HONEY,0.154/0.134,16)
	cylinder(Vector3.UP*0.253,0.154,0.17,HONEY,0.134/0.154,16)
	for i in 16:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/16)
		var mid := dir*0.154+Vector3.UP*0.17
		rod(dir*0.134,mid,0.003,OAK)
		rod(mid,dir*0.134+Vector3.UP*0.336,0.003,OAK)
	for y in [0.032,0.165,0.304]:
		var radius := 0.16 if y == 0.165 else 0.145
		cylinder(Vector3.UP*y,radius,0.031,IRON,1,16)
		hoop(Vector3.UP*(y+0.013),radius,0.005,STEEL,Basis.IDENTITY,16)
		for j in 6:
			oval(Vector3.UP*y+Vector3.BACK.rotated(Vector3.UP,j*PI/3)*radius,Vector3.ONE*0.006,SILVER)
	cylinder(Vector3.UP*0.34,0.132,0.003,Color("369998"),1,16)
	hoop(Vector3.UP*0.342,0.13,0.009,FLAX,Basis.IDENTITY,16)
	for i in 3:
		oval(Vector3(sin(i*3.9)*0.05,0.342,i*0.04-0.05),Vector3(0.041,0.001,0.007),Color("94e2da"))
	rod(Vector3(0,0.107,0.136),Vector3(0,0.107,0.194),0.017,GOLD)
	cylinder(Vector3(0,0.107,0.19),0.013,0.065,GOLD)
	block(Vector3(0,0.141,0.19),Vector3(0.053,0.011,0.011),GOLD)

func _bottles() -> void:
	for i in 3:
		var at := Vector3((i-1)*0.116,0,0.066 if i == 1 else -0.035)
		var color: Color = [Color("257568"),Color("268f6e"),Color("22525e")][i]
		var h: float = [0.181,0.129,0.205][i]
		cylinder(at+Vector3.UP*0.014,0.069,0.028,color.darkened(0.2),1.145)
		cylinder(at+Vector3.UP*(0.028+h*0.5),0.079,h,color)
		cylinder(at+Vector3.UP*(0.055+h),0.079,0.055,color,0.41)
		cylinder(at+Vector3.UP*(h+0.109),0.032,0.054,color)
		cylinder(at+Vector3.UP*(h+0.117),0.038,0.025,FLAX)
		cylinder(at+Vector3.UP*(h+0.151),0.025,0.034,HONEY,1.15)
		oval(at+Vector3(-0.034,h+0.012,0.07),Vector3(0.006,0.027,0.005),Color("a7ded5"))
		cylinder(at+Vector3.UP*h*0.64,0.08,0.079,CREAM)
		var label := at+Vector3(0,h*0.64,0.081)
		block(label,Vector3(0.056,0.018,0.003),RED)
		block(label,Vector3(0.018,0.056,0.003),RED)
	leaves(Vector3(0.12,0.028,0.112),0.15,9)
