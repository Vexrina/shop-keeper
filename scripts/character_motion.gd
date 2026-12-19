extends Skeleton3D

enum { BODY, RIGHT_ARM, RIGHT_ELBOW, LEFT_ARM, LEFT_ELBOW, RIGHT_LEG, LEFT_LEG }
const JOINTS := [
	Vector3(0,0.72,0),
	Vector3(0.27,1.32,0), Vector3(0.37,1.12,0.01),
	Vector3(-0.27,1.32,0), Vector3(-0.37,1.12,0.01),
	Vector3(0.13,0.61,0), Vector3(-0.13,0.61,0)
]
static var skins := {}

var head: Node3D
var helmet: Node3D
var weapon: Node3D
var shield: Node3D
var axe := false
var bind_skin: Skin
var guard := 0.0
var sway := 0.0
var windup := 0.0
var swing := 0.0
var recoil := 0.0
var hit: Tween
var brace: Tween

func bind(actor: Node3D) -> void:
	name = "Motion"
	head = actor.find_child("HeadPivot",true,false)
	weapon = actor.find_child("WeaponGrip",true,false)
	shield = actor.find_child("OffhandGrip",true,false)
	helmet = actor.find_child("GuardKit",true,false)
	actor.add_child(self)
	if not head: return
	var parents := [-1,BODY,RIGHT_ARM,BODY,LEFT_ARM,-1,-1]
	for i in JOINTS.size():
		add_bone(["Body","RightArm","RightElbow","LeftArm","LeftElbow","RightLeg","LeftLeg"][i])
		var parent: int = parents[i]
		var at: Vector3 = JOINTS[i]
		if parent >= 0:
			set_bone_parent(i,parent)
			at -= JOINTS[parent]
		set_bone_rest(i,Transform3D(Basis.IDENTITY,at))
	reset_bone_poses()
	bind_skin = create_skin_from_rest_transforms()
	for part in ["Outfit","Uniform"]:
		var garment := actor.find_child(part,true,false) as MeshInstance3D
		if not garment: continue
		var source := garment.mesh
		if not skins.has(source): skins[source] = skin_garment(source,part == "Uniform")
		garment.mesh = skins[source]
		garment.skin = bind_skin
		garment.skeleton = garment.get_path_to(self)
	if shield.get_child_count(): shield.get_child(0).position.z = 0.09
	axe = weapon.get_child_count() > 0 and weapon.get_child(0).get_meta("type_id","") == "axe"

# The packed outfits share the same dimensions and material groups in build_shop_3d.py.
static func skin_garment(source: Mesh, uniform: bool) -> ArrayMesh:
	var result := ArrayMesh.new()
	for i in source.get_surface_count():
		var material := source.surface_get_material(i)
		var cloth := material.resource_name
		var surface := source.surface_get_arrays(i)
		var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(4*vertices.size())
		weights.resize(bones.size())
		for j in vertices.size():
			var v := vertices[j]
			var x := absf(v.x)
			var bone := BODY
			if not uniform and (v.y < 0.28 or "Trousers" in cloth):
				bone = RIGHT_LEG if v.x > 0 else LEFT_LEG
			elif uniform and v.y > 1.0 and x > 0.26:
				bone = RIGHT_ARM if v.x > 0 else LEFT_ARM
			elif not uniform and x > 0.26 and v.y < 1.2 and (" skin" in cloth or " cloth" in cloth or (" trim" in cloth and v.y > 0.9)):
				bone = RIGHT_ELBOW if v.x > 0 else LEFT_ELBOW
			bones[j*4] = bone
			weights[j*4] = 1.0
			if x > 0.26 and v.y > 1.05 and v.y < 1.18:
				bones[j*4] = RIGHT_ARM if v.x > 0 else LEFT_ARM
				bones[j*4+1] = bones[j*4]+1
				weights[j*4] = 0.5
				weights[j*4+1] = 0.5
		surface[Mesh.ARRAY_BONES] = bones
		surface[Mesh.ARRAY_WEIGHTS] = weights
		result.add_surface_from_arrays(source.surface_get_primitive_type(i),surface)
		result.surface_set_material(i,material)
	return result

func lean(tilt: Vector3) -> void:
	set_bone_pose_rotation(BODY,Quaternion.from_euler(tilt))
	var body := get_bone_global_pose(BODY) * bind_skin.get_bind_pose(BODY)
	head.transform = body.translated_local(Vector3.UP*1.44)
	if helmet: helmet.transform = body

func arm(elbow: int, pitch: float, bend: float, inward: float, wrist: float) -> void:
	var right := elbow == RIGHT_ELBOW
	var grip := weapon if right else shield
	set_bone_pose_rotation(elbow-1,Quaternion.from_euler(Vector3(-pitch,0,-inward if right else inward)))
	set_bone_pose_rotation(elbow,Quaternion(Vector3.RIGHT,-bend))
	var hand := get_bone_global_pose(elbow) * bind_skin.get_bind_pose(elbow)
	grip.position = hand * Vector3(0.43 if right else -0.43,0.94,0.04)
	grip.basis = get_bone_global_pose(BODY).basis * Basis(Vector3.RIGHT,wrist)

func pose() -> void:
	if not head: return
	lean(Vector3(0.16*swing-0.25*recoil,0.18*sway+0.38*windup-0.29*swing+0.22*guard,0.11*recoil))
	set_bone_pose_rotation(RIGHT_LEG,Quaternion(Vector3.RIGHT,0.56*sway))
	set_bone_pose_rotation(LEFT_LEG,Quaternion(Vector3.RIGHT,-0.56*sway))
	arm(RIGHT_ELBOW,0.37*sway+1.1*windup+1.52*swing,1.09*windup+0.24*swing,
		0.19*swing,-0.14*sway-0.72*windup+(0.89 if axe else 1.5)*swing)
	arm(LEFT_ELBOW,-0.37*sway+0.74*guard,1.13*guard,0.82*guard,0.1*sway-0.14*guard)

func walk(phase: float) -> void:
	sway = sin(phase)
	pose()

func attack(progress: float) -> void:
	windup = sin(PI*clampf(progress/0.4,0.0,1.0))
	swing = sin(PI*clampf((progress-0.2)/0.8,0.0,1.0))
	pose()

func set_guard(raised: bool, instant: bool) -> void:
	if brace: brace.kill()
	if hit: hit.kill()
	swing = 0.0
	windup = 0.0
	recoil = 0.0
	sway = 0.0
	var target := float(raised)
	if instant or is_equal_approx(guard,target):
		guard = target
	else:
		brace = create_tween().set_trans(Tween.TRANS_SINE)
		brace.tween_method(raise_shield,guard,target,0.16)
	pose()

func raise_shield(weight: float) -> void:
	guard = weight
	pose()

func react(blocked: bool, delay: float) -> void:
	if hit and hit.is_running() and not blocked: return
	if hit: hit.kill()
	if blocked:
		if brace: brace.kill()
		raise_shield(1.0)
	hit = create_tween()
	hit.tween_method(flinch,0.0,1.0,0.07).set_delay(delay)
	hit.tween_method(flinch,1.0,0.0,0.2).set_trans(Tween.TRANS_SINE)
	if blocked: hit.parallel().tween_method(raise_shield,1.0,0.0,0.2)

func flinch(weight: float) -> void:
	recoil = weight
	pose()

func forge(lift: float) -> void:
	lean(Vector3(0.2-0.035*lift,0.0,-0.018*lift))
	head.rotate_object_local(Vector3.RIGHT,0.38-0.09*lift)
	arm(RIGHT_ELBOW,0.76+0.47*lift,0.61+0.72*lift,0.48,1.26-1.6*lift)
	arm(LEFT_ELBOW,0.77,0.57,0.3,0)
