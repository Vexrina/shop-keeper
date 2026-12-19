extends Control

const Preview = preload("res://scripts/common/model_preview.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const IVORY := Color("fff3dc")
const AMBER := Color("ffd288")
const MUTED := Color("c2d2c8")

var responses: VBoxContainer
var subtitle: Label
var speaker: Label

func _ready() -> void:
	name = "CounterDialogue"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade(Vector2(0.54,0),Vector2.RIGHT)
	_shade(Vector2(0,0.76),Vector2.DOWN)
	var lines := VBoxContainer.new()
	add_child(lines)
	lines.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lines.offset_left = 90
	lines.offset_right = -90
	lines.offset_top = -126
	lines.offset_bottom = -18
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	speaker = _caption(lines,"",AMBER,19)
	speaker.name = "Speaker"
	subtitle = _caption(lines,"",IVORY,23)
	subtitle.name = "Subtitle"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var column := MarginContainer.new()
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	column.offset_left = -476
	column.offset_right = -48
	column.offset_top = 18
	column.offset_bottom = -140
	responses = VBoxContainer.new()
	responses.name = "Responses"
	responses.alignment = BoxContainer.ALIGNMENT_CENTER
	responses.add_theme_constant_override("separation",6)
	column.add_child(responses)

func _shade(origin: Vector2, axis: Vector2) -> void:
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("0c151400"),Color("0c1514dc")])
	fade.fill_from = origin
	fade.fill_to = origin + (Vector2.ONE-origin)*axis
	var background := TextureRect.new()
	background.texture = fade
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

func _caption(parent: Node, words: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.add_theme_color_override("font_outline_color",Color("101713d9"))
	label.add_theme_constant_override("outline_size",6)
	parent.add_child(label)
	return label

func say(who: String, line: String) -> void:
	speaker.text = who
	speaker.visible = not who.is_empty()
	subtitle.text = line

func note(words: String, color := MUTED) -> Label:
	var label := _caption(responses,words,color,16)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func choice(title: String, action: Callable, reason := "", parent: Node = responses) -> Button:
	var button := Button.new()
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	button.add_theme_font_size_override("font_size",19)
	button.add_theme_color_override("font_color",IVORY)
	button.add_theme_color_override("font_hover_color",AMBER)
	button.add_theme_color_override("font_focus_color",AMBER)
	button.add_theme_color_override("font_pressed_color",IVORY)
	button.add_theme_color_override("font_disabled_color",Color("b8b7ac"))
	for state in ["normal","hover","focus","pressed","disabled"]:
		var selected: bool = state in ["hover","focus","pressed"]
		var style := StyleBoxFlat.new()
		style.bg_color = Color("3c4739ed") if selected else Color("10201dd4")
		style.border_width_left = 4 if selected else 2
		style.border_color = AMBER if selected else Color("aa9566a6")
		style.set_content_margin_all(11)
		style.content_margin_left = 19
		button.add_theme_stylebox_override(state,style)
	parent.add_child(button)
	if not reason.is_empty():
		button.disabled = true
		button.tooltip_text = reason
		note(reason,AMBER)
	return button

func shields(items: Array, price: int, reason: Callable, deliver: Callable) -> void:
	var picker := HBoxContainer.new()
	responses.add_child(picker)
	var preview := Preview.new()
	preview.custom_minimum_size = Vector2(102,88)
	var caption := _caption(picker,"",IVORY,17)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hand_over := choice("",func(): deliver.call(int(preview.item.id)))
	var select := func(index: int):
		var item: Dictionary = items[posmod(index,items.size())]
		preview.item = item
		var number := " · %d/%d" % [items.find(item)+1,items.size()] if items.size() > 1 else ""
		caption.text = "%s%s\nКачество %d" % [Equipment.VARIANTS[item.processing],number,int(item.quality)+1]
		caption.mouse_filter = Control.MOUSE_FILTER_STOP
		caption.tooltip_text = Equipment.SHIELD_EFFECTS[item.processing]
		hand_over.text = "Передать щит №%d  ·  +%d золота" % [item.id,price]
		hand_over.tooltip_text = reason.call(int(item.id))
		hand_over.disabled = not hand_over.tooltip_text.is_empty()
	if items.size() > 1:
		var prev := choice("‹",func(): select.call(items.find(preview.item)-1),"",picker)
		prev.tooltip_text = "Предыдущий щит"
		picker.move_child(prev,0)
		choice("›",func(): select.call(items.find(preview.item)+1),"",picker).tooltip_text = "Следующий щит"
	select.call(0)
	picker.add_child(preview)
	picker.move_child(preview,caption.get_index())
	if hand_over.disabled: note(hand_over.tooltip_text,AMBER)
