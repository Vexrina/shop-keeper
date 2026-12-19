extends RefCounted

const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Materials = preload("res://scripts/crafting/material_rules.gd")
const FIRST_PRICE := 70
const SECOND_PRICE := 80
const DEPOSIT := 20
const MEDICINE_COST := 1
const REPAIR_COST := Vector2i(1, 2)
const SHIELD_KIND := 3
const NAMES := {"son":"Сын", "passenger_a":"Первый пассажир", "passenger_b":"Второй пассажир"}

static func _visit_unavailable(game) -> String:
	if game.phase >= 2: return "С началом войны перевозчица перестала приходить за новыми заказами."
	if not game.recipe_available(SHIELD_KIND): return "Установите бронный верстак и освойте щиты."
	return ""

static func _shield_reason(game, item_id: int) -> String:
	if item_id <= 0: return "Выберите свободный щит со склада."
	var item: Dictionary = game.item_by_id(item_id)
	if item.is_empty() or item not in game.available_items(): return "Этого щита нет среди свободных вещей."
	if int(item.kind) != SHIELD_KIND or item.type_id != "shield": return "Перевозчице нужен щит."
	if item.processing not in Equipment.SHIELD_PROCESSING: return "Неизвестная обработка щита."
	return ""

static func _take_shield(game, item_id: int) -> Dictionary:
	var item: Dictionary = game.item_by_id(item_id)
	game.items.erase(item)
	var shield := {"id":item_id, "processing":item.processing, "quality":int(item.quality)}
	if item.material_id in Materials.SPECIAL: shield.material_id = item.material_id
	return shield

static func first_reason(game, item_id: int) -> String:
	if game.crossing.contract.stage != "offer": return "Щит для сына уже передан."
	if not game.can_act(): return game.blocked_reason()
	var reason := _visit_unavailable(game)
	if reason != "": return reason
	return _shield_reason(game, item_id)

static func deliver_first(game, item_id: int) -> String:
	var reason := first_reason(game, item_id)
	if reason != "": return reason
	var contract: Dictionary = game.crossing.contract
	contract.first_shield = _take_shield(game, item_id)
	contract.stage = "waiting"
	game.gold += FIRST_PRICE
	return game.record("Перевозчица купила сыну %s за %d золота." % [_shield_text(contract.first_shield), FIRST_PRICE])

static func visit_reason(game) -> String:
	if not game.can_act(): return game.blocked_reason()
	match game.crossing.contract.stage:
		"offer": return "Сначала передайте щит для сына."
		"waiting": return _visit_unavailable(game)
		_: return "Задаток за второй щит уже получен."

static func second_visit(game) -> String:
	var reason := visit_reason(game)
	if reason != "": return reason
	var contract: Dictionary = game.crossing.contract
	contract.deposit = DEPOSIT
	contract.stage = "ready"
	game.gold += DEPOSIT
	return game.record("Сын не вернулся с последним паромом. Перевозчица просит найти его и оставляет %d золота за второй щит. Остаток — %d." % [DEPOSIT, second_balance(game)])

static func second_pending(game) -> bool:
	var contract: Dictionary = game.crossing.contract
	return contract.stage in ["ready", "away", "returned"] and contract.second_shield.is_empty()

static func second_balance(game) -> int:
	return SECOND_PRICE - int(game.crossing.contract.deposit) if second_pending(game) else 0

static func second_reason(game, item_id: int) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.crossing.contract.stage in ["offer", "waiting"]: return "Дождитесь второго визита перевозчицы."
	if not second_pending(game): return "Второй щит уже оплачен и передан."
	return _shield_reason(game, item_id)

static func deliver_second(game, item_id: int) -> String:
	var reason := second_reason(game, item_id)
	if reason != "": return reason
	var contract: Dictionary = game.crossing.contract
	var balance := second_balance(game)
	contract.second_shield = _take_shield(game, item_id)
	game.gold += balance
	return game.record("Перевозчица забрала второй %s и доплатила %d золота." % [_shield_text(contract.second_shield), balance])

static func return_reason(game, result: Dictionary) -> String:
	if game.crossing.contract.stage != "away": return "Нет отряда на обратном пути от переправы."
	if not Crossing.valid_result(result): return "Неверное донесение с переправы."
	var trip: Dictionary = game.expedition_by_id(int(result.result_id.get_slice("/",1)))
	if trip.get("purpose") != game.Recon.RESCUE or result.result_id not in game.applied_results:
		return "Донесение относится к другому походу."
	if game.crossing.contract.mission != {"id":trip.id,"roster":trip.roster_ids}:
		return "Состав отряда не совпадает с поручением."
	if not trip.finished and (not trip.returning or trip.return_left > 0):
		return "Отряд ещё в пути."
	if result != delivery(trip): return "Итог не совпадает с донесением отряда."
	return ""

static func delivery(trip: Dictionary) -> Dictionary:
	var result: Dictionary = trip.get("rescue_result",{}).duplicate(true)
	if not result.is_empty() and trip.finished: result.tools = false
	return result

static func apply_return(game, result: Dictionary) -> String:
	var reason := return_reason(game, result)
	if reason != "": return reason
	var contract: Dictionary = game.crossing.contract
	contract.result = result.duplicate(true)
	contract.stage = "returned"
	contract.repaired = result.tools
	return game.record(scene_text(game) + " " + repair_text(game))

static func medicine_pending(game) -> bool:
	var contract: Dictionary = game.crossing.contract
	return contract.stage == "returned" and not contract.medicine_given and Crossing.outcome(contract.result.rescued) == "partial"

static func medicine_reason(game) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.crossing.contract.medicine_given: return "Лекарства уже переданы."
	if not medicine_pending(game): return "Просьбы о лекарствах нет."
	if game.medicine < MEDICINE_COST: return "На складе нет лекарств."
	return ""

static func give_medicine(game) -> String:
	var reason := medicine_reason(game)
	if reason != "": return reason
	game.medicine -= MEDICINE_COST
	game.crossing.contract.medicine_given = true
	return game.record("Перевозчица получила лекарства для спасённых. Со склада передано %d." % MEDICINE_COST)

static func repair_pending(game) -> bool:
	var contract: Dictionary = game.crossing.contract
	return contract.stage == "returned" and not contract.repaired and not contract.result.tools

static func repair_reason(game) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.crossing.contract.repaired: return "Нижний настил уже починен."
	if not repair_pending(game): return "Город ещё не заказывал ремонт."
	return game.material_shortage(REPAIR_COST)

static func repair(game) -> String:
	var reason := repair_reason(game)
	if reason != "": return reason
	game.iron -= REPAIR_COST.x
	game.wood -= REPAIR_COST.y
	game.crossing.contract.repaired = true
	return game.record("Городской заказ выполнен. Рабочие починили нижний настил из материалов мастерской.")

static func _shield_text(shield: Dictionary) -> String:
	return "щит №%d (%s, качество %d)" % [shield.id, Equipment.VARIANTS[shield.processing].to_lower(), int(shield.quality) + 1]

static func orders_text(game) -> String:
	var contract: Dictionary = game.crossing.contract
	if contract.stage == "offer":
		if _visit_unavailable(game) != "": return ""
		return "Щит для сына перевозчицы · %d золота." % FIRST_PRICE
	var first := "Сыну передан %s за %d золота." % [_shield_text(contract.first_shield), FIRST_PRICE]
	if contract.stage == "waiting": return first
	if second_pending(game):
		var hint := " Можно отправляться без него." if contract.stage == "ready" else ""
		return first + "\nВторой щит · цена %d, задаток %d, к оплате %d." % [SECOND_PRICE, contract.deposit, second_balance(game)] + hint
	return first + "\nВторой %s оплачен полностью · %d золота, включая задаток %d." % [_shield_text(contract.second_shield), SECOND_PRICE, contract.deposit]

static func repair_text(game) -> String:
	var contract: Dictionary = game.crossing.contract
	if contract.stage != "returned": return ""
	if contract.result.tools: return "Ящик инструментов доставлен. Рабочие починили нижний настил."
	if contract.repaired: return "Ящик не доставили. Нижний настил починен по городскому заказу."
	return "Ящик не доставили. Для ремонта нижнего настила город просит %d дерева и %d железа." % [REPAIR_COST.y, REPAIR_COST.x]

static func fates_text(result: Dictionary) -> String:
	var lines := PackedStringArray()
	if result.rescued.is_empty():
		lines.append("Паром отчалил без пассажиров." if result.departed else "Паром не отчалил.")
	for id in Crossing.TRAVELLERS:
		lines.append(NAMES[id] + (" отплыл." if id in result.rescued else " остался на берегу."))
	return " ".join(lines)

static func speech(game) -> String:
	var contract: Dictionary = game.crossing.contract
	match contract.stage:
		"offer":
			return "Нужен щит для сына. Он держит очередь на сходнях, пока я вожу людей."
		"waiting":
			return "Назад паром идёт пустым. Возьмёшь %d золота в задаток за второй щит?" % DEPOSIT
		"ready":
			return "С последним паромом сын не вернулся. Прошу тебя, разыщи его. Дорогу к пристани я покажу."
		"away":
			return "Есть вести с переправы?"
	match Crossing.outcome(contract.result.rescued):
		"full":
			if contract.first_shield.processing == "reinforced":
				return "Видишь вмятину? Как раз там, где ты поставил усиление."
			return "Узнаёшь? С ним я прикрывал людей на сходнях."
		"partial":
			if medicine_pending(game):
				return "Я продолжу искать остальных. Дай лекарство для тех, кого вывезли."
			return "Лекарства для спасённых у меня. Продолжу искать остальных."
		_:
			return "Никого не вывезли. Буду искать всех троих."

static func scene_text(game) -> String:
	var contract: Dictionary = game.crossing.contract
	var quote := "«%s»" % speech(game)
	if contract.stage in ["offer","waiting"] and _visit_unavailable(game) != "": return ""
	match contract.stage:
		"offer": return "Перевозчица раскладывает мелочь кучками по цене проезда. " + quote
		"waiting": return "Перевозчица вернулась. " + quote
		"ready": return quote
		"away": return "Перевозчица ждёт вестей от отряда."
	var story := fates_text(contract.result)
	if Crossing.outcome(contract.result.rescued) == "full":
		story += " Сын показывает свой %s." % _shield_text(contract.first_shield)
	return story + " " + quote

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(value) and value == int(value)

# Вызывать после проверки базовой схемы кампании, до изменения живого состояния.
static func valid_save(data: Dictionary) -> bool:
	if not Crossing.valid(data.get("crossing")): return false
	var contract: Dictionary = data.crossing.contract
	if contract.first_shield.is_empty() != (contract.stage == "offer"): return false
	var visited: bool = contract.stage in ["ready", "away", "returned"]
	if contract.deposit != (DEPOSIT if visited else 0): return false
	if not visited and not contract.second_shield.is_empty(): return false
	if contract.stage == "returned":
		if contract.result.tools and not contract.repaired: return false
		if contract.medicine_given and Crossing.outcome(contract.result.rescued) != "partial": return false
	if contract.stage == "offer": return true
	if not data.workstations.armor or "shield" not in data.learned_recipes: return false
	if not _whole(data.next_id) or not _whole(data.level): return false
	var issued := {}
	for shield in [contract.first_shield, contract.second_shield]:
		if shield.is_empty(): continue
		if not shield.has_all(["id", "processing", "quality"]): return false
		if shield.has("material_id"):
			if data.version < 8 or shield.size() != 4 or shield.material_id not in ["fine_steel","linden"]: return false
			if shield.material_id == "linden" and shield.processing != "light": return false
		elif shield.size() != 3: return false
		if not _whole(shield.id) or shield.id < 1 or shield.id >= data.next_id or issued.has(int(shield.id)): return false
		if not _whole(shield.quality) or shield.quality < 0 or shield.quality >= data.level: return false
		if shield.processing not in Equipment.SHIELD_PROCESSING: return false
		issued[int(shield.id)] = true
	for item in data.items:
		if issued.has(int(item.id)): return false
	for person in data.characters.values():
		for item in person.personal_inventory:
			if issued.has(int(item.id)): return false
		for id in person.equipment.values():
			if issued.has(int(id)): return false
	for hero in data.heroes:
		if not _whole(hero.item) or issued.has(int(hero.item)): return false
	if data.work.get("kind") == "sell":
		var sale = data.work.get("data")
		if not sale is Dictionary or not sale.get("item", {}) is Dictionary: return false
		if sale.has("item") and (not _whole(sale.item.get("id")) or issued.has(int(sale.item.id))): return false
	return true
