extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Journeys = preload("res://scripts/campaign/story_journeys.gd")
const Start = preload("res://tests/helpers/story_start.gd")
const Routes = preload("res://tests/helpers/story_routes.gd")
const Board = preload("res://scripts/battle/tactical_board.gd")
const Spider = preload("res://scripts/battle/spider_motion.gd")
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func setup() -> State:
	var game := State.new()
	Start.journeys(game)
	game.reputation = 12
	game.gold = 150
	game.food = 16
	game.water = 16
	game.medicine = 3
	game.wood = 6
	game.new_orders()
	return game

func reload_game(game: State) -> State:
	var copy := State.new()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game.export_data()))
	if not copy.import_data(saved):
		check(false, "Reload journeys at " + game.story.journeys.stage)
		return game
	check(copy.story.journeys == game.story.journeys, "Keep journey and route after reload")
	return copy

func basic_route() -> void:
	var game := setup()
	game.reputation = 4
	game.gold = 25
	game.food = 7
	game.water = 7
	game.medicine = 0
	game.wood = 0
	game.groups[0].trust = 0
	var completed := game.completed
	var defense := game.defense
	Routes.finish_journeys(game)
	check(Journeys.complete(game) and game.completed == completed + 2, "Two searches with stock Grey Cloaks and no trust")
	check(game.food == 0 and game.water == 0 and game.defense == defense + 1, "Ridge route consumes minimum rations and opens a path")
	game = reload_game(game)
	var before := game.export_data()
	Journeys.choose(game, "warn_city")
	check(game.export_data() == before and Journeys.marker(game).is_empty(), "Warning cannot be collected twice")

func recall() -> void:
	var game := setup()
	game.groups[0].trust = 2
	Journeys.choose(game, "seek_captive")
	check(Journeys.marker(game).place == "zone1", "Mine selected on world map")
	game.depart(1,0,4,4,0)
	var id: int = game.story.journeys.trip_id
	var trip := game.expedition_by_id(id)
	check(not trip.is_empty() and Journeys.assigned(game,trip), "Mine bound to newly departing party")
	if trip.is_empty(): return
	game.retarget(id,2)
	check(trip.zone == 1, "A story search cannot be relabelled as another route")
	game.depart(1,1,4,4,0)
	check(game.story.journeys.trip_id == id, "Second party cannot steal assignment")
	game.return_early(id)
	game = reload_game(game)
	game.wait_hours(12)
	check(game.story.journeys.stage == "mine" and game.story.journeys.trip_id == 0, "Recall allows retry and background victory does not count")

func manual_search() -> void:
	var game := setup()
	game.groups[0].trust = 6
	Journeys.choose(game,"seek_captive")
	game.depart(1,0,4,4,0)
	game.wait_hours(2)
	game = reload_game(game)
	var id: int = game.story.journeys.trip_id
	var trip := game.expedition_by_id(id)
	if trip.is_empty():
		check(false, "Manual party reached the mine")
		return
	check(trip.event.get("kind") == "cart" and trip.event.title == "Нити на колёсах", "Mine encounter replaces generic cargo")
	var invalid := game.export_data()
	invalid.story.journeys.trip_id += 1
	check(not game.import_data(invalid), "Reject orphaned assignment")
	invalid = game.export_data()
	invalid.expeditions[0].erase("search")
	check(not game.import_data(invalid), "Reject an expedition without its matching search")
	invalid = game.export_data()
	invalid.expeditions[0].event.title = "Подмена"
	check(not game.import_data(invalid), "Reject unrelated event in assigned search")
	for action in ["help", "pass"]:
		game.resolve_event(id,action)
		game.continue_work()
		game.wait_hours(3)
	game = reload_game(game)
	trip = game.expedition_by_id(id)
	check(trip.event.get("kind") == "battle" and trip.event.title == "Пленник паучьего царства", "Mine battle persists")
	await spiders(game, id)
	game.resolve_event(id,"careful")
	game.continue_work()
	check(game.story.journeys.stage == "mine" and trip.success and trip.returning, "Victory alone does not release the captive")
	game = reload_game(game)
	game.wait_hours(4)
	check(game.story.journeys.stage == "hunt", "Search closes on return to town")
	game.character("vera").relationship = 2
	var started := game.hours
	Journeys.choose(game,"use_key")
	check(game.hours == started + 1 and game.story.journeys.stage == "parcel", "A customer lends the key")
	Journeys.choose(game,"keep_parcel")
	game.wood = 1
	var before := game.export_data()
	Journeys.choose(game,"hollow")
	check(game.export_data() == before, "No stretcher without wood")
	game.wood = 2
	var medicine := game.medicine
	Journeys.choose(game,"hollow")
	game = reload_game(game)
	Journeys.choose(game,"hollow")
	check(game.medicine == medicine - 1 and game.wood == 0, "Stretcher materials reserved only once")
	check(Journeys.marker(game).place == "zone2", "Search continues on the pass")
	var residents := game.residents
	game.groups[0].trust = 1
	game.depart(2,0,4,4,0)
	game = reload_game(game)
	trip = game.expedition_by_id(game.story.journeys.trip_id)
	game.wait_hours(17)
	check(game.story.journeys.stage == "witness" and game.residents == residents + 5, "Three witnesses reach town alongside ordinary reputation reward")
	before = game.export_data()
	Journeys.returned(game,trip)
	check(before == game.export_data(), "Duplicate arrival has no effect")
	game = reload_game(game)
	game.production.skill = 1
	game.production.specialization = "blades"
	Journeys.choose(game,"hear_witness")
	check(game.story.journeys.stage == "apprentice", "Credit an experienced apprentice")
	game = reload_game(game)
	var fame := game.reputation
	Journeys.choose(game,"credit")
	Journeys.choose(game,"credit")
	check(game.reputation == fame + 1 and not Journeys.complete(game), "Credit is unique and the ferrywoman still has to speak")
	Journeys.choose(game,"warn_city")
	check(Journeys.complete(game), "Warning unlocks the war")

func spiders(game: State, id: int) -> void:
	var alternate := reload_game(game)
	alternate.resolve_event(id, "tactical")
	alternate = reload_game(alternate)
	if alternate.battle.is_empty():
		check(false, "Start a battle in the mine")
		return
	var combat := Board.new()
	combat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	combat.bind(alternate.battle)
	root.add_child(combat)
	await process_frame
	var chart := combat.chart
	for enemy in ["foe_8", "foe_53"]:
		var motion = chart.actors[enemy].get_node("Motion")
		check(motion is Spider and motion.legs.size() == 8, "Mine enemies use the spider rig")
		motion.walk(PI/2)
		motion.attack(0.5)
		motion.set_guard(false,true)
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		chart.focus = chart.location(8) + Vector3.UP*0.4
		chart.distance = 5.4
		chart.frame_map()
		for frame in 3: await process_frame
		await RenderingServer.frame_post_draw
		var path := "user://story_spiders_%s.png" % RenderingServer.get_current_rendering_method()
		check(root.get_texture().get_image().save_png(path) == OK, "Save spider encounter")
		print(ProjectSettings.globalize_path(path))
	combat.queue_free()
	await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	basic_route()
	recall()
	await manual_search()
	print("STORY JOURNEYS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
