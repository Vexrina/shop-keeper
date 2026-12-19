extends RefCounted

const Rules = preload("res://scripts/npc/apprentice_rules.gd")
const Models = preload("res://scripts/common/model_stage.gd")
const Motion = preload("res://scripts/common/character_motion.gd")

static func sync(room: Node3D, state) -> void:
	var worker := room.get_node_or_null("WorkingApprentice") as Node3D
	if not Rules.busy(state,Rules.WORKER):
		if worker:
			room.remove_child(worker)
			worker.queue_free()
		return
	var kind := int(state.production.queue.front().kind)
	if worker:
		workpiece(worker,kind)
		return
	worker = Models.build_character(state.character(Rules.WORKER))
	worker.name = "WorkingApprentice"
	room.add_child(worker)
	worker.position = Vector3(-5.3,0,-0.8)
	worker.rotation.y = PI / 2.0
	var rig := Motion.new()
	rig.bind(worker)
	part(rig.weapon,"Handle",Vector3(0,0.12,0),Vector3(0.048,0.48,0.048),Color("925130"))
	part(rig.weapon,"Hammer",Vector3(0,0.335,0),Vector3(0.105,0.1,0.16),Color("546272"))
	part(rig.weapon,"Face",Vector3(0,0.335,0.076),Vector3(0.112,0.104,0.014),Color("bdcbd3"))
	part(worker,"Plate",Vector3(0.26,0.972,0.76),Vector3(0.37,0.024,0.34),Color("384552"))
	workpiece(worker,kind)
	rig.forge(0.0)
	var motion := worker.create_tween().set_loops()
	motion.tween_method(rig.forge,0.0,1.0,0.51).set_trans(Tween.TRANS_SINE)
	motion.tween_method(rig.forge,1.0,0.0,0.23).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.tween_method(rig.forge,0.0,0.085,0.06)
	motion.tween_method(rig.forge,0.085,0.0,0.09)
	motion.tween_interval(0.25)

static func part(parent: Node3D, label: String, at: Vector3, size: Vector3, tint: Color) -> void:
	var block := MeshInstance3D.new()
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tint
	block.name = label
	block.mesh = BoxMesh.new()
	block.mesh.size = size
	block.material_override = surface
	block.position = at
	parent.add_child(block)

static func workpiece(worker: Node3D, kind: int) -> void:
	var previous := worker.get_node_or_null("Workpiece")
	if previous:
		if previous.get_meta("kind") == kind: return
		worker.remove_child(previous)
		previous.queue_free()
	var item := Models.build_item({"kind":kind})
	item.name = "Workpiece"
	item.set_meta("kind",kind)
	worker.add_child(item)
	var axis := Vector3.RIGHT.rotated(Vector3.UP,-0.52 if kind == 0 else -0.14)
	var front := Vector3.DOWN if kind == 0 else Vector3.UP
	item.basis = Basis(axis.cross(front),axis,front)
	item.position = Vector3(-0.32 if kind == 0 else -0.15,1.006,0.43)
