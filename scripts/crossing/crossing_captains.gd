extends RefCounted

const Characters = preload("res://scripts/npc/character_catalog.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")
const Tactical = preload("res://scripts/battle/tactical_rules.gd")
const MAX_TRUST := 6
const THRESHOLD := 6
const DEFAULT_RETREAT := "careful"
const RETREATS := {
	"careful": {"name": "Беречь людей", "loss_limit": 1, "hp_percent": 50},
	"hold": {"name": "Удерживать проход", "loss_limit": 2, "hp_percent": 25}
}

static func _mode(captain_id: String, trust: int) -> String:
	return "manual" if captain_id.is_empty() or trust >= THRESHOLD else "auto"

static func retreat_text(retreat: String) -> String:
	if not RETREATS.has(retreat): return "Выберите условие отхода."
	var rule: Dictionary = RETREATS[retreat]
	var losses := "одного бойца" if rule.loss_limit == 1 else "двух бойцов"
	return "%s. Отход при потере %s или когда у отряда остаётся не более %d%% начального здоровья." % [
		rule.name, losses, rule.hp_percent]

static func should_retreat(command: Dictionary, losses: int, hp: int, initial_hp: int) -> bool:
	return command.mode == "auto" and (losses >= command.loss_limit or hp * 100 <= initial_hp * command.hp_percent)

static func _reasons(profile: Dictionary) -> Array:
	var reasons := ["При знакомстве — доверие группы (%d)." % profile.initial_trust]
	for deed in profile.history:
		reasons.append("+1 за обещанные припасы. Разведка №%d, %s." % [deed.trip_id, Region.road(deed.road_id).name])
	return reasons

static func _unavailable(game, id: String) -> String:
	var name: String = game.character(id).get("name", id)
	match game.occupation(id):
		"dead": return "Отряд потерял бойца — %s." % name
		"expedition": return "%s в походе." % name
		"battle": return "%s в бою." % name
		"apprentice": return "%s у верстака." % name
	return "Боец %s сейчас недоступен." % name

static func preview(game, group_index: int, retreat: String = DEFAULT_RETREAT) -> Dictionary:
	var card := {
		"captain_id": "", "name": "", "trust": 0, "threshold": THRESHOLD, "reasons": [],
		"mode": "", "reason": "", "blocked": "", "replacement": "", "promise": "",
		"retreat": retreat, "retreat_text": retreat_text(retreat)
	}
	if not RETREATS.has(retreat):
		card.blocked = card.retreat_text
	elif group_index == -1:
		card.mode = "manual"
		card.reason = "Свой отряд вы ведёте вручную."
	elif group_index < 0 or group_index >= Characters.GROUP_IDS.size():
		card.blocked = "Неизвестная группа."
	else:
		var unavailable := PackedStringArray()
		for id in Characters.GROUP_IDS[group_index]:
			if game.character_available(id):
				card.captain_id = id
				break
			unavailable.append(_unavailable(game, id))
		if card.captain_id.is_empty():
			card.blocked = "Нет свободного капитана. " + " ".join(unavailable)
			return card
		card.name = game.character(card.captain_id).name
		if not unavailable.is_empty():
			card.replacement = " ".join(unavailable) + " Командует %s." % card.name
		var profile: Dictionary = game.crossing.captains.get(card.captain_id, {})
		if profile.is_empty():
			if not _trust(game.groups[group_index].trust):
				card.blocked = "Неверное доверие группы."
				return card
			profile = _initial(card.captain_id, int(game.groups[group_index].trust))
		card.trust = int(profile.trust)
		card.reasons = _reasons(profile)
		card.mode = _mode(card.captain_id, card.trust)
		if card.mode == "auto":
			card.reason = "Доверие %d из %d. Бой ведёт капитан. Для ручного управления нужно %d." % [card.trust, MAX_TRUST, THRESHOLD]
		else:
			card.reason = "Доверие %d из %d. Капитан передаёт вам командование." % [card.trust, MAX_TRUST]
		if card.trust < MAX_TRUST:
			card.promise = "+1 после оплаченной разведки до переправы с едой и водой на весь путь туда и обратно."
	if card.mode == "manual": card.retreat_text = "Вы решаете, когда отойти."
	return card

static func _initial(id: String, trust: int) -> Dictionary:
	return {"captain_id": id, "initial_trust": trust, "trust": trust, "history": []}

static func meet(game, group_index: int) -> bool:
	return _introduce(game, preview(game, group_index))

static func _introduce(game, card: Dictionary) -> bool:
	if game.crossing.contract.stage != "ready" or not card.blocked.is_empty(): return false
	if card.captain_id != "" and not game.crossing.captains.has(card.captain_id):
		game.crossing.captains[card.captain_id] = _initial(card.captain_id, card.trust)
	return true

static func _command(trip_id: int, captain_id: String, trust: int, purpose: String, road_id: String,
		fee: int, rations: int, drinks: int, retreat: String, medicine: int) -> Dictionary:
	var rule: Dictionary = RETREATS[retreat]
	var result := {
		"trip_id": trip_id, "captain_id": captain_id, "trust": trust, "mode": _mode(captain_id, trust),
		"purpose": purpose, "road_id": road_id, "fee": fee, "rations": rations, "drinks": drinks, "medicine": medicine,
		"retreat": retreat, "loss_limit": rule.loss_limit, "hp_percent": rule.hp_percent
	}
	result.make_read_only()
	return result

static func _matches(candidate: Variant, expected: Dictionary) -> bool:
	if not candidate is Dictionary or candidate.size() != expected.size(): return false
	for key in expected:
		if expected[key] is int:
			if not Tactical.integral(candidate.get(key)): return false
		elif not candidate.get(key) is String: return false
		if candidate.get(key) != expected[key]: return false
	return true

# После DepartureRules.reason, до списания припасов и платы.
static func order(game, group_index: int, purpose: String, road_id: String, rations: int, drinks: int,
		retreat: String = DEFAULT_RETREAT, proposed: Variant = null, medicine: int = 0) -> Dictionary:
	if purpose not in [Region.SCOUT, Region.RESCUE] or road_id not in Region.ROAD_IDS: return {}
	if not _pack(rations, drinks) or rations > game.food or drinks > game.water: return {}
	if medicine < 0 or medicine > game.medicine or medicine + rations + drinks > 32: return {}
	if not valid_save(game): return {}
	var card := preview(game, group_index, retreat)
	if not card.blocked.is_empty(): return {}
	var fee := 0
	if group_index != -1:
		var group: Dictionary = game.groups[group_index]
		if group.member_ids != Characters.GROUP_IDS[group_index] or not Tactical.integral(group.fee): return {}
		for id in group.member_ids:
			if game.character(id).alive and not game.character_available(id): return {}
		fee = int(group.fee)
		if fee <= 0 or game.gold < fee: return {}
	var command := _command(game.next_expedition, card.captain_id, card.trust, purpose, road_id, fee, rations, drinks, retreat, medicine)
	if proposed != null and not _matches(proposed, command): return {}
	if not _introduce(game, card): return {}
	return command

static func _trust(value: Variant) -> bool:
	return Tactical.integral(value) and value >= 0 and value <= MAX_TRUST

static func _pack(rations: Variant, drinks: Variant) -> bool:
	if not Tactical.integral(rations) or not Tactical.integral(drinks): return false
	return rations >= 0 and rations <= 32 and drinks >= 0 and drinks <= 32 - rations

static func _valid_profiles(profiles: Variant, next_id: int, rewarded: Dictionary) -> bool:
	if not profiles is Dictionary: return false
	for id in profiles:
		if not id is String or not Characters.GROUP_IDS.any(func(ids): return id in ids): return false
		var profile = profiles[id]
		if not profile is Dictionary or profile.size() != 4: return false
		if not profile.get("captain_id") is String or profile.captain_id != id: return false
		if not _trust(profile.get("initial_trust")) or not _trust(profile.get("trust")): return false
		if not profile.get("history") is Array or profile.initial_trust + profile.history.size() != profile.trust: return false
		var previous := 0
		for deed in profile.history:
			if not deed is Dictionary or deed.size() != 3 or not deed.get("reason") is String: return false
			if deed.reason != "scout_provisions": return false
			if deed.get("road_id") not in Region.ROAD_IDS: return false
			if not Tactical.integral(deed.get("trip_id")) or deed.trip_id <= previous or deed.trip_id >= next_id: return false
			previous = int(deed.trip_id)
			if rewarded.has(previous): return false
			rewarded[previous] = true
	return true

static func _valid_trip(data, trip: Dictionary) -> bool:
	if not Tactical.integral(trip.get("id")) or trip.id <= 0 or trip.id >= data.next_expedition: return false
	if not Tactical.integral(trip.get("group")) or trip.group < -1 or trip.group >= Characters.GROUP_IDS.size(): return false
	if not trip.get("roster_ids") is Array or trip.roster_ids.is_empty() or trip.get("road_id") not in Region.ROAD_IDS: return false
	var command = trip.get("order")
	if not command is Dictionary or not RETREATS.has(command.get("retreat")): return false
	if not _pack(command.get("rations"), command.get("drinks")): return false
	if not Tactical.integral(command.get("medicine")) or command.medicine < 0 or command.medicine + command.rations + command.drinks > 32: return false
	var captain_id := ""
	var trust := 0
	var fee := 0
	if trip.group == -1:
		for id in trip.roster_ids:
			if id not in Characters.HERO_IDS: return false
	else:
		var index := int(trip.group)
		if not data.get("groups") is Array or index >= data.groups.size() or not data.groups[index] is Dictionary: return false
		var group: Dictionary = data.groups[index]
		if not group.get("member_ids") is Array or group.member_ids != Characters.GROUP_IDS[index]: return false
		if not data.get("characters") is Dictionary: return false
		if not Tactical.integral(group.get("fee")) or group.fee <= 0: return false
		fee = int(group.fee)
		# На обратном пути в исходном составе остаются и павшие, включая капитана.
		var roster := []
		for id in Characters.GROUP_IDS[index]:
			var person = data.characters.get(id)
			if not person is Dictionary or not person.get("id") is String or person.id != id or not person.get("alive") is bool: return false
			if person.alive or id in trip.roster_ids: roster.append(id)
		if roster != trip.roster_ids: return false
		captain_id = roster.front()
		if not data.crossing.captains.has(captain_id): return false
		trust = int(data.crossing.captains[captain_id].trust)
	return _matches(command, _command(int(trip.id), captain_id, trust, trip.purpose, trip.road_id,
		fee, int(command.rations), int(command.drinks), command.retreat, int(command.medicine)))

static func valid_save(data) -> bool:
	if not data.get("crossing") is Dictionary or not Tactical.integral(data.get("next_expedition")): return false
	if not data.get("expeditions") is Array or not data.crossing.get("contract") is Dictionary: return false
	var rewarded := {}
	if not _valid_profiles(data.crossing.get("captains"), int(data.next_expedition), rewarded): return false
	if not data.crossing.captains.is_empty() and data.crossing.contract.get("stage") not in ["ready", "away", "returned"]: return false
	for trip in data.expeditions:
		if not trip is Dictionary or not Tactical.integral(trip.get("id")) or rewarded.has(int(trip.id)): return false
		if trip.get("purpose") in [Region.SCOUT, Region.RESCUE]:
			if not _valid_trip(data, trip): return false
		elif trip.has("order"): return false
	return true

static func freeze_orders(expeditions: Array) -> void:
	for trip in expeditions:
		if trip.purpose in [Region.SCOUT, Region.RESCUE]: trip.order.make_read_only()

static func reward(game, trip: Dictionary) -> String:
	if trip.get("purpose") != Region.SCOUT or not Tactical.integral(trip.get("id")): return ""
	if not is_same(game.expedition_by_id(int(trip.id)), trip) or not valid_save(game): return ""
	if trip.group == -1 or trip.finished or not trip.returning or trip.return_left != 0 or trip.step != 2: return ""
	var path := Region.itinerary(trip.road_id)
	var command: Dictionary = trip.order
	if trip.elapsed != path.total_hours or trip.hunger != 0 or trip.thirst != 0: return ""
	if mini(int(command.rations), int(command.drinks)) < path.provisions: return ""
	var person: Dictionary = game.character(command.captain_id)
	var profile: Dictionary = game.crossing.captains[command.captain_id]
	if not person.alive or profile.trust >= MAX_TRUST: return ""
	profile.history.append({"trip_id": int(trip.id), "road_id": trip.road_id, "reason": "scout_provisions"})
	profile.trust = int(profile.trust) + 1
	return "%s ценит, что вы сдержали обещание и выдали припасы на всю дорогу. Доверие +1 (%d из %d)." % [
		person.name, profile.trust, MAX_TRUST]
