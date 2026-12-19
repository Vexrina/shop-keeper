extends SceneTree

const Board = preload("res://scripts/battle/tactical_board.gd")
const Rules = Board.Rules
const Ferry = Rules.CrossingBattle
const Last = Rules.LastFerry
const Models = preload("res://scripts/common/model_stage.gd")
const SHIELD := {"id":5,"processing":"reinforced","quality":1}
var checks := 0
var failures := 0

func _init() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func members() -> Array:
	return [
		{"id":"borin","name":"Борин","class_id":"guard","hp":12,"equipment_items":[
			{"id":2,"type_id":"shield","processing":"reinforced"}]},
		{"id":"mira","name":"Мира","class_id":"scout","hp":12,"equipment_items":[
			{"id":3,"type_id":"axe","power":6}]},
		{"id":"elian","name":"Элиан","class_id":"healer","hp":12,"equipment_items":[
			{"id":4,"type_id":"staff","power":6}]}
	]

func stop_patrol(b: Dictionary) -> void:
	check(Rules.act(b,"wait"),"Guard holds position")
	check(Rules.act(b,"attack",12),"Scout intercepts upper patrol")
	check(Rules.act(b,"wait"),"Scout holds position")
	check(Rules.act(b,"move",39) and Rules.act(b,"attack",37),"Staff reaches lower patrol")
	check(not Rules.side_alive(b,true) and b.outcome.is_empty(),"Clearing both lanes does not auto-complete evacuation")

func pass_round(b: Dictionary) -> void:
	var before := b.duplicate(true)
	var forecast := Rules.forecast(b)
	check(before == b,"Pure forecast")
	for i in members().size(): check(Rules.act(b,"wait"),"End unit turn")
	for id in Last.NAMES:
		check(forecast.travellers[id].next == b.travellers[id].cell,"Forecast matches boarding step for "+id)

func blocked_pier() -> void:
	for repaired in [true,false]:
		var b := Rules.start_last_ferry(members(),repaired,true)
		b.units[0].cell = Ferry.GANGWAY
		var path: Array = Rules.forecast(b).travellers.cooper.path
		check((Last.LOWER_GATE in path) if repaired else path.is_empty(),"Repaired landing bypasses a blocked pier")
		for person in b.travellers.values(): person.hp = 0
		pass_round(b)
		check(Rules.result(b).outcome == "defeat","No ferry departure after all families lost")

func evacuation(repaired: bool, son: bool) -> void:
	var b := Rules.start_last_ferry(members(),repaired,son,SHIELD)
	check(Rules.is_last_ferry(b) and Rules.is_crossing(b),"Siege ferry uses crossing rules")
	check(Rules.walkable(b,Last.LOWER_GATE) == repaired,"Landing depends on repairs")
	check(not Rules.legal(b,"depart",Ferry.ROPE),"Cannot leave the siege with an empty ferry")
	var plans := Rules.forecast(b)
	var miller: Dictionary = plans.travellers.miller
	check((Last.LOWER_GATE in miller.path) == repaired,"Millers use nearer boarding point")
	check((miller.next != miller.cell) == son,"Son can lead without a fighter")
	if not son:
		check(Rules.act(b,"move",Ferry.ROPE),"Assign a guide at the rope")
		check(Rules.forecast(b).travellers.miller.next != miller.cell,"Fighter starts the queue")
	stop_patrol(b)
	for turn in 4: pass_round(b)
	check(Ferry.aboard(b) == ["cooper"],"First family on deck by round five")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(b))
	check(Rules.valid_last_ferry(loaded,members(),repaired,son,SHIELD),"Resume after actual boarding")
	check(not Rules.valid_last_ferry(loaded,members(),not repaired,son,SHIELD),"Different landing rejected")
	check(not Rules.valid_last_ferry(loaded,members(),repaired,not son,SHIELD),"Different guide rejected")
	var forged := loaded.duplicate(true)
	forged.travellers.miller.cell = Ferry.FERRY
	check(not Rules.valid_last_ferry(forged,members(),repaired,son,SHIELD),"Impossible boarding rejected")
	var early := loaded.duplicate(true)
	check(Rules.act(early,"depart",Ferry.ROPE),"Early departure")
	var partial := Rules.result(early)
	check(partial.rescue_result.departed and partial.rescue_result.rescued == ["cooper"],"Only those aboard depart")
	check(Rules.act(b,"retreat"),"Withdraw by land")
	var fallback: Dictionary = Rules.result(b).rescue_result
	check(not fallback.departed and fallback.rescued.is_empty(),"No ferry rescue after withdrawal")
	pass_round(loaded)
	check(Ferry.aboard(loaded).size() == (3 if repaired else 2),"Two families board together on the repaired landing")
	if not repaired: pass_round(loaded)
	check(Rules.act(loaded,"depart",Ferry.ROPE),"Final departure")
	var result := Rules.result(loaded)
	check(result.outcome == "victory" and result.hours == 1 and result.result_id == Last.ENCOUNTER,"Successful siege report")
	check(result.rescue_result.rescued == Last.NAMES.keys() and not result.rescue_result.tools,"Three families, no old crate")
	check(not Rules.act(loaded,"depart",Ferry.ROPE),"One departure only")

func capture(stage: String) -> void:
	for i in 4: await process_frame
	if DisplayServer.get_name() == "headless" or "--capture" not in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var path := "user://last_ferry_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	var shot := root.get_texture().get_image()
	check(shot.get_size() == Vector2i(1280,720) and shot.save_png(path) == OK,"Captured "+stage)
	print(ProjectSettings.globalize_path(path))

func guide_shield(board: Board, stock: String, processing: String, part: String) -> void:
	var original := {"id":5,"processing":processing,"quality":1,"material_id":stock}
	var b := Rules.start_last_ferry(members(),true,true,original)
	board.bind(b)
	await capture(stock)
	check(Rules.valid_last_ferry(b,members(),true,true,original),"Original shield survives on return")
	check(not Rules.valid_last_ferry(b,members(),true,true,SHIELD),"Shield cannot change materials in battle")
	var shield := board.chart.ground.get_node("FerryGuide").find_child("Item_5",true,false)
	check(shield.get_meta("material_id") == stock and shield.has_node("LightShieldBand") == (processing == "light"),"Shield stock and processing")
	var piece := shield.find_child(part,true,false) as MeshInstance3D
	var correct := false
	for i in piece.mesh.get_surface_count():
		var material := piece.get_active_material(i) as StandardMaterial3D
		if material and material.albedo_color.is_equal_approx(Models.STOCK_COLORS[stock]): correct = true
	check(correct,"Shield tint on "+part)

func board_view() -> void:
	var board := Board.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.bind(Rules.start_last_ferry(members(),false,false))
	root.add_child(board)
	await capture("pier")
	check("канат" in board.objective.text and not board.pickup.visible,"Direct the guard to the rope")
	check(not board.chart.ground.has_node("Boarding_43") and board.chart.ground.chest == null,"Collapsed pier, no tool crate")
	var target: Button = board.chart.targets[Ferry.ROPE]
	target.pressed.emit()
	check(board.execute.visible and board.chart.selection.cell == Ferry.ROPE,"Select rope on the field")
	board.execute.pressed.emit()
	check("Прикройте" in board.objective.text,"A fighter is now leading the queue")
	var b := Rules.start_last_ferry(members(),true,true,SHIELD)
	board.bind(b)
	await capture("landing")
	check(board.chart.ground.has_node("Boarding_43"),"Second landing marked on the map")
	check(board.chart.ground.has_node("FerryGuide") and board.chart.ground.find_child("Item_5",true,false) != null,"Son with the first shield")
	board.toggle_plans()
	await capture("forecast")
	check(board.heading.text.contains("настил"),"Forecast identifies both routes")
	for item in board.plans_panel.find_children("*","Label",true,false):
		check(board.get_global_rect().encloses(item.get_global_rect()),"Forecast fits the screen: "+item.text)
	board.toggle_plans()
	check(not board.sail.visible,"No empty sailing action")
	stop_patrol(b)
	for turn in 4: pass_round(b)
	board.bind(b)
	await capture("boarding")
	check(board.sail.visible,"First family is ready")
	var commands: Array = b.commands.duplicate(true)
	board.sail.pressed.emit()
	check(board.warning and not board.pending.is_empty(),"Check who will be left ashore")
	await capture("early")
	board.cancel_warning()
	check(board.battle.commands == commands,"No departure on cancel")
	await guide_shield(board,"linden","light","ShieldCore")
	await guide_shield(board,"fine_steel","reinforced","Rim")
	board.queue_free()
	await process_frame

func run() -> void:
	root.size = Vector2i(1280,720)
	blocked_pier()
	for repaired in [false,true]:
		for son in [false,true]: evacuation(repaired,son)
	await board_view()
	print("LAST FERRY BATTLE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
