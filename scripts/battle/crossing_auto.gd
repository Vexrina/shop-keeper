extends RefCounted

const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const Field = preload("res://scripts/battle/crossing_battle.gd")
const Captains = preload("res://scripts/crossing/crossing_captains.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")

const ROUND_LIMIT := 20

static func resolve(board: Dictionary, trip: Dictionary) -> Dictionary:
	if not Tactical.is_crossing(board) or trip.get("order", {}).get("mode") != "auto": return {}
	var initial_hp := _health(board)
	var porter := _porter(board, trip)
	var scouted: bool = not Field.preview(trip.intel).patrol_positions.is_empty()
	while board.outcome == "":
		var command := _choose(board, trip.order, initial_hp, porter, scouted)
		if command.is_empty() or not Tactical.act(board, command.action, command.cell): return {}
	return Tactical.result(board)

static func _health(board: Dictionary) -> int:
	var total := 0
	for unit in board.units:
		if not unit.enemy: total += int(unit.hp)
	return total

static func _shortage(trip: Dictionary) -> bool:
	var plan := Region.itinerary(trip.road_id,0,Region.RESCUE)
	var remaining := int(plan.provisions) - Region.supply_checks(trip.elapsed)
	return trip.hunger > 0 or trip.thirst > 0 or mini(trip.food,trip.water) < remaining

static func _porter(board: Dictionary, trip: Dictionary) -> String:
	if _shortage(trip): return ""
	var fit := []
	for unit in board.units:
		if unit.enemy: continue
		var danger := 0
		for foe in board.units:
			if foe.enemy and foe.hp > 0:
				danger = maxi(danger, Tactical.hit_preview(board, foe, unit).damage)
		if unit.hp <= danger * 2 and trip.medicine == 0: return ""
		if unit.hp > danger: fit.append(unit.id)
	return fit.back() if fit.size() > Field.PATROL.size() else ""

static func _option(options: Array, action: String) -> Dictionary:
	for option in options:
		if option.action == action: return option
	return {}

static func _waiting(board: Dictionary) -> bool:
	return board.travellers.values().any(func(person): return person.hp > 0 and person.cell != Field.FERRY)

static func _choose(board: Dictionary, order: Dictionary, initial_hp: int, porter: String, scouted: bool) -> Dictionary:
	var options := Tactical.actions(board)
	var unit: Dictionary = board.units[board.active]
	var waiting := _waiting(board)
	var losses: int = board.units.filter(func(member): return not member.enemy and member.hp == 0).size()
	var withdraw := Captains.should_retreat(order, losses, _health(board), initial_hp)
	if not waiting or withdraw or board.round >= ROUND_LIMIT:
		if Field.aboard(board).is_empty(): return _option(options, "retreat")
		var sail := _option(options, "depart")
		if not sail.is_empty(): return sail
		for i in range(int(board.active) + 1, board.units.size()):
			if _can_depart(board, i): return _option(options, "wait")
		if withdraw or board.round >= ROUND_LIMIT: return _option(options, "retreat")

	var attack := _option(options, "attack")
	if not attack.is_empty(): return attack
	if unit.has("covering"): return _option(options, "wait")
	var patrol := Tactical.side_alive(board, true)
	if waiting and unit.id == porter and board.tools_carrier == "" and losses == 0 and (scouted or not patrol):
		var take := _option(options, "take_tools")
		if not take.is_empty(): return take
		return _advance(board, options, Field.TOOLS)

	if waiting and patrol:
		var intercept := _protect(board, options, scouted)
		if not intercept.is_empty(): return intercept
	return _to_rope(board, options, waiting)

static func _can_depart(board: Dictionary, index: int) -> bool:
	var turn := board.duplicate()
	turn.active = index
	return Tactical.legal(turn, "depart", Field.ROPE)

static func _to_rope(board: Dictionary, options: Array, waiting: bool) -> Dictionary:
	var unit: Dictionary = board.units[board.active]
	if waiting and Tactical.terrain(board, unit.cell) == "g":
		var clear := _advance(board, options, Field.ROPE)
		if clear.action == "move": return clear
		for option in options:
			if option.action == "move" and Tactical.terrain(board, option.cell) != "g": return option
	if _can_depart(board, board.active): return _option(options, "wait")
	if unit.id == board.tools_carrier and Tactical.occupant(board, Field.ROPE).is_empty():
		for cell in Tactical.adjacent(board, unit.cell):
			if Tactical.distance(board, cell, Field.ROPE) == 1 and not Field.traveller_at(board, cell).is_empty():
				return _option(options, "wait")
	else:
		for i in board.units.size():
			if _can_depart(board, i): return _option(options, "wait")
	return _advance(board, options, Field.ROPE)

static func _protect(board: Dictionary, options: Array, scouted: bool) -> Dictionary:
	var forecast := Tactical.forecast(board)
	var unit: Dictionary = board.units[board.active]
	var goal := -1
	var best := INF
	for intent in forecast.enemies:
		var foe: Dictionary = board.units[board.units.find_custom(func(enemy): return enemy.id == intent.id)]
		if intent.action == "attack":
			for option in options:
				if option.action == "cover" and option.target_id == intent.receiver_id:
					return option
		if Tactical.hit_preview(board, foe, unit).damage >= unit.hp: continue
		var target := int(intent.cell) if scouted and intent.action == "move" else int(foe.cell)
		var priority := Tactical.distance(board, unit.cell, target)
		if board.travellers.has(intent.receiver_id): priority -= Tactical.width(board)
		if priority < best:
			best = priority
			goal = target
	if goal == -1: return {}
	var step := _advance(board, options, goal)
	if step.action == "move" and step.cost == board.ap:
		for plan in forecast.travellers.values():
			if plan.next == step.cell: return _option(options, "wait")
	return step

static func _advance(board: Dictionary, options: Array, goal: int) -> Dictionary:
	var unit: Dictionary = board.units[board.active]
	var route := Tactical.route(board, unit.cell, goal, true)
	var step := _option(options, "wait")
	for option in options:
		if option.action != "move" or option.damage > 0: continue
		if option.path.size() > step.path.size() and route.slice(0, option.path.size()) == option.path:
			step = option
	return step

static func report(board: Dictionary, trip: Dictionary) -> String:
	if not Tactical.is_crossing(board) or board.outcome == "" or trip.order.mode != "auto": return ""
	if board.outcome == "defeat": return "Отряд погиб до отплытия."
	if board.outcome == "retreat":
		if board.round >= ROUND_LIMIT:
			return "Путь перекрыт. Капитан отправил паром с теми, кто успел сесть." if board.departed else "Путь перекрыт. Капитан отвёл отряд по суше."
		if not _waiting(board):
			return "Капитан вывез тех, кто добрался до парома." if board.departed else "До парома никто не добрался. Отряд ушёл по суше."
		var rule: String = Captains.RETREATS[trip.order.retreat].name
		return "По приказу «%s» капитан %s." % [rule, "отчалил досрочно" if board.departed else "отвёл отряд по суше"]
	if _shortage(trip): return "Из-за нехватки припасов капитан оставил ящик и вывел людей."
	if not board.shield_events.is_empty(): return "Капитан использовал щит, чтобы провести людей к парому."
	if board.tools_carrier != "" and not Field.tools_ready(board): return "Капитан не стал задерживать паром ради ящика."
	if not trip.intel.patrol: return "Не зная позиций дозора, капитан поначалу держал отряд вместе."
	if Field.tools_ready(board): return "Капитан знал позиции дозора и отправил одного из бойцов за ящиком."
	return "Капитан дождался всех троих и приказал отдать канат."
