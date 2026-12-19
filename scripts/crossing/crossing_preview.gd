extends Control

const Battle = preload("res://scripts/battle/crossing_battle.gd")
const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const GOLD := Color("edc984")
const MINT := Color("8edab5")
const RED := Color("ff967d")
const INK := Color("192522")

var info: Dictionary
var entry: String
var step := 0.0
var origin := Vector2.ZERO

func _init(data: Dictionary, entrance: String) -> void:
	info = data
	entry = entrance
	custom_minimum_size = Vector2(222,154)
	resized.connect(_fit)

func _fit() -> void:
	var grid := Vector2(Battle.ROWS[0].length(),Battle.ROWS.size())
	step = floorf(minf(size.x / grid.x,size.y / grid.y))
	origin = ((size - grid * step) * 0.5).floor()
	queue_redraw()

func tile_rect(cell: int) -> Rect2:
	var width: int = Battle.ROWS[0].length()
	var offset := Vector2(cell % width,cell / width)
	return Rect2(origin + offset * step,Vector2.ONE * step).grow(-1)

func entrance_at(point: Vector2) -> String:
	for id in info.entries:
		for cell in Battle.ENTRIES[id]:
			if tile_rect(cell).has_point(point): return id
	return ""

func _get_tooltip(at_position: Vector2) -> String:
	var id := entrance_at(at_position)
	return Recon.ENTRIES.get(id,tooltip_text)

func _draw() -> void:
	for y in Battle.ROWS.size():
		var tiles: String = Battle.ROWS[y]
		for x in tiles.length():
			if tiles[x] == " ": continue
			var rect := tile_rect(y * tiles.length() + x)
			_terrain(rect,tiles[x])
	for id in info.entries:
		_entrance(id)
	for cell in info.patrol_positions:
		var pos := tile_rect(cell).get_center()
		draw_colored_polygon(PackedVector2Array([pos + Vector2(-8,0),pos + Vector2(0,-9),pos + Vector2(8,0),pos + Vector2(0,9)]),RED)
		draw_circle(pos,3,INK)
	_ferry(tile_rect(info.ferry))

func _terrain(rect: Rect2, tile: String) -> void:
	var pos := rect.get_center()
	var terrain := Color("41554a")
	if tile == "~": terrain = Color("285762")
	if tile == "g": terrain = Color("826849")
	draw_rect(rect,terrain)
	if tile == "~":
		draw_polyline(PackedVector2Array([pos + Vector2(-6,1),pos + Vector2(-2,-1),pos + Vector2(2,1),pos + Vector2(6,-1)]),Color("5c939b"),1.5,true)
	if tile == "^":
		draw_colored_polygon(PackedVector2Array([pos + Vector2(-8,5),pos + Vector2(0,-7),pos + Vector2(8,5)]),Color("758477"))

func _entrance(id: String) -> void:
	var cells: Array = Battle.ENTRIES[id]
	for cell in cells:
		draw_rect(tile_rect(cell),MINT if id == entry else Color("598776"))
	var pos := tile_rect(cells.front()).get_center()
	var arrow := PackedVector2Array([Vector2(-4,-6),Vector2(4,0),Vector2(-4,6)])
	var angle := -PI * 0.5 if id == "landing" else 0.0
	draw_polyline(Transform2D(angle,pos) * arrow,INK if id == entry else MINT,3,true)

func _ferry(rect: Rect2) -> void:
	var pos := rect.get_center()
	draw_rect(rect,GOLD)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-9,1),pos + Vector2(9,1),pos + Vector2(5,6),pos + Vector2(-5,6)]),INK)
	draw_line(pos + Vector2(-1,0),pos + Vector2(-1,-7),INK,2)
	draw_line(pos + Vector2(-1,-6),pos + Vector2(5,-3),INK,3)
