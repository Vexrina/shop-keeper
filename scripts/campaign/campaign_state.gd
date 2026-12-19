extends RefCounted
## Hourly campaign simulation, independent from the interface.

const Characters = preload("res://scripts/npc/character_catalog.gd")
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const DepartureRules = preload("res://scripts/expeditions/departure_rules.gd")
const Crossing = preload("res://scripts/crossing/crossing_state.gd")
const Contract = preload("res://scripts/crossing/crossing_contract.gd")
const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const Captains = preload("res://scripts/crossing/crossing_captains.gd")
const CrossingAuto = preload("res://scripts/battle/crossing_auto.gd")
const Siege = preload("res://scripts/campaign/siege_rules.gd")
const Materials = preload("res://scripts/crafting/material_rules.gd")
const Returns = preload("res://scripts/npc/return_orders.gd")
const Supply = preload("res://scripts/market/supply_rules.gd")
const Story = preload("res://scripts/campaign/first_act.gd")
const Journeys = Story.Journeys
const Workshop = preload("res://scripts/crafting/workshop_rules.gd")
const SAVE_VERSION := 11
const MAX_QUALITY := 3
const UPGRADE_HOURS := 6
const ARMOR_COST := 90
const ARMOR_HOURS := 4
const ARMOR_GOALS := {"Ремесло":3,"Заказы":2,"Отношения":2}
const WORKSHOP_KEYS = ["workstations", "learned_recipes", "manual_draft"]
const SOCIAL_KEYS = ["characters", "visitor", "visitor_cursor", "craft_reputation", "trade_reputation", "sale_history", "craft_history", "orders_completed", "last_customer_reaction"]
const SAVE_PATH = "user://shop_keeper_v2.json"
const PHASES = ["Ремесло и торговля", "Дороги и контракты", "Приближение фронта", "Осада города", "Исход"]
const RECIPES = [
	{"id": "sword", "fitting":"bellows", "bench_id": "weapon", "category": "weapon", "name": "Меч", "iron": 3, "wood": 1, "power": 6, "price": 48, "hours": 3},
	{"id": "axe", "bench_id": "weapon", "category": "weapon", "name": "Топор", "iron": 2, "wood": 2, "power": 5, "price": 43, "hours": 2},
	{"id": "staff", "bench_id": "staff", "category": "weapon", "name": "Посох", "iron": 1, "wood": 3, "power": 4, "price": 38, "hours": 2},
	{"id": "shield", "bench_id": "armor", "category": "armor", "name": "Щит", "iron": 2, "wood": 2, "power": 5, "price": 54, "hours": 2},
]
const ZONES = [
	{"name": "Степной тракт", "description": "Караванный путь, придорожный колодец и вырубки у рощи.", "hours": 6, "events": 2, "power": 9, "iron": 2, "wood": 6, "gold": 55, "trait": "Страж тракта", "bonus": 2, "fall": 84},
	{"name": "Старая штольня", "description": "В старых выработках засели культисты.", "hours": 9, "events": 3, "power": 16, "iron": 8, "wood": 2, "gold": 80, "trait": "Разрушитель печатей", "bonus": 3, "fall": 60},
	{"name": "Красный перевал", "description": "Горная дорога к железистому источнику. Редкие соли для обработки стали.", "hours": 12, "events": 4, "power": 24, "iron": 6, "wood": 2, "gold": 110, "trait": "Клинок перевала", "bonus": 5, "fall": 36},
]
const RECRUITS = [
	{"name": "Мира", "role": "Следопыт", "power": 5, "cost": 35},
	{"name": "Борин", "role": "Страж", "power": 6, "cost": 45},
	{"name": "Элиан", "role": "Послушник Легиона", "power": 4, "cost": 30},
	{"name": "Тея", "role": "Травница", "power": 4, "cost": 30},
	{"name": "Ним", "role": "Разведчик", "power": 5, "cost": 35},
]
const GROUPS = [
	{"name": "Серые плащи", "build": "Следопыт, щитоносец, травница · сбалансированный отряд", "power": 18, "fee": 25, "rep": 4},
	{"name": "Дозор перевала", "build": "Два легионера и лекарь · тяжёлая экипировка", "power": 29, "fee": 45, "rep": 8},
]
const GOODS = {
	"iron": {"name": "железа", "amount": 5, "price": 20},
	"wood": {"name": "дерева", "amount": 5, "price": 16},
	"food": {"name": "еды", "amount": 8, "price": 12},
	"water": {"name": "воды", "amount": 8, "price": 8},
	"medicine": {"name": "лекарств", "amount": 3, "price": 15},
}
const SAVE_KEYS = ["hours", "gold", "iron", "wood", "food", "water", "medicine", "salts", "level", "reputation", "residents", "next_id", "next_expedition", "items", "heroes", "groups", "expeditions", "orders", "journal", "completed", "phase", "party_unlocked", "personal_done", "war_start", "zones", "work", "siege_round", "defense", "evacuation", "mayor_safe", "route", "ending", "quest_flags", "rng_seed"]
const Region = preload("res://scripts/expeditions/region_slice.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const Apprentice = preload("res://scripts/npc/apprentice_rules.gd")
var story: Dictionary = Story.initial()
var battle: Dictionary = {}
var applied_results: Array = []
var known_places: Array = []
var production: Dictionary = Apprentice.initial()
var supply: Dictionary = Supply.initial()
var materials: Dictionary = Materials.initial()
var crossing: Dictionary = Crossing.initial()
var characters: Dictionary = {}
var visitor: Dictionary = {}
var visitor_cursor: int = 0
var craft_reputation: int = 0
var trade_reputation: int = 0
var sale_history: Dictionary = {}
var craft_history: Dictionary = {}
var orders_completed: int = 0
var last_customer_reaction: String = ""
var workstations: Dictionary = Workshop.initial()
var crates: Array = []
var learned_recipes: Array = ["axe"]
var manual_draft: Dictionary = {}
var spatial_state: Dictionary = {} # Optional first-person presentation pose; old saves default safely.
var _rejected_files := {}
var hours: int = 8
var gold: int = 120
var iron: int = 12
var wood: int = 10
var food: int = 16
var water: int = 16
var medicine: int = 3
var salts: int = 0
var level: int = 1
var reputation: int = 0
var residents: int = 0
var next_id: int = 1
var next_expedition: int = 1
var items: Array = []
var heroes: Array = []
var groups: Array = []
var expeditions: Array = []
var orders: Array = []
var journal: Array = []
var completed: int = 0
var phase: int = 0
var party_unlocked: bool = false
var personal_done: bool = false
var war_start: int = -1
var zones: Array = []
var work: Dictionary = {}
var siege_round: int = 0
var defense: int = 0
var evacuation: int = 0
var mayor_safe: bool = false
var route: String = ""
var ending: Dictionary = {}
var quest_flags: Array = []
var rng_seed: int = 72531

func _init() -> void:
	for data in RECRUITS:
		var hero: Dictionary = data.duplicate(true)
		hero.merge({"hired": false, "alive": true, "item": -1})
		heroes.append(hero)
	for data in GROUPS:
		var group: Dictionary = data.duplicate(true)
		group.merge({"trust": 0, "members": 3})
		groups.append(group)
	for data in ZONES:
		zones.append({"control": "friendly", "delay": 0, "fall_at": data.fall})
	initialize_characters()
	initialize_group_equipment()
	new_orders()
	refresh_customer()
	record("Калайон. Двор арендован. Соберите инструменты у верстака.")

func clock_text() -> String:
	return "День %d · %02d:00" % [int(hours / 24) + 1, hours % 24]

var trip_reports: Array = []
var unread_reports := 0
var reporting_party := ""

func record(message: String) -> String:
	journal.push_front("%s  /  %s" % [clock_text(), message])
	journal = journal.slice(0, 100)
	if reporting_party != "":
		trip_reports.push_front("%s · %s" % [reporting_party,journal.front()])
		trip_reports = trip_reports.slice(0,100)
		unread_reports = mini(unread_reports+1,trip_reports.size())
	return message

func has_event() -> bool:
	for expedition in expeditions:
		if not expedition.get("event", {}).is_empty(): return true
	return false

func can_act() -> bool:
	return phase < 4 and battle.is_empty() and work.is_empty() and not has_event()

func blocked_reason() -> String:
	if phase == 4: return "Кампания завершена. Итоги — в летописи."
	if not battle.is_empty(): return "Сначала завершите бой."
	if has_event(): return "Время остановлено: сначала решите событие экспедиции."
	return "Сначала завершите начатое дело."

func initialize_characters() -> void:
	characters = Characters.create()
	for i in heroes.size(): heroes[i].character_id = Characters.HERO_IDS[i]
	for i in groups.size(): groups[i].member_ids = Characters.GROUP_IDS[i].duplicate()
	for group in groups:
		for i in group.member_ids.size(): characters[str(group.member_ids[i])].alive = i < int(group.members)
	sync_character_lives()

func sync_character_lives() -> void:
	for hero in heroes:
		characters[str(hero.character_id)].alive = bool(hero.alive)
	for group in groups:
		group.members = group.member_ids.filter(func(id): return character(str(id)).alive).size()

func initialize_group_equipment() -> void:
	# Private starting kit replaces the old group's abstract equipment power.
	# Negative IDs are reserved for these six permanent, non-player instances.
	for group_index in groups.size():
		for i in groups[group_index].member_ids.size():
			var id: String = str(groups[group_index].member_ids[i])
			var person: Dictionary = character(id)
			if not person.alive: continue
			var kind: int = ([1,0,2] if group_index == 0 else [0,1,2])[i]
			var reinforced: bool = group_index == 1 and i < 2
			var recipe: Dictionary = RECIPES[kind]
			var item: Dictionary = {"id":-100-group_index*3-i,"kind":kind,"quality":0,"power":int(recipe.power)+(2 if reinforced else 0),"price":int(recipe.price)+(10 if reinforced else 0),"owner":-2,"owner_id":id,"trait":"","trait_bonus":0,"kills":0,"processing":"reinforced" if reinforced else "standard"}
			Equipment.normalize(item,RECIPES)
			if person.personal_inventory.is_empty(): person.personal_inventory.append(item)
			if int(person.equipment.weapon) == -1:
				for purchase in person.personal_inventory:
					if str(purchase.slot) == "weapon": person.equipment.weapon = int(purchase.id)

func character(id: String) -> Dictionary:
	return characters.get(id, {})

func occupation(id: String) -> String:
	if Tactical.is_last_ferry(battle) and battle.units.any(func(unit): return unit.id == id): return "battle"
	if character(id).is_empty() or not character(id).alive: return "dead"
	if character_on_expedition(id):
		var trip := expedition_by_id(int(battle.get("trip_id",-1)))
		return "battle" if not trip.is_empty() and id in expedition_roster(trip) else "expedition"
	if Apprentice.busy(self,id): return "apprentice"
	var index := hero_index(id)
	if index >= 0 and heroes[index].hired: return "party"
	if visitor.get("character_id","") == id: return "visitor"
	for group in groups:
		if id in group.member_ids: return "party"
	return "free"

func character_available(id: String) -> bool:
	var assignment := occupation(id)
	return assignment in ["free","visitor"] or (assignment == "party" and hero_index(id) == -1)

func character_on_expedition(id: String) -> bool:
	if Supply.escorts(self,id): return true
	for expedition in expeditions:
		if id in expedition_roster(expedition): return true
	return false

func recipe_available(kind: int) -> bool:
	if kind < 0 or kind >= RECIPES.size(): return false
	return Workshop.enabled(RECIPES[kind],learned_recipes,workstations,level)

func recipe_reason(kind: int) -> String:
	if kind < 0 or kind >= RECIPES.size(): return "Рецепт неизвестен."
	return Workshop.missing(self,RECIPES[kind])

func buy_fitting(id: String) -> String:
	return Workshop.buy(self,id)

func available_recipes() -> Array:
	var result: Array = []
	for i in RECIPES.size():
		if recipe_available(i): result.append(i)
	return result

func armor_progress() -> Dictionary:
	var relationship := 0
	for person in characters.values(): relationship = maxi(relationship,int(person.relationship))
	return {"Ремесло":craft_reputation,"Заказы":orders_completed,"Отношения":relationship}

func workstation_reason(id: String) -> String:
	if not can_act(): return blocked_reason()
	if id in Workshop.FITTINGS: return Workshop.install_reason(self,id)
	if id != "armor": return "Неизвестное рабочее место."
	if workstations.armor: return "Бронный верстак уже установлен."
	var progress := armor_progress()
	var missing: Array = []
	for goal in ARMOR_GOALS:
		if progress[goal] < ARMOR_GOALS[goal]:
			missing.append("%s %d/%d" % [goal,progress[goal],ARMOR_GOALS[goal]])
	if gold < ARMOR_COST: missing.append("золото %d/%d" % [gold,ARMOR_COST])
	return "Нужно: " + "; ".join(missing) + "." if not missing.is_empty() else ""

func unlock_workstation(id: String) -> String:
	var reason: String = workstation_reason(id)
	if reason != "": return reason
	if id in Workshop.FITTINGS: return begin_work("workstation",Workshop.FITTINGS[id].hours,{"id":id})
	gold -= ARMOR_COST
	return begin_work("workstation",ARMOR_HOURS,{"id":id})

func refresh_customer() -> void:
	var ids: Array = characters.keys()
	for offset in ids.size():
		var index: int = (visitor_cursor + offset) % ids.size()
		var id: String = str(ids[index])
		if not character_available(id): continue
		var person: Dictionary = character(id)
		var needs: Array = person.needs.filter(func(kind): return recipe_available(int(kind)))
		if needs.is_empty(): continue
		visitor = {"character_id": id, "kind": needs[int(person.visits) % needs.size()], "budget": person.wealth, "preference": person.preference}
		visitor_cursor = (index + 1) % ids.size()
		person.visits = int(person.visits) + 1
		return
	visitor = {}

func current_customer() -> Dictionary:
	if visitor.is_empty() or not character_available(str(visitor.character_id)): refresh_customer()
	if visitor.is_empty(): return {}
	var result: Dictionary = character(str(visitor.character_id)).duplicate(true)
	result.merge(visitor, true)
	return result

func customer_request_text() -> String:
	var customer: Dictionary = current_customer()
	if customer.is_empty(): return "Пока нет свободных посетителей."
	return "Ищет: %s · достаток до %d золота. %s" % [RECIPES[int(customer.kind)].name, customer.budget, customer.preference]

func sale_quote(item: Dictionary, as_order: bool = false) -> int:
	if as_order:
		return int(orders[0].reward) + int(item.quality) * 15 if not orders.is_empty() else 0
	var customer: Dictionary = current_customer()
	if customer.is_empty(): return 0
	return mini(int(customer.budget), int(item.price) + reputation + Apprentice.premium(self,item) + (5 if "shelf" in [story.boards,story.prologue.invest] else 0))

func new_orders() -> void:
	var day: int = int(hours / 24)
	var kinds := available_recipes()
	var kind: int = int(kinds[orders_completed % kinds.size()])
	var demand := Apprentice.demand_kind(self)
	if demand in kinds: kind = demand
	var candidates: Array = characters.keys().filter(func(id): return character_available(str(id)) and kind in character(str(id)).needs)
	var id: String = str(candidates[orders_completed % candidates.size()]) if not candidates.is_empty() else "vera"
	orders = [{"name": character(id).name, "character_id": id, "kind": kind, "reward": 66 + reputation, "due": (day + 3) * 24 - 1}]

func repair_orders() -> void:
	if orders.is_empty(): return
	var person: Dictionary = character(str(orders[0].get("character_id","")))
	if person.is_empty() or not bool(person.alive) or not recipe_available(int(orders[0].kind)):
		new_orders()
		record("Недоступный заказ заменён новым обращением без штрафа известности.")

func item_by_id(id: int) -> Dictionary:
	if id == -1: return {}
	for item in items:
		if int(item.id) == id: return item
	for group in groups:
		for person_id in group.member_ids:
			for item in character(str(person_id)).get("personal_inventory",[]):
				if int(item.id) == id: return item
	return {}

func available_items() -> Array:
	return items.filter(func(item): return int(item.owner) == -1 and str(item.get("owner_id","")) == "")

func item_name(item: Dictionary) -> String:
	var finishes: PackedStringArray = []
	if item.get("material_id") in Materials.SPECIAL: finishes.append(item_material(item))
	for affix in item.get("affixes",[]):
		if Apprentice.AFFIXES.has(affix): finishes.append(Apprentice.AFFIXES[affix])
	var suffix := " · " + ", ".join(finishes) if not finishes.is_empty() else ""
	var finish: String = {"reinforced":" · усиленный", "light":" · лёгкий"}.get(item.get("processing","standard"), "")
	return ("%s%s · Q%d%s" % [RECIPES[int(item.kind)].name, " «%s»" % item.trait if item.trait != "" else "", int(item.quality) + 1, finish]) + suffix

func item_material(item: Dictionary) -> String:
	return str(Equipment.MATERIALS.get(str(item.get("material_id","iron")), "Железо"))

func begin_work(kind: String, duration: int, data: Dictionary = {}) -> String:
	work = {"kind": kind, "remaining": duration, "total": duration, "data": data}
	return continue_work()

func continue_work() -> String:
	if has_event() or not battle.is_empty(): return blocked_reason()
	while not work.is_empty() and phase < 4:
		if int(work.remaining) <= 0:
			var done: Dictionary = work.duplicate(true)
			work = {}
			finish_work(str(done.kind), done.data)
			break
		work.remaining = int(work.remaining) - 1
		advance_hour()
		if has_event():
			return record("Дело прервано известием с дороги. Откройте экспедиции; оставшееся время сохранено.")
	return str(journal[0]) if not journal.is_empty() else "Готово."

func finish_work(kind: String, data: Dictionary) -> void:
	match kind:
		"craft":
			var recipe: Dictionary = RECIPES[int(data.kind)]
			var quality: int = int(data.quality)
			var processing: String = data.get("processing","standard")
			var material: String = data.get("material","")
			var stats := Materials.stats(materials,recipe,quality,processing,material)
			items.append({"id": next_id, "kind": data.kind, "quality": quality, "power": stats.power, "price": stats.price, "owner": -1, "trait": "", "trait_bonus": 0, "kills": 0})
			var item: Dictionary = items.back()
			item.recipe_id = recipe.id
			item.processing = processing
			if not material.is_empty(): item.material_id = material
			if data.get("manual",false): Materials.practice(self,recipe.id)
			Equipment.normalize(item, RECIPES)
			next_id += 1
			var craft_key: String = "%d:%d" % [int(data.kind), quality]
			if not craft_history.has(craft_key):
				craft_history[craft_key] = true
				craft_reputation += 1
			record("Выкован %s, качество %d." % [recipe.name, quality + 1])
		"repair": Returns.finish(self,data)
		"buy":
			set(str(data.resource), int(get(str(data.resource))) + int(data.amount))
			record("Доставлено %d ед. %s." % [data.amount, GOODS[str(data.resource)].name])
		"sell":
			complete_sale_equipment(data)
			gold += int(data.price)
			reputation += int(data.rep)
			var id: String = str(data.get("character_id", ""))
			if not character(id).is_empty():
				Returns.sold(self,character(id),data)
				character(id).relationship = int(character(id).relationship) + int(data.get("relationship", 0))
				var sale_key: String = str(data.get("sale_key", ""))
				sale_history[sale_key] = int(sale_history.get(sale_key, 0)) + 1
				trade_reputation += int(data.get("trade_rep", 0))
				if bool(data.get("as_order", false)): orders_completed += 1
				last_customer_reaction = "%s: %s" % [character(id).name, "Спасибо, это именно то, что нужно!" if int(data.get("relationship", 0)) > 0 else "Сгодится как запасное снаряжение."]
				refresh_customer()
			record("Продано: %s за %d золота. Репутация +%d." % [data.name, data.price, data.rep])
		"upgrade":
			level += 1
			record("Мастерская улучшена до уровня %d." % level)
		"workstation":
			if data.id in Workshop.FITTINGS:
				Workshop.finish(self,data.id)
				return
			if data.id != "armor": return
			workstations.armor = true
			if "shield" not in learned_recipes: learned_recipes.append("shield")
			for id in ["borin","oswin","daren","vera"]:
				if 3 not in character(id).needs: character(id).needs.append(3)
			var buyer_id: String = "borin" if character_available("borin") else "vera"
			orders = [{"name": character(buyer_id).name,"character_id":buyer_id,"kind":3,"reward":82 + reputation,"due":hours + 72}]
			record("Установлен бронный верстак. Освоен щит; получен первый заказ на новое изделие.")
		"license":
			phase = 1
			if story.step == "license":
				if story.guard > 0: story.step = "dispatch"
				else: Journeys.begin(story)
			record("Гильдия выдала торговую лицензию. Теперь можно нанимать готовые группы для экспедиций.")
		"party":
			party_unlocked = true
			record("Открыт собственный отряд. Нанимайте героев по одному; стали доступны личные поручения.")
		"recruit":
			heroes[int(data.hero)].hired = true
			var id: String = str(heroes[int(data.hero)].character_id)
			# Bring the resident's own worn purchases into the player roster once.
			for item in equipment_items(id):
				if character(id).personal_inventory.has(item):
					character(id).personal_inventory.erase(item)
					item.erase("return_at")
					items.append(item)
				item.owner = int(data.hero)
			sync_legacy_equipment(id)
			if visitor.get("character_id") == id: refresh_customer()
			if not orders.is_empty() and str(orders[0].character_id) == str(heroes[int(data.hero)].character_id): new_orders()
			current_customer()
			record("%s принят в постоянный отряд." % heroes[int(data.hero)].name)
		"war":
			phase = 2
			war_start = hours
			record("Гонец подтвердил вторжение. Мэр просит снабжать оборону. С этого часа фронт движется по календарю.")
		"supply":
			var zone: Dictionary = zones[int(data.zone)]
			if zone.control == "friendly":
				zone.delay = mini(36, int(zone.delay) + 12)
				defense += 1
				record("Снабжение доставлено: %s. Задержка фронта +12 ч. (общий предел 36 ч.)." % ZONES[int(data.zone)].name)
			else:
				iron += 3
				food += 4
				record("Дорога перерезана: обоз вернулся, припасы возвращены на склад.")
		"quest":
			quest_flags.append(data.id)
			residents += 2
			reputation += 1
			gold += 25
			record("Выполнено поручение: %s. +25 золота, +1 репутация, жители +2." % data.name)
		"siege": resolve_siege(str(data.choice))
		"wait": record("Отдых завершён. Новости с дорог внесены в летопись.")
	if orders.is_empty(): new_orders()

func craft_plan(kind: int, quality: int, processing := "standard", material := "") -> Dictionary:
	var plan := Materials.stats(materials,RECIPES[kind],quality,processing,material)
	if kind in [0,1] and story.prologue.invest == "tools": plan.hours = maxi(1,plan.hours-1)
	return plan

func material_cost(kind: int, quality: int, processing := "standard", material := "") -> Vector2i:
	return craft_plan(kind,quality,processing,material).cost

func material_shortage(cost: Vector2i) -> String:
	var parts := PackedStringArray()
	if iron < cost.x: parts.append("железо ×%d" % (cost.x-iron))
	if wood < cost.y: parts.append("дерево ×%d" % (cost.y-wood))
	return "" if parts.is_empty() else "Не хватает: " + ", ".join(parts)

func craft_reason(kind: int, quality: int, processing := "standard", material := "") -> String:
	if not can_act(): return blocked_reason()
	if not recipe_available(kind): return recipe_reason(kind)
	if quality < 0 or quality >= level: return "Качество недоступно."
	if Apprentice.bench_reserved(self,RECIPES[kind].bench_id): return "Верстак занят учеником."
	if processing not in Equipment.processing_options(kind): return "Неизвестная обработка."
	if material != "" and not materials.learned.has(material): return "Сначала выполните пробный заказ."
	if not Materials.fits(kind,processing,material): return "Материал не подходит к изделию."
	var plan := craft_plan(kind,quality,processing,material)
	if gold < plan.gold: return "На заготовку нужно %d золота." % plan.gold
	return material_shortage(plan.cost)

func craft(kind: int, quality: int, processing := "standard", material := "") -> String:
	var reason := craft_reason(kind,quality,processing,material)
	if reason != "": return reason
	var stats := craft_plan(kind,quality,processing,material)
	Materials.consume(self,stats,material)
	manual_draft = {}
	return begin_work("craft",stats.hours,{"kind":kind,"quality":quality,"processing":processing,"material":material,"manual":true})

func goods_price(resource: String) -> int:
	return int(GOODS[resource].price) + (5 if phase >= 2 else 0)

func buy(resource: String) -> String:
	var reason := Supply.buy_reason(self,resource)
	if reason != "": return reason
	var goods: Dictionary = GOODS[resource]
	gold -= goods_price(resource)
	return begin_work("buy", 1, {"resource": resource, "amount": goods.amount})

func sell(id: int, as_order: bool = false) -> String:
	if not can_act(): return blocked_reason()
	var item: Dictionary = item_by_id(id)
	if item.is_empty() or int(item.owner) != -1 or str(item.get("owner_id","")) != "": return "Предмет недоступен: надетое снаряжение нельзя продать."
	var customer: Dictionary = current_customer()
	if customer.is_empty(): return "Сейчас нет доступного покупателя."
	var character_id: String = str(customer.character_id)
	if as_order:
		if orders.is_empty() or int(item.kind) != int(orders[0].kind): return "Для заказа нужен другой предмет."
		character_id = str(orders[0].character_id)
		if not character_available(character_id): return "Заказчик сейчас в походе. Дождитесь возвращения."
	var price: int = sale_quote(item, as_order)
	var sale_key: String = "%s:%d" % [character_id, int(item.kind)]
	var matching: bool = as_order or int(item.kind) == int(customer.kind)
	var rep: int = 2 if as_order else (1 if matching and not sale_history.has(sale_key) else 0)
	var data: Dictionary = {"name": item_name(item), "price": price, "rep": rep, "character_id": character_id, "relationship": 2 if as_order else (1 if matching else 0), "trade_rep": 1 if as_order or not sale_history.has(sale_key) else 0, "sale_key": sale_key, "as_order": as_order}
	data.item = item.duplicate(true)
	if as_order: orders.clear()
	items.erase(item)
	return begin_work("sell", 1, data)

func upgrade_cost() -> int:
	return level * 80

func upgrade_reason() -> String:
	if not can_act(): return blocked_reason()
	if level >= MAX_QUALITY: return "Достигнуто высшее качество."
	if gold < upgrade_cost(): return "Не хватает %d золота." % (upgrade_cost()-gold)
	return ""

func upgrade() -> String:
	var reason := upgrade_reason()
	if reason != "": return reason
	gold -= upgrade_cost()
	return begin_work("upgrade", UPGRADE_HOURS)

func story_scene() -> Dictionary:
	return Story.scene(self)

func story_marker() -> Dictionary:
	return Story.marker(self)

func story_choice(id: String) -> String:
	return Story.choose(self,id)

func license_reason() -> String:
	if not can_act(): return blocked_reason()
	if story.step not in ["license","legacy"]: return "Нужно поручительство. У навеса · " + str(story_marker().get("label",""))
	if phase != 0 or reputation < 4 or gold < 40: return "Лицензия: репутация 4 и 40 золота."
	return ""

func unlock_expeditions() -> String:
	var reason := license_reason()
	if reason != "": return reason
	gold -= 40
	return begin_work("license", 2)

func unlock_party() -> String:
	if not can_act(): return blocked_reason()
	if phase < 1 or party_unlocked or reputation < 8 or gold < 60: return "Свой отряд: репутация 8 и 60 золота."
	gold -= 60
	return begin_work("party", 2)

func recruit_cost(index: int) -> int:
	return maxi(1, int(heroes[index].cost) - mini(10, int(character(str(heroes[index].character_id)).relationship)))

func recruit_reason(index: int) -> String:
	if not can_act(): return blocked_reason()
	if index < 0 or index >= heroes.size() or not party_unlocked: return "Найм недоступен: откройте свой отряд."
	var hero: Dictionary = heroes[index]
	if Apprentice.busy(self,str(hero.character_id)): return "Занят у верстака."
	if hero.hired: return "Уже в вашем отряде."
	if not hero.alive: return "Персонаж погиб."
	if character_on_expedition(str(hero.character_id)) or not own_expedition().is_empty(): return "Дождитесь возвращения своего отряда."
	if alive_party().size() >= 3: return "В постоянном отряде три места."
	if gold < recruit_cost(index): return "Не хватает золота: нужно %d." % recruit_cost(index)
	return ""

func recruit(index: int) -> String:
	var reason: String = recruit_reason(index)
	if reason != "": return reason
	gold -= recruit_cost(index)
	return begin_work("recruit", 2, {"hero": index})

func dismiss(index: int) -> String:
	if not can_act(): return blocked_reason()
	if index < 0 or index >= heroes.size() or not heroes[index].hired or not heroes[index].alive: return "Герой недоступен."
	if not own_expedition().is_empty(): return "Дождитесь возвращения своего отряда."
	var id: String = str(heroes[index].character_id)
	for slot in Equipment.SLOTS:
		unequip_character(id, str(slot))
	heroes[index].hired = false
	return record("%s покинул отряд; снаряжение возвращено на склад." % heroes[index].name)

func alive_party() -> Array:
	var result: Array = []
	for i in heroes.size():
		if heroes[i].hired and heroes[i].alive: result.append(i)
	return result

func equipment_items(id: String) -> Array:
	var result: Array = []
	var person := character(id)
	if person.is_empty(): return result
	for slot in Equipment.SLOTS:
		var equipped := int(person.equipment.get(slot,-1))
		if equipped == -1: continue
		var item := item_by_id(equipped)
		if item.is_empty():
			for purchase in person.get("personal_inventory",[]):
				if int(purchase.id) == equipped:
					item = purchase
					break
		if not item.is_empty(): result.append(item)
	return result

func hero_index(id: String) -> int:
	for i in heroes.size():
		if str(heroes[i].character_id) == id: return i
	return -1

func equipment_reason(id: String, item_id: int) -> String:
	if not can_act(): return blocked_reason()
	var index: int = hero_index(id)
	if index < 0 or not heroes[index].hired or not heroes[index].alive: return "Управлять можно только снаряжением живого бойца своего отряда."
	if character_on_expedition(id): return "Снаряжение осталось с героем в походе."
	var item: Dictionary = item_by_id(item_id)
	if item.is_empty() or str(item.get("owner_id","")) != "" or int(item.owner) != -1: return "Предмет уже принадлежит другому владельцу или недоступен."
	if str(item.type_id) not in Equipment.CLASSES[str(character(id).class_id)].types: return "Этот тип снаряжения не подходит классу."
	return ""

func equip_character(id: String, item_id: int) -> String:
	var reason: String = equipment_reason(id,item_id)
	if reason != "": return reason
	var item: Dictionary = item_by_id(item_id)
	var slot: String = str(item.slot)
	release_slot(id,slot)
	character(id).equipment[slot] = item_id
	item.owner_id = id
	item.owner = hero_index(id)
	sync_legacy_equipment(id)
	return record("%s: %s надет в слот %s." % [character(id).name,item_name(item),slot])

func release_slot(id: String, slot: String) -> void:
	var item: Dictionary = item_by_id(int(character(id).equipment.get(slot,-1)))
	if not item.is_empty():
		item.owner_id = ""
		item.owner = -1
	character(id).equipment[slot] = -1
	sync_legacy_equipment(id)

func sync_legacy_equipment(id: String) -> void:
	var index: int = hero_index(id)
	if index >= 0: heroes[index].item = int(character(id).equipment.weapon)

func unequip_character(id: String, slot: String) -> String:
	if not can_act(): return blocked_reason()
	var index: int = hero_index(id)
	if index < 0 or not heroes[index].hired or not heroes[index].alive: return "Герой недоступен."
	if character_on_expedition(id): return "Снаряжение осталось с героями в походе."
	if slot not in Equipment.SLOTS: return "Неизвестный слот."
	release_slot(id,slot)
	return record("%s: слот освобождён, предмет возвращён на склад." % character(id).name)

func equip(index: int, id: int) -> String:
	if index < 0 or index >= heroes.size(): return "Герой недоступен."
	if id == -1: return unequip_character(str(heroes[index].character_id),"weapon")
	return equip_character(str(heroes[index].character_id),id)

func character_status(id: String) -> String:
	if character(id).is_empty(): return "Неизвестный персонаж"
	if not character(id).alive: return "Погиб"
	if occupation(id) == "apprentice": return "У верстака"
	if occupation(id) == "battle": return "В бою"
	if character_on_expedition(id): return "В походе"
	var index: int = hero_index(id)
	if index >= 0 and heroes[index].hired: return "В своём отряде"
	for group in groups:
		if id in group.member_ids: return "Готовая группа: " + str(group.name)
	return "Доступен"

func class_description(id: String) -> String:
	var definition: Dictionary = Equipment.CLASSES[str(character(id).class_id)]
	return "%s · %s" % [definition.name,definition.effect]

func character_power(id: String) -> int:
	if character(id).is_empty() or not character(id).alive: return 0
	var index: int = hero_index(id)
	var total: int = int(heroes[index].power) if index >= 0 else int(Equipment.BASE_POWER[id])
	for item in equipment_items(id): total += int(item.power)
	return total

func party_power() -> int:
	var total: int = 0
	for index in alive_party(): total += character_power(str(heroes[index].character_id))
	return total

func group_power(index: int) -> int:
	var total: int = 0
	for id in groups[index].member_ids: total += character_power(str(id))
	return total

func expedition_roster(expedition: Dictionary) -> Array:
	if expedition.has("roster_ids"): return expedition.roster_ids
	if int(expedition.group) >= 0: return groups[int(expedition.group)].member_ids
	return alive_party().map(func(index): return str(heroes[index].character_id))

func class_count(expedition: Dictionary, class_id: String) -> int:
	var count: int = 0
	for id in expedition_roster(expedition):
		if character(str(id)).alive and str(character(str(id)).class_id) == class_id: count += 1
	return count

func group_traits(index: int) -> String:
	var roster: Array = groups[index].member_ids if index >= 0 else alive_party().map(func(i): return str(heroes[i].character_id))
	var descriptions: Array = []
	for id in roster:
		if character(str(id)).alive: descriptions.append(class_description(str(id)))
	return "\n".join(descriptions)

func complete_sale_equipment(data: Dictionary) -> void:
	if not data.has("item"): return # Old interrupted sales had already transferred the item.
	var id: String = str(data.character_id)
	var person: Dictionary = character(id)
	if person.is_empty(): return
	var item: Dictionary = data.item
	Equipment.normalize(item,RECIPES)
	item.owner_id = id
	item.owner = -2 # Non-player property, never stock.
	if str(item.type_id) not in Equipment.CLASSES[str(person.class_id)].types:
		person.personal_inventory.append(item)
		return
	person.personal_inventory.append(item)
	var slot: String = str(item.slot)
	person.equipment[slot] = int(item.id)

func own_expedition() -> Dictionary:
	for expedition in expeditions:
		if int(expedition.group) == -1: return expedition
	return {}

func expedition_by_id(id: int) -> Dictionary:
	for expedition in expeditions:
		if int(expedition.id) == id: return expedition
	return {}

func capacity_used(expedition: Dictionary) -> int:
	var total: int = 0
	for key in ["food", "water", "medicine", "iron", "wood", "salts"]: total += int(expedition.get(key, 0))
	return total

func expedition_power(expedition: Dictionary) -> int:
	var power: int = 0
	for id in expedition_roster(expedition): power += character_power(str(id))
	power += class_count(expedition,"guard") * 2
	return maxi(1, power - int(expedition.hunger) * 3 - int(expedition.thirst) * 4)

func control_level(expedition: Dictionary) -> int:
	if expedition.has("order"): return 3 if expedition.order.mode == "manual" else 1
	return 3 if int(expedition.group) == -1 else mini(3, int(int(groups[int(expedition.group)].trust) / 2))

func departure_reason(zone_index: int, group_index: int = -1, rations: int = 8, drinks: int = 8, meds: int = 1,
		purpose: String = "gather", road_id: String = "", roster_ids: Array = [], question: String = "",
		entry: String = "pier", retreat: String = Captains.DEFAULT_RETREAT) -> String:
	var reason := DepartureRules.reason(self, zone_index, group_index, rations, drinks, meds, purpose, road_id, roster_ids, question, entry)
	if reason.is_empty() and purpose in [Recon.SCOUT, Recon.RESCUE]:
		return Captains.preview(self, group_index, retreat).blocked
	return reason

func depart(zone_index: int, group_index: int = -1, rations: int = 8, drinks: int = 8, meds: int = 1,
		purpose: String = "gather", road_id: String = "", roster_ids: Array = [], question: String = "",
		entry: String = "pier", retreat: String = Captains.DEFAULT_RETREAT) -> String:
	var reason := departure_reason(zone_index, group_index, rations, drinks, meds, purpose, road_id, roster_ids, question, entry, retreat)
	if reason != "": return reason
	var command := {}
	if purpose in [Recon.SCOUT, Recon.RESCUE]:
		command = Captains.order(self, group_index, purpose, road_id, rations, drinks, retreat, null, meds)
		if command.is_empty(): return "Не удалось подтвердить приказ. Проверьте состав и припасы."
	gold -= DepartureRules.fee(self, group_index)
	food -= rations
	water -= drinks
	medicine -= meds
	var expedition: Dictionary = {"id": next_expedition, "group": group_index, "zone": zone_index, "purpose": purpose, "food": rations, "water": drinks, "medicine": meds, "iron": 0, "wood": 0, "salts": 0, "gold": 0, "capacity": 32, "elapsed": 0, "hunger": 0, "thirst": 0, "step": 0, "next_event": 3, "returning": false, "return_left": 0, "event": {}, "success": false, "finished": false}
	expedition.roster_ids = DepartureRules.roster(self, group_index, roster_ids, purpose)
	if not command.is_empty(): expedition.order = command
	expedition.merge(Recon.orders(self, purpose, question, entry))
	if purpose == Recon.RESCUE:
		crossing.contract.stage = "away"
		crossing.contract.mission = {"id":expedition.id,"roster":expedition.roster_ids.duplicate()}
	if road_id != "":
		expedition.road_id = road_id
		expedition.region_id = Region.REGION_ID
		expedition.next_event = Region.road(road_id).interval
	expeditions.append(expedition)
	if purpose == "delivery":
		story.step = "voyage"
		story.trip = expedition.id
		expedition.next_event = 6
	Journeys.departed(self,expedition)
	if visitor.get("character_id","") in expedition.roster_ids: refresh_customer()
	next_expedition += 1
	record("%s отправляется: %s. Припасы и добыча делят 32 места." % [expedition_name(expedition), "Тилис" if purpose == "delivery" else ZONES[zone_index].name])
	var result := begin_work("wait", 1)
	if expedition.finished or has_event(): return result
	return "%s в пути. %s." % [expedition_name(expedition),trip_status(expedition)]

func trip_hours(expedition: Dictionary) -> int:
	if not expedition.event.is_empty(): return 0
	return int(expedition.return_left) if expedition.returning else int(expedition.next_event)

func trip_status(expedition: Dictionary) -> String:
	if not expedition.event.is_empty(): return "Требуется решение: %s" % expedition.event.title
	if expedition.purpose == Recon.SCOUT: return "До возвращения разведки %d ч." % Recon.hours_left(expedition)
	if expedition.returning: return "До возвращения %d ч." % trip_hours(expedition)
	return "До встречи %d ч." % trip_hours(expedition)

func next_expedition_report() -> Dictionary:
	var nearest := {}
	for expedition in expeditions:
		if nearest.is_empty() or trip_hours(expedition) < trip_hours(nearest): nearest = expedition
	return nearest

func expedition_name(expedition: Dictionary) -> String:
	var party := "Свой отряд" if int(expedition.group) == -1 else str(groups[int(expedition.group)].name)
	if expedition.get("purpose") == Recon.SCOUT: return party + " · Разведка"
	if expedition.get("purpose") == Recon.RESCUE: return party + " · Спасение"
	return party

func wait_hours(duration: int) -> String:
	if not can_act(): return blocked_reason()
	if duration < 1 or duration > 24: return "Отдых: от 1 до 24 часов."
	return begin_work("wait", duration)

func advance_hour() -> void:
	if not battle.is_empty(): return
	hours += 1
	Apprentice.tick(self)
	repair_orders()
	if not orders.is_empty() and hours > int(orders[0].due):
		reputation = maxi(0, reputation - 2)
		Returns.missed(self,orders[0])
		record("%s · заказ просрочен. Известность −2, отношения −1." % orders[0].name)
		new_orders()
	for expedition in expeditions.duplicate():
		reporting_party = expedition_name(expedition)
		tick_expedition(expedition)
		reporting_party = ""
	expeditions = expeditions.filter(func(value): return not value.finished)
	if phase == 2: update_front()
	Supply.tick(self)

func tick_expedition(expedition: Dictionary) -> void:
	if not expedition.event.is_empty() or expedition.finished: return
	expedition.elapsed = int(expedition.elapsed) + 1
	if int(expedition.elapsed) % Region.SUPPLY_INTERVAL == 0:
		for pair in [["food", "hunger"], ["water", "thirst"]]:
			if int(expedition[pair[0]]) > 0:
				expedition[pair[0]] = int(expedition[pair[0]]) - 1
				expedition[pair[1]] = 0
			else:
				expedition[pair[1]] = int(expedition[pair[1]]) + 1
		if int(expedition.hunger) > 0 or int(expedition.thirst) > 0:
			record("%s: закончились припасы. Голод %d, жажда %d. Сила снижена; третья проверка без припасов смертельна." % [expedition_name(expedition), expedition.hunger, expedition.thirst])
		if int(expedition.hunger) >= 3 or int(expedition.thirst) >= 3:
			kill_member(expedition, "голода или жажды")
			if expedition.finished:
				if expedition.purpose == Recon.RESCUE: settle_rescue(expedition)
				return
	if expedition.returning:
		expedition.return_left = int(expedition.return_left) - 1
		if int(expedition.return_left) <= 0: return_to_city(expedition)
		return
	if phase >= 2 and zones[int(expedition.zone)].control == "lost":
		record("%s: зона окончательно потеряна, отряд пробивается домой." % expedition_name(expedition))
		start_return(expedition)
		return
	expedition.next_event = int(expedition.next_event) - 1
	if int(expedition.next_event) <= 0: generate_event(expedition)

func random_index(count: int) -> int:
	rng_seed = (rng_seed * 48271) % 2147483647
	return rng_seed % count

func generate_event(expedition: Dictionary) -> void:
	if expedition.purpose == "delivery":
		expedition.event = Story.FLOOD.duplicate()
		record("Паводок на пути из Тилиса. Освин ждёт приказа.")
		return
	if expedition.purpose in [Recon.SCOUT, Recon.RESCUE]:
		match Recon.arrive(self, expedition):
			"return": start_return(expedition)
			"battle":
				if expedition.order.mode == "auto": run_crossing_auto(expedition)
				else: record("Люди у переправы. Отряд ждёт приказа.")
		return
	var zone: Dictionary = ZONES[int(expedition.zone)]
	var last: bool = int(expedition.step) >= int(zone.events) - 1
	var event: Dictionary
	if expedition.has("road_id"):
		event = Region.event(expedition,int(zone.power))
		if event.place_id not in known_places: known_places.append(event.place_id)
	elif last:
		var enemy: int = int(zone.power) + (4 if expedition.purpose in ["defend", "reclaim"] else 0)
		event = {"kind": "battle", "title": "Засада культистов", "body": "Впереди вооружённые последователи древнего бога. Поражение может стоить герою жизни и снаряжения.", "enemy": enemy}
		if expedition.purpose == "personal":
			event.title = "Пленный гонец"
			event.body = "Люди в масках держат гонца мэра в придорожном дворе. Это личное поручение: вы решаете судьбу пленника."
	elif int(expedition.step) == 1:
		event = {"kind": "well", "title": "Станция караванщиков", "body": "Здесь можно пополнить еду и воду. Четыре порции каждого вида стоят 10 золота и занимают 8 мест."}
	else:
		var roll: int = random_index(3)
		if roll == 0:
			event = {"kind": "cart", "title": "Брошенная повозка", "body": "На обочине остались материалы. Забрать 3 железа и 2 дерева или помочь хозяину за 1 еду: +15 золота и доверие жителей."}
		elif roll == 1:
			event = {"kind": "well", "title": "Колодец у тракта", "body": "Смотритель предлагает 4 еды и 4 воды за 10 золота. Пополнение возможно только здесь, у точки интереса."}
		else:
			event = {"kind": "spirit", "title": "Шёпот у старого дерева", "body": "Редкий лесной дух указывает на свёрток с лекарствами. Принести дар: 1 еда за 2 лекарства, или пройти мимо."}
	expedition.encounter_seq = int(expedition.get("encounter_seq",int(expedition.step) - 1)) + 1
	event.encounter_id = "trip/%d/%d" % [expedition.id,expedition.encounter_seq]
	Journeys.prepare_event(self,expedition,event)
	expedition.event = event
	var required_control: int = 3 if event.kind == "battle" else 2
	if control_level(expedition) < required_control:
		var choice: String = "pass"
		if event.kind == "battle":
			choice = "careful" if expedition_power(expedition) >= int(ceil(float(event.enemy) * 0.8)) else "return"
		elif event.kind == "cart": choice = "salvage"
		elif event.kind == "well" and (int(expedition.food) < 3 or int(expedition.water) < 3) and gold >= 10 and capacity_used(expedition) <= 24: choice = "refill"
		expedition.last_auto_event = str(event.title)
		record("%s принимает решение самостоятельно: %s." % [expedition_name(expedition), event.title])
		resolve_event(int(expedition.id), choice, true)
		var decisions := {"pass":"прошли мимо", "salvage":"забрали материалы", "refill":"пополнили запасы", "careful":"провели осторожный бой", "return":"развернулись домой"}
		record("«%s»: %s." % [event.title,decisions[choice]])
	else:
		record("Донесение от %s: %s. Время остановлено." % [expedition_name(expedition), event.title])

func add_cargo(expedition: Dictionary, resource: String, amount: int) -> int:
	var taken: int = mini(amount, int(expedition.capacity) - capacity_used(expedition))
	expedition[resource] = int(expedition.get(resource, 0)) + taken
	if taken < amount: record("%s: не поместилось %d ед. груза. Освободите место перед следующей находкой." % [expedition_name(expedition), amount - taken])
	return taken

func resolve_event(id: int, choice: String, autonomous: bool = false) -> String:
	var expedition: Dictionary = expedition_by_id(id)
	if expedition.is_empty() or expedition.event.is_empty(): return "Событие уже завершено."
	var event: Dictionary = expedition.event
	if expedition.purpose == "delivery": return Story.resolve_flood(self,expedition,choice)
	var level_required: int = 3 if event.kind == "battle" else 2
	if not autonomous and control_level(expedition) < level_required: return "Группа пока принимает такие решения сама."
	if not battle.is_empty(): return "Сначала завершите бой."
	if expedition.purpose == Recon.RESCUE and (autonomous or choice not in ["tactical","return"]):
		return "Выберите выход к парому или возвращение."
	if choice == "tactical" and event.kind == "battle" and not autonomous: return begin_battle(expedition)
	if choice == "return":
		expedition.event = {}
		start_return(expedition)
		return record("%s прекращает поход и возвращается с текущим грузом." % expedition_name(expedition))
	match str(event.kind):
		"battle":
			if choice not in ["careful", "attack", "avoid"]: return "Выберите тактику или отступление."
			if choice == "avoid":
				expedition.event = {}
				start_return(expedition)
				return record("Бой обойдён. Задание не выполнено; отряд идёт домой.")
			var enemy: int = int(event.enemy)
			if choice == "careful": enemy = int(ceil(enemy * 0.8))
			var power: int = expedition_power(expedition)
			if not autonomous and int(expedition.group) >= 0 and (power < enemy or int(expedition.hunger) > 0 or int(expedition.thirst) > 0):
				return record("%s отказывается от опасного приказа. Доверие не отменяет самостоятельность: выберите обход или возвращение." % expedition_name(expedition))
			record("Автобой: %s, сила %d против %d — %s." % [expedition_name(expedition), power, enemy, "победа" if power >= enemy else "поражение"])
			if power >= enemy:
				expedition.success = true
				var zone: Dictionary = ZONES[int(expedition.zone)]
				var factor: float = 0.65 if choice == "careful" else 1.0
				expedition.gold = int(expedition.gold) + int(int(zone.gold) * factor)
				add_cargo(expedition, "iron", int(zone.iron))
				add_cargo(expedition, "wood", int(zone.wood))
				if int(expedition.zone) == 2: add_cargo(expedition, "salts", 2)
				award_weapons(expedition)
			else:
				if int(expedition.medicine) > 0:
					expedition.medicine = int(expedition.medicine) - 1
					record("Лекарство спасло раненого. Отряд теряет половину добытого золота и отступает.")
				else: kill_member(expedition, "укуса паука" if expedition.get("search") == "mine" else "боя с налётчиками")
				expedition.gold = int(int(expedition.gold) / 2)
		"cart":
			if choice == "salvage":
				var loot: Dictionary = event.get("loot",{"iron":3,"wood":2})
				for resource in loot: add_cargo(expedition,resource,int(loot[resource]))
				add_cargo(expedition,"wood",class_count(expedition,"scout"))
				if class_count(expedition,"scout") > 0: record("Следопыт нашёл дополнительное дерево в повозке.")
			elif choice == "help":
				if int(expedition.food) < 1: return "Для помощи нужна 1 еда."
				expedition.food = int(expedition.food) - 1
				expedition.gold = int(expedition.gold) + 15
				residents += 1
			elif choice != "pass": return "Выберите действие."
		"well":
			if choice == "refill":
				if gold < 10 or capacity_used(expedition) > 24: return "Нужно 10 золота и 8 свободных мест. Можно выбросить часть груза."
				gold -= 10
				add_cargo(expedition, "food", 4)
				add_cargo(expedition, "water", 4)
				expedition.hunger = 0
				expedition.thirst = 0
			elif choice != "pass": return "Выберите действие."
		"spirit":
			if choice == "gift":
				if int(expedition.food) < 1 or capacity_used(expedition) > 31: return "Нужна 1 еда и место для дара."
				expedition.food = int(expedition.food) - 1
				add_cargo(expedition, "medicine", 2 + class_count(expedition,"healer"))
				if class_count(expedition,"healer") > 0: record("Лекарь распознал дополнительные целебные травы.")
			elif choice != "pass": return "Выберите действие."
	if expedition.finished:
		expeditions.erase(expedition)
		return record("Поход завершился гибелью группы. Груз потерян.")
	expedition.event = {}
	expedition.step = int(expedition.step) + 1
	expedition.next_event = Region.road(expedition.road_id).interval if expedition.has("road_id") else 3
	if event.kind == "battle": start_return(expedition)
	return record("%s: событие «%s» завершено. Можно изменить цель и груз перед продолжением." % [expedition_name(expedition), event.title])

func run_crossing_auto(trip: Dictionary) -> void:
	var board := battle_board(trip)
	var result := CrossingAuto.resolve(board,trip)
	var report := CrossingAuto.report(board,trip)
	if result.is_empty() or not apply_battle_result(trip,board):
		start_return(trip)
		record("Капитан не смог начать переправу. Отряд возвращается в город.")
		return
	record("Автобой. " + report + " " + Contract.fates_text(trip.rescue_result))

func begin_battle(trip: Dictionary) -> String:
	if not battle.is_empty() or control_level(trip) < 3 or trip.event.get("kind") != "battle": return "Бой недоступен."
	if not is_same(expedition_by_id(int(trip.id)), trip): return "Поход уже завершён."
	if trip.purpose != Recon.RESCUE and int(trip.group) >= 0 and (expedition_power(trip) < int(trip.event.enemy) or int(trip.hunger) + int(trip.thirst) > 0): return "Группа отказалась от опасного приказа."
	battle = battle_board(trip)
	return "Бой начался." if not battle.is_empty() else "Бой недоступен."

func battle_board(trip: Dictionary) -> Dictionary:
	var members: Array = []
	for id in expedition_roster(trip):
		var person := character(id).duplicate(true)
		if person.alive:
			person.hp = int(person.get("hp",12))
			person.equipment_items = equipment_items(id).duplicate(true)
			members.append(person)
	var encounter: String = trip.event.get("encounter_id","trip/%d/%d" % [trip.id,trip.step])
	var snapshot := {"encounter_id":encounter,"control":"player","members":members,"enemy":trip.event.get("enemy",9)}
	if trip.purpose == Recon.RESCUE:
		if trip.event != Region.event(trip,0) or encounter in applied_results: return {}
		snapshot.merge({"purpose":trip.purpose,"entry":trip.entry,"intel":trip.intel})
	snapshot.search = trip.get("search","")
	var board := Tactical.start(snapshot)
	if not board.is_empty(): board.trip_id = trip.id
	return board

func finish_battle(result: Dictionary) -> String:
	if battle.is_empty() or result.is_empty() or result != Tactical.result(battle): return "Нет результата боя."
	if Tactical.is_last_ferry(battle): return Siege.finish(self,result)
	var trip := expedition_by_id(int(battle.trip_id))
	if trip.is_empty() or not apply_battle_result(trip, battle): return "Результат уже учтён или относится к другой встрече."
	battle = {}
	if trip.finished: expeditions.erase(trip)
	for hour in int(result.hours): advance_hour()
	if trip.purpose == Recon.RESCUE: return Contract.fates_text(trip.rescue_result)
	return record("Бой окончен. " + ("Отряд победил." if trip.success else "Отряд отступил или погиб."))

func apply_battle_result(trip: Dictionary, board: Dictionary) -> bool:
	if not is_same(expedition_by_id(int(trip.id)),trip) or trip.returning or trip.finished: return false
	if trip.event.get("kind") != "battle" or board.get("trip_id") != trip.id: return false
	var result := Tactical.result(board)
	if result.is_empty() or result.result_id in applied_results: return false
	var encounter := "trip/%d/%d" % [trip.id, trip.get("encounter_seq",trip.step)]
	if result.result_id != encounter or trip.event.get("encounter_id",encounter) != encounter: return false
	if trip.purpose == Recon.RESCUE:
		if not Tactical.is_crossing(board) or crossing.contract.stage != "away" or trip.has("rescue_result"): return false
		if trip.event != Region.event(trip,0) or not Crossing.valid_result(result.rescue_result): return false
		if result.rescue_result.result_id != encounter or board.entry != trip.entry or board.intel != trip.intel: return false
		if result.health.keys() != trip.roster_ids: return false
		trip.rescue_result = result.rescue_result.duplicate(true)
		trip.rescue_result.losses = result.losses.duplicate()
	elif Tactical.is_crossing(board): return false
	applied_results.append(result.result_id)
	for id in result.health: character(id).hp = result.health[id]
	for id in result.losses: kill_member(trip,"ран в бою",id)
	for resource in result.costs: trip[resource] = maxi(0,int(trip[resource])-int(result.costs[resource]))
	for resource in result.rewards:
		if resource == "gold": trip.gold = int(trip.gold) + int(result.rewards.gold)
		else: add_cargo(trip,resource,int(result.rewards[resource]))
	trip.success = result.outcome == "victory"
	if trip.success: award_weapons(trip)
	if not trip.finished: start_return(trip)
	if trip.purpose == Recon.RESCUE:
		if trip.finished: settle_rescue(trip)
		# В ручном режиме этот час пройдёт сразу, в автобою — вместе со следующей работой.
		else: trip.return_left += int(result.hours)
	return true

func award_weapons(expedition: Dictionary) -> void:
	if int(expedition.group) != -1: return
	var zone: Dictionary = ZONES[int(expedition.zone)]
	var roster := expedition_roster(expedition)
	for index in alive_party():
		if heroes[index].character_id not in roster: continue
		var item: Dictionary = item_by_id(int(heroes[index].item))
		if item.is_empty(): continue
		item.kills = int(item.kills) + 1
		if int(item.trait_bonus) < int(zone.bonus):
			item.power = int(item.power) + int(zone.bonus) - int(item.trait_bonus)
			item.trait_bonus = int(zone.bonus)
			item.trait = zone.trait
			item.price = int(item.price) + 15

func kill_member(expedition: Dictionary, cause: String, victim: String = "") -> void:
	var living: Array = expedition_roster(expedition).filter(func(id): return character(str(id)).alive)
	if not living.is_empty():
		var id: String = victim if victim in living else str(living.back())
		character(id).alive = false
		if expedition.has("rescue_result"):
			var losses: Array = expedition.rescue_result.get_or_add("losses",[])
			if id not in losses: losses.append(id)
		for item in equipment_items(id): items.erase(item)
		character(id).equipment = {"weapon":-1,"offhand":-1}
		character(id).personal_inventory = []
		var index: int = hero_index(id)
		if index >= 0:
			heroes[index].alive = false
			heroes[index].item = -1
		else:
			var group: Dictionary = groups[int(expedition.group)]
			group.members = maxi(0,int(group.members)-1)
		record("%s — гибель от %s. Снаряжение утрачено." % [character(id).name,cause])
	expedition.finished = living.size() <= 1
	if expedition.finished: Journeys.returned(self,expedition)
	sync_character_lives()
	repair_orders()

func start_return(expedition: Dictionary) -> void:
	if expedition.returning: return
	expedition.returning = true
	expedition.event = {}
	if expedition.purpose in [Recon.SCOUT, Recon.RESCUE]:
		expedition.return_left = Recon.return_hours(expedition)
		return
	expedition.return_left = Region.road(expedition.road_id).return_hours if expedition.has("road_id") else maxi(2, int(ZONES[int(expedition.zone)].hours) / 2)

func settle_rescue(expedition: Dictionary) -> void:
	if expedition.purpose != Recon.RESCUE: return
	if not is_same(expedition_by_id(int(expedition.id)), expedition) or crossing.contract.stage != "away": return
	if not expedition.finished and (not expedition.returning or expedition.return_left > 0): return
	if not expedition.has("rescue_result"):
		crossing.contract.stage = "ready"
		crossing.contract.mission = {}
		record("Отряд не добрался до парома. Перевозчица всё ещё ждёт помощи.")
		return
	Contract.apply_return(self,Contract.delivery(expedition))

func return_to_city(expedition: Dictionary) -> void:
	if expedition.finished: return
	if expedition.purpose in [Recon.SCOUT,Recon.RESCUE]:
		if not is_same(expedition_by_id(int(expedition.id)), expedition) or not expedition.returning or expedition.return_left > 0: return
		if expedition.purpose == Recon.RESCUE and expedition.has("rescue_result"):
			if not Contract.return_reason(self,expedition.rescue_result).is_empty(): return
	for key in ["food", "water", "medicine", "iron", "wood", "salts", "gold"]:
		set(key, int(get(key)) + int(expedition[key]))
	if expedition.purpose == Recon.SCOUT:
		var report := Recon.report(self, expedition)
		var reward := Captains.reward(self, expedition)
		record(report if reward.is_empty() else report + " " + reward)
		expedition.finished = true
		return
	if expedition.purpose == Recon.RESCUE:
		settle_rescue(expedition)
		expedition.finished = true
		return
	if expedition.success:
		completed += 1
		residents += 2
		reputation += 1
		if int(expedition.group) >= 0:
			var group: Dictionary = groups[int(expedition.group)]
			group.trust = mini(6, int(group.trust) + 1)
		if expedition.purpose == "personal":
			personal_done = true
			mayor_safe = true
			record("Гонец спасён. Личное поручение мэра выполнено; он готов рассказать о вторжении.")
		if expedition.purpose in ["defend", "reclaim"] and phase == 2:
			var zone: Dictionary = zones[int(expedition.zone)]
			if zone.control != "lost":
				zone.delay = mini(36, int(zone.delay) + 12)
				zone.fall_at = maxi(int(zone.fall_at), hours - war_start + 12 - int(zone.delay))
				zone.control = "friendly"
				defense += 2
				record("Операция успешна. Контроль над зоной восстановлен, задержка фронта +12 ч.")
		record("%s вернулся: +%d золота, %d железа, %d дерева, %d солей. Уцелевшие припасы возвращены на склад." % [expedition_name(expedition), expedition.gold, expedition.iron, expedition.wood, expedition.salts])
	else: record("%s вернулся без выполнения задания. Груз и уцелевшие припасы возвращены." % expedition_name(expedition))
	expedition.finished = true
	if expedition.purpose == "delivery": Story.returned(self,expedition)
	Journeys.returned(self,expedition)

func return_early(id: int) -> String:
	var expedition: Dictionary = expedition_by_id(id)
	if not battle.is_empty(): return "Сначала завершите бой."
	if expedition.is_empty() or expedition.returning: return "Отряд уже возвращается или недоступен."
	if expedition.purpose == "delivery": return "Освин везёт щиты в Тилис."
	if control_level(expedition) < 1: return "Для изменения маршрута нужно доверие 2."
	start_return(expedition)
	return record("%s отозван. Путь домой займёт %d ч.; на обратный путь тоже нужны припасы." % [expedition_name(expedition), expedition.return_left])

func retarget(id: int, target: int) -> String:
	var expedition: Dictionary = expedition_by_id(id)
	if expedition.is_empty() or expedition.returning or not expedition.event.is_empty(): return "Менять цель можно между событиями, до возвращения."
	if control_level(expedition) < 1: return "Для изменения маршрута нужно доверие 2."
	if target < 0 or target >= zones.size() or zones[target].control != "friendly": return "Зона недоступна."
	if expedition.purpose != "gather" or Journeys.assigned(self,expedition): return "Для смены цели сначала завершите специальное поручение."
	if target == int(expedition.zone): return "Отряд уже идёт в эту зону."
	expedition.erase("road_id")
	expedition.erase("region_id")
	expedition.zone = target
	expedition.step = 0
	expedition.next_event = 3
	return record("Новая цель: %s. Пройденные события сброшены; припасы продолжают расходоваться." % ZONES[target].name)

func discard(id: int, resource: String, amount: int = 1) -> String:
	var expedition: Dictionary = expedition_by_id(id)
	if expedition.is_empty() or resource not in ["food", "water", "medicine", "iron", "wood", "salts"] or amount < 1: return "Груз недоступен."
	if expedition.purpose == "delivery": return "Припасы нужны на обратном пути."
	if control_level(expedition) < 1: return "Для управления грузом нужно доверие 2."
	var dropped: int = mini(amount, int(expedition[resource]))
	expedition[resource] = int(expedition[resource]) - dropped
	return record("%s: выброшено %d ед. груза. Освобождено место." % [expedition_name(expedition), dropped])

func treat(id: int) -> String:
	var item: Dictionary = item_by_id(id)
	if phase == 4 or item.is_empty() or int(item.owner) != -1 or str(item.get("owner_id","")) != "" or salts < 1 or item.get("treated", false): return "Нужны свободное оружие и 1 соль перевала; обработка однократная."
	if not can_act(): return blocked_reason()
	salts -= 1
	item.treated = true
	item.power = int(item.power) + 2
	item.price = int(item.price) + 20
	record("Оружие обработано солями Красного источника. Сила +2, стоимость +20.")
	return begin_work("wait", 2)

func war_reason() -> String:
	if not can_act(): return blocked_reason()
	if story.step != "legacy" and (story.step != "journeys" or not Journeys.complete(self)): return "Завершите дела у навеса · " + str(story_marker().get("label",""))
	if phase != 1 or reputation < 12 or completed < 2 or not personal_done: return "Нужны репутация 12, два успешных похода и спасённый гонец."
	return ""

func start_war() -> String:
	var reason := war_reason()
	if not reason.is_empty(): return reason
	return begin_work("war", 2)

func update_front() -> void:
	var age: int = hours - war_start
	var all_lost: bool = true
	for index in zones.size():
		var zone: Dictionary = zones[index]
		var final_hour: int = int(ZONES[index].fall) + 54
		if age >= final_hour and zone.control != "lost":
			zone.control = "lost"
			record("%s окончательно потерян. Добыча и возвращение контроля больше невозможны." % ZONES[index].name)
		elif age >= int(zone.fall_at) + int(zone.delay) and zone.control == "friendly":
			zone.control = "occupied"
			record("%s занят врагом. Можно провести контратаку до окончательной потери через %d ч." % [ZONES[index].name, maxi(0, final_hour - age)])
		if zone.control != "lost": all_lost = false
		if zone.control != "friendly":
			for expedition in expeditions:
				if int(expedition.zone) != index or expedition.returning: continue
				if zone.control == "lost" or expedition.purpose in ["gather", "personal"]:
					start_return(expedition)
					record("%s: доступ к зоне закрыт наступлением. Поход прекращён; отряд возвращается с текущим грузом." % expedition_name(expedition))
	if all_lost or age >= 144:
		phase = 3
		Supply.siege(self)
		for expedition in expeditions: start_return(expedition)
		record("Осада города. Дальние походы прекращены, отряды отозваны. Мэр просит помочь страже и подготовить эвакуацию.")

func supply_zone(index: int) -> String:
	var reason := Supply.zone_reason(self,index)
	if reason != "": return reason
	iron -= 3
	food -= 4
	return begin_work("supply", 4, {"zone": index})

func town_quest(id: String) -> String:
	return Supply.town_quest(self,id)

func siege_action(choice: String) -> String:
	var reason := Siege.defense_reason(self,choice)
	if reason != "": return reason
	if choice == "supply":
		iron -= 4
		food -= 4
	return begin_work("siege", 4, {"choice": choice})

func resolve_siege(choice: String) -> void:
	var enemy := Siege.enemy_power(siege_round)
	match choice:
		"fight":
			var strength: int = party_power() + defense * 2
			if strength >= enemy:
				defense += 2
				evacuation += 8
				if siege_round == 1: mayor_safe = true
				record("Стража удержала рубеж: сила %d против %d. Выиграно время для 8 жителей." % [strength, enemy])
			else:
				var battle: Dictionary = {"group": -1, "finished": false}
				kill_member(battle, "обороны города")
				if siege_round == 1: mayor_safe = false
				record("Рубеж прорван. Отступаем к следующей линии.")
		"supply":
			defense += 2
			evacuation += 5
			record("Стража получила припасы. Ещё 5 жителей покинули опасный квартал.")
		"evacuate":
			evacuation += 12
			if siege_round == 1: mayor_safe = true
			record("Отряд помогает жителям уйти. Спасено 12 человек; рубеж оставлен врагу.")
	siege_round += 1
	if siege_round == 3: record("Последние ворота не удержать. Выберите путь исхода: город падёт, но судьба людей ещё в ваших руках.")

func escape(chosen_route: String) -> String:
	if not can_act(): return blocked_reason()
	if not Siege.ready(self) or chosen_route not in Siege.ROUTES: return "Сначала завершите три этапа обороны."
	return Siege.escape(self,chosen_route,Siege.crew(self) if chosen_route == "river" else [])

func export_data() -> Dictionary:
	var data: Dictionary = {"version":SAVE_VERSION,"production":production,"known_places":known_places,"battle":battle,"applied_results":applied_results,"crossing":crossing}
	data.story = story
	data.crates = crates
	data.supply = supply
	data.materials = materials
	data.trip_reports = trip_reports
	data.unread_reports = unread_reports
	data.spatial_state = spatial_state
	for key in SAVE_KEYS + SOCIAL_KEYS + WORKSHOP_KEYS: data[key] = get(key)
	return data.duplicate(true)

func upgrade_equipment_data(version: int) -> void:
	if version < 5:
		for group in groups:
			for i in group.member_ids.size(): character(str(group.member_ids[i])).alive = i < int(group.members)
	for id in characters:
		var person: Dictionary = characters[id]
		if not person.has("class_id"): person.class_id = Equipment.CLASS_IDS[id]
		if version < 5 or not person.has("equipment"): person.equipment = {"weapon":-1,"offhand":-1}
		if not person.has("personal_inventory"): person.personal_inventory = []
	for item in items:
		Equipment.normalize(item,RECIPES)
		if version < 5:
			item.owner_id = ""
			var index: int = int(item.owner)
			if index >= 0 and index < heroes.size():
				item.owner_id = str(heroes[index].character_id)
				character(str(item.owner_id)).equipment[str(item.slot)] = int(item.id)
	# Some v2 saves only recorded the hero's item, rather than a consistent owner.
	if version < 5:
		for i in heroes.size():
			var item: Dictionary = item_by_id(int(heroes[i].item))
			if not item.is_empty() and heroes[i].alive:
				item.owner_id = str(heroes[i].character_id)
				item.owner = i
				character(str(item.owner_id)).equipment[str(item.slot)] = int(item.id)
	for hero in heroes:
		if hero.hired or version < 5: sync_legacy_equipment(str(hero.character_id))
	sync_character_lives()
	if version < 5: initialize_group_equipment()
	for expedition in expeditions:
		if version < 5 or not expedition.has("roster_ids"):
			expedition.roster_ids = expedition_roster(expedition).filter(func(id): return character(str(id)).alive).duplicate()
	if work.get("kind", "") == "sell" and work.data.has("item"):
		Equipment.normalize(work.data.item,RECIPES)

func valid_crossing_report(data: Dictionary, report: Dictionary, roster: Array) -> bool:
	if not Crossing.valid_result(report) or report.result_id not in data.applied_results: return false
	if int(report.result_id.get_slice("/",1)) >= int(data.next_expedition): return false
	for id in report.get("losses",[]):
		if id not in roster or data.characters[id].alive: return false
	for event in report.get("shield_events",[]):
		if event.id not in roster: return false
		if event.kind == "cover" and event.target_id not in roster and event.target_id not in Crossing.TRAVELLERS: return false
	return true

func valid_slice_save(data: Dictionary) -> bool:
	if not Apprentice.valid_assignment(data): return false
	for place in data.known_places:
		if not Region.PLACES.has(place): return false
	var seen: Dictionary = {}
	for result_id in data.applied_results:
		if not result_id is String or seen.has(result_id): return false
		seen[result_id] = true
	var ids: Array = []
	var crossing_trips := {}
	var active_trip: Dictionary = {}
	for trip in data.expeditions:
		if trip.id in ids or int(trip.id) >= int(data.next_expedition): return false
		ids.append(trip.id)
		if trip.has("road_id") and (trip.road_id not in Region.ROAD_IDS or trip.get("region_id") != Region.REGION_ID or int(trip.zone) != 0): return false
		if trip.purpose in [Recon.SCOUT, Recon.RESCUE]:
			if int(data.version) < 7 or crossing_trips.has(trip.purpose): return false
			if not trip.has("road_id") or trip.roster_ids.is_empty() or trip.finished: return false
			if not Tactical.integral(trip.step) or trip.step < 0 or trip.step > 2: return false
			if not trip.event is Dictionary or not trip.returning is bool or not trip.success is bool: return false
			for key in ["return_left","elapsed","next_event","food","water","medicine","hunger","thirst"]:
				if not Tactical.integral(trip[key]) or trip[key] < 0: return false
			if trip.returning != (trip.return_left > 0) or trip.has("encounter_seq"): return false
			if not Recon.valid_journey(trip): return false
			if trip.step >= 1 and Region.road(trip.road_id).via not in data.known_places: return false
			if trip.next_event == 0 and "crossing" not in data.known_places: return false
			if not trip.returning:
				for id in trip.roster_ids:
					if not data.characters[id].alive: return false
			if trip.purpose == Recon.SCOUT:
				if trip.has("rescue_result") or not trip.event.is_empty() or trip.get("question") not in Recon.questions(trip.road_id): return false
				if data.crossing.contract.stage not in ["ready","away","returned"]: return false
			else:
				if data.crossing.contract.mission != {"id":trip.id,"roster":trip.roster_ids}: return false
				if not Crossing.valid_intel(trip.get("intel")) or trip.get("entry") not in Recon.entries(trip.intel): return false
				if trip.intel.landing and not data.crossing.intel.landing: return false
				if trip.intel.patrol and not data.crossing.intel.patrol: return false
				if trip.step > 1: return false
				if not trip.event.is_empty():
					if trip.returning or trip.step != 1 or trip.order.mode != "manual" or trip.event != Region.event(trip,0): return false
				var expected := "trip/%d/1" % int(trip.id)
				if trip.has("rescue_result") != seen.has(expected): return false
				if trip.has("rescue_result"):
					if not trip.returning or trip.step != 1 or not trip.rescue_result is Dictionary: return false
					if not valid_crossing_report(data,trip.rescue_result,trip.roster_ids): return false
					for id in trip.roster_ids:
						if not data.characters[id].alive and id not in trip.rescue_result.get("losses",[]): return false
					if trip.rescue_result.result_id != expected or trip.success != (Crossing.outcome(trip.rescue_result.rescued) == "full"): return false
				elif trip.success: return false
			crossing_trips[trip.purpose] = true
		if int(trip.id) == int(data.battle.get("trip_id",-1)): active_trip = trip
	if int(data.version) >= 7 and (data.crossing.contract.stage == "away") != crossing_trips.has(Recon.RESCUE): return false
	if data.battle.is_empty(): return true
	if Tactical.is_last_ferry(data.battle): return Siege.valid_battle(data)
	if active_trip.is_empty() or active_trip.event.get("kind") != "battle": return false
	var encounter := "trip/%d/%d" % [active_trip.id,active_trip.get("encounter_seq",active_trip.step)]
	if seen.has(encounter) or active_trip.event.get("encounter_id",encounter) != encounter: return false
	if active_trip.purpose == Recon.RESCUE:
		if active_trip.order.mode != "manual": return false
	elif int(active_trip.group) >= 0 and int(data.groups[int(active_trip.group)].trust) < 6: return false
	return Tactical.valid(data.battle,active_trip,data.characters,data.items)

func _restore_customers(data: Dictionary) -> bool:
	# JSON sorts dictionary keys and reads recipe numbers as floats. The visitor cursor uses catalog order.
	var ordered := {}
	if data.characters.size() != Characters.PEOPLE.size(): return false
	for definition in Characters.PEOPLE:
		var id: String = definition[0]
		var person = data.characters.get(id)
		if not person is Dictionary or person.get("id") != id: return false
		if not person.has_all(["name","visual","occupations","needs","wealth","preference","relationship","visits","alive"]): return false
		if not person.alive is bool or not person.needs is Array or person.needs.is_empty(): return false
		if not Tactical.integral(person.visits) or person.visits < 0: return false
		var needs := []
		for kind in person.needs:
			if not Tactical.integral(kind) or kind < 0 or kind >= RECIPES.size(): return false
			if int(kind) not in needs: needs.append(int(kind))
		person.needs = needs
		ordered[id] = person
	data.characters = ordered
	return true

func _valid_orders(data: Dictionary) -> bool:
	for order in data.orders:
		if not order is Dictionary or not order.has_all(["name","kind","reward","due"]): return false
		if not Tactical.integral(order.kind) or order.kind < 0 or order.kind >= RECIPES.size(): return false
		if not Tactical.integral(order.reward) or not Tactical.integral(order.due): return false
		if data.version >= 3 and not data.characters.has(order.get("character_id")): return false
	return true

func _valid_work(data: Dictionary) -> bool:
	var job: Dictionary = data.work
	if job.is_empty(): return true
	if not job.get("data") is Dictionary or not Tactical.integral(job.get("remaining")) or not Tactical.integral(job.get("total")): return false
	if job.total < 1 or job.remaining < 0 or job.remaining > job.total: return false
	var details: Dictionary = job.data
	match job.get("kind"):
		"repair": return data.version >= 8
		"craft":
			if not Tactical.integral(details.get("kind")) or details.kind < 0 or details.kind >= RECIPES.size(): return false
			if not Tactical.integral(details.get("quality")) or details.quality < 0 or details.quality >= data.level: return false
			if not details.get("manual",false) is bool: return false
			if details.get("material","") != "" and not details.get("manual",false): return false
			return details.get("processing","standard") in Equipment.processing_options(int(details.kind))
		"sell":
			if not details.get("name") is String or not Tactical.integral(details.get("price")) or not Tactical.integral(details.get("rep")): return false
			return data.version < 3 or data.characters.has(details.get("character_id"))
		"buy": return GOODS.has(details.get("resource")) and Tactical.integral(details.get("amount")) and details.amount > 0
		"workstation":
			var id = details.get("id")
			if id == "armor": return data.version < 4 or not data.workstations.armor
			return data.version >= 11 and id in Workshop.FITTINGS and data.get("crates") is Array and id in data.crates and job.total == Workshop.FITTINGS[id].hours
		"recruit": return Tactical.integral(details.get("hero")) and details.hero >= 0 and details.hero < data.heroes.size()
		"supply": return Tactical.integral(details.get("zone")) and details.zone >= 0 and details.zone < data.zones.size()
		"quest": return details.get("id") is String and details.get("name") is String
		"siege": return details.get("choice") in ["fight","supply","evacuate"]
		"upgrade": return data.level < MAX_QUALITY
		"license","party","war","wait": return true
	return false

func _valid_inventory(data: Dictionary) -> bool:
	var version := int(data.version)
	if not Tactical.integral(data.next_id) or data.next_id < 1: return false
	var stock: Array = data.items
	if data.work.get("kind") == "sell":
		var sale: Dictionary = data.work.data
		if sale.has("item"):
			if not sale.item is Dictionary or sale.item.get("owner") != -1 or sale.item.get("owner_id","") != "": return false
			stock = stock.duplicate()
			stock.append(sale.item)
	var seen_items: Dictionary = {}
	for item in stock:
		if not item is Dictionary or not item.has_all(["id","kind","quality","power","price","owner","trait","trait_bonus","kills"]): return false
		if version < 8:
			item.erase("return_at")
			item.erase("repaired")
		elif item.has("return_at") or not item.get("repaired",false) is bool: return false
		if not Tactical.integral(item.id) or item.id <= 0 or item.id >= data.next_id or seen_items.has(int(item.id)): return false
		if not Tactical.integral(item.kind) or item.kind < 0 or item.kind >= RECIPES.size(): return false
		seen_items[int(item.id)] = item
		if item.has("type_id") and not Equipment.TYPES.has(str(item.type_id)): return false
	if version >= 5:
		var claimed: Dictionary = {}
		for id in data.characters:
			if not data.characters[id].get("personal_inventory",[]) is Array: return false
			for item in data.characters[id].get("personal_inventory",[]):
				if not item is Dictionary or not item.has_all(["id","kind","owner_id","slot","type_id","material_id","visual_variant","quality","power","price","trait","trait_bonus","kills","owner"]): return false
				if not Tactical.integral(item.id) or int(item.id) in [-1,0] or item.id >= data.next_id or seen_items.has(int(item.id)): return false
				if not Tactical.integral(item.kind) or item.kind < 0 or item.kind >= RECIPES.size(): return false
				if str(item.owner_id) != str(id) or int(item.owner) != -2: return false
				seen_items[int(item.id)] = item
		for item in seen_items.values():
			if not item.has_all(["type_id","material_id","visual_variant","owner_id","slot"]): return false
			if str(item.type_id) != str(RECIPES[int(item.kind)].id): return false
			if not Equipment.MATERIALS.has(str(item.material_id)) or not Equipment.VARIANTS.has(str(item.visual_variant)): return false
			if item.material_id in Materials.SPECIAL:
				if version < 8 or not item.get("processing") is String or not Materials.fits(item.kind,item.processing,item.material_id): return false
				if not data.get("materials") is Dictionary or not data.materials.get("learned") is Dictionary or not data.materials.learned.has(item.material_id): return false
			if version >= 7:
				if item.get("processing") not in Equipment.processing_options(int(item.kind)): return false
				if item.visual_variant != item.processing: return false
			if str(item.slot) != str(Equipment.TYPES[str(item.type_id)].slot): return false
		for id in data.characters:
			var person: Dictionary = data.characters[id]
			if not person.has_all(["class_id","equipment","personal_inventory"]) or not Equipment.CLASSES.has(str(person.class_id)): return false
			if not person.equipment is Dictionary or not person.equipment.has_all(Equipment.SLOTS): return false
			for slot in Equipment.SLOTS:
				if not Tactical.integral(person.equipment[slot]): return false
				var item_id: int = int(person.equipment[slot])
				if item_id == -1: continue
				if claimed.has(item_id) or not seen_items.has(item_id): return false
				claimed[item_id] = true
				var item: Dictionary = seen_items[item_id]
				if item.owner_id != id or item.slot != slot: return false
		for item in data.items:
			if not item.has_all(["type_id","material_id","visual_variant","owner_id","slot"]): return false
			if str(item.owner_id) != "" and not claimed.has(int(item.id)): return false
			if str(item.owner_id) == "" and int(item.owner) != -1: return false
			if version >= 7:
				if not Tactical.integral(item.owner) or not item.owner_id is String: return false
				var owner := Characters.HERO_IDS.find(item.owner_id)
				if item.owner != owner or (owner == -1 and item.owner_id != ""): return false
				if owner >= 0 and (not data.heroes[owner].hired or not data.heroes[owner].alive): return false
	return true

func import_data(data: Dictionary) -> bool:
	data = data.duplicate(true)
	if data.has("spatial_state") and not data.spatial_state is Dictionary: return false
	var view: Dictionary = data.get("spatial_state",{})
	if not view.get("poses",{}) is Dictionary: return false
	for place in view.get("poses",{}):
		var pose = view.poses[place]
		if not pose is Dictionary or not pose.get("position",[]) is Array or pose.get("position",[]).size() != 3: return false
		for coordinate in pose.position:
			if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)): return false
		for angle in [pose.get("yaw",0),pose.get("pitch",0)]:
			if not (angle is float or angle is int) or not is_finite(float(angle)): return false
	if not Tactical.integral(data.get("version")): return false
	var version := int(data.version)
	if version < 2 or version > SAVE_VERSION: return false
	if version >= 6:
		if not Apprentice.valid(data.get("production")): return false
		if not data.get("battle") is Dictionary or not data.get("known_places") is Array or not data.get("applied_results") is Array: return false
	if int(data.version) >= 4:
		for key in WORKSHOP_KEYS:
			if not data.has(key) or typeof(data[key]) != typeof(get(key)): return false
		if not data.workstations.has_all(["weapon","armor"]): return false
		if not data.workstations.weapon is bool or not data.workstations.armor is bool: return false
		if version < 11: Workshop.migrate(data)
	# Reject malformed saves before changing the live state.
	if int(data.version) >= 3:
		for key in SOCIAL_KEYS:
			if not data.has(key): return false
			if get(key) is int:
				if not (data[key] is int or data[key] is float): return false
			elif typeof(data[key]) != typeof(get(key)): return false
		if not _restore_customers(data): return false
		if not data.visitor.is_empty():
			if not data.visitor.has_all(["character_id", "kind", "budget", "preference"]): return false
			if not data.characters.has(str(data.visitor.character_id)): return false
			if not Tactical.integral(data.visitor.kind) or data.visitor.kind < 0 or data.visitor.kind >= RECIPES.size(): return false
	for key in SAVE_KEYS:
		if not data.has(key): return false
		var current = get(key)
		var incoming = data[key]
		if current is int:
			if not (incoming is int or incoming is float): return false
		elif typeof(current) != typeof(incoming): return false
	if data.heroes.size() != RECRUITS.size() or data.groups.size() != GROUPS.size() or data.zones.size() != ZONES.size(): return false
	if not Tactical.integral(data.phase) or data.phase < 0 or data.phase > 4: return false
	if not Tactical.integral(data.hours) or data.hours < 0: return false
	if not Tactical.integral(data.siege_round) or data.siege_round < 0 or data.siege_round > Siege.LINES.size(): return false
	for hero in data.heroes:
		if not hero is Dictionary or not hero.has_all(["name", "role", "power", "cost", "hired", "alive", "item"]): return false
	if version >= 7:
		for i in data.heroes.size():
			var id: String = Characters.HERO_IDS[i]
			var hero: Dictionary = data.heroes[i]
			if hero.get("character_id") != id or not hero.alive is bool or not hero.hired is bool: return false
			if hero.alive != data.characters[id].alive: return false
	if not Tactical.integral(data.level) or data.level < 1 or data.level > MAX_QUALITY: return false
	if version < 8:
		data.ending.erase("families")
		data.ending.erase("manual")
		if version >= 4: data.manual_draft.erase("material")
		if data.work.get("kind") == "craft" and data.work.get("data") is Dictionary:
			data.work.data.erase("material")
			data.work.data.erase("manual")
	if not _valid_orders(data) or not _valid_work(data) or not _valid_inventory(data): return false
	if version >= 4 and not RECIPES.any(func(recipe): return Workshop.enabled(recipe,data.learned_recipes,data.workstations,int(data.level))): return false
	if version >= 11 and not Workshop.valid(data,RECIPES): return false
	if version < 8 and version >= 3:
		for person in data.characters.values():
			person.erase("overdue")
			person.erase("last_repair")
			if version >= 5:
				for item in person.get("personal_inventory",[]):
					item.erase("return_at")
					item.erase("repaired")
	for group in data.groups:
		if not group is Dictionary or not group.has_all(["name", "build", "power", "fee", "rep", "trust", "members"]): return false
	for zone in data.zones:
		if not zone is Dictionary or not zone.has_all(["control", "delay", "fall_at"]): return false
	var expedition_people: Dictionary = {}
	var expedition_groups: Dictionary = {}
	for expedition in data.expeditions:
		if not expedition is Dictionary or not expedition.has_all(["id", "group", "zone", "purpose", "food", "water", "medicine", "iron", "wood", "salts", "gold", "capacity", "elapsed", "hunger", "thirst", "step", "next_event", "returning", "return_left", "event", "success", "finished"]): return false
		if int(expedition.zone) < 0 or int(expedition.zone) >= ZONES.size() or int(expedition.group) < -1 or int(expedition.group) >= GROUPS.size(): return false
		if int(data.version) >= 5:
			if not expedition.get("roster_ids") is Array: return false
			var separate_party: bool = version >= 7 and int(expedition.group) == -1 and expedition.purpose in [Recon.SCOUT, Recon.RESCUE]
			var group_key: Variant = expedition.purpose if separate_party else int(expedition.group)
			if expedition_groups.has(group_key): return false
			expedition_groups[group_key] = true
			var roster_seen: Dictionary = {}
			var allowed: Array = Characters.GROUP_IDS[int(expedition.group)] if int(expedition.group) >= 0 else []
			if int(expedition.group) == -1:
				for i in data.heroes.size():
					if data.heroes[i].hired: allowed.append(Characters.HERO_IDS[i])
			for id in expedition.roster_ids:
				if not data.characters.has(str(id)) or roster_seen.has(str(id)) or expedition_people.has(str(id)) or str(id) not in allowed: return false
				roster_seen[str(id)] = true
				expedition_people[str(id)] = true
			if separate_party: continue
			for id in allowed:
				if bool(data.characters[str(id)].alive) and str(id) not in expedition.roster_ids: return false
	if version >= 7:
		if not Contract.valid_save(data) or not Captains.valid_save(data): return false
		var contract: Dictionary = data.crossing.contract
		if contract.stage == "returned":
			var roster: Array = contract.mission.roster
			for id in roster:
				if not data.characters.has(id) or roster.count(id) != 1: return false
			if not valid_crossing_report(data,contract.result,roster): return false
	if version >= 6 and not valid_slice_save(data): return false
	if version >= 8 and (not Supply.valid(data) or not Siege.valid_ending(data)): return false
	if version >= 8 and (not Materials.valid(data,RECIPES) or not Returns.valid(data)): return false
	if version == 9:
		if not data.get("story") is Dictionary or not data.story.get("journeys") is Dictionary: return false
		if not data.story.journeys.has("stage") or data.story.get("step") not in ["knife","boards","brand","forgery","merchant","wounded","license","dispatch","voyage","home","journeys","legacy"]: return false
		Story.Prologue.migrate(data.story)
	if version >= 9 and not Story.valid(data): return false
	var reports = data.get("trip_reports",[])
	if not reports is Array or not reports.all(func(entry): return entry is String): return false
	trip_reports = reports.slice(0,100)
	if not data.has("trip_reports"):
		for entry in data.journal:
			var line := str(entry)
			if ["Донесение от ","принимает решение самостоятельно","Автобой: ","вернулся:","вернулся без выполнения","Поход завершился"].any(func(fragment): return fragment in line):
				trip_reports.append(line)
	unread_reports = clampi(int(data.get("unread_reports",trip_reports.size())),0,trip_reports.size())
	story = data.story if version >= 9 else Story.initial()
	story.trip = int(story.trip)
	story.guard = int(story.guard)
	story.journeys.trip_id = int(story.journeys.trip_id)
	if version < 9:
		story.step = "legacy" if data.phase > 0 or data.work.get("kind") == "license" else "knife"
		story.prologue.setup = 3
	var prologue: Dictionary = story.prologue
	prologue.setup = int(prologue.setup)
	prologue.neighbors = int(prologue.neighbors)
	for key in ["round","sold","earned","item"]: prologue.fair[key] = int(prologue.fair[key])
	production = data.production if version >= 6 else Apprentice.initial()
	supply = data.supply if version >= 8 else Supply.initial()
	materials = data.materials if version >= 8 else Materials.initial()
	battle = data.battle if version >= 6 else {}
	known_places = data.known_places if version >= 6 else []
	applied_results = data.applied_results if version >= 6 else []
	crossing = data.crossing if version >= 7 else Crossing.initial()
	for key in SAVE_KEYS:
		if get(key) is int: set(key, int(data[key]))
		else: set(key, data[key])
	if version >= 7: Captains.freeze_orders(expeditions)
	initialize_characters()
	if int(data.version) >= 3:
		for key in SOCIAL_KEYS:
			if get(key) is int: set(key, int(data[key]))
			else: set(key, data[key])
	else:
		# Preserve existing progress and identity without turning group trust into friendship.
		craft_reputation = maxi(0, level - 1)
		trade_reputation = reputation
		orders_completed = 0
		sale_history = {}
		craft_history = {}
		visitor_cursor = 0
		last_customer_reaction = ""
		visitor = {}
		for order in orders:
			order.character_id = "borin"
			order.name = character("borin").name
		if work.get("kind", "") == "sell":
			work.data.character_id = "borin"
			work.data.relationship = 0
			work.data.sale_key = "legacy"
			work.data.as_order = false
	if int(data.version) >= 4:
		for key in WORKSHOP_KEYS: set(key,data[key])
	else:
		workstations = {"weapon":true,"armor":level >= 2,"bellows":true,"staff":true}
		learned_recipes = ["sword","axe","staff"]
		manual_draft = {}
		if workstations.armor: learned_recipes.append("shield")
	crates = data.get("crates",[]) if version >= 11 else []
	if workstations.armor:
		for id in ["borin","oswin","daren","vera"]:
			if 3 not in character(id).needs: character(id).needs.append(3)
	for item in items:
		if not item.has("recipe_id"): item.recipe_id = RECIPES[int(item.kind)].id
		if not item.has("processing"): item.processing = "standard"
	upgrade_equipment_data(int(data.version))
	if visitor.is_empty() or not character_available(str(visitor.get("character_id",""))) or not recipe_available(int(visitor.kind)): refresh_customer()
	repair_orders()
	spatial_state = data.get("spatial_state",{}).duplicate(true)
	return true

func save_blocked(path: String = SAVE_PATH) -> bool:
	return _rejected_files.has(path)

func save_game(path: String = SAVE_PATH) -> bool:
	if save_blocked(path): return false
	var temporary: String = path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if not file: return false
	var written := file.store_string(JSON.stringify(export_data()))
	file.flush()
	var ok := written and file.get_error() == OK
	file.close()
	if not ok:
		DirAccess.remove_absolute(temporary)
		return false
	return DirAccess.rename_absolute(temporary, path) == OK

func load_game(path: String = SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path): return false
	_rejected_files[path] = true
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary: return false
	if not import_data(json.data): return false
	_rejected_files.erase(path)
	return true
