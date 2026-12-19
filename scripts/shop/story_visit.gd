extends Control

const Stage = preload("res://scripts/shop/story_stage.gd")
const Dialogue = preload("res://scripts/npc/counter_dialogue.gd")

var stage := Stage.new()
var dialogue := Dialogue.new()
var answers := {}
var ui
var knife_id := ""
var job_id := ""
var strikes := 0
var hint: Label
var dragging := false
var progress := 0.0
var finished := false

func present(host) -> void:
	ui = host
	name = "StoryVisit"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene: Dictionary = ui.game.story_scene()
	add_child(stage)
	stage.setup(scene,str(ui.game.story.get("mark","")))
	add_child(dialogue)
	dialogue.say(scene.speaker,scene.line)
	var heading := dialogue.note(scene.title,Dialogue.AMBER)
	heading.add_theme_font_size_override("font_size",22)
	for choice in scene.choices:
		var id := str(choice.id)
		var reason := str(choice.get("reason",""))
		if reason.is_empty(): answers[id] = true
		if id in ["horseshoe","sickle","clue"]:
			job_id = id
			dialogue.note(choice.label,Dialogue.IVORY)
			hint = dialogue.note(_prompt())
			continue
		if scene.object == "knife" and choice == scene.choices.front():
			if reason.is_empty():
				knife_id = id
				dialogue.note(choice.label,Dialogue.IVORY)
				dialogue.note("Зажмите ЛКМ на камне и ведите до острия.")
			else:
				dialogue.note(reason,Dialogue.AMBER)
			continue
		var button := dialogue.choice(choice.label,_choose.bind(id),reason)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if stage.samples.has(id):
			button.mouse_entered.connect(stage.highlight.bind(id))
			button.mouse_exited.connect(stage.highlight.bind(""))
	dialogue.choice("Вернуться в лавку",ui.close_modal)

func _choose(id: String) -> void:
	if finished or not answers.has(id): return
	finished = true
	ui.story_choice(id)

func _draw() -> void:
	if not stage.is_inside_tree(): return
	draw_texture_rect(stage.get_texture(),Rect2(Vector2.ZERO,size),false)
	draw_set_transform(Vector2.ZERO,0,size/Vector2(stage.size))
	if job_id in ["horseshoe","sickle"] and not finished:
		var target := stage.job_position(job_id,strikes)
		draw_arc(target,20,0,TAU,48,Color("141011"),5,true)
		draw_arc(target,20,0,TAU,48,Dialogue.AMBER,3,true)
	if knife_id.is_empty(): return
	var a := stage.edge_position(0)
	var b := stage.edge_position(1)
	var at := a.lerp(b,progress)
	draw_line(a,at,Color("d9ffff"),3,true)
	draw_dashed_line(at,b,Dialogue.AMBER,3,9,true,true)
	draw_polyline(PackedVector2Array([b+Vector2(-12,-7),b,b+Vector2(-12,7)]),Dialogue.AMBER,3,true)

func edge_position(fraction: float) -> Vector2:
	return get_global_transform_with_canvas() * (stage.edge_position(fraction)*size/Vector2(stage.size))

func job_position() -> Vector2:
	return get_global_transform_with_canvas() * (stage.job_position(job_id,strikes)*size/Vector2(stage.size))

func _prompt() -> String:
	if job_id == "clue": return "Укажите оттиск на прилавке · 1 ч"
	var action: String = "Ударьте по метке" if job_id == "horseshoe" else ["Насадите рукоять","Закрепите заклёпку","Подведите кромку"][strikes]
	return "%s · ЛКМ · %d/3" % [action,strikes+1]

func _input(event: InputEvent) -> void:
	if finished or not event is InputEventMouse: return
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse()*event.position
	point = point*Vector2(stage.size)/size
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if click and job_id in ["horseshoe","sickle"] and point.distance_to(stage.job_position(job_id,strikes)) <= 27:
		get_viewport().set_input_as_handled()
		ui.play_sound("hammer" if job_id == "horseshoe" else ["place","hammer","polish"][strikes])
		strikes += 1
		if strikes == 3:
			_choose(job_id)
		else:
			stage.work(job_id,strikes)
			hint.text = _prompt()
			queue_redraw()
		return
	if not stage.samples.is_empty() and point.x < 790:
		var id := stage.sample_at(point)
		stage.highlight(id)
		if click and job_id == "clue" and id in ["original","other"]:
			get_viewport().set_input_as_handled()
			hint.text = "Здесь одна насечка. Это ваше клеймо." if id == "original" else "Насечки верные, но знак чужой."
			return
		if click and answers.has(id):
			get_viewport().set_input_as_handled()
			_choose(id)
			return
	if knife_id.is_empty(): return
	var a := stage.edge_position(0)
	var b := stage.edge_position(1)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed and point.distance_to(a.lerp(b,progress)) <= 43
		if dragging: get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and dragging:
		if absf(point.y-a.y) > 48:
			dragging = false
			return
		get_viewport().set_input_as_handled()
		progress = clampf((point.x-a.x)/(b.x-a.x),0.0,1.0)
		stage.sharpen(progress)
		queue_redraw()
		if progress >= 0.97: _choose(knife_id)
