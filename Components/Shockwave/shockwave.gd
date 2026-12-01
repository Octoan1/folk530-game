class_name Shockwave
extends RefCounted

var origin: Vector2i = Vector2i.ZERO ## Top-left cell of the boss's footprint where it landed.
var size: Vector2i = Vector2i.ONE ## Footprint size of the boss.
var ring: int = 1 ## The ring currently shown as a warning.
var phase: int = 0 ## 0 or 1. Picks which half of each ring is hit.
var telegraph: Telegraph ## The warning for the upcoming ring, or null.
var live_tiles: Array[TileEffect] = [] ## The damage tiles currently on the ground.
var finished: bool = false ## True once there is nothing left to expand into.

## Lists the walkable cells of one square ring around the footprint.
## [param k] The ring number, 1 being the ring touching the footprint.
## [param apply_gaps] If true, only the tiles that are actually hit are returned. If false, the whole ring.
## [return] The ring's cells.
func get_ring_cells(k: int, apply_gaps: bool) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var last: Vector2i = origin + size - Vector2i.ONE
	for x: int in range(origin.x - k, last.x + k + 1):
		for y: int in range(origin.y - k, last.y + k + 1):
			var dx: int = maxi(maxi(origin.x - x, x - last.x), 0)
			var dy: int = maxi(maxi(origin.y - y, y - last.y), 0)
			if maxi(dx, dy) != k:
				continue
			var cell: Vector2i = Vector2i(x, y)
			if not GridWorld.is_walkable(cell):
				continue
			if apply_gaps and posmod(x + y + k + phase, 2) != 0:
				continue
			cells.append(cell)
	return cells

## Removes the damage tiles currently on the ground.
func clear_tiles() -> void:
	for tile: TileEffect in live_tiles:
		if is_instance_valid(tile):
			tile.queue_free()
	live_tiles.clear()

## Removes the warning and the damage tiles.
func clear() -> void:
	if telegraph != null:
		telegraph.clear()
		telegraph = null
	clear_tiles()
