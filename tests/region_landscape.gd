extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")
const Recon = preload("res://scripts/crossing/crossing_recon.gd")
const Ledger = preload("res://scripts/campaign/ledger.gd")
const Atlas = preload("res://scripts/expeditions/azgaar_region.gd")
const MEDIUM := Vector2(690,360)
const LARGE := Vector2(770,420)
const SMALL := Vector2(640,138)

var game := State.new()
var view
var background := ColorRect.new()
var failures := 0
var checks := 0
var render := DisplayServer.get_name() != "headless"

func _init() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func open_map(state, dimensions: Vector2) -> void:
	view = Region.map_view(state)
	view.custom_minimum_size = dimensions
	view.size = dimensions
	background.add_child(view)
	view.position = Vector2(44,55)

func show_map(stage := "") -> void:
	var before := game.export_data()
	view.queue_redraw()
	for i in (2 if stage.is_empty() else 4): await process_frame
	check(before == game.export_data(),stage+" leaves the campaign untouched")
	var boxes: Array = view.labels.values() + view.markers
	for i in boxes.size():
		check(Rect2(Vector2.ZERO,view.size).encloses(boxes[i]),stage+" marker outside map")
		for j in i:
			check(not boxes[i].intersects(boxes[j]),stage+" overlapping annotations %s %s" % [boxes[i],boxes[j]])
	for marker in view.markers:
		for landmark in view.landmarks:
			check(not marker.intersects(landmark),stage+" party covers landmark %s %s" % [marker,landmark])
	if stage.is_empty() or not render: return
	RenderingServer.force_draw(false)
	var picture := root.get_texture().get_image().get_region(Rect2i(view.global_position,view.size))
	var path := "user://region_landscape_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	check(picture.get_size() == Vector2i(view.size) and picture.save_png(path) == OK,"capture "+stage)
	print(ProjectSettings.globalize_path(path))

func world_map() -> void:
	var ledger := Ledger.new()
	ledger.load_on_ready = false
	ledger.save_enabled = false
	ledger.embedded = true
	ledger.game = game
	ledger.page = 5
	ledger.size = Vector2(1180,556)
	ledger.position = Vector2(44,55)
	background.add_child(ledger)
	var map = ledger.get_node("ExpeditionMap")
	view = map.region
	await show_map("azgaar")
	var dots: Dictionary = view.positions()
	check(Atlas.KALAION == Vector2(1051.31,386.31) and Atlas.THYLIS == Vector2(1057.86,413.62),"Azgaar settlements 74 and 91")
	check(dots.zone0.y < dots.shop.y and dots.zone2.y > dots.thylis.y and dots.crossing.x < dots.shop.x,"north up and ferry to the west")
	check(Atlas.CROSSING in Atlas.GROTRELLA and Atlas.THYLIS in Atlas.PATHS.zone2,"river and pass use the source paths")
	var courier := {"zone":0,"purpose":"delivery","step":0,"next_event":6,"returning":false}
	check(view.trip_point(courier).is_equal_approx(dots.shop),"departure from Kalaion")
	courier.next_event = 0
	check(view.trip_point(courier).is_equal_approx(dots.thylis),"delivery to Thylis")
	courier.returning = true
	courier.return_left = 0
	check(view.trip_point(courier).is_equal_approx(dots.shop),"delivery returns to the workshop")
	view.buttons.crossing.pressed.emit()
	map = ledger.get_node("ExpeditionMap")
	check(map.region != view and map.region.visible and ledger.local_map,"zoom to ferry")
	map.region.get_node("BackToDistrict").pressed.emit()
	view = ledger.get_node("ExpeditionMap").region
	check(not ledger.local_map and view.visible,"back to district")
	view.buttons.zone1.pressed.emit()
	check(not ledger.planning,"no planning before license")
	game.phase = 1
	for index in [1,2,0]:
		view.buttons["zone%d"%index].pressed.emit()
		map = ledger.get_node("ExpeditionMap")
		view = map.region
		check(ledger.selected_zone == index and ledger.planning and map.launch.visible,"open selected route %d"%index)
		await show_map("route%d"%index)
	view.buttons.crossing.pressed.emit()
	map = ledger.get_node("ExpeditionMap")
	view = map.region
	var roads := 0
	for choice in map.launch.find_children("*","Button",true,false):
		if not choice.has_meta("road_id"): continue
		roads += 1
		choice.mouse_entered.emit()
		check(view.selected_road == choice.get_meta("road_id"),"hover highlights the matching trail")
		choice.mouse_exited.emit()
	check(roads == 2 and view.selected_road == "","both trails are available on the ferry map")
	await show_map("local")
	ledger.free()
	game = State.new()

func run() -> void:
	root.size = Vector2i(1280,720)
	background.color = Color("192522")
	background.size = Vector2(root.size)
	root.add_child(background)
	await world_map()
	open_map({"known_places":["quarry"],"expeditions":[]},SMALL)
	await show_map("compact")
	check(view.landscape == null and view.landing_status() == "","legacy map without crossing data or viewport")
	check(view.place_label("quarry") == "Каменоломня" and view.place_label("woodlot") == "Стоянка ?","legacy names")
	view.free()

	game.crossing.contract.stage = "ready"
	open_map(game,MEDIUM)
	view.selected_road = "river_track"
	await show_map("unknown")
	var world = view.landscape
	check(world != null and world.camera.projection == Camera3D.PROJECTION_ORTHOGONAL,"3D viewport")
	check(world.pieces.ironworks.has_meta("model_path") and world.pieces.timberyard.has_meta("model_path"),"original shop models")
	for id in ["quarry","woodlot"]:
		check(view.place_label(id) == "Стоянка ?" and not world.pieces[id].visible and not view.labels.has(id),"hidden "+id)
	check(not world.pieces.timberyard.visible and not world.pieces.landing.visible and not world.pieces.patrol.visible and not world.pieces.people.visible,"no intel")
	var points: Dictionary = view.positions()
	for id in points:
		var projected: Vector2 = world.camera.unproject_position(world._ground(view.NODES[id]))
		check((projected / Vector2(world.size) * view.size).distance_to(points[id]) < 0.1,"projection "+id)

	var scout := {"id":1,"purpose":Region.SCOUT,"road_id":"ridge_cut","step":0,"returning":false,"next_event":1,"group":-1,"question":"patrol","event":{},"finished":false}
	var crew := {"road_id":"river_track","step":1,"returning":true,"return_left":1,"group":1}
	game.expeditions.assign([scout,crew])
	view.selected_road = "ridge_cut"
	await show_map("scout")
	check(view.markers.size() == 2 and view.selected_road == "ridge_cut","both parties")
	check(view.party_point(scout,points,"quarry") == points.shop.lerp(points.quarry,0.5),"outgoing position")
	check(view.party_point(crew,points,"woodlot") == points.shop.lerp(points.woodlot,0.5),"returning position")
	scout.next_event = 0
	check(Recon.arrive(game,scout) == "continue","reached ridge")
	await show_map()
	check(world.pieces.quarry.visible and not world.pieces.patrol.visible,"visit before report")
	scout.returning = true
	scout.return_left = 1
	check(view.party_point(scout,points,"quarry") == points.quarry,"ridge return")
	scout.return_left = 0
	Recon.report(game,scout)
	game.expeditions.erase(scout)
	await show_map()
	check(game.crossing.intel.last_place == "quarry" and world.pieces.patrol.visible and view.labels.has("patrol"),"scout report")
	game.known_places.append_array(["woodlot","crossing"])
	game.crossing.intel.last_place = "crossing"
	game.crossing.intel.people = 3
	Recon.hire_guide(game)
	crew.return_left = 3
	view.size = LARGE
	view.selected_road = "river_track"
	await show_map("survey")
	check(view.size == LARGE and world == view.landscape,"resize without rebuilding")
	check(world.pieces.timberyard.visible and world.pieces.woodlot.visible and world.pieces.landing.visible and world.pieces.people.visible,"forest, passengers and landing")
	check(view.landing_status() == "Настил найден" and view.labels.has("landing"),"landing known")
	game.expeditions.clear()
	game.crossing.contract.stage = "returned"
	view.selected_road = ""
	await show_map("damaged")
	check(view.landing_status() == "Нужен ремонт" and world.pieces.broken.visible and not world.pieces.landing.visible,"damaged")
	check(not world.pieces.patrol.visible and not world.pieces.people.visible,"no stale reports")
	game.crossing.contract.repaired = true
	view.custom_minimum_size = SMALL
	view.size = SMALL
	await show_map("legacy")
	check(view.size == SMALL and view.landing_status() == "Настил починен","compact restored")
	view.size = MEDIUM
	await show_map("repaired")
	check(world.pieces.repair.visible and not world.pieces.broken.visible,"repaired")
	var mesh = world.pieces.BorderDistrict.mesh
	view.free()
	open_map(game,MEDIUM)
	await show_map()
	check(not is_instance_valid(world) and view.landscape.pieces.BorderDistrict.mesh == mesh,"reopen and reuse terrain")
	game.expeditions.assign([scout,crew,crew.duplicate()])
	crew.return_left = 0
	game.expeditions[2].return_left = 0
	game.expeditions[2].group = 0
	await show_map("parties")
	check(view.markers.size() == 3,"coincident parties")
	view.custom_minimum_size = Vector2(260,138)
	for dimensions in [Vector2(260,138),SMALL,Vector2(420,220),Vector2(600,300),MEDIUM,LARGE]:
		view.size = dimensions
		for step in 3:
			scout.return_left = step
			crew.return_left = step*2
			game.expeditions[2].return_left = step*2
			await show_map()
	view.free()
	var host := MarginContainer.new()
	background.add_child(host)
	view = Region.map_view(game)
	view.custom_minimum_size = Vector2(600,300)
	host.add_child(view)
	for dimensions in [LARGE,MEDIUM]:
		host.size = dimensions
		await show_map()
		check(view.size == dimensions and view.custom_minimum_size == Vector2(600,300),"fill container without changing minimum size")
		check(view.landscape.pieces.BorderDistrict.mesh == mesh,"reuse across layouts")
	background.free()
	print("Region landscape: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
