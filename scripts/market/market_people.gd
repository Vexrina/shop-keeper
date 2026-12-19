extends "res://scripts/market/market_mesh.gd"

const SILVER := Color("bfced5")
const INK := Color("241921")
static var pieces := {}

func build(id: String) -> ArrayMesh:
	if pieces.has(id): return pieces[id]
	match id:
		"guard","traders","residents": _portrait(id)
		"pike": _pike()
		"chain":
			for side in [-1,1]:
				rod(Vector3(side*0.205,1.38,0.13),Vector3(0,1.21,0.19),0.013,GOLD)
			oval(Vector3(0,1.207,0.194),Vector3(0.044,0.044,0.019),GOLD)
			oval(Vector3(0,1.207,0.207),Vector3(0.03,0.03,0.015),CRIMSON)
		"harvest":
			basket(Vector3.ZERO,0.22,0.185)
			leaves(Vector3.UP*0.16,0.31,18)
			for i in 9:
				var at := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/6)*0.131+Vector3.UP*0.219
				if i >= 6: at = Vector3.RIGHT.rotated(Vector3.UP,i*TAU/3+PI/6)*0.079+Vector3.UP*0.314
				oval(at,Vector3.ONE*0.072,CRIMSON if i%2 else Color("e99532"))
				rod(at+Vector3.UP*0.05,at+Vector3(0.018,0.079,0),0.006,WALNUT)
	pieces[id] = bake()
	return pieces[id]

func _portrait(role: String) -> void:
	var guard := role == "guard"
	var vendor := role == "traders"
	var skin := Color("d5986c") if guard else Color("f6b987")
	var hair := Color("593227") if guard else (Color("80351f") if vendor else Color("a15c26"))
	var eyes := Color("315068") if guard else (JADE if vendor else WALNUT)
	var center := Vector3.UP*0.19
	oval(center,Vector3(0.162,0.20,0.152),skin,Basis.IDENTITY,16,12)
	oval(center+Vector3(0,-0.025,0.15),Vector3(0.025,0.031,0.026),skin.darkened(0.07))
	oval(center+Vector3(0,0.035,-0.068),Vector3(0.173,0.188,0.13),hair)
	for s in [-1,1]:
		oval(center+Vector3(0.156*s,-0.014,0),Vector3(0.031,0.052,0.032),skin)
		oval(center+Vector3(0.143*s,0.061,0.048),Vector3(0.031,0.088,0.057),hair)
		var eye := center+Vector3(0.064*s,0.016,0.138)
		var spin := Basis(Vector3.UP,0.39*s)
		oval(eye,Vector3(0.035,0.021,0.012),Color("fff1d9"),spin)
		oval(eye+spin*Vector3(-s*0.003,0,0.009),Vector3(0.017,0.019,0.008),eyes,spin)
		oval(eye+spin*Vector3(-s*0.003,0,0.014),Vector3(0.010,0.013,0.005),INK,spin)
		oval(eye+spin*Vector3(-0.006,0.006,0.019),Vector3.ONE*0.0045,Color.WHITE)
		rod(eye+spin*Vector3(-s*0.031,0.015,0.005),eye+spin*Vector3(s*0.039,0.018,0.004),0.0045,INK,0.8)
		var arch := center+Vector3(s*0.078,0.069,0.119)
		rod(center+Vector3(s*0.028,0.048 if guard else 0.068,0.143),arch,0.012 if guard else 0.008,hair)
		rod(arch,center+Vector3(s*0.109,0.052,0.103),0.011 if guard else 0.008,hair,0.36)
		var lip := center+Vector3(s*0.025,-0.092,0.133)
		rod(center+Vector3(0,-0.093,0.135),lip,0.006,Color("873e35"))
		rod(lip,center+Vector3(s*0.048,-0.092 if guard else -0.079,0.126),0.006,Color("873e35"),0.54)
		if not guard:
			oval(center+Vector3(0.09*s,-0.032,0.121),Vector3(0.04,0.021,0.006),Color("ec976e"),Basis(Vector3.UP,s*0.6))
			for i in 3:
				oval(center+Vector3(s*(0.066+i*0.014),-0.024-(i%2)*0.01,0.14-i*0.008),Vector3.ONE*0.0036,Color("ab5e39"))
			oval(center+Vector3(s*0.093,0.115,0.093),Vector3(0.083,0.041,0.049),hair,Basis(Vector3.BACK,-s*0.53))
	if guard:
		_helmet(hair)
	elif vendor:
		_cap()
		oval(Vector3(-0.051,0.294,0.124),Vector3(0.093,0.039,0.052),hair.lightened(0.05),Basis(Vector3.BACK,0.36))
	else:
		_kerchief(hair)

func _helmet(hair: Color) -> void:
	var blue := Color("435766")
	oval(Vector3(0,0.345,-0.014),Vector3(0.195,0.132,0.183),blue,Basis.IDENTITY,16,8)
	cylinder(Vector3.UP*0.306,0.206,0.047,blue.darkened(0.21),0.95,16)
	cylinder(Vector3.UP*0.285,0.207,0.014,GOLD,1,16)
	for i in 7:
		var dir := Vector3.BACK.rotated(Vector3.UP,(i-3)*PI/8)
		oval(dir*0.204+Vector3.UP*0.313,Vector3.ONE*0.01,GOLD)
	oval(Vector3(0,0.345,-0.012),Vector3(0.022,0.145,0.189),GOLD)
	for s in [-1,1]:
		var side := Basis(Vector3.BACK,-0.34*s)
		oval(Vector3(s*0.179,0.202,0.012),Vector3(0.024,0.10,0.087),blue)
		oval(Vector3(s*0.053,0.123,0.145),Vector3(0.061,0.025,0.025),hair,side)
		oval(Vector3(s*0.107,0.071,0.032),Vector3(0.04,0.083,0.078),hair,side*Basis(Vector3.UP,s*0.37))
	oval(Vector3(0,0.042,0.087),Vector3(0.119,0.061,0.061),hair)

func _kerchief(hair: Color) -> void:
	oval(Vector3(0,0.318,-0.043),Vector3(0.194,0.131,0.196),CREAM)
	oval(Vector3(0,0.193,-0.168),Vector3(0.168,0.157,0.086),CREAM)
	for s in [-1,1]:
		rod(Vector3(0,0.357,0.148),Vector3(0.17*s,0.26,0.045),0.036,CREAM)
		rod(Vector3(0,0.354,0.181),Vector3(0.17*s,0.253,0.078),0.007,CRIMSON)
		for i in 6:
			oval(Vector3(s*(0.166+0.01*(i%2)),0.13-0.044*i,0.017+0.024*i),Vector3(0.039,0.053,0.042),hair.lightened(0.045*(i%2)))
		cylinder(Vector3(0.177*s,-0.121,0.14),0.037,0.031,CRIMSON)
		oval(Vector3(0.177*s,-0.163,0.15),Vector3(0.041,0.041,0.038),hair)

func _cap() -> void:
	var tilt := Basis(Vector3.BACK,-0.09)
	oval(Vector3(0.023,0.375,-0.034),Vector3(0.231,0.121,0.216),JADE,tilt,16)
	cylinder(Vector3(0,0.339,0),0.182,0.066,JADE.darkened(0.19),1.1,16,tilt)
	cylinder(Vector3(0,0.323,0),0.189,0.013,GOLD,1,16,tilt)
	var coin := Vector3(-0.112,0.355,0.166)
	oval(coin,Vector3(0.036,0.036,0.017),GOLD)
	oval(coin+Vector3.BACK*0.009,Vector3(0.021,0.021,0.013),CRIMSON)
	var tip := Vector3(-0.26,0.552,0.117)
	oval((coin+tip)*0.5,Vector3(0.04,0.149,0.013),Color("db632d"),Basis(Vector3.BACK,0.65))
	rod(coin,tip+Vector3.BACK*0.014,0.005,FLAX)
	for side in [-1,1]:
		hoop(Vector3(side*0.174,0.118,0.009),0.028,0.006,GOLD,Basis(Vector3.RIGHT,PI/2),10)

func _pike() -> void:
	rod(Vector3.DOWN*0.98,Vector3.UP*0.92,0.024,OAK)
	cylinder(Vector3.UP*0.92,0.039,0.115,IRON)
	cylinder(Vector3.UP*0.98,0.04,0.032,GOLD)
	cylinder(Vector3.UP*1.14,0.076,0.31,SILVER,0.025,5)
	face(Vector3(-0.25,0.66,0),Vector3(0,0.64,0),Vector3(0,0.89,0),CRIMSON,Vector3(-0.36,0.91,0))
	beam(Vector3(-0.29,0.78,0.005),Vector3(0,0.77,0.005),0.023,GOLD)
