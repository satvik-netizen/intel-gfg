extends CharacterBody3D
## Training dummy that takes damage, flashes white, gets knocked back,
## shows floating damage numbers, tips over at 0 HP, and respawns.

# --- Health & Respawn ---
@export var max_health: float = 100.0
@export var respawn_time: float = 2.0
@export var tip_over_duration: float = 0.25

# --- Hit Feedback ---
@export var flash_duration: float = 0.1
@export var normal_color: Color = Color(0.95, 0.48, 0.1, 1.0)
@export var flash_color: Color = Color.WHITE

# --- Physics & Knockback ---
@export var knockback_friction: float = 18.0
@export var gravity_scale: float = 3.5

# --- Floating Damage Numbers ---
@export var damage_number_height: float = 2.0
@export var damage_number_rise_distance: float = 1.1
@export var damage_number_duration: float = 0.65

@onready var visuals: Node3D = $Visuals
@onready var body_mesh: MeshInstance3D = $Visuals/BodyMesh
@onready var body_collision: CollisionShape3D = $CollisionShape3D
@onready var hurtbox: Hurtbox = $Hurtbox

var _current_health: float = 100.0
var _is_dead: bool = false
var _flash_timer: float = 0.0
var _respawn_timer: float = 0.0
var _spawn_position: Vector3 = Vector3.ZERO
var _material: StandardMaterial3D
var _base_gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var _tip_tween: Tween


func _ready() -> void:
	_current_health = max_health
	_spawn_position = global_position

	# Give each dummy its own material copy so flashing one does not flash the others.
	_material = StandardMaterial3D.new()
	_material.albedo_color = normal_color
	body_mesh.set_surface_override_material(0, _material)

	hurtbox.hit_received.connect(_on_hurtbox_hit_received)


func _physics_process(delta: float) -> void:
	# Count down the white flash timer.
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_set_flash(false)

	# Count down respawn while tipped over.
	if _is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		return

	# Apply gravity so knockback arcs land back on the floor.
	if not is_on_floor():
		velocity.y -= _base_gravity * gravity_scale * delta

	# Gradually slow down horizontal knockback velocity.
	velocity.x = move_toward(velocity.x, 0.0, knockback_friction * delta)
	velocity.z = move_toward(velocity.z, 0.0, knockback_friction * delta)

	move_and_slide()


func _on_hurtbox_hit_received(hitbox: Hitbox) -> void:
	if _is_dead:
		return

	_current_health = maxf(0.0, _current_health - hitbox.damage)

	# Flash white for flash_duration seconds.
	_set_flash(true)
	_flash_timer = flash_duration

	# Apply the incoming knockback vector.
	velocity = hitbox.knockback

	# Pop up a floating damage number above the dummy.
	_spawn_damage_number(hitbox.damage, hitbox.is_powered)

	if _current_health <= 0.0:
		_die()


func _set_flash(active: bool) -> void:
	if active:
		_material.albedo_color = flash_color
		_material.emission_enabled = true
		_material.emission = flash_color
		_material.emission_energy_multiplier = 0.65
	else:
		_material.albedo_color = normal_color
		_material.emission_enabled = false


func _spawn_damage_number(amount: float, is_powered: bool) -> void:
	var label := Label3D.new()
	label.text = str(int(round(amount)))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 56 if is_powered else 44
	label.pixel_size = 0.01
	label.outline_size = 10
	label.modulate = Color(1.0, 0.35, 0.2, 1.0) if is_powered else Color.WHITE
	label.outline_modulate = Color(0.0, 0.0, 0.0, 1.0)

	var parent_node: Node = get_parent() if get_parent() != null else get_tree().current_scene
	parent_node.add_child(label)

	# Add a small random horizontal offset so rapid combo numbers don't overlap identically.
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
	_is_dead = true
	_respawn_timer = respawn_time

	# Disable collisions and hurtbox while tipped over (deferred because we are in a physics callback).
	body_collision.set_deferred("disabled", true)
	hurtbox.set_deferred("monitorable", false)

	# Tip the capsule over onto the floor.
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
	_current_health = max_health
	velocity = Vector3.ZERO
	global_position = _spawn_position

	visuals.rotation = Vector3.ZERO
	visuals.position = Vector3.ZERO
	_flash_timer = 0.0
	_set_flash(false)

	body_collision.disabled = false
	hurtbox.monitorable = true
