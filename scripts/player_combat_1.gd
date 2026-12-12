class_name PlayerCombat
extends Node
## Handles the player's 3-hit light combo, heavy attack, input buffering,
## forward attack lunges, hitbox activation, and punch box visuals.

enum AttackPhase { NONE, STARTUP, ACTIVE, RECOVERY }
enum AttackType { NONE, LIGHT_1, LIGHT_2, LIGHT_3, HEAVY }

# --- Light Attack 1 Tuning ---
@export_group("Light Attack 1")
@export var light_1_startup: float = 0.07
@export var light_1_active: float = 0.10
@export var light_1_recovery: float = 0.12
@export var light_1_damage: float = 15.0
@export var light_1_knockback_horizontal: float = 3.5
@export var light_1_knockback_up: float = 0.0
@export var light_1_lunge: float = 5.5

# --- Light Attack 2 Tuning ---
@export_group("Light Attack 2")
@export var light_2_startup: float = 0.07
@export var light_2_active: float = 0.10
@export var light_2_recovery: float = 0.12
@export var light_2_damage: float = 18.0
@export var light_2_knockback_horizontal: float = 4.0
@export var light_2_knockback_up: float = 0.0
@export var light_2_lunge: float = 6.0

# --- Light Attack 3 Tuning (Combo Finisher) ---
@export_group("Light Attack 3")
@export var light_3_startup: float = 0.10
@export var light_3_active: float = 0.12
@export var light_3_recovery: float = 0.18
@export var light_3_damage: float = 28.0
@export var light_3_knockback_horizontal: float = 10.0
@export var light_3_knockback_up: float = 3.0
@export var light_3_lunge: float = 7.5

# --- Heavy Attack Tuning ---
@export_group("Heavy Attack")
@export var heavy_startup: float = 0.15
@export var heavy_active: float = 0.14
@export var heavy_recovery: float = 0.22
@export var heavy_to_light_cancel_delay: float = 0.08
@export var heavy_damage: float = 40.0
@export var heavy_knockback_horizontal: float = 13.0
@export var heavy_knockback_up: float = 4.5
@export var heavy_lunge: float = 8.5
@export var heavy_hitbox_scale: Vector3 = Vector3(1.25, 1.15, 1.3)

# --- Charged Heavy Tuning ---
# Hold the heavy button after the wind-up to charge. Release after charge_time_needed
# for a POWERED hit with the pixelated anime impact frame.
@export_group("Charged Heavy")
@export var charge_time_needed: float = 0.6
@export var charge_damage_multiplier: float = 1.8
@export var charge_knockback_multiplier: float = 1.5
@export var charge_box_max_scale: float = 2.2

# --- Game Feel Tuning ---
@export_group("Game Feel")
@export var light_hit_stop: float = 0.04
@export var heavy_hit_stop: float = 0.08
@export var heavy_shake_strength: float = 0.22
@export var heavy_shake_duration: float = 0.18

# --- Visual Punch Tuning ---
@export_group("Visuals")
@export var punch_windup_z: float = -0.28
@export var light_punch_extend_z: float = -0.95
@export var heavy_punch_extend_z: float = -1.15
@export var punch_return_speed: float = 18.0

@onready var _player: CharacterBody3D = get_parent() as CharacterBody3D
@onready var _visuals: Node3D = $"../Visuals"
@onready var _facing_box: MeshInstance3D = $"../Visuals/FacingBox"
@onready var _hitbox: Hitbox = $"../Visuals/Hitbox"

var _phase: AttackPhase = AttackPhase.NONE
var _current_attack: AttackType = AttackType.NONE
var _phase_timer: float = 0.0
var _buffered_light: bool = false
var _buffered_heavy: bool = false

# Active attack parameters stored when an attack begins.
var _active_time: float = 0.0
var _recovery_time: float = 0.0
var _knockback_horizontal: float = 0.0
var _knockback_up: float = 0.0
var _facing_box_rest_pos: Vector3 = Vector3.ZERO
var _charge_timer: float = 0.0
var _is_charged: bool = false


func _ready() -> void:
	_facing_box_rest_pos = _facing_box.position
	_hitbox.hit_confirmed.connect(_on_hitbox_hit_confirmed)


func _process(delta: float) -> void:
	# Smoothly return the front box to its rest position when not winding up or punching.
	if _phase == AttackPhase.NONE or _phase == AttackPhase.RECOVERY:
		_facing_box.position = _facing_box.position.lerp(_facing_box_rest_pos, minf(1.0, punch_return_speed * delta))


## Starts the 3-hit light attack combo from hit 1.
func start_light_attack(move_dir: Vector3) -> void:
	_begin_attack(AttackType.LIGHT_1, move_dir)


## Starts the heavy attack.
func start_heavy_attack(move_dir: Vector3) -> void:
	_begin_attack(AttackType.HEAVY, move_dir)


## Returns true when the current attack is in recovery (so a dodge can cancel it).
func can_dodge_cancel() -> bool:
	# You can also dodge out of a heavy attack while charging it.
	return _phase == AttackPhase.RECOVERY or (_phase == AttackPhase.STARTUP and _charge_timer > 0.0)


## Immediately stops the current attack (used when dodge-cancelling recovery).
func cancel_attack() -> void:
	_finish_attack()


## Advances the current attack's startup -> active -> recovery phases.
## Returns true while still attacking, or false when the attack/combo has finished.
func process_attack(delta: float, move_dir: Vector3) -> bool:
	if _phase == AttackPhase.NONE:
		return false

	# Input buffer: queue follow-up light or heavy attacks during the current swing.
	if _current_attack == AttackType.LIGHT_1 or _current_attack == AttackType.LIGHT_2 or _current_attack == AttackType.LIGHT_3:
		if (_current_attack == AttackType.LIGHT_1 or _current_attack == AttackType.LIGHT_2) and Input.is_action_just_pressed("light_attack"):
			_buffered_light = true
			_buffered_heavy = false
		elif Input.is_action_just_pressed("heavy_attack"):
			_buffered_heavy = true
			_buffered_light = false
	elif _current_attack == AttackType.HEAVY:
		if Input.is_action_just_pressed("light_attack"):
			_buffered_light = true

	_phase_timer -= delta

	if _phase == AttackPhase.STARTUP:
		# Pull the front box slightly back during wind-up.
		var windup_pos := Vector3(_facing_box_rest_pos.x, _facing_box_rest_pos.y, punch_windup_z)
		_facing_box.position = _facing_box.position.lerp(windup_pos, minf(1.0, punch_return_speed * delta))

		if _phase_timer <= 0.0:
			# Heavy attack: keep holding the button to CHARGE. Release to swing.
			if _current_attack == AttackType.HEAVY and Input.is_action_pressed("heavy_attack"):
				_charge_timer = minf(_charge_timer + delta, charge_time_needed)
				# The front box grows while charging so you can see the power building.
				var ratio: float = _charge_timer / charge_time_needed
				_facing_box.scale = Vector3.ONE * lerpf(1.0, charge_box_max_scale, ratio)
			else:
				_is_charged = _current_attack == AttackType.HEAVY and _charge_timer >= charge_time_needed
				_enter_active_phase()

	elif _phase == AttackPhase.ACTIVE:
		if _phase_timer <= 0.0:
			_enter_recovery_phase()

	elif _phase == AttackPhase.RECOVERY:
		# Allow any Light attack's recovery to cancel immediately into a buffered Heavy attack.
		if _buffered_heavy:
			_buffered_heavy = false
			_begin_attack(AttackType.HEAVY, move_dir)
			return true

		# Allow Heavy recovery to cancel into a Light attack after heavy_to_light_cancel_delay.
		if _current_attack == AttackType.HEAVY and _buffered_light:
			var recovery_elapsed: float = _recovery_time - _phase_timer
			if recovery_elapsed >= heavy_to_light_cancel_delay:
				_buffered_light = false
				_begin_attack(AttackType.LIGHT_1, move_dir)
				return true

		if _phase_timer <= 0.0:
			# Chain into the next buffered combo hit, or return to movement.
			if _buffered_light:
				_buffered_light = false
				if _current_attack == AttackType.LIGHT_1:
					_begin_attack(AttackType.LIGHT_2, move_dir)
					return true
				elif _current_attack == AttackType.LIGHT_2:
					_begin_attack(AttackType.LIGHT_3, move_dir)
					return true

			_finish_attack()
			return false

	return true


func _begin_attack(attack_type: AttackType, move_dir: Vector3) -> void:
	_current_attack = attack_type
	_phase = AttackPhase.STARTUP
	_buffered_light = false
	_buffered_heavy = false
	_charge_timer = 0.0
	_is_charged = false
	_facing_box.scale = Vector3.ONE
	_hitbox.triggers_impact_frame = false
	_hitbox.deactivate()

	# Turn toward the player's held input direction when starting an attack.
	if move_dir.length_squared() > 0.001:
		_visuals.rotation.y = atan2(-move_dir.x, -move_dir.z)

	var lunge_speed: float = 0.0

	# Tell enemies whether this is a heavy hit (heavy hits on a staggered enemy = riposte).
	_hitbox.is_heavy = (attack_type == AttackType.HEAVY)

	match attack_type:
		AttackType.LIGHT_1:
			_phase_timer = light_1_startup
			_active_time = light_1_active
			_recovery_time = light_1_recovery
			_hitbox.damage = light_1_damage
			_hitbox.is_powered = false
			_hitbox.scale = Vector3.ONE
			_knockback_horizontal = light_1_knockback_horizontal
			_knockback_up = light_1_knockback_up
			lunge_speed = light_1_lunge
		AttackType.LIGHT_2:
			_phase_timer = light_2_startup
			_active_time = light_2_active
			_recovery_time = light_2_recovery
			_hitbox.damage = light_2_damage
			_hitbox.is_powered = false
			_hitbox.scale = Vector3.ONE
			_knockback_horizontal = light_2_knockback_horizontal
			_knockback_up = light_2_knockback_up
			lunge_speed = light_2_lunge
		AttackType.LIGHT_3:
			_phase_timer = light_3_startup
			_active_time = light_3_active
			_recovery_time = light_3_recovery
			_hitbox.damage = light_3_damage
			_hitbox.is_powered = false
			_hitbox.scale = Vector3.ONE
			_knockback_horizontal = light_3_knockback_horizontal
			_knockback_up = light_3_knockback_up
			lunge_speed = light_3_lunge
		AttackType.HEAVY:
			_phase_timer = heavy_startup
			_active_time = heavy_active
			_recovery_time = heavy_recovery
			_hitbox.damage = heavy_damage
			_hitbox.is_powered = true
			_hitbox.scale = heavy_hitbox_scale
			_knockback_horizontal = heavy_knockback_horizontal
			_knockback_up = heavy_knockback_up
			lunge_speed = heavy_lunge

	# Apply a small forward lunge in the direction Visuals is facing (-Z).
	var forward: Vector3 = -_visuals.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	_player.velocity.x = forward.x * lunge_speed
	_player.velocity.z = forward.z * lunge_speed


func _enter_active_phase() -> void:
	_phase = AttackPhase.ACTIVE
	_phase_timer = _active_time

	# Compute world-space knockback vector along the player's facing direction.
	var forward: Vector3 = -_visuals.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	_hitbox.knockback = (forward * _knockback_horizontal) + (Vector3.UP * _knockback_up)

	# Fully charged heavy = POWERED hit: more damage and knockback, plus the impact frame.
	_facing_box.scale = Vector3.ONE
	if _is_charged:
		_hitbox.damage *= charge_damage_multiplier
		_hitbox.knockback *= charge_knockback_multiplier
		_hitbox.triggers_impact_frame = true

	# Punch the front box forward while the hitbox is active.
	var extend_z: float = heavy_punch_extend_z if _current_attack == AttackType.HEAVY else light_punch_extend_z
	_facing_box.position = Vector3(_facing_box_rest_pos.x, _facing_box_rest_pos.y, extend_z)

	_hitbox.activate()


func _enter_recovery_phase() -> void:
	_phase = AttackPhase.RECOVERY
	_phase_timer = _recovery_time
	_hitbox.deactivate()


func _finish_attack() -> void:
	_phase = AttackPhase.NONE
	_current_attack = AttackType.NONE
	_phase_timer = 0.0
	_buffered_light = false
	_buffered_heavy = false
	_charge_timer = 0.0
	_is_charged = false
	_facing_box.scale = Vector3.ONE
	_hitbox.deactivate()
	_hitbox.scale = Vector3.ONE


func _on_hitbox_hit_confirmed(hurtbox: Area3D) -> void:
	# Fully charged hit: anime impact frame centred on the target.
	if _hitbox.triggers_impact_frame:
		GameFeel.impact_frame(hurtbox.global_position + Vector3.UP * 0.1)
		return

	if _hitbox.is_powered:
		GameFeel.hit_stop(heavy_hit_stop)
		GameFeel.camera_shake(heavy_shake_strength, heavy_shake_duration)
	else:
		GameFeel.hit_stop(light_hit_stop)
