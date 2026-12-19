extends SceneTree

const State = preload("res://scripts/campaign/campaign_state.gd")
const World = preload("res://scripts/shop/walking_world.gd")
const Board = preload("res://scripts/battle/tactical_board.gd")
const Motion = preload("res://scripts/common/character_motion.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func capture(view: Viewport, stage: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless": return
	for frame in 3: await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var path := "user://motion_%s_%s.png" % [RenderingServer.get_current_rendering_method(),stage]
	check(image.get_size() == Vector2i(1280,720) and image.save_png(path) == OK,stage)
	print(ProjectSettings.globalize_path(path))

func pose_at(tween: Tween, seconds: float) -> void:
	tween.pause()
	tween.custom_step(seconds)

func battle() -> void:
	var board := Board.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.practice = true
	var fight := Board.training_battle()
	fight.units[-2].cell = 20
	fight.units[-2].hp = 10
	board.bind(fight)
	root.add_child(board)
	await process_frame
	var chart := board.chart
	var guard: Motion = chart.actors.borin.get_node("Motion")
	var foe: Motion = chart.actors.press.get_node("Motion")
	for actor in chart.actors.values():
		var rig: Motion = actor.get_node("Motion")
		for part in ["Outfit","Uniform"]:
			var garment: MeshInstance3D = actor.find_child(part,true,false)
			check(garment.skin == rig.bind_skin and garment.get_node(garment.skeleton) == rig,"Animated garment "+actor.name)
			check(garment.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES] != null,"Bound mesh "+actor.name)
	chart.focus = chart.location(19) + Vector3(1,0.8,0)
	chart.pitch = 0.35
	chart.distance = 6.4
	chart.frame_map()
	var rest := guard.weapon.transform
	board.play("attack",20)
	var attack: Tween = chart.animations.borin
	pose_at(attack,0.15)
	pose_at(foe.hit,0.18)
	check(guard.weapon.position.z > 0.4 and guard.weapon.basis.y.z > 0.75,"Sword and arm extend toward the target")
	check(foe.recoil > 0.3 and foe.helmet.rotation.x < -0.05,"Helmet follows the hit")
	await capture(root,"strike")
	attack.custom_step(0.15)
	check(guard.weapon.transform.is_equal_approx(rest),"Grip returns to rest")
	board.play("move",28)
	var stride: Tween = chart.animations.borin
	pose_at(stride,0.055)
	var right := guard.get_bone_pose_rotation(Motion.RIGHT_LEG)
	var left := guard.get_bone_pose_rotation(Motion.LEFT_LEG)
	check(right.x > 0.1 and left.x < -0.1 and guard.weapon.position.z > rest.origin.z,"Opposite legs and arm swing")
	await capture(root,"stride")
	stride.custom_step(0.18)
	check(chart.actors.borin.position.is_equal_approx(chart.location(28)),"Lands in the selected cell")
	fight = Board.training_battle()
	fight.units[0].cell = 28
	fight.units[-2].cell = 20
	fight.units[-1].hp = 0
	board.bind(fight)
	chart = board.chart
	guard = chart.actors.borin.get_node("Motion")
	board.play("cover",29)
	pose_at(guard.brace,0.17)
	check(guard.shield.position.z > 0.28 and guard.shield.position.y > 1.15,"Raised shield")
	for i in 3: board.play("wait",-1)
	check(fight.units[0].hp == 11 and fight.travellers.passenger_a.hp == 4,"Actual redirected hit")
	check(chart.animations.has("press") and guard.hit != null,"Both sides of the enemy attack animate")
	pose_at(chart.animations.press,0.15)
	pose_at(chart.animations.borin,0.15)
	pose_at(guard.hit,0.18)
	check(guard.guard > 0.95 and guard.recoil > 0.3,"Guard braces through contact")
	chart.stop_follow()
	chart.focus = chart.location(28) + Vector3(0.7,0.8,-0.5)
	chart.pitch = 0.35
	chart.distance = 6.4
	chart.yaw = 0.5
	chart.frame_map()
	await capture(root,"block")
	guard.hit.custom_step(0.4)
	check(is_zero_approx(guard.guard) and is_zero_approx(guard.recoil),"Released shield after impact")
	board.queue_free()
	await process_frame

func shop() -> void:
	var state := State.new()
	state.production.specialization = "blades"
	state.craft_history["0:0"] = true
	state.craft_history["1:0"] = true
	State.Apprentice.enqueue(state,0)
	State.Apprentice.enqueue(state,1)
	var before := state.export_data().duplicate(true)
	var world := World.new()
	root.add_child(world)
	world.show_location("workshop",state)
	var worker: Node3D = world.room.get_node("WorkingApprentice")
	worker.process_mode = Node.PROCESS_MODE_DISABLED
	var rig: Motion = worker.get_node("Motion")
	var face: Node3D = rig.weapon.get_node("Face")
	rig.forge(0.0)
	var contact := worker.to_local(face.global_position)
	check(contact.distance_to(Vector3(0.26,1.03,0.76)) < 0.025,"Hammer touches the blade on the table")
	world.studio_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	world.studio_camera.position = Vector3(-3.75,1.65,0.86)
	world.studio_camera.look_at(worker.position + Vector3(0.32,1.12,0))
	world.studio_camera.fov = 49
	world.studio_camera.make_current()
	await capture(world,"work")
	rig.forge(1.0)
	check(face.global_position.y > 1.6 and worker.get_node("Workpiece").get_meta("kind") == 0,"Upswing and current workpiece")
	await capture(world,"hammer")
	var visitor: Motion = world.resident.get_node("Motion")
	world.set_route_position(1.4,world.resident,true)
	check(not is_zero_approx(visitor.sway),"Visitor walks from the door")
	world.set_route_position(world.VISITOR_ROUTE.size()-1,world.resident,true)
	check(is_zero_approx(visitor.sway),"Visitor stops at the counter")
	check(state.export_data() == before,"Animation has no effect on the campaign")
	State.Apprentice.cancel(state,1)
	world.show_location("workshop",state)
	check(worker.get_node("Workpiece").get_meta("kind") == 1,"Queued axe replaces the sword")
	State.Apprentice.cancel(state,2)
	world.show_location("workshop",state)
	check(not world.room.has_node("WorkingApprentice"),"No tools left after work stops")
	world.queue_free()
	await process_frame

func run() -> void:
	root.size = Vector2i(1280,720)
	await battle()
	await shop()
	print("CHARACTER MOTION: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
