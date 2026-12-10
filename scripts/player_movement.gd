extends CharacterBody3D
## Handles third-person character movement, jumping, and dodge-rolling.
## Attach this script to the Player CharacterBody3D.

# --- Movement Tuning ---
@export var speed: float = 8.0
@export var acceleration: float = 65.0
@export var stop_deceleration: float = 80.0
@export var rotation_speed: float = 14.0
@export var air_control: float = 0.75

# --- Jump & Gravity Tuning ---
@export var jump_force: float = 11.5
@export var gravity_scale: float = 3.5
@export var fall_gravity_multiplier: float = 2.0

# --- Dodge-Roll Tuning ---
@export var dodge_speed: float = 16.0
@export var dodge_time: float = 0.3
@export var dodge_cooldown: float = 0.5
@export var dodge_invincibility_time: float = 0.2
@export var dodge_squash_scale: Vector3 = Vector3(1.2, 0.6, 1.2)
@export var squash_recovery_speed: float = 18.0

# Read by combat scripts in later milestones (true during the start of a dodge).
var is_invincible: bool = false

@onready var visuals: Node3D = $Visuals
@onready var camera_pivot: Node3D = $CameraPivot

var _base_gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var _dodge_timer: float = 0.0
var _cooldown_timer: float = 0.0
var _invincibility_timer: float = 0.0
var _dodge_direction: Vector3 = Vector3.ZERO


func _physics_process(delta: float) -> void:
	_update_timers(delta)

	var move_dir: Vector3 = _get_camera_relative_input()

	# Check if the player wants to start a dodge-roll (works on ground and mid-air).
	if Input.is_action_just_pressed("dodge") and _can_dodge():
		_start_dodge(move_dir)

	if _dodge_timer > 0.0:
		# During a dodge, pause gravity briefly and dash at dodge_speed.
		velocity.x = _dodge_direction.x * dodge_speed
		velocity.y = 0.0
		velocity.z = _dodge_direction.z * dodge_speed
		visuals.scale = dodge_squash_scale
	else:
		_apply_gravity(delta)
		# Normal movement: accelerate quickly toward target velocity, or stop quickly.
		_handle_movement(move_dir, delta)
		_handle_jump()
		_rotate_visuals(move_dir, delta)
		# Smoothly return the capsule from squashed scale back to normal.
		visuals.scale = visuals.scale.lerp(Vector3.ONE, minf(1.0, squash_recovery_speed * delta))

	move_and_slide()


func _update_timers(delta: float) -> void:
	# Count down invincibility independently so only the first 0.2s of the dodge is invincible.
	if _invincibility_timer > 0.0:
		_invincibility_timer -= delta
		if _invincibility_timer <= 0.0:
			is_invincible = false

	# Count down active dodge time; start cooldown when the dodge finishes.
	if _dodge_timer > 0.0:
		_dodge_timer -= delta
		if _dodge_timer <= 0.0:
			_cooldown_timer = dodge_cooldown
	elif _cooldown_timer > 0.0:
		_cooldown_timer -= delta


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		return

	# Use stronger gravity when falling so jumps feel tight instead of floaty.
	var current_gravity: float = _base_gravity * gravity_scale
	if velocity.y < 0.0:
		current_gravity *= fall_gravity_multiplier

	velocity.y -= current_gravity * delta


func _get_camera_relative_input() -> Vector3:
	# Input.get_vector combines WASD and gamepad left stick into a single 2D vector.
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input_dir == Vector2.ZERO:
		return Vector3.ZERO

	# Project the camera's forward (-Z) and right (+X) axes onto the flat ground (XZ plane).
	var cam_forward: Vector3 = -camera_pivot.global_basis.z
	cam_forward.y = 0.0
	cam_forward = cam_forward.normalized()

	var cam_right: Vector3 = camera_pivot.global_basis.x
	cam_right.y = 0.0
	cam_right = cam_right.normalized()

	# input_dir.y is -1 when pressing forward (W), so negate it to go along cam_forward.
	var direction: Vector3 = (cam_right * input_dir.x) + (cam_forward * -input_dir.y)
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	return direction


func _handle_movement(move_dir: Vector3, delta: float) -> void:
	var control: float = 1.0 if is_on_floor() else air_control
	var target_vx: float = move_dir.x * speed
	var target_vz: float = move_dir.z * speed

	# Choose high acceleration when moving, or even higher deceleration when stopping.
	var rate: float = acceleration if move_dir != Vector3.ZERO else stop_deceleration
	rate *= control

	velocity.x = move_toward(velocity.x, target_vx, rate * delta)
	velocity.z = move_toward(velocity.z, target_vz, rate * delta)


func _handle_jump() -> void:
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_force


func _rotate_visuals(move_dir: Vector3, delta: float) -> void:
	if move_dir.length_squared() <= 0.001:
		return

	# Visuals faces -Z by default, so atan2(-x, -z) finds the matching Y rotation angle.
	var target_angle: float = atan2(-move_dir.x, -move_dir.z)
	visuals.rotation.y = lerp_angle(visuals.rotation.y, target_angle, minf(1.0, rotation_speed * delta))


func _can_dodge() -> bool:
	return _dodge_timer <= 0.0 and _cooldown_timer <= 0.0


func _start_dodge(move_dir: Vector3) -> void:
	_dodge_timer = dodge_time
	_invincibility_timer = dodge_invincibility_time
	is_invincible = true

	if move_dir.length_squared() > 0.001:
		# Dodge in the direction the player is holding and face that way immediately.
		_dodge_direction = move_dir.normalized()
		visuals.rotation.y = atan2(-_dodge_direction.x, -_dodge_direction.z)
	else:
		# If no direction is held, dash backwards (opposite of where Visuals faces).
		var backward: Vector3 = visuals.global_basis.z
		backward.y = 0.0
		_dodge_direction = backward.normalized()
