extends RefCounted

const Region = preload("res://scripts/region_slice.gd")
const SCOUT := Region.SCOUT
const RESCUE := Region.RESCUE
const GUIDE_FEE := 25
const QUESTIONS := {
	"landing": "Где удобно высадиться?",
	"patrol": "Кто держит гряду?",
	"people": "Сколько людей ждёт переправы?"
}
const ENTRIES := {"pier": "Обычная пристань", "landing": "Нижний настил"}

static func questions(road_id: String) -> Array:
	var road := Region.road(road_id)
	return [] if road.is_empty() else [road.intel, "people"]

static func entries(intel: Dictionary) -> Array:
	return ["pier", "landing"] if intel.get("landing", false) else ["pier"]

static func orders(game, purpose: String, question: String = "", entry: String = "pier") -> Dictionary:
	if purpose == SCOUT: return {"question": question}
	if purpose == RESCUE: return {"entry": entry, "intel": game.crossing.intel.duplicate(true)}
	return {}

static func preview(intel: Dictionary, patrol_positions: Array) -> Dictionary:
	return {
		"entries": entries(intel), "people": int(intel.get("people", 0)),
		"patrol_positions": patrol_positions.duplicate(true) if intel.get("patrol", false) else []
	}

static func summary(road_id: String, start_hour: int, question: String = "") -> String:
	var path := Region.itinerary(road_id, start_hour, RESCUE if question.is_empty() else SCOUT)
	if path.is_empty() or (question != "" and question not in questions(road_id)): return ""
	var road := Region.road(road_id)
	var goal: String = QUESTIONS.get(question, "Спасение у переправы")
	var arrival := int(path.return_at)
	var battle := ", бой %d ч" % Region.BATTLE_HOURS if question.is_empty() else ""
	return "%s · %s → %s → переправа · туда %d ч%s, обратно %d ч · возврат в день %d, %02d:00 · по %d ед. еды и воды" % [
		goal, road.name, Region.PLACES[road.via], path.outbound_hours, battle, path.return_hours,
		int(arrival / 24) + 1, arrival % 24, path.provisions]

static func route_reason(game, purpose: String, zone: int, road_id: String, question: String, entry: String) -> String:
	if zone != 0 or road_id not in Region.ROAD_IDS: return "Выберите дорогу к переправе."
	for trip in game.expeditions:
		if trip.purpose == purpose:
			return "Разведка уже в пути." if purpose == SCOUT else "Отряд уже отправлен к парому."
	if game.crossing.contract.stage != "ready": return "Для выхода нужна просьба перевозчицы о спасении."
	if purpose == SCOUT:
		if question not in questions(road_id): return "Выберите вопрос, на который можно ответить на этом пути."
	elif entry not in entries(game.crossing.intel):
		return "Выберите доступный подход. О настиле знают лесорубы и проводник."
	return ""

static func guide_reason(game) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.phase >= 3 or game.crossing.contract.stage not in ["waiting", "ready"]: return "Сейчас проводник не нужен."
	if game.crossing.intel.landing: return "Путь к нижнему настилу уже известен."
	if game.gold < GUIDE_FEE: return "Проводник просит %d золота." % GUIDE_FEE
	return ""

static func hire_guide(game) -> String:
	var reason := guide_reason(game)
	if not reason.is_empty(): return reason
	game.gold -= GUIDE_FEE
	game.crossing.intel.guide = true
	game.crossing.intel.landing = true
	return game.record("Проводник показал путь к нижнему настилу. Уплачено %d золота." % GUIDE_FEE)

static func arrive(game, trip: Dictionary) -> String:
	if trip.purpose not in [SCOUT, RESCUE] or trip.returning or trip.finished: return ""
	if int(trip.next_event) > 0 or not trip.event.is_empty() or int(trip.step) not in [0, 1]: return ""
	var event := Region.event(trip, 0)
	if event.is_empty(): return ""
	if event.place_id not in game.known_places: game.known_places.append(event.place_id)
	if event.kind == "battle":
		trip.event = event
		return "battle"
	trip.step = int(trip.step) + 1
	if event.place_id == "crossing": return "return"
	trip.next_event = Region.road(trip.road_id).interval
	return "continue"

static func return_hours(trip: Dictionary) -> int:
	return Region.homeward_hours(trip.road_id,trip.elapsed)

static func hours_left(trip: Dictionary) -> int:
	if trip.returning: return int(trip.return_left)
	var path := Region.itinerary(trip.road_id)
	return maxi(0, int(path.outbound_hours) - int(trip.elapsed)) + int(path.return_hours)

static func valid_journey(trip: Dictionary) -> bool:
	if trip.capacity != 32 or trip.elapsed < 1: return false
	for resource in ["gold","iron","wood","salts"]:
		if trip[resource] != 0: return false
	if trip.medicine > trip.order.medicine: return false
	var meals := floori(float(trip.elapsed) / Region.SUPPLY_INTERVAL)
	for pair in [["food","hunger","rations"],["water","thirst","drinks"]]:
		var left: int = trip[pair[0]]
		var missed: int = trip[pair[1]]
		if missed > meals or (missed > 0 and left > 0): return false
		if left + meals - missed > trip.order[pair[2]]: return false
	var interval: int = Region.road(trip.road_id).interval
	var outbound := Region.outbound_elapsed(trip)
	if trip.next_event > interval or outbound < 1: return false
	if trip.next_event == 0:
		if trip.step != (2 if trip.purpose == SCOUT else 1): return false
	elif trip.step >= 2 or not trip.event.is_empty() or trip.has("rescue_result"): return false
	if trip.returning:
		var battle := Region.BATTLE_HOURS if trip.has("rescue_result") else 0
		var duration := outbound + Region.homeward_hours(trip.road_id,outbound) + battle
		return trip.elapsed >= outbound and trip.elapsed + trip.return_left == duration
	return trip.elapsed == outbound and (trip.next_event > 0 or not trip.event.is_empty())

static func report(game, trip: Dictionary) -> String:
	if trip.purpose != SCOUT or not trip.returning or int(trip.return_left) > 0 or trip.finished: return ""
	var road := Region.road(trip.road_id)
	if road.is_empty() or trip.question not in questions(trip.road_id): return ""
	var intel: Dictionary = game.crossing.intel
	var step := int(trip.step)
	match step:
		0: intel.last_place = "shop"
		1: intel.last_place = road.via
		2: intel.last_place = "crossing"
		_: return ""
	var answer := "Новых сведений нет."
	if step >= 1 and trip.question == road.intel:
		intel[road.intel] = true
		answer = "Лесорубы показали нижний настил." if road.intel == "landing" else "С гряды видны позиции дозора."
	elif step == 2 and trip.question == "people":
		intel.people = game.Crossing.TRAVELLERS.size()
		answer = "Переправы ждут %d человека — сын перевозчицы и двое пассажиров." % intel.people
	return "Разведка вернулась. Последняя точка — %s. %s" % [Region.PLACES[intel.last_place], answer]
