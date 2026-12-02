extends CharacterBody3D
## First-person walking body. The host owns cursor capture and interaction UI.

const WALK_SPEED: float = 3.2
const SPRINT_SPEED: float = 5.0
const LOOK_SENSITIVITY: float = 0.0022
const PITCH_LIMIT: float = deg_to_rad(80.0)
var enabled: bool = true
var camera: Camera3D
var eye: Node3D
var gravity: float = 9.8
var injected_input: Vector2 = Vector2.ZERO
var injected_sprint: bool = false
var input_override: bool = false

func _ready() -> void:
	name = "Player"
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.25
	floor_max_angle = deg_to_rad(45.0)
	safe_margin = 0.001
	var collision := CollisionShape3D.new()
	collision.name = "BodyCollider"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.25
	capsule.height = 1.75
	collision.shape = capsule
	collision.position.y = 0.875
	add_child(collision)
	eye = Node3D.new()
	eye.name = "Eye"
	eye.position.y = 1.6
	add_child(eye)
	camera = Camera3D.new()
	camera.name = "FirstPersonCamera"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 100.0
	eye.add_child(camera)
	camera.current = true

func set_active(value: bool) -> void:
	enabled = value
	if not value: velocity = Vector3.ZERO

func spawn(at: Vector3, yaw: float = 0.0) -> void:
	position = at
	rotation = Vector3(0,yaw,0)
	velocity = Vector3.ZERO
	if eye: eye.rotation = Vector3.ZERO

func look(relative: Vector2) -> void:
	if not enabled or not eye: return
	rotation.y -= relative.x * LOOK_SENSITIVITY
	eye.rotation.x = clampf(eye.rotation.x-relative.y*LOOK_SENSITIVITY,-PITCH_LIMIT,PITCH_LIMIT)

func move_input(direction: Vector2, sprinting: bool = false) -> void:
	# Deterministic input seam for physics tests or another input device.
	input_override = true
	injected_input = direction.limit_length(1.0)
	injected_sprint = sprinting

func clear_move_input() -> void:
	input_override = false
	injected_input = Vector2.ZERO
	injected_sprint = false

func read_move_input() -> Vector2:
	if input_override: return injected_input
	return Vector2(
		float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))
	).limit_length(1.0)

func desired_direction() -> Vector3:
	var movement: Vector2 = read_move_input()
	# Only body yaw affects travel; looking up never lifts the body off the floor.
	return Basis(Vector3.UP,rotation.y) * Vector3(movement.x,0,movement.y)

func _physics_process(delta: float) -> void:
	if not enabled:
		velocity = Vector3.ZERO
		return
	var direction: Vector3 = desired_direction()
	var sprinting: bool = injected_sprint if input_override else Input.is_physical_key_pressed(KEY_SHIFT)
	var speed: float = SPRINT_SPEED if sprinting else WALK_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if not is_on_floor(): velocity.y -= gravity * delta
	elif velocity.y < 0: velocity.y = 0
	move_and_slide()
