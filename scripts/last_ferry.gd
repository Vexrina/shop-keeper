extends RefCounted

const ENCOUNTER := "siege/ferry"
const PIER := "siege_pier_v1"
const LANDING := "siege_landing_v1"
const LOWER_GATE := 43
const ENTRY := [23,21,40,50,14]
const STARTS := {"cooper":30, "weaver":29, "miller":48}
const NAMES := {"cooper":"Семья бондаря", "weaver":"Семья ткача", "miller":"Семья мельника"}
const PATROL := [
	{"id":"press", "name":"Налётчик", "cell":12, "goal":33, "intent":"Рвётся на сходни"},
	{"id":"cut", "name":"Дозорный", "cell":37, "goal":41, "intent":"Отсекает настил"},
]
const PIER_ROWS := [
	" ..^^^.~~",
	"p..^.^.~~",
	"pp..m.r~~",
	".....gggF",
	"p..b...~~",
	"p.f.ll~~~",
	" ...ll~~~",
]
const LANDING_ROWS := [
	" ..^^^.~~",
	"p..^.^.~~",
	"pp..m.r~~",
	".....gggF",
	"p..b..ll~",
	"p.f.llll~",
	" ...lll~~",
]

static func matches(b: Dictionary) -> bool:
	return b.get("layout") in [PIER,LANDING]

static func guided(b: Dictionary, rope: int) -> bool:
	if b.son: return true
	for unit in b.units:
		if not unit.enemy and unit.hp > 0 and unit.cell == rope: return true
	return false
