extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const SAVE := "user://crossing_route_test.json"
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func reload_game(game):
	var copy = State.new()
	check(game.save_game(SAVE) and copy.load_game(SAVE), "Crossing campaign round-trip")
	return copy

func recalled_scout(game) -> void:
	var map = State.Region.map_view(game)
	map.size = Vector2(740,420)
	var points: Dictionary = map.positions()
	for road in State.Region.ROAD_IDS:
		var details := State.Region.road(road)
		for hour in range(1,State.Region.itinerary(road).outbound_hours):
			var branch = reload_game(game)
			branch.depart(0,-1,3,3,0,State.Recon.SCOUT,road,["mira"],details.intel)
			if hour > 1: branch.wait_hours(hour - 1)
			var trip: Dictionary = branch.expeditions[0]
			var point: Vector2 = map.party_point(trip,points,details.via)
			branch.return_early(trip.id)
			check(point.is_equal_approx(map.party_point(trip,points,details.via)),"Marker turns in place")
			if road == "river_track" and hour == 3:
				branch.wait_hours(1)
				var bad: Dictionary = branch.export_data()
				bad.expeditions[0].step = 1
				check(not branch.import_data(bad),"Cannot invent scouting progress on the return journey")
			branch = reload_game(branch)
			branch.wait_hours(branch.expeditions[0].return_left)
			check(branch.crossing.intel[details.intel] == (hour >= details.interval),"Only reached landmarks are reported")
	map.free()

func _init() -> void:
	var game = State.new()
	game.finish_work("workstation", {"id":"armor"})
	game.phase = 1
	game.party_unlocked = true
	game.reputation = 8
	game.recruit(0)
	game.recruit(1)
	game.craft(3, 0)
	State.Contract.deliver_first(game, game.next_id - 1)
	State.Contract.second_visit(game)
	recalled_scout(game)
	var start: int = game.hours
	var food: int = game.food
	game.depart(0, -1, 3, 3, 0, State.Recon.SCOUT, "river_track", ["mira"], "landing")
	var before := JSON.stringify(game.export_data())
	game.depart(0, -1, 3, 3, 0, State.Recon.RESCUE, "ridge_cut", ["mira"])
	check(JSON.stringify(game.export_data()) == before, "Busy scout cannot leave twice or consume extra supplies")
	game.depart(0, -1, 3, 3, 0, State.Recon.RESCUE, "ridge_cut", ["borin"])
	check(game.expeditions.size() == 2 and game.food == food - 6, "Two disjoint parties pay once")
	if game.expeditions.size() != 2:
		quit(1)
		return
	game = reload_game(game)
	if game.expeditions.size() != 2:
		quit(1)
		return
	check(game.hours == start + 2 and game.crossing.contract.stage == "away", "Resume concurrent missions")
	var damaged: Dictionary = game.export_data()
	damaged.expeditions[1].roster_ids = ["mira"]
	before = JSON.stringify(game.export_data())
	check(not game.import_data(damaged) and before == JSON.stringify(game.export_data()), "Reject overlapping participants atomically")
	damaged = game.export_data()
	damaged.expeditions[1].entry = "landing"
	check(not game.import_data(damaged), "Cannot change to unknown entry")
	game.return_early(game.expeditions[1].id)
	game.wait_hours(2)
	check(game.crossing.contract.stage == "ready" and game.expeditions.size() == 1, "Recall before contact permits a new rescue")
	check("woodlot" in game.known_places and not game.crossing.intel.landing, "Visiting the site does not send the report")
	game = reload_game(game)
	game.wait_hours(8)
	check(game.expeditions.is_empty() and game.crossing.intel.landing and not game.crossing.intel.patrol, "Only the scout's answer arrives")
	check(game.food == food - 3 and game.hours == start + 12, "Shared hours and unspent provisions")
	var pay: int = game.gold
	game.depart(0, 0, 2, 2, 0, State.Recon.SCOUT, "ridge_cut", [], "patrol")
	check(game.gold == pay - 25, "One hired group fee")
	game.wait_hours(5)
	game = reload_game(game)
	check(game.crossing.intel.patrol and game.crossing.intel.landing and game.expeditions.is_empty(), "Retain both reports")
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("CROSSING SAVE: %d failures" % failures)
	quit(1 if failures else 0)
