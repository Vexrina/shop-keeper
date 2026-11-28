extends Control
## Direct mouse manipulation: assemble three parts, hammer, then polish the surface.

signal completed(kind: int, quality: int)
signal sound_requested(kind: String)
const Art = preload("res://scripts/weapon_art.gd")
const RECIPES = preload("res://scripts/campaign_state.gd").RECIPES
var kind: int = 0
var quality: int = 0
var max_quality: int = 1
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

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(queue_redraw)

func local_point(value: Vector2) -> Vector2:
	return value / size * Vector2(1280,720)

func slot(index: int) -> Rect2:
	if kind == 0: return [Rect2(520,265,500,125), Rect2(435,245,90,170), Rect2(270,280,165,100)][index]
	return [Rect2(900,245,135,175), Rect2(810,265,90,130), Rect2(270,285,510,100)][index]

func tray(index: int) -> Rect2:
	return Rect2(330 + index * 205, 565, 185, 85)

func hit_position(index: int) -> Vector2:
	if kind == 0: return Vector2(665 + index * 110, 330)
	if kind == 2: return Vector2(950 + index * 22, 330)
	return Vector2(900 + index * 32, 320 + (index % 2) * 15)

func reset_recipe(index: int) -> void:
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
	queue_redraw()

func place_part(index: int, position: Vector2) -> bool:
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
		instruction = "Молот: по два удара по каждой отметке на металле."
	else: instruction = "Деталь на месте. Добавьте остальные."
	queue_redraw()
	return true

func hammer(position: Vector2) -> bool:
	if stage != "forge": return false
	for index in 3:
		if position.distance_to(hit_position(index)) <= 37 and int(hits[index]) < 2:
			hits[index] = int(hits[index]) + 1
			spark_origin = hit_position(index)
			spark_time = 0.25
			sound_requested.emit("hammer")
			if hits.all(func(value): return int(value) >= 2):
				stage = "polish"
				patches = []
				for i in 12:
					patches.append(Vector2(624 + i * 28, 320 + (i % 3 - 1) * 9) if kind == 0 else (Vector2(966+i*5,330+(i%3-1)*9) if kind == 2 else Vector2(903 + i * 7, 317 + (i % 3 - 1) * 12)))
				instruction = "Оселок: зажмите левую кнопку и ведите по тёмным следам на поверхности."
			queue_redraw()
			return true
	return false

func polish(position: Vector2) -> bool:
	if stage != "polish": return false
	var count_before: int = patches.size()
	patches = patches.filter(func(patch): return position.distance_to(patch) > 30)
	if count_before != patches.size():
		sound_requested.emit("polish")
		if patches.is_empty():
			stage = "ready"
			instruction = "Готово. Заберите предмет с верстака."
		queue_redraw()
		return true
	return false

func take_item() -> bool:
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
		for index in 3:
			if Rect2(280 + index * 200,110,180,38).has_point(pointer):
				reset_recipe(index)
				return
		for index in max_quality:
			if Rect2(900,116 + index * 36,100,30).has_point(pointer) and stage == "assembly":
				quality = index
				queue_redraw()
				return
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
	if spark_time > 0:
		spark_time = maxf(0, spark_time - delta)
		queue_redraw()

func label_at(value: String, position: Vector2, font_size: int = 17, color: Color = Color("eadbc1")) -> void:
	draw_string(ThemeDB.fallback_font, position, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / Vector2(1280,720))
	for index in 3:
		var rect := Rect2(280 + index * 200,110,180,38)
		draw_style_box(plaque(Color("ba9960") if index == kind else Color("514632")), rect)
		label_at(RECIPES[index].name, rect.position + Vector2(20,26), 19, Color("211b14") if index == kind else Color("e0cfad"))
	for index in max_quality:
		var rect := Rect2(900,116 + index * 36,100,30)
		draw_style_box(plaque(Color("ba9960") if index == quality else Color("514632")), rect)
		label_at("Q%d" % (index + 1), rect.position + Vector2(28,21), 16)
	var recipe: Dictionary = RECIPES[kind]
	label_at("%d железа · %d дерева · %d ч." % [int(recipe.iron) * (quality+1), int(recipe.wood) * (quality+1), int(recipe.hours) + quality], Vector2(280,174), 16)
	Art.paint(self, Rect2(240,241,800,185), kind, placed, stage in ["ready","finished"], 0.35 if stage == "forge" else 0.0)
	if stage == "assembly":
		for index in 3:
			if not placed[index]:
				var rect: Rect2 = slot(index)
				draw_rect(rect, Color(0.9,0.74,0.41,0.06))
				draw_rect(rect, Color(0.9,0.74,0.41,0.55 if selected_part == index else 0.18), false, 1)
			var rect: Rect2 = tray(index)
			if not placed[index]:
				draw_style_box(plaque(Color("302f24")), rect)
				var masks: Array = [index==0,index==1,index==2]
				Art.paint(self, Rect2(rect.position + Vector2(5,5), rect.size - Vector2(10,25)), kind, masks, true, 0.0, true)
				label_at(["Клинок / навершие", "Крепление", "Рукоять"][index], rect.position + Vector2(10,74), 13)
		if selected_part >= 0:
			Art.paint(self, Rect2(pointer - Vector2(150,40), Vector2(300,80)), kind, [selected_part==0,selected_part==1,selected_part==2], true, 0.0, true)
	elif stage == "forge":
		for index in 3:
			var position: Vector2 = hit_position(index)
			draw_circle(position, 22, Color(0.9,0.68,0.3,0.12))
			draw_arc(position, 22, 0, TAU, 40, Color("d2ae66") if int(hits[index]) < 2 else Color("8ba56b"), 1.5, true)
			label_at(str(2-int(hits[index])), position + Vector2(-5,6), 18)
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
	label_at(instruction, Vector2(245,488), 16)

func plaque(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color("a58a56")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style
