extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const Region = preload("res://scripts/expeditions/region_slice.gd")
const Recon = preload("res://scripts/crossing/crossing_recon.gd")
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
	var picture := root.get_texture().get_image().get_region(Rect2i(view.position,view.size))
	var path := "user://region_landscape_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	check(picture.get_size() == Vector2i(view.size) and picture.save_png(path) == OK,"capture "+stage)
	print(ProjectSettings.globalize_path(path))

func run() -> void:
	root.size = Vector2i(1280,720)
	background.color = Color("192522")
	background.size = Vector2(root.size)
	root.add_child(background)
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
