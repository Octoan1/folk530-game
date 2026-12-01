class_name Tongue
extends Node2D

signal finished ## Emitted when the tongue has fully retracted, just before it frees itself.

@export var body_texture: Texture2D ## Art for one middle segment, 1 tile long and the full lane width.
@export var tip_texture: Texture2D ## Art for the end of the tongue.
@export var extend_time: float = 0.2 ## Seconds to reach full length.
@export var hold_time: float = 0.15 ## Seconds to stay fully out.
@export var retract_time: float = 0.2 ## Seconds to pull back.

var body_segments: Array[Sprite2D] = [] ## The middle sprites, nearest the mouth first.
var tip: Sprite2D ## The end of the tongue.
var tile_length: float = 16.0 ## World length of one segment.

## Builds the tongue and plays extend, hold and retract, then frees itself.
## [param start_world] World position of the middle of the first row of tongue cells.
## [param direction] The direction the tongue points.
## [param length] How many cells long the tongue is. Must be at least 1.
## [param segment_length] World length of one cell.
func play(start_world: Vector2, direction: Vector2i, length: int, segment_length: float) -> void:
	assert(length >= 1, "Tongue length must be at least 1")
	tile_length = segment_length
	global_position = start_world
	rotation = Vector2(direction).angle()

	for i: int in range(length - 1):
		var segment: Sprite2D = Sprite2D.new()
		segment.texture = body_texture
		segment.position = Vector2(float(i) * tile_length, 0.0)
		segment.rotation += deg_to_rad(-90)
		add_child(segment)
		body_segments.append(segment)
	tip = Sprite2D.new()
	tip.texture = tip_texture
	tip.rotation += deg_to_rad(-90)
	add_child(tip)
	_set_reach(0)

	var tween: Tween = create_tween()
	var extend_step: float = extend_time / float(length)
	for reach: int in range(length):
		tween.tween_callback(_set_reach.bind(reach))
		tween.tween_interval(extend_step)
	tween.tween_interval(hold_time)
	var retract_step: float = retract_time / float(length)
	for reach: int in range(length - 2, -1, -1):
		tween.tween_callback(_set_reach.bind(reach))
		tween.tween_interval(retract_step)
	tween.tween_callback(_finish)

## Puts the tip on the given cell index and shows only the body segments behind it.
## [param reach] The index of the cell the tip sits on.
func _set_reach(reach: int) -> void:
	tip.position = Vector2(float(reach) * tile_length, 0.0)
	for i: int in range(body_segments.size()):
		body_segments[i].visible = i < reach

## Announces that the tongue is done, then removes it.
func _finish() -> void:
	finished.emit()
	queue_free()
