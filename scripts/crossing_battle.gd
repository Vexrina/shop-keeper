extends RefCounted

const Crossing = preload("res://scripts/crossing_state.gd")
const Recon = preload("res://scripts/crossing_recon.gd")
const PURPOSE := Recon.RESCUE
const LAYOUT := "ferry_v1"
const ROWS := [
	" ..^^^.~~",
	"p..^.^.~~",
	"pp..m.r~~",
	".....gggF",
	"p..b...~~",
	"p.f.llT~~",
	" ...lll~~",
]
const ENTRIES := {"pier":[19,18,9,36,45], "landing":[50,49,59,58,60]}
const ROPE := 24
const TOOLS := 51
const GANGWAY := 34
const FERRY := 35
const PATROL := [
	{"id":"press", "name":"Налётчик", "cell":14, "goal":32, "intent":"Теснит на сходнях"},
	{"id":"cut", "name":"Дозорный", "cell":12, "goal":30, "intent":"Отрезает дорогу с гряды"},
]
const STARTS := {"son":30, "passenger_a":29, "passenger_b":38}
const NAMES := {"son":"Сын перевозчицы", "passenger_a":"Первый пассажир", "passenger_b":"Второй пассажир"}
const TRAVELLER_HP := 4

static func patrol_positions() -> Array:
	return PATROL.map(func(foe): return foe.cell)

static func preview(intel: Dictionary) -> Dictionary:
	var info := Recon.preview(intel, patrol_positions())
	info.ferry = FERRY
	return info

static func prepare(b: Dictionary, snapshot: Dictionary) -> bool:
	var entry = snapshot.get("entry", "pier")
	var intel = snapshot.get("intel", Crossing.initial().intel)
	if not Crossing.valid_intel(intel) or entry not in Recon.entries(intel): return false
	if b.units.size() > ENTRIES[entry].size(): return false
	b.layout = LAYOUT
	b.entry = entry
	b.intel = intel.duplicate(true)
	b.travellers = {}
	b.tools_carrier = ""
	b.departed = false
	b.commands = []
	b.shield_events = []
	var seen := Crossing.TRAVELLERS.duplicate()
	for foe in PATROL: seen.append(foe.id)
	for i in b.units.size():
		var unit: Dictionary = b.units[i]
		if unit.id in seen or int(unit.hp) <= 0: return false
		seen.append(unit.id)
		unit.cell = ENTRIES[entry][i]
	for id in Crossing.TRAVELLERS:
		b.travellers[id] = {"id":id, "name":NAMES[id], "cell":STARTS[id], "hp":TRAVELLER_HP, "armor":0, "enemy":false}
	return true

static func traveller_at(b: Dictionary, cell: int) -> Dictionary:
	if cell == FERRY: return {}
	for person in b.travellers.values():
		if int(person.hp) > 0 and int(person.cell) == cell: return person
	return {}

static func aboard(b: Dictionary) -> Array:
	return Crossing.TRAVELLERS.filter(func(id): return int(b.travellers[id].cell) == FERRY)

static func tools_ready(b: Dictionary) -> bool:
	for unit in b.units:
		if unit.id == b.tools_carrier:
			var width: int = ROWS[0].length()
			return int(unit.hp) > 0 and abs(int(unit.cell) - ROPE) in [0,1,width]
	return false

static func rescue_result(b: Dictionary, departing: bool) -> Dictionary:
	return {
		"result_id":b.encounter_id, "departed":departing,
		"rescued":aboard(b) if departing else [], "tools":departing and tools_ready(b),
		"shield_events":b.shield_events.duplicate(true)
	}

static func enemy_order(b: Dictionary, foe: Dictionary, nearby: Array, route: Callable) -> Dictionary:
	var order := {"id":foe.id, "intent":foe.intent, "goal":foe.goal, "cell":int(foe.cell), "action":"wait",
		"path":[], "target_id":"", "receiver_id":"", "guard_id":"", "damage":0}
	if foe.has("recovering"): return order
	var targets := []
	for id in Crossing.TRAVELLERS: targets.append(b.travellers[id])
	for unit in b.units:
		if not unit.enemy: targets.append(unit)
	for target in targets:
		if int(target.hp) > 0 and int(target.cell) in nearby:
			order.action = "attack"
			order.cell = int(target.cell)
			return order
	order.path = route.call(b, int(foe.cell), int(foe.goal), true)
	if not order.path.is_empty():
		for unit in b.units:
			if unit.enemy and int(unit.hp) > 0 and int(unit.cell) == order.path.front(): return order
		order.action = "move"
		order.cell = order.path.front()
	return order

static func advance_travellers(b: Dictionary, route: Callable, enter: Callable) -> Dictionary:
	var plans := {}
	for id in Crossing.TRAVELLERS:
		var person: Dictionary = b.travellers[id]
		var cell := int(person.cell)
		var path := []
		if b.outcome == "" and cell != FERRY and int(person.hp) > 0:
			# Queue behind another traveller, even when the last free step is far from the ferry.
			path = route.call(b, cell, GANGWAY, false, true)
			if cell == GANGWAY or not path.is_empty():
				path.append(FERRY)
				if traveller_at(b,path.front()).is_empty(): enter.call(b,person,path.front())
		plans[id] = {"cell":cell, "next":int(person.cell), "path":path, "hp":int(person.hp),
			"aboard":cell == FERRY, "will_board":cell != FERRY and int(person.cell) == FERRY}
	return plans
