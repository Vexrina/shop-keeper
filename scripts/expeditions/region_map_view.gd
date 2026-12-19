extends Control

const Region = preload("res://scripts/expeditions/region_slice.gd")
const Supply = preload("res://scripts/market/supply_rules.gd")
const Landscape = preload("res://scripts/expeditions/region_landscape.gd")
const NODES := {"shop":Vector2(0.13,0.50), "quarry":Vector2(0.5,0.21), "woodlot":Vector2(0.5,0.76), "crossing":Vector2(0.87,0.50)}
const LABELS := {"shop":"Мастерская", "crossing":"Переправа", "quarry":"Каменоломня", "woodlot":"Лесозаготовка"}
const INK := Color("fbefd4")
const DARK := Color("192522")
const BRASS := Color("e1b46f")
const TRACKS := {"ridge_cut":Color("ffbb65"), "river_track":Color("64e4cf")}
const BENDS := {
	"ridge_cut":[Vector2(0.21,0.46),Vector2(0.304,0.366),Vector2(0.373,0.276),Vector2(0.438,0.279),
		Vector2(0.59,0.268),Vector2(0.68,0.363),Vector2(0.758,0.357),Vector2(0.808,0.401)],
	"river_track":[Vector2(0.217,0.55),Vector2(0.289,0.622),Vector2(0.347,0.635),Vector2(0.414,0.74),
		Vector2(0.593,0.736),Vector2(0.661,0.632),Vector2(0.762,0.585),Vector2(0.812,0.538)]
}

var campaign
var selected_road := "":
	set(value):
		selected_road = value
		queue_redraw()
var landscape: Landscape
var labels := {}
var annotations: Array[Callable] = []
var markers: Array[Rect2] = []
var landmarks: Array[Rect2] = []
var tracks := {}

func _init(state) -> void:
	campaign = state
	custom_minimum_size = Vector2(260,138)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_resize)

func _ready() -> void:
	_resize()

func _compact() -> bool:
	return size.y < 220 or size.x < 420

func _resize() -> void:
	if not is_inside_tree(): return
	if not _compact() and not landscape:
		landscape = Landscape.new()
		add_child(landscape)
	tracks.clear()
	queue_redraw()

func positions() -> Dictionary:
	var dots := {}
	for id in NODES: dots[id] = NODES[id] * size
	return dots

func party_point(expedition: Dictionary, points: Dictionary, middle: String) -> Vector2:
	var road := Region.road(expedition.road_id)
	if expedition.returning:
		var left := clampf(float(expedition.return_left) / road.return_hours,0,1)
		if expedition.get("purpose") in [Region.SCOUT,Region.RESCUE] and expedition.has("next_event"):
			var outbound := Region.outbound_elapsed(expedition)
			var duration := Region.homeward_hours(expedition.road_id,outbound)
			left = minf(1.0,float(expedition.return_left)/duration) * outbound / (2.0 * road.interval)
		return points[middle].lerp(points.crossing,(left-0.5)*2) if left > 0.5 else points.shop.lerp(points[middle],left*2)
	var fraction := clampf(1.0-float(expedition.next_event)/road.interval,0,1)
	if int(expedition.step) == 0: return points.shop.lerp(points[middle],fraction)
	return points[middle].lerp(points.crossing,fraction)

func place_label(id: String) -> String:
	return LABELS[id] if id in ["shop","crossing"] or id in campaign.known_places else "Стоянка ?"

func landing_status() -> String:
	if not campaign.get("crossing") is Dictionary: return ""
	var contract: Dictionary = campaign.crossing.contract
	if contract.stage == "returned": return "Настил починен" if contract.repaired else "Нужен ремонт"
	if campaign.crossing.intel.landing: return "Настил найден"
	return ""

func _survey() -> Dictionary:
	var intel: Dictionary = {}
	var contract: Dictionary = {}
	if campaign.get("crossing") is Dictionary:
		intel = campaign.crossing.intel
		contract = campaign.crossing.contract
	var returned: bool = contract.get("stage") == "returned"
	return {
		"quarry":"quarry" in campaign.known_places, "woodlot":"woodlot" in campaign.known_places,
		"repair":returned and contract.repaired, "broken":returned and not contract.repaired,
		"landing":not returned and intel.get("landing",false),
		"patrol":not returned and intel.get("patrol",false),
		"people":not returned and intel.get("people",0) > 0
	}

func _draw() -> void:
	var compact := _compact()
	var survey := _survey()
	labels.clear()
	markers.clear()
	landmarks.clear()
	if compact:
		draw_rect(Rect2(Vector2.ZERO,size),DARK)
	else:
		landscape.reveal(survey)
		draw_texture_rect(landscape.get_texture(),Rect2(Vector2.ZERO,size),false)
		landmarks.append(Rect2(Vector2(0.073,0.27)*size,Vector2(0.11,0.21)*size))
		landmarks.append(Rect2(Vector2(0.81,0.31)*size,Vector2(0.14,0.19)*size))
		if survey.quarry: landmarks.append(Rect2(Vector2(0.45,0.10)*size,Vector2(0.09,0.13)*size))
		if survey.woodlot: landmarks.append(Rect2(Vector2(0.41,0.60)*size,Vector2(0.15,0.13)*size))
	var points := positions()
	for route in Region.ROAD_IDS:
		if not tracks.has(route): tracks[route] = _path(route,points,compact)
		_road(route,tracks[route])
	var last := ""
	if campaign.get("crossing") is Dictionary: last = campaign.crossing.intel.last_place
	var status := landing_status()
	for id in NODES:
		var pos: Vector2 = points[id]
		var known: bool = id in ["shop","crossing"] or id in campaign.known_places
		var radius := 5.0 if compact else (8.0 if known and last != id else 12.0)
		landmarks.append(Rect2(pos-Vector2.ONE*radius,Vector2.ONE*2*radius))
		annotations.append(_pin.bind(pos,known,last == id,radius,compact))
		if known or compact:
			var offset := 18.0 if compact else 25.0
			if id == "quarry": offset = -offset if compact else -size.y*0.15
			if id == "quarry" and compact and status != "": pos.x = minf(pos.x,size.x-193)
			_caption(id,place_label(id),pos + Vector2(0,offset),INK)
	if not compact and survey.patrol:
		_caption("patrol","Дозор",Vector2(0.755,0.15)*size,Color("ffb29c"))
	if status != "":
		var center := Vector2(size.x-76,15) if compact else Vector2(0.836,0.805)*size
		var tint := Color("ffae8c") if survey.broken else Color("94eaca")
		_caption("landing",status,center,tint)
	for trip in campaign.expeditions:
		var route: String = trip.get("road_id","")
		if not TRACKS.has(route): continue
		var point := party_point(trip,points,Region.road(route).via)
		_party(trip,_on_track(tracks[route],point),compact)
	if campaign.get("supply") is Dictionary:
		for resource in campaign.supply:
			_caravan(resource,points,compact)
	for paint in annotations: paint.call()
	annotations.clear()

func _caravan(resource: String, points: Dictionary, compact: bool) -> void:
	var deal: Dictionary = campaign.supply[resource]
	if not deal.has("due"): return
	var route: String = Supply.ARTELS[resource].road
	var remaining: int = deal.due-campaign.hours
	var road := Region.road(route)
	var progress := 1.0-absf(1.0-2.0*remaining/Supply.duration(resource,deal.get("group",-1)))
	if deal.mode == "active":
		if remaining > road.interval: return
		progress = float(remaining)/road.interval
	var point := _caravan_point(route,points,progress)
	var box := _marker_box(point,Vector2(26 if compact else 57,24),-1 if route == "ridge_cut" else 1)
	markers.append(box)
	draw_line(point,box.get_center(),BRASS,2,true)
	annotations.append(_draw_caravan.bind(box,remaining,compact))

func _caravan_point(route: String, points: Dictionary, progress: float) -> Vector2:
	return _on_track(tracks[route],points.shop.lerp(points[Region.road(route).via],progress))

func _draw_caravan(box: Rect2, remaining: int, compact: bool) -> void:
	draw_rect(box,DARK)
	draw_rect(box,BRASS,false,1)
	var center := box.position+Vector2(13,11)
	draw_rect(Rect2(center+Vector2(-7,-5),Vector2(14,8)),BRASS)
	for x in [-4,4]: draw_circle(center+Vector2(x,6),2,INK)
	if not compact: _word("%dч" % remaining,box.position+Vector2(39,12),13,INK)

func _path(route: String, points: Dictionary, compact: bool) -> PackedVector2Array:
	var middle: Vector2 = points[Region.road(route).via]
	if compact: return PackedVector2Array([points.shop,middle,points.crossing])
	var path := PackedVector2Array([points.shop])
	for i in BENDS[route].size():
		if i == 4: path.append(middle)
		path.append(BENDS[route][i]*size)
	path.append(points.crossing)
	var curve := Curve2D.new()
	for i in path.size():
		var tangent := (path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)])/7.0
		curve.add_point(path[i],-tangent,tangent)
	return curve.get_baked_points()

func _on_track(path: PackedVector2Array, point: Vector2) -> Vector2:
	for i in range(1,path.size()):
		if point.x <= path[i].x:
			return path[i-1].lerp(path[i],inverse_lerp(path[i-1].x,path[i].x,point.x))
	return path[-1]

func _road(route: String, path: PackedVector2Array) -> void:
	var active := selected_road == "" or selected_road == route
	var width := 5.0 if selected_road == route else (3.5 if active else 2.0)
	var color: Color = TRACKS[route]
	draw_polyline(path,Color("202321"),width+3.0,true)
	draw_polyline(path,color if active else color.darkened(0.36),width,true)
	if selected_road != route: return
	for i in range(7,path.size()-2,12):
		var direction := path[i-1].direction_to(path[i+1])
		var tail := path[i]-direction*4
		var side := direction.orthogonal()*3.5
		draw_polyline(PackedVector2Array([tail+side,path[i],tail-side]),DARK,2.0,true)

func _pin(pos: Vector2, known: bool, surveyed: bool, radius: float, compact: bool) -> void:
	draw_circle(pos,radius+2,DARK,true,-1,true)
	draw_circle(pos,radius,BRASS if known else INK,true,-1,true)
	draw_circle(pos,radius-2,DARK,true,-1,true)
	if surveyed and not compact:
		_eye(pos,INK)
	elif known or compact:
		draw_circle(pos,radius-4,INK,true,-1,true)
	else:
		_word("?",pos,15,INK)

func _word(title: String, center: Vector2, height: int, color: Color) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,height).x
	var baseline := (font.get_ascent(height)-font.get_descent(height))*0.5
	draw_string(font,(center+Vector2(-0.5*width,baseline)).round(),title,HORIZONTAL_ALIGNMENT_LEFT,-1,height,color)

func _caption(id: String, title: String, center: Vector2, tint: Color) -> void:
	var height := 12 if _compact() else (16 if size.x >= 740 else 15)
	var width := get_theme_default_font().get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,height).x
	var half := Vector2(ceilf(width*0.5)+8,ceilf(height*0.5)+(3 if _compact() else 4))
	center = center.round().clamp(half+Vector2.ONE*3,size-half-Vector2.ONE*3)
	var rect := Rect2(center-half,2*half)
	labels[id] = rect
	annotations.append(_draw_caption.bind(rect,title,height,tint))

func _draw_caption(rect: Rect2, title: String, height: int, tint: Color) -> void:
	draw_rect(rect,DARK)
	draw_rect(rect,BRASS.darkened(0.22),false,1)
	_word(title,rect.get_center(),height,tint)

func _eye(pos: Vector2, color: Color) -> void:
	var eye := PackedVector2Array()
	for offset in [Vector2(-8,0),Vector2(-4,-3),Vector2(0,-4),Vector2(4,-3),Vector2(8,0),Vector2(4,3),Vector2(0,4),Vector2(-4,3)]:
		eye.append(pos+offset)
	draw_circle(pos,7,DARK,true,-1,true)
	draw_colored_polygon(eye,color)
	draw_circle(pos,2.5,DARK,true,-1,true)

func _party(trip: Dictionary, point: Vector2, compact: bool) -> void:
	var scout: bool = trip.get("purpose") == Region.SCOUT
	var radius := 10 if compact else 13
	var sign_y := -1 if trip.get("road_id") == "ridge_cut" else 1
	var box := _marker_box(point,Vector2(2*radius,2*radius+(12 if scout else 0)),sign_y)
	markers.append(box)
	var pos := box.get_center()+Vector2(0,6 if scout else 0)
	var color: Color = TRACKS.get(trip.get("road_id",""),BRASS)
	draw_line(point,pos,DARK,4,true)
	draw_line(point,pos,color,2,true)
	annotations.append(_draw_party.bind(trip,pos,radius,color,scout))

func _draw_party(trip: Dictionary, pos: Vector2, radius: int, color: Color, scout: bool) -> void:
	draw_circle(pos,radius+2,DARK,true,-1,true)
	draw_circle(pos,radius,color,true,-1,true)
	var direction := Vector2.LEFT if trip.returning else Vector2.RIGHT
	var tip := pos+direction*(radius-1)
	draw_colored_polygon(PackedVector2Array([tip,tip-direction*4+Vector2.UP*4,tip-direction*4+Vector2.DOWN*4]),DARK)
	var marker := str(int(trip.group)+1) if int(trip.group)>=0 else "С"
	_word(marker,pos-direction*2,radius+3,DARK)
	if scout: _eye(pos+Vector2.UP*(radius+4),INK)

func _marker_box(point: Vector2, extent: Vector2, side: int) -> Rect2:
	var box := Rect2(Vector2.ZERO,extent)
	var best := INF
	for shift in [0,-1,1,-2,2,-3,3]:
		for dy in [side,-side,0,2*side,-2*side]:
			if shift == 0 and dy == 0: continue
			var offset := Vector2(shift*(extent.x+6),dy*(extent.y*0.5+13))
			var candidate := Rect2((point+offset-extent*0.5).round(),extent)
			if offset.length_squared() < best and _free_space(candidate):
				box = candidate
				best = offset.length_squared()
	return box

func _free_space(rect: Rect2) -> bool:
	if not Rect2(Vector2.ZERO,size).encloses(rect.grow(3)): return false
	for box in labels.values():
		if rect.grow(3).intersects(box): return false
	for box in landmarks:
		if rect.grow(3).intersects(box): return false
	for box in markers:
		if rect.grow(5).intersects(box): return false
	return true
