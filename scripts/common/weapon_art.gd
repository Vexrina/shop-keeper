extends Control
## The same transparent item illustrations are used on the bench and in inventories.

const PATHS = ["res://assets/art/sword.png","res://assets/art/axe.png","res://assets/art/staff.png"]
const BOUNDS = [Rect2(10,230,1650,515),Rect2(10,290,1662,450),Rect2(10,400,1650,130)]
const RANGES = [[[0.31,1.0],[0.238,0.33],[0.0,0.24]],[[0.79,1.0],[0.85,0.91],[0.0,0.86]],[[0.91,1.0],[0.88,0.93],[0.0,0.885]]]
static var texture_cache: Dictionary = {}
var kind: int = 0
var parts: Array = [true,true,true]
var polished: bool = true
var warmth: float = 0.0
var item: Dictionary = {}:
	set(value):
		item = value
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	if not item.is_empty():
		preload("res://scripts/common/character_art.gd").paint_item(self, Rect2(Vector2.ZERO, size), item)
	else:
		paint(self,Rect2(Vector2.ZERO,size),kind,parts,polished,warmth)

static func sprite(index: int) -> Dictionary:
	if texture_cache.has(index): return texture_cache[index]
	var texture: Texture2D = load(PATHS[index])
	var image: Image = texture.get_image()
	var bounds: Rect2 = BOUNDS[index]
	var tight_parts: Array = []
	for limits in RANGES[index]:
		var slice := Rect2i(int(bounds.position.x+bounds.size.x*float(limits[0])),int(bounds.position.y),maxi(1,int(bounds.size.x*(float(limits[1])-float(limits[0])))),int(bounds.size.y))
		var tight: Rect2i = image.get_region(slice).get_used_rect()
		tight.position += slice.position
		tight_parts.append(Rect2(tight))
	texture_cache[index] = {"texture":texture,"bounds":bounds,"parts":tight_parts}
	return texture_cache[index]

static func fitted(rect: Rect2, source: Rect2) -> Rect2:
	var factor: float = minf(rect.size.x/maxf(1,source.size.x),rect.size.y/maxf(1,source.size.y))
	var dimensions: Vector2 = source.size*factor
	return Rect2(rect.get_center()-dimensions/2,dimensions)

static func paint(canvas: CanvasItem, rect: Rect2, kind: int = 0, parts: Array = [true,true,true], polished: bool = true, warmth: float = 0.0, component_preview: bool = false) -> void:
	if kind == 3:
		paint_shield(canvas,rect,parts,polished,warmth,component_preview)
		return
	var data: Dictionary = sprite(clampi(kind,0,2))
	var source: Rect2 = data.bounds
	var destination: Rect2 = fitted(rect,source)
	var color := Color.WHITE if polished else Color(0.72,0.69,0.63)
	color = color.lerp(Color(1.0,0.68,0.38),warmth)
	if component_preview:
		for index in 3:
			if not parts[index]: continue
			var crop: Rect2 = data.parts[index]
			canvas.draw_texture_rect_region(data.texture,fitted(rect,crop),crop,color)
		return
	if parts.all(func(value): return value):
		canvas.draw_texture_rect_region(data.texture,Rect2(destination.position+Vector2(2,4),destination.size),source,Color(0,0,0,0.38))
		canvas.draw_texture_rect_region(data.texture,destination,source,color)
		return
	# An unassembled item's silhouette is a guide, with placed parts drawn at full opacity.
	canvas.draw_texture_rect_region(data.texture,destination,source,Color(1,0.9,0.7,0.14))
	for index in 3:
		if not parts[index]: continue
		var limits: Array = RANGES[kind][index]
		var start: float = float(limits[0])
		var width: float = float(limits[1])-start
		var crop := Rect2(source.position+Vector2(source.size.x*start,0),Vector2(source.size.x*width,source.size.y))
		var target := Rect2(destination.position+Vector2(destination.size.x*start,0),Vector2(destination.size.x*width,destination.size.y))
		canvas.draw_texture_rect_region(data.texture,target,crop,color)

static func paint_shield(canvas: CanvasItem, rect: Rect2, parts: Array, polished: bool, warmth: float, component_preview: bool) -> void:
	var target: Rect2 = fitted(rect,Rect2(0,0,150,180))
	var center: Vector2 = target.get_center()
	var scale: float = target.size.y / 180.0
	var polygon := PackedVector2Array()
	for point in [Vector2(-65,-75),Vector2(65,-75),Vector2(60,15),Vector2(35,55),Vector2(0,85),Vector2(-35,55),Vector2(-60,15)]: polygon.append(center+point*scale)
	if not component_preview: canvas.draw_colored_polygon(polygon,Color(0.9,0.8,0.6,0.16))
	if parts[0]:
		canvas.draw_colored_polygon(polygon,Color("705137").lerp(Color("a47b45"),warmth))
		for offset in [-35,0,35]: canvas.draw_line(center+Vector2(offset,-65)*scale,center+Vector2(offset,40)*scale,Color("382d24"),maxf(1,2*scale),true)
	var metal := Color("c5c7b8") if polished else Color("777c73")
	if parts[1]:
		var outline := polygon.duplicate()
		outline.append(polygon[0])
		canvas.draw_polyline(outline,metal,maxf(2,7*scale),true)
	if parts[2]:
		canvas.draw_circle(center,23*scale,Color("414b47"))
		canvas.draw_circle(center-Vector2(2,3)*scale,18*scale,metal)
