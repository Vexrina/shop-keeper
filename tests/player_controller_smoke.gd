extends SceneTree
const Player = preload("res://scripts/players/player_controller.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func solid(parent: Node3D, at: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	return body

func frames(count: int) -> void:
	for i in count: await physics_frame

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	solid(world,Vector3(0,-0.1,0),Vector3(20,0.2,20))
	solid(world,Vector3(0,1,-2),Vector3(4,2,0.2))
	var player := Player.new()
	world.add_child(player)
	player.spawn(Vector3(0,1,0),0)
	player.move_input(Vector2.ZERO)
	await frames(90)
	check(player.is_on_floor() and absf(player.position.y) < 0.05,"Gravity settles the actual capsule onto a physics floor")
	check(player.camera.projection == Camera3D.PROJECTION_PERSPECTIVE and is_equal_approx(player.camera.fov,75.0),"Eye camera uses first-person perspective")
	check(is_equal_approx(player.eye.position.y,1.6) and is_equal_approx(player.camera.near,0.05),"Eye height and close-range camera clipping match human-scale interiors")
	var collider: CollisionShape3D = player.get_node("BodyCollider")
	check(collider.shape is CapsuleShape3D and is_equal_approx(collider.shape.radius,0.25) and is_equal_approx(collider.shape.height,1.75),"Body uses the agreed full-height capsule")
	var before: Vector3 = player.position
	player.look(Vector2(100,100000))
	check(is_equal_approx(player.rotation.y,-100*Player.LOOK_SENSITIVITY),"Mouse horizontal motion turns body yaw")
	check(is_equal_approx(player.eye.rotation.x,-Player.PITCH_LIMIT),"Looking down clamps pitch safely")
	player.look(Vector2(0,-200000))
	check(is_equal_approx(player.eye.rotation.x,Player.PITCH_LIMIT),"Looking up clamps pitch safely")
	check(player.position == before,"Mouse look never moves the physical body")
	player.move_input(Vector2(1,-1))
	check(is_equal_approx(player.desired_direction().length(),1.0) and is_zero_approx(player.desired_direction().y),"Diagonal input is normalized and looking up does not cause flying")
	player.spawn(Vector3.ZERO,0)
	player.move_input(Vector2(0,-1))
	await frames(100)
	check(player.position.z > -1.67 and player.position.z < -1.50,"Walking is stopped by an actual wall instead of passing through it")
	check(player.is_on_wall() and player.get_slide_collision_count() > 0,"Character reports a real slide collision with the wall")
	player.spawn(Vector3(3,0,3),0)
	player.move_input(Vector2(0,-1),false)
	await frames(30)
	var walked: float = 3-player.position.z
	player.spawn(Vector3(3,0,3),0)
	player.move_input(Vector2(0,-1),true)
	await frames(30)
	var sprinted: float = 3-player.position.z
	check(walked > 1.4 and sprinted > walked*1.4,"Sprint changes travel speed while preserving floor movement")
	player.move_input(Vector2(1,0))
	player.set_active(false)
	before = player.position
	var yaw: float = player.rotation.y
	player.look(Vector2(80,80))
	await frames(20)
	check(player.position == before and player.velocity == Vector3.ZERO and player.rotation.y == yaw,"An open interface freezes body movement and mouse look")
	player.set_active(true)
	await frames(10)
	check(player.position.x > before.x,"Closing the interface restores walking")
	player.move_input(Vector2(0,-1))
	player.spawn(Vector3(3,0,3),PI/2)
	check(player.desired_direction().x < -0.99 and absf(player.desired_direction().z) < 0.01,"WASD follows the player's yaw")
	check(player.eye.rotation == Vector3.ZERO and player.velocity == Vector3.ZERO,"Spawn clears stale pitch and physical velocity")
	player.clear_move_input()
	check(not player.input_override and player.read_move_input() == Vector2.ZERO,"Test input can be released back to physical WASD input")
	world.queue_free()
	await process_frame
	print("PLAYER CONTROLLER: %d checks, %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
