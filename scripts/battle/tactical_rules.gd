extends RefCounted

const CrossingBattle = preload("res://scripts/battle/crossing_battle.gd")
const LastFerry = CrossingBattle.LastFerry
const Region = preload("res://scripts/expeditions/region_slice.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const RAIDERS := [{"id":"foe_8","cell":8,"name":"Налётчик"},{"id":"foe_53","cell":53,"name":"Налётчик"}]
const SPIDER := "Пещерный паук"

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
const GROUND := {
	".":"Тропа","^":"Высота","m":"Вязкая земля","~":"Вода","b":"Кусты","f":"Огонь","#":"Скала",
	"p":"Пристань","l":"Нижний настил","g":"Сходни","r":"Канат","T":"Ящик инструментов","F":"Паром"
}
static var _neighbors := {}

static func is_last_ferry(b: Dictionary) -> bool:
	return LastFerry.matches(b)

static func is_crossing(b: Dictionary) -> bool:
	return b.get("layout") == CrossingBattle.LAYOUT or is_last_ferry(b)

static func rows(b: Dictionary) -> Array:
	match b.get("layout"):
		CrossingBattle.LAYOUT: return CrossingBattle.ROWS
		LastFerry.PIER: return LastFerry.PIER_ROWS
		LastFerry.LANDING: return LastFerry.LANDING_ROWS
	return BANK if b.get("layout","") == PASS else LEGACY

static func width(b: Dictionary) -> int:
	return rows(b)[0].length()

static func terrain(b: Dictionary, cell: int) -> String:
	var w := width(b)
	if cell < 0 or cell >= w * rows(b).size(): return " "
	return rows(b)[cell / w][cell % w]

static func walkable(b: Dictionary, cell: int) -> bool:
	return terrain(b,cell) not in [" ","~","#","F"]

static func step_cost(b: Dictionary, dest: int) -> int:
	return 2 if terrain(b,dest) == "m" else 1

static func guard_for(b: Dictionary, target: Dictionary) -> Dictionary:
	if not is_crossing(b) or target.is_empty() or int(target.hp) <= 0 or int(target.cell) == CrossingBattle.FERRY: return {}
	for guard in b.units:
		if guard.get("covering") == target.id and int(guard.hp) > 0 and distance(b,guard.cell,target.cell) == 1:
			return guard
	return {}

static func hit_preview(b: Dictionary, unit: Dictionary, target: Dictionary) -> Dictionary:
	var guard := guard_for(b,target)
	var receiver := target if guard.is_empty() else guard
	var origin := terrain(b,unit.cell)
	var cover := terrain(b,receiver.cell)
	var bonus := int(origin == "^" and cover != "^") - int(cover == "b")
	return {"target_id":target.id, "receiver_id":receiver.id, "guard_id":guard.get("id",""),
		"damage":maxi(1,int(unit.damage) + bonus - int(receiver.armor))}

static func damage(b: Dictionary, unit: Dictionary, target: Dictionary) -> int:
	return hit_preview(b,unit,target).damage

static func start_last_ferry(members: Array, repaired: bool, son: bool, first_shield: Dictionary = {}) -> Dictionary:
	return start({"encounter_id":LastFerry.ENCOUNTER, "purpose":LastFerry.ENCOUNTER,
		"members":members, "control":"player", "enemy":12, "repaired":repaired,
		"son":son, "first_shield":first_shield})

static func start(snapshot: Dictionary) -> Dictionary:
	if snapshot.get("control") != "player" or snapshot.get("members", []).is_empty(): return {}
	var rescue: bool = snapshot.get("purpose") in [CrossingBattle.PURPOSE,LastFerry.ENCOUNTER]
	var units := []
	for person in snapshot.members:
		var unit: Dictionary = person.duplicate(true)
		if rescue:
			unit = {"id":person.id,"name":person.name,"class_id":person.class_id,"hp":person.hp,
				"equipment_items":unit.equipment_items}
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
	var b := {"layout":PASS,"encounter_id":snapshot.encounter_id,"units":units,"active":0,"ap":3 if units[0].class_id == "scout" else 2,"round":1,"outcome":"","control":"player"}
	if rescue and not CrossingBattle.prepare(b,snapshot): return {}
	var foe_health := clampi(ceili(float(snapshot.get("enemy",9))/3.0),3,9)
	var enemies := CrossingBattle.PATROL if rescue else RAIDERS
	if is_last_ferry(b): enemies = LastFerry.PATROL
	for spawn in enemies:
		var foe: Dictionary = spawn.duplicate()
		if not rescue and snapshot.get("search") == "mine": foe.name = SPIDER
		foe.merge({"class_id":"guard","hp":foe_health,"equipment_items":[],"enemy":true,"damage":2,"armor":0,"reach":1})
		units.append(foe)
	return b

static func distance(battle: Dictionary, a: int, b: int) -> int:
	var w := width(battle)
	return absi(a % w - b % w) + absi(a / w - b / w)

static func occupant(b: Dictionary, cell: int) -> Dictionary:
	for unit in b.units:
		if int(unit.hp) > 0 and int(unit.cell) == cell: return unit
	if is_crossing(b): return CrossingBattle.traveller_at(b,cell)
	return {}

static func _topology(b: Dictionary) -> Array:
	var layout: String = b.get("layout","")
	if _neighbors.has(layout): return _neighbors[layout]
	var w := width(b)
	var graph := []
	for cell in w * rows(b).size():
		var exits := []
		# The order breaks ties between shortest paths, including saved command replays.
		for dest in [cell-1,cell+1,cell-w,cell+w]:
			if walkable(b,dest) and distance(b,cell,dest) == 1: exits.append(dest)
		exits.make_read_only()
		graph.append(exits)
	graph.make_read_only()
	_neighbors[layout] = graph
	return graph

static func adjacent(b: Dictionary, cell: int) -> Array:
	var graph := _topology(b)
	return graph[cell] if cell >= 0 and cell < graph.size() else []

static func route(b: Dictionary, start_cell: int, goal: int, allow_occupied: bool = false, queue: bool = false) -> Array:
	if start_cell == goal or not walkable(b,goal): return []
	var graph := _topology(b)
	if start_cell < 0 or start_cell >= graph.size(): return []
	var blocked := {}
	for unit in b.units:
		if unit.hp > 0: blocked[int(unit.cell)] = true
	if is_crossing(b) and not queue:
		for person in b.travellers.values():
			if person.hp > 0: blocked[int(person.cell)] = true
	if allow_occupied: blocked.erase(goal)
	elif blocked.has(goal): return []
	var frontier := [start_cell]
	var previous := {start_cell:-1}
	var head := 0
	while head < frontier.size():
		var cell: int = frontier[head]
		head += 1
		for dest in graph[cell]:
			if previous.has(dest) or blocked.has(dest): continue
			previous[dest] = cell
			if dest == goal:
				var path := []
				while dest != start_cell:
					path.push_front(dest)
					dest = previous[dest]
				return path
			frontier.append(dest)
	return []

static func movement(b: Dictionary, unit: Dictionary, cell: int) -> Array:
	if not walkable(b,cell) or not occupant(b,cell).is_empty(): return []
	var steps := distance(b,unit.cell,cell)
	if steps == 1: return [cell]
	if steps != 2 or not is_crossing(b) or unit.has("moved"): return []
	if Equipment.shield_processing(unit.equipment_items) != "light": return []
	var path := []
	for via in adjacent(b,unit.cell):
		if distance(b,via,cell) != 1 or not occupant(b,via).is_empty(): continue
		var candidate := [via,cell]
		if move_cost(b,candidate) > int(b.ap): continue
		if terrain(b,via) == "f" and int(unit.hp) <= 2: continue
		if terrain(b,via) != "f" and step_cost(b,via) == 1: return candidate
		if path.is_empty() or terrain(b,path[0]) == "f": path = candidate
	return path

static func move_cost(b: Dictionary, path: Array) -> int:
	var cost := 1
	for dest in path: cost += step_cost(b,dest) - 1
	return cost

static func legal(b: Dictionary, action: String, cell: int = -1) -> bool:
	if b.is_empty() or b.outcome != "": return false
	var unit: Dictionary = b.units[int(b.active)]
	if unit.enemy or int(unit.hp) <= 0: return false
	if action in ["retreat","wait"]: return true
	if int(b.ap) <= 0 or not walkable(b,cell): return false
	var target := occupant(b,cell)
	if action == "move": return int(b.ap) >= step_cost(b,cell) and not movement(b,unit,cell).is_empty()
	if is_crossing(b):
		if action == "cover":
			return unit.class_id == "guard" and Equipment.shield_processing(unit.equipment_items) == "reinforced" \
				and not target.is_empty() and not target.enemy and distance(b,unit.cell,cell) == 1 and guard_for(b,target).is_empty()
		if action in ["take_tools","depart"]:
			if distance(b,unit.cell,cell) > 1 or (not target.is_empty() and target.id != unit.id): return false
			if action == "depart":
				return cell == CrossingBattle.ROPE and (not is_last_ferry(b) or not CrossingBattle.aboard(b).is_empty())
			return not is_last_ferry(b) and cell == CrossingBattle.TOOLS and b.tools_carrier == ""
	if action != "attack" or target.is_empty() or not target.enemy: return false
	if distance(b,unit.cell,cell) == 1: return true
	if int(unit.reach) < 2 or distance(b,unit.cell,cell) != 2: return false
	for via in adjacent(b,unit.cell):
		if occupant(b,via).is_empty() and distance(b,via,cell) == 1: return true
	return false

static func preview(b: Dictionary, action: String, cell: int = -1) -> Dictionary:
	if not legal(b,action,cell): return {}
	var unit: Dictionary = b.units[int(b.active)]
	var info := {"action":action,"cell":cell,"cost":1,"target_id":"","receiver_id":"","guard_id":"","damage":0,
		"path":[],"breaks_cover":[]}
	match action:
		"wait": info.cost = int(b.ap)
		"retreat": info.cost = 0
		"move":
			info.path = movement(b,unit,cell)
			info.cost = move_cost(b,info.path)
			for dest in info.path:
				if terrain(b,dest) == "f":
					info.receiver_id = unit.id
					info.damage += 2
			var guard := guard_for(b,unit)
			if not guard.is_empty(): info.breaks_cover.append(guard.id)
			if unit.has("covering"): info.breaks_cover.append(unit.id)
		"attack": info.merge(hit_preview(b,unit,occupant(b,cell)),true)
		"cover":
			info.target_id = occupant(b,cell).id
			info.guard_id = unit.id
			if unit.has("covering"): info.breaks_cover.append(unit.id)
	if is_crossing(b) and action in ["retreat","depart"]:
		info.rescue_result = CrossingBattle.rescue_result(b,action == "depart")
	return info

static func actions(b: Dictionary) -> Array:
	if b.is_empty() or b.outcome != "": return []
	var options := []
	var unit: Dictionary = b.units[int(b.active)]
	var w := width(b)
	var origin := int(unit.cell)
	var x := origin % w
	var y := origin / w
	for row in range(maxi(0,y-2),mini(rows(b).size(),y+3)):
		var reach := 2 - absi(row-y)
		for column in range(maxi(0,x-reach),mini(w,x+reach+1)):
			var cell := row*w+column
			if cell == origin: continue
			var target := occupant(b,cell)
			var action := "move" if target.is_empty() else ("attack" if target.enemy else "cover")
			var option := preview(b,action,cell)
			if not option.is_empty(): options.append(option)
	if is_crossing(b):
		for option in [preview(b,"take_tools",CrossingBattle.TOOLS),preview(b,"depart",CrossingBattle.ROPE)]:
			if not option.is_empty(): options.append(option)
	options.append(preview(b,"wait"))
	options.append(preview(b,"retreat"))
	return options

static func strike(b: Dictionary, unit: Dictionary, target: Dictionary, strikes: Array = []) -> Dictionary:
	var hit := hit_preview(b,unit,target)
	var receiver := target
	if hit.guard_id != "":
		receiver = guard_for(b,target)
		receiver.erase("covering")
		b.shield_events.append({"kind":"cover","round":b.round,"id":receiver.id,"target_id":target.id,"damage":hit.damage})
	receiver.hp = maxi(0, int(receiver.hp) - int(hit.damage))
	strikes.append({"attacker":unit.id,"from":unit.cell,"to":target.cell,"receiver":receiver.id,"blocked":hit.guard_id != ""})
	clear_broken_cover(b)
	return hit

static func side_alive(b: Dictionary, enemy: bool) -> bool:
	for unit in b.units:
		if unit.enemy == enemy and int(unit.hp) > 0: return true
	return false

static func clear_broken_cover(b: Dictionary) -> void:
	if not is_crossing(b): return
	for guard in b.units:
		if not guard.has("covering"): continue
		var adjacent_ids := []
		for cell in adjacent(b,guard.cell):
			adjacent_ids.append(occupant(b,cell).get("id"))
		if int(guard.hp) <= 0 or guard.covering not in adjacent_ids: guard.erase("covering")

static func patrol_step(b: Dictionary, foe: Dictionary, strikes: Array = []) -> Dictionary:
	var order := CrossingBattle.enemy_order(b,foe,adjacent(b,foe.cell),route)
	match order.action:
		"wait": foe.erase("recovering")
		"attack": order.merge(strike(b,foe,occupant(b,order.cell),strikes),true)
		"move": enter(b,foe,order.cell)
	return order

static func finish_round(b: Dictionary, strikes: Array = []) -> Dictionary:
	var orders := []
	for foe in b.units:
		if not foe.enemy or int(foe.hp) <= 0: continue
		if is_crossing(b): orders.append(patrol_step(b,foe,strikes))
		else: enemy_step(b,foe,strikes)
		if not side_alive(b,false):
			b.outcome = "defeat"
			break
		if not is_crossing(b) and not side_alive(b,true):
			b.outcome = "victory"
			break
	var plans := {}
	if is_crossing(b):
		plans = CrossingBattle.advance_travellers(b,route,enter)
		if is_last_ferry(b) and not b.travellers.values().any(func(person): return person.hp > 0):
			b.outcome = "defeat"
	return {"enemies":orders, "travellers":plans}

static func forecast(b: Dictionary) -> Dictionary:
	if not is_crossing(b) or b.outcome != "": return {}
	var projected := b.duplicate()
	projected.units = b.units.map(func(unit): return unit.duplicate())
	projected.travellers = b.travellers.duplicate(true)
	projected.shield_events = []
	for i in range(int(b.active)+1,b.units.size()):
		projected.units[i].erase("covering")
	return finish_round(projected)

static func enemy_step(b: Dictionary, enemy: Dictionary, strikes: Array = []) -> void:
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
				if cell == int(enemy.cell): strike(b,enemy,target,strikes)
				else: enter(b,enemy,first_step[cell])
				return
			first_step[dest] = dest if cell == int(enemy.cell) else first_step[cell]
			frontier.append(dest)

static func enter(b: Dictionary, unit: Dictionary, dest: int) -> void:
	unit.cell = dest
	if unit.enemy and step_cost(b,dest) == 2: unit.recovering = true
	if terrain(b,dest) == "f": unit.hp = maxi(0,int(unit.hp)-2)
	clear_broken_cover(b)

static func act(b: Dictionary, action: String, cell: int = -1, strikes: Array = []) -> bool:
	var command := preview(b,action,cell)
	if command.is_empty(): return false
	var unit: Dictionary = b.units[int(b.active)]
	if is_crossing(b): b.commands.append([action,cell])
	b.ap = int(b.ap) - int(command.cost)
	match action:
		"retreat": b.outcome = "retreat"
		"depart":
			b.departed = true
			b.outcome = "victory" if command.rescue_result.rescued.size() == b.travellers.size() else "retreat"
		"take_tools": b.tools_carrier = unit.id
		"cover": unit.covering = command.target_id
		"move":
			if is_crossing(b) and Equipment.shield_processing(unit.equipment_items) == "light":
				unit.moved = true
				if command.path.size() == 2:
					b.shield_events.append({"kind":"light","round":b.round,"id":unit.id,"cell":cell})
			for dest in command.path:
				enter(b,unit,dest)
				if int(unit.hp) <= 0: break
		"attack": strike(b,unit,occupant(b,cell),strikes)
	if not side_alive(b,false): b.outcome = "defeat"
	if not is_crossing(b) and not side_alive(b,true): b.outcome = "victory"
	if b.outcome != "": return true
	if b.ap > 0 and int(unit.hp) > 0: return true
	while true:
		b.active = int(b.active) + 1
		if b.units[b.active].enemy:
			finish_round(b,strikes)
			if b.outcome != "": return true
			b.active = 0
			b.round = int(b.round)+1
		unit = b.units[int(b.active)]
		if int(unit.hp) <= 0: continue
		unit.erase("covering")
		b.ap = 3 if unit.class_id == "scout" else 2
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
	var report := {"result_id":b.encounter_id,"outcome":b.outcome,"losses":losses,"health":health,"rewards":{},"costs":{},"hours":Region.BATTLE_HOURS}
	if is_crossing(b): report.rescue_result = CrossingBattle.rescue_result(b,b.departed)
	elif b.outcome == "victory": report.rewards = {"iron":2}
	return report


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


static func valid_last_ferry(b: Dictionary, members: Array, repaired: bool, son: bool, first_shield: Dictionary = {}) -> bool:
	if not is_last_ferry(b): return false
	return matches_replay(b,start_last_ferry(members,repaired,son,first_shield))

static func valid_rescue(b: Dictionary, trip: Dictionary, encounter: String, members: Array) -> bool:
	if b.get("layout") != CrossingBattle.LAYOUT: return false
	if encounter != "trip/%d/1" % trip.id or int(trip.step) != 1: return false
	if not trip.has_all(["entry","intel"]) or members.size() != trip.roster_ids.size(): return false
	var replay := start({"encounter_id":encounter, "control":"player", "members":members,
		"enemy":trip.event.get("enemy",9), "purpose":trip.purpose, "entry":trip.entry, "intel":trip.intel})
	if replay.is_empty(): return false
	replay.trip_id = trip.id
	return matches_replay(b,replay)

static func matches_replay(b: Dictionary, replay: Dictionary) -> bool:
	if replay.is_empty() or b.get("outcome") != "" or not b.get("commands") is Array: return false
	# Replay also checks that positions, boarding, gear effects and AP were reachable together.
	for cmd in b.commands:
		if not cmd is Array or cmd.size() != 2 or not cmd[0] is String or not integral(cmd[1]): return false
		if not act(replay,cmd[0],int(cmd[1])): return false
	return JSON.parse_string(JSON.stringify(replay)) == JSON.parse_string(JSON.stringify(b))

static func valid(b: Dictionary, trip: Dictionary, characters: Dictionary, items: Array) -> bool:
	if not trip.has_all(["id","step","event","roster_ids"]) or not trip.event is Dictionary: return false
	if not integral(trip.id) or not integral(trip.step) or not integral(trip.get("encounter_seq",trip.step)): return false
	if not trip.roster_ids is Array: return false
	if not integral(b.get("trip_id")) or int(b.trip_id) != int(trip.id): return false
	var encounter := "trip/%d/%d" % [trip.id, trip.get("encounter_seq",trip.step)]
	if trip.event.get("kind") != "battle" or trip.event.get("encounter_id",encounter) != encounter: return false
	var members := []
	var roster := []
	for id in trip.roster_ids:
		if not characters.get(id) is Dictionary or characters[id].get("id") != id: return false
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
	if trip.get("purpose") == CrossingBattle.PURPOSE:
		return valid_rescue(b,trip,encounter,members)
	if not valid_state(b,encounter,roster): return false
	var initial := start({"encounter_id":encounter,"control":"player","members":members,"enemy":trip.event.get("enemy",9),"search":trip.get("search","")})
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
