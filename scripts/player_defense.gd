class_name PlayerDefense
extends Node
## Handles player health, hit flashes, blocking (damage reduction),
## timed parries (0 damage, spark flash, hit-stop, camera shake, attacker stagger),
## and the player health bar HUD.

# --- Health Tuning ---
@export_group("Health")
@export var max_health: float = 100.0
@export var reset_delay_at_zero: float = 1.0
@export var hit_flash_duration: float = 0.12
@export var hit_flash_color: Color = Color(1.0, 0.25, 0.25, 1.0)

# --- Block Tuning ---
@export_group("Block")
@export_range(0.0, 1.0, 0.05) var block_damage_reduction: float = 0.8
@export var block_speed_multiplier: float = 0.45
@export var block_knockback_multiplier: float = 0.35
@export var block_box_color: Color = Color(0.35, 0.7, 1.0, 1.0)

# --- Parry Tuning ---
@export_group("Parry")
@export var parry_window: float = 0.15
@export var parry_cooldown: float = 0.4
@export var parry_hit_stop: float = 0.12
@export var parry_shake_strength: float = 0.16
@export var parry_shake_duration: float = 0.15
@export var parry_box_color: Color = Color(0.5, 1.0, 1.0, 1.0)
@export var parry_spark_duration: float = 0.22
@export var parry_spark_color: Color = Color(1.0, 0.95, 0.55, 1.0)

@onready var _player: CharacterBody3D = get_parent() as CharacterBody3D
@onready var _body_mesh: MeshInstance3D = $"../Visuals/BodyMesh"
@onready var _facing_box: MeshInstance3D = $"../Visuals/FacingBox"
@onready var _hurtbox: Hurtbox = $"../Hurtbox"
@onready var _health_bar: ProgressBar = $"../HUD/HealthPanel/VBox/HealthBar"
@onready var _health_label: Label = $"../HUD/HealthPanel/VBox/HealthLabel"

var _current_health: float = 100.0
var _is_blocking: bool = false
var _parry_timer: float = 0.0
var _parry_cooldown_timer: float = 0.0
var _flash_timer: float = 0.0
var _reset_timer: float = 0.0

var _body_material: StandardMaterial3D
var _normal_body_color: Color = Color(0.25, 0.55, 0.9, 1.0)
var _facing_material: StandardMaterial3D
var _normal_facing_color: Color = Color(1.0, 0.85, 0.2, 1.0)


func _ready() -> void:
	_current_health = max_health

	# Create independent material instances for hit flashes and block/parry visual cues.
	var existing_body_mat: Material = _body_mesh.get_active_material(0)
	if existing_body_mat is StandardMaterial3D:
		_normal_body_color = (existing_body_mat as StandardMaterial3D).albedo_color
	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = _normal_body_color
	_body_mesh.set_surface_override_material(0, _body_material)

	var existing_facing_mat: Material = _facing_box.get_active_material(0)
	if existing_facing_mat is StandardMaterial3D:
		_normal_facing_color = (existing_facing_mat as StandardMaterial3D).albedo_color
	_facing_material = StandardMaterial3D.new()
	_facing_material.albedo_color = _normal_facing_color
	_facing_box.set_surface_override_material(0, _facing_material)

	_hurtbox.hit_received.connect(_on_hurtbox_hit_received)
	_setup_health_ui()
	_update_health_ui()


func _physics_process(delta: float) -> void:
	if _parry_timer > 0.0:
		_parry_timer -= delta
		if _parry_timer <= 0.0:
			_refresh_visuals()

	if _parry_cooldown_timer > 0.0:
		_parry_cooldown_timer -= delta

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_refresh_visuals()

	if _reset_timer > 0.0:
		_reset_timer -= delta
		if _reset_timer <= 0.0:
			_current_health = max_health
			_update_health_ui()


## Enters block state. Triggers the parry window if parry_cooldown has expired.
func start_block() -> void:
	_is_blocking = true
	if _parry_cooldown_timer <= 0.0:
		_parry_timer = parry_window
		_parry_cooldown_timer = parry_cooldown
	_refresh_visuals()


## Leaves block state (does not reset parry_cooldown so spamming block cannot bypass it).
func stop_block() -> void:
	_is_blocking = false
	_parry_timer = 0.0
	_refresh_visuals()


## Returns true while holding block.
func is_blocking() -> bool:
	return _is_blocking


func _on_hurtbox_hit_received(incoming_hitbox: Hitbox) -> void:
	# Dodge invincibility frames ignore incoming hits.
	if _player.get("is_invincible") == true:
		return

	# 1. Parry check: active parry window negates all damage and staggers the attacker.
	if _parry_timer > 0.0:
		_parry_timer = 0.0
		_spawn_parry_spark(incoming_hitbox)
		GameFeel.hit_stop(parry_hit_stop)
		GameFeel.camera_shake(parry_shake_strength, parry_shake_duration)

		if incoming_hitbox.attacker != null and incoming_hitbox.attacker.has_method("on_attack_parried"):
			incoming_hitbox.attacker.on_attack_parried()
		_refresh_visuals()
		return

	# 2. Block check: reduces damage by block_damage_reduction (80%) and adds posture to attacker.
	if _is_blocking:
		var reduced_damage: float = incoming_hitbox.damage * (1.0 - block_damage_reduction)
		_apply_damage(reduced_damage, incoming_hitbox.knockback * block_knockback_multiplier)
		if incoming_hitbox.attacker != null and incoming_hitbox.attacker.has_method("on_attack_blocked"):
			incoming_hitbox.attacker.on_attack_blocked()
		return

	# 3. Direct unblocked hit: full damage, knockback, and flash.
	_apply_damage(incoming_hitbox.damage, incoming_hitbox.knockback)


func _apply_damage(amount: float, knockback: Vector3) -> void:
	_current_health = maxf(0.0, _current_health - amount)
	_player.velocity.x = knockback.x
	_player.velocity.z = knockback.z
	if knockback.y > 0.0:
		_player.velocity.y = knockback.y

	_flash_timer = hit_flash_duration
	_refresh_visuals()
	_update_health_ui()

	if _current_health <= 0.0 and _reset_timer <= 0.0:
		_reset_timer = reset_delay_at_zero


func _refresh_visuals() -> void:
	if _flash_timer > 0.0:
		_body_material.albedo_color = hit_flash_color
		_body_material.emission_enabled = true
		_body_material.emission = hit_flash_color
		_body_material.emission_energy_multiplier = 0.7
	else:
		_body_material.albedo_color = _normal_body_color
		_body_material.emission_enabled = false

	if _parry_timer > 0.0:
		_facing_material.albedo_color = parry_box_color
		_facing_material.emission_enabled = true
		_facing_material.emission = parry_box_color
		_facing_material.emission_energy_multiplier = 0.8
	elif _is_blocking:
		_facing_material.albedo_color = block_box_color
		_facing_material.emission_enabled = false
	else:
		_facing_material.albedo_color = _normal_facing_color
		_facing_material.emission_enabled = false


func _spawn_parry_spark(incoming_hitbox: Hitbox) -> void:
	var contact_pos: Vector3 = _hurtbox.global_position.lerp(incoming_hitbox.global_position, 0.5)

	var spark_root := Node3D.new()
	var parent_node: Node = _player.get_parent() if _player.get_parent() != null else get_tree().current_scene
	parent_node.add_child(spark_root)
	spark_root.global_position = contact_pos

	# Bright expanding/fading core flash sphere.
	var mesh_instance := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = parry_spark_color
	sphere.material = mat
	mesh_instance.mesh = sphere
	spark_root.add_child(mesh_instance)

	# Brief point light burst at the contact point.
	var light := OmniLight3D.new()
	light.light_color = parry_spark_color
	light.light_energy = 6.0
	light.omni_range = 4.0
	spark_root.add_child(light)

	var tween: Tween = spark_root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(mesh_instance, "scale", Vector3.ONE * 2.8, parry_spark_duration).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, parry_spark_duration).set_ease(Tween.EASE_IN)
	tween.tween_property(light, "light_energy", 0.0, parry_spark_duration).set_ease(Tween.EASE_OUT)
	tween.set_parallel(false)
	tween.tween_callback(spark_root.queue_free)


func _setup_health_ui() -> void:
	_health_bar.max_value = max_health

	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.12, 0.12, 0.14, 0.9)
	bg_style.set_corner_radius_all(4)

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = Color(0.22, 0.82, 0.35, 1.0)
	fill_style.set_corner_radius_all(4)

	_health_bar.add_theme_stylebox_override("background", bg_style)
	_health_bar.add_theme_stylebox_override("fill", fill_style)


func _update_health_ui() -> void:
	_health_bar.value = _current_health
	_health_label.text = "HP: %d / %d" % [int(round(_current_health)), int(round(max_health))]
