extends RefCounted

const OAK := Color("75422b")
const WALNUT := Color("472922")
const HONEY := Color("ba7641")
const FLAX := Color("ebcd8e")
const GOLD := Color("dfaa52")
const IRON := Color("41464a")
const JADE := Color("166263")
const CRIMSON := Color("ad3e2d")
const CREAM := Color("f6e1ba")

var surface := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var origin := Transform3D.IDENTITY
var vertices := 0

func _init() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 4885

func bake() -> ArrayMesh:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.78
	surface.set_material(paint)
	return surface.commit()

func face(a: Vector3, b: Vector3, c: Vector3, tint: Color, d = null) -> void:
	surface.set_color(tint)
	surface.set_normal(origin.basis * (b-a).cross(c-a).normalized())
	surface.add_vertex(origin*a)
	surface.add_vertex(origin*b)
	surface.add_vertex(origin*c)
	surface.add_index(vertices)
	surface.add_index(vertices+2)
	surface.add_index(vertices+1)
	if d != null:
		surface.add_vertex(origin*d)
		surface.add_index(vertices)
		surface.add_index(vertices+3)
		surface.add_index(vertices+2)
		vertices += 1
	vertices += 3

func block(at: Vector3, size: Vector3, tint: Color, spin := Basis.IDENTITY, taper := 1.0) -> void:
	var right := spin.x*size.x*0.5
	var up := spin.y*size.y*0.5
	var front := spin.z*size.z*0.5
	var a := at-up-right+front
	var b := at-up+right+front
	var c := at-up+right-front
	var d := at-up-right-front
	var e := at+up+(-right+front)*taper
	var f := at+up+(right+front)*taper
	var g := at+up+(right-front)*taper
	var h := at+up+(-right-front)*taper
	face(a,b,f,tint,e)
	face(b,c,g,tint,f)
	face(c,d,h,tint,g)
	face(d,a,e,tint,h)
	face(e,f,g,tint,h)
	face(d,c,b,tint,a)

func beam(a: Vector3, b: Vector3, width: float, tint: Color, depth := 0.0) -> void:
	var direction := a.direction_to(b)
	var x := Vector3.BACK.cross(direction).normalized()
	if x.is_zero_approx(): x = Vector3.RIGHT
	block((a+b)*0.5,Vector3(width,a.distance_to(b),depth if depth else width),tint,Basis(x,direction,x.cross(direction)))

func cylinder(at: Vector3, radius: float, height: float, tint: Color, taper := 1.0, sides := 12, spin := Basis.IDENTITY) -> void:
	var low := at-spin.y*height*0.5
	var high := at+spin.y*height*0.5
	var edge := spin.x*radius
	for i in sides:
		var angle := TAU*(i+1)/sides
		var next := (spin.x*cos(angle)+spin.z*sin(angle))*radius
		face(low,low+edge,low+next,tint)
		face(high,high+next*taper,high+edge*taper,tint)
		face(low+next,low+edge,high+edge*taper,tint,high+next*taper)
		edge = next

func rod(a: Vector3, b: Vector3, radius: float, tint: Color, taper := 1.0, sides := 8) -> void:
	cylinder((a+b)*0.5,radius,a.distance_to(b),tint,taper,sides,Basis(Quaternion(Vector3.UP,a.direction_to(b))))

func oval(at: Vector3, radii: Vector3, tint: Color, spin := Basis.IDENTITY, sides := 10, rings := 6) -> void:
	var last := PackedVector3Array()
	for i in rings+1:
		var elevation := PI*(float(i)/rings-0.5)
		var row := PackedVector3Array()
		for j in sides:
			var angle := TAU*j/sides
			var unit := Vector3(cos(angle)*cos(elevation),sin(elevation),sin(angle)*cos(elevation))
			row.append(at+spin*(unit*radii))
		if i:
			for j in sides:
				if i == 1: face(row[j],last[j],row[j-1],tint)
				elif i == rings: face(last[j],last[j-1],row[j],tint)
				else: face(last[j],last[j-1],row[j-1],tint,row[j])
		last = row

func hoop(at: Vector3, radius: float, thickness: float, tint: Color, spin := Basis.IDENTITY, sides := 14) -> void:
	var end := at+spin.x*radius
	for i in sides:
		var angle := (i+1)*TAU/sides
		var next := at+radius*(spin.x*cos(angle)+spin.z*sin(angle))
		rod(end,next,thickness,tint,1.0,6)
		end = next

func basket(at: Vector3, radius: float, height: float) -> void:
	cylinder(at+Vector3.UP*height*0.5,radius*0.78,height,Color("805031"),1.28,16)
	for i in 16:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/16)*radius
		rod(at+dir*0.78,at+dir+Vector3.UP*height,0.038*radius,HONEY,1.0,5)
	for i in 5:
		var y := (i+0.5)/5.0
		hoop(at+Vector3.UP*y*height,radius*(0.78+0.22*y),0.041*radius,Color("d5934b") if i%2 else Color("b4743b"),Basis.IDENTITY,16)
	hoop(at+Vector3.UP*height,radius,0.061*radius,Color("e7ad60"),Basis.IDENTITY,16)

func leaves(at: Vector3, length: float, count: int) -> void:
	for i in count:
		var tilt := Basis(Vector3.UP,i*2.39)*Basis(Vector3.RIGHT,rng.randf_range(0.35,1.4))
		var size := length*rng.randf_range(0.6,1.0)
		var tint := [Color("608348"),Color("899847"),Color("456e46"),Color("447250")][i%4] as Color
		oval(at+tilt.y*size*0.47,Vector3(0.15,0.5,0.055)*size,tint,tilt,5,3)
