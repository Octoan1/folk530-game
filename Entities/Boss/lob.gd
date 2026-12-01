class_name Lob
extends Node2D

signal landed ## Emitted when the arc finishes, just before the node frees itself.

## Flies a sprite from one point to another along an arc, then lands.
## [param texture] The picture to show.
## [param start_world] Where the arc starts.
## [param end_world] Where it lands.
## [param height] How high the arc peaks above the straight line, in pixels.
## [param duration] Seconds the flight takes.
func fly(texture: Texture2D, start_world: Vector2, end_world: Vector2, height: float, duration: float) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	add_child(sprite)
	z_index = 10
	position = start_world
	var tween: Tween = create_tween()
	tween.tween_method(_set_progress.bind(start_world, end_world, height), 0.0, 1.0, duration)
	tween.tween_callback(_land)

## Places the sprite along the arc.
## [param t] How far along the flight it is, from 0 to 1.
## [param start_world] Where the arc starts.
## [param end_world] Where it lands.
## [param height] The peak height of the arc.
func _set_progress(t: float, start_world: Vector2, end_world: Vector2, height: float) -> void:
	position = start_world.lerp(end_world, t) + Vector2(0.0, -4.0 * height * t * (1.0 - t))

## Announces the landing, then removes the sprite.
func _land() -> void:
	landed.emit()
	queue_free()
