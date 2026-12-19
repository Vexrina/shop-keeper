extends SceneTree
const State = preload("res://tests/helpers/equipped_workshop.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
var failures: int = 0
var checks: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func _initialize() -> void:
	var state = State.new()
	var original: String = state.current_customer().character_id
	state.craft(0, 0)
	state.sell(1, true)
	check(state.character(original).relationship == 2 and state.character("mira").relationship == 0, "Order improves only its customer's relationship")
	check(state.orders_completed == 1 and state.orders[0].kind == 1, "Finished orders rotate recipes without waiting another day")
	check(state.craft_reputation == 1 and state.trade_reputation == 1 and state.reputation == 2, "Craft, trade and fame have independent sources")
	state.craft(0, 0)
	check(state.craft_reputation == 1, "Repeating identical craft cannot farm mastery")
	var copy = State.new()
	check(copy.import_data(JSON.parse_string(JSON.stringify(state.export_data()))), "Current save round-trips")
	check(str(copy.visitor.character_id) == str(state.visitor.character_id) and int(copy.character(original).relationship) == 2, "Visitor and relationships persist")
	var old: Dictionary = state.export_data()
	old.version = 2
	for key in State.SOCIAL_KEYS: old.erase(key)
	old.groups[0].trust = 5
	old.groups[0].members = 2
	old.heroes[0].alive = false
	old.level = 3
	check(copy.import_data(old), "Version two save migrates")
	check(copy.level == 3 and copy.groups[0].trust == 5, "Migration preserves old quality and group trust")
	check(not copy.character_available("mira") and not copy.character_available("lina"), "Migrated casualties cannot shop")
	check(copy.character("runa").relationship == 0, "Group trust does not become personal friendship")
	state.phase = 1
	state.reputation = 8
	state.depart(0, 0)
	check(not state.character_available("runa"), "Deployed group members cannot visit")
	state.groups[0].trust = 4
	state.expeditions[0].next_event = 100
	state.craft(1, 0)
	var id: int = state.next_id - 1
	state.expeditions[0].next_event = 1
	var money: int = state.gold
	var relation: int = int(state.character(str(state.orders[0].character_id)).relationship)
	var customer_id: String = str(state.orders[0].character_id)
	state.sell(id, true)
	check(state.has_event() and not state.work.is_empty() and state.gold == money, "Road report suspends sale before reward")
	check(copy.import_data(JSON.parse_string(JSON.stringify(state.export_data()))), "Interrupted sale survives JSON reload")
	copy.expeditions[0].event = {}
	copy.continue_work()
	var paid: int = copy.gold
	copy.continue_work()
	check(paid > money and copy.gold == paid and copy.character(customer_id).relationship == relation + 2, "Resumed sale pays and improves relationship exactly once")
	check(copy.item_by_id(id).is_empty(), "Transferred item cannot be sold after reload")
	var malformed: Dictionary = copy.export_data()
	malformed.erase("visitor")
	var before: int = copy.hours
	check(not copy.import_data(malformed) and copy.hours == before, "Malformed social save is rejected before mutation")
	var death = State.new()
	death.heroes[1].hired = true
	var fame: int = death.reputation
	death.kill_member({"group":-1,"finished":false},"проверки")
	check(str(death.orders[0].character_id) != "borin" and death.reputation == fame,"A dead customer's order is replaced immediately without penalty")
	var legacy_dead: Dictionary = death.export_data()
	legacy_dead.version = 2
	for key in State.SOCIAL_KEYS + State.WORKSHOP_KEYS: legacy_dead.erase(key)
	check(copy.import_data(legacy_dead) and copy.character_available(str(copy.orders[0].character_id)),"Legacy order assigned to a dead resident is repaired on import")
	var trading = State.new()
	var visits: Dictionary = {}
	var repeated: bool = false
	for visit in 16:
		var customer: Dictionary = trading.current_customer()
		var person_id: String = str(customer.character_id)
		if visits.has(person_id): repeated = true
		visits[person_id] = true
		var kind: int = int(customer.kind)
		MarketVisit.stock(trading,"iron",State.RECIPES[kind].iron)
		MarketVisit.stock(trading,"wood",State.RECIPES[kind].wood)
		trading.craft(kind,0)
		trading.sell(trading.next_id-1)
	check(visits.size() >= 6 and repeated,"Different residents return through repeated real trade actions")
	check(trading.hours >= 48 and trading.gold > 0 and trading.craft_reputation == 3,"Several days of trade remain solvent and repeated work cannot farm craftsmanship")
	print("CUSTOMER RELATIONSHIPS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
