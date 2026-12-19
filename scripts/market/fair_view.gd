extends Control

const Stage = preload("res://scripts/market/fair_stage.gd")
const Dialogue = preload("res://scripts/npc/counter_dialogue.gd")
const Fair = preload("res://scripts/market/fair_rules.gd")
const PAGE := 3

var ui
var stage := Stage.new()
var dialogue := Dialogue.new()
var stock := []
var tags: Control
var page_button: Button
var page := 0
var finished := false

func present(host) -> void:
	ui = host
	name = "FairView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene: Dictionary = ui.game.story_scene()
	stage.buyer = scene.person
	stage.hour = ui.game.hours%24
	add_child(stage)
	add_child(dialogue)
	dialogue.say(scene.speaker,scene.line)
	var fair: Dictionary = ui.game.story.prologue.fair
	var heading := dialogue.note(scene.title,Dialogue.AMBER)
	heading.add_theme_font_size_override("font_size",22)
	dialogue.note("%s · Продано %d · +%d зол." % [ui.game.clock_text(),fair.sold,fair.earned])
	for choice in scene.choices:
		var id := str(choice.id)
		if id.begins_with("show:"):
			stock.append(ui.game.item_by_id(int(id.get_slice(":",1))))
		else:
			var button := dialogue.choice(choice.label,_choose.bind(id))
			button.name = "Fair_"+id
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not stock.is_empty():
		dialogue.note("Выберите изделие на прилавке",Dialogue.IVORY)
		tags = Control.new()
		add_child(tags)
		tags.size = Vector2(stage.size)
		tags.mouse_filter = MOUSE_FILTER_IGNORE
		resized.connect(_fit)
		_fit()
		if stock.size() > PAGE: page_button = dialogue.choice("",_next)
		_page()
	elif stage.buyer != "":
		var item := Fair.displayed(ui.game)
		stage.display([item])
		dialogue.note("№%d · %s" % [item.id,ui.game.item_name(item)],Dialogue.AMBER)
	dialogue.choice("Вернуться в лавку",ui.close_modal)

func _fit() -> void:
	tags.scale = size/Vector2(stage.size)

func _draw() -> void:
	if stage.is_inside_tree(): draw_texture_rect(stage.get_texture(),Rect2(Vector2.ZERO,size),false)

func _next() -> void:
	page = (page+1)%ceili(float(stock.size())/PAGE)
	_page()

func _page() -> void:
	for child in tags.get_children(): child.queue_free()
	var shown := stock.slice(page*PAGE,(page+1)*PAGE)
	stage.display(shown)
	if page_button: page_button.text = "Ещё изделия · %d/%d" % [page+1,ceili(float(stock.size())/PAGE)]
	for item in shown:
		var key := str(int(item.id))
		var at := stage.camera.unproject_position(stage.lots[key].position)
		var target := Button.new()
		target.name = "Fair_show_"+key
		target.flat = true
		target.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		target.position = Vector2(at.x-104,294)
		target.size = Vector2(208,279)
		target.tooltip_text = ui.game.item_name(item)
		for state in ["hover","pressed","focus"]: target.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		target.pressed.connect(_choose.bind("show:"+key))
		target.mouse_entered.connect(func(): stage.hover = key)
		target.mouse_exited.connect(func(): stage.hover = "")
		tags.add_child(target)
		var caption := Label.new()
		caption.text = "№%s · %s · Q%d" % [key,ui.game.RECIPES[int(item.kind)].name,item.quality+1]
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size",18)
		caption.add_theme_constant_override("outline_size",6)
		caption.add_theme_color_override("font_outline_color",Color("101713d9"))
		caption.add_theme_color_override("font_color",Dialogue.AMBER)
		target.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)

func _choose(id: String) -> void:
	if finished: return
	finished = true
	ui.story_choice(id)
