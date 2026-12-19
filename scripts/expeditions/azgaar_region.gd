extends RefCounted

# universe/world/Карта мира Azgaar — актуальная.map (1.156.0, 2026-11-16, seed 441424720).
# Координаты в пикселях исходного листа 1456×868, север сверху. Границы государств не переносим.
const BOUNDS := Rect2(985,347,134,94)
const KALAION := Vector2(1051.31,386.31)
const LUGHESYNDI := Vector2(1045.93,367.88)
const ABROS := Vector2(1034.84,377.24)
const THYLIS := Vector2(1057.86,413.62)

# Дорога 311 через Калайон. Участок 310 до Аброса, затем на юге дорога 325 от Тилиса.
const NORTH := [KALAION,Vector2(1049.67,380.56),LUGHESYNDI]
const SOUTH := [KALAION,Vector2(1046.92,390.93),Vector2(1045.9,395.33),Vector2(1044.11,400.05),Vector2(1044.45,405.44),Vector2(1049.64,410.5),THYLIS]
const MINE := (LUGHESYNDI+ABROS)*0.5
const PASS := Vector2(1058.85,424.47)
const CROSSING := Vector2(1043.55,391.15)
const SITES := {"shop":KALAION,"thylis":THYLIS,"crossing":CROSSING,"zone0":LUGHESYNDI,"zone1":MINE,"zone2":PASS}
const PATHS := {
	"zone0":NORTH,
	"zone1":NORTH+[MINE],
	"zone2":SOUTH+[PASS],
	"thylis":SOUTH,
	"crossing":[KALAION,SOUTH[1],CROSSING]
}
const BYWAYS := [
	[Vector2(996.19,370.09),Vector2(997.95,375.29),Vector2(1005.75,379.97),Vector2(1006.35,386.91),Vector2(1012.47,394.99),Vector2(1024.71,398.16)],
	[Vector2(1003.28,368.87),Vector2(996.19,370.09)],
	[Vector2(1012.47,394.99),Vector2(1008.26,403.16),Vector2(1004.63,405.59),Vector2(991.15,403.02)],
	[Vector2(1004.63,405.59),Vector2(1002.28,419.39),Vector2(1013.78,423.17)],
	[Vector2(1021.85,406.55),Vector2(1013.78,423.17)],
	[Vector2(1021.85,406.55),Vector2(1024.71,398.16)],
	[Vector2(1038.4,422.77),Vector2(1029.09,420.7),Vector2(1013.78,423.17)],
	[Vector2(1026.35,382.84),Vector2(1034.84,377.24)],
	[Vector2(1003.28,368.87),Vector2(1014.75,369.6),Vector2(1027.98,364.06)],
	[Vector2(1026.35,382.84),Vector2(1024.71,398.16)],
	[Vector2(1037.74,362.38),Vector2(1034.84,377.24)],
	[Vector2(1045.93,367.88),Vector2(1037.74,362.38)],
	[MINE,ABROS],[THYLIS,Vector2(1070.35,410.25)],[PASS,Vector2(1063.22,429.68)]
]

# Средняя линия Гротреллы между берегами river9. Паром в ячейке 1971 западнее тракта.
const GROTRELLA := [
	Vector2(1003.7,350.25),Vector2(1003.6,354.2),Vector2(1006.95,359.6),Vector2(1011.8,363.9),
	Vector2(1014.75,369.6),Vector2(1019.55,371.85),Vector2(1025.05,372.45),Vector2(1029.65,375.15),
	Vector2(1032.75,375.1),Vector2(1035.3,376.85),Vector2(1037.6,381.85),Vector2(1041.65,385.9),
	Vector2(1043.55,391.15),Vector2(1042.55,393.8),Vector2(1043.45,396.8),Vector2(1042,399.4),
	Vector2(1038.4,401.2),Vector2(1036,404.7),Vector2(1032.2,406.2),
]

# Высоты grid.cells.h в границах BOUNDS, усреднение четырёх соседей с весом 1/d².
const ELEVATIONS := [
	[44,45,47,47,54,55,55,56,57,55,52,52,51,50,50],
	[47,47,49,51,54,52,55,55,55,54,53,53,52,49,48],
	[49,50,50,54,51,50,55,57,55,53,54,54,52,50,49],
	[53,51,52,58,56,54,56,59,60,55,52,54,52,51,50],
	[54,57,60,61,60,57,58,61,57,54,54,56,53,50,49],
	[56,57,61,65,64,63,59,60,59,58,60,60,55,51,49],
	[57,59,58,62,69,68,64,64,65,62,62,60,56,53,50],
	[56,59,58,63,71,72,71,72,75,69,63,58,56,54,50],
	[53,54,58,64,70,74,71,78,78,69,61,55,53,48,47],
	[45,50,58,67,70,73,77,79,76,68,61,57,51,48,46],
	[40,48,58,67,69,73,77,77,72,66,64,60,52,45,41],
]

static func uv(at: Vector2) -> Vector2:
	return (at-BOUNDS.position)/BOUNDS.size

static func elevation(pos: Vector2) -> float:
	var point := pos.clamp(Vector2.ZERO,Vector2.ONE)*Vector2(ELEVATIONS[0].size()-1,ELEVATIONS.size()-1)
	var x := mini(floori(point.x),ELEVATIONS[0].size()-2)
	var y := mini(floori(point.y),ELEVATIONS.size()-2)
	var top := lerpf(ELEVATIONS[y][x],ELEVATIONS[y][x+1],point.x-x)
	var bottom := lerpf(ELEVATIONS[y+1][x],ELEVATIONS[y+1][x+1],point.x-x)
	return lerpf(top,bottom,point.y-y)
