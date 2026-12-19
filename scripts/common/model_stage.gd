extends RefCounted
## Shared real 3D assembly. All equipment references are campaign instance IDs.

const MODEL_ROOT = "res://assets/models3d/"
const ITEM_TYPES = ["sword", "axe", "staff", "shield"]
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const LIGHT_BAND := Color("296564")
const STOCK_COLORS := {"ash":Color("d99b58"),"linden":Color("f2d89a"),"fine_steel":Color("91c9ef")}

static func type_id(item: Dictionary) -> String:
	return str(item.get("type_id", item.get("recipe_id", ITEM_TYPES[clampi(int(item.get("kind",0)),0,3)])))

static func load_model(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var resource: Resource = load(path)
		if resource is PackedScene:
			var instance: Node = resource.instantiate()
			if instance is Node3D:
				instance.set_meta("model_path",path)
				normalize_anchors(instance)
				return instance
	return Node3D.new()

static func normalize_anchors(node: Node) -> void:
	if node.has_meta("grip_id"): node.name = str(node.get_meta("grip_id"))
	elif str(node.name).begins_with("WeaponGrip"): node.name = "WeaponGrip"
	elif str(node.name).begins_with("OffhandGrip"): node.name = "OffhandGrip"
	elif str(node.name).begins_with("Hotspot_"):
		var anchor: String = str(node.name).get_slice(".",0)
		if anchor.get_slice("_",anchor.get_slice_count("_")-1).is_valid_int(): anchor = anchor.left(anchor.rfind("_"))
		node.name = anchor
	for child in node.get_children(): normalize_anchors(child)

static func build_item(item: Dictionary) -> Node3D:
	var type: String = type_id(item)
	var variant := Equipment.normalize_processing(ITEM_TYPES.find(type),item.get("visual_variant",item.get("processing","standard")))
	var path: String = MODEL_ROOT + "items/%s_%s.glb" % [type,"standard" if variant == "light" else variant]
	var model: Node3D = load_model(path)
	model.name = "Item_%s" % str(item.get("id",-1)).replace("-","n")
	model.set_meta("item_id",int(item.get("id",-1)))
	model.set_meta("type_id",type)
	model.set_meta("visual_variant",variant)
	model.set_meta("material_id",str(item.get("material_id","iron")))
	model.set_meta("quality",int(item.get("quality",0)))
	# Physical metal studs identify the instance's quality and existing title.
	var count: int = clampi(int(item.get("quality",0)),0,3)
	if str(item.get("trait","")) != "": count += 1
	for i in count:
		var mark := MeshInstance3D.new()
		mark.name = "QualityMark%d" % i
		var mesh := SphereMesh.new()
		mesh.radius = 0.012
		mesh.height = 0.024
		mesh.radial_segments = 8
		mesh.rings = 4
		mark.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("d5b66f")
		material.metallic = 0.65
		material.roughness = 0.3
		mark.material_override = material
		mark.position = Vector3((i-(count-1)*0.5)*0.04,0.267,0.056) if type == "shield" else Vector3(0,0.07+i*0.035,0.035)
		model.add_child(mark)
	if variant == "light": add_light_band(model)
	if item.get("material_id") in STOCK_COLORS: apply_stock(model,item.material_id)
	if bool(item.get("treated",false)):
		model.set_meta("salt_treated",true)
		tint_treated_metal(model)
	return model

static func apply_stock(model: Node3D, key: String) -> void:
	var metal := key == "fine_steel"
	for part in model.find_children("*","MeshInstance3D",true,false):
		var title := str(part.name)
		if metal and title not in ["Blade","AxeHead","Rim"]: continue
		if not metal and title not in ["ShieldCore","Handle"]: continue
		for i in part.mesh.get_surface_count():
			var source := part.get_active_material(i) as StandardMaterial3D
			if not source: continue
			if metal and not "Forged steel" in source.resource_name: continue
			if not metal and not "Warm oak" in source.resource_name: continue
			var surface: StandardMaterial3D = source.duplicate()
			surface.albedo_color = STOCK_COLORS[key]
			part.set_surface_override_material(i,surface)

static func add_light_band(shield: Node3D) -> void:
	var band := MeshInstance3D.new()
	band.name = "LightShieldBand"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.011
	mesh.bottom_radius = 0.011
	mesh.height = 0.4
	mesh.radial_segments = 12
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = LIGHT_BAND
	material.roughness = 0.76
	mesh.material = material
	band.mesh = mesh
	band.rotation.z = -PI/2
	band.position = Vector3(0,-0.092,0.054)
	shield.add_child(band)

static func tint_treated_metal(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count():
			var original: Material = node.get_active_material(i)
			if original is StandardMaterial3D and original.metallic > 0.3:
				var material: StandardMaterial3D = original.duplicate()
				material.albedo_color = material.albedo_color.lerp(Color("8ab6ce"),0.45)
				node.set_surface_override_material(i,material)
	for child in node.get_children(): tint_treated_metal(child)

static func grip(model: Node3D, grip_name: String, position: Vector3) -> Node3D:
	var existing: Node = model.find_child(grip_name,true,false)
	if existing is Node3D: return existing
	var attachment := Node3D.new()
	attachment.name = grip_name
	attachment.position = position
	model.add_child(attachment)
	return attachment

static func build_character(person: Dictionary, equipment: Array = []) -> Node3D:
	var id: String = str(person.get("id","mira"))
	var model: Node3D = load_model(MODEL_ROOT + "characters/" + id + ".glb")
	model.name = "Resident_" + id
	model.set_meta("character_id",id)
	model.set_meta("alive",bool(person.get("alive",true)))
	for item in equipment:
		if not item is Dictionary: continue
		var offhand: bool = type_id(item) == "shield"
		var attachment: Node3D = grip(model,"OffhandGrip" if offhand else "WeaponGrip",Vector3(-0.43 if offhand else 0.43,0.94,0.04))
		var held := build_item(item)
		if type_id(item) == "axe":
			held.rotation_degrees = Vector3(34,0,-12)
		attachment.add_child(held)
	if not bool(person.get("alive",true)):
		model.rotation.z = -0.10
		mute_materials(model)
	return model

static func mute_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance: MeshInstance3D = node
		if mesh_instance.mesh:
			for i in mesh_instance.mesh.get_surface_count():
				var original: Material = mesh_instance.get_active_material(i)
				if original is StandardMaterial3D:
					var material: StandardMaterial3D = original.duplicate()
					var shade: float = material.albedo_color.get_luminance()
					material.albedo_color = material.albedo_color.lerp(Color(shade,shade,shade),0.8).darkened(0.25)
					mesh_instance.set_surface_override_material(i,material)
	for child in node.get_children(): mute_materials(child)

static func model_bounds(model: Node3D) -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var instance: MeshInstance3D = node
			if str(instance.name).begins_with("Exterior_soil"): continue
			if instance.mesh:
				var transform: Transform3D = Transform3D.IDENTITY
				var current: Node = node
				while current != model and current is Node3D:
					transform = current.transform * transform
					current = current.get_parent()
				var box: AABB = transform * instance.get_aabb()
				bounds = box if first else bounds.merge(box)
				first = false
		for child in node.get_children(): stack.append(child)
	return AABB(Vector3(-0.4,0,-0.25),Vector3(0.8,1.8,0.5)) if first else bounds
