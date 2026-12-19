extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Captains = preload("res://scripts/crossing/crossing_captains.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")
const SAVE := "user://crossing_captains_test.json"
var checks := 0
var failures := 0

func rewarded(game) -> bool:
	return not game.trip_reports.is_empty() and "Доверие +1" in game.trip_reports.front()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func request_rescue(game) -> void:
	game.craft(3, 0)
	State.Contract.deliver_first(game, game.next_id - 1)
	State.Contract.second_visit(game)
	check(game.crossing.contract.stage == "ready", "Rescue requested")

func fixture():
	var game = State.new()
	game.finish_work("workstation", {"id": "armor"})
	game.phase = 1
	game.reputation = 8
	request_rescue(game)
	return game

func reload_game(game):
	check(game.save_game(SAVE), "Write isolated save")
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	check(data.next_expedition is float and Captains.valid_save(data), "Validate JSON numbers before import")
	var restored = State.new()
	check(restored.load_game(SAVE), "Load isolated save")
	check(Captains.valid_save(restored), "Captain data after reload")
	return restored

func depart(game, group: int, purpose: String, units: int = 1, road: String = "ridge_cut") -> Dictionary:
	var question: String = Region.road(road).intel if purpose == Region.SCOUT else ""
	var roster := ["mira"] if group == -1 else []
	var reason: String = game.departure_reason(0, group, units, units, 0, purpose, road, roster, question)
	check(reason.is_empty(), "Ready to depart. " + reason)
	if not reason.is_empty(): return {}
	var trip_id: int = game.next_expedition
	var card := Captains.preview(game, group)
	var gold: int = game.gold
	game.depart(0, group, units, units, 0, purpose, road, roster, question)
	var trip: Dictionary = game.expedition_by_id(trip_id)
	if trip.is_empty():
		check(false, "Paid group has a trip")
		return {}
	check(trip.order.is_read_only() and trip.order.captain_id == card.captain_id and trip.order.mode == card.mode, "Campaign sealed the displayed order")
	check(game.gold == gold - trip.order.fee and trip.order.trip_id == trip_id, "One payment for this order")
	check(Captains.valid_save(game), "Valid launch")
	return trip

func identity() -> void:
	var game = fixture()
	game.groups[0].trust = 5
	game.groups[1].trust = 6
	var before: Dictionary = game.export_data()
	var own := Captains.preview(game, -1)
	check(own.captain_id == "" and own.mode == "manual" and own.reason != "", "Own team always manual")
	var first := Captains.preview(game, 0)
	var second := Captains.preview(game, 1)
	check(first.captain_id == "runa" and first.trust == 5 and first.mode == "auto", "Grey Cloaks at threshold minus one")
	check(second.captain_id == "daren" and second.trust == 6 and second.mode == "manual", "Pass Watch at threshold")
	check(first.reason != "" and first.reasons.size() == 1 and first.promise != "" and first.retreat_text.contains("50%"), "Explain before payment")
	first.reasons.clear()
	check(game.export_data() == before and game.crossing.captains.is_empty(), "Read-only preview")
	check(Captains.meet(game, 0) and Captains.meet(game, 1), "Introduce both captains")
	game.groups[0].trust = 1
	game.groups[1].trust = 0
	Captains.meet(game, 0)
	Captains.meet(game, 1)
	check(Captains.preview(game, 0).trust == 5 and Captains.preview(game, 1).trust == 6, "Copy group trust exactly once")
	var trip := depart(game, 0, Region.SCOUT)
	if trip.is_empty(): return
	check(Captains.preview(game, 0).blocked.contains("походе"), "Unavailable captain explained")
	check(Captains.reward(game, trip) == "" and Captains.reward(game, trip.duplicate(true)) == "", "No early or detached reward")
	game = reload_game(game)
	check(game.expeditions[0].order.is_read_only(), "Frozen again on import")
	game.wait_hours(5)
	check(rewarded(game) and game.crossing.captains.runa.trust == 6, "One promise reaches manual control")
	check(game.groups[0].trust == 1 and game.control_level({"group": 0}) == 0, "Other expeditions still use group trust")
	check(Captains.reward(game, trip).is_empty(), "Stale report after loading cannot change a different campaign")
	game = reload_game(reload_game(game))
	var card := Captains.preview(game, 0)
	check(card.mode == "manual" and card.reasons.size() == 2 and card.reasons.back().contains("№1"), "Personal history survives two reloads")
	game.kill_member({"group": 0, "finished": false}, "боя", "runa")
	card = Captains.preview(game, 0)
	check(card.captain_id == "oswin" and card.trust == 1 and card.replacement.contains("Руна"), "Living successor with own trust")
	depart(game, 0, Region.SCOUT)
	game.wait_hours(5)
	game = reload_game(game)
	var profiles: Dictionary = game.crossing.captains
	check(profiles.oswin.trust == 2 and profiles.runa.trust == 6 and profiles.daren.trust == 6, "Three separate records")
	check(profiles.oswin.history[0].trip_id == 2 and profiles.runa.history[0].trip_id == 1 and profiles.daren.history.is_empty(), "No inherited deeds")
	game.kill_member({"group": 0}, "боя", "oswin")
	game.kill_member({"group": 0}, "боя", "lina")
	before = game.export_data()
	check(not Captains.preview(game, 0).blocked.is_empty() and not Captains.meet(game, 0), "No survivors, no captain")
	check(Captains.order(game, 0, Region.RESCUE, "ridge_cut", 1, 1).is_empty() and game.export_data() == before, "No cross-group replacement")

func commands() -> void:
	var game = fixture()
	var careful := Captains.order(game, 0, Region.RESCUE, "river_track", 3, 3)
	var hold := Captains.order(game, 0, Region.RESCUE, "river_track", 3, 3, "hold")
	check(Captains.should_retreat(careful, 1, 70, 100) and not Captains.should_retreat(hold, 1, 70, 100), "Loss limit")
	check(Captains.should_retreat(careful, 0, 50, 100) and not Captains.should_retreat(hold, 0, 50, 100), "Health limit")
	check(Captains.should_retreat(hold, 0, 25, 100) and Captains.should_retreat(hold, 2, 70, 100), "Hold still has limits")
	var fresh = fixture()
	var before: Dictionary = fresh.export_data()
	for change in [{"captain_id":"oswin"}, {"captain_id":"daren"}, {"trust":6}, {"mode":"manual"}, {"loss_limit":2}, {"fee":0}, {"trip_id":1.5}]:
		var fake: Dictionary = JSON.parse_string(JSON.stringify(careful))
		fake.merge(change, true)
		check(Captains.order(fresh, 0, Region.RESCUE, "river_track", 3, 3, "careful", fake).is_empty(), "Reject altered order " + str(change))
	check(Captains.order(fresh, 0, Region.RESCUE, "river_track", 3, 3, "never").is_empty(), "Reject invalid retreat")
	check(Captains.order(fresh, 0, "gather", "river_track", 3, 3).is_empty(), "Unrelated trips have no captain order")
	check(fresh.export_data() == before, "No payment or introduction on rejection")
	fresh.expeditions.append({"id":1, "purpose":"gather", "group":0, "roster_ids":["runa"]})
	fresh.next_expedition += 1
	var waiting := Captains.preview(fresh, 0)
	check(waiting.captain_id == "oswin" and waiting.replacement.contains("походе"), "Name a free substitute while captain is away")
	check(Captains.order(fresh, 0, Region.RESCUE, "river_track", 3, 3).is_empty(), "No double booking of the full group")
	fresh = fixture()
	var json = JSON.parse_string(JSON.stringify(careful))
	check(not Captains.order(fresh, 0, Region.RESCUE, "river_track", 3, 3, "careful", json).is_empty(), "Accept valid JSON order")
	game.party_unlocked = true
	game.recruit(0)
	var trip := depart(game, -1, Region.RESCUE)
	check(trip.order.mode == "manual" and not Captains.should_retreat(trip.order, 3, 0, 100), "Own team decides to withdraw")
	var bad: Dictionary = JSON.parse_string(JSON.stringify(game.export_data()))
	bad.expeditions[0].order.mode = "auto"
	check(not Captains.valid_save(bad), "Own team cannot be switched to auto by loading")
	check(reload_game(game).expeditions[0].order.captain_id == "", "Own trip saved without hired commander")

func no_bonus() -> void:
	var game = fixture()
	game.groups[0].trust = 2
	var trip := depart(game, 0, Region.SCOUT, 3, "river_track")
	game.wait_hours(3)
	game.return_early(trip.id)
	game.wait_hours(2)
	check(game.crossing.intel.landing and not rewarded(game) and Captains.preview(game, 0).trust == 2, "Early return gives intel only")
	depart(game, 0, Region.SCOUT, 0)
	game.wait_hours(5)
	check(not rewarded(game) and Captains.preview(game, 0).trust == 2, "No reward for missing supplies")
	game.groups[1].trust = 6
	depart(game, 1, Region.SCOUT)
	game.wait_hours(5)
	check(not rewarded(game) and game.crossing.captains.daren.history.is_empty(), "No overflow at six")
	game.party_unlocked = true
	game.recruit(0)
	depart(game, -1, Region.SCOUT)
	game.wait_hours(5)
	check(not rewarded(game) and game.crossing.captains.size() == 2, "No hired reward on own scout")

func concurrent() -> void:
	var game = fixture()
	depart(game, 0, Region.SCOUT)
	depart(game, 1, Region.RESCUE, 3, "river_track")
	game = reload_game(game)
	var command: Dictionary = game.expeditions[1].order
	game.wait_hours(4)
	check(game.crossing.captains.runa.trust == 1 and game.crossing.captains.daren.trust == 0, "Scout returns during rescue")
	check(game.expeditions.size() == 1 and game.expeditions[0].order == command and command.mode == "auto", "Rescue order unchanged")
	check(Captains.valid_save(game), "Independent expeditions remain loadable")

func reject(data: Dictionary, label: String) -> void:
	var before := JSON.stringify(data)
	check(not Captains.valid_save(data) and before == JSON.stringify(data), label)
	var live = State.new()
	var original: Dictionary = live.export_data()
	check(not live.import_data(data) and live.export_data() == original, "Atomic import. " + label)

func invalid_saves() -> void:
	var game = fixture()
	depart(game, 0, Region.SCOUT)
	game.wait_hours(5)
	depart(game, 0, Region.RESCUE)
	var data: Dictionary = JSON.parse_string(JSON.stringify(game.export_data()))
	var before: Dictionary = game.export_data()
	check(Captains.valid_save(data), "Valid rescue after scout")
	for change in [{"roster_ids":["oswin","runa","lina"]}, {"roster_ids":["runa"]}, {"group":1}, {"order":{}}, {"purpose":"gather"}]:
		var bad := data.duplicate(true)
		bad.expeditions[0].merge(change, true)
		reject(bad, "Reject altered roster or mission " + str(change))
	for change in [{"captain_id":"oswin"}, {"captain_id":"daren"}, {"trust":2.0}, {"trust":1.5}, {"mode":"manual"}, {"mode":null}, {"retreat":"hold"}, {"hp_percent":0}, {"captain_id":false}]:
		var bad := data.duplicate(true)
		bad.expeditions[0].order.merge(change, true)
		reject(bad, "Reject changed rescue order " + str(change))
	for change in [{"captain_id":"oswin"}, {"captain_id":2}, {"trust":2}, {"trust":1.1}, {"trust":"1"}, {"trust":7}, {"initial_trust":-1}, {"history":[]}, {"history":null}]:
		var bad := data.duplicate(true)
		bad.crossing.captains.runa.merge(change, true)
		reject(bad, "Reject changed captain " + str(change))
	for change in [{"trip_id":2}, {"trip_id":0}, {"trip_id":0.5}, {"reason":"old_result"}, {"road_id":"nowhere"}]:
		var bad := data.duplicate(true)
		bad.crossing.captains.runa.history[0].merge(change, true)
		reject(bad, "Reject fabricated reward " + str(change))
	var duplicate := data.duplicate(true)
	duplicate.crossing.captains.daren = duplicate.crossing.captains.runa.duplicate(true)
	duplicate.crossing.captains.daren.captain_id = "daren"
	reject(duplicate, "One trip cannot reward two captains")
	var switched := data.duplicate(true)
	switched.crossing.captains.oswin = switched.crossing.captains.runa
	switched.crossing.captains.oswin.captain_id = "oswin"
	switched.crossing.captains.erase("runa")
	switched.expeditions[0].order.captain_id = "oswin"
	reject(switched, "Cannot promote a different member by replacing both record and order")
	check(game.export_data() == before and Captains.valid_save(data), "No mutation on rejected save")
	game = reload_game(game)
	check(game.expeditions[0].order.trust == 1 and game.expeditions[0].order.mode == "auto", "Good save still loads")
	game.kill_member(game.expeditions[0], "боя", "runa")
	game.start_return(game.expeditions[0])
	check(Captains.valid_save(game), "Fallen captain retains command snapshot until return")

func craft(game, kind: int) -> void:
	preload("res://tests/helpers/story_start.gd").craft(game,kind)

func commission(game) -> void:
	var count: int = game.orders_completed
	craft(game, game.orders[0].kind)
	game.sell(game.next_id - 1, true)
	check(game.orders_completed == count + 1, "Earn gold from ordinary orders")

func from_zero() -> void:
	var game = State.new()
	preload("res://tests/helpers/story_start.gd").prepare_armor(game)
	game.unlock_workstation("armor")
	commission(game)
	preload("res://tests/helpers/story_start.gd").prepare_license(game)
	game.unlock_expeditions()
	for i in 12:
		if game.gold >= 520 and game.reputation >= 10: break
		commission(game)
	craft(game, 3)
	State.Contract.deliver_first(game, game.next_id - 1)
	State.Contract.second_visit(game)
	var gold: int = game.gold
	var start: int = game.hours
	for group in [0, 1]:
		check(Captains.meet(game, group) and Captains.preview(game, group).trust == 0, "Each captain starts at zero")
		for i in 6:
			var trip := depart(game, group, Region.SCOUT)
			if trip.is_empty(): return
			check(trip.order.trust == i and trip.order.mode == "auto", "Auto before trust six")
			game.wait_hours(5)
			check(rewarded(game) and Captains.reward(game, trip).is_empty() and Captains.preview(game, group).trust == i + 1, "Exactly one point per completed scout")
		check(game.groups[group].trust == 0 and Captains.preview(game, group).mode == "manual", "Manual command earned independently")
	check(game.hours == start + 72 and game.gold == gold - 420, "Twelve paid scouts, six hours each")
	game = reload_game(game)
	for group in [0, 1]:
		check(game.departure_reason(0, group, 1, 1, 0, Region.RESCUE, "ridge_cut").is_empty(), "Can still pay for rescue")
		check(Captains.order(game, group, Region.RESCUE, "ridge_cut", 1, 1).mode == "manual", "Rescue under player control")
	print("P05: 0 -> 6 for both captains, 72 hours, 420 gold, %d gold left before rescue." % game.gold)

func _init() -> void:
	identity()
	commands()
	no_bonus()
	concurrent()
	invalid_saves()
	from_zero()
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("Crossing captains: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
