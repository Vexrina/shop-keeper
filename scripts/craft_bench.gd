extends Control
## Direct mouse manipulation: assemble three parts, hammer, then polish the surface.

signal completed(kind: int, quality: int)
signal sound_requested(kind: String)
signal draft_changed
const Stage3D = preload("res://scripts/bench_stage.gd")
var model_view: SubViewport
const RECIPES = preload("res://scripts/campaign_state.gd").RECIPES
var kind: int = 0
var quality: int = 0
var max_quality: int = 1
var available_recipes: Array = [0,1,2]
var processing: String = "standard"
var stage: String = "assembly"
var placed: Array = [false, false, false]
var selected_part: int = -1
var dragging: bool = false
var pointer := Vector2.ZERO
var hits: Array = [0,0,0]
var patches: Array = []
var spark_time: float = 0.0
var spark_origin := Vector2.ZERO
var rubbing: bool = false
var instruction: String = "Соберите предмет: перетащите три детали на контур."

var campaign

func work_blocker() -> String:
	return campaign.craft_reason(kind,quality,processing) if campaign else ""

func _ready() -> void:
	model_view = Stage3D.new()
	add_child(model_view)
	model_view.sync(self)
	migrate_axe_patches()
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(queue_redraw)

func local_point(value: Vector2) -> Vector2:
	return value / size * Vector2(1280,720)

func slot(index: int) -> Rect2:
	if kind == 3: return [Rect2(550,245,190,180),Rect2(740,265,100,140),Rect2(440,275,110,110)][index]
	if kind == 0: return [Rect2(520,265,500,125), Rect2(435,245,90,170), Rect2(270,280,165,100)][index]
	return [Rect2(900,245,135,175), Rect2(810,265,90,130), Rect2(270,285,510,100)][index]

func tray(index: int) -> Rect2:
	return Rect2(330 + index * 205, 565, 185, 85)

func hit_position(index: int) -> Vector2:
	if kind == 3: return Vector2(585 + index * 55,330)
	if kind == 0: return Vector2(665 + index * 110, 330)
	if kind == 2: return Vector2(950 + index * 22, 330)
	return model_view.axe_strike(index,self)

func reset_recipe(index: int) -> void:
	if index not in available_recipes or index < 0 or index >= RECIPES.size(): return
	kind = index
	stage = "assembly"
	placed = [false,false,false]
	selected_part = -1
	dragging = false
	rubbing = false
	spark_time = 0.0
	hits = [0,0,0]
	patches = []
	instruction = "Перетащите детали на контур — или выберите деталь и нажмите на её место."
	draft_changed.emit()
	queue_redraw()

func export_draft() -> Dictionary:
	if stage == "finished": return {}
	var points: Array = []
	for point in patches: points.append([point.x,point.y])
	return {"kind":kind,"quality":quality,"processing":processing,"stage":stage,"placed":placed.duplicate(),"hits":hits.duplicate(),"patches":points}

func restore_draft(data: Dictionary) -> void:
	var index: int = int(data.get("kind",0))
	if index not in available_recipes or index < 0 or index >= RECIPES.size(): return
	if str(data.get("stage","assembly")) == "finished": return
	if data.get("placed",[]).size() != 3 or data.get("hits",[]).size() != 3: return
	kind = index
	quality = clampi(int(data.get("quality",0)),0,maxi(0,max_quality-1))
	processing = "reinforced" if data.get("processing", "standard") == "reinforced" else "standard"
	stage = str(data.get("stage","assembly"))
	if stage not in ["assembly","forge","polish","ready"]: stage = "assembly"
	placed = data.placed.duplicate()
	hits = data.hits.duplicate()
	patches = []
	for point in data.get("patches",[]):
		if point is Array and point.size() == 2: patches.append(Vector2(float(point[0]),float(point[1])))
	migrate_axe_patches()
	selected_part = -1
	dragging = false
	rubbing = false
	instruction = {"assembly":"Добавьте детали на подсвеченные места.","forge":"По одному удару по каждой отметке.","polish":"Проведите оселком по тёмным следам.","ready":"Готово. Заберите предмет с верстака."}[stage]
	queue_redraw()

func migrate_axe_patches() -> void:
	if kind != 1 or stage != "polish" or not model_view: return
	for index in 3:
		var old_mark := Vector2(900 + index * 32, 320 + (index % 2) * 15)
		var remaining := patches.find(old_mark)
		if remaining >= 0: patches[remaining] = hit_position(index)

func place_part(index: int, position: Vector2) -> bool:
	if work_blocker() != "": return false
	if stage != "assembly" or index < 0 or index > 2 or placed[index]: return false
	if not slot(index).has_point(position):
		instruction = "Эта деталь подходит к подсвеченному контуру."
		queue_redraw()
		return false
	placed[index] = true
	selected_part = -1
	sound_requested.emit("place")
	if placed.all(func(value): return value):
		stage = "forge"
		instruction = "Молот: по одному удару по каждой из трёх отметок."
	else: instruction = "Деталь на месте. Добавьте остальные."
	draft_changed.emit()
	queue_redraw()
	return true

func hammer(position: Vector2) -> bool:
	if work_blocker() != "": return false
	if stage != "forge": return false
	for index in 3:
		if position.distance_to(hit_position(index)) <= 22 and int(hits[index]) < 1:
			hits[index] = int(hits[index]) + 1
			spark_origin = hit_position(index)
			spark_time = 0.25
			sound_requested.emit("hammer")
			if hits.all(func(value): return int(value) >= 1):
				stage = "polish"
				patches = []
				for i in 3: patches.append(hit_position(i))
				instruction = "Оселок: зажмите левую кнопку и ведите по тёмным следам на поверхности."
			draft_changed.emit()
			queue_redraw()
			return true
	return false

func polish(position: Vector2) -> bool:
	if work_blocker() != "": return false
	if stage != "polish": return false
	var count_before: int = patches.size()
	patches = patches.filter(func(patch): return position.distance_to(patch) > 30)
	if count_before != patches.size():
		sound_requested.emit("polish")
		if patches.is_empty():
			stage = "ready"
			instruction = "Готово. Заберите предмет с верстака."
		draft_changed.emit()
		queue_redraw()
		return true
	return false

func take_item() -> bool:
	if work_blocker() != "": return false
	if stage != "ready": return false
	stage = "finished"
	instruction = "Работа завершена. Предмет отправлен на склад."
	completed.emit(kind, quality)
	queue_redraw()
	return true

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		pointer = local_point(event.position)
		if rubbing: polish(pointer)
		queue_redraw()
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return
	pointer = local_point(event.position)
	if event.pressed:
		for index in RECIPES.size():
			if Rect2(250 + index * 155,110,145,38).has_point(pointer):
				reset_recipe(index)
				return
		if stage == "assembly":
			for index in 2:
				if Rect2(280 + index * 325,185,310,32).has_point(pointer):
					processing = "standard" if index == 0 else "reinforced"
					draft_changed.emit()
					queue_redraw()
					return
		for index in max_quality:
			if Rect2(900,116 + index * 36,100,30).has_point(pointer) and stage == "assembly":
				quality = index
				draft_changed.emit()
				queue_redraw()
				return
		if work_blocker() != "": return
		match stage:
			"assembly":
				if selected_part >= 0 and slot(selected_part).has_point(pointer):
					place_part(selected_part, pointer)
					return
				for index in 3:
					if tray(index).has_point(pointer) and not placed[index]:
						selected_part = index
						dragging = true
						queue_redraw()
			"forge": hammer(pointer)
			"polish":
				rubbing = true
				polish(pointer)
			"ready":
				if Rect2(515,562,270,52).has_point(pointer): take_item()
	else:
		rubbing = false
		if dragging:
			dragging = false
			place_part(selected_part, pointer)

func _process(delta: float) -> void:
	if model_view:
		model_view.sync(self)
	if spark_time > 0:
		spark_time = maxf(0, spark_time - delta)
		queue_redraw()

func label_at(value: String, position: Vector2, font_size: int = 17, color: Color = Color("eadbc1")) -> void:
	draw_string(ThemeDB.fallback_font, position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / Vector2(1280,720))
	if stage == "assembly":
		for i in 3:
			if not placed[i]: draw_style_box(plaque(Color("302f24")),tray(i))
	if model_view: draw_texture_rect(model_view.get_texture(),Rect2(0,0,1280,720),false)
	for index in RECIPES.size():
		var rect := Rect2(250 + index * 155,110,145,38)
		draw_style_box(plaque(Color("ba9960") if index == kind else Color("514632")), rect)
		label_at(str(RECIPES[index].name) + (" · закрыт" if index not in available_recipes else ""), rect.position + Vector2(8,26), 16, Color("211b14") if index == kind else Color("e0cfad"))
	for index in max_quality:
		var rect := Rect2(900,116 + index * 36,100,30)
		draw_style_box(plaque(Color("ba9960") if index == quality else Color("514632")), rect)
		label_at("Q%d" % (index + 1), rect.position + Vector2(28,21), 16)
	var recipe: Dictionary = RECIPES[kind]
	draw_style_box(plaque(Color("302f24")),Rect2(265,151,750,31))
	label_at("%d железа · %d дерева · %d ч. · Сила %d · Цена %d" % [int(recipe.iron) * (quality+1) + (1 if processing == "reinforced" else 0), int(recipe.wood) * (quality+1), int(recipe.hours) + quality, int(recipe.power)+quality*3+(2 if processing == "reinforced" else 0),int(recipe.price)+quality*24+(10 if processing == "reinforced" else 0)], Vector2(280,174), 16)
	for index in 2:
		var rect := Rect2(280 + index * 325,185,310,32)
		var chosen: bool = (processing == "standard") == (index == 0)
		draw_style_box(plaque(Color("ba9960") if chosen else Color("514632")),rect)
		label_at("Обычная обработка" if index == 0 else "Усиленная: +1 железо, +2 сила, +10 цена",rect.position+Vector2(7,21),13)
	if stage == "assembly":
		for index in 3:
			if not placed[index]:
				var rect: Rect2 = slot(index)
				draw_rect(rect, Color(0.9,0.74,0.41,0.06))
				draw_rect(rect, Color(0.9,0.74,0.41,0.55 if selected_part == index else 0.18), false, 1)
			var rect: Rect2 = tray(index)
			if not placed[index]:
				label_at((["Основа", "Обод", "Умбон"] if kind == 3 else ["Клинок / навершие", "Крепление", "Рукоять"])[index], rect.position + Vector2(10,74), 13)
		if selected_part >= 0:
			label_at("Перенесите деталь на её место", pointer + Vector2(10,-12), 14)
	elif stage == "forge":
		for index in 3:
			var position: Vector2 = hit_position(index)
			draw_circle(position, 22, Color(0.9,0.68,0.3,0.12))
			draw_arc(position, 22, 0, TAU, 40, Color("d2ae66") if int(hits[index]) < 1 else Color("8ba56b"), 1.5, true)
			label_at(str(maxi(0,1-int(hits[index]))), position + Vector2(-5,6), 18)
	elif stage == "polish":
		for position in patches:
			draw_circle(position, 10, Color(0.12,0.15,0.13,0.72))
			draw_line(position - Vector2(6,2),position + Vector2(9,2),Color("64452e"),3,true)
	elif stage == "ready":
		draw_style_box(plaque(Color("b9965c")), Rect2(515,562,270,52))
		label_at("Забрать предмет", Vector2(565,595), 20, Color("2a2016"))
	if spark_time > 0:
		for index in 12:
			var direction := Vector2.from_angle(float(index) * 0.87)
			draw_line(spark_origin + direction * 8, spark_origin + direction * (20 + spark_time * 100), Color(1,0.73,0.27,spark_time*4), 2,true)
	if Rect2(230,220,840,215).has_point(pointer):
		if stage == "forge":
			draw_line(pointer+Vector2(14,9),pointer+Vector2(39,49),Color("79502c"),7,true)
			draw_colored_polygon(PackedVector2Array([pointer+Vector2(-10,0),pointer+Vector2(19,-9),pointer+Vector2(28,7),pointer+Vector2(-1,17)]),Color("a0a59c"))
		elif stage == "polish":
			draw_style_box(plaque(Color("a49a7c")),Rect2(pointer-Vector2(15,8),Vector2(38,17)))
	draw_style_box(plaque(Color("282b22")), Rect2(225,455,830,58))
	var blocker := work_blocker()
	label_at(instruction if blocker.is_empty() else blocker, Vector2(245,480), 16, Color("eadbc1") if blocker.is_empty() else Color("ffae99"))
	if campaign:
		var cost: Vector2i = campaign.material_cost(kind,quality,processing)
		label_at("В наличии / нужно     Железо: %d / %d     Дерево: %d / %d" % [campaign.iron,cost.x,campaign.wood,cost.y], Vector2(245,502), 15)

func plaque(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color("a58a56")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style
