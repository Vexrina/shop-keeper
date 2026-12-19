extends Control

const Returns = preload("res://scripts/npc/return_orders.gd")
const Palette = preload("res://scripts/common/map_theme.gd")
const MARKS := [
	[Vector3(-0.02,0.68,0.026),Vector3(0.02,0.33,0.028)],
	[Vector3(0.213,0.44,0.037),Vector3(0,0.2,0.047)],
	[Vector3(0,0.88,0.08),Vector3(0,0.56,0.046)],
	[Vector3(0.15,0.234,0.084),Vector3(-0.16,-0.071,0.078)]
]

var board
var game
var item: Dictionary
var customers: Array
var chosen := ""
var strikes := 0

func present(display) -> void:
	board = display
	game = display.game
	name = "RepairView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	customers = Returns.pending(game)
	if customers.is_empty():
		board._label(self,Rect2(200,190,880,86),"Сегодня никто не принёс вещи в ремонт.",22,Palette.IVORY,true)
		return
	_select(0)

func _select(index: int) -> void:
	item = customers[posmod(index,customers.size())]
	var options := Returns.trials(game,item)
	_choose("" if options.is_empty() else options.front())

func _choose(key: String) -> void:
	chosen = key
	strikes = 0
	_show()

func _show(finished := false) -> void:
	board._clear(self)
	var person: Dictionary = game.character(item.owner_id)
	var gear: Array = game.equipment_items(person.id).filter(func(piece): return piece.id != item.id)
	board.stage.commission(person,gear)
	board.stage.exhibit(item)
	board._label(self,Rect2(22,489,348,49),person.name,26,Palette.GOLD,true)
	var line: String = Returns.REPLIES[item.kind]
	if person.has("overdue"): line = "В прошлый раз пришлось долго ждать. Сегодня успеешь?"
	if finished: line = "Теперь как влитой. Буду советовать тебя своим."
	var caption: String = "%s  ·  №%d" % [game.RECIPES[item.kind].name,item.id]
	board._label(self,Rect2(385,386,338,62),caption,21,Palette.IVORY,true)
	board._shade(self,Rect2(20,533,1215,33))
	board._label(self,Rect2(25,533,1205,33),line,19,Palette.IVORY,true)
	var panel: Control = board._shade(self,Rect2(771,65,462,408))
	if finished:
		board._label(panel,Rect2(24,33,414,64),"Ремонт завершён  ·  +%d зол." % Returns.PAYMENT,23,Palette.GOLD)
		var words := "Отношения +1"
		if chosen != "":
			words = "Освоено — %s\n%s" % [game.item_material(item),Returns.Materials.SPECIAL[chosen].effect]
		board._label(panel,Rect2(24,120,414,80),words,19,Palette.SAGE)
		if not Returns.pending(game).is_empty():
			board._button(panel,Rect2(24,235,414,49),"Следующий посетитель",board.ui.trigger.bind("repairs"))
		board._button(panel,Rect2(24,309,414,49),"К верстаку",board.ui.begin_recipe.bind(int(item.kind)),"gold")
		return
	if customers.size() > 1:
		var index := customers.find(item)
		board._button(self,Rect2(385,454,72,48),"‹",_select.bind(index-1))
		board._label(self,Rect2(458,454,190,48),"%d / %d" % [index+1,customers.size()],18,Palette.IVORY,true)
		board._button(self,Rect2(650,454,72,48),"›",_select.bind(index+1))
	board._label(panel,Rect2(26,12,410,58),"Ремонт  ·  %d ч  ·  +%d зол." % [Returns.DURATION,Returns.PAYMENT],22,Palette.GOLD)
	var choices := Returns.trials(game,item)
	choices.append("")
	for i in choices.size():
		var key: String = choices[i]
		var title := "Своя деталь  ·  " + ("1 железо" if item.kind < 2 else "1 дерево")
		if key != "": title = "Пробная работа  ·  " + Returns.Equipment.MATERIALS[key]
		board._button(panel,Rect2(24,78+55*i,414,47),title,_choose.bind(key),"gold" if key == chosen else "")
	var reason := Returns.reason(game,item,chosen)
	var note := "Подгони обе детали по меткам"
	if chosen == "linden" and item.processing == "reinforced":
		note = "Лёгкий щит · +1 к первому шагу. Сила −2, прикрытие пропадёт."
	elif chosen != "":
		note = "Заготовка заказчика  ·  " + Returns.Materials.SPECIAL[chosen].effect
	elif person.has("overdue"):
		note = "Выполни следующий заказ в срок, чтобы вернуть рекомендацию."
	elif item.type_id not in game.materials.practice:
		note = "Для рекомендации изготовь образец лично."
	board._label(panel,Rect2(22,249,418,70),note,17,Palette.SAGE,true)
	board._label(panel,Rect2(22,322,418,65),reason if reason != "" else "Ударь по меткам  ·  0 / 2",18,Palette.CORAL if reason != "" else Palette.IVORY,true).name = "Progress"
	_mark(reason.is_empty())

func _mark(enabled: bool) -> void:
	var model: Node3D = board.stage.featured
	var at: Vector3 = MARKS[item.kind][strikes]
	var chip := MeshInstance3D.new()
	chip.name = "Notch"
	var groove := BoxMesh.new()
	groove.size = Vector3(0.055,0.018,0.01)
	chip.mesh = groove
	chip.rotation.z = 0.5
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("37211b")
	chip.material_override = surface
	chip.position = at
	model.add_child(chip)
	board.stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not enabled: return
	var target: Vector2 = board.stage.get_camera_3d().unproject_position(chip.global_position) - board.content.position
	var hit: Button = board._button(self,Rect2(target-Vector2(23,23),Vector2(46,46)),"",_strike.bind(chip),"plain")
	hit.name = "RepairTarget"
	hit.tooltip_text = "Подогнать деталь"
	for mode in ["normal","hover","pressed"]:
		var ring := StyleBoxFlat.new()
		ring.set_corner_radius_all(23)
		ring.set_border_width_all(3)
		ring.border_color = Palette.GOLD if mode == "normal" else Color.WHITE
		ring.bg_color = Color("f6ae311c")
		hit.add_theme_stylebox_override(mode,ring)

func _strike(chip: MeshInstance3D) -> void:
	if not Returns.reason(game,item,chosen).is_empty(): return
	board.ui.play_sound("hammer")
	chip.queue_free()
	var hit := get_node("RepairTarget")
	remove_child(hit)
	hit.queue_free()
	strikes += 1
	if strikes < MARKS[item.kind].size():
		find_child("Progress",true,false).text = "Ударь по меткам  ·  1 / 2"
		_mark(true)
		return
	var result := Returns.start(game,item.owner_id,item.id,chosen)
	if game.has_event():
		board.ui.act(result)
		return
	board.ui.save_action(result)
	board._materials_refresh()
	_show(true)
