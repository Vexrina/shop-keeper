extends RefCounted
## Shared contract validation. Empty reason means departure is allowed.

const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const Supply = preload("res://scripts/market/supply_rules.gd")

static func fee(game, group_index: int) -> int:
	return int(game.groups[group_index].fee) if group_index >= 0 and group_index < game.groups.size() else 0

static func member_reason(game, id: String) -> String:
	var index: int = game.hero_index(id)
	if index < 0: return "Этого бойца нет в вашем отряде."
	var hero: Dictionary = game.heroes[index]
	var occupation: String = game.occupation(id)
	if not hero.alive or occupation == "dead": return "Боец погиб (%s)." % hero.name
	if occupation == "apprentice": return "%s занят у верстака." % hero.name
	if not hero.hired: return "Сначала наймите бойца в отряд."
	if occupation in ["battle", "expedition"]: return "%s уже в походе." % hero.name
	return ""

static func available_ids(game) -> Array:
	var ids := []
	for hero in game.heroes:
		if member_reason(game, hero.character_id).is_empty(): ids.append(hero.character_id)
	return ids

static func roster(game, group_index: int, roster_ids: Array = [], purpose: String = "gather") -> Array:
	if group_index == -1:
		if purpose in [Recon.SCOUT, Recon.RESCUE]: return roster_ids.duplicate()
		return game.alive_party().map(func(index): return str(game.heroes[index].character_id))
	if group_index < 0 or group_index >= game.groups.size(): return []
	return game.groups[group_index].member_ids.filter(func(id): return game.character(id).alive)

static func selection_reason(game, roster_ids: Array) -> String:
	if roster_ids.is_empty(): return "Выберите хотя бы одного свободного бойца."
	var seen := {}
	for id in roster_ids:
		if not id is String or seen.has(id): return "Проверьте состав отряда. Каждый боец может выйти только один раз."
		seen[id] = true
		var unavailable := member_reason(game, id)
		if not unavailable.is_empty(): return unavailable
	return ""

static func reason(game, zone_index: int, group_index: int, rations: int, drinks: int, meds: int, purpose: String,
		road_id: String = "", roster_ids: Array = [], question: String = "", entry: String = "pier") -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.phase == 0: return "Нужна лицензия гильдии. Загляните в письма и поручения."
	if game.phase >= 3: return "Дальние походы сейчас закрыты."
	if zone_index < 0 or zone_index >= game.ZONES.size(): return "Неизвестный маршрут."
	if group_index < -1 or group_index >= game.groups.size(): return "Неизвестная группа."
	var crossing := purpose in [Recon.SCOUT, Recon.RESCUE]
	if purpose == "delivery":
		var reason: String = game.Story.delivery_reason(game,zone_index,group_index,rations,drinks,meds)
		if not reason.is_empty(): return reason
		if road_id != "": return "Дорога недоступна."
	elif game.story.step in ["dispatch","voyage","home"]: return "Сначала завершите рейс в Тилис."
	elif crossing:
		var blocked := Recon.route_reason(game, purpose, zone_index, road_id, question, entry)
		if not blocked.is_empty(): return blocked
	elif purpose not in ["gather", "personal", "defend", "reclaim"]: return "Неизвестная цель."
	elif road_id != "" and (road_id not in game.Region.ROAD_IDS or zone_index != 0 or purpose != "gather"):
		return "Дорога недоступна."
	if purpose == "reclaim":
		if game.zones[zone_index].control != "occupied": return "Зона не находится под временной оккупацией."
	elif game.zones[zone_index].control != "friendly": return "Доступ к зоне закрыт."
	if purpose in ["defend", "reclaim"] and game.phase != 2: return "Эта операция пока недоступна."
	if purpose == "personal":
		if not game.party_unlocked: return "Личное поручение ещё не получено."
		if group_index != -1: return "Личное поручение может выполнить только свой отряд."
		if game.personal_done: return "Личное поручение уже выполнено."
		if zone_index != 0: return "Гонца нужно искать на Степном тракте."
	if group_index == -1:
		if not game.party_unlocked: return "Свой отряд ещё не открыт. Выберите готовую группу."
		if game.alive_party().is_empty(): return "Сначала наймите бойца в свой отряд."
		if crossing:
			var invalid := selection_reason(game, roster_ids)
			if not invalid.is_empty(): return invalid
		elif not game.own_expedition().is_empty(): return "Свой отряд уже в походе."
	else:
		var group: Dictionary = game.groups[group_index]
		if Supply.busy(game,group_index): return "Эта группа сопровождает обоз."
		if int(group.members) <= 0: return "В группе не осталось бойцов."
		if game.reputation < int(group.rep): return "Для группы нужна известность %d (сейчас %d)." % [group.rep, game.reputation]
		for active in game.expeditions:
			if int(active.group) == group_index: return "Эта группа уже в походе."
		if crossing:
			var members := roster(game, group_index)
			if members.is_empty(): return "В группе не осталось бойцов."
			if not roster_ids.is_empty() and roster_ids != members: return "Наёмная группа выходит целиком."
			for id in members:
				if not game.character_available(id): return "%s сейчас недоступен." % game.character(id).name
	if mini(rations, mini(drinks, meds)) < 0: return "Припасы не могут быть отрицательными."
	if rations + drinks + meds > 32: return "Груз превышает вместимость: 32 места."
	if game.food < rations: return "На складе не хватает еды."
	if game.water < drinks: return "На складе не хватает воды."
	if game.medicine < meds: return "На складе не хватает лекарств."
	var cost := fee(game, group_index)
	if game.gold < cost: return "Контракт стоит %d золота (сейчас %d)." % [cost, game.gold]
	return ""
