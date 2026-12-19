extends RefCounted
const Equipment = preload("res://scripts/common/equipment_catalog.gd")
## Stable identity definitions. Roles refer to these IDs rather than creating people.
const HERO_IDS = ["mira", "borin", "elian", "teya", "nim"]
const GROUP_IDS = [["runa", "oswin", "lina"], ["daren", "ves", "ada"]]
const PEOPLE = [
	["borin", "Борин", "Страж", [0, 1], 115, "Надёжность для ежедневной службы"],
	["mira", "Мира", "Следопыт", [1, 0], 90, "Лёгкое снаряжение для дороги"],
	["teya", "Тея", "Травница", [2], 75, "Удобный посох для долгих переходов"],
	["runa", "Руна", "Следопыт Серых плащей", [1], 100, "Возвращается перед новым контрактом"],
	["oswin", "Освин", "Щитоносец Серых плащей", [0], 120, "Ищет прочное снаряжение"],
	["lina", "Лина", "Травница Серых плащей", [2], 80, "Готовит группу к следующей дороге"],
	["daren", "Дарен", "Боец Дозора", [0], 135, "Ценит проверенного мастера"],
	["ves", "Вес", "Боец Дозора", [1], 110, "Меняет изношенное снаряжение"],
	["ada", "Ада", "Лекарь Дозора", [2], 95, "Помогает товарищам в дороге"],
	["elian", "Элиан", "Послушник", [2, 0], 85, "Ищет подходящую работу для походов"],
	["nim", "Ним", "Разведчик", [1, 0], 90, "Готовится к новым поручениям"],
	["vera", "Вера", "Караванщица", [1, 0, 2], 140, "Снаряжает караваны и возвращается за новыми изделиями"],
]

static func create() -> Dictionary:
	var result: Dictionary = {}
	for data in PEOPLE:
		result[data[0]] = {"id": data[0], "name": data[1], "visual": "resident_" + str(data[0]), "occupations": [data[2]], "needs": data[3].duplicate(), "wealth": data[4], "preference": data[5], "relationship": 0, "visits": 0, "alive": true}
		result[data[0]].class_id = Equipment.CLASS_IDS[data[0]]
		result[data[0]].equipment = {"weapon":-1,"offhand":-1}
		result[data[0]].personal_inventory = []
	return result
