extends Node
## Global singleton (Autoload) for combat "game feel" effects like hit-stop and camera shake.
## Configured in Project Settings -> Autoload as "GameFeel".

## Emitted when any script requests a camera shake; ThirdPersonCamera listens to this.
signal shake_requested(strength: float, duration: float)

## How slow time becomes during hit-stop (0.05 = 5% speed, almost frozen).
@export var hit_stop_time_scale: float = 0.05

var _hit_stop_timer: Timer


func _ready() -> void:
	# Keep GameFeel running even if the scene tree is ever paused.
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Create a reusable Timer that ignores Engine.time_scale so it counts real seconds.
	_hit_stop_timer = Timer.new()
	_hit_stop_timer.one_shot = true
	_hit_stop_timer.ignore_time_scale = true
	_hit_stop_timer.timeout.connect(_on_hit_stop_timeout)
	add_child(_hit_stop_timer)


## Briefly slows down time to give hits weight and impact.
func hit_stop(duration: float) -> void:
	if duration <= 0.0:
		return

	Engine.time_scale = hit_stop_time_scale

	# If multiple targets are hit at once, keep whichever hit-stop lasts longer.
	if _hit_stop_timer.is_stopped() or duration > _hit_stop_timer.time_left:
		_hit_stop_timer.start(duration)


## Triggers a camera shake with the given strength (offset distance) and duration (seconds).
func camera_shake(strength: float, duration: float) -> void:
	if strength <= 0.0 or duration <= 0.0:
		return
	shake_requested.emit(strength, duration)


func _on_hit_stop_timeout() -> void:
	# Restore normal game speed once the hit-stop timer finishes.
	Engine.time_scale = 1.0
