extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Start = preload("res://tests/helpers/story_start.gd")
const SAVE := "user://workshop_fittings_test.json"
var failures := 0
var checks := 0
var ui

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func reload_game(game: State) -> State:
	var copy := State.new()
	check(game.save_game(SAVE) and copy.load_game(SAVE),"Save and reload")
	check(copy.crates == game.crates and copy.workstations == game.workstations and copy.gold == game.gold,"Keep deliveries and payment")
	return copy

func rules() -> void:
	var game := State.new()
	Start.house(game)
	check(game.available_recipes() == [1] and game.orders.front().kind == 1,"Axe opening")
	var before := game.export_data()
	for kind in [0,2,3]:
		game.craft(kind,0)
		check(game.export_data() == before and not game.recipe_reason(kind).is_empty(),"Reject locked recipe %d" % kind)
	game.production.specialization = "blades"
	game.new_orders()
	check(game.orders.front().kind == 1,"No sword order without bellows")
	game.buy_fitting("staff")
	check(game.crates.is_empty(),"Cannot afford the table")
	game.wait_hours(20-game.hours%24)
	before = game.export_data()
	game.buy_fitting("bellows")
	game.unlock_workstation("bellows")
	check(game.export_data() == before,"Closed market and no crate")
	game.wait_hours(10)
	game.buy_fitting("bellows")
	game.buy_fitting("bellows")
	check(game.gold == 60 and game.crates == ["bellows"] and not game.recipe_available(0),"One purchase, no early crafting")
	game = reload_game(game)
	for invalid in [["staff","staff"],["other"],"staff",null]:
		var broken := game.export_data()
		broken.crates = invalid
		check(not game.import_data(broken) and game.crates == ["bellows"],"Reject broken crate list")
	var bad := game.export_data()
	bad.manual_draft = {"kind":0}
	check(not game.import_data(bad),"Reject draft on a missing bench")
	bad = game.export_data()
	bad.workstations.erase("staff")
	check(not game.import_data(bad),"Reject missing fitting state")
	game.phase = 1
	game.story.step = "legacy"
	game.reputation = 8
	game.groups[0].trust = 6
	game.depart(0,0)
	game.expeditions[0].next_event = 2
	game.unlock_workstation("bellows")
	check(game.has_event() and game.work.remaining == 0 and not game.recipe_available(0),"Last-hour report interrupts installation")
	game = reload_game(game)
	bad = game.export_data()
	bad.crates = []
	check(not game.import_data(bad),"In-progress work requires a paid crate")
	game.resolve_event(game.expeditions[0].id,"pass")
	game.continue_work()
	var hours := game.hours
	var gold := game.gold
	game.continue_work()
	game.unlock_workstation("bellows")
	game.buy_fitting("bellows")
	check(game.hours == hours and game.gold == gold and game.crates.is_empty() and game.learned_recipes.count("sword") == 1,"One installation without a second charge")
	game = reload_game(game)
	check(game.recipe_available(0) and not game.recipe_available(2),"Bellows independent from enchanting")
	var old := State.new().export_data()
	old.version = 10
	old.workstations = {"weapon":true,"armor":false}
	old.learned_recipes = ["sword","axe","staff"]
	old.erase("crates")
	old.manual_draft = {"kind":2,"stage":"forge","placed":[true,false,false],"hits":[0,0,0],"patches":[]}
	check(game.import_data(old) and game.available_recipes() == [0,1,2],"Preserve v10 recipes")
	game = reload_game(game)
	check(game.manual_draft.kind == 2 and game.workstations.staff and game.crates.is_empty(),"Preserve v10 staff draft")

func capture(label: String) -> void:
	for frame in 4: await process_frame
	if DisplayServer.get_name() == "headless": return
	RenderingServer.force_draw()
	var path := "user://equipment_%s_%s.png" % [RenderingServer.get_current_rendering_method(),label]
	check(root.get_texture().get_image().save_png(path) == OK,"Save " + label)
	print("Captured ",label)

func click(prefix: String) -> void:
	for node in ui.find_children("*","Button",true,false):
		if node.text.begins_with(prefix) and not node.disabled and node.is_visible_in_tree():
			node.pressed.emit()
			return
	check(false,"Missing " + prefix)

func fitting(id: String) -> void:
	var game: State = ui.game
	var world = ui.world_view
	var part: Dictionary = game.Workshop.FITTINGS[id]
	var before := game.gold
	ui.trigger("upgrade")
	await capture("upgrade_"+id)
	click("Оснащение на рынке")
	if game.Supply.until_open(game.hours): click("Ждать открытия")
	var tag = ui.find_child("Select_"+id,true,false)
	if not tag:
		check(false,"Select market model " + id)
		return
	tag.pressed.emit()
	await capture("market_"+id)
	click("Купить ·")
	check(game.gold == before-part.cost and id in game.crates,"Purchase " + id)
	var point: Vector3 = world.fitting_point(id)
	world.player.spawn(Vector3(point.x,0.12,point.z+1.4),0)
	for frame in 4: await physics_frame
	ui.find_crate(id)
	await capture("crate_"+id)
	check(world.aimed_interaction(game).get("id") == "install_"+id,"Reach crate " + id)
	var hour := game.hours
	check(ui.interact() and game.workstations[id] and game.hours == hour+part.hours,"Install with E " + id)
	await capture("installed_"+id)
	check(game.crates.is_empty() and not world.room.has_node("Fittings/Crate_"+id),"Remove crate " + id)

func staff_first() -> void:
	var game := State.new()
	Start.house(game)
	Start.orders(game,2)
	var order := game.orders.duplicate(true)
	Start.install(game,"staff")
	check(game.available_recipes() == [1,2] and game.orders == order,"Staff first, retain the existing order")
	Start.craft(game,2)
	check(game.items.back().kind == 2,"Staff production without bellows")
	game = reload_game(game)
	check(not game.recipe_available(0) and game.workstations.staff,"Keep independent stations")
	var recipe: Dictionary = State.RECIPES[2].duplicate()
	recipe.mastery = 2
	check(not State.Workshop.enabled(recipe,game.learned_recipes,game.workstations,1),"Optional minimum mastery")
	check(State.Workshop.enabled(recipe,game.learned_recipes,game.workstations,2),"Minimum mastery reached")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	rules()
	staff_first()
	root.size = Vector2i(1280,720)
	ui = load("res://scenes/main.tscn").instantiate()
	ui.game = State.new()
	ui.save_enabled = false
	Start.house(ui.game)
	root.add_child(ui)
	ui.navigate_room("workshop")
	check(not ui.world_view.room.has_node("Fittings/RuneTable"),"No table before purchase")
	ui.trigger("bench")
	check(ui.bench.kind == 1 and ui.bench.available_recipes == [1],"Offer the axe first")
	await capture("axe")
	ui.navigate_room("workshop")
	await fitting("bellows")
	ui.trigger("bench")
	check(ui.bench.available_recipes == [0,1],"Blade tab unlocked")
	ui.navigate_room("workshop")
	Start.orders(ui.game,3)
	await fitting("staff")
	check(ui.world_view.room.has_node("Fittings/RuneTable"),"Table appears after installation")
	ui.trigger("staff_bench")
	check(ui.scene == "bench" and ui.bench.kind == 2,"Table opens staff recipe")
	reload_game(ui.game)
	ui.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(SAVE)
	print("WORKSHOP FITTINGS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
