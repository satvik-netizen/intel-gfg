class_name Hitbox
extends Area3D
## Attack area that detects Hurtboxes ONLY while an attack is in its active phase.
## Use collision layers so Player Hitboxes only collide with Enemy Hurtboxes (never self).

## Emitted when this hitbox lands a valid hit on a Hurtbox.
signal hit_confirmed(hurtbox: Area3D)

## Damage dealt when this hitbox hits a Hurtbox.
@export var damage: float = 10.0
## World-space knockback velocity applied to the target when hit.
@export var knockback: Vector3 = Vector3.ZERO
## True for heavy/powered attacks (used for stronger hit-stop, camera shake, and later impact frames).
@export var is_powered: bool = false
## True when this hitbox comes from a Heavy attack (used for Riposte checks on staggered targets).
@export var is_heavy: bool = false
## True for a fully charged attack: triggers the pixelated anime impact frame on hit.
@export var triggers_impact_frame: bool = false
## Optional reference to the character node that owns this hitbox (so parries/blocks can affect the attacker).
@export var attacker: Node = null

## Optional child MeshInstance3D used to visualize the hitbox while active.
@onready var debug_mesh: MeshInstance3D = get_node_or_null("DebugMesh") as MeshInstance3D

# Tracks which Hurtboxes were already hit during the current active window,
# so a single swing can never hit the same target twice.
var _hit_targets: Array[Area3D] = []


func _ready() -> void:
	# Start inactive so the hitbox never detects anything outside an attack's active window.
	monitoring = false
	monitorable = false
	if debug_mesh != null:
		debug_mesh.visible = false

	area_entered.connect(_on_area_entered)


## Turns on the hitbox for an attack's active frames and resets the per-attack hit list.
func activate() -> void:
	_hit_targets.clear()
	# set_deferred = change it at a safe moment. Changing these directly while Godot is
	# in the middle of a hit callback (e.g. a parry) causes errors and a stuck hitbox.
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)
	if debug_mesh != null:
		debug_mesh.visible = true


## Turns off the hitbox when the attack leaves its active phase (or is cancelled).
func deactivate() -> void:
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if debug_mesh != null:
		debug_mesh.visible = false


## Records a Hurtbox as hit for this attack. Returns false if it was already hit.
func try_register_hit(hurtbox: Area3D) -> bool:
	if _hit_targets.has(hurtbox):
		return false
	_hit_targets.append(hurtbox)
	return true


func _on_area_entered(area: Area3D) -> void:
	if not monitoring:
		return

	if not area.has_method("receive_hit"):
		return

	# Ensure this attack only hits each target once.
	if not try_register_hit(area):
		return

	# Notify the Hurtbox (which emits hit_received) and emit hit_confirmed for attacker feedback.
	area.receive_hit(self)
	hit_confirmed.emit(area)
