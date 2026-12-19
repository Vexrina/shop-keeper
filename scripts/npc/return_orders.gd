extends RefCounted

const Materials = preload("res://scripts/crafting/material_rules.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const WEAR_HOURS := 12
const DURATION := 2
const PAYMENT := 12
const REPLIES := [
	"Меч выручил. На лезвии осталась зазубрина.",
	"Топор весь день в работе. Подгонишь его ещё раз?",
	"Кристалл разболтался в дороге. Закрепишь?",
	"Щит принял удар. Глянь, что стало с ободом."
]

static func sold(game, person: Dictionary, sale: Dictionary) -> void:
	if sale.get("as_order",false): person.erase("overdue")
	if not sale.has("item") or sale.get("relationship",0) <= 0: return
	if sale.item.get("repaired",false): return
	sale.item.return_at = game.hours + WEAR_HOURS

static func missed(game, order: Dictionary) -> void:
	var owner: Dictionary = game.character(order.character_id)
	owner.overdue = int(order.kind)
	owner.relationship = int(owner.relationship) - 1

static func pending(game) -> Array:
	var queue := []
	if game.phase == 4: return queue
	for owner in game.characters.values():
		if not game.character_available(owner.id): continue
		for item in owner.personal_inventory:
			if item.has("return_at") and item.return_at <= game.hours: queue.append(item)
	queue.sort_custom(func(a,b): return a.return_at < b.return_at or (a.return_at == b.return_at and a.id < b.id))
	return queue

static func find_item(person: Dictionary, id: int) -> Dictionary:
	for item in person.personal_inventory:
		if item.id == id: return item
	return {}

static func trials(game, item: Dictionary) -> Array:
	if item.type_id not in game.materials.practice or game.character(item.owner_id).has("overdue"): return []
	return Materials.options(item.kind).filter(func(key): return not game.materials.learned.has(key))

static func reason(game, item: Dictionary, key: String) -> String:
	if not game.can_act(): return game.blocked_reason()
	if item.is_empty() or not item.has("return_at") or item.return_at > game.hours: return "Сейчас нет такой заявки."
	if not game.character_available(item.owner_id): return "Хозяин сейчас занят."
	if game.Apprentice.bench_reserved(game,game.RECIPES[item.kind].bench_id): return "Верстак занят учеником."
	if key != "" and key not in trials(game,item): return "Пробная заготовка недоступна."
	if key == "":
		return game.material_shortage(Vector2i(1,0) if item.kind < 2 else Vector2i(0,1))
	return ""

static func start(game, owner: String, id: int, key: String) -> String:
	if not game.characters.has(owner): return "Неизвестный владелец."
	var item := find_item(game.character(owner),id)
	var blocked := reason(game,item,key)
	if not blocked.is_empty(): return blocked
	if key == "":
		if item.kind < 2: game.iron -= 1
		else: game.wood -= 1
	return game.begin_work("repair",DURATION,{"owner":owner,"id":id,"material":key})

static func finish(game, job: Dictionary) -> void:
	var person: Dictionary = game.character(job.owner)
	var item := find_item(person,job.id)
	if not item.has("return_at"): return
	item.erase("return_at")
	item.repaired = true
	person.relationship = int(person.relationship) + 1
	person.last_repair = int(item.kind)
	game.gold += PAYMENT
	var message := "%s · ремонт №%d · +%d золота" % [person.name,item.id,PAYMENT]
	Materials.practice(game,item.type_id)
	if job.material != "":
		game.materials.learned[job.material] = {"owner":person.id,"recipe":item.type_id}
		item.material_id = job.material
		if job.material == "fine_steel": item.power += 2
		if job.material == "linden":
			if item.processing == "reinforced":
				item.power -= 2
				item.price -= 10
			item.processing = "light"
			item.visual_variant = "light"
		message += " · Освоено — " + Equipment.MATERIALS[job.material]
	game.last_customer_reaction = message
	game.record(message)

static func valid(data: Dictionary) -> bool:
	for person in data.characters.values():
		for key in ["overdue","last_repair"]:
			if person.has(key) and (not Tactical.integral(person[key]) or person[key] < 0 or person[key] > 3): return false
		for item in person.get("personal_inventory",[]):
			if item.has("repaired") and not item.repaired is bool: return false
			if not item.has("return_at"): continue
			var due = item.return_at
			if not Tactical.integral(due) or due < 0 or due > data.hours + WEAR_HOURS: return false
			if item.id <= 0 or item.get("repaired",false): return false
	if data.work.get("kind") != "repair": return true
	var job: Dictionary = data.work.data
	var owner = job.get("owner")
	if not data.characters.has(owner) or not data.characters[owner].alive or data.work.total != DURATION: return false
	if not Tactical.integral(job.get("id")): return false
	var item := find_item(data.characters[owner],job.id)
	if not item.has("return_at") or item.return_at > data.hours: return false
	if not data.production.queue.is_empty() and (item.kind < 2 or owner == "nim"): return false
	for hero in data.heroes:
		if hero.character_id == owner and hero.hired: return false
	for trip in data.expeditions:
		if owner in trip.roster_ids: return false
	for deal in data.supply.values():
		if deal.get("group",-1) >= 0 and owner in data.groups[int(deal.group)].member_ids: return false
	var key = job.get("material")
	return key == "" or (item.type_id in data.materials.practice and key in Materials.options(item.kind) and not data.materials.learned.has(key))
