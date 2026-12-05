extends RefCounted

const Rules = preload("res://scripts/apprentice_rules.gd")
const Models = preload("res://scripts/model_stage.gd")

static func sync(room: Node3D, state) -> void:
	var worker := room.get_node_or_null("WorkingApprentice") as Node3D
	if not Rules.busy(state,Rules.WORKER):
		if worker:
			room.remove_child(worker)
			worker.queue_free()
		return
	if worker: return
	worker = Models.build_character(state.character(Rules.WORKER),state.equipment_items(Rules.WORKER))
	worker.name = "WorkingApprentice"
	room.add_child(worker)
	worker.position = Vector3(-5.3,0,-0.8)
	worker.rotation.y = PI / 2.0
	var motion := worker.create_tween().set_loops()
	motion.tween_property(worker,"rotation:x",0.13,0.42).set_trans(Tween.TRANS_SINE)
	motion.tween_property(worker,"rotation:x",0.0,0.72).set_trans(Tween.TRANS_SINE)
