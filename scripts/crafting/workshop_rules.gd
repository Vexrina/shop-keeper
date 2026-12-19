extends RefCounted

const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const FITTINGS := {
	"bellows":{"name":"Кузнечные меха","product":"Мечи","recipe":"sword","cost":60,"hours":2,"place":"у печи"},
	"staff":{"name":"Стол чар","product":"Посохи","recipe":"staff","cost":200,"hours":4,"place":"справа от верстака"}
}

static func initial() -> Dictionary:
	var stations := {"weapon":true,"armor":false}
	for id in FITTINGS: stations[id] = false
	return stations

static func requirement(recipe: Dictionary, learned: Array, stations: Dictionary, level: int) -> String:
	if not stations.get(recipe.bench_id,false): return recipe.bench_id
	if recipe.has("fitting") and not stations.get(recipe.fitting,false): return recipe.fitting
	if recipe.id not in learned: return "recipe"
	if level < recipe.get("mastery",1): return "mastery"
	return ""

static func enabled(recipe: Dictionary, learned: Array, stations: Dictionary, level: int) -> bool:
	return requirement(recipe,learned,stations,level).is_empty()

static func missing(game, recipe: Dictionary) -> String:
	var id := requirement(recipe,game.learned_recipes,game.workstations,game.level)
	match id:
		"": return ""
		"armor": return "Установите бронный верстак · K"
		"recipe": return "Освойте рецепт."
		"mastery": return "Нужно мастерство Q%d." % recipe.mastery
	if id not in FITTINGS: return "Нужно рабочее место."
	var part: Dictionary = FITTINGS[id]
	if id in game.crates: return "%s · ящик %s · E" % [part.name,part.place]
	return "%s · рынок · K" % part.name

static func buy_reason(game, id: String) -> String:
	var reason: String = game.Supply.market_reason(game)
	if reason != "": return reason
	if id not in FITTINGS: return "Нет такого оборудования."
	if game.workstations[id]: return "Уже установлено."
	if id in game.crates: return "Ящик уже во дворе."
	var shortfall: int = FITTINGS[id].cost-game.gold
	return "Не хватает %d золота." % shortfall if shortfall > 0 else ""

static func buy(game, id: String) -> String:
	var reason := buy_reason(game,id)
	if reason != "": return reason
	var part: Dictionary = FITTINGS[id]
	game.gold -= part.cost
	game.crates.append(id)
	if game.phase == 0 and game.story.step == "house": return game.record("%s · ящик %s. Сначала обустройте мастерскую." % [part.name,part.place])
	return game.record("%s · ящик %s. Подойдите и нажмите E." % [part.name,part.place])

static func install_reason(game, id: String) -> String:
	if not game.can_act(): return game.blocked_reason()
	if id not in FITTINGS or id not in game.crates or game.workstations[id]: return "Нужен ящик с рынка."
	if game.phase == 0 and game.story.step == "house": return "Сначала обустройте мастерскую."
	return ""

static func finish(game, id: String) -> void:
	if id not in game.crates or game.workstations[id]: return
	var part: Dictionary = FITTINGS[id]
	game.crates.erase(id)
	game.workstations[id] = true
	if part.recipe not in game.learned_recipes: game.learned_recipes.append(part.recipe)
	game.record("%s · теперь можно делать %s." % [part.name,part.product.to_lower()])

static func valid(data: Dictionary, recipes: Array) -> bool:
	if not data.get("crates") is Array: return false
	for id in FITTINGS:
		if not data.workstations.get(id) is bool: return false
		if data.workstations[id] != (FITTINGS[id].recipe in data.learned_recipes): return false
	for id in data.crates:
		if id not in FITTINGS or data.crates.count(id) != 1 or data.workstations[id]: return false
	var jobs: Array = data.production.queue.duplicate()
	if not data.manual_draft.is_empty(): jobs.append(data.manual_draft)
	if data.work.get("kind") == "craft": jobs.append(data.work.data)
	for job in jobs:
		if not Tactical.integral(job.get("kind")) or job.kind < 0 or job.kind >= recipes.size(): return false
		if not enabled(recipes[int(job.kind)],data.learned_recipes,data.workstations,int(data.level)): return false
	return true

static func migrate(data: Dictionary) -> void:
	data.crates = []
	for id in FITTINGS:
		data.workstations[id] = FITTINGS[id].recipe in data.learned_recipes
