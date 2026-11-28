extends Control
## Lightweight illustrations drawn with Godot primitives; no external assets.

var location: int = 0
var zones: Array = []
var phase: int = 0
const BRASS = Color("c99b57")
const WOOD = Color("59412d")
const DARK = Color("181e1b")

func _ready() -> void:
	custom_minimum_size = Vector2(0, 210)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var scale_factor := size.x / 1100.0
	draw_set_transform(Vector2.ZERO, 0, Vector2(scale_factor, 1))
	draw_rect(Rect2(0, 0, 1100, 210), Color("202b26"))
	if location == 4:
		draw_map()
		return
	for x in range(0, 1100, 55):
		draw_line(Vector2(x, 0), Vector2(x, 170), Color("2d3830"), 1)
	draw_rect(Rect2(0, 171, 1100, 39), Color("302c23"))
	for x in range(0, 1100, 100):
		draw_line(Vector2(x, 172), Vector2(x - 65, 210), Color("41392c"), 1)
	if location == 0:
		# Furnace, forge, workbench, stock crate.
		draw_rect(Rect2(500, 0, 80, 110), Color("48473b"))
		draw_style_box(panel(Color("4e4a3b")), Rect2(470, 65, 140, 115))
		draw_circle(Vector2(540, 126), 36, Color("2a2019"))
		for offset in [0, 15, -15]:
			draw_colored_polygon(PackedVector2Array([Vector2(519 + offset, 150), Vector2(537 + offset, 93 + absi(offset)), Vector2(553 + offset, 150)]), Color("df8a3f"))
		draw_circle(Vector2(540, 139), 14, Color("f3c971"))
		table(Vector2(160, 120), 210)
		sword(Vector2(240, 112), -0.6)
		draw_rect(Rect2(655, 127, 22, 53), WOOD)
		draw_colored_polygon(PackedVector2Array([Vector2(615, 108), Vector2(720, 108), Vector2(695, 130), Vector2(645, 130)]), Color("8c9590"))
		draw_rect(Rect2(875, 110, 120, 70), WOOD)
		for x in range(885, 995, 22):
			draw_line(Vector2(x, 115), Vector2(x, 175), BRASS.darkened(0.5), 2)
	else:
		# Shop counter and board, also used as city navigation illustration.
		draw_style_box(panel(WOOD), Rect2(90, 28, 190, 111))
		for pos in [Vector2(110, 45), Vector2(163, 65), Vector2(220, 42)]:
			draw_rect(Rect2(pos, Vector2(35, 50)), Color("d6c39b"))
			draw_circle(pos + Vector2(17, 6), 2, DARK)
		draw_rect(Rect2(420, 75, 280, 90), Color("3d3328"))
		for x in range(450, 700, 55):
			sword(Vector2(x, 108), 0.3)
		table(Vector2(400, 155), 320)
		draw_style_box(panel(Color("352e23")), Rect2(885, 22, 110, 160))
		draw_circle(Vector2(975, 110), 4, BRASS)
		draw_line(Vector2(900, 33), Vector2(980, 33), BRASS, 2)
	# Hanging lanterns.
	for x in [350, 790]:
		draw_line(Vector2(x, 0), Vector2(x, 31), BRASS.darkened(0.3), 2)
		draw_circle(Vector2(x, 45), 25, Color(0.9, 0.6, 0.2, 0.045))
		draw_style_box(panel(BRASS.darkened(0.3)), Rect2(x - 9, 31, 18, 24))
		draw_rect(Rect2(x - 5, 35, 10, 15), Color("edc77b"))
	# Carved beam and curved eaves echo the Empire's two architectural traditions.
	draw_line(Vector2(0, 9), Vector2(1100, 9), BRASS.darkened(0.5), 8)
	for x in [30, 1050]:
		draw_rect(Rect2(x, 20, 16, 155), WOOD)
		draw_arc(Vector2(x + 8, 46), 16, 0, PI, 12, BRASS.darkened(0.25), 2)

func panel(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = BRASS.darkened(0.4)
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	return style

func table(origin: Vector2, width: float) -> void:
	draw_rect(Rect2(origin + Vector2(10, 0), Vector2(13, 55)), WOOD)
	draw_rect(Rect2(origin + Vector2(width - 23, 0), Vector2(13, 55)), WOOD)
	draw_style_box(panel(WOOD.lightened(0.1)), Rect2(origin, Vector2(width, 17)))

func sword(origin: Vector2, angle: float) -> void:
	var direction := Vector2(sin(angle), -cos(angle))
	var side := direction.orthogonal()
	draw_line(origin, origin + direction * 36, Color("bbc6bd"), 5)
	draw_line(origin - side * 9, origin + side * 9, BRASS, 4)
	draw_line(origin, origin - direction * 14, Color("8d6b43"), 5)

func draw_map() -> void:
	var positions := [Vector2(130, 103), Vector2(390, 107), Vector2(660, 100), Vector2(938, 90)]
	draw_rect(Rect2(0, 0, 1100, 210), Color("303b2e"))
	for x in range(30, 1100, 80):
		draw_arc(Vector2(x, 260), 165 + x % 55, PI * 1.05, PI * 1.8, 40, Color("3d4935"), 1)
	for x in range(610, 1100, 90):
		draw_colored_polygon(PackedVector2Array([Vector2(x - 55, 84), Vector2(x, 10 + x % 25), Vector2(x + 75, 86)]), Color("45513c"))
		draw_line(Vector2(x - 10, 37), Vector2(x, 10 + x % 25), Color("728064"), 2)
	for x in range(220, 510, 25):
		var y: int = 40 + x % 37
		draw_line(Vector2(x, y), Vector2(x, y + 14), Color("27362a"), 3)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 9, y + 6), Vector2(x, y - 10), Vector2(x + 9, y + 6)]), Color("586849"))
	for i in 3:
		draw_dashed_line(positions[i], positions[i + 1], BRASS.darkened(0.35), 3, 8)
	for i in 4:
		var pos: Vector2 = positions[i]
		var color: Color = BRASS
		if i > 0 and zones.size() >= i:
			if zones[i - 1].control == "occupied": color = Color("d79a62")
			elif zones[i - 1].control == "lost": color = Color("b96753")
		draw_circle(pos, 29, Color("1b221c"))
		draw_arc(pos, 29, 0, TAU, 40, color, 2)
		if i == 0:
			draw_rect(Rect2(pos - Vector2(16, 9), Vector2(32, 28)), Color("9a9879"))
			draw_rect(Rect2(pos - Vector2(5, -3), Vector2(10, 16)), DARK)
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-25, -8), pos + Vector2(-28, -17), pos + Vector2(-13, -12), pos + Vector2(0, -25), pos + Vector2(13, -12), pos + Vector2(28, -17), pos + Vector2(25, -8)]), BRASS)
		else:
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-18, 15), pos + Vector2(0, -20), pos + Vector2(18, 15)]), color.darkened(0.15))
		var names: Array = ["АРБРОД", "СТЕПНОЙ ТРАКТ", "СТАРАЯ ШТОЛЬНЯ", "КРАСНЫЙ ПЕРЕВАЛ"]
		var font := ThemeDB.fallback_font
		var label_width: float = font.get_string_size(names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string(font, Vector2(pos.x - label_width / 2, 166), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)
	if phase == 2 or phase == 3:
		draw_string(ThemeDB.fallback_font, Vector2(800, 194), "←  НАСТУПЛЕНИЕ", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("d98d70"))
