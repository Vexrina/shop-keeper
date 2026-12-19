extends RefCounted

const Equipment = preload("res://scripts/common/equipment_catalog.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const SPECIAL := {
	"fine_steel":{"kinds":[0,1,3], "price":9, "effect":"Кромка или обод · +2 силы"},
	"ash":{"kinds":[1], "price":6, "effect":"Две рукояти из заготовки"},
	"linden":{"kinds":[3], "price":6, "effect":"Две основы лёгких щитов"}
}

static func initial() -> Dictionary:
	return {"practice":[], "learned":{}, "spare":[]}

static func options(kind: int) -> Array:
	return SPECIAL.keys().filter(func(key): return kind in SPECIAL[key].kinds)

static func fits(kind: int, processing: String, key: String) -> bool:
	if processing not in Equipment.processing_options(kind): return false
	return key == "" or (SPECIAL.has(key) and kind in SPECIAL[key].kinds and (key != "linden" or processing == "light"))

static func stats(state: Dictionary, recipe: Dictionary, quality: int, processing: String, key: String) -> Dictionary:
	var plan := Equipment.craft_stats(recipe,quality,processing)
	plan.gold = 0
	if not SPECIAL.has(key): return plan
	plan.gold = 0 if key in state.spare else SPECIAL[key].price
	if key == "fine_steel":
		plan.cost.x -= 1
		plan.power += 2
		plan.price += 12
	else:
		plan.cost.y -= 1
		plan.price += 4
	return plan

static func consume(game, plan: Dictionary, key: String) -> void:
	game.iron -= plan.cost.x
	game.wood -= plan.cost.y
	game.gold -= plan.gold
	if key in ["ash","linden"]:
		if key in game.materials.spare: game.materials.spare.erase(key)
		else: game.materials.spare.append(key)

static func practice(game, recipe_id: String) -> void:
	if recipe_id not in game.materials.practice: game.materials.practice.append(recipe_id)

static func valid(data: Dictionary, recipes: Array) -> bool:
	var state = data.get("materials")
	if not state is Dictionary or not state.get("practice") is Array or not state.get("learned") is Dictionary or not state.get("spare") is Array: return false
	for id in state.practice:
		if not Equipment.TYPES.has(id) or state.practice.count(id) != 1: return false
	for key in state.learned:
		var trial = state.learned[key]
		if not SPECIAL.has(key) or not trial is Dictionary or not data.characters.has(trial.get("owner")): return false
		if trial.get("recipe") not in state.practice: return false
		if not SPECIAL[key].kinds.any(func(i): return recipes[i].id == trial.recipe): return false
	for key in state.spare:
		if key not in ["ash","linden"] or not state.learned.has(key) or state.spare.count(key) != 1: return false
	var drafts: Array = [data.manual_draft]
	if data.work.get("kind") == "craft": drafts.append(data.work.data)
	for draft in drafts:
		var key = draft.get("material","")
		if key == "": continue
		if not state.learned.has(key) or not Tactical.integral(draft.get("kind")): return false
		if not draft.get("processing") is String or not fits(draft.kind,draft.processing,key): return false
	for shield in [data.crossing.contract.first_shield,data.crossing.contract.second_shield]:
		if shield.has("material_id") and not state.learned.has(shield.material_id): return false
	return true
