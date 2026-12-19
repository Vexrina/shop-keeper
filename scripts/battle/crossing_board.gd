extends Control

const Rules = preload("res://scripts/battle/tactical_rules.gd")
const Field = Rules.CrossingBattle
const Models = preload("res://scripts/common/model_stage.gd")
const Motion = preload("res://scripts/common/character_motion.gd")
const Spider = preload("res://scripts/battle/spider_motion.gd")
const Landscape = preload("res://scripts/battle/tactical_landscape.gd")
const TRACKS := {
	"son":Color("ffcf68"), "passenger_a":Color("78e8d9"), "passenger_b":Color("d9b5ff"),
	"cooper":Color("ffcf68"), "weaver":Color("78e8d9"), "miller":Color("d9b5ff")
}
const MARKS := {"son":"С","passenger_a":"П1","passenger_b":"П2","cooper":"Б","weaver":"Т","miller":"М"}
const COMMANDS := {"move":"Шаг","attack":"Удар","cover":"Прикрыть"}
const COLORS := {"move":Color("83f7de"),"attack":Color("ff7962"),"cover":Color("94c5ff")}
const SKINS := {
	"son":"nim","passenger_a":"vera","passenger_b":"teya","press":"ves","cut":"oswin",
	"foe_8":"ves","foe_53":"oswin","cooper":"daren","weaver":"vera","miller":"ada"
}
const GOLD := Color("ffcd70")
const SHADOW := Color("091b20cf")
const CELL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec4 tint : source_color;
void fragment() {
	vec2 dist = abs(UV - vec2(0.5));
	float edge = max(dist.x,dist.y);
	float feather = max(fwidth(edge),0.002);
	float border = smoothstep(0.482-feather,0.482+feather,edge);
	ALBEDO = tint.rgb;
	ALPHA = mix(tint.a,0.92,border);
}
"""

signal selected(command: Dictionary)
signal activate()
signal hovered(info: String)
var battle: Dictionary
var forecast: Dictionary
var selection: Dictionary
var viewport := SubViewport.new()
var camera := Camera3D.new()
var ground := Landscape.new()
var pieces := Node3D.new()
var overlay := Control.new()
var targets := {}
var highlights := {}
var surface := Shader.new()
var follow: Tween
var previous_actor := ""
var actors := {}
var animations := {}
var show_plans := false
var focus := Vector3.ZERO
var yaw := -0.31
var pitch := 0.6
var distance := 16.8
var drag_button := 0
var hover_cell := -1
var mouse_position := Vector2(-1,-1)
var enabled := true

func _ready() -> void:
	clip_contents = true
	surface.code = CELL_SHADER
	var screen := SubViewportContainer.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	screen.stretch = true
	screen.mouse_filter = MOUSE_FILTER_IGNORE
	screen.add_child(viewport)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.add_child(ground)
	viewport.add_child(pieces)
	viewport.add_child(camera)
	camera.fov = 37
	camera.near = 0.14
	camera.far = 100
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("96b7bf")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("cedcf4")
	environment.ambient_light_energy = 0.53 if gl else 0.58
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 20.0
	environment.fog_depth_end = 48.0
	environment.fog_density = 0.85
	environment.fog_light_color = Color("9bbdc5")
	camera.environment = environment
	var sun := DirectionalLight3D.new()
	viewport.add_child(sun)
	sun.rotation_degrees = Vector3(-39,-42,0)
	sun.light_energy = 0.64 if gl else 1.05
	sun.light_color = Color("ffdfb4")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.mouse_filter = MOUSE_FILTER_IGNORE
	overlay.draw.connect(draw_map)
	viewport.size_changed.connect(frame_map)

func reset_camera() -> void:
	stop_follow()
	var center := ground.location((Rules.width(battle)*Rules.rows(battle).size())/2)
	focus = Vector3(center.x-0.18,0.42,center.z+0.38)
	yaw = -0.31
	pitch = 0.54
	distance = 16.9 if Rules.width(battle) == 9 else 11.6
	if Rules.is_last_ferry(battle):
		yaw = -0.58
		pitch = 0.63
		distance = 17.5
	frame_map()

func frame_map() -> void:
	if battle.is_empty() or not camera.is_inside_tree() or viewport.size.x <= 1: return
	var eye := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	camera.position = focus + eye*distance
	camera.look_at(focus)
	ground.clear_sight(camera.position,focus)
	for cell in targets:
		var target: Button = targets[cell]
		var at := location(cell)
		var center := project(at)
		var radius := project(at+camera.basis.x*0.49).distance_to(center)
		target.size = Vector2(radius*1.52,radius*1.21).clampf(12,86).floor()
		target.position = (center-target.size*0.5).round()
		target.visible = not camera.is_position_behind(at) and Rect2(Vector2.ZERO,size).has_point(center)
	if enabled and Rect2(Vector2.ZERO,size).has_point(mouse_position): set_hover(pick(mouse_position))
	overlay.queue_redraw()

func location(cell: int) -> Vector3:
	return ground.location(cell)+Vector3.UP*0.04

func project(at: Vector3) -> Vector2:
	return camera.unproject_position(at) * size / Vector2(viewport.size)

func point(cell: int) -> Vector2:
	return project(location(cell))

func pan(offset: Vector2) -> void:
	var right := Vector3(cos(yaw),0,-sin(yaw))
	focus += right*offset.x + right.cross(Vector3.UP)*offset.y
	focus.x = clampf(focus.x,0,(Rules.width(battle)-1)*Landscape.SPACING)
	focus.z = clampf(focus.z,0,(Rules.rows(battle).size()-1)*Landscape.SPACING)

func _process(delta: float) -> void:
	if not enabled or battle.is_empty() or not is_visible_in_tree() or battle.outcome != "": return
	var turn := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var direction := Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if not direction.is_zero_approx() or turn:
		stop_follow()
		yaw += turn*delta*1.65
		pan(direction.normalized()*delta*distance*0.52)
		frame_map()
	if not animations.is_empty(): overlay.queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if battle.is_empty() or not enabled: return
	if event is InputEventMouse: mouse_position = event.position
	if event is InputEventMouseButton:
		accept_event()
		if event.pressed: stop_follow()
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
			drag_button = event.button_index if event.pressed else 0
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var closer: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
			if closer:
				var pos := local_ground(event.position,0.0)
				var offset := pos-focus
				focus += Vector3(offset.x,0,offset.z).limit_length(5.0)*0.20
			distance = clampf(distance*(0.88 if closer else 1.14),6.2,24.5)
			pan(Vector2.ZERO)
			frame_map()
		elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var cell := pick(event.position)
			if targets.has(cell): select(targets[cell].get_meta("command"))
			else: select({})
	elif event is InputEventMouseMotion:
		if drag_button == MOUSE_BUTTON_RIGHT:
			yaw -= event.relative.x*0.007
			pitch = clampf(pitch+event.relative.y*0.005,0.30,1.15)
			frame_map()
		elif drag_button == MOUSE_BUTTON_MIDDLE:
			pan(-event.relative*distance/size.y*0.7)
			frame_map()
		set_hover(pick(event.position))

func local_ground(pixel: Vector2, height: float) -> Vector3:
	var mouse := pixel*Vector2(viewport.size)/size
	var ray := camera.project_ray_normal(mouse)
	if ray.y >= -0.01: return camera.position+ray*100
	return camera.position+ray*((height-camera.position.y)/ray.y)

func pick(pixel: Vector2) -> int:
	var best := INF
	var choice := -1
	for cell in targets:
		var rect: Rect2 = targets[cell].get_rect()
		if not targets[cell].visible or not rect.has_point(pixel): continue
		var distance_to_center := rect.get_center().distance_squared_to(pixel)
		if distance_to_center < best:
			choice = cell
			best = distance_to_center
	if choice != -1: return choice
	var nearest := INF
	var hit := -1
	for id in actors:
		var feet: Vector3 = actors[id].position
		if camera.is_position_behind(feet): continue
		var head := project(feet+Vector3.UP*1.44)
		var base := project(feet)
		var closest := Geometry2D.get_closest_point_to_segment(pixel,base,head)
		var depth := camera.position.distance_to(feet)
		if pixel.distance_to(closest) < maxf(10,base.distance_to(head)*0.21) and depth < nearest:
			nearest = depth
			hit = actors[id].get_meta("cell")
	if hit >= 0: return hit
	for height in [0.54,0.09,0.0]:
		var place := local_ground(pixel,height) / Landscape.SPACING
		var x := roundi(place.x)
		var z := roundi(place.z)
		if x < 0 or x >= Rules.width(battle) or z < 0 or z >= Rules.rows(battle).size(): continue
		var cell := z*Rules.width(battle)+x
		if is_equal_approx(ground.location(cell).y,height): return cell
	return -1

func terrain_name(cell: int) -> String:
	var terrain := Rules.terrain(battle,cell)
	if terrain == "T" and battle.get("tools_carrier","") != "": terrain = "l"
	return Rules.GROUND.get(terrain,"")

func set_hover(cell: int) -> void:
	if hover_cell == cell: return
	hover_cell = cell
	tint_cells()
	var info := ""
	if cell >= 0:
		var occupant := Rules.occupant(battle,cell)
		if targets.has(cell):
			var cmd: Dictionary = targets[cell].get_meta("command")
			info = "%s  ·  %d ОД" % [COMMANDS[cmd.action],cmd.cost]
			if cmd.damage > 0: info += "  ·  −%d зд." % cmd.damage
		if not occupant.is_empty():
			info = str(occupant.name)+"  ·  %d зд." % occupant.hp + ("    "+info if not info.is_empty() else "")
			for order in forecast.get("enemies",[]):
				if order.id == occupant.id: info += "  ·  " + order.intent
		elif info.is_empty(): info = terrain_name(cell)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if targets.has(cell) else CURSOR_ARROW
	hovered.emit(info)
	overlay.queue_redraw()

func select(command: Dictionary) -> void:
	if not enabled: return
	if not command.is_empty() and command == selection:
		activate.emit()
		return
	selection = command
	tint_cells()
	overlay.queue_redraw()
	selected.emit(command)

func clear_highlights() -> void:
	for highlight in highlights.values(): highlight.queue_free()
	highlights.clear()

func show_turn(state: Dictionary, plans: Dictionary, commands: Array) -> void:
	battle = state
	forecast = plans
	selection = {}
	hover_cell = -1
	drag_button = 0
	if ground.battle.is_empty():
		ground.build(state)
		reset_camera()
	if ground.chest: ground.chest.visible = battle.tools_carrier == ""
	sync_pieces()
	clear_highlights()
	for child in targets.values():
		overlay.remove_child(child)
		child.queue_free()
	targets.clear()
	for command in commands:
		if command.action not in COMMANDS: continue
		var target := Button.new()
		target.flat = true
		target.mouse_filter = MOUSE_FILTER_IGNORE
		target.focus_mode = FOCUS_NONE
		target.accessibility_name = "%s · %s · %d ОД" % [COMMANDS[command.action],terrain_name(command.cell),command.cost]
		target.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for style in ["normal","hover","pressed","focus"]:
			target.add_theme_stylebox_override(style,StyleBoxEmpty.new())
		overlay.add_child(target)
		target.set_meta("command",command)
		target.pressed.connect(select.bind(command))

		targets[command.cell] = target
		var marker := MeshInstance3D.new()
		marker.mesh = PlaneMesh.new()
		marker.mesh.size = Vector2(1.54,1.54)
		marker.position = location(command.cell)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = surface
		marker.material_override = material
		ground.add_child(marker)
		highlights[command.cell] = marker
	tint_cells()
	frame_map()
	var actor: Dictionary = battle.units[int(battle.active)]
	if previous_actor != "" and previous_actor != actor.id:
		keep_in_view(actor.cell)
	previous_actor = actor.id

func stop_follow() -> void:
	if follow: follow.kill()
	follow = null

func keep_in_view(cell: int) -> void:
	stop_follow()
	if size.x <= 140 or size.y <= 193 or viewport.size.x <= 1: return
	var target := location(cell)
	var frame := Rect2(Vector2(70,80),size-Vector2(140,193))
	if not camera.is_position_behind(target) and frame.has_point(project(target)) and frame.has_point(project(target + Vector3.UP*1.9)): return
	follow = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	follow.tween_method(follow_actor,focus,target+Vector3.UP*0.68,0.28)

func follow_actor(at: Vector3) -> void:
	focus = at
	frame_map()

func tint_cells() -> void:
	for cell in highlights:
		var command: Dictionary = targets[cell].get_meta("command")
		var chosen: bool = selection.get("cell") == cell
		var tint := Color(GOLD if chosen else COLORS[command.action],0.35 if chosen or hover_cell == cell else 0.115)
		highlights[cell].material_override.set_shader_parameter("tint",tint)

func create_actor(unit: Dictionary) -> Node3D:
	var id: String = unit.id
	var enemy: bool = unit.enemy
	if enemy and unit.name == Rules.SPIDER:
		var spider := Node3D.new()
		spider.name = "Actor_"+id
		spider.rotation.y = -1.17
		pieces.add_child(spider)
		Spider.new().bind(spider)
		return spider
	var traveller := TRACKS.has(id)
	var person := {"id":SKINS.get(id,id)}
	var gear: Array = unit.get("equipment_items",[])
	if enemy: gear = [{"id":-3,"type_id":"axe" if id == "press" else "sword"}]
	var model := Models.build_character(person,gear)
	model.name = "Actor_"+id
	pieces.add_child(model)
	var bounds := Models.model_bounds(model)
	model.scale *= (1.58 if traveller else 1.86)/maxf(0.5,bounds.size.y)
	if enemy:
		var uniform := model.find_child("Uniform",true,false) as MeshInstance3D
		if uniform:
			var red := StandardMaterial3D.new()
			red.albedo_color = Color("a32925")
			uniform.material_override = red
		model.add_child(Models.load_model(Models.MODEL_ROOT+"patrol.glb"))
	elif traveller:
		ground.post(model,Vector3(0,1.37,0),0.23,0.105,TRACKS[id],0.87,10)
	model.rotation.y = -1.17 if enemy else (1.13 if traveller else 0.9)
	Motion.new().bind(model)
	return model

func sync_pieces() -> void:
	var all: Array = battle.units + battle.get("travellers",{}).values()
	for unit in all:
		var id: String = unit.id
		if animations.has(id):
			animations[id].kill()
			animations.erase(id)
		if int(unit.hp) <= 0:
			if actors.has(id):
				var casualty: Node3D = actors[id]
				var fall := casualty.create_tween()
				fall.tween_property(casualty,"rotation:x",-1.33,0.23).set_delay(0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				fall.tween_callback(casualty.queue_free)
				actors.erase(id)
			continue
		var cell := int(unit.cell)
		var pos := location(cell)
		var aboard := TRACKS.has(id) and cell == Field.FERRY
		if aboard:
			pos.z += (Field.traveller_ids(battle).find(id)-1)*0.87
			pos.x += 0.43
		if not actors.has(id):
			actors[id] = create_actor(unit)
			actors[id].position = pos
			actors[id].set_meta("hp",unit.hp)
		var actor: Node3D = actors[id]
		var rig: Motion = actor.get_node("Motion")
		rig.set_guard(unit.has("covering"),not actor.has_meta("cell"))
		var previous: int = actor.get_meta("cell",cell)
		actor.set_meta("cell",cell)
		if aboard: actor.rotation.y = -0.75
		if previous == cell:
			actor.position = pos
			continue
		var path := [cell]
		if id == previous_actor and targets.has(cell):
			var command: Dictionary = targets[cell].get_meta("command")
			if command.action == "move": path = command.path
		var tween := actor.create_tween()
		animations[id] = tween
		var from := location(previous)
		for step in path:
			var dest := pos if step == cell else location(step)
			tween.tween_method(walk_step.bind(actor,rig,from,dest),0.0,1.0,0.22)
			from = dest
		if aboard: tween.tween_property(actor,"rotation:y",-0.75,0.12)
		tween.finished.connect(func(): animations.erase(id); overlay.queue_redraw())

func walk_step(progress: float, actor: Node3D, rig: Motion, from: Vector3, dest: Vector3) -> void:
	var direction := dest-from
	actor.rotation.y = atan2(direction.x,direction.z)
	actor.position = from.lerp(dest,progress)+Vector3.UP*0.018*absf(sin(progress*TAU))
	rig.walk(progress*TAU)

func show_hit(id: String, loss: int) -> void:
	if not actors.has(id): return
	var sign := Label3D.new()
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.fixed_size = true
	sign.no_depth_test = true
	sign.pixel_size = 0.0015
	sign.modulate = Color("ffaf87")
	sign.outline_size = 10
	sign.font_size = 32
	sign.text = "−%d" % loss
	var struck: Node3D = actors[id]
	sign.position = struck.position + Vector3.UP*2.15
	sign.hide()
	pieces.add_child(sign)
	var tween := sign.create_tween()
	tween.tween_callback(func():
		if is_instance_valid(struck): sign.position = struck.position + Vector3.UP*2.15
		sign.show()).set_delay(0.13)
	tween.tween_property(sign,"position:y",0.74,1.1).as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(sign,"modulate:a",0.0,0.42).set_delay(0.68)
	tween.parallel().tween_property(sign,"outline_modulate:a",0.0,0.42).set_delay(0.68)
	tween.tween_callback(sign.queue_free)

func play_strikes(strikes: Array) -> void:
	for strike in strikes:
		var target := location(strike.to)
		if strike.blocked and actors.has(strike.receiver) and not animations.has(strike.receiver):
			target = intercept(strike.receiver,location(strike.from),target)
		attack_motion(strike.attacker,target,strike.blocked)
		if not actors.has(strike.receiver): continue
		var rig: Motion = actors[strike.receiver].get_node("Motion")
		rig.react(strike.blocked,0.13)

func intercept(id: String, source: Vector3, target: Vector3) -> Vector3:
	var guard: Node3D = actors[id]
	var origin := guard.position
	var side := (target-source).cross(Vector3.UP).normalized()
	if (origin-target).dot(side) < 0: side = -side
	var stop := target + side*0.62
	var direction := source-stop
	guard.rotation.y = atan2(direction.x,direction.z)
	var motion := guard.create_tween()
	animations[id] = motion
	motion.tween_property(guard,"position",stop,0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	motion.tween_property(guard,"position",origin,0.18).set_delay(0.04)
	motion.finished.connect(func(): animations.erase(id); overlay.queue_redraw())
	return stop

func attack_motion(id: String, target: Vector3, blocked: bool) -> void:
	if not actors.has(id): return
	var actor: Node3D = actors[id]
	var rig: Motion = actor.get_node("Motion")
	var origin := actor.position
	var direction := origin.direction_to(target)
	actor.rotation.y = atan2(direction.x,direction.z)
	var motion := actor.create_tween()
	animations[id] = motion
	motion.tween_method(rig.attack,0.0,0.6,0.15)
	var reach := 0.48 if not blocked else (0.25 if rig.axe else 0.02)
	motion.parallel().tween_property(actor,"position",origin+direction*reach,0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.tween_method(rig.attack,0.6,1.0,0.13)
	motion.parallel().tween_property(actor,"position",origin,0.13)
	motion.finished.connect(func(): animations.erase(id); overlay.queue_redraw())

func ring(pos: Vector3, color: Color, radius: float, width: float) -> void:
	var points := PackedVector2Array()
	for i in 33:
		var a := i*TAU/32
		points.append(project(pos+Vector3(cos(a),0,sin(a))*radius))
	overlay.draw_polyline(points,SHADOW,width+2.0,true)
	overlay.draw_polyline(points,color,width,true)

func arrow(a: Vector2, b: Vector2, color: Color) -> void:
	if a.distance_to(b) < 3: return
	var tip := a.lerp(b,0.74)
	var back := b.direction_to(a)*10
	overlay.draw_line(a,b,SHADOW,5,true)
	overlay.draw_line(a,b,color,2.4,true)
	for angle in [-0.6,0.6]:
		overlay.draw_line(tip,tip+back.rotated(angle),color,2.6,true)

func draw_tracks() -> void:
	for id in forecast.get("travellers",{}):
		var plan: Dictionary = forecast.travellers[id]
		if not show_plans and int(plan.cell) != hover_cell: continue
		var lane := Vector2(4,4) * (Field.traveller_ids(battle).find(id)-1)
		var a := point(plan.cell) + lane
		for dest in plan.path:
			var b := point(dest) + lane
			if dest == plan.next: arrow(a,b,TRACKS[id])
			else: overlay.draw_dashed_line(a,b,TRACKS[id],2,5)
			a = b
	for order in forecast.get("enemies",[]):
		if not actors.has(order.id): continue
		var origin: int = actors[order.id].get_meta("cell")
		if show_plans or hover_cell in [origin,order.cell]:
			arrow(point(origin),point(order.cell),COLORS.attack)

func draw_map() -> void:
	if battle.is_empty() or battle.outcome != "": return
	draw_tracks()
	var active: Dictionary = battle.units[int(battle.active)]
	if not selection.is_empty():
		var a := point(active.cell)
		for cell in selection.path:
			arrow(a,point(cell),GOLD)
			a = point(cell)
	for unit in battle.units + battle.get("travellers",{}).values():
		var id: String = unit.id
		if not actors.has(id): continue
		var pos: Vector3 = actors[id].position
		if camera.is_position_behind(pos): continue
		var current: bool = id == active.id
		var traveller := TRACKS.has(id)
		var color: Color = TRACKS.get(id,COLORS.attack if unit.enemy else COLORS.move)
		var at := project(pos+Vector3.UP*(1.85 if traveller else 2.08))
		if current:
			ring(pos,GOLD,0.62,3.0)
			overlay.draw_colored_polygon(PackedVector2Array([at+Vector2(-7,-12),at+Vector2(7,-12),at+Vector2(0,-3)]),GOLD)
		elif traveller:
			if unit.cell != Field.FERRY:
				if Rules.is_last_ferry(battle):
					overlay.draw_circle(at,10,SHADOW)
					overlay.draw_string(get_theme_default_font(),at+Vector2(-10,5),MARKS[id],HORIZONTAL_ALIGNMENT_CENTER,20,14,color)
				else:
					overlay.draw_circle(at,6,SHADOW)
					overlay.draw_circle(at,4.0,color)
		else:
			var bar := Rect2(at-Vector2(17,2),Vector2(34,5))
			overlay.draw_rect(bar.grow(1.5),SHADOW)
			bar.size.x *= clampf(float(unit.hp)/maxf(1,actors[id].get_meta("hp")),0,1)
			overlay.draw_rect(bar,color)
		if unit.has("covering") and actors.has(unit.covering):
			overlay.draw_line(point(unit.cell),project(actors[unit.covering].position),COLORS.cover,3.0,true)
			ring(actors[unit.covering].position,COLORS.cover,0.53,2.5)
	if Rules.is_crossing(battle):
		if Rules.is_last_ferry(battle) and not Rules.LastFerry.guided(battle,Field.ROPE):
			ring(location(Field.ROPE),GOLD,0.68,3.0)
		var rope := project(location(Field.ROPE)+Vector3(0.47,1.05,0))
		var diamond := PackedVector2Array([rope+Vector2.UP*8,rope+Vector2.RIGHT*6,rope+Vector2.DOWN*8,rope+Vector2.LEFT*6,rope+Vector2.UP*8])
		overlay.draw_polyline(diamond,SHADOW,5,true)
		overlay.draw_polyline(diamond,GOLD,2.3,true)
