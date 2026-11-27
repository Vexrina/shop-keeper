extends SceneTree

const State = preload("res://scripts/game_state.gd")
var failures: int = 0

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var state = State.new()
	state.craft(0, 0)
	check(state.items.size() == 1 and state.iron == 6 and state.wood == 6, "Craft consumes exact recipe materials")
	state.equip(0, 1)
	check(state.party_power() == 15 and state.available_items().is_empty(), "Equipped items leave warehouse and add party power")
	state.sell(1)
	check(state.items.size() == 1 and state.gold == 100, "Cannot sell equipped weapons")
	state.depart(0)
	state.equip(0, -1)
	check(state.heroes[0].item == 1, "Equipment is locked during expedition")
	state.advance_day()
	check(state.completed == 1 and state.gold == 140 and state.residents == 2, "Expedition grants rewards")
	check(state.items[0].trait == "Гроза гоблинов" and state.items[0].power == 8, "Victory creates weapon history and stats")
	state.depart(0)
	state.advance_day()
	check(state.items[0].power == 8, "Repeated same title does not stack power")
	state.equip(0, -1)
	state.equip(1, 1)
	check(state.item_by_id(1).trait == "Гроза гоблинов", "Weapon history survives transfer")
	state.craft(0, 0)
	state.equip(0, 2)
	state.depart(2)
	state.advance_day()
	check(not state.expedition.is_empty(), "Three-day expedition does not complete early")
	state.advance_day()
	state.advance_day()
	check(state.item_by_id(1).trait == "Убийца драконов" and state.item_by_id(1).power == 11, "Stronger feat replaces previous bonus")
	check(state.completed == 3, "Full progression reaches dragon victory")
	var poor = State.new()
	poor.iron = 0
	poor.craft(0, 0)
	check(poor.items.is_empty(), "Cannot craft without materials")
	poor.gold = 0
	poor.buy("iron")
	check(poor.iron == 0 and poor.gold == 0, "Cannot buy without money")
	poor.craft(0, 2)
	check(poor.items.is_empty(), "Locked quality cannot be crafted")
	var trader = State.new()
	trader.craft(0, 0)
	trader.sell(1, true)
	check(trader.gold == 160 and trader.reputation == 2 and trader.orders.is_empty(), "Order pays and improves reputation exactly once")
	trader.sell(1, true)
	check(trader.gold == 160, "Sold item cannot be redeemed twice")
	trader.advance_day()
	check(not trader.orders.is_empty(), "Next day replenishes completed orders")
	var weak = State.new()
	weak.craft(2, 0)
	weak.equip(0, 1)
	weak.depart(2)
	for i in 3:
		weak.advance_day()
	check(weak.completed == 0 and weak.items.size() == 1 and weak.expedition.is_empty(), "Defeat returns squad without deleting equipment")
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	for index in 6:
		ui.navigate(index)
		await process_frame
	ui.queue_free()
	await process_frame
	print("PROTOTYPE SMOKE: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
