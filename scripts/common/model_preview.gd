extends Control
## Isolated live 3D studio, shared by inventory and persistent resident cards.

const Stage = preload("res://scripts/common/model_stage.gd")
var scene_path: String = ""
var person: Dictionary = {}:
	set(value):
		person = value
		request_rebuild()
var equipment: Array = []:
	set(value):
		equipment = value
		request_rebuild()
var item: Dictionary = {}:
	set(value):
		item = value
		request_rebuild()
var viewport: SubViewport
var model: Node3D
var camera: Camera3D
var pending: bool = false
var last_dimensions := Vector2i.ZERO
var last_visible: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.name = "ModelViewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.01
	camera.far = 40
	viewport.add_child(camera)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0,0,0,0)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("bac6d3")
	settings.ambient_light_energy = 0.65
	environment.environment = settings
	viewport.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35,-35,0)
	key.light_color = Color("ffe2b7")
	key.light_energy = 1.6
	viewport.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15,135,0)
	fill.light_color = Color("b6c8df")
	fill.light_energy = 0.65
	viewport.add_child(fill)
	resized.connect(update_dimensions)
	update_dimensions()
	rebuild()

func request_rebuild() -> void:
	if not is_inside_tree() or pending: return
	pending = true
	call_deferred("rebuild")

func rebuild() -> void:
	pending = false
	if not viewport or not is_inside_tree() or is_queued_for_deletion(): return
	if is_instance_valid(model):
		viewport.remove_child(model)
		model.queue_free()
	if not scene_path.is_empty(): model = Stage.load_model(scene_path)
	else: model = Stage.build_item(item) if not item.is_empty() else Stage.build_character(person,equipment)
	viewport.add_child(model)
	frame_model()
	request_render()

func frame_model() -> void:
	if not is_instance_valid(model) or not camera: return
	var bounds: AABB = Stage.model_bounds(model)
	var center: Vector3 = bounds.get_center()
	var aspect: float = float(maxi(1,viewport.size.x)) / float(maxi(1,viewport.size.y))
	camera.size = maxf(bounds.size.y * 1.16, maxf(bounds.size.x,bounds.size.z) * 1.35 / aspect)
	camera.size = maxf(camera.size,0.2)
	camera.position = center + Vector3(0.8,0.25,4.0) if not item.is_empty() else center + Vector3(1.0,0.18,4.0)
	if not scene_path.is_empty():
		camera.position = center + Vector3(8,9,12)
		camera.size = maxf(bounds.size.y,bounds.size.z)*1.25
	camera.look_at(center,Vector3.UP)
	camera.current = true

func update_dimensions() -> void:
	if not viewport: return
	var scale_factor: float = minf(1.5,512.0 / maxf(1,maxf(size.x,size.y)))
	var dimensions := Vector2i(maxi(16,int(size.x*scale_factor)),maxi(16,int(size.y*scale_factor)))
	if dimensions == last_dimensions: return
	last_dimensions = dimensions
	viewport.size = dimensions
	frame_model()
	request_render()

func request_render() -> void:
	if not viewport: return
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if preview_visible() else SubViewport.UPDATE_DISABLED
	queue_redraw()

func preview_visible() -> bool:
	if not is_visible_in_tree(): return false
	var rectangle: Rect2 = get_global_rect()
	var ancestor: Node = get_parent()
	while ancestor:
		if ancestor is ScrollContainer and not rectangle.intersects(ancestor.get_global_rect()): return false
		ancestor = ancestor.get_parent()
	return true

func _process(_delta: float) -> void:
	var visible_now: bool = preview_visible()
	if last_visible != visible_now:
		last_visible = visible_now
		request_render()

func _draw() -> void:
	if viewport: draw_texture_rect(viewport.get_texture(),Rect2(Vector2.ZERO,size),false)
