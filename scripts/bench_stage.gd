extends SubViewport
## Real meshes for the workpiece, three component trays and assembly targets.
const Models = preload("res://scripts/model_stage.gd")
var world: Node3D
var pieces: Node3D
var signature: String = ""
var rendered_parts: int = 0

func _init() -> void:
	size = Vector2i(1280,720)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ONCE

func _ready() -> void:
	world = Node3D.new()
	add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0,0,0,0)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("e4e6e1")
	settings.ambient_light_energy = 0.65
	environment.environment = settings
	world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-28,-28,-18)
	light.light_energy = 2.0
	world.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.2
	camera.position = Vector3(0,0,12)
	camera.current = true
	world.add_child(camera)

func component_index(node_name: String, kind: int) -> int:
	var value: String = node_name.to_lower()
	if kind == 3:
		if "rim" in value or "edge" in value or "brace" in value: return 1
		if "boss" in value or "stud" in value or "rivet" in value: return 2
		return 0
	if "guard" in value or "collar" in value or "band" in value or "ring" in value: return 1
	if "blade" in value or "head" in value or "gem" in value or "tip" in value: return 0
	return 2

func mesh_nodes(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D: result.append(node)
	for child in node.get_children(): result.append_array(mesh_nodes(child))
	return result

func bounds_visible(model: Node3D) -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	for mesh in mesh_nodes(model):
		if not mesh.visible or not mesh.mesh: continue
		var transform: Transform3D = Transform3D.IDENTITY
		var current: Node = mesh
		while current != model and current is Node3D:
			transform = current.transform * transform
			current = current.get_parent()
		var box: AABB = transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds if not first else Models.model_bounds(model)

func fit_model(item: Dictionary, target: Rect2, part: int = -1, ghost: bool = false) -> void:
	var kind: int = int(item.kind)
	var model: Node3D = Models.build_item(item)
	model.set_meta("component_index",part)
	model.set_meta("ghost",ghost)
	var visible_count: int = 0
	for mesh in mesh_nodes(model):
		if part >= 0 and component_index(str(mesh.name),kind) != part:
			mesh.visible = false
			continue
		visible_count += 1
		if ghost:
			var material := StandardMaterial3D.new()
			material.albedo_color = Color(0.82,0.87,0.72,0.15)
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh.material_override = material
		elif item.get("hot",false):
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("d79150")
			material.metallic = 0.5
			material.roughness = 0.4
			mesh.material_override = material
	if visible_count > 0 and not ghost: rendered_parts += 1
	var container := Node3D.new()
	container.name = "Component%d" % part if part >= 0 else "Workpiece"
	pieces.add_child(container)
	container.add_child(model)
	if kind != 3: model.rotation.z = -PI/2
	# Bounds are measured in the rotated container, keeping actual parts proportional.
	var bounds: AABB = bounds_visible(model)
	if kind != 3: bounds = Transform3D(Basis(Vector3.BACK,-PI/2),Vector3.ZERO) * bounds
	var scale_factor: float = minf(target.size.x / maxf(0.01,bounds.size.x),target.size.y / maxf(0.01,bounds.size.y)) / 100.0
	container.scale = Vector3.ONE * scale_factor
	container.position = Vector3((target.get_center().x-640)/100.0,(360-target.get_center().y)/100.0,0) - bounds.get_center()*scale_factor

func axe_strike(index: int, bench) -> Vector2:
	sync(bench)
	var model: Node3D = pieces.get_node("Workpiece").get_child(0)
	# Points on the broad face, expressed in the axe mesh's local coordinates.
	var marks := [Vector3(0.23,0.34,0), Vector3(0.15,0.43,0), Vector3(0.24,0.52,0)]
	return get_camera_3d().unproject_position(model.to_global(marks[index]))

func sync(bench) -> void:
	if not world: return
	var next_signature: String = JSON.stringify([bench.kind,bench.quality,bench.processing,bench.stage,bench.placed])
	if next_signature == signature: return
	signature = next_signature
	if pieces:
		world.remove_child(pieces)
		pieces.queue_free()
	pieces = Node3D.new()
	world.add_child(pieces)
	rendered_parts = 0
	var item: Dictionary = {"kind":bench.kind,"quality":bench.quality,"processing":bench.processing,"hot":bench.stage == "forge"}
	if bench.stage == "assembly":
		for i in 3:
			fit_model(item,bench.slot(i).grow(-8),i,not bool(bench.placed[i]))
			if not bench.placed[i]: fit_model(item,Rect2(bench.tray(i).position+Vector2(7,3),Vector2(171,59)),i)
	else:
		fit_model(item,Rect2(550,245,190,180) if int(bench.kind) == 3 else Rect2(270,250,755,155))
	render_target_update_mode = SubViewport.UPDATE_ONCE
