extends Control

const NODES := {"shop":Vector2(0.13,0.50), "quarry":Vector2(0.5,0.21), "woodlot":Vector2(0.5,0.76), "crossing":Vector2(0.87,0.50)}
const LABELS := {"shop":"Мастерская", "crossing":"Переправа", "quarry":"Каменоломня", "woodlot":"Лесозаготовка"}
const INK := Color("#ebdfc6")
const TRACKS := {"ridge_cut":Color("#dca168"), "river_track":Color("#76baa7")}

var campaign
func _init(state) -> void:
	campaign = state
	custom_minimum_size = Vector2(260,138)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func positions() -> Dictionary:
	var dots := {}
	for id in NODES: dots[id] = NODES[id] * size
	return dots

func party_point(expedition: Dictionary, points: Dictionary, middle: String) -> Vector2:
	var interval := 2 if middle == "quarry" else 4
	if expedition.returning:
		var left := clampf(float(expedition.return_left) / interval,0,1)
		return points[middle].lerp(points.crossing,(left-0.5)*2) if left > 0.5 else points.shop.lerp(points[middle],left*2)
	var fraction := clampf(1.0-float(expedition.next_event)/interval,0,1)
	if int(expedition.step) == 0: return points.shop.lerp(points[middle],fraction)
	return points[middle].lerp(points.crossing,fraction)

func place_label(id: String) -> String:
	return LABELS[id] if id in ["shop","crossing"] or id in campaign.known_places else "Стоянка ?"

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#232d2a"))
	var points := positions()
	var font := get_theme_default_font()
	for route in TRACKS:
		var middle := "quarry" if route == "ridge_cut" else "woodlot"
		draw_polyline(PackedVector2Array([points.shop,points[middle],points.crossing]),TRACKS[route],3,true)
	for id in NODES:
		var pos: Vector2 = points[id]
		var surveyed: bool = id in ["shop","crossing"] or id in campaign.known_places
		draw_circle(pos,6,INK if surveyed else Color("#aea995"),true,-1,true)
		draw_circle(pos,3,Color("#232d2a"),true,-1,true)
		var title := place_label(id)
		var text_width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
		draw_string(font,Vector2(clampf(pos.x-text_width/2,2,size.x-text_width-2),pos.y+21),title,HORIZONTAL_ALIGNMENT_LEFT,-1,14,INK)
	var count_by_road := {}
	for expedition in campaign.expeditions:
		var route: String = expedition.get("road_id","")
		if not TRACKS.has(route): continue
		var point := party_point(expedition,points,"quarry" if route=="ridge_cut" else "woodlot")
		var lane := int(count_by_road.get(route,0))
		count_by_road[route] = lane + 1
		point.y += -7-lane*13 if route=="ridge_cut" else 7+lane*13
		draw_circle(point,9,TRACKS[route],true,-1,true)
		var marker := str(int(expedition.group)+1) if int(expedition.group)>=0 else "С"
		draw_string(font,point+Vector2(-4,4),marker,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#17201e"))
