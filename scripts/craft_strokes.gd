extends RefCounted

const ORIGIN := [Vector2(360,350), Vector2(510,330), Vector2(600,356), Vector2(640,342)]
const SCALE := [740.0, 570.0, 455.0, 420.0]
const PARTS := [[0,1,2], [0], [0], [0,1,2]]
const NAMES := [
	["Клинок", "Гарда", "Рукоять"],
	["Головка топора"],
	["Кристалл"],
	["Основа", "Обод", "Умбон"],
]
const BLADE := [Vector2(605,350), Vector2(774,350), Vector2(941,350)]
const RIVETS := [Vector2(537,215), Vector2(743,215), Vector2(640,501)]
const BOSS := Vector2(640,329)
const RUNES := [
	Vector2(269,301), Vector2(382,253), Vector2(482,447), Vector2(600,257),
	Vector2(731,447), Vector2(856,257), Vector2(1010,356),
]
const WEDGE := Vector2(806,330)
const HANDLE_RADIUS := 64.0

static func slot(kind: int, index: int) -> Rect2:
	match kind:
		0: return [Rect2(483,303,600,94), Rect2(417,227,66,246), Rect2(190,302,227,96)][index]
		1: return Rect2(632,185,252,338)
		2: return Rect2(RUNES.back() - Vector2(52,52), Vector2(104,104))
		_: return [Rect2(541,224,198,252), Rect2(514,192,252,329), Rect2(585,274,110,110)][index]

static func tray(kind: int, index: int) -> Rect2:
	match kind:
		1: return Rect2(943,250,184,218)
		2: return Rect2(551,549,178,92)
		_: return Rect2(318 + index * 220,550,204,92)

static func handle(step: int) -> Vector2:
	return BOSS + Vector2.from_angle(deg_to_rad(-120.0 + 50.0 * step)) * HANDLE_RADIUS

static func finish_points(kind: int) -> Array:
	match kind:
		0: return BLADE.duplicate()
		2: return RUNES.slice(4)
		3: return [handle(1), handle(2), handle(3)]
	return []

static func stroke(kind: int, stage: String, hits: Array, patches: Array) -> PackedVector2Array:
	var step := hits.count(1)
	if stage == "forge":
		if kind == 1:
			var end := WEDGE + Vector2.RIGHT * (60 - step * 25)
			return PackedVector2Array([end + Vector2.RIGHT * 158, end])
		if kind == 2: return PackedVector2Array([RUNES[step], RUNES[step+1]])
	if stage == "polish" and not patches.is_empty():
		if kind == 2: return PackedVector2Array([RUNES[6-patches.size()], patches[0]])
		if kind == 3: return PackedVector2Array([handle(3-patches.size()), patches[0]])
	return PackedVector2Array()

static func on_path(kind: int, path: PackedVector2Array, point: Vector2) -> bool:
	if kind == 3 and absf(point.distance_to(BOSS) - HANDLE_RADIUS) > 24: return false
	var nearest := Geometry2D.get_closest_point_to_segment(point, path[0], path[1])
	return point.distance_to(nearest) <= (26 if kind == 3 else 40)
