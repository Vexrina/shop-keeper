extends "res://scripts/common/character_motion.gd"

const Landscape = preload("res://scripts/battle/tactical_landscape.gd")
const SHELL := Color("342639")
const EDGE := Color("704651")
const STRIPE := Color("ef633d")
const FANG := Color("ffdda3")

var body := MeshInstance3D.new()
var legs: Array[MeshInstance3D] = []

func bind(actor: Node3D) -> void:
	super.bind(actor)
	var orb := SphereMesh.new()
	orb.rings = 5
	orb.radial_segments = 10
	var segment := CylinderMesh.new()
	segment.height = 1.0
	segment.bottom_radius = 1.0
	segment.top_radius = 0.53
	segment.radial_segments = 6
	segment.rings = 0
	var shell := Landscape.Scenery.new()
	shell.add(orb, Vector3(0,0.12,-0.3), Vector3(0.73,0.66,0.82), SHELL)
	shell.add(orb, Vector3(0,0,0.19), Vector3(0.55,0.49,0.56), EDGE)
	for side in [-1,1]:
		shell.add(orb, Vector3(side*0.105,0.416,-0.3), Vector3(0.115,0.072,0.32), STRIPE, Basis(Vector3.UP,side*0.45))
		shell.add(orb, Vector3(side*0.077,0.07,0.447), Vector3.ONE*0.105, STRIPE)
		shell.add(orb, Vector3(side*0.171,0.1,0.367), Vector3.ONE*0.074, FANG)
		_link(shell, segment, Vector3(side*0.14,-0.04,0.4), Vector3(side*0.08,-0.25,0.5), 0.058, FANG)
		for index in 4:
			var spread := (index-1.5)/1.5
			var knee := Vector3(side*(0.47-0.18*absf(spread)),0.24,spread*0.36)
			var toe := Vector3(side*(0.65-0.25*absf(spread)),-0.39,spread*0.57)
			var shape := Landscape.Scenery.new()
			_link(shape, segment, Vector3.ZERO, knee, 0.083, EDGE)
			_link(shape, segment, knee, toe, 0.067, SHELL)
			shape.add(orb, knee, Vector3.ONE*0.14, STRIPE)
			var leg := MeshInstance3D.new()
			leg.mesh = shape.bake()
			leg.position = Vector3(side*0.16,0.415,0.025+spread*0.13)
			actor.add_child(leg)
			legs.append(leg)
	body.mesh = shell.bake()
	actor.add_child(body)
	pose()

func _link(mesh: Landscape.Scenery, shape: CylinderMesh, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var basis := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	mesh.add(shape, (a+b)*0.5, Vector3(radius,a.distance_to(b),radius), color, basis)

func pose() -> void:
	body.position = Vector3(0,0.43+0.12*windup-0.05*swing,0.11*swing-0.12*recoil)
	body.rotation.x = 0.22*swing-0.33*(windup+recoil)
	for i in legs.size():
		var side := -1 if i < 4 else 1
		var stride := sway*side*(1 if i%2 == 0 else -1)
		legs[i].rotation.y = -0.29*stride*side
		legs[i].rotation.z = side*(maxf(0.0,stride)*0.21 + (windup*0.35 if i%4 == 3 else 0.0))
