extends Node
## Global singleton (Autoload) for combat "game feel" effects:
## hit-stop, camera shake, and the anime-style pixelated IMPACT FRAME.
## Configured in Project Settings -> Autoload as "GameFeel".

## Emitted when any script requests a camera shake; ThirdPersonCamera listens to this.
signal shake_requested(strength: float, duration: float)

## How slow time becomes during hit-stop (0.05 = 5% speed, almost frozen).
@export var hit_stop_time_scale: float = 0.05

@export_group("Impact Frame")
## Total freeze time when an impact frame happens (seconds).
@export var impact_hit_stop: float = 0.12
## Size of the pixelated circle at the start (1.0 = screen height).
@export var impact_radius_start: float = 0.28
## How long the circle takes to shrink away (real seconds).
@export var impact_duration: float = 0.35
## Chunkiness of the pixels at the start and at the end.
@export var impact_pixel_size_start: float = 22.0
@export var impact_pixel_size_end: float = 6.0
## Fewer levels = harsher, more "anime" colors (2-6 works well).
@export var impact_posterize_levels: float = 3.0
@export var impact_shake_strength: float = 0.35
@export var impact_shake_duration: float = 0.25
## Quick white flash at the moment of impact (0 = none).
@export var impact_flash_alpha: float = 0.55

var _hit_stop_timer: Timer
var _impact_layer: CanvasLayer
var _impact_rect: ColorRect
var _impact_material: ShaderMaterial
var _flash_rect: ColorRect
var _impact_tween: Tween


func _ready() -> void:
	# Keep GameFeel running even if the scene tree is ever paused.
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Create a reusable Timer that ignores Engine.time_scale so it counts real seconds.
	_hit_stop_timer = Timer.new()
	_hit_stop_timer.one_shot = true
	_hit_stop_timer.ignore_time_scale = true
	_hit_stop_timer.timeout.connect(_on_hit_stop_timeout)
	add_child(_hit_stop_timer)

	_setup_impact_layer()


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


## Anime-style impact frame: freeze, white flash, and a pixelated circle around the
## hit point that shrinks away. world_position is where the hit landed in the 3D world.
func impact_frame(world_position: Vector3) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(world_position):
		return

	# Convert the 3D hit position into screen coordinates (0-1) for the shader.
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	var center: Vector2 = cam.unproject_position(world_position) / screen_size

	hit_stop(impact_hit_stop)
	camera_shake(impact_shake_strength, impact_shake_duration)

	_impact_material.set_shader_parameter("center", center)
	_impact_material.set_shader_parameter("posterize_levels", impact_posterize_levels)
	_impact_material.set_shader_parameter("radius", impact_radius_start)
	_impact_material.set_shader_parameter("pixel_size", impact_pixel_size_start)
	_impact_rect.visible = true

	# Quick white flash.
	_flash_rect.color.a = impact_flash_alpha
	_flash_rect.visible = impact_flash_alpha > 0.0

	if _impact_tween != null and _impact_tween.is_valid():
		_impact_tween.kill()

	# This tween ignores time_scale, so the effect plays in real time even during the freeze.
	_impact_tween = create_tween()
	_impact_tween.set_ignore_time_scale(true)
	_impact_tween.set_parallel(true)
	_impact_tween.tween_method(_set_impact_radius, impact_radius_start, 0.0, impact_duration).set_ease(Tween.EASE_IN)
	_impact_tween.tween_method(_set_impact_pixel_size, impact_pixel_size_start, impact_pixel_size_end, impact_duration)
	_impact_tween.tween_property(_flash_rect, "color:a", 0.0, 0.1)
	_impact_tween.set_parallel(false)
	_impact_tween.tween_callback(_end_impact)


func _setup_impact_layer() -> void:
	# A full-screen layer drawn on top of the game, using the pixelate shader.
	_impact_layer = CanvasLayer.new()
	_impact_layer.layer = 100
	add_child(_impact_layer)

	_impact_material = ShaderMaterial.new()
	_impact_material.shader = load("res://shaders/impact_pixelate.gdshader")
	_impact_material.set_shader_parameter("radius", 0.0)

	_impact_rect = ColorRect.new()
	_impact_rect.material = _impact_material
	_impact_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_impact_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact_rect.visible = false # hidden when idle so it costs nothing
	_impact_layer.add_child(_impact_rect)

	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.visible = false
	_impact_layer.add_child(_flash_rect)


func _set_impact_radius(value: float) -> void:
	_impact_material.set_shader_parameter("radius", value)


func _set_impact_pixel_size(value: float) -> void:
	_impact_material.set_shader_parameter("pixel_size", value)


func _end_impact() -> void:
	_impact_material.set_shader_parameter("radius", 0.0)
	_impact_rect.visible = false
	_flash_rect.visible = false


func _on_hit_stop_timeout() -> void:
	# Restore normal game speed once the hit-stop timer finishes.
	Engine.time_scale = 1.0
