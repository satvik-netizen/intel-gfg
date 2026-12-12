extends CharacterBody3D
## Training dummy that attacks on a timer, has a posture meter, enters STAGGER
## when posture fills (or when parried), takes 3x Riposte damage when staggered,
## shows overhead HP/posture bars, and respawns after hitting 0 HP.

enum AttackPhase { IDLE, TELL, ACTIVE }

# --- Health & Respawn ---
@export_group("Health & Respawn")
@export var max_health: float = 100.0
@export var respawn_time: float = 2.0
@export var tip_over_duration: float = 0.25

# --- Attack Tuning ---
@export_group("Dummy Attack")
@export var attack_interval: float = 3.0
@export var attack_range: float = 3.0
@export var tell_duration: float = 0.5
@export var attack_active_duration: float = 0.2
@export var attack_damage: float = 20.0
@export var attack_knockback_horizontal: float = 5.0
@export var attack_knockback_up: float = 1.5

# --- Posture & Stagger Tuning ---
@export_group("Posture & Stagger")
@export var max_posture: float = 100.0
@export var posture_from_normal_hit: float = 15.0
@export var posture_from_blocked_hit: float = 12.0
@export var posture_from_parry: float = 100.0
@export var parry_always_staggers: bool = true
@export var stagger_duration: float = 1.5
@export var posture_recovery_delay: float = 2.0
@export var posture_recovery_rate: float = 12.0
@export var stagger_sway_angle_degrees: float = 10.0
@export var stagger_sway_speed: float = 10.0

# --- Riposte Tuning ---
@export_group("Riposte")
@export var riposte_damage_multiplier: float = 3.0
@export var riposte_knockback_multiplier: float = 1.8
@export var riposte_hit_stop: float = 0.12
@export var riposte_shake_strength: float = 0.32
@export var riposte_shake_duration: float = 0.22

# --- Hit Feedback & Colors ---
@export_group("Visual Feedback")
@export var flash_duration: float = 0.1
@export var normal_color: Color = Color(0.95, 0.48, 0.1, 1.0)
@export var flash_color: Color = Color.WHITE
@export var tell_color: Color = Color(0.95, 0.12, 0.12, 1.0)
@export var stagger_color: Color = Color(0.45, 0.55, 0.68, 1.0)

# --- Physics & Knockback ---
@export_group("Physics")
@export var knockback_friction: float = 18.0
@export var gravity_scale: float = 3.5

# --- Floating Damage Numbers ---
@export_group("Damage Numbers")
@export var damage_number_height: float = 2.0
@export var damage_number_rise_distance: float = 1.1
@export var damage_number_duration: float = 0.65

@onready var visuals: Node3D = $Visuals
@onready var body_mesh: MeshInstance3D = $Visuals/BodyMesh
@onready var body_collision: CollisionShape3D = $CollisionShape3D
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var hitbox: Hitbox = $Visuals/Hitbox
@onready var status_sprite: Sprite3D = $StatusSprite
@onready var status_viewport: SubViewport = $StatusViewport
@onready var health_bar: ProgressBar = $StatusViewport/BarsContainer/HealthBar
@onready var posture_bar: ProgressBar = $StatusViewport/BarsContainer/PostureBar

var _current_health: float = 100.0
var _current_posture: float = 0.0
var _is_dead: bool = false
var _is_staggered: bool = false

var _flash_timer: float = 0.0
var _respawn_timer: float = 0.0
var _stagger_timer: float = 0.0
var _stagger_elapsed: float = 0.0
var _posture_recovery_timer: float = 0.0

var _attack_phase: AttackPhase = AttackPhase.IDLE
var _attack_cooldown_timer: float = 0.0
var _attack_phase_timer: float = 0.0

var _spawn_position: Vector3 = Vector3.ZERO
var _material: StandardMaterial3D
var _base_gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var _tip_tween: Tween


func _ready() -> void:
	_current_health = max_health
	_current_posture = 0.0
	_spawn_position = global_position

	# Give each dummy its own material copy so color changes/flashes stay independent.
	_material = StandardMaterial3D.new()
	_material.albedo_color = normal_color
	body_mesh.set_surface_override_material(0, _material)

	# Wire hitbox ownership so the player knows which dummy swung on block/parry.
	hitbox.attacker = self
	hitbox.deactivate()

	hurtbox.hit_received.connect(_on_hurtbox_hit_received)

	_setup_overhead_bars()
	_update_overhead_bars()


func _physics_process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_refresh_body_color()

	if _is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	if _is_staggered:
		_process_stagger(delta)
	else:
		_process_posture_recovery(delta)
		_process_attack(delta)

	# Apply gravity so knockback arcs land back on the floor.
	if not is_on_floor():
		velocity.y -= _base_gravity * gravity_scale * delta

	# Gradually slow down horizontal knockback velocity.
	velocity.x = move_toward(velocity.x, 0.0, knockback_friction * delta)
	velocity.z = move_toward(velocity.z, 0.0, knockback_friction * delta)

	move_and_slide()


## Called by PlayerDefense when the player blocks (non-parry) this dummy's swing.
func on_attack_blocked() -> void:
	if _is_dead or _is_staggered:
		return
	add_posture(posture_from_blocked_hit)


## Called by PlayerDefense when the player parries this dummy's swing.
func on_attack_parried() -> void:
	if _is_dead:
		return

	_cancel_attack()
	add_posture(posture_from_parry)
	if parry_always_staggers and not _is_staggered:
		_enter_stagger()


## Adds posture to the dummy and triggers STAGGER if posture fills to max_posture.
func add_posture(amount: float) -> void:
	if _is_dead or _is_staggered or amount <= 0.0:
		return

	_current_posture = clampf(_current_posture + amount, 0.0, max_posture)
	_posture_recovery_timer = posture_recovery_delay
	_update_overhead_bars()

	if _current_posture >= max_posture:
		_enter_stagger()


func _process_stagger(delta: float) -> void:
	_stagger_timer -= delta
	_stagger_elapsed += delta

	# Sway side-to-side while staggered.
	var sway_rad: float = deg_to_rad(stagger_sway_angle_degrees) * sin(_stagger_elapsed * stagger_sway_speed)
	visuals.rotation.z = sway_rad

	if _stagger_timer <= 0.0:
		_exit_stagger()


func _process_posture_recovery(delta: float) -> void:
	if _current_posture <= 0.0:
		return

	if _posture_recovery_timer > 0.0:
		_posture_recovery_timer -= delta
		return

	_current_posture = maxf(0.0, _current_posture - posture_recovery_rate * delta)
	_update_overhead_bars()


func _process_attack(delta: float) -> void:
	match _attack_phase:
		AttackPhase.IDLE:
			if _attack_cooldown_timer > 0.0:
				_attack_cooldown_timer -= delta
				return

			var player: Node3D = _find_player()
			if player == null:
				return

			var to_player: Vector3 = player.global_position - global_position
			to_player.y = 0.0
			if to_player.length() <= attack_range:
				_start_attack_tell(to_player)

		AttackPhase.TELL:
			_attack_phase_timer -= delta
			if _attack_phase_timer <= 0.0:
				_start_attack_active()

		AttackPhase.ACTIVE:
			_attack_phase_timer -= delta
			if _attack_phase_timer <= 0.0:
				_finish_attack()


func _start_attack_tell(to_player: Vector3) -> void:
	if to_player.length_squared() > 0.001:
		visuals.rotation.y = atan2(-to_player.x, -to_player.z)

	_attack_phase = AttackPhase.TELL
	_attack_phase_timer = tell_duration
	_refresh_body_color()


func _start_attack_active() -> void:
	_attack_phase = AttackPhase.ACTIVE
	_attack_phase_timer = attack_active_duration

	var forward: Vector3 = -visuals.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()

	hitbox.damage = attack_damage
	hitbox.knockback = (forward * attack_knockback_horizontal) + (Vector3.UP * attack_knockback_up)
	hitbox.is_powered = false
	hitbox.is_heavy = false
	hitbox.activate()


func _finish_attack() -> void:
	hitbox.deactivate()
	_attack_phase = AttackPhase.IDLE
	_attack_cooldown_timer = attack_interval
	_refresh_body_color()


func _cancel_attack() -> void:
	hitbox.deactivate()
	_attack_phase = AttackPhase.IDLE
	_attack_phase_timer = 0.0
	_attack_cooldown_timer = attack_interval
	_refresh_body_color()


func _enter_stagger() -> void:
	_cancel_attack()
	_is_staggered = true
	_stagger_timer = stagger_duration
	_stagger_elapsed = 0.0
	_current_posture = max_posture
	_update_overhead_bars()
	_refresh_body_color()


func _exit_stagger() -> void:
	_is_staggered = false
	_stagger_timer = 0.0
	_current_posture = 0.0
	visuals.rotation.z = 0.0
	_update_overhead_bars()
	_refresh_body_color()


func _on_hurtbox_hit_received(incoming_hitbox: Hitbox) -> void:
	if _is_dead:
		return

	var final_damage: float = incoming_hitbox.damage
	var final_knockback: Vector3 = incoming_hitbox.knockback
	var is_riposte: bool = _is_staggered and incoming_hitbox.is_heavy

	if is_riposte:
		# Riposte: heavy attack on a staggered enemy = 3x damage, big knockback, powered hit.
		incoming_hitbox.is_powered = true
		final_damage *= riposte_damage_multiplier
		final_knockback *= riposte_knockback_multiplier
		GameFeel.hit_stop(riposte_hit_stop)
		GameFeel.camera_shake(riposte_shake_strength, riposte_shake_duration)
		# Anime impact frame: pixelated circle around the dummy's chest.
		GameFeel.impact_frame(global_position + Vector3.UP * 1.0)

	_current_health = maxf(0.0, _current_health - final_damage)
	velocity = final_knockback

	# Flash white briefly on hit.
	_flash_timer = flash_duration
	_refresh_body_color()

	_spawn_damage_number(final_damage, incoming_hitbox.is_powered or is_riposte, is_riposte)

	if _current_health <= 0.0:
		_update_overhead_bars()
		_die()
		return

	if is_riposte:
		# Consume stagger on riposte if the dummy survived.
		_exit_stagger()
	elif not _is_staggered:
		add_posture(posture_from_normal_hit)

	_update_overhead_bars()


func _refresh_body_color() -> void:
	if _flash_timer > 0.0:
		_material.albedo_color = flash_color
		_material.emission_enabled = true
		_material.emission = flash_color
		_material.emission_energy_multiplier = 0.65
	elif _is_staggered:
		_material.albedo_color = stagger_color
		_material.emission_enabled = false
	elif _attack_phase == AttackPhase.TELL:
		_material.albedo_color = tell_color
		_material.emission_enabled = true
		_material.emission = tell_color
		_material.emission_energy_multiplier = 0.4
	else:
		_material.albedo_color = normal_color
		_material.emission_enabled = false


func _spawn_damage_number(amount: float, is_powered: bool, is_riposte: bool) -> void:
	var label := Label3D.new()
	label.text = ("RIPOSTE! " + str(int(round(amount)))) if is_riposte else str(int(round(amount)))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 64 if is_riposte else (56 if is_powered else 44)
	label.pixel_size = 0.01
	label.outline_size = 10
	if is_riposte:
		label.modulate = Color(1.0, 0.85, 0.2, 1.0)
	elif is_powered:
		label.modulate = Color(1.0, 0.35, 0.2, 1.0)
	else:
		label.modulate = Color.WHITE
	label.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)

	var parent_node: Node = get_parent() if get_parent() != null else get_tree().current_scene
	parent_node.add_child(label)

	var random_offset := Vector3(randf_range(-0.25, 0.25), damage_number_height, randf_range(-0.25, 0.25))
	label.global_position = global_position + random_offset

	var tween: Tween = label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		label,
		"global_position:y",
		label.global_position.y + damage_number_rise_distance,
		damage_number_duration
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(label, "modulate:a", 0.0, damage_number_duration).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "outline_modulate:a", 0.0, damage_number_duration).set_ease(Tween.EASE_IN)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)


func _die() -> void:
	_cancel_attack()
	_is_staggered = false
	_is_dead = true
	_respawn_timer = respawn_time
	visuals.rotation.z = 0.0
	status_sprite.visible = false

	# Disable collisions and hurtbox while tipped over (deferred because we are in a physics callback).
	body_collision.set_deferred("disabled", true)
	hurtbox.set_deferred("monitorable", false)

	if _tip_tween != null and _tip_tween.is_valid():
		_tip_tween.kill()
	_tip_tween = create_tween()
	_tip_tween.set_parallel(true)
	_tip_tween.tween_property(visuals, "rotation:x", deg_to_rad(90.0), tip_over_duration).set_ease(Tween.EASE_IN)
	_tip_tween.tween_property(visuals, "position:y", 0.4, tip_over_duration).set_ease(Tween.EASE_IN)


func _respawn() -> void:
	if _tip_tween != null and _tip_tween.is_valid():
		_tip_tween.kill()

	_is_dead = false
	_is_staggered = false
	_current_health = max_health
	_current_posture = 0.0
	_attack_phase = AttackPhase.IDLE
	_attack_cooldown_timer = attack_interval
	velocity = Vector3.ZERO
	global_position = _spawn_position

	visuals.rotation = Vector3.ZERO
	visuals.position = Vector3.ZERO
	_flash_timer = 0.0
	_refresh_body_color()

	body_collision.disabled = false
	hurtbox.monitorable = true
	status_sprite.visible = true
	_update_overhead_bars()


func _setup_overhead_bars() -> void:
	# Bind each dummy's own SubViewport texture in code so instances stay independent.
	status_sprite.texture = status_viewport.get_texture()

	health_bar.max_value = max_health
	posture_bar.max_value = max_posture

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.1, 0.1, 0.12, 0.85)

	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color(0.9, 0.25, 0.22, 1.0)
	health_bar.add_theme_stylebox_override("background", bg_style)
	health_bar.add_theme_stylebox_override("fill", hp_fill)

	var posture_fill := StyleBoxFlat.new()
	posture_fill.bg_color = Color(0.95, 0.78, 0.18, 1.0)
	posture_bar.add_theme_stylebox_override("background", bg_style.duplicate())
	posture_bar.add_theme_stylebox_override("fill", posture_fill)


func _update_overhead_bars() -> void:
	health_bar.value = _current_health
	posture_bar.value = _current_posture


func _find_player() -> Node3D:
	var player_in_group: Node3D = get_tree().get_first_node_in_group("player") as Node3D
	if player_in_group != null:
		return player_in_group
	if get_parent() != null:
		return get_parent().get_node_or_null("Player") as Node3D
	return null
