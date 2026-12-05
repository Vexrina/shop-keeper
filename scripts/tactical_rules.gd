extends RefCounted

# Spaces are outside the field. The saved layout ID keeps old encounters playable.
const PASS := "split_bank_v1"
const BANK := [
	"..^^   ..",
	".b^^. ..b",
	"..m~...^^",
	"  .~b#.^ ",
	" ...~mf..",
	" ..b..f..",
	"   ..  ..",
]
const LEGACY := [".....","..#..",".....","..#..","....."]
const GROUND := {".":"Тропа","^":"Высота","m":"Вязкая земля","~":"Вода","b":"Кусты","f":"Огонь","#":"Скала"}

static func rows(b: Dictionary) -> Array:
	return BANK if b.get("layout","") == PASS else LEGACY

static func width(b: Dictionary) -> int:
	return rows(b)[0].length()

static func terrain(b: Dictionary, cell: int) -> String:
	var w := width(b)
	if cell < 0 or cell >= w * rows(b).size(): return " "
	return rows(b)[cell / w][cell % w]

static func walkable(b: Dictionary, cell: int) -> bool:
	return terrain(b,cell) not in [" ","~","#"]

static func step_cost(b: Dictionary, dest: int) -> int:
	return 2 if terrain(b,dest) == "m" else 1

static func damage(b: Dictionary, unit: Dictionary, target: Dictionary) -> int:
	var origin := terrain(b,unit.cell)
	var cover := terrain(b,target.cell)
	var bonus := int(origin == "^" and cover != "^") - int(cover == "b")
	return maxi(1,int(unit.damage) + bonus - int(target.armor))

static func start(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("control") != "player" or snapshot.get("members", []).is_empty(): return {}
	var units := []
	for person in snapshot.members:
		var unit: Dictionary = person.duplicate(true)
		unit.cell = units.size() * BANK[0].length()
		unit.enemy = false
		unit.damage = 2 + int(unit.class_id == "guard")
		unit.armor = 0
		unit.reach = 1
		for item in unit.equipment_items:
			if item.type_id == "shield": unit.armor = 1
			else:
				unit.damage += maxi(1, ceili(float(item.get("power", 1)) / 3.0))
				if item.type_id == "staff": unit.reach = 2
		units.append(unit)
	var foe_health := clampi(ceili(float(snapshot.get("enemy",9))/3.0),3,9)
	for cell in [8, 53]:
		units.append({"id":"foe_%d" % cell,"name":"Налётчик","class_id":"guard","hp":foe_health,"equipment_items":[],"enemy":true,"cell":cell,"damage":2,"armor":0,"reach":1})
	return {"layout":PASS,"encounter_id":snapshot.encounter_id,"units":units,"active":0,"ap":3 if units[0].class_id == "scout" else 2,"round":1,"outcome":"","control":"player"}

static func distance(battle: Dictionary, a: int, b: int) -> int:
	return absi(a % width(battle) - b % width(battle)) + absi(a / width(battle) - b / width(battle))

static func occupant(b: Dictionary, cell: int) -> Dictionary:
	for unit in b.units:
		if int(unit.hp) > 0 and int(unit.cell) == cell: return unit
	return {}

static func adjacent(b: Dictionary, cell: int) -> Array:
	var result_cells := []
	for dest in [cell-1, cell+1, cell-width(b), cell+width(b)]:
		if walkable(b,dest) and distance(b,cell,dest) == 1: result_cells.append(dest)
	return result_cells

static func legal(b: Dictionary, action: String, cell: int = -1) -> bool:
	if b.is_empty() or b.outcome != "": return false
	var unit: Dictionary = b.units[int(b.active)]
	if action in ["retreat","wait"]: return true
	if not walkable(b,cell): return false
	var target := occupant(b,cell)
	if action == "move": return target.is_empty() and distance(b,unit.cell,cell) == 1 and int(b.ap) >= step_cost(b,cell)
	if action != "attack" or target.is_empty() or not target.enemy: return false
	if distance(b,unit.cell,cell) == 1: return true
	if int(unit.reach) < 2 or distance(b,unit.cell,cell) != 2: return false
	for via in adjacent(b,unit.cell):
		if occupant(b,via).is_empty() and distance(b,via,cell) == 1: return true
	return false

static func strike(b: Dictionary, unit: Dictionary, target: Dictionary) -> void:
	target.hp = maxi(0, int(target.hp) - damage(b,unit,target))

static func side_alive(b: Dictionary, enemy: bool) -> bool:
	for unit in b.units:
		if unit.enemy == enemy and int(unit.hp) > 0: return true
	return false

static func enemy_step(b: Dictionary, enemy: Dictionary) -> void:
	# Breadth-first search chooses the first reachable opponent and a shortest legal step.
	if enemy.erase("recovering"):
		return
	var frontier := [int(enemy.cell)]
	var first_step := {int(enemy.cell):-1}
	while not frontier.is_empty():
		var cell: int = frontier.pop_front()
		for dest in adjacent(b,cell):
			if first_step.has(dest): continue
			var target := occupant(b,dest)
			if not target.is_empty():
				if target.enemy: continue
				if cell == int(enemy.cell): strike(b,enemy,target)
				else: enter(b,enemy,first_step[cell])
				return
			first_step[dest] = dest if cell == int(enemy.cell) else first_step[cell]
			frontier.append(dest)

static func enter(b: Dictionary, unit: Dictionary, dest: int) -> void:
	unit.cell = dest
	if unit.enemy and step_cost(b,dest) == 2: unit.recovering = true
	if terrain(b,dest) == "f": unit.hp = maxi(0,int(unit.hp)-2)

static func act(b: Dictionary, action: String, cell: int = -1) -> bool:
	if not legal(b,action,cell): return false
	var unit: Dictionary = b.units[int(b.active)]
	match action:
		"retreat": b.outcome = "retreat"
		"wait": b.ap = 0
		"move": enter(b,unit,cell)
		"attack": strike(b,unit,occupant(b,cell))
	if not side_alive(b,false): b.outcome = "defeat"
	if not side_alive(b,true): b.outcome = "victory"
	if b.outcome != "": return true
	var cost := step_cost(b,cell) if action == "move" else 1
	b.ap = maxi(0,int(b.ap)-cost)
	if b.ap > 0 and int(unit.hp) > 0: return true
	while true:
		b.active = (int(b.active)+1) % b.units.size()
		if int(b.active) == 0: b.round = int(b.round)+1
		unit = b.units[int(b.active)]
		if int(unit.hp) <= 0: continue
		if not unit.enemy:
			b.ap = 3 if unit.class_id == "scout" else 2
			break
		enemy_step(b,unit)
		if not side_alive(b,true):
			b.outcome = "victory"
			break
		if not side_alive(b,false):
			b.outcome = "defeat"
			break
	return true

static func result(b: Dictionary) -> Dictionary:
	if b.is_empty() or b.outcome == "": return {}
	var losses := []
	var health := {}
	for unit in b.units:
		if unit.enemy: continue
		health[unit.id] = int(unit.hp)
		if int(unit.hp) == 0: losses.append(unit.id)
	return {"result_id":b.encounter_id,"outcome":b.outcome,"losses":losses,"health":health,"rewards":{"iron":2} if b.outcome == "victory" else {},"costs":{},"hours":1}


## Validate persisted turn state against the expedition before mounting its board.
static func integral(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(value) and floor(value) == value and abs(value) <= 9007199254740991.0)

static func valid_state(value: Variant, encounter_id: String, roster: Array) -> bool:
	if not value is Dictionary or not value.has_all(["control","units","active","ap","round","encounter_id","outcome"]): return false
	if value.has("layout") and value.layout != PASS: return false
	if value.control != "player" or value.encounter_id != encounter_id or value.outcome != "": return false
	if not value.units is Array or value.units.size() != roster.size() + 2: return false
	for key in ["active","ap","round"]:
		if not integral(value[key]): return false
	if int(value.active) < 0 or int(value.active) >= roster.size(): return false
	if int(value.ap) < 1 or int(value.ap) > 3 or int(value.round) < 1: return false
	var seen := {}
	var occupied := {}
	for i in value.units.size():
		var u = value.units[i]
		if not u is Dictionary or not u.has_all(["id","name","class_id","hp","cell","damage","armor","reach","enemy","equipment_items"]): return false
		for key in ["hp","cell","damage","armor","reach"]:
			if not integral(u[key]): return false
		if typeof(u.id) != TYPE_STRING or typeof(u.enemy) != TYPE_BOOL: return false
		if u.has("recovering") and (not u.enemy or u.recovering != true or terrain(value,int(u.cell)) != "m"): return false
		if not u.equipment_items is Array or seen.has(u.id): return false
		seen[u.id] = true
		if i < roster.size():
			if u.id not in roster or u.enemy: return false
		elif not u.enemy or u.id not in (["foe_8","foe_53"] if value.has("layout") else ["foe_4","foe_24"]): return false
		if int(u.hp) < 0 or int(u.damage) <= 0 or int(u.reach) not in [1,2]: return false
		if not walkable(value,int(u.cell)): return false
		if int(u.hp) > 0:
			if occupied.has(int(u.cell)): return false
			occupied[int(u.cell)] = true
	return int(value.units[int(value.active)].hp) > 0 and side_alive(value,true)


static func valid(b: Dictionary, trip: Dictionary, characters: Dictionary, items: Array) -> bool:
	if not trip.has_all(["id","step","event","roster_ids"]) or not trip.event is Dictionary: return false
	if not integral(b.get("trip_id")) or int(b.trip_id) != int(trip.id): return false
	var encounter := "trip/%d/%d" % [trip.id, trip.get("encounter_seq",trip.step)]
	if trip.event.get("kind") != "battle" or trip.event.get("encounter_id",encounter) != encounter: return false
	var members := []
	var roster := []
	for id in trip.roster_ids:
		if not characters.has(id): return false
		var person: Dictionary = characters[id].duplicate(true)
		if not person.alive: continue
		var gear := []
		for slot in ["weapon","offhand"]:
			var equipped: int = int(person.equipment.get(slot,-1))
			if equipped == -1: continue
			var found := false
			for item in items + person.get("personal_inventory",[]):
				if int(item.id) != equipped: continue
				if found or item.get("owner_id") != id or item.get("slot") != slot: return false
				gear.append(item)
				found = true
			if not found: return false
		person.equipment_items = gear
		person.hp = int(person.get("hp",12))
		members.append(person)
		roster.append(id)
	if not valid_state(b,encounter,roster): return false
	var initial := start({"encounter_id":encounter,"control":"player","members":members,"enemy":trip.event.get("enemy",9)})
	if not b.has("layout"):
		initial.units[-2].id = "foe_4"
		initial.units[-1].id = "foe_24"
	for i in b.units.size():
		var unit: Dictionary = b.units[i]
		var original: Dictionary = initial.units[i]
		for key in ["id","name","class_id","enemy","damage","armor","reach","equipment_items"]:
			if unit[key] != original[key]: return false
		if int(unit.hp) > int(original.hp): return false
	var current: Dictionary = b.units[int(b.active)]
	return int(b.ap) <= (3 if current.class_id == "scout" else 2)
