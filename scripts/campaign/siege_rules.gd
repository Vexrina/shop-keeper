extends RefCounted

const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const Ferry = Tactical.LastFerry
const FAMILY_SIZE := 5
const LINES := ["Внешние ворота","Площадь у ратуши","Последняя баррикада"]
const ROUTES := {"river":"По реке","pass":"Караванным путём"}

static func enemy_power(round_index: int) -> int:
	return 18 + round_index * 6

static func defense_reason(game, choice: String) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.phase != 3 or game.siege_round >= LINES.size(): return "Сейчас нет оборонительного боя."
	if not game.expeditions.is_empty(): return "Дождитесь возвращения отрядов к воротам."
	if choice not in ["fight","supply","evacuate"]: return "Выберите способ помощи городу."
	if choice == "supply" and (game.iron < 4 or game.food < 4):
		return "В запасе · железо %d/4, еда %d/4" % [game.iron,game.food]
	if choice == "fight" and game.alive_party().is_empty(): return "Для боя нужен свой отряд."
	return ""

static func son_home(game) -> bool:
	return "son" in game.crossing.contract.result.get("rescued",[])

static func crew(game) -> Array:
	var guides: bool = son_home(game) or game.defense >= 4
	var second: bool = game.crossing.contract.repaired or game.evacuation >= 24
	var count := 1 + int(guides or game.evacuation >= 36) + int(second)
	return Ferry.NAMES.keys().slice(0,count)

static func _members(game) -> Array:
	var members := []
	for hero in game.heroes:
		if not hero.hired or not hero.alive: continue
		var person: Dictionary = game.characters[hero.character_id]
		var hp = person.get("hp",12)
		if not Tactical.integral(hp) or hp < 1: return []
		var gear := []
		for slot in ["weapon","offhand"]:
			var equipped: int = person.equipment[slot]
			if equipped == -1: continue
			for item in game.items + person.get("personal_inventory",[]):
				if item.id == equipped: gear.append(item.duplicate(true))
		members.append({"id":person.id,"name":person.name,"class_id":person.class_id,"hp":int(hp),"equipment_items":gear})
	return members

static func ready(game) -> bool:
	return game.phase == 3 and game.siege_round == LINES.size() and game.expeditions.is_empty() \
		and game.work.is_empty() and Ferry.ENCOUNTER not in game.applied_results

static func reason(game) -> String:
	if not game.can_act(): return game.blocked_reason()
	if not ready(game): return "Дождитесь конца обороны и возвращения отрядов."
	if game.alive_party().is_empty(): return "Нужен хотя бы один боец своего отряда."
	return ""

static func start(game) -> String:
	var blocked := reason(game)
	if not blocked.is_empty(): return blocked
	var contract: Dictionary = game.crossing.contract
	game.battle = Tactical.start_last_ferry(_members(game),contract.repaired,son_home(game),contract.first_shield)
	return "Прикройте посадку семей." if not game.battle.is_empty() else "Отряд не готов к выходу."

static func finish(game, report: Dictionary) -> String:
	if not ready(game) or report.result_id != Ferry.ENCOUNTER: return "Рейс уже завершён."
	var party := {"group":-1,"finished":false}
	for id in report.health: game.character(id).hp = report.health[id]
	for id in report.losses: game.kill_member(party,"обороны пристани",id)
	game.applied_results.append(Ferry.ENCOUNTER)
	game.battle = {}
	for hour in int(report.hours): game.advance_hour()
	var run: Dictionary = report.rescue_result
	return escape(game, "river" if run.departed else "pass", run.rescued, true)

static func saved_count(game, route: String, families: Array) -> int:
	var saved: int = 20 + game.evacuation + game.residents * 2
	if route == "river": return saved + FAMILY_SIZE * families.size()
	return saved + (10 if "traders" in game.quest_flags else 0)

static func escape(game, route: String, families: Array, manual := false) -> String:
	var factions: Array = ["Городская стража"] if game.defense >= 4 else []
	if "traders" in game.quest_flags: factions.append("Караванщики")
	if "residents" in game.quest_flags: factions.append("Жители старого квартала")
	for group in game.groups:
		if int(group.trust) >= 4 and int(group.members) > 0: factions.append(group.name)
	if game.mayor_safe: factions.append("Канцелярия мэра")
	var saved := saved_count(game,route,families)
	if route == "river": game.gold = int(game.gold * 0.6)
	elif manual: game.gold = int(game.gold * 0.4)
	game.route = route
	game.ending = {
		"saved":saved, "gold":game.gold, "mayor":game.mayor_safe, "route":ROUTES[route],
		"factions":factions, "heroes":game.alive_party().map(func(index): return game.heroes[index].name),
		"reputation":game.reputation, "weapons":game.items.size(), "families":families.duplicate(), "manual":manual
	}
	game.hours += 6
	game.phase = 4
	return game.record("Город пал. %s · спасено %d жителей, вывезено %d золота." % [game.ending.route,saved,game.gold])

static func valid_battle(data: Dictionary) -> bool:
	if data.version < 8 or not ready(data): return false
	var contract: Dictionary = data.crossing.contract
	return Tactical.valid_last_ferry(data.battle,_members(data),contract.repaired,son_home(data),contract.first_shield)

static func valid_ending(data: Dictionary) -> bool:
	var played: bool = Ferry.ENCOUNTER in data.applied_results
	if data.phase != 4: return not played and data.ending.is_empty()
	var outcome: Dictionary = data.ending
	if not outcome.has("families"): return not played and not outcome.has("manual")
	if not outcome.families is Array or outcome.get("manual") != played: return false
	if data.siege_round != LINES.size() or data.route not in ROUTES or not data.battle.is_empty(): return false
	if outcome.get("route") != ROUTES[data.route] or outcome.get("gold") != data.gold: return false
	if outcome.get("saved") != saved_count(data,data.route,outcome.families): return false
	if not outcome.get("heroes") is Array or not outcome.get("factions") is Array: return false
	if not outcome.has_all(["mayor","reputation","weapons"]): return false
	for id in outcome.families:
		if not Ferry.NAMES.has(id) or outcome.families.count(id) != 1: return false
	if data.route == "pass": return outcome.families.is_empty()
	return not outcome.families.is_empty() if played else outcome.families == crew(data)
