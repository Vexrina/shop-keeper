extends RefCounted
## Stable data contract shared by workshop, campaign and character rendering.
const SLOTS = ["weapon", "offhand"]
const TYPES = {
	"sword": {"slot":"weapon", "material_id":"iron"},
	"axe": {"slot":"weapon", "material_id":"iron"},
	"staff": {"slot":"weapon", "material_id":"wood"},
	"shield": {"slot":"offhand", "material_id":"wood"},
}
const MATERIALS = {"iron":"Железо", "wood":"Дерево", "steel":"Усиленный железный сплав", "banded_wood":"Дерево с железными оковками"}
const VARIANTS = {"standard":"Обычный", "reinforced":"Усиленный: +1 железо, +2 сила, +10 цена"}
const CLASSES = {
	"guard": {"name":"Страж", "types":["sword","axe","shield"], "effect":"+2 силы в бою за каждого стража"},
	"scout": {"name":"Следопыт", "types":["sword","axe"], "effect":"+1 дерево при разборе повозки за каждого следопыта"},
	"healer": {"name":"Лекарь", "types":["sword","staff"], "effect":"+1 лекарство при даре духу за каждого лекаря"},
}
const CLASS_IDS = {"mira":"scout", "borin":"guard", "elian":"healer", "teya":"healer", "nim":"scout", "runa":"scout", "oswin":"guard", "lina":"healer", "daren":"guard", "ves":"guard", "ada":"healer", "vera":"scout"}
const BASE_POWER = {"mira":5,"borin":6,"elian":4,"teya":4,"nim":5,"runa":1,"oswin":1,"lina":1,"daren":3,"ves":5,"ada":2,"vera":0}

static func normalize(item: Dictionary, recipes: Array) -> void:
	var type_id: String = str(item.get("type_id", item.get("recipe_id", recipes[int(item.kind)].id)))
	item.type_id = type_id
	item.recipe_id = type_id
	item.processing = str(item.get("processing","standard"))
	var material: String = str(TYPES[type_id].material_id)
	if item.processing == "reinforced": material = "steel" if material == "iron" else "banded_wood"
	item.material_id = str(item.get("material_id", material))
	item.visual_variant = str(item.get("visual_variant",item.processing))
	item.owner_id = str(item.get("owner_id",""))
	item.slot = str(TYPES[type_id].slot)
	if not item.has("affixes"): item.affixes = []
