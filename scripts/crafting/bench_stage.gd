extends SubViewport
const Models = preload("res://scripts/common/model_stage.gd")
const Strokes = preload("res://scripts/crafting/craft_strokes.gd")
var loose: Dictionary = {}
var hammer: Node3D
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
	light.shadow_enabled = true
	world.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.2
	camera.position = Vector3(0,0,12)
	camera.current = true
	world.add_child(camera)

func component_index(node_name: String, kind: int) -> int:
	var value := node_name.to_lower()
	if kind == 3:
		if "rim" in value or "edge" in value or "brace" in value: return 1
		if "boss" in value or "stud" in value or "rivet" in value: return 2
		return 0
	if kind == 2: return 0 if "stone" in value or "gem" in value else 2
	if kind == 1: return 0 if "head" in value else 2
	if "guard" in value: return 1
	if "blade" in value: return 0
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

func _at(at: Vector2, height := 0.0) -> Vector3:
	return Vector3((at.x-640)/100, (360-at.y)/100, height)

func _surface(color: Color, metal := false, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.4 if metal else 0.75
	material.metallic = 0.45 if metal else 0.0
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material

func _shape(parent: Node3D, mesh: Mesh, at: Vector2, height: float, surface: Material) -> MeshInstance3D:
	var shape := MeshInstance3D.new()
	shape.mesh = mesh
	shape.position = _at(at,height)
	shape.material_override = surface
	parent.add_child(shape)
	return shape

func _bar(parent: Node3D, a: Vector2, b: Vector2, width: float, height: float, surface: Material) -> void:
	var bar := BoxMesh.new()
	bar.size = Vector3(a.distance_to(b)/100, width/100, 0.025)
	var shape := _shape(parent,bar,a.lerp(b,0.5),height,surface)
	shape.rotation.z = -(b-a).angle()

func _disk(parent: Node3D, at: Vector2, radius: float, height: float, surface: Material, sides := 32) -> MeshInstance3D:
	var disk := CylinderMesh.new()
	disk.top_radius = radius/100
	disk.bottom_radius = disk.top_radius + 0.02
	disk.height = 0.06
	disk.radial_segments = sides
	var shape := _shape(parent,disk,at,height,surface)
	shape.rotation.x = PI/2
	return shape

func _ring(parent: Node3D, at: Vector2, radius: float, height: float, surface: Material) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = (radius-1.6)/100
	ring.outer_radius = (radius+1.6)/100
	ring.rings = 64
	ring.ring_segments = 6
	_shape(parent,ring,at,height,surface).rotation.x = PI/2

func _rune_table(bench) -> void:
	var table := Node3D.new()
	table.name = "RuneTable"
	pieces.add_child(table)
	var brass := _surface(Color("cca059"),true)
	var bronze := _surface(Color("91602e"),true)
	var velvet := _surface(Color("143334"))
	var enamel := _surface(Color("14232b"))
	var jade := _surface(Color("45e8d8"),true,0.65)
	var center := Vector2(640,346)
	var base := _disk(table,center+Vector2(0,4),161,-0.83,bronze,12)
	base.scale.x = 3.2
	base.scale.y = 2
	var cloth := _disk(table,center,157,-0.74,velvet,12)
	cloth.scale.x = 3.22
	for i in 12:
		var a := center + Vector2.from_angle(i*PI/6)*Vector2(480,148)
		var b := center + Vector2.from_angle((i+1)*PI/6)*Vector2(480,148)
		_bar(table,a,b,2,-0.69,brass)
		_disk(table,a,4,-0.67,brass,6)
	for radius in [89,128,134]: _ring(table,center,radius,-0.69,bronze)
	for i in 8:
		var a := center + Vector2.from_angle(i*PI/4)*124
		var b := center + Vector2.from_angle((i+3)*PI/4)*124
		_bar(table,a,b,2,-0.68,bronze)
	for i in 6:
		var at: Vector2 = Strokes.RUNES[i]
		var active: bool = i <= bench.rune_progress()
		_disk(table,at,28,-0.61,brass,8)
		_disk(table,at,25,-0.56,enamel,8)
		_ring(table,at,22,-0.50,jade if active else bronze)
	if bench.stage != "assembly":
		var light := OmniLight3D.new()
		light.position = _at(Strokes.RUNES.back(),0.55)
		light.light_color = Color("57fff4")
		light.light_energy = 4.0 if bench.stage == "ready" else 1.8
		light.omni_range = 2.4
		table.add_child(light)

func _axe_wedge(bench) -> void:
	var at: Vector2 = Strokes.WEDGE + Vector2.RIGHT * (85 - bench.hits.count(1)*25)
	var wedge := CylinderMesh.new()
	wedge.bottom_radius = 0.14
	wedge.top_radius = 0.04
	wedge.height = 0.92
	wedge.radial_segments = 5
	var shape := _shape(pieces,wedge,at+Vector2.LEFT*44,0.1,_surface(Color("db9549")))
	shape.rotation.z = PI/2
	shape.name = "Wedge"

func _hammer() -> void:
	hammer = Node3D.new()
	hammer.name = "Mallet"
	pieces.add_child(hammer)
	var handle := BoxMesh.new()
	handle.size = Vector3(0.13,0.98,0.12)
	_shape(hammer,handle,Vector2(640,406),0.0,_surface(Color("874b29")))
	for i in 3:
		var head := CylinderMesh.new()
		head.top_radius = 0.18 if i == 1 else 0.21
		head.bottom_radius = head.top_radius
		head.height = 0.48 if i == 1 else 0.085
		head.radial_segments = 8
		var material := _surface(Color("586466") if i == 1 else Color("b7aa80"),true)
		var section := _shape(hammer,head,Vector2(640+(i-1)*27,360),0,material)
		section.rotation.z = PI/2

func _move_hammer(bench) -> void:
	var at: Vector2 = bench.pointer
	if bench.kind == 1:
		var path: PackedVector2Array = bench.stroke()
		at = Geometry2D.get_closest_point_to_segment(at,path[0],path[1]) if bench.rubbing else path[0]
		at += Vector2(32,0)
	elif Rect2(140,193,1010,337).has_point(at):
		at += Vector2(26,-24)
	else:
		at = Vector2(1120,400)
	if bench.spark_time > 0.16:
		at = at.lerp(bench.spark_origin + Vector2(29,0),(bench.spark_time-0.16)/0.16)
	if hammer.position.is_equal_approx(_at(at,1.35)): return
	hammer.position = _at(at,1.35)
	hammer.rotation.z = 0 if bench.kind == 1 else 0.72
	render_target_update_mode = SubViewport.UPDATE_ONCE

func _cover_part(mesh: MeshInstance3D, material: Material) -> void:
	# Godot can still query a hidden surface material when freeing a shared mesh instance.
	for i in mesh.get_surface_override_material_count():
		if mesh.get_surface_override_material(i): mesh.set_surface_override_material(i,null)
	mesh.material_override = material

func _workpiece(item: Dictionary, bench) -> void:
	var kind: int = bench.kind
	var model: Node3D = Models.build_item(item)
	model.name = "Workpiece"
	pieces.add_child(model)
	if kind != 3: model.rotation.z = -PI/2
	model.scale = Vector3.ONE * (Strokes.SCALE[kind]/100)
	model.position = _at(Strokes.ORIGIN[kind])
	var ghost := _surface(Color(0.71,0.96,0.87,0.46))
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var solid := false
	for mesh in mesh_nodes(model):
		var part := component_index(mesh.name,kind)
		if bench.stage == "assembly" and part in Strokes.PARTS[kind] and not bench.placed[part]:
			_cover_part(mesh,ghost)
			continue
		solid = true
		if kind == 0 and part == 0 and bench.stage == "forge":
			_cover_part(mesh,_surface(Color("ee7629"),true,0.55))
		if kind == 2 and part == 0:
			_cover_part(mesh,_surface(Color("57fdea"),true,1.3 if bench.stage == "ready" else 0.4))
	if solid: rendered_parts += 1
	if kind == 1 and bench.stage == "forge": _axe_wedge(bench)
	if kind == 3:
		for i in 3:
			if bench.hits[i]: _disk(pieces,Strokes.RIVETS[i],7,0.44,_surface(Color("d9af66"),true),8)

func _tray_part(item: Dictionary, bench, part: int) -> void:
	var model: Node3D = Models.build_item(item)
	var count := 0
	for mesh in mesh_nodes(model):
		mesh.visible = component_index(mesh.name,bench.kind) == part
		if mesh.visible:
			count += 1
			if bench.kind == 2: _cover_part(mesh,_surface(Color("3becdc"),true,0.6))
	var container := Node3D.new()
	container.name = "Component%d" % part
	pieces.add_child(container)
	container.add_child(model)
	if bench.kind != 3: model.rotation.z = -PI/2
	var bounds := bounds_visible(model)
	if bench.kind != 3: bounds = Transform3D(Basis(Vector3.BACK,-PI/2),Vector3.ZERO) * bounds
	var target: Rect2 = bench.tray(part).grow(-8)
	target.size.y -= 21
	var factor := minf(target.size.x/maxf(0.01,bounds.size.x),target.size.y/maxf(0.01,bounds.size.y))/100.0
	container.scale = Vector3.ONE * factor
	model.position = -bounds.get_center()
	container.position = _at(target.get_center(),1.0)
	loose[part] = container
	if count > 0: rendered_parts += 1

func _samples(bench) -> void:
	var choices: Array = bench.samples()
	for i in choices.size():
		var key: String = choices[i]
		var center: Vector2 = bench.sample_rect(i).get_center() - Vector2(76,0)
		var bar := BoxMesh.new()
		bar.size = Vector3(0.33,0.135,0.11)
		var color: Color = Models.STOCK_COLORS.get(key,Color("9b643a"))
		var sample := _shape(pieces,bar,center,1.0,_surface(color,key == "fine_steel"))
		sample.rotation_degrees = Vector3(22,-23,14)

func sync(bench) -> void:
	if not world: return
	var next_signature := str([bench.kind,bench.quality,bench.processing,bench.stock_material,bench.samples(),bench.stage,bench.placed,bench.hits,bench.patches.size()])
	if next_signature != signature:
		signature = next_signature
		if pieces:
			world.remove_child(pieces)
			pieces.queue_free()
		pieces = Node3D.new()
		world.add_child(pieces)
		rendered_parts = 0
		loose.clear()
		hammer = null
		var item := {"kind":bench.kind,"quality":bench.quality,"processing":bench.processing}
		if bench.stock_material != "": item.material_id = bench.stock_material
		if bench.kind == 2: _rune_table(bench)
		_workpiece(item,bench)
		if bench.stage == "forge" and bench.kind != 2: _hammer()
		if bench.stage == "assembly":
			_samples(bench)
			for i in Strokes.PARTS[bench.kind]:
				if not bench.placed[i]: _tray_part(item,bench,i)
		render_target_update_mode = SubViewport.UPDATE_ONCE
	if hammer: _move_hammer(bench)
	for i in loose:
		var target: Vector2 = bench.tray(i).get_center() - Vector2(0,10.5)
		if bench.dragging and i == bench.selected_part: target = bench.pointer
		if not loose[i].position.is_equal_approx(_at(target,1.0)):
			loose[i].position = _at(target,1.0)
			render_target_update_mode = SubViewport.UPDATE_ONCE
