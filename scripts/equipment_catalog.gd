extends RefCounted
## Stable data contract shared by workshop, campaign and character rendering.
const SLOTS = ["weapon", "offhand"]
const TYPES = {
	"sword": {"slot":"weapon", "material_id":"iron"},
	"axe": {"slot":"weapon", "material_id":"iron"},
	"staff": {"slot":"weapon", "material_id":"wood"},
	"shield": {"slot":"offhand", "material_id":"wood"},
}
const MATERIALS = {
	"iron":"Железо", "wood":"Дуб", "steel":"Усиленный железный сплав", "banded_wood":"Дерево с железными оковками",
	"fine_steel":"Сталь", "ash":"Ясень", "linden":"Липа"
}
const VARIANTS = {"standard":"Обычный", "reinforced":"Усиленный", "light":"Лёгкий"}
const BASE_PROCESSING = ["standard", "reinforced"]
const SHIELD_PROCESSING = ["standard", "reinforced", "light"]
const SHIELD_EFFECTS = {
	"standard": "+1 к броне.",
	"reinforced": "+1 к броне. Прикрытие за 1 ОД — страж принимает первый прямой удар по соседу до своего хода.",
	"light": "+1 к броне. Первое перемещение за бой — на одну клетку дальше.",
}
const CLASSES = {
	"guard": {"name":"Страж", "types":["sword","axe","shield"], "effect":"+2 силы в бою за каждого стража"},
	"scout": {"name":"Следопыт", "types":["sword","axe"], "effect":"+1 дерево при разборе повозки за каждого следопыта"},
	"healer": {"name":"Лекарь", "types":["sword","staff"], "effect":"+1 лекарство при даре духу за каждого лекаря"},
}
const CLASS_IDS = {"mira":"scout", "borin":"guard", "elian":"healer", "teya":"healer", "nim":"scout", "runa":"scout", "oswin":"guard", "lina":"healer", "daren":"guard", "ves":"guard", "ada":"healer", "vera":"scout"}
const BASE_POWER = {"mira":5,"borin":6,"elian":4,"teya":4,"nim":5,"runa":1,"oswin":1,"lina":1,"daren":3,"ves":5,"ada":2,"vera":0}

static func processing_options(kind: int) -> Array:
	return SHIELD_PROCESSING if kind == 3 else BASE_PROCESSING

static func normalize_processing(kind: int, processing: String) -> String:
	return processing if processing in processing_options(kind) else "standard"

static func shield_processing(equipment_items: Array) -> String:
	for item in equipment_items:
		if not item is Dictionary: continue
		var type_id: String = str(item.get("type_id", item.get("recipe_id", "")))
		if type_id == "shield" or (type_id.is_empty() and item.get("kind") == 3):
			return normalize_processing(3, str(item.get("processing", "standard")))
	return ""

static func craft_stats(recipe: Dictionary, quality: int, processing: String = "standard") -> Dictionary:
	var reinforced := int(processing == "reinforced")
	return {
		"cost": Vector2i(int(recipe.iron) * (quality + 1) + reinforced, int(recipe.wood) * (quality + 1)),
		"hours": int(recipe.hours) + quality,
		"power": int(recipe.power) + quality * 3 + reinforced * 2,
		"price": int(recipe.price) + quality * 24 + reinforced * 10,
	}

static func normalize(item: Dictionary, recipes: Array) -> void:
	var type_id: String = str(item.get("type_id", item.get("recipe_id", recipes[int(item.kind)].id)))
	item.type_id = type_id
	item.recipe_id = type_id
	item.processing = normalize_processing(int(item.kind), str(item.get("processing","standard")))
	var material: String = str(TYPES[type_id].material_id)
	if item.processing == "reinforced": material = "steel" if material == "iron" else "banded_wood"
	item.material_id = str(item.get("material_id", material))
	item.visual_variant = item.processing
	item.owner_id = str(item.get("owner_id",""))
	item.slot = str(TYPES[type_id].slot)
	if not item.has("affixes"): item.affixes = []
