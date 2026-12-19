extends "res://scripts/expeditions/region_map_view.gd"

signal zone_picked(index: int)
signal local_requested
signal story_requested

const Atlas = preload("res://scripts/expeditions/azgaar_region.gd")
const District = preload("res://scripts/expeditions/world_landscape.gd")
const PLACEMENTS := {
	"zone0":Vector2(0.79,0.22),"zone1":Vector2(0.20,0.25),
	"zone2":Vector2(0.79,0.81),"crossing":Vector2(0.20,0.51)
}
const WATERWAY := Color("78dfd6")
const ROUTE := Color("ffe198")

var selected_zone := -1:
	set(value):
		selected_zone = value
		queue_redraw()
var buttons := {}
var story_place := ""
var frame := Rect2()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(600,340)
	for i in campaign.ZONES.size():
		var zone: Dictionary = campaign.ZONES[i]
		var title := "%s  ·  %d ч" % [zone.name,zone.hours]
		var hint := "%s\n%d ч туда  ·  %d ч обратно  ·  Враг %d" % [zone.description,zone.hours,int(zone.hours)/2,zone.power]
		var button := _button("zone%d"%i,title,hint,zone_picked.emit.bind(i))
		if campaign.zones[i].control != "friendly":
			button.add_theme_color_override("font_color",Color("ffad94"))
			button.tooltip_text = ("Занята врагом" if campaign.zones[i].control == "occupied" else "Потеряна") + "\n" + hint
	_button("crossing","Переправа  ›","Тропы, разведка и обозы",local_requested.emit)
	var story: Dictionary = campaign.story_marker()
	if not story.is_empty():
		story_place = story.place
		var quest := _button("story","◆  "+story.label,story.label,story_requested.emit)
		quest.add_theme_color_override("font_color",ROUTE)
	_resize()

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse: return
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	for site in Atlas.SITES:
		if project(Atlas.SITES[site]).distance_to(event.position) > 13: continue
		var id: String = site if buttons.has(site) else "story"
		if id == "story" and site != story_place: continue
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			buttons[id].pressed.emit()
		return

func _button(id: String, title: String, hint: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.tooltip_text = hint
	button.add_theme_font_size_override("font_size",15)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	button.mouse_entered.connect(queue_redraw)
	button.mouse_exited.connect(queue_redraw)
	add_child(button)
	buttons[id] = button
	return button

func _resize() -> void:
	if not is_inside_tree() or size.x < 1 or size.y < 1: return
	if not landscape:
		landscape = District.new()
		add_child(landscape)
	var scale_factor := minf(size.x/Atlas.BOUNDS.size.x,size.y/Atlas.BOUNDS.size.y)
	frame.size = Atlas.BOUNDS.size*scale_factor
	frame.position = (size-frame.size)*0.5
	for id in buttons:
		var button: Button = buttons[id]
		var at: Vector2 = PLACEMENTS.get(id,Vector2(0.78,0.54))
		if id == "story" and story_place in ["crossing","zone1"]: at = Vector2(0.22,0.72)
		button.size = button.get_combined_minimum_size()
		button.position = (at*size-button.size*0.5).clamp(Vector2.ONE*4,size-button.size-Vector2.ONE*4).round()
	queue_redraw()

func project(at: Vector2) -> Vector2:
	return frame.position+Atlas.uv(at)*frame.size

func positions() -> Dictionary:
	var dots := {}
	for place in Atlas.SITES: dots[place] = project(Atlas.SITES[place])
	return dots

func _route(path: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for point in path: line.append(project(point))
	return line

func _draw() -> void:
	if not landscape: return
	draw_rect(Rect2(Vector2.ZERO,size),DARK)
	draw_texture_rect(landscape.get_texture(),frame,false)
	labels.clear()
	markers.clear()
	landmarks.clear()
	for byway in Atlas.BYWAYS: draw_polyline(_route(byway),Color("f7dea3b8"),1.7,true)
	var focus := "zone%d"%selected_zone
	for id in buttons:
		var button: Button = buttons[id]
		labels[id] = button.get_rect()
		if button.is_hovered(): focus = story_place if id == "story" else id
	var points := positions()
	for id in ["zone1","zone2","crossing",focus]:
		if not Atlas.PATHS.has(id): continue
		var path := _route(Atlas.PATHS[id])
		var active: bool = id == focus
		draw_polyline(path,DARK,7 if active else 5,true)
		draw_polyline(path,ROUTE if active else BRASS,4 if active else 2.7,true)
	for id in buttons:
		var site: String = story_place if id == "story" else id
		var anchor: Vector2 = points[site]
		var center: Vector2 = labels[id].get_center()
		draw_line(anchor,center,DARK,3.5,true)
		draw_line(anchor,center,ROUTE if site == focus or id == "story" else BRASS,1.5,true)
	for id in points:
		var point: Vector2 = points[id]
		var tint := ROUTE if id in [focus,story_place] else (WATERWAY if id == "crossing" else BRASS)
		var radius := 8 if id in [focus,story_place] else 5
		draw_circle(point,radius+2,DARK,true,-1,true)
		draw_circle(point,radius,tint,true,-1,true)
		landmarks.append(Rect2(point-Vector2.ONE*10,Vector2.ONE*20))
	_caption("shop","Калайон",points.shop+Vector2(59,0),INK)
	_caption("thylis","Тилис",points.thylis+Vector2(49,0),INK)
	_caption("north","Лугесинди",points.zone0+Vector2(0,-38),INK)
	_caption("port","Аброс",project(Atlas.ABROS)+Vector2(-20,19),INK)
	for trip in campaign.expeditions:
		_party(trip,trip_point(trip),false)
	for resource in campaign.supply:
		_caravan(resource,points,false)
	for paint in annotations: paint.call()
	annotations.clear()

func trip_point(trip: Dictionary) -> Vector2:
	var target := "zone%d"%trip.zone
	var zone: Dictionary = campaign.ZONES[int(trip.zone)]
	var duration := int(zone.hours)
	var back := maxi(2,duration/2)
	var elapsed := (int(trip.step)+1)*3-int(trip.next_event)
	if trip.has("road_id"):
		target = "crossing"
		var path := Region.itinerary(trip.road_id)
		duration = path.outbound_hours
		back = path.return_hours
		elapsed = Region.outbound_elapsed(trip)
		if trip.purpose in [Region.SCOUT,Region.RESCUE]:
			back = Region.homeward_hours(trip.road_id,elapsed)
		elif int(trip.step) >= 2:
			elapsed = duration
	elif trip.purpose == "delivery":
		target = "thylis"
		elapsed = duration if trip.returning else duration-int(trip.next_event)
		if campaign.story.flood == "detour": back = 6
	var progress := clampf(float(elapsed)/duration,0,1)
	if trip.returning: progress *= clampf(float(trip.return_left)/back,0,1)
	var curve := Curve2D.new()
	for point in Atlas.PATHS[target]: curve.add_point(project(point))
	return curve.sample_baked(curve.get_baked_length()*progress)

func _caravan_point(_route_id: String, points: Dictionary, progress: float) -> Vector2:
	return points.shop.lerp(points.crossing,progress*0.5)
