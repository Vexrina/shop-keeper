extends Control

signal completed(kind: int, quality: int)
signal sound_requested(kind: String)
signal draft_changed

const Stage3D = preload("res://scripts/crafting/bench_stage.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Materials = preload("res://scripts/crafting/material_rules.gd")
const Strokes = preload("res://scripts/crafting/craft_strokes.gd")
const Palette = preload("res://scripts/common/map_theme.gd")
const RECIPES = preload("res://scripts/campaign/campaign_state.gd").RECIPES
const TAKE := Rect2(501,566,278,56)
const DISCARD := Rect2(458,369,174,46)
const KEEP := Rect2(648,369,174,46)
const INK := Color("10201de6")
const MAGIC := Color("85fced")

var model_view: SubViewport
var campaign
var kind := 0
var quality := 0
var max_quality := 1
var available_recipes: Array = [0,1,2]
var processing := "standard"
var stock_material := ""
var stage := "assembly"
var placed: Array = [false,false,false]
var hits: Array = [0,0,0]
var patches: Array = []
var selected_part := -1
var pending_recipe := -1
var dragging := false
var rubbing := false
var pointer := Vector2.ZERO
var spark_time := 0.0
var spark_origin := Vector2.ZERO
var instruction := ""
var feedback := ""
var feedback_time := 0.0
var glow_time := 0.0

func _ready() -> void:
	model_view = Stage3D.new()
	add_child(model_view)
	model_view.sync(self)
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(queue_redraw)
	visibility_changed.connect(_cancel_input)
	instruction = hint()

func _cancel_input() -> void:
	dragging = false
	rubbing = false
	selected_part = -1
	pending_recipe = -1
	feedback_time = 0.0
	queue_redraw()

func work_blocker() -> String:
	return campaign.craft_reason(kind,quality,processing,stock_material) if campaign else ""

func preview() -> Dictionary:
	if campaign: return campaign.craft_plan(kind,quality,processing,stock_material)
	return Materials.stats(Materials.initial(),RECIPES[kind],quality,processing,stock_material)

func samples() -> Array:
	if not campaign: return []
	var choices := Materials.options(kind).filter(func(key): return campaign.materials.learned.has(key))
	if not choices.is_empty(): choices.push_front("")
	return choices

func sample_rect(index: int) -> Rect2:
	return Rect2(27,107+index*51,206,45)

func select_sample(key: String) -> void:
	if stage != "assembly" or pending_recipe >= 0 or key not in samples(): return
	stock_material = key
	if key == "linden": processing = "light"
	changed("place")

func local_point(value: Vector2) -> Vector2:
	return value / size * Vector2(1280,720)

func recipe_rect(index: int) -> Rect2:
	return Rect2(296 + index * 128, 24, 126, 40)

func quality_rect(index: int) -> Rect2:
	return Rect2(658 + index * 50, 79, 48, 36)

func processing_rect(index: int) -> Rect2:
	var width := 116 if kind == 3 else 174
	return Rect2(296 + index * width, 79, width-2, 36)

func select_processing(index: int) -> bool:
	var options := Equipment.processing_options(kind)
	if pending_recipe >= 0 or stage != "assembly" or index < 0 or index >= options.size(): return false
	processing = options[index]
	if not Materials.fits(kind,processing,stock_material): stock_material = ""
	changed()
	return true

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or (campaign and not campaign.battle.is_empty()): return
	if not event is InputEventKey or not event.pressed or event.echo or event.get_modifiers_mask() != 0: return
	var index: int = (event.physical_keycode if event.physical_keycode else event.keycode) - KEY_1
	if select_processing(index): get_viewport().set_input_as_handled()

func slot(index: int) -> Rect2:
	return Strokes.slot(kind, index)

func tray(index: int) -> Rect2:
	return Strokes.tray(kind, index)

func hit_position(index: int) -> Vector2:
	return Strokes.RIVETS[index] if kind == 3 else Strokes.BLADE[index]

func stroke() -> PackedVector2Array:
	return Strokes.stroke(kind, stage, hits, patches)

func rune_progress() -> int:
	match stage:
		"assembly": return -1
		"forge": return hits.count(1)
		"polish": return 6 - patches.size()
	return 6

func hint() -> String:
	match stage:
		"assembly":
			return ["Перетащите детали на их контуры", "Насадите головку на топорище", "Вставьте кристалл в навершие", "Соберите основу, обод и умбон"][kind]
		"forge":
			match kind:
				0: return "Прокуйте три метки на раскалённом клинке"
				1: return "Ведите молот по стрелке   ·   %d/3" % hits.count(1)
				3: return "Забейте заклёпки по краю щита"
		"polish":
			if kind == 0: return "Проведите оселком вдоль кромки"
			if kind == 3: return "Поверните замок за золотую рукоять по часовой стрелке"
		"ready": return ""
		"finished": return ""
	return "Ведите свет от руны к руне до кристалла"

func changed(sound := "") -> void:
	feedback_time = 0
	instruction = hint()
	if not sound.is_empty(): sound_requested.emit(sound)
	draft_changed.emit()
	queue_redraw()

func warn(value: String) -> void:
	feedback = value
	feedback_time = 1.65
	queue_redraw()

func reset_recipe(index: int) -> void:
	if index not in available_recipes or index < 0 or index >= RECIPES.size(): return
	if stage != "finished" and (stage != "assembly" or placed.has(true)):
		if index != kind:
			_cancel_input()
			pending_recipe = index
			queue_redraw()
		return
	_start_recipe(index)

func _start_recipe(index: int) -> void:
	_cancel_input()
	kind = index
	processing = Equipment.normalize_processing(kind, processing)
	stock_material = ""
	stage = "assembly"
	placed = [false,false,false]
	spark_time = 0
	hits = [0,0,0]
	patches = []
	changed()

func export_draft() -> Dictionary:
	if stage == "finished": return {}
	var points: Array = []
	for point in patches: points.append([point.x,point.y])
	var draft := {"kind":kind,"quality":quality,"processing":processing,"stage":stage,"placed":placed.duplicate(),"hits":hits.duplicate(),"patches":points}
	if stock_material != "": draft.material = stock_material
	return draft

func restore_draft(data: Dictionary) -> void:
	var index := int(data.get("kind",0))
	if index not in available_recipes or index < 0 or index >= RECIPES.size(): return
	var step := str(data.get("stage","assembly"))
	if step not in ["assembly","forge","polish","ready"]: return
	for key in ["placed","hits"]:
		if not data.get(key) is Array or data[key].size() != 3: return
	if not data.get("patches",[]) is Array: return
	var points: Array = data.get("patches",[])
	if step == "polish" and (points.is_empty() or points.size() > 3): return
	var marks: Array = []
	for point in points:
		if not point is Array or point.size() != 2: return
		if not (point[0] is int or point[0] is float) or not (point[1] is int or point[1] is float): return
		marks.append(Vector2(point[0],point[1]))
	_cancel_input()
	kind = index
	quality = clampi(int(data.get("quality",0)),0,maxi(0,max_quality-1))
	processing = Equipment.normalize_processing(kind, str(data.get("processing","standard")))
	stock_material = str(data.get("material",""))
	if stock_material not in samples() or not Materials.fits(kind,processing,stock_material): stock_material = ""
	stage = step
	placed = data.placed.duplicate()
	hits = data.hits.map(func(value): return int(value == 1))
	if kind in [1,2]:
		var count := hits.count(1)
		for i in 3: hits[i] = int(i < count)
	patches = []
	spark_time = 0
	if stage == "assembly" and _assembled():
		_begin_work()
	elif stage == "forge" and hits.count(1) == 3:
		_begin_finish()
	elif stage == "polish":
		# Старые черновики v7 хранят следы оселка. Для других инструментов важен остаток работы.
		if kind == 0:
			for mark in marks:
				var old_index := [Vector2(665,330), Vector2(775,330), Vector2(885,330)].find(mark)
				patches.append(hit_position(old_index) if old_index >= 0 else mark)
		elif kind == 1:
			stage = "forge"
			for i in 3: hits[i] = int(i < 3 - marks.size())
		else:
			patches = Strokes.finish_points(kind).slice(3 - marks.size())
	instruction = hint()
	queue_redraw()

func _assembled() -> bool:
	for i in Strokes.PARTS[kind]:
		if not placed[i]: return false
	return true

func _begin_work() -> void:
	stage = "forge"
	placed.fill(true)
	hits.fill(0)

func _begin_finish() -> void:
	patches = Strokes.finish_points(kind)
	stage = "ready" if patches.is_empty() else "polish"

func place_part(index: int, position: Vector2) -> bool:
	if stage != "assembly" or index not in Strokes.PARTS[kind] or placed[index]: return false
	if work_blocker() != "" or pending_recipe >= 0: return false
	if not slot(index).has_point(position):
		warn("Совместите деталь с подсвеченным контуром")
		return false
	placed[index] = true
	selected_part = -1
	if _assembled(): _begin_work()
	changed("place")
	return true

func _spark(position: Vector2) -> void:
	spark_origin = position
	spark_time = 0.32

func hammer(position: Vector2) -> bool:
	if stage != "forge" or kind not in [0,3] or pending_recipe >= 0 or work_blocker() != "": return false
	for i in 3:
		if not hits[i] and position.distance_to(hit_position(i)) <= 25:
			hits[i] = 1
			_spark(hit_position(i))
			if hits.count(1) == 3: _begin_finish()
			changed("hammer")
			return true
	return false

func polish(position: Vector2) -> bool:
	if kind != 0 or stage != "polish" or pending_recipe >= 0 or work_blocker() != "": return false
	var count_before := patches.size()
	patches = patches.filter(func(patch): return position.distance_to(patch) > 31)
	if count_before == patches.size(): return false
	if patches.is_empty(): stage = "ready"
	changed("polish")
	return true

func _start_stroke() -> void:
	var path := stroke()
	if path.is_empty(): return
	rubbing = pointer.distance_to(path[0]) <= (39 if kind == 1 else 28)
	if not rubbing: warn(["", "Начните с хвоста стрелки", "Начните со светящейся руны", "Потяните золотую рукоять"][kind])

func _continue_stroke() -> void:
	if work_blocker() != "":
		rubbing = false
		return
	var path := stroke()
	if path.is_empty(): return
	if not Strokes.on_path(kind, path, pointer):
		rubbing = false
		warn(["", "Ведите молот вдоль топорища", "Следуйте по световой нити", "Ведите рукоять по дуге"][kind])
		return
	if pointer.distance_to(path[1]) > (16 if kind == 3 else 25): return
	_spark(path[1])
	if stage == "forge":
		hits[hits.count(1)] = 1
		if hits.count(1) == 3: _begin_finish()
	else:
		patches.pop_front()
		if patches.is_empty(): stage = "ready"
	if kind == 1 or stage == "ready": rubbing = false
	changed(["","hammer","done","place"][kind])

func take_item() -> bool:
	if stage != "ready" or pending_recipe >= 0: return false
	if not work_blocker().is_empty():
		instruction = "Проверьте запас материалов и заберите предмет."
		draft_changed.emit()
		queue_redraw()
		return false
	stage = "finished"
	instruction = ""
	completed.emit(kind, quality)
	queue_redraw()
	return true

func _press() -> void:
	if pending_recipe >= 0:
		if DISCARD.has_point(pointer): _start_recipe(pending_recipe)
		elif KEEP.has_point(pointer): _cancel_input()
		return
	for index in RECIPES.size():
		if recipe_rect(index).has_point(pointer):
			if index not in available_recipes: warn(campaign.recipe_reason(index) if campaign else "Рецепт закрыт")
			else: reset_recipe(index)
			return
	if stage == "assembly":
		var choices := samples()
		for i in choices.size():
			if sample_rect(i).has_point(pointer):
				select_sample(choices[i])
				return
		for index in Equipment.processing_options(kind).size():
			if processing_rect(index).has_point(pointer):
				select_processing(index)
				return
		for index in max_quality:
			if quality_rect(index).has_point(pointer):
				quality = index
				changed()
				return
	if stage == "ready":
		if TAKE.has_point(pointer): take_item()
		return
	if work_blocker() != "": return
	if stage == "assembly":
		if selected_part >= 0 and slot(selected_part).has_point(pointer):
			place_part(selected_part,pointer)
			return
		for i in Strokes.PARTS[kind]:
			if tray(i).has_point(pointer) and not placed[i]:
				selected_part = i
				dragging = true
				queue_redraw()
				return
	elif stage == "forge" and kind in [0,3]: hammer(pointer)
	elif stage == "polish" and kind == 0:
		rubbing = true
		polish(pointer)
	else: _start_stroke()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var previous := pointer
		pointer = local_point(event.position)
		if rubbing:
			if kind == 0:
				for point in patches.duplicate():
					if Geometry2D.get_closest_point_to_segment(point,previous,pointer).distance_to(point) <= 31: polish(point)
			else: _continue_stroke()
		queue_redraw()
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return
	pointer = local_point(event.position)
	if event.pressed:
		_press()
	else:
		if rubbing and kind != 0: _continue_stroke()
		rubbing = false
		if dragging:
			dragging = false
			if not tray(selected_part).has_point(pointer): place_part(selected_part, pointer)
		queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	if model_view: model_view.sync(self)
	if spark_time > 0 or feedback_time > 0 or kind == 2:
		glow_time += delta
		spark_time = maxf(0, spark_time - delta)
		feedback_time = maxf(0, feedback_time - delta)
		queue_redraw()

func label_at(value: String, center: Vector2, font_size := 17, color := Palette.IVORY) -> void:
	var font := ThemeDB.fallback_font
	var origin := center + Vector2(-font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x/2, font_size*0.32)
	draw_string_outline(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4, Color("101b1aab"))
	draw_string(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func caption(value: String, center: Vector2, font_size: int, color := Palette.IVORY) -> void:
	if value.is_empty(): return
	var width := ThemeDB.fallback_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x + 32
	var bounds := Vector2(width,font_size+12)
	draw_rect(Rect2(center-bounds/2,bounds),Color("0c1a18c9"))
	label_at(value,center,font_size,color)

func draw_option(rect: Rect2, title: String, selected := false, enabled := true) -> void:
	var hover := enabled and rect.has_point(pointer) and pending_recipe < 0
	draw_rect(rect, Color("334d41ed") if hover or selected else INK)
	if selected or hover: draw_rect(Rect2(rect.position.x,rect.end.y-3,rect.size.x,3),Palette.GOLD)
	var text_color := Palette.GOLD if selected or hover else Palette.IVORY
	label_at(title, rect.get_center(), 16, text_color if enabled else Color("98a59c"))

func draw_recipe() -> void:
	for i in RECIPES.size():
		var title: String = RECIPES[i].name
		if i not in available_recipes: title += " · закрыт"
		draw_option(recipe_rect(i), title, i == kind, i in available_recipes)
	var stats := preview()
	var cost: Vector2i = stats.cost
	var supplies := "Железо ×%d    Дерево ×%d" % [cost.x,cost.y]
	if campaign: supplies = "Железо %d из %d    Дерево %d из %d" % [cost.x,campaign.iron,cost.y,campaign.wood]
	if stock_material != "":
		supplies += "    %s · %s" % [Equipment.MATERIALS[stock_material],"остаток" if stats.gold == 0 else "−%d зол." % stats.gold]
	var line := "%s    ·    %d ч    ·    Сила %d    ·    Цена %d зол." % [supplies,stats.hours,stats.power,stats.price]
	var y := 149
	if stage == "assembly":
		var choices := samples()
		for i in choices.size():
			var key: String = choices[i]
			var area := sample_rect(i)
			var title: String = Equipment.MATERIALS.get(key,"Базовый")
			if key != "":
				var plan := Materials.stats(campaign.materials,RECIPES[kind],quality,processing,key)
				title += " · %d зол." % plan.gold if plan.gold else " · запас"
			draw_option(area,"",stock_material == key)
			label_at(title,area.get_center()+Vector2(22,0),16,Palette.GOLD if stock_material == key else Palette.IVORY)
			if key != "" and area.has_point(pointer):
				caption(Materials.SPECIAL[key].effect,Vector2(176,272),15,Palette.GOLD)
		var options := Equipment.processing_options(kind)
		for i in options.size():
			var title: String = Equipment.VARIANTS[options[i]]
			draw_option(processing_rect(i), "%d  %s" % [i+1, title], processing == options[i])
		for i in max_quality: draw_option(quality_rect(i), "Q%d" % (i+1), i == quality)
	else:
		if not campaign or (campaign.unread_reports == 0 and campaign.expeditions.is_empty()): y = 96
		line = "%s · Q%d    ·    " % [Equipment.VARIANTS[processing], quality+1] + line
	caption(line,Vector2(640,y),16)
	if kind == 3: caption(Equipment.SHIELD_EFFECTS[processing],Vector2(640,y+27),15,Palette.GOLD)

func _arrow(start: Vector2, end: Vector2, color: Color) -> void:
	var axis := start.direction_to(end)
	var normal := axis.orthogonal()
	draw_line(start,end-axis*6, Color("132321bf"),8,true)
	draw_line(start,end-axis*6,color,3,true)
	draw_colored_polygon(PackedVector2Array([end,end-axis*15+normal*8,end-axis*15-normal*8]),color)

func _handle(center: Vector2, radius: float, color: Color) -> void:
	draw_circle(center, radius+3, Color("132321bb"),true,-1,true)
	draw_arc(center,radius,0,TAU,48,color,2.5,true)
	draw_circle(center,4,color,true,-1,true)

func _draw_assembly() -> void:
	for i in Strokes.PARTS[kind]:
		if placed[i]: continue
		var rect := tray(i)
		var active: bool = selected_part == i or rect.has_point(pointer)
		label_at(Strokes.NAMES[kind][i],Vector2(rect.get_center().x,rect.end.y-15),15,Palette.GOLD if active else Palette.IVORY)
		if selected_part == i or Strokes.PARTS[kind].size() == 1:
			var target := slot(i)
			if kind == 2:
				draw_arc(target.get_center(),34+sin(glow_time*4)*3,0,TAU,48,MAGIC,3,true)
			else:
				for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
					var anchor: Vector2 = target.position + target.size * corner
					var sign_axis: Vector2 = Vector2.ONE - corner*2
					draw_line(anchor,anchor+sign_axis*Vector2(19,0),Palette.GOLD,3,true)
					draw_line(anchor,anchor+sign_axis*Vector2(0,19),Palette.GOLD,3,true)
	if kind == 1: _arrow(Vector2(927,330),Vector2(843,330),Palette.GOLD)

func _draw_runes() -> void:
	var count := rune_progress()
	var pulse := (sin(glow_time*4.5)+1.0)*0.5
	if stage in ["forge","polish"]:
		for i in 6:
			var a: Vector2 = Strokes.RUNES[i]
			var b: Vector2 = Strokes.RUNES[i+1]
			var offset := a.direction_to(b) * 29
			var color := MAGIC if i < count else Color("e2be8552")
			draw_line(a+offset,b-offset,Color(color,0.12),10,true)
			draw_line(a+offset,b-offset,color,2,true)
			if i == count:
				var tip := a.lerp(b, 0.6)
				_arrow(a+offset,tip, Palette.GOLD)
				if rubbing: draw_line(a,pointer,MAGIC,3,true)
	for i in 6:
		var at: Vector2 = Strokes.RUNES[i]
		var color := MAGIC if i <= count else Palette.GOLD
		if i == count and stage in ["forge","polish"]:
			draw_arc(at,30+pulse*5,0,TAU,48,MAGIC,3,true)
		var glyph: PackedVector2Array = [
			[Vector2(0,14),Vector2(0,-14),Vector2(10,-5),Vector2(0,2)],
			[Vector2(0,14),Vector2(0,-14),Vector2(-10,1),Vector2(10,1),Vector2(0,-14)],
			[Vector2(-10,-13),Vector2(-10,12),Vector2(10,-12),Vector2(10,13)],
			[Vector2(-9,-12),Vector2(9,12),Vector2(9,-12),Vector2(-9,12),Vector2(-9,-12)],
			[Vector2(-10,6),Vector2(0,-13),Vector2(10,6),Vector2(-10,6),Vector2(0,13),Vector2(10,6)],
			[Vector2(-10,-12),Vector2(0,0),Vector2(10,-12),Vector2(0,0),Vector2(0,14)],
		][i]
		draw_polyline(Transform2D(0,at)*glyph,color,2.6,true)
	var crystal: Vector2 = Strokes.RUNES.back()
	if stage != "assembly":
		for i in 5: draw_circle(crystal,22+i*6+pulse*5,Color(MAGIC,0.055))
		if stage == "ready":
			for i in 20:
				var direction := Vector2.from_angle(glow_time*0.55+TAU*i/20.0)
				var scale := 39 + 38 * fmod(glow_time + i*0.31, 1.0)
				draw_circle(crystal+direction*scale,2.5,Color(MAGIC,1.0-(scale-39)/42))

func _draw_work() -> void:
	if stage == "forge" and kind in [0,3]:
		for i in 3:
			var at := hit_position(i)
			if not hits[i]: _handle(at,22,Palette.GOLD)
			elif kind == 0: draw_arc(at,16,0,TAU,36,Palette.SAGE,2,true)
	elif stage == "forge" and kind == 1:
		var path := stroke()
		_handle(path[0],22,Palette.GOLD)
		_arrow(path[0]+Vector2.LEFT*26,path[1],Palette.GOLD)
		if rubbing: draw_circle(pointer,11,Palette.IVORY)
	elif stage == "polish" and kind == 0:
		for point in patches:
			draw_circle(point, 11, Color("493c31"))
			draw_line(point + Vector2(-7,1),point + Vector2(7,-2),Palette.GOLD,3,true)
		if Rect2(464,290,648,120).has_point(pointer):
			draw_rect(Rect2(pointer+Vector2(-24,4),Vector2(48,17)),Color("7d8582"))
			draw_rect(Rect2(pointer+Vector2(-24,4),Vector2(48,4)),Color("becac5"))
	elif stage == "polish" and kind == 3:
		var start := stroke()[0]
		var target := Strokes.BOSS
		if rubbing: start = target + target.direction_to(pointer)*Strokes.HANDLE_RADIUS
		draw_arc(target,Strokes.HANDLE_RADIUS,(start-target).angle(),deg_to_rad(30),48,INK,8,true)
		draw_arc(target,Strokes.HANDLE_RADIUS,(start-target).angle(),deg_to_rad(30),48,Palette.GOLD,3,true)
		for point in patches:
			draw_circle(point,7,INK)
			draw_circle(point,5,Palette.GOLD)
		draw_line(target,start,Color("58412d"),13,true)
		draw_line(target,start,Palette.GOLD,7,true)
		_handle(start,14,Palette.GOLD)
		_arrow(start + (start-target).normalized().rotated(PI/2)*15, start + (start-target).normalized().rotated(PI/2)*36,Palette.GOLD)
	if spark_time > 0:
		var tint := MAGIC if kind == 2 else Palette.GOLD
		for i in 14:
			var direction := Vector2.from_angle(i * 2.4)
			var start := spark_origin + direction * (12+(0.32-spark_time)*(120+i*4))
			draw_line(start,start+direction*7,Color(tint,spark_time*3),2,true)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0,size/Vector2(1280,720))
	draw_rect(Rect2(0,0,1280,653),Color("0a1a1b50"))
	draw_recipe()
	if stage == "assembly":
		for i in Strokes.PARTS[kind]:
			if not placed[i]: draw_rect(tray(i), INK)
	if model_view: draw_texture_rect(model_view.get_texture(),Rect2(0,0,1280,720),false)
	if kind == 2: _draw_runes()
	if stage == "assembly": _draw_assembly()
	else: _draw_work()
	var blocker := work_blocker()
	if stage == "ready": draw_option(TAKE, "Забрать предмет", true, blocker.is_empty())
	var message := instruction if feedback_time <= 0 else feedback
	if blocker != "": message = blocker
	if pending_recipe < 0:
		var y := 531 if stage == "ready" or (stage == "assembly" and kind != 1) else 577
		caption(message,Vector2(640,y),19,Palette.IVORY if blocker.is_empty() and feedback_time <= 0 else Palette.CORAL)
	else:
		draw_rect(Rect2(0,0,1280,653),Color("09141296"))
		draw_rect(Rect2(380,285,520,154),INK)
		label_at("Разобрать изделие и сменить рецепт?",Vector2(640,322),21)
		label_at("Материалы ещё не списаны",Vector2(640,350),16,Palette.SAGE)
		draw_option(DISCARD,"Разобрать")
		draw_option(KEEP,"Продолжить",true)
