extends SceneTree

const State = preload("res://tests/helpers/equipped_workshop.gd")
const MarketVisit = preload("res://tests/helpers/market_visit.gd")
var failures: int = 0
var checks: int = 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func _initialize() -> void:
	call_deferred("run")

func prepared():
	var state = State.new()
	state.phase = 1
	state.party_unlocked = true
	state.gold = 500
	state.reputation = 12
	for i in 3: state.heroes[i].hired = true
	return state

func decide_all(state) -> void:
	for expedition in state.expeditions.duplicate():
		if expedition.event.is_empty(): continue
		var choice: String = "pass"
		match str(expedition.event.kind):
			"battle": choice = "careful"
			"cart": choice = "salvage"
		state.resolve_event(int(expedition.id), choice)

func complete_trips(state) -> void:
	var guard: int = 0
	while (not state.expeditions.is_empty() or not state.work.is_empty()) and guard < 400:
		if state.has_event(): decide_all(state)
		elif not state.work.is_empty(): state.continue_work()
		else: state.wait_hours(6)
		guard += 1
	check(guard < 400, "Expeditions and interrupted work can finish without deadlock")

func earn(state, target: int) -> void:
	var guard: int = 0
	while state.reputation < target and guard < 100:
		var kind: int = int(state.orders[0].kind)
		var recipe: Dictionary = State.RECIPES[kind]
		if not MarketVisit.stock(state,"iron",recipe.iron): break
		if not MarketVisit.stock(state,"wood",recipe.wood): break
		state.craft(kind, 0)
		state.sell(state.next_id - 1, true)
		guard += 1
	check(state.reputation >= target, "Trade can fund reputation progression without debug grants")

func test_economy() -> void:
	var state = State.new()
	state.craft(0, 0)
	check(state.hours == 11 and state.iron == 9 and state.wood == 9 and state.items.size() == 1, "Crafting consumes materials and exactly three hours")
	state.sell(1, true)
	check(state.gold == 186 and state.reputation == 2 and state.hours == 12, "Order grants money and reputation after one hour")
	state.sell(1, true)
	check(state.gold == 186 and state.hours == 12, "Cannot sell one item twice")
	state.buy("invalid")
	check(state.gold == 186 and state.wood == 9, "Invalid resource cannot consume money or create wood")
	state.craft(-1, 0)
	state.craft(0, 2)
	check(state.hours == 12 and state.items.is_empty(), "Invalid and locked recipes have no effect")
	state.depart(0, 0)
	check(state.expeditions.is_empty(), "Expeditions are locked before the license")
	state.gold = 0
	state.buy("iron")
	check(state.gold == 0 and state.iron == 9, "Insufficient gold cannot buy goods")
	state.hours = int(state.orders[0].due)
	state.wait_hours(1)
	check(state.reputation == 0, "Expired order applies its penalty")

func test_time_and_save() -> void:
	var state = prepared()
	state.craft(0, 0)
	state.equip(0, 1)
	state.depart(0)
	var expedition: Dictionary = state.expeditions[0]
	expedition.next_event = 1
	var start: int = state.hours
	var iron_before: int = state.iron
	state.craft(0, 0)
	check(state.has_event() and state.hours == start + 1 and int(state.work.remaining) == 2, "A road event interrupts a long action at the exact hour")
	check(state.items.size() == 1 and state.iron == iron_before - 3, "Paused crafting reserves materials but does not finish early")
	state.wait_hours(24)
	check(state.hours == start + 1, "An unresolved event prevents time from advancing")
	var copy = State.new()
	var serialized = JSON.parse_string(JSON.stringify(state.export_data()))
	check(copy.import_data(serialized), "Paused event and action round-trip through JSON")
	check(copy.has_event() and int(copy.work.remaining) == 2, "Save preserves pending decision and remaining work")
	decide_all(copy)
	copy.continue_work()
	check(copy.items.size() == 2 and copy.iron == state.iron, "Resumed craft completes once without consuming materials again")
	copy.equip(0, -1)
	check(int(copy.heroes[0].item) == 1, "Equipment remains locked while the party is away")
	var before: int = copy.hours
	copy.retarget(int(copy.expeditions[0].id), 1)
	check(int(copy.expeditions[0].zone) == 1 and copy.hours == before, "Own party can change the destination between events")
	check(copy.save_game("user://campaign_smoke.json"), "Atomic save writes successfully")
	check(copy.save_game("user://campaign_smoke.json"), "Atomic save replaces an existing save successfully")
	var disk = State.new()
	check(disk.load_game("user://campaign_smoke.json") and disk.hours == copy.hours, "Save can be read from disk")
	DirAccess.remove_absolute("user://campaign_smoke.json")
	var bad: Dictionary = copy.export_data()
	bad.erase("heroes")
	check(not disk.import_data(bad), "Incomplete save is rejected before changing state")
	check(not disk.import_data({"version": 1}), "Legacy save is never mistaken for a new campaign")

func test_groups_and_logistics() -> void:
	var state = prepared()
	state.depart(0, 0)
	var id: int = int(state.expeditions[0].id)
	state.retarget(id, 1)
	check(int(state.expeditions[0].zone) == 0, "Low-trust group keeps control of its route")
	state.groups[0].trust = 2
	state.retarget(id, 1)
	check(int(state.expeditions[0].zone) == 1 and state.control_level(state.expeditions[0]) == 1, "Trust two unlocks route and cargo control")
	state.groups[0].trust = 4
	check(state.control_level(state.expeditions[0]) == 2, "Trust four unlocks event choices")
	state.groups[0].trust = 6
	var expedition: Dictionary = state.expeditions[0]
	expedition.event = {"kind": "battle", "title": "Test", "body": "Test", "enemy": 100}
	state.resolve_event(id, "attack")
	check(state.has_event() and int(state.groups[0].members) == 3, "Even trusted mercenaries refuse a suicidal battle")
	state.resolve_event(id, "avoid")
	complete_trips(state)
	check(state.completed == 0, "Returning without victory grants no completion")
	var capacity = prepared()
	capacity.depart(0, -1, 16, 16, 1)
	check(capacity.expeditions.is_empty(), "Cannot pack above the shared cargo capacity")
	capacity.depart(0, -1, 16, 16, 0)
	var packed: Dictionary = capacity.expeditions[0]
	check(capacity.add_cargo(packed, "iron", 5) == 0 and capacity.capacity_used(packed) == 32, "Loot cannot overflow supply capacity")
	capacity.discard(int(packed.id), "food", 4)
	check(capacity.add_cargo(packed, "iron", 5) == 4 and capacity.capacity_used(packed) == 32, "Discarding supplies frees exactly that much room for loot")
	packed.event = {"kind": "well", "title": "Test", "body": "Test"}
	var old_gold: int = capacity.gold
	capacity.resolve_event(int(packed.id), "refill")
	check(capacity.has_event() and capacity.gold == old_gold, "Refill requires both space and payment")
	capacity.discard(int(packed.id), "water", 8)
	capacity.resolve_event(int(packed.id), "refill")
	check(capacity.gold == old_gold - 10 and not capacity.has_event(), "A point of interest can replenish supplies")
	var starving = prepared()
	starving.craft(0, 0)
	starving.equip(2, 1)
	starving.depart(2, -1, 0, 0, 0)
	var hungry: Dictionary = starving.expeditions[0]
	hungry.next_event = 100
	starving.wait_hours(11)
	check(not starving.heroes[2].alive and starving.item_by_id(1).is_empty(), "Starvation permanently kills a hero and destroys equipped items")
	check(starving.expedition_power(hungry) < starving.party_power(), "Hunger and thirst weaken surviving fighters")
	var multiple = prepared()
	multiple.food = 40
	multiple.water = 40
	multiple.depart(0, 0)
	multiple.depart(1, 1)
	check(multiple.expeditions.size() == 2, "Different groups can operate simultaneously")
	complete_trips(multiple)
	check(multiple.completed == 2 and int(multiple.groups[0].trust) == 1 and int(multiple.groups[1].trust) == 1, "Independent groups finish autonomously and gain their own trust")

func test_combat_and_front() -> void:
	var state = prepared()
	state.depart(2, -1, 8, 8, 0)
	var expedition: Dictionary = state.expeditions[0]
	expedition.event = {"kind": "battle", "title": "Test", "body": "Test", "enemy": 100}
	state.resolve_event(int(expedition.id), "attack")
	check(not state.heroes[2].alive, "Battle defeat without medicine can permanently kill a hero")
	var medic = prepared()
	medic.depart(0, -1, 8, 8, 1)
	var wounded: Dictionary = medic.expeditions[0]
	wounded.event = {"kind": "battle", "title": "Test", "body": "Test", "enemy": 100}
	medic.resolve_event(int(wounded.id), "attack")
	check(medic.alive_party().size() == 3 and int(wounded.medicine) == 0 and wounded.returning, "Medicine prevents a battle casualty once and sends survivors home")
	var strong = prepared()
	for index in 3:
		strong.craft(0, 0)
		strong.equip(index, strong.next_id - 1)
	strong.depart(0)
	complete_trips(strong)
	var power: int = int(strong.item_by_id(1).power)
	strong.depart(0)
	complete_trips(strong)
	check(int(strong.item_by_id(1).power) == power and strong.item_by_id(1).trait == "Страж тракта", "Repeated feats preserve weapon history without stacking the same bonus")
	strong.equip(0, -1)
	strong.equip(1, 1)
	check(strong.item_by_id(1).trait == "Страж тракта", "Weapon history follows the weapon when transferred")
	var front = prepared()
	front.phase = 2
	front.war_start = front.hours
	front.supply_zone(2)
	check(int(front.zones[2].delay) == 12 and front.iron == 9 and front.food == 12, "A supply convoy delays its selected zone and consumes stock")
	front.hours = front.war_start + 47
	front.wait_hours(1)
	check(front.zones[2].control == "occupied", "A delayed zone eventually falls to occupation")
	front.groups[1].trust = 0
	front.food = 20
	front.water = 20
	front.depart(2, 1, 8, 8, 1, "reclaim")
	complete_trips(front)
	check(front.zones[2].control == "friendly" and int(front.zones[2].delay) == 24, "A successful counterattack restores control before final loss")
	front.hours = front.war_start + 89
	front.wait_hours(1)
	check(front.zones[2].control == "lost", "A zone is permanently lost despite all countermeasures at its final deadline")
	front.depart(2, 1, 1, 1, 0, "reclaim")
	check(front.expeditions.is_empty(), "A permanently lost zone cannot be reclaimed")
	var closing = prepared()
	closing.phase = 2
	closing.war_start = closing.hours - 35
	closing.depart(2, 0)
	check(closing.expeditions.size() == 1 and closing.expeditions[0].returning, "Occupation recalls a gathering expedition before it can harvest a closed zone")

func test_full_campaign():
	var state = State.new()
	earn(state, 4)
	preload("res://tests/helpers/story_start.gd").prepare_license(state)
	state.unlock_expeditions()
	check(state.phase == 1, "Trade unlocks the expedition phase")
	state.depart(0, 0)
	complete_trips(state)
	earn(state, 12)
	state.unlock_party()
	for index in 3:
		state.recruit(index)
		MarketVisit.stock(state,"iron",3)
		MarketVisit.stock(state,"wood",1)
		state.craft(0, 0)
		state.equip(index, state.next_id - 1)
	check(state.alive_party().size() == 3, "Trade funds a complete, equipped permanent party")
	state.depart(0, 0, 1, 1, 0, "personal")
	check(state.expeditions.is_empty(), "A private quest rejects temporary groups")
	state.depart(0, -1, 5, 5, 1, "personal")
	complete_trips(state)
	check(state.personal_done and state.completed >= 2, "Own party rescues the mayor's messenger")
	preload("res://tests/helpers/story_routes.gd").finish_journeys(state)
	state.start_war()
	check(state.phase == 2 and state.war_start == state.hours, "War begins only after completing the peaceful progression")
	var guard: int = 0
	while state.phase == 2 and guard < 10:
		state.wait_hours(24)
		guard += 1
	check(state.phase == 3, "Calendar pressure leads to siege even without player intervention")
	for index in 3: state.siege_action("evacuate")
	check(state.siege_round == 3 and state.evacuation == 36 and state.mayor_safe, "Three siege decisions prepare the evacuation and rescue the mayor")
	var snapshot: Dictionary = state.export_data()
	state.escape("river")
	check(state.phase == 4 and state.ending.saved >= 71 and state.ending.mayor, "The short campaign reaches a recorded ending with survivors")
	var alternative = State.new()
	alternative.import_data(snapshot)
	alternative.escape("pass")
	check(int(alternative.ending.gold) > int(state.ending.gold) and int(alternative.ending.saved) < int(state.ending.saved), "Evacuation route changes saved wealth and people")
	var completed_hours: int = state.hours
	state.craft(0, 0)
	state.wait_hours(24)
	check(state.hours == completed_hours, "Completed campaign cannot continue spending time")
	return state

func find_button(node: Node, prefix: String) -> Button:
	if node is Button and str(node.text).begins_with(prefix): return node
	for child in node.get_children():
		var found := find_button(child, prefix)
		if found: return found
	return null

func mouse_event(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event

func test_interface(ui) -> void:
	ui.game = State.new()
	preload("res://tests/helpers/story_start.gd").house(ui.game)
	var start_hour: int = ui.game.hours
	ui.navigate_room("workshop")
	await process_frame
	ui.world_view.player.spawn(Vector3(-4,0.12,1.0),0)
	ui.world_view.player.move_input(Vector2(0,-1))
	for frame in 10: await physics_frame
	ui.world_view.player.clear_move_input()
	ui.world_view.player.look(Vector2(0,200))
	var interact_event := InputEventKey.new()
	interact_event.keycode = KEY_E
	interact_event.pressed = true
	ui._input(interact_event)
	await process_frame
	check(ui.scene == "bench" and ui.bench != null, "Walking to the workbench and pressing E opens crafting")
	var bench = ui.bench
	var scale: Vector2 = bench.size/Vector2(1280,720)
	for index in 3:
		bench._gui_input(mouse_event(bench.tray(index).get_center()*scale,true))
		bench._gui_input(mouse_event(bench.slot(index).get_center()*scale,false))
	check(bench.stage == "forge", "Dragging three components into their matching outlines assembles the item")
	for index in 3:
		for hit in 2: bench._gui_input(mouse_event(bench.hit_position(index)*scale,true))
	check(bench.stage == "polish", "Hammering the actual marks starts surface finishing")
	var first_patch: Vector2 = bench.patches[0]
	bench._gui_input(mouse_event(first_patch*scale,true))
	for position in bench.patches.duplicate():
		var motion := InputEventMouseMotion.new()
		motion.position = position*scale
		bench._gui_input(motion)
	check(bench.stage == "ready", "Holding and moving the tool over the marks polishes the item")
	bench._gui_input(mouse_event(Vector2(650,590)*scale,true))
	check(ui.game.items.size() == 1 and ui.game.hours == start_hour + 3, "Taking a manually crafted item invokes the timed economic action")
	check(bench.stage == "assembly" and not bench.placed.any(func(value): return value), "Taking the item clears the bench for another craft")
	root.push_input(mouse_event(Vector2(70,684)*ui.size/Vector2(1280,720),true),true)
	await process_frame
	root.push_input(mouse_event(Vector2(70,684)*ui.size/Vector2(1280,720),false),true)
	check(ui.scene == "workshop", "Native mouse events reach the back control through the crafting surface")
	ui.navigate_room("shop")
	ui.trigger("orders")
	await process_frame
	var order := find_button(ui, "Передать Меч")
	check(order != null, "The physical order board exposes delivery for the matching item")
	if order: order.pressed.emit()
	check(ui.game.gold == 186 and ui.game.reputation == 2, "Delivery button completes the actual order")
	ui.game = prepared()
	ui.game.depart(0)
	ui.game.wait_hours(2)
	ui.open_ledger(5)
	await process_frame
	var pass_event := find_button(ui, "Пройти мимо")
	if not pass_event: pass_event = find_button(ui, "Продолжить без пополнения")
	check(pass_event != null and ui.game.has_event(), "Road decision is reachable in the actual interface")
	if pass_event: pass_event.pressed.emit()
	check(not ui.game.has_event(), "Road decision button resolves the event")

func run() -> void:
	test_economy()
	test_time_and_save()
	test_groups_and_logistics()
	test_combat_and_front()
	var finale = test_full_campaign()
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	ui.save_enabled = false
	await test_interface(ui)
	for state in [State.new(), prepared(), finale]:
		ui.game = state
		for index in 7:
			ui.navigate(index)
			await process_frame
	ui.queue_free()
	await process_frame
	print("CAMPAIGN SMOKE: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
