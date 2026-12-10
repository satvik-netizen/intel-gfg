class_name Hurtbox
extends Area3D
## Receiving area attached to characters/dummies that can be hit by a Hitbox.
## Emits hit_received(hitbox) when struck.

## Emitted when an active Hitbox strikes this Hurtbox.
signal hit_received(hitbox: Hitbox)


func _ready() -> void:
	# Hurtboxes do not need to actively monitor; Hitboxes monitor for Hurtboxes during active frames.
	monitoring = false
	monitorable = true


## Called by a Hitbox when a valid, non-duplicate hit is detected.
func receive_hit(hitbox: Hitbox) -> void:
	hit_received.emit(hitbox)
