extends "res://scripts/market/market_mesh.gd"

const SLATE := Color("49616a")
const STONE := Color("948577")
const MOSS := Color("65854d")
const LANTERNS := [Vector3(0.64,2.1,0.44),Vector3(-3.52,1.52,-3.3),Vector3(2.93,1.52,-3.7)]

static var squares := {}
var closed := false

func build(after_hours := false) -> ArrayMesh:
	if squares.has(after_hours): return squares[after_hours]
	closed = after_hours
	_street()
	_counter()
	if closed: _shutters()
	for at in LANTERNS: _lantern(at)
	squares[closed] = bake()
	return squares[closed]

func _shutters() -> void:
	block(Vector3(0.035,1.67,0.135),Vector3(3.08,1.5,0.08),WALNUT)
	for s in [-1,1]:
		var x: float = 0.035+s*0.733
		for i in 8:
			var wood := HONEY.darkened(rng.randf_range(0.15,0.36))
			block(Vector3(x+0.181*(i-3.5),1.66,0.19),Vector3(0.175,1.45,0.077),wood)
		beam(Vector3(x-s*0.58,2.13,0.262),Vector3(x+s*0.58,1.14,0.262),0.105,OAK,0.066)
		for y in [1.084,2.19]:
			block(Vector3(x,y,0.262),Vector3(1.43,0.13,0.08),OAK)
			block(Vector3(x+s*0.486,y,0.316),Vector3(0.56,0.09,0.038),IRON)
			for j in 3:
				oval(Vector3(x+s*(0.29+j*0.17),y,0.339),Vector3.ONE*0.016,GOLD)
	block(Vector3(0.035,1.69,0.34),Vector3(2.98,0.15,0.14),WALNUT)
	for x in [-1.25,-0.19,0.26,1.32]:
		block(Vector3(x,1.69,0.35),Vector3(0.074,0.212,0.164),IRON)
		oval(Vector3(x,1.69,0.433),Vector3.ONE*0.017,GOLD)
	var lock := Vector3(0.035,1.53,0.465)
	hoop(lock+Vector3.UP*0.116,0.083,0.022,IRON,Basis(Vector3.RIGHT,PI/2))
	rod(lock+Vector3(0,0.16,-0.11),lock+Vector3(0,0.16,0.045),0.029,GOLD)
	block(lock,Vector3(0.247,0.195,0.102),GOLD)
	block(lock+Vector3.BACK*0.052,Vector3(0.21,0.156,0.018),Color("ad6728"))
	oval(lock+Vector3(0,0.024,0.061),Vector3(0.03,0.03,0.007),WALNUT)
	block(lock+Vector3(0,-0.022,0.061),Vector3(0.051,0.066,0.011),WALNUT,Basis.IDENTITY,0.46)

func _lantern(at: Vector3) -> void:
	rod(at+Vector3.UP*0.126,at+Vector3.UP*0.47,0.009,IRON)
	cylinder(at+Vector3.UP*0.125,0.122,0.088,IRON,0.23,6)
	for side in [-1,1]:
		cylinder(at+Vector3.UP*0.089*side,0.102,0.024,IRON,1,6)
		cylinder(at+Vector3.UP*0.104*side,0.103,0.009,GOLD,1,6)
	for i in 6:
		var edge := at+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/6)*0.084
		rod(edge+Vector3.DOWN*0.09,edge+Vector3.UP*0.09,0.008,IRON)
	oval(at+Vector3.DOWN*0.127,Vector3.ONE*0.029,GOLD)

func _street() -> void:
	block(Vector3(0,-0.12,-6),Vector3(32,0.2,24),Color("90775f"))
	for row in 21:
		for col in 18:
			var at := Vector3((col-9+0.5*(row%2))*0.56,0,-0.35*row)
			var color := Color("b89575").lerp(Color("877e76"),rng.randf())
			block(at,Vector3(0.55,0.048,0.34),color,Basis.IDENTITY,0.95)
	_house(Vector3(-4.3,0,-4.32),0.66,CRIMSON,Color("d9b689"))
	_house(Vector3(4.05,0,-4.6),-0.64,JADE,Color("dfbb92"))
	_house(Vector3(-4.16,0,-10.9),0.33,SLATE,Color("c88c62"))
	_house(Vector3(1.13,0,-12.1),-0.16,CRIMSON,Color("dba774"))
	_house(Vector3(7.01,0,-1.7),-1.11,SLATE,Color("d4ad7e"))
	_tower(Vector3(-1.37,0,-20))
	_tower(Vector3(3.21,0,-24))
	_tree(Vector3(-2.92,0,-6.6),3.7)
	_tree(Vector3(2.11,0,-6.4),3.3)
	_tree(Vector3(-0.15,0,-10.0),2.52)
	_tree(Vector3(6.4,0,-6.6),4.3)
	if not closed: _cart(Vector3(0.98,0,-3.9),-0.59)
	_crate(Vector3(-2.1,0,-2.16),0.32)
	_crate(Vector3(-2.25,0.56,-2.35),-0.19)
	_crate(Vector3(2.04,0,-1.13),-0.46)
	_pennants(Vector3(-3.3,3.33,-3.1),Vector3(3.1,3.01,-3.36))
	_pennants(Vector3(-3.4,3.6,-7.3),Vector3(3.5,2.95,-7.9))

func _house(at: Vector3, yaw: float, canopy: Color, wall: Color) -> void:
	origin = Transform3D(Basis(Vector3.UP,yaw),at)
	block(Vector3(0,1.8,-1.6),Vector3(4.44,3.6,3.2),wall)
	block(Vector3(0,0.22,0),Vector3(4.52,0.44,0.24),STONE)
	for i in 5:
		block(Vector3(-2.17+i*1.085,1.88,0),Vector3(0.116,3.7,0.19),WALNUT)
	for y in [0.47,2.21,3.47]:
		block(Vector3(0,y,0.01),Vector3(4.52,0.12,0.24),WALNUT)
	for x in [-1.62,0.0,1.62]:
		block(Vector3(x,2.87,0.032),Vector3(0.73,0.92,0.11),OAK)
		block(Vector3(x,2.87,0.077),Vector3(0.6,0.79,0.046),Color("394548"))
		block(Vector3(x,2.87,0.111),Vector3(0.04,0.79,0.058),HONEY)
		block(Vector3(x,2.94,0.111),Vector3(0.60,0.05,0.058),HONEY)
		block(Vector3(x,2.4,0.12),Vector3(0.81,0.076,0.3),OAK)
	for side in [-1,1]:
		beam(Vector3(side*0.07,2.27,0.03),Vector3(side*1.09,3.48,0.03),0.1,OAK)
		block(Vector3(side*1.23,4.17,-1.58),Vector3(2.89,0.19,3.88),CRIMSON if canopy == CRIMSON else SLATE,Basis(Vector3.BACK,-side*0.56))
		for y in [0.73,1.19,1.65]:
			block(Vector3(side*1.64,y,0.13),Vector3(0.73,0.42,0.16),OAK)
			beam(Vector3(side*1.96,y-0.19,0.24),Vector3(side*1.32,y+0.19,0.24),0.065,HONEY)
		block(Vector3(side*1.3,0.98,1.0),Vector3(0.074,1.96,0.074),OAK)
		beam(Vector3(side*1.3,2.27,0.08),Vector3(side*1.3,1.96,1.05),0.07,WALNUT)
	face(Vector3(-2.23,3.5,0),Vector3(2.23,3.5,0),Vector3(0,4.96,0),OAK)
	block(Vector3(0,1.33,0.12),Vector3(2.02,1.44,0.09),WALNUT)
	for i in 11:
		var tint := canopy if i%2 == 0 else CREAM
		var x := 0.26*(i-5)
		block(Vector3(x,2.15,0.65),Vector3(0.259,0.055,1.32),tint,Basis(Vector3.RIGHT,0.30))
		block(Vector3(x,1.86,1.28),Vector3(0.26,0.2,0.045),tint,Basis.IDENTITY,1.02)
		cylinder(Vector3(x,1.77,1.28),0.129,0.045,tint,1.0,12,Basis(Vector3.RIGHT,PI/2))
	block(Vector3(0,0.4,0.68),Vector3(2.47,0.8,0.86),OAK)
	for i in 5:
		block(Vector3(0,0.09+0.18*i,1.11),Vector3(2.5,0.147,0.1),HONEY)
	if closed:
		for i in 9:
			block(Vector3(0.257*(i-4),1.36,0.26),Vector3(0.25,1.15,0.086),OAK.darkened(0.07*(i%3)))
		block(Vector3(0,1.34,0.35),Vector3(2.46,0.125,0.1),WALNUT)
		origin = Transform3D.IDENTITY
		return
	for i in 12:
		var fruit: Color = [MOSS,CRIMSON,Color("e9832a")][i/4]
		var point := Vector3(-1.03+0.19*i,0.96,0.99)
		oval(point,Vector3(0.11,0.11,0.13),fruit,Basis.IDENTITY,6,3)
		oval(point+Vector3(0.05,0.16,-0.09),Vector3(0.13,0.12,0.14),fruit,Basis.IDENTITY,6,3)
	origin = Transform3D.IDENTITY

func _tower(at: Vector3) -> void:
	cylinder(at+Vector3.UP*2.15,1.26,4.3,Color("d7b995"),0.97,10)
	cylinder(at+Vector3.UP*4.29,1.49,0.32,SLATE,1.0,10)
	cylinder(at+Vector3.UP*5.36,1.6,1.89,SLATE,0.04,10)
	for i in 8:
		var side := Basis(Vector3.UP,i*TAU/8)
		block(at+side*Vector3(0,3.56,1.21),Vector3(0.24,0.61,0.09),WALNUT,side)
	rod(at+Vector3.UP*6,at+Vector3.UP*7,0.04,OAK)
	face(at+Vector3.UP*6.53,at+Vector3(1.21,6.83,0),at+Vector3.UP*6.97,CRIMSON)

func _tree(at: Vector3, height: float) -> void:
	rod(at,at+Vector3.UP*height*0.82,0.17,OAK,0.6)
	for i in 9:
		var offset := Vector3(0.72*cos(i*2.4),height-0.38*(i%3),0.72*sin(i*2.4))
		rod(at+Vector3.UP*height*0.57,at+offset,0.087,OAK,0.25)
		var tint := MOSS.lerp(Color("b7ab39"),rng.randf()).darkened(0.11*(i%3))
		oval(at+offset,Vector3(0.92,0.94,0.93),tint,Basis(Vector3.UP,i*0.81),7,4)

func _pennants(start: Vector3, end: Vector3) -> void:
	var a := start
	for i in 18:
		var t := (i+1.0)/18
		var b := start.lerp(end,t) + Vector3.DOWN*0.63*sin(t*PI)
		rod(a,b,0.012,FLAX)
		var tint: Color = [CRIMSON,FLAX,JADE,GOLD][i%4]
		face(a.lerp(b,0.12),(a+b)*0.5+Vector3(0.026,-0.36,0.075),a.lerp(b,0.86),tint)
		a = b

func _cart(at: Vector3, yaw: float) -> void:
	origin = Transform3D(Basis(Vector3.UP,yaw),at)
	var wheel := Basis(Vector3.RIGHT,PI/2)
	for x in [-0.69,0.69]:
		var center := Vector3(x,0.45,0.5)
		hoop(center,0.43,0.054,WALNUT,wheel)
		hoop(center,0.465,0.021,IRON,wheel)
		for i in 5:
			var spoke := Vector3.RIGHT.rotated(Vector3.BACK,i*PI/5)
			beam(center-spoke*0.43,center+spoke*0.43,0.046,HONEY)
		cylinder(center,0.088,0.23,OAK,1,10,wheel)
	block(Vector3(0,0.55,0),Vector3(2.14,0.12,0.87),WALNUT)
	for j in 3:
		block(Vector3(0,0.64+j*0.14,0.42),Vector3(2.18,0.114,0.07),HONEY.darkened(j*0.07))
	for i in 4:
		var top := Vector3(-0.8+i*0.51,0.87+rng.randf()*0.16,0)
		var linen := Color("92704b").lightened(0.065*(i%3))
		oval(top,Vector3(0.33,0.41,0.28),linen,Basis(Vector3.BACK,0.14*(i-2)))
		rod(top+Vector3.UP*0.34,top+Vector3.UP*0.49,0.055,linen,2)
		cylinder(top+Vector3.UP*0.39,0.1,0.051,WALNUT)
	origin = Transform3D.IDENTITY

func _crate(at: Vector3, yaw: float) -> void:
	origin = Transform3D(Basis(Vector3.UP,yaw),at)
	for i in 4:
		block(Vector3(0,0.07+i*0.14,0),Vector3(0.82,0.135,0.64),HONEY.darkened(0.23+0.06*(i%2)))
	for x in [-0.35,0.35]:
		block(Vector3(x,0.28,0),Vector3(0.064,0.56,0.69),HONEY)
	beam(Vector3(-0.34,0.06,0.35),Vector3(0.34,0.49,0.35),0.066,HONEY)
	origin = Transform3D.IDENTITY

func _counter() -> void:
	for i in 7:
		block(Vector3(0.16,0.876,0.414+i*0.155),Vector3(3.85,0.102,0.151),HONEY.darkened(0.07+0.045*(i%3)))
	block(Vector3(0.16,0.45,0.85),Vector3(3.81,0.87,1.06),WALNUT)
	for i in 13:
		var x := -1.6+i*0.291
		block(Vector3(x,0.38,1.39),Vector3(0.283,0.88,0.06),OAK.darkened(0.07*(i%2)))
	block(Vector3(0.16,0.798,1.418),Vector3(3.85,0.09,0.054),HONEY.darkened(0.39))
	for i in 76:
		var length := rng.randf_range(0.022,0.28)
		block(Vector3(rng.randf_range(-1.4,1.55),0.927,rng.randf_range(0.39,1.4)),Vector3(length,0.001,0.003),HONEY.darkened(rng.randf_range(0.05,0.29)))
	for x in [-1.52,1.59]:
		block(Vector3(x,1.67,0.15),Vector3(0.13,3.34,0.13),WALNUT)
		for y in [1.32,2.2]:
			block(Vector3(x,y,0.15),Vector3(0.155,0.12,0.155),IRON)
			for i in 3:
				cylinder(Vector3(x,y+0.078+i*0.025,0.15),0.102,0.022,FLAX.darkened(0.21),1.0,10)
	for i in 9:
		var x := -1.53+0.39*i
		var tint := JADE if i%2 == 0 else JADE.darkened(0.14)
		block(Vector3(x,2.52,0.0),Vector3(0.39,0.034,1.23),tint,Basis(Vector3.RIGHT,0.16))
		block(Vector3(x,2.36,0.602),Vector3(0.39,0.159,0.03),tint)
		block(Vector3(x,2.295,0.62),Vector3(0.39,0.014,0.015),GOLD)
