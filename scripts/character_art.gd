extends Control
## Shared resident portrait. Identity and equipment are independent drawing layers.
## The same data can be painted in a shop scene, roster card or future battle.

const INK = Color("352c29")
const LOOKS = {
	"mira": ["527366", "c99e77", "57382b", "hood", "d8b87a"],
	"borin": ["647b88", "d7b08c", "694a38", "beard", "c9b181"],
	"teya": ["8b6983", "e0bb99", "c69464", "braid", "b9c68a"],
	"runa": ["747870", "b88663", "292d2c", "hood", "cb8d62"],
	"oswin": ["8a7057", "d7af83", "9f9b86", "beard", "a9b5b4"],
	"lina": ["697d58", "b78261", "392b28", "braid", "d9ac73"],
	"daren": ["985e4e", "bd8f6c", "322b29", "crest", "c5b495"],
	"ves": ["74668a", "e1bd9a", "b78b53", "short", "c6c5a2"],
	"ada": ["5b8180", "9d7052", "37332d", "wrap", "e6d6ad"],
	"elian": ["b29361", "e0ba94", "794b32", "short", "dbd2b2"],
	"nim": ["62718f", "bb8b68", "332f2d", "cap", "c6a56c"],
	"vera": ["a9784e", "d1a581", "59433e", "wrap", "82a9a0"],
}
var person: Dictionary = {}:
	set(value):
		person = value
		queue_redraw()
var equipment: Array = []:
	set(value):
		equipment = value
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	paint(self, Rect2(Vector2.ZERO, size), person, equipment)

static func identity_look(id: String) -> Array:
	return LOOKS.get(id, ["7a7864", "c99e77", "57382b", "short", "d8b87a"])

static func type_of(item: Dictionary) -> String:
	return str(item.get("type_id", item.get("recipe_id", ["sword", "axe", "staff", "shield"][clampi(int(item.get("kind", 0)), 0, 3)])))

static func visual_layers(worn: Array) -> Array:
	var result: Array = []
	for item in worn:
		result.append({"item_id": int(item.get("id", -1)), "type_id": type_of(item), "variant": str(item.get("visual_variant", item.get("processing", "standard"))), "material": str(item.get("material_id", "iron")), "quality": int(item.get("quality", 0))})
	return result

static func poly(canvas: CanvasItem, points: Array, color: Color, outline: bool = true) -> void:
	var shape := PackedVector2Array()
	for point in points: shape.append(Vector2(point[0], point[1]))
	canvas.draw_colored_polygon(shape, color)
	if outline:
		shape.append(shape[0])
		canvas.draw_polyline(shape, INK, 1.8, true)

static func line(canvas: CanvasItem, a: Vector2, b: Vector2, color: Color, width: float = 2.0) -> void:
	canvas.draw_line(a, b, color, width, true)

static func paint(canvas: CanvasItem, rect: Rect2, resident: Dictionary, worn: Array = []) -> void:
	var factor: float = minf(rect.size.x / 200.0, rect.size.y / 260.0)
	var origin: Vector2 = rect.get_center() - Vector2(100, 130) * factor
	canvas.draw_set_transform(origin, 0, Vector2.ONE * factor)
	var look: Array = identity_look(str(resident.get("id", "")))
	var cloth := Color(look[0])
	var skin := Color(look[1])
	var hair := Color(look[2])
	var style: String = str(look[3])
	var trim := Color(look[4])
	# A quiet medallion supports the silhouette without replacing resident art.
	canvas.draw_circle(Vector2(100, 112), 83, Color(0.55, 0.44, 0.29, 0.08))
	canvas.draw_arc(Vector2(100, 112), 83, 0, TAU, 64, Color(0.55, 0.44, 0.29, 0.20), 1.0, true)
	# Cloak, boots, legs, tunic: body layers behind carried equipment.
	poly(canvas, [[68,87],[132,87],[153,215],[125,228],[100,208],[70,228],[49,215]], cloth.darkened(0.27))
	poly(canvas, [[77,188],[98,189],[95,239],[72,239]], Color("4d4a42"))
	poly(canvas, [[103,189],[124,188],[131,239],[106,239]], Color("4d4a42"))
	poly(canvas, [[72,232],[94,232],[94,246],[65,246],[65,241]], Color("504032"))
	poly(canvas, [[107,232],[129,232],[138,241],[137,246],[106,246]], Color("504032"))
	poly(canvas, [[68,91],[89,81],[110,81],[132,91],[129,142],[137,204],[103,211],[65,204],[72,143]], cloth)
	poly(canvas, [[67,94],[56,102],[47,143],[54,170],[68,167],[64,143],[79,108]], cloth.lightened(0.06))
	poly(canvas, [[132,94],[145,103],[154,144],[147,171],[133,166],[138,141],[122,108]], cloth.darkened(0.08))
	line(canvas, Vector2(100,101), Vector2(100,190), cloth.darkened(0.35), 2)
	poly(canvas, [[68,151],[132,151],[133,162],[67,162]], Color("574030"))
	canvas.draw_rect(Rect2(93, 150, 15, 13), trim, false, 3)
	# Satchel and profession details are identity clothing, never fake equipment.
	if style in ["hood", "cap"]:
		line(canvas, Vector2(77,94), Vector2(128,174), Color("a68a63"), 5)
		poly(canvas, [[117,166],[138,166],[140,187],[116,188]], Color("72553d"))
	elif style in ["braid", "wrap"]:
		line(canvas, Vector2(82,91), Vector2(117,151), trim.darkened(0.2), 5)
		for i in 3:
			canvas.draw_circle(Vector2(76 + i * 10, 177), 4, trim)
	else:
		poly(canvas, [[68,93],[84,85],[90,110],[73,117]], trim.darkened(0.1))
		poly(canvas, [[116,85],[132,93],[127,117],[111,110]], trim.darkened(0.1))
	# Neck, head and hairstyle create a fixed identity across every screen.
	canvas.draw_rect(Rect2(91, 71, 18, 19), skin.darkened(0.12))
	if style == "hood":
		poly(canvas, [[71,66],[73,41],[85,27],[106,24],[125,39],[130,68],[125,91],[111,80],[89,80],[73,93]], cloth.darkened(0.22))
	elif style == "braid":
		poly(canvas, [[78,42],[90,31],[113,32],[125,48],[123,85],[113,89],[85,83]], hair)
	canvas.draw_circle(Vector2(81,59), 5, skin.darkened(0.05))
	canvas.draw_circle(Vector2(119,59), 5, skin.darkened(0.05))
	poly(canvas, [[82,44],[91,35],[109,36],[119,46],[117,68],[109,80],[94,81],[84,70]], skin)
	poly(canvas, [[81,46],[83,35],[95,29],[112,33],[120,44],[115,53],[107,42],[92,44],[84,55]], hair)
	if style == "beard":
		poly(canvas, [[84,61],[91,68],[100,65],[109,68],[118,59],[115,80],[103,92],[89,81]], hair)
		line(canvas, Vector2(97,73), Vector2(107,73), skin.darkened(0.35), 1.3)
	else:
		line(canvas, Vector2(96,72), Vector2(105,72), Color("885d4d"), 1.4)
	line(canvas, Vector2(88,56), Vector2(95,55), hair, 2)
	line(canvas, Vector2(106,55), Vector2(113,56), hair, 2)
	canvas.draw_circle(Vector2(92,59), 1.7, INK)
	canvas.draw_circle(Vector2(109,59), 1.7, INK)
	line(canvas, Vector2(101,59), Vector2(99,66), skin.darkened(0.3), 1.2)
	if style == "braid":
		for i in 5:
			canvas.draw_circle(Vector2(122 + (i % 2) * 2, 70 + i * 7), 5 - i * 0.3, hair)
		line(canvas, Vector2(120,101), Vector2(128,101), trim, 3)
	elif style == "cap":
		poly(canvas, [[79,42],[85,29],[112,28],[123,43],[127,49],[78,49]], cloth.darkened(0.25))
		line(canvas, Vector2(79,45), Vector2(125,45), trim, 3)
	elif style == "wrap":
		poly(canvas, [[77,48],[80,34],[97,27],[117,33],[125,47],[114,42],[94,39],[84,49]], trim)
		line(canvas, Vector2(84,36), Vector2(115,40), cloth, 2)
	elif style == "crest":
		poly(canvas, [[85,37],[89,25],[105,21],[114,35]], Color("a46751"))
	# Held layers use actual item instances, with fixed hand attachment points.
	for item in worn:
		if type_of(item) == "shield": paint_equipment(canvas, item)
	for item in worn:
		if type_of(item) != "shield": paint_equipment(canvas, item)
	canvas.draw_circle(Vector2(58,162), 6, skin)
	canvas.draw_circle(Vector2(142,162), 6, skin)
	if not bool(resident.get("alive", true)):
		line(canvas, Vector2(54,63), Vector2(148,205), Color(0.45,0.2,0.15,0.6), 4)
		line(canvas, Vector2(148,63), Vector2(54,205), Color(0.45,0.2,0.15,0.6), 4)
	canvas.draw_set_transform(Vector2.ZERO)

static func paint_equipment(canvas: CanvasItem, item: Dictionary) -> void:
	var kind: String = type_of(item)
	var reinforced: bool = str(item.get("visual_variant", item.get("processing", "standard"))) == "reinforced"
	var wood := Color("8a5e39")
	var metal := Color("bec8c5")
	if str(item.get("material_id", "iron")) == "wood": wood = Color("b28a54")
	if bool(item.get("treated", false)): metal = Color("a9c5d4")
	var gold := Color("d6b66e")
	var quality: int = clampi(int(item.get("quality", 0)), 0, 5)
	match kind:
		"shield":
			poly(canvas, [[31,129],[77,129],[76,170],[66,191],[54,200],[41,189],[31,170]], wood)
			for x in [42,54,66]: line(canvas, Vector2(x,134), Vector2(x,183), wood.darkened(0.35), 1.5)
			var points := PackedVector2Array([Vector2(31,129),Vector2(77,129),Vector2(76,170),Vector2(66,191),Vector2(54,200),Vector2(41,189),Vector2(31,170),Vector2(31,129)])
			canvas.draw_polyline(points, metal, 5 if reinforced else 3, true)
			canvas.draw_circle(Vector2(54,157), 10, INK)
			canvas.draw_circle(Vector2(53,155), 7, metal)
			if reinforced:
				line(canvas, Vector2(35,137), Vector2(72,137), metal, 4)
				line(canvas, Vector2(36,176), Vector2(71,176), metal, 4)
			for i in quality: canvas.draw_circle(Vector2(44+i*5,144), 1.5, gold)
		"staff":
			line(canvas, Vector2(151,57), Vector2(137,231), INK, 8)
			line(canvas, Vector2(150,57), Vector2(136,230), wood, 5)
			poly(canvas, [[150,43],[161,51],[158,65],[147,73],[139,65],[142,51]], wood)
			canvas.draw_circle(Vector2(150,57), 6, Color("92a790"))
			if reinforced:
				for y in [84,92,196]: line(canvas, Vector2(143,y), Vector2(153,y), metal, 4)
			for i in quality: line(canvas, Vector2(141,113+i*6), Vector2(150,114+i*6), gold, 2)
		"axe":
			line(canvas, Vector2(151,89), Vector2(135,218), INK, 8)
			line(canvas, Vector2(151,89), Vector2(135,218), wood, 5)
			poly(canvas, [[148,89],[166,82],[179,89],[183,110],[174,126],[153,114],[145,114]], metal)
			line(canvas, Vector2(177,89), Vector2(180,110), Color("e8e5ce"), 3)
			if reinforced:
				poly(canvas, [[144,89],[136,85],[128,93],[127,109],[140,114],[146,110]], metal.darkened(0.12))
			for i in quality: line(canvas, Vector2(142,136+i*5), Vector2(149,137+i*5), gold, 2)
		"sword":
			poly(canvas, [[137,144],[145,144],[153,67],[148,51],[141,67]], metal)
			line(canvas, Vector2(146,68), Vector2(141,140), Color("e8e5ce"), 2)
			line(canvas, Vector2(127,147), Vector2(155,151), gold if quality > 0 else metal.darkened(0.25), 5)
			line(canvas, Vector2(141,152), Vector2(138,180), INK, 8)
			line(canvas, Vector2(141,152), Vector2(138,180), wood, 4)
			canvas.draw_circle(Vector2(138,182), 4, metal)
			if reinforced:
				line(canvas, Vector2(144,76), Vector2(139,137), metal.darkened(0.4), 3)
			for i in quality: line(canvas, Vector2(136,158+i*5), Vector2(144,159+i*5), gold, 2)
	# A titled item has an enamel mark on the same item, not an unrelated badge.
	if str(item.get("trait", "")) != "":
		canvas.draw_circle(Vector2(54,180) if kind == "shield" else Vector2(147,102), 3, gold)

static func paint_item(canvas: CanvasItem, rect: Rect2, item: Dictionary) -> void:
	var bounds: Rect2
	match type_of(item):
		"shield": bounds = Rect2(27, 125, 54, 80)
		"axe": bounds = Rect2(123, 79, 63, 143)
		"staff": bounds = Rect2(131, 39, 35, 198)
		_: bounds = Rect2(123, 47, 36, 142)
	var scale_factor: float = minf(rect.size.x / bounds.size.x, rect.size.y / bounds.size.y)
	var origin: Vector2 = rect.get_center() - bounds.get_center() * scale_factor
	canvas.draw_set_transform(origin, 0, Vector2.ONE * scale_factor)
	paint_equipment(canvas, item)
	canvas.draw_set_transform(Vector2.ZERO)
