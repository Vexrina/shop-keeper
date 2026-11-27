extends RefCounted
## All prototype rules live here, independent of the presentation.

const SAVE_PATH = "user://shop_keeper_v1.json"
const RECIPES = [
	{"name": "Меч", "iron": 3, "wood": 1, "power": 6, "price": 42},
	{"name": "Топор", "iron": 2, "wood": 2, "power": 5, "price": 36},
	{"name": "Посох", "iron": 1, "wood": 3, "power": 4, "price": 32},
]
const MISSIONS = [
	{"name": "Гоблинская тропа", "days": 1, "power": 7, "gold": 40, "iron": 3, "wood": 2, "trait": "Гроза гоблинов", "bonus": 2},
	{"name": "Заброшенная шахта", "days": 2, "power": 12, "gold": 75, "iron": 7, "wood": 1, "trait": "Крушитель камня", "bonus": 3},
	{"name": "Логово дракона", "days": 3, "power": 20, "gold": 150, "iron": 5, "wood": 5, "trait": "Убийца драконов", "bonus": 5},
]
var day: int = 1
var gold: int = 100
var iron: int = 9
var wood: int = 7
var level: int = 1
var reputation: int = 0
var residents: int = 0
var next_id: int = 1
var items: Array = []
var heroes: Array = [
	{"name": "Мира", "role": "Следопыт", "power": 3, "item": -1},
	{"name": "Борин", "role": "Страж", "power": 4, "item": -1},
	{"name": "Элиан", "role": "Ученик мага", "power": 2, "item": -1},
]
var expedition: Dictionary = {}
var orders: Array = []
var journal: Array = ["Открыта новая лавка. Выкуйте первое оружие и снарядите отряд."]
var completed: int = 0

func _init() -> void:
	new_orders()

func record(message: String) -> String:
	journal.push_front("День %d · %s" % [day, message])
	journal = journal.slice(0, 40)
	return message

func new_orders() -> void:
	orders = [{"name": "Городская стража", "kind": (day - 1) % 3, "reward": 60 + reputation * 2, "due": day + 2}]

func item_by_id(id: int) -> Dictionary:
	for item in items:
		if int(item.id) == id:
			return item
	return {}

func available_items() -> Array:
	return items.filter(func(item): return item.owner == -1)

func craft(kind: int, quality: int) -> String:
	if kind < 0 or kind >= RECIPES.size() or quality < 0 or quality >= level:
		return "Этот рецепт или уровень качества пока недоступен."
	var recipe: Dictionary = RECIPES[kind]
	var multiplier: int = quality + 1
	if iron < recipe.iron * multiplier or wood < recipe.wood * multiplier:
		return "Не хватает материалов. Загляните к торговцу на карте города."
	iron -= recipe.iron * multiplier
	wood -= recipe.wood * multiplier
	items.append({"id": next_id, "kind": kind, "quality": quality, "power": recipe.power + quality * 3,
		"price": recipe.price + quality * 24, "owner": -1, "trait": "", "kills": 0})
	next_id += 1
	return record("Создан предмет: %s, качество %d." % [recipe.name, multiplier])

func item_name(item: Dictionary) -> String:
	return "%s%s · Q%d" % [RECIPES[int(item.kind)].name, " «%s»" % item.trait if item.trait != "" else "", int(item.quality) + 1]

func buy(resource: String) -> String:
	if gold < 20:
		return "Нужно 20 золота. Продайте предмет или завершите поход."
	gold -= 20
	if resource == "iron":
		iron += 5
	else:
		wood += 5
	return record("Куплено 5 ед. %s за 20 золота." % ("железа" if resource == "iron" else "дерева"))

func sell(id: int, as_order: bool = false) -> String:
	var item: Dictionary = item_by_id(id)
	if item.is_empty() or item.owner != -1:
		return "Предмет уже недоступен."
	var price: int = int(item.price) + reputation * 2
	if as_order:
		if orders.is_empty() or item.kind != orders[0].kind:
			return "Для заказа нужен другой тип предмета."
		price = int(orders[0].reward) + int(item.quality) * 15
		orders.clear()
		reputation += 2
	else:
		reputation += 1
	items.erase(item)
	gold += price
	return record("Продано: %s за %d золота." % [item_name(item), price])

func equip(hero_index: int, id: int) -> String:
	if not expedition.is_empty():
		return "Отряд в походе. Дождитесь его возвращения."
	var item: Dictionary = item_by_id(id)
	if not item.is_empty() and item.owner != -1:
		return "Этот предмет уже выдан герою."
	var old: Dictionary = item_by_id(int(heroes[hero_index].item))
	if not old.is_empty():
		old.owner = -1
	heroes[hero_index].item = id
	if not item.is_empty():
		item.owner = hero_index
	return record("Снаряжение героя %s обновлено." % heroes[hero_index].name)

func party_power() -> int:
	var total: int = 0
	for hero in heroes:
		total += int(hero.power)
		var item: Dictionary = item_by_id(int(hero.item))
		if not item.is_empty():
			total += int(item.power)
	return total

func depart(index: int) -> String:
	if not expedition.is_empty():
		return "Сначала дождитесь текущего отряда."
	if available_items().size() == items.size():
		return "Выдайте хотя бы одному герою оружие во вкладке «Отряд»."
	expedition = {"mission": index, "return_day": day + MISSIONS[index].days, "power": party_power()}
	return record("Отряд отправился: %s. Возвращение в день %d." % [MISSIONS[index].name, expedition.return_day])

func advance_day() -> String:
	day += 1
	var result: String = "Начался новый день."
	if not orders.is_empty() and day > int(orders[0].due):
		reputation = maxi(0, reputation - 2)
		record("Заказ просрочен. Репутация у заказчиков −2.")
		orders.clear()
	if not expedition.is_empty() and day >= int(expedition.return_day):
		var mission: Dictionary = MISSIONS[int(expedition.mission)]
		if int(expedition.power) >= int(mission.power):
			gold += int(mission.gold)
			iron += int(mission.iron)
			wood += int(mission.wood)
			residents += 2
			completed += 1
			for hero in heroes:
				var item: Dictionary = item_by_id(int(hero.item))
				if not item.is_empty():
					item.kills += 5
					if int(mission.bonus) > int(item.get("trait_bonus", 0)):
						item.power += int(mission.bonus) - int(item.get("trait_bonus", 0))
						item.trait_bonus = int(mission.bonus)
						item.trait = mission.trait
						item.price += 15
			result = "Победа: %s! +%d золота, материалы и слава оружию." % [mission.name, mission.gold]
		else:
			residents = maxi(0, residents - 1)
			result = "Отряд отступил из «%s». Предметы сохранены; нужно более сильное снаряжение." % mission.name
		expedition = {}
	if orders.is_empty():
		new_orders()
	return record(result)

func upgrade() -> String:
	if level >= 3:
		return "Мастерская достигла максимального уровня прототипа."
	var cost: int = level * 80
	if gold < cost:
		return "Для улучшения нужно %d золота." % cost
	gold -= cost
	level += 1
	return record("Мастерская улучшена до уровня %d. Открыто новое качество предметов." % level)

func save_game() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		var data: Dictionary = {}
		for key in ["day", "gold", "iron", "wood", "level", "reputation", "residents", "next_id", "items", "heroes", "expedition", "orders", "journal", "completed"]:
			data[key] = get(key)
		file.store_string(JSON.stringify(data))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		for key in ["day", "gold", "iron", "wood", "level", "reputation", "residents", "next_id", "items", "heroes", "expedition", "orders", "journal", "completed"]:
			if data.has(key):
				set(key, data[key])
