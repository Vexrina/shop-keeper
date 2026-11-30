extends RefCounted
## Shared contract validation. Empty reason means departure is allowed.

static func reason(game, zone_index: int, group_index: int, rations: int, drinks: int, meds: int, purpose: String) -> String:
	if not game.can_act(): return game.blocked_reason()
	if game.phase == 0: return "Нужна лицензия гильдии: известность 4 и 40 золота."
	if game.phase >= 3: return "Дальние походы сейчас закрыты."
	if zone_index < 0 or zone_index >= game.ZONES.size(): return "Неизвестный маршрут."
	if group_index < -1 or group_index >= game.groups.size(): return "Неизвестная группа."
	if purpose not in ["gather", "personal", "defend", "reclaim"]: return "Неизвестная цель."
	if purpose == "reclaim":
		if game.zones[zone_index].control != "occupied": return "Зона не находится под временной оккупацией."
	elif game.zones[zone_index].control != "friendly": return "Доступ к зоне закрыт."
	if purpose in ["defend", "reclaim"] and game.phase != 2: return "Эта операция пока недоступна."
	if purpose == "personal":
		if not game.party_unlocked: return "Личное поручение ещё не получено."
		if group_index != -1: return "Личное поручение может выполнить только свой отряд."
		if game.personal_done: return "Личное поручение уже выполнено."
		if zone_index != 0: return "Гонца нужно искать на Степном тракте."
	var fee: int = 0
	if group_index == -1:
		if not game.party_unlocked: return "Свой отряд ещё не открыт. Выберите готовую группу."
		if game.alive_party().is_empty(): return "Сначала наймите бойца в свой отряд."
		if not game.own_expedition().is_empty(): return "Свой отряд уже в походе."
	else:
		var group: Dictionary = game.groups[group_index]
		if int(group.members) <= 0: return "В группе не осталось бойцов."
		if game.reputation < int(group.rep): return "Для группы нужна известность %d (сейчас %d)." % [group.rep, game.reputation]
		for active in game.expeditions:
			if int(active.group) == group_index: return "Эта группа уже в походе."
		fee = int(group.fee)
	if mini(rations, mini(drinks, meds)) < 0: return "Припасы не могут быть отрицательными."
	if rations + drinks + meds > 32: return "Груз превышает вместимость: 32 места."
	if game.food < rations: return "На складе не хватает еды."
	if game.water < drinks: return "На складе не хватает воды."
	if game.medicine < meds: return "На складе не хватает лекарств."
	if game.gold < fee: return "Контракт стоит %d золота (сейчас %d)." % [fee, game.gold]
	return ""
