extends SceneTree
const Campaign = preload("res://scripts/campaign/campaign_state.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
const Rules = preload("res://scripts/npc/apprentice_rules.gd")
const ApprenticePanel = preload("res://scripts/npc/apprentice_panel.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func measure_orders(state) -> int:
	var swords := 0
	for i in 6:
		var recipe: Dictionary = state.RECIPES[int(state.orders[0].kind)]
		for key in ["iron","wood"]:
			MarketVisit.stock(state,key,recipe[key])
		var before := int(state.orders_completed)
		var kind := int(state.orders[0].kind)
		state.craft(kind,0)
		state.sell(state.next_id - 1,true)
		check(int(state.orders_completed) == before + 1,"Deliver order to measure future demand")
		if kind == 0: swords += 1
	return swords

func run() -> void:
	var state = Campaign.new()
	state.craft(0,0)
	state.sell(int(state.items.back().id),true)
	state.craft(1,0)
	var regular = Campaign.new()
	check(regular.import_data(JSON.parse_string(JSON.stringify(state.export_data()))),"Copy eligible campaign for baseline demand")
	Rules.specialize(state)
	var specialist = Campaign.new()
	check(specialist.import_data(JSON.parse_string(JSON.stringify(state.export_data()))),"Restore title for demand test")
	check(measure_orders(specialist) > measure_orders(regular),"Six completed orders show more sword demand with title")
	var poor = Campaign.new()
	check(poor.import_data(JSON.parse_string(JSON.stringify(state.export_data()))),"Restore worker candidate")
	poor.iron = 0
	var unchanged := JSON.stringify(poor.export_data())
	Rules.enqueue(poor,0)
	check(JSON.stringify(poor.export_data()) == unchanged,"Material shortage reserves nothing")
	check(state.production.specialization == "blades","Earn title through actual craft and order")
	var iron_before: int = state.iron
	Rules.enqueue(state,0)
	check(state.iron == iron_before - 3 and Rules.busy(state,"nim"),"Reserve stock and worker")
	Rules.enqueue(state,1)
	var copy: Dictionary = JSON.parse_string(JSON.stringify(state.production))
	check(Rules.valid(copy),"Validate JSON queue")
	var forged: Dictionary = copy.duplicate(true)
	forged.queue[0].reserved.gold = 30
	check(not Rules.valid(forged),"Reject forged reservation")
	check(state.occupation("nim") == "apprentice","Worker is unavailable to other roles")
	var room := Node3D.new()
	root.add_child(room)
	var actor = preload("res://scripts/npc/apprentice_actor.gd")
	actor.sync(room,state)
	actor.sync(room,state)
	check(room.get_child_count() == 1 and room.get_child(0).get_meta("character_id") == "nim","One permanent worker model despite refresh")
	var conflict: Dictionary = JSON.parse_string(JSON.stringify(state.export_data()))
	conflict.visitor.character_id = "nim"
	check(not Campaign.new().import_data(conflict),"Reject working visitor on import")
	conflict = JSON.parse_string(JSON.stringify(state.export_data()))
	conflict.heroes[4].hired = true
	check(not Campaign.new().import_data(conflict),"Reject recruited worker on import")
	var blocked_reason: String = state.craft_reason(0,0)
	check(not blocked_reason.is_empty(),"Shared weapon bench unavailable to master")
	var last: int = int(copy.queue.back().job_id)
	Rules.cancel(state,last)
	Rules.cancel(state,last)
	check(state.iron == iron_before - 3,"Refund once")
	var count: int = state.items.size()
	state.wait_hours(2)
	var resumed = Campaign.new()
	check(resumed.import_data(JSON.parse_string(JSON.stringify(state.export_data()))),"Restore reserve")
	resumed.wait_hours(3)
	check(resumed.items.size() == count + 1 and resumed.production.skill == 1,"One completed instance")
	actor.sync(room,resumed)
	check(room.get_child_count() == 0,"Worker leaves bench after final job")
	Rules.enqueue(resumed,1)
	resumed.wait_hours(4)
	check(resumed.items.back().affixes == ["polished"] and resumed.production.skill == 2,"Earn finish by skill")
	var panel := VBoxContainer.new()
	root.add_child(panel)
	ApprenticePanel.populate(panel,resumed,func(): pass)
	check(panel.get_child_count() == 3,"Bench panel gives two jobs")
	print("APPRENTICE SLICE: %d failures" % failures)
	quit(1 if failures else 0)
