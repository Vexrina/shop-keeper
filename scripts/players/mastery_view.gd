extends Control

const State = preload("res://scripts/campaign/campaign_state.gd")
const Palette = preload("res://scripts/common/map_theme.gd")
const Assistant = preload("res://scripts/npc/apprentice_panel.gd")
const Preview = preload("res://scripts/common/model_preview.gd")
const GOAL_TIPS := {
	"Ремесло":"Изготовьте изделие по новому рецепту или нового качества.",
	"Заказы":"Сдайте заказ на доске или через J.",
	"Отношения":"Выполните заказ для одного горожанина."
}

func present(ui) -> void:
	name = "Mastery"
	theme = Palette.create()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.position = Vector2(704,32)
	frame.size = Vector2(542,656)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("101e1cef")
	style.set_content_margin_all(24)
	frame.add_theme_stylebox_override("panel",style)
	add_child(frame)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",12)
	frame.add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	var apprentice: bool = ui.modal == "apprentice"
	line(top,"Подмастерье" if apprentice else "Мастерство кузнеца",26,Palette.GOLD)
	ui.button(top,"Закрыть  ×",ui.close_modal)
	var game = ui.game
	if apprentice:
		var actor := Preview.new()
		actor.person = game.character("nim")
		actor.equipment = game.equipment_items("nim")
		actor.size_flags_vertical = SIZE_EXPAND_FILL
		body.add_child(actor)
		Assistant.populate(body,game,func(): ui.act(str(game.journal.front())))
		ui.button(body,"Мастерство кузнеца  ·  K",ui.trigger.bind("upgrade"))
	else:
		level_track(body,ui)
		if not game.crates.is_empty():
			var part: Dictionary = State.Workshop.FITTINGS[game.crates.front()]
			ui.button(body,"%s · найти ящик %s" % [part.name,part.place],ui.fitting_market)
		else:
			var products := PackedStringArray()
			for id in State.Workshop.FITTINGS:
				if not game.workstations[id]: products.append(State.Workshop.FITTINGS[id].product.to_lower())
			if not products.is_empty(): ui.button(body,"Оснащение на рынке · " + " и ".join(products),ui.fitting_market)
		armor(body,ui)
		var gap := Control.new()
		gap.size_flags_vertical = SIZE_EXPAND_FILL
		body.add_child(gap)
		ui.button(body,"Подмастерье  ·  Ним",ui.trigger.bind("apprentice"))
	resized.connect(fit)
	fit()

func fit() -> void:
	get_child(0).scale = size / Vector2(1280,720)
	get_child(0).position = Vector2(704,32) * get_child(0).scale

func line(parent: Control, text: String, height := 17, color := Palette.IVORY) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",height)
	label.add_theme_color_override("font_color",color)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func level_track(body: VBoxContainer, ui) -> void:
	var game = ui.game
	line(body,"Уровень %d из %d      ·      %d золота" % [game.level,State.MAX_QUALITY,game.gold],19)
	var track := HBoxContainer.new()
	track.add_theme_constant_override("separation",8)
	body.add_child(track)
	var sample_kind := int(game.available_recipes().front())
	for i in State.MAX_QUALITY:
		var tier := VBoxContainer.new()
		tier.size_flags_horizontal = SIZE_EXPAND_FILL
		track.add_child(tier)
		var tint := Palette.GOLD if i+1 == game.level else (Palette.SAGE if i < game.level else Color("96a99f"))
		var bar := ColorRect.new()
		bar.custom_minimum_size.y = 5
		bar.color = tint
		tier.add_child(bar)
		line(tier,"Q%d" % (i+1),28,tint).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var recipe: Dictionary = State.RECIPES[sample_kind]
		var stats: Dictionary = game.craft_plan(sample_kind,i)
		var sample := line(tier,"%s  ·  сила %d" % [recipe.name,stats.power],16,tint)
		sample.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sample.mouse_filter = MOUSE_FILTER_STOP
		sample.tooltip_text = "Железо %d    Дерево %d    %d ч" % [stats.cost.x,stats.cost.y,stats.hours]
	if game.level < State.MAX_QUALITY:
		var reason: String = game.upgrade_reason()
		var title := "Улучшить мастерскую до Q%d  ·  %d зол.  ·  %d ч" % [game.level+1,game.upgrade_cost(),State.UPGRADE_HOURS]
		ui.button(body,title,func(): ui.act(game.upgrade()),reason != "").tooltip_text = reason
		if reason != "": line(body,reason,16,Palette.CORAL).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else: line(body,"Выберите новое качество перед сборкой изделия.",16,Palette.SAGE)
	else: line(body,"Открыто высшее качество  ·  Q3",18,Palette.SAGE)

func armor(body: VBoxContainer, ui) -> void:
	var game = ui.game
	body.add_child(HSeparator.new())
	if game.workstations.armor:
		line(body,"Бронный верстак установлен",20,Palette.SAGE)
		ui.button(body,"К щитам",ui.begin_recipe.bind(3))
		return
	line(body,"Бронный верстак  ·  щиты",21,Palette.GOLD)
	var progress: Dictionary = game.armor_progress()
	for key in State.ARMOR_GOALS:
		var goal: int = State.ARMOR_GOALS[key]
		var count := mini(goal,progress[key])
		var row := HBoxContainer.new()
		body.add_child(row)
		var label := line(row,key,16)
		label.mouse_filter = MOUSE_FILTER_STOP
		label.tooltip_text = GOAL_TIPS[key]
		var color := Palette.SAGE if count == goal else Palette.GOLD
		for i in goal:
			var mark := ColorRect.new()
			mark.size_flags_vertical = SIZE_SHRINK_CENTER
			mark.custom_minimum_size = Vector2(48,6)
			mark.color = color if i < count else Color("475554")
			row.add_child(mark)
		line(row,"%d / %d" % [count,goal],16,color).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var reason: String = game.workstation_reason("armor")
	var title := "Установить бронный верстак  ·  %d зол.  ·  %d ч" % [State.ARMOR_COST,State.ARMOR_HOURS]
	ui.button(body,title,func(): ui.act(game.unlock_workstation("armor")),reason != "").tooltip_text = reason
