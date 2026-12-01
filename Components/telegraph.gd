class_name Telegraph
extends RefCounted

var cells: Array[Vector2i] = [] ## The cells this telegraph warns about.
var markers: Array[Attack] = [] ## The marker nodes drawing those cells.

## Returns whether a given cell is covered by this telegraph.
## [param cell] The cell to check.
## [return] True if the cell is one of the marked cells.
func has_cell(cell: Vector2i) -> bool:
	return cells.has(cell)

## Frees every marker and forgets the cells. Safe to call more than once.
func clear() -> void:
	for marker: Attack in markers:
		if is_instance_valid(marker):
			marker.queue_free()
	markers.clear()
	cells.clear()

## Removes one cell and its marker, leaving the rest of the telegraph alone.
## Relies on markers being created in the same order as the cells.
## [param cell] The cell to remove.
func clear_cell(cell: Vector2i) -> void:
	var index: int = cells.find(cell)
	if index == -1:
		return
	if index < markers.size():
		if is_instance_valid(markers[index]):
			markers[index].queue_free()
		markers.remove_at(index)
	cells.remove_at(index)
