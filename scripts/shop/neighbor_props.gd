extends "res://scripts/shop/story_props.gd"

const NAILS := [Vector3(0.19,0.137,0.059),Vector3(-0.31,0,0.059),Vector3(0.19,-0.137,0.059)]
const SICKLE := [Vector3(-0.38,0,0.067),Vector3(-0.147,-0.061,0.066),Vector3(0.244,0.11,0.05)]
const MARKS := ["sun","peak","wave"]

func impression(mark: String, copy: bool) -> ArrayMesh:
	cylinder(Vector3.ZERO,0.145,0.054,WALNUT,1,16,FRONT)
	cylinder(Vector3.BACK*0.034,0.127,0.022,GOLD,1,16,FRONT)
	hoop(Vector3.BACK*0.047,0.117,0.004,FLAX,FRONT,20)
	stamp(Vector3.BACK*0.048,mark,0.102,copy)
	return bake()

func shoe(progress: int) -> ArrayMesh:
	var points := [Vector3(0.33,0.109 if progress else 0.162,0.023)]
	for i in 17:
		var angle := PI*i/16.0
		points.append(Vector3(-0.066-0.244*sin(angle),0.145*cos(angle),0.023))
	points.append(Vector3(0.33,-0.109 if progress >= 3 else -0.162,0.023))
	for i in points.size()-1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i+1]
		var overlap := a.direction_to(b)*0.009
		beam(a-overlap,b+overlap,0.087,STEEL,0.044)
		beam(a-overlap+Vector3.BACK*0.023,b+overlap+Vector3.BACK*0.023,0.041,IRON,0.002)
	for at in [points[3],points[5],points[13],points[15]]:
		cylinder(at+Vector3.BACK*0.025,0.013,0.004,INK,1,8,FRONT)
	for i in NAILS.size():
		var depth := 0.006 if i < progress else 0.029
		cylinder(NAILS[i]+Vector3.BACK*(depth*0.5-0.012),0.018,depth,GOLD,1,8,FRONT)
	return bake()

func sickle(progress: int) -> ArrayMesh:
	var handle := Vector3(-0.349,0 if progress == 0 else -0.061,0.035)
	rod(handle-Vector3.RIGHT*0.177,handle+Vector3.RIGHT*0.177,0.045,HONEY,0.78,12)
	for x in [-0.16,-0.115,0.13,0.16]:
		var band: Vector3 = handle+Vector3.RIGHT*x
		rod(band,band+Vector3.RIGHT*0.014,0.046 if x < 0 else 0.037,GOLD if absf(x)>0.15 else WALNUT)
	block(Vector3(-0.115,-0.061,0.031),Vector3(0.12,0.062,0.046),IRON)
	var rivet: Vector3 = Vector3(-0.36,0.125,0.01) if progress < 2 else SICKLE[1]
	cylinder(rivet,0.021,0.023,GOLD,1,8,FRONT)
	for i in 24:
		var a := _curve(i,0)
		var b := _curve(i+1,0)
		var c := _curve(i+1,0.82)
		var d := _curve(i,0.82)
		face(a,d,c,STEEL,b)
		face(d,_curve(i,1),_curve(i+1,1),CREAM,c)
		face(a,b,b+Vector3.FORWARD*0.03,IRON,a+Vector3.FORWARD*0.03)
	return bake()

func _curve(i: int, inside: float) -> Vector3:
	var t := i/24.0
	var angle := PI-4.05*t
	var width := inside*(1-t)*0.098
	return Vector3(0.195+(0.31-width)*cos(angle),-0.055+(0.232-width)*sin(angle),0.047)
