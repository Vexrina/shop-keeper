extends RefCounted

const Characters = preload("res://scripts/npc/character_catalog.gd")
const ARTELS := {
	"wood":{"name":"Лесорубы", "job":"Топор для валки леса", "road":"river_track", "price":10},
	"iron":{"name":"Рудокопы", "job":"Топор для крепей", "road":"ridge_cut", "price":14}
}
const PERIOD := 24
const LIMITS := [10,20,40]
const OPEN_HOUR := 6
const CLOSE_HOUR := 20
const REQUESTS := {
	"guard":{"who":"Стража","name":"Крепления для городских ворот","goods":"iron","line":"Нужны крепления. Ещё один удар — и ворота падут."},
	"traders":{"who":"Караванщики","name":"Ремонт караванных повозок","goods":"wood","line":"У двух телег треснули оси. Выручишь с ремонтом?"},
	"residents":{"who":"Жители","name":"Хлеб для старого квартала","goods":"food","line":"В старом квартале голодно. Поделишься хлебом?"}
}
const DONATION := 4
const QUEST_HOURS := 3

static func initial() -> Dictionary:
	return {}

static func until_open(hours: int) -> int:
	var hour := hours % 24
	if hour >= OPEN_HOUR and hour < CLOSE_HOUR: return 0
	return posmod(OPEN_HOUR-hour,24)

static func closed_text() -> String:
	return "Рынок закрыт до %02d:00" % OPEN_HOUR

static func market_reason(game) -> String:
	if not game.can_act(): return game.blocked_reason()
	return closed_text() if until_open(game.hours) else ""

static func buy_reason(game, resource: String) -> String:
	var reason := market_reason(game)
	if reason != "": return reason
	if not game.GOODS.has(resource): return "Неизвестный товар."
	if game.gold < game.goods_price(resource): return "Недостаточно золота."
	return ""

static func zone_reason(game, index: int) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.phase != 2 or index < 0 or index >= game.zones.size() or game.zones[index].control != "friendly":
		return "Дорога закрыта."
	if game.zones[index].delay >= 36: return "Снабжение доставлено на весь срок."
	if game.iron < 3 or game.food < 4: return "Обоз требует 3 железа и 4 еды."
	return ""

static func quest_reason(game, id: String) -> String:
	var reason := market_reason(game)
	if reason != "": return reason
	if id in game.quest_flags: return "Поручение уже выполнено."
	if not REQUESTS.has(id): return "Неизвестное поручение."
	var key: String = REQUESTS[id].goods
	if game.get(key) < DONATION: return "Нужно %d %s." % [DONATION,game.GOODS[key].name]
	return ""

static func town_quest(game, id: String) -> String:
	var reason := quest_reason(game,id)
	if not reason.is_empty(): return reason
	var key: String = REQUESTS[id].goods
	game.set(key,int(game.get(key))-DONATION)
	if id == "guard": game.defense += 1
	return game.begin_work("quest",QUEST_HOURS,{"id":id,"name":REQUESTS[id].name})

static func busy(game, group_index: int) -> bool:
	if group_index < 0: return false
	for deal in game.supply.values():
		if deal.get("group",-1) == group_index: return true
	return false

static func escorts(game, id: String) -> bool:
	for index in Characters.GROUP_IDS.size():
		if id in Characters.GROUP_IDS[index]: return busy(game,index)
	return false

static func has_caravan(game) -> bool:
	for deal in game.supply.values():
		if deal.mode in ["exchange","active"]: return true
	return false

static func tools(game) -> Array:
	return game.available_items().filter(func(item): return item.type_id == "axe")

static func duration(resource: String, group: int) -> int:
	var hours := 8 if resource == "wood" else 4
	return hours if group >= 0 else hours * 2

static func volume(game, resource: String, group: int) -> int:
	return int(game.GOODS[resource].amount) * (4 if group >= 0 else 2)

static func route_reason(game) -> String:
	var reason := market_reason(game)
	if reason != "": return reason
	if game.phase >= 3: return "Из-за осады артели ушли."
	if game.zones[0].control != "friendly": return "Степной тракт перекрыт."
	return ""

static func quote(game, resource: String, tool_id: int, group: int) -> Dictionary:
	if not ARTELS.has(resource) or group < -1 or group >= game.groups.size():
		return {"reason":"Выберите артель и способ доставки."}
	var hours := duration(resource,group)
	var fee: int = game.DepartureRules.fee(game,group)
	var meals: int = game.Region.supply_checks(hours) if group >= 0 else 0
	var reason := route_reason(game)
	if reason.is_empty() and game.supply.has(resource): reason = "Договор уже заключён."
	if reason.is_empty() and not tools(game).any(func(item): return item.id == tool_id):
		reason = "Нужен свободный топор."
	if reason.is_empty() and group >= 0:
		reason = game.departure_reason(0,group,meals,meals,0)
	return {"reason":reason, "hours":hours, "meal":meals, "fee":fee, "amount":volume(game,resource,group)}

static func exchange(game, resource: String, tool_id: int, group: int) -> String:
	var order := quote(game,resource,tool_id,group)
	if not order.reason.is_empty(): return order.reason
	game.items.erase(game.item_by_id(tool_id))
	game.gold -= order.fee
	game.food -= order.meal
	game.water -= order.meal
	game.supply[resource] = {"mode":"exchange","tool":tool_id,"group":group,"due":game.hours+order.hours}
	if group >= 0 and game.visitor.get("character_id","") in game.groups[group].member_ids:
		game.refresh_customer()
	return game.record("%s получили топор №%d. Первая партия через %d ч." % [ARTELS[resource].name,tool_id,order.hours])

static func manage(game, resource: String, action: String, limit := 20) -> String:
	var blocked := market_reason(game)
	if blocked != "": return blocked
	var deal: Dictionary = game.supply.get(resource,{})
	if deal.is_empty() or deal.mode == "exchange": return "Договор доступен после первого рейса."
	var title: String = ARTELS[resource].name
	match action:
		"start":
			if deal.mode not in ["offer","paused"] or limit not in LIMITS: return "Проверьте условия поставки."
			var reason := route_reason(game)
			if not reason.is_empty(): return reason
			game.supply[resource] = {"mode":"active","due":game.hours+PERIOD,"limit":limit}
			return game.record("%s начнут поставки через %d ч." % [title,PERIOD])
		"pause":
			if deal.mode != "active": return "Нет активных поставок."
			game.supply[resource] = {"mode":"paused","limit":deal.limit}
			return game.record("%s приостановили поставки." % title)
		"cancel":
			game.supply.erase(resource)
			return game.record("Договор расторгнут. Новая сделка с артелью потребует топор.")
	return "Неизвестный приказ."

static func _report(game, resource: String, message: String) -> void:
	var speaker: String = game.reporting_party
	game.reporting_party = ARTELS[resource].name
	game.record(message)
	game.reporting_party = speaker

static func _deliver(game, resource: String, amount: int, price: int) -> void:
	game.gold -= price
	game.set(resource,int(game.get(resource))+amount)
	var payment := "за %d золота" % price if price else "за топор"
	_report(game,resource,"Доставлено %d %s %s." % [amount,game.GOODS[resource].name,payment])

static func shipment(game, resource: String) -> Dictionary:
	var deal: Dictionary = game.supply[resource]
	var truck := {"hours":int(deal.due)-game.hours, "price":0, "amount":int(game.GOODS[resource].amount), "reason":"", "carrier":"Возчики"}
	if deal.mode == "exchange":
		truck.carrier = game.groups[deal.group].name if deal.group >= 0 else "Вьючные лошади"
		truck.amount = volume(game,resource,deal.group)
		if game.zones[0].control != "friendly": truck.amount = truck.amount/2
	else:
		truck.price = ARTELS[resource].price
		if game.get(resource)+truck.amount > deal.limit: truck.reason = "Нет места для полной партии."
		elif game.gold < truck.price: truck.reason = "Не хватает золота."
	return truck

static func tick(game) -> void:
	if game.phase >= 3: return
	for resource in ARTELS:
		var deal: Dictionary = game.supply.get(resource,{})
		if not deal.has("due"): continue
		var remaining: int = deal.due-game.hours
		var closed: bool = game.zones[0].control != "friendly"
		if deal.mode == "exchange":
			if remaining <= duration(resource,deal.group)/2:
				var place: String = game.Region.road(ARTELS[resource].road).via
				if place not in game.known_places: game.known_places.append(place)
			if remaining > 0: continue
			_deliver(game,resource,shipment(game,resource).amount,0)
			game.supply[resource] = {"mode":"offer"}
		elif closed:
			game.supply[resource] = {"mode":"paused","limit":deal.limit}
			_report(game,resource,"Тракт закрыт. Поставки приостановлены без оплаты.")
		elif remaining <= 0:
			var truck := shipment(game,resource)
			deal.due = game.hours+PERIOD
			if not truck.reason.is_empty():
				_report(game,resource,truck.reason+" Рейс пропущен без оплаты.")
			else:
				_deliver(game,resource,truck.amount,truck.price)

static func siege(game) -> void:
	for resource in game.supply:
		var deal: Dictionary = game.supply[resource]
		if deal.mode == "exchange":
			_deliver(game,resource,volume(game,resource,deal.group)/2,0)
		_report(game,resource,"Артель покинула тракт. Договор закрыт.")
	game.supply.clear()

static func _integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(value) and value == int(value)

static func _valid_tool(data: Dictionary, id: Variant) -> bool:
	if not _integer(id) or id <= 0 or id >= data.next_id: return false
	for item in data.items:
		if item.id == id: return false
	for person in data.characters.values():
		for item in person.get("personal_inventory",[]):
			if item.id == id: return false
	if data.work.get("kind") == "sell" and data.work.data.get("item",{}).get("id") == id: return false
	for key in ["first_shield","second_shield"]:
		if data.crossing.contract[key].get("id") == id: return false
	return true

static func _valid_group(data: Dictionary, index: int) -> bool:
	if index == -1: return true
	if index < 0 or index >= Characters.GROUP_IDS.size() or data.phase < 1: return false
	var ids: Array = Characters.GROUP_IDS[index]
	if data.groups[index].get("member_ids") != ids or data.visitor.get("character_id","") in ids: return false
	var living := ids.filter(func(id): return data.characters[id].alive)
	if living.is_empty() or living.size() != data.groups[index].members: return false
	for trip in data.expeditions:
		if trip.group == index: return false
	return true

static func valid(data: Dictionary) -> bool:
	if not data.get("supply") is Dictionary: return false
	if data.phase >= 3: return data.supply.is_empty()
	var assigned := []
	var handed_over := []
	for resource in data.supply:
		var deal = data.supply[resource]
		if not ARTELS.has(resource) or not deal is Dictionary: return false
		match deal.get("mode"):
			"exchange":
				if deal.size() != 4 or not _integer(deal.get("group")) or not _integer(deal.get("due")): return false
				if not _valid_tool(data,deal.get("tool")) or deal.tool in handed_over: return false
				if not _valid_group(data,deal.group) or deal.group in assigned: return false
				if deal.due <= data.hours or deal.due > data.hours+duration(resource,deal.group): return false
				handed_over.append(deal.tool)
				if deal.group >= 0: assigned.append(deal.group)
			"offer":
				if deal.size() != 1: return false
			"active","paused":
				if not _integer(deal.get("limit")) or int(deal.limit) not in LIMITS: return false
				if deal.mode == "paused":
					if deal.size() != 2: return false
				elif deal.size() != 3 or not _integer(deal.get("due")) or deal.due <= data.hours or deal.due > data.hours+PERIOD: return false
			_: return false
	return true
