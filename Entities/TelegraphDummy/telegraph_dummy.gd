class_name TelegraphDummy
extends Enemy

@export var special_tint: Color = Color(0.3, 0.6, 1.0) ## Tint for the second telegraph, to check colors differ.

var normal_telegraph: Telegraph ## The three-cell block in front of the dummy.
var special_telegraph: Telegraph ## A single cell off to the side, in another color.

## Alternates each turn between showing both telegraphs and clearing both.
func take_turn() -> void:
	if normal_telegraph != null and not normal_telegraph.cells.is_empty():
		_clear_all()
		return

	var block: Array[Vector2i] = [
		grid_position + Vector2i(1, 0),
		grid_position + Vector2i(2, 0),
		grid_position + Vector2i(3, 0),
	]
	var lone_cell: Array[Vector2i] = [grid_position + Vector2i(2, 2)]
	normal_telegraph = show_telegraph(block)
	special_telegraph = show_telegraph(lone_cell, null, special_tint)

## Clears both telegraphs if they exist.
func _clear_all() -> void:
	if normal_telegraph != null:
		normal_telegraph.clear()
	if special_telegraph != null:
		special_telegraph.clear()

## Removes leftover markers, then removes the dummy.
func die() -> void:
	_clear_all()
	super()
