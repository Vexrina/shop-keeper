extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Contract = preload("res://scripts/crossing/crossing_contract.gd")
const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const Rules = preload("res://scripts/expeditions/departure_rules.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")
const Apprentice = preload("res://scripts/npc/apprentice_rules.gd")
const SAVE := "user://crossing_recon_test.json"
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func campaign():
	var game = State.new()
	game.phase = 1
	game.reputation = 8
	game.party_unlocked = true
	game.heroes[0].hired = true
	game.heroes[1].hired = true
	game.refresh_customer()
	game.workstations.armor = true
	game.learned_recipes.append("shield")
	game.craft(3, 0)
	Contract.deliver_first(game, game.next_id - 1)
	Contract.second_visit(game)
	check(game.crossing.contract.stage == "ready", "Second visit opens the route")
	return game

func reload_campaign(game):
	check(game.save_game(SAVE), "Save crossing campaign")
	var restored = State.new()
	check(restored.load_game(SAVE), "Reload crossing campaign")
	return restored

func scout(road_id: String, question: String) -> Dictionary:
	return {
		"id": 1, "purpose": Recon.SCOUT, "group": -1, "roster_ids": ["mira"],
		"road_id": road_id, "question": question, "step": 0, "elapsed": 0,
		"event": {}, "next_event": 0, "returning": false, "return_left": 0, "finished": false
	}

func guide_and_shield() -> void:
	var game = campaign()
	game.gold = 0
	var other = reload_campaign(game)
	var iron := int(game.iron)
	var first: Dictionary = game.crossing.contract.first_shield.duplicate()
	Recon.hire_guide(game)
	check(game.gold == 0 and not game.crossing.intel.landing, "No guide without gold")
	for branch in [game, other]: branch.craft(3, 0, "reinforced")
	game.sell(game.next_id - 1)
	var price := int(game.gold)
	var hour := int(game.hours)
	Recon.hire_guide(game)
	Recon.hire_guide(game)
	check(price >= 25 and game.gold == price - 25 and game.hours == hour, "Sale funds one guide without an extra tick")
	check(game.crossing.intel.guide and game.crossing.intel.landing and not game.crossing.intel.patrol, "Guide knows the landing only")
	check(game.known_places.is_empty(), "Buying directions is not a visit")
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.RESCUE, "ridge_cut", ["borin"], "", "landing") == "", "Guide enables the landing on either road")
	other.equip_character("borin", other.next_id - 1)
	check(other.iron == game.iron and other.character("borin").equipment.offhand == other.next_id - 1, "Same iron buys Borin a shield")
	check(Recon.entries(other.crossing.intel) == ["pier"], "Only the pier without intel")
	for branch in [game, other]:
		var issued: Dictionary = branch.crossing.contract.first_shield
		check(issued.id == first.id and issued.quality == first.quality and issued.processing == first.processing, "First shield stays with the son")
	check(reload_campaign(game).crossing.intel.guide, "Guide survives reload")
	print("P03: %d iron per shield, sale %d, guide %d, gold left %d." % [iron - game.iron, price, Recon.GUIDE_FEE, game.gold])

func departure() -> void:
	var game = campaign()
	var before: Dictionary = game.export_data()
	check(Rules.available_ids(game) == ["mira", "borin"], "Only living recruits are available")
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.RESCUE, "ridge_cut", ["borin"]) == "", "Pier is open before scouting")
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.RESCUE, "ridge_cut", ["borin"], "", "landing") != "", "Unknown landing blocked")
	for invalid in [[], ["mira", "mira"], ["nim"], ["runa"], ["missing"], [1]]:
		check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.SCOUT, "river_track", invalid, "landing") != "", "Reject roster " + str(invalid))
	check(Rules.reason(game, 1, -1, 3, 3, 0, Recon.SCOUT, "river_track", ["mira"], "landing") != "", "Crossing belongs to zone zero")
	for question in ["", "patrol", "other"]:
		check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.SCOUT, "river_track", ["mira"], question) != "", "Question must fit the route")
	for road in Region.ROAD_IDS:
		check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.SCOUT, road, ["mira"], "people") == "", "Both roads reach the passengers")
	check(Rules.reason(game, 0, 0, 3, 3, 0, Recon.SCOUT, "ridge_cut", [], "patrol") == "", "Whole hired group may scout")
	check(Rules.reason(game, 0, 0, 3, 3, 0, Recon.SCOUT, "ridge_cut", ["runa"], "patrol") != "", "No partial hired group")
	check(Rules.roster(game, 0) == ["runa", "oswin", "lina"], "All available hired members")
	check(Rules.reason(game, 0, -1, 3, 3, 0, "personal") == "", "Personal quest remains available")
	check(Rules.reason(game, 0, 0, 3, 3, 0, "personal") != "", "Personal quest remains exclusive to own party")
	check(Rules.fee(game, -1) == 0 and Rules.fee(game, 0) == 25 and Rules.fee(game, 1) == 45, "Fees per group")
	check(game.export_data() == before, "Preview leaves time, stock and money untouched")
	game.gold = 24
	check(Rules.reason(game, 0, 0, 3, 3, 0, Recon.SCOUT, "ridge_cut", [], "patrol") != "", "Cannot underpay the scouts")
	for pack in [[17, 1, 0], [1, 17, 0], [1, 1, 4], [16, 16, 1], [-1, 0, 0]]:
		check(Rules.reason(game, 0, -1, pack[0], pack[1], pack[2], Recon.SCOUT, "river_track", ["mira"], "landing") != "", "Reject supplies " + str(pack))
	var selected := ["mira"]
	var trip := scout("river_track", "landing")
	check(Recon.orders(game, Recon.SCOUT, "landing") == {"question": trip.question}, "Scout keeps its assigned question")
	trip.roster_ids = Rules.roster(game, -1, selected, Recon.SCOUT)
	selected.clear()
	game.expeditions.append(trip)
	check(Rules.available_ids(game) == ["borin"], "Scout remains busy after editing the selection")
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.SCOUT, "ridge_cut", ["borin"], "patrol") != "", "One scout mission at a time")
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.RESCUE, "ridge_cut", ["borin", "mira"]) != "", "Recheck every selected member")
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.RESCUE, "ridge_cut", ["borin"]) == "", "Free fighter can leave before the scout returns")
	check(Rules.reason(game, 0, -1, 3, 3, 0, "gather") != "", "Old expeditions still require the whole party")
	game.expeditions.append({"id": 2, "group": 1, "purpose": Recon.RESCUE, "roster_ids": Rules.roster(game, 1), "event": {}})
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.RESCUE, "ridge_cut", ["borin"]) != "", "Only one rescue mission")
	game.character("borin").alive = false
	check(Rules.available_ids(game).is_empty(), "A fallen fighter is not available")

func paths() -> void:
	var ridge := Region.itinerary("ridge_cut", 20)
	var river := Region.itinerary("river_track", 20)
	check(ridge.total_hours == 6 and ridge.provisions == 1 and ridge.return_at == 26, "Ridge supply and return estimate")
	check(river.total_hours == 12 and river.provisions == 3 and river.return_at == 32, "River supply and return estimate")
	check(Recon.summary("river_track", 20, "landing").contains("08:00"), "Overnight return on the next day")
	check(Recon.summary("river_track",20).contains("09:00") and Recon.summary("ridge_cut",20).contains("03:00"), "Rescue forecast includes battle hour on both roads")
	var game = campaign()
	var trip := scout("river_track", "landing")
	trip.elapsed = 3
	check(Recon.return_hours(trip) == 2 and Recon.hours_left(trip) == 9, "Recall uses distance already travelled")
	trip.returning = true
	Recon.report(game, trip)
	check(game.crossing.intel.last_place == "shop" and not game.crossing.intel.landing, "Recall before the woodlot reveals nothing")
	trip = scout("ridge_cut", "people")
	trip.elapsed = 2
	check(Recon.arrive(game, trip) == "continue" and trip.next_event == 2, "Quarry waypoint")
	check(Recon.arrive(game, trip).is_empty() and trip.step == 1, "Cannot survey the crossing before the next waypoint")
	trip.returning = true
	Recon.report(game, trip)
	check(game.crossing.intel.last_place == "quarry" and not game.crossing.intel.patrol and game.crossing.intel.get("people", 0) == 0, "Visiting the quarry is not observing the patrol or counting passengers")
	var positions := [Vector2i(1, 2), Vector2i(3, 4)]
	check(Recon.preview(game.crossing.intel, positions).patrol_positions.is_empty(), "No patrol preview without a report")
	trip = scout("river_track", "landing")
	trip.elapsed = 4
	check(Recon.arrive(game, trip) == "continue" and "woodlot" in game.known_places, "Visit is recorded at the waypoint")
	check(Recon.report(game, trip).is_empty() and not game.crossing.intel.landing, "Scout still outbound")
	trip.returning = true
	trip.return_left = Recon.return_hours(trip)
	check(Recon.hours_left(trip) == 2 and Recon.report(game, trip).is_empty(), "No information before reaching home")
	var dispatched := Recon.orders(game, Recon.RESCUE)
	trip.return_left = 0
	Recon.report(game, trip)
	check(game.crossing.intel.last_place == "woodlot" and game.crossing.intel.landing and not game.crossing.intel.patrol, "Early return retains only the scouted landing")
	check(dispatched.entry == "pier" and not dispatched.intel.landing, "Later reports cannot change an active rescue")
	check(not Recon.guide_reason(game).is_empty(), "No redundant guide charge")
	for question in ["patrol", "people"]:
		trip = scout("ridge_cut", question)
		trip.elapsed = 2
		Recon.arrive(game, trip)
		trip.elapsed = 4
		trip.next_event = 0
		check(Recon.arrive(game, trip) == "return" and trip.event.is_empty(), "Scout bypasses the ambush")
		trip.returning = true
		check(Recon.return_hours(trip) == 2 and not Recon.report(game, trip).is_empty(), "Completed scout report")
	var restored = reload_campaign(game)
	var preview := Recon.preview(restored.crossing.intel, positions)
	check(preview.entries == ["pier", "landing"] and preview.patrol_positions == positions and preview.people == 3, "All reports combine across save and reload")
	check(restored.crossing.intel.last_place == "crossing", "Remember last surveyed place")

func workshop_and_road() -> void:
	var game = campaign()
	game.craft(0, 0)
	game.production.specialization = "blades"
	Apprentice.enqueue(game, 0)
	check(Rules.member_reason(game, "nim").contains("верстака"), "Nim is committed to the workshop")
	game.depart(0, 0, 3, 3, 0, "gather", "river_track")
	if game.production.queue.is_empty() or game.expeditions.is_empty():
		check(false, "Paid work and a separate group must overlap")
		return
	var other: Dictionary = game.expeditions.front()
	var job: Dictionary = game.production.queue.front()
	var start := int(game.hours)
	var remaining := int(job.remaining)
	var elapsed := int(other.elapsed)
	check(Rules.reason(game, 0, 0, 3, 3, 0, Recon.SCOUT, "ridge_cut", [], "patrol") != "", "No double booking of the hired group")
	check(Rules.reason(game, 0, -1, 3, 3, 0, Recon.SCOUT, "ridge_cut", ["mira"], "patrol") == "", "Separate group does not block Mira")
	var trip := scout("ridge_cut", "patrol")
	trip.id = game.next_expedition
	trip.elapsed = 2
	Recon.arrive(game, trip)
	check(game.hours == start and job.remaining == remaining and other.elapsed == elapsed, "Arrival cannot advance the common clock")
	game.craft(3, 0)
	check(game.hours == start + 2 and job.remaining == remaining - 2 and other.elapsed == elapsed + 2, "Armour work, apprentice and the road use one clock")

func encounters() -> void:
	var game = campaign()
	var trip := scout("ridge_cut", "")
	trip.purpose = Recon.RESCUE
	trip.elapsed = 2
	check(Recon.arrive(game, trip) == "continue" and trip.event.is_empty(), "Rescue passes the quarry without gathering")
	trip.elapsed = 4
	trip.next_event = 0
	check(Recon.arrive(game, trip) == "battle" and trip.event.encounter_id == "trip/1/1", "Rescue has a dedicated encounter")
	check(not game.crossing.intel.patrol, "Rescue is not reconnaissance")
	game.depart(0, -1, 3, 3, 0, "gather", "ridge_cut")
	game.wait_hours(1)
	var old: Dictionary = game.own_expedition()
	check(old.get("event", {}).get("kind") == "cart", "Gather keeps its cart")
	if old.is_empty(): return
	game.resolve_event(old.id, "pass")
	game.continue_work()
	game.wait_hours(2)
	check(old.event.get("title") == "Засада у переправы", "Gather keeps its original ambush")

func _init() -> void:
	guide_and_shield()
	departure()
	paths()
	workshop_and_road()
	encounters()
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("Crossing recon: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
