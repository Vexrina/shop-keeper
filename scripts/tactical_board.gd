extends PanelContainer
const Rules = preload("res://scripts/tactical_rules.gd")
const Models = preload("res://scripts/model_stage.gd")

signal changed()
signal finished(result: Dictionary)
signal save_requested()

var battle: Dictionary
var status := Label.new()
var choices := VBoxContainer.new()
var viewport := SubViewport.new()
var pieces := Node3D.new()

func bind(state: Dictionary) -> void:
	battle = state
	if is_node_ready(): refresh()

func _ready() -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("e4d0a6")
	for edge in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: paper.set_content_margin(edge,16)
	add_theme_stylebox_override("panel",paper)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation",16)
	add_child(layout)
	var screen := SubViewportContainer.new()
	layout.add_child(screen)
	screen.stretch = true
	screen.custom_minimum_size = Vector2(280,300)
	screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen.add_child(viewport)
	viewport.own_world_3d = true
	viewport.add_child(pieces)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	var center := Vector3(Rules.width(battle)-1,0,Rules.rows(battle).size()-1)*0.75
	camera.position = center + Vector3(0,12,9)
	camera.look_at(center)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 14 if battle.has("layout") else 10
	var light := DirectionalLight3D.new()
	viewport.add_child(light)
	light.rotation_degrees = Vector3(-65,-25,0)
	light.light_energy = 1.5
	var side := VBoxContainer.new()
	layout.add_child(side)
	side.custom_minimum_size.x = 258
	status.add_theme_color_override("font_color",Color("382b20"))
	side.add_child(status)
	side.add_child(choices)
	var save := Button.new()
	side.add_child(save)
	save.text = "Сохранить бой"
	save.pressed.connect(func(): save_requested.emit())
	refresh()

func position_for(cell: int) -> Vector3:
	return Vector3(cell % Rules.width(battle),0.36 if Rules.terrain(battle,cell) == "^" else 0.0,cell / Rules.width(battle))*1.5

func box(parent: Node3D, size_value: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size_value
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)
	return instance

func caption(parent: Node3D, value: String, height: float) -> void:
	var label := Label3D.new()
	parent.add_child(label)
	label.position.y = height
	label.text = value
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.008
	label.font_size = 34

func coord(cell: int) -> String:
	return "%s%d" % [char(65 + cell % Rules.width(battle)),1 + cell / Rules.width(battle)]

func button(title: String, action: String, cell: int = -1) -> void:
	var option := Button.new()
	choices.add_child(option)
	option.text = title
	option.pressed.connect(play.bind(action,cell))

func play(action: String, cell: int) -> void:
	if Rules.act(battle,action,cell):
		refresh()
		changed.emit()
		if battle.outcome != "": finished.emit(Rules.result(battle))

func refresh() -> void:
	for parent in [choices,pieces]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	if battle.is_empty(): return
	var active: Dictionary = battle.units[int(battle.active)]
	status.text = "Раунд %d · %s\nЗдоровье %d · Действия %d\nОбычный шаг или удар — 1 действие" % [battle.round,active.name,active.hp,battle.ap]
	var order := PackedStringArray()
	for offset in range(1,battle.units.size()):
		var upcoming: Dictionary = battle.units[(int(battle.active)+offset) % battle.units.size()]
		if int(upcoming.hp) > 0: order.append(str(upcoming.name))
	status.text += "\nСледом: " + ", ".join(order)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if battle.has("layout"):
		status.text += "\nВысота: +1 к удару вниз. Кусты: −1 к входящему урону. Вязкая земля: шаг за 2 действия. Огонь: −2 здоровья при входе. Вода и скалы закрывают путь."
	var colors := {"^":Color("afa277"),"b":Color("466d40"),"m":Color("634837"),"~":Color("467e98"),"f":Color("da672c")}
	for cell in Rules.width(battle)*Rules.rows(battle).size():
		var ground := Rules.terrain(battle,cell)
		if ground == " ": continue
		var color := Color("#877152") if (cell % 2 == 0) else Color("#746345")
		color = colors.get(ground,color)
		if Rules.legal(battle,"move",cell):
			color = color.lightened(0.25)
			button("Шаг на " + coord(cell) + " · " + Rules.GROUND[ground] + (" · 2 ОД" if ground == "m" else ""),"move",cell)
		if Rules.legal(battle,"attack",cell):
			color = Color("#a44838")
			button("Удар по %s · %d урона" % [coord(cell),Rules.damage(battle,active,Rules.occupant(battle,cell))],"attack",cell)
		if cell == int(active.cell): color = Color("#c69546")
		var tile := box(pieces,Vector3(1.46,0.12,1.46),color)
		tile.position = position_for(cell)
		if ground == "#":
			box(tile,Vector3(0.9,1,1.1),Color.SLATE_GRAY).position.y = 0.52
		elif ground == "b":
			for x in [-0.40,0.40]:
				box(tile,Vector3(0.42,0.46,0.56),Color("527748")).position = Vector3(x,0.24,0.34)
		elif ground == "f":
			for x in [-0.38,0.38]:
				var flame := box(tile,Vector3(0.18,0.48,0.18),Color("ffb747"))
				flame.position = Vector3(x,0.26,0.32)
				flame.rotation.z = x * 0.6
		if Rules.walkable(battle,cell) and Rules.occupant(battle,cell).is_empty():
			caption(tile,coord(cell),0.18)
	for unit in battle.units:
		if int(unit.hp) <= 0: continue
		var token := Node3D.new()
		pieces.add_child(token)
		token.position = position_for(unit.cell)
		if unit.enemy:
			var body := MeshInstance3D.new()
			body.mesh = CapsuleMesh.new()
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("#af4436")
			body.material_override = material
			token.add_child(body)
			body.position.y = 0.8
			body.scale *= 0.7
		else:
			token.add_child(Models.build_character(unit,unit.equipment_items))
		caption(token,"%s · %d" % [coord(unit.cell),unit.hp],1.9)
	if battle.outcome == "":
		button("Завершить ход","wait")
		button("Отступить","retreat")
