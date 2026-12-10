extends Node3D
## Orbits a third-person camera around the player using mouse or gamepad right stick.
## Attach this script to CameraPivot (a Node3D positioned at shoulder/head height).

# Mouse and gamepad look tuning
@export var mouse_sensitivity: float = 0.003
@export var gamepad_look_speed: float = 2.8

# Vertical look limits (in degrees) so the camera cannot flip upside down
@export var min_pitch_degrees: float = -70.0
@export var max_pitch_degrees: float = 45.0
@export var initial_pitch_degrees: float = -20.0

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var _yaw: float = 0.0
var _pitch: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.0
var _shake_timer: float = 0.0


func _ready() -> void:
	# Capture the mouse cursor when the game starts so mouse movement rotates the camera.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Start looking slightly downward behind the player.
	_pitch = deg_to_rad(initial_pitch_degrees)
	_yaw = rotation.y
	_apply_rotation()

	# Prevent the SpringArm3D from colliding with the player's own physics capsule.
	var parent_body: CollisionObject3D = get_parent() as CollisionObject3D
	if parent_body != null and spring_arm != null:
		spring_arm.add_excluded_object(parent_body.get_rid())

	GameFeel.shake_requested.connect(_on_shake_requested)


func _unhandled_input(event: InputEvent) -> void:
	# Press Esc to release the mouse cursor so you can click outside the game window.
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	# Left-click inside the game window to recapture the mouse cursor.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	# Rotate the camera when the mouse moves (only while mouse is captured).
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch -= event.relative.y * mouse_sensitivity
		_clamp_and_apply()


func _process(delta: float) -> void:
	# Read gamepad right stick (configured in project.godot as look_left/right/up/down).
	var look_input: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look_input != Vector2.ZERO:
		_yaw -= look_input.x * gamepad_look_speed * delta
		_pitch -= look_input.y * gamepad_look_speed * delta
		_clamp_and_apply()

	_update_camera_shake(delta)


func _clamp_and_apply() -> void:
	# Limit vertical look angle so the camera cannot flip over the top or under the floor.
	var min_pitch: float = deg_to_rad(min_pitch_degrees)
	var max_pitch: float = deg_to_rad(max_pitch_degrees)
	_pitch = clampf(_pitch, min_pitch, max_pitch)
	_apply_rotation()


func _apply_rotation() -> void:
	# Apply yaw around Y (left/right) and pitch around X (up/down).
	rotation = Vector3(_pitch, _yaw, 0.0)


func _on_shake_requested(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = duration


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return

	if _shake_timer <= 0.0:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		_shake_strength = 0.0
		return

	# Advance shake in real time so impact tremble works cleanly during hit-stop.
	var real_delta: float = delta / Engine.time_scale if Engine.time_scale > 0.001 else delta
	_shake_timer = maxf(0.0, _shake_timer - real_delta)

	var progress: float = _shake_timer / maxf(_shake_duration, 0.001)
	var current_strength: float = _shake_strength * progress
	camera.h_offset = randf_range(-current_strength, current_strength)
	camera.v_offset = randf_range(-current_strength, current_strength)
