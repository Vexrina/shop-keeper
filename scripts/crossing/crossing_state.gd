extends RefCounted

const TRAVELLERS := ["son", "passenger_a", "passenger_b"]
const STAGES := ["offer", "waiting", "ready", "away", "returned"]

static func initial() -> Dictionary:
	return {
		"contract": {
			"stage": "offer", "first_shield": {}, "second_shield": {},
			"deposit": 0, "medicine_given": false, "repaired": false, "mission": {}, "result": {}
		},
		"intel": {"landing": false, "patrol": false, "guide": false, "last_place": "", "people": 0},
		"captains": {}
	}

static func outcome(rescued: Array) -> String:
	if rescued.is_empty(): return "none"
	return "full" if rescued.size() == TRAVELLERS.size() else "partial"

static func valid_result(result: Dictionary) -> bool:
	if not result.get("result_id") is String or result.result_id.is_empty(): return false
	var trip_id: String = result.result_id.get_slice("/",1)
	if not trip_id.is_valid_int() or int(trip_id) <= 0 or result.result_id != "trip/%d/1" % int(trip_id): return false
	if not result.get("rescued") is Array or not result.get("tools") is bool: return false
	if not result.get("departed") is bool: return false
	if not result.departed and (not result.rescued.is_empty() or result.tools): return false
	var seen := {}
	for id in result.rescued:
		if id not in TRAVELLERS or seen.has(id): return false
		seen[id] = true
	if not result.get("losses",[]) is Array or not result.get("shield_events",[]) is Array: return false
	for id in result.get("losses",[]):
		if not id is String or id in TRAVELLERS or seen.has(id): return false
		seen[id] = true
	for event in result.get("shield_events",[]):
		if not event is Dictionary or not event.get("id") is String or not _whole(event.get("round")) or event.round < 1: return false
		match event.get("kind"):
			"cover":
				if not event.get("target_id") is String or not _whole(event.get("damage")) or event.damage < 1: return false
			"light":
				if not _whole(event.get("cell")) or event.cell < 0: return false
			_: return false
	return true

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(value) and value == int(value)

static func valid_intel(intel: Variant) -> bool:
	if not intel is Dictionary: return false
	var people = intel.get("people")
	if not _whole(people): return false
	if int(people) not in [0, TRAVELLERS.size()]: return false
	for flag in ["landing", "patrol", "guide"]:
		if not intel.get(flag) is bool: return false
	if intel.guide and not intel.landing: return false
	return intel.get("last_place") in ["", "shop", "quarry", "woodlot", "crossing"]

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.get("contract") is Dictionary: return false
	if not valid_intel(data.get("intel")) or not data.get("captains") is Dictionary: return false
	var contract: Dictionary = data.contract
	if contract.get("stage") not in STAGES: return false
	if not contract.get("first_shield") is Dictionary or not contract.get("second_shield") is Dictionary: return false
	if not contract.get("medicine_given") is bool or not contract.get("repaired") is bool: return false
	var deposit = contract.get("deposit")
	if not _whole(deposit) or deposit < 0: return false
	if not contract.get("result") is Dictionary: return false
	if not contract.get("mission") is Dictionary: return false
	if contract.stage in ["away","returned"]:
		if not _whole(contract.mission.get("id")) or contract.mission.id < 1: return false
		if not contract.mission.get("roster") is Array or contract.mission.roster.is_empty(): return false
	elif not contract.mission.is_empty(): return false
	if contract.stage == "returned":
		if not valid_result(contract.result): return false
		if contract.result.result_id != "trip/%d/1" % contract.mission.id: return false
	elif not contract.result.is_empty() or contract.medicine_given or contract.repaired:
		return false
	return true
