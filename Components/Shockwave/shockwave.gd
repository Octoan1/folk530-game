class_name Shockwave
extends RefCounted

var origin: Vector2i = Vector2i.ZERO ## Top-left cell of the boss's footprint where it landed.
var size: Vector2i = Vector2i.ONE ## Footprint size of the boss.
var ring: int = 1 ## The ring currently shown as a warning.
var ring_spacing: int = 2 ## Every Nth ring is solid. 2 means every other ring, 3 means every third.
var telegraph: Telegraph ## The warning for the upcoming ring, or null.
var live_tiles: Array[TileEffect] = [] ## The damage tiles currently on the ground.
var finished: bool = false ## True once there is nothing left to expand into.

## Returns whether a ring is solid, meaning it will hit. Ring 1 is always solid, so the first ring is always a warning.
## [param k] The ring number, 1 being the ring touching the footprint.
## [return] True if the ring does damage, false if it is skipped.
func is_ring_solid(k: int) -> bool:
	return (k - 1) % maxi(1, ring_spacing) == 0

## Lists the walkable cells of one complete square ring around the footprint.
## [param k] The ring number, 1 being the ring touching the footprint.
## [return] Every walkable cell at that distance, with no gaps.
func get_ring_cells(k: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var last: Vector2i = origin + size - Vector2i.ONE
	for x: int in range(origin.x - k, last.x + k + 1):
		for y: int in range(origin.y - k, last.y + k + 1):
			var dx: int = maxi(maxi(origin.x - x, x - last.x), 0)
			var dy: int = maxi(maxi(origin.y - y, y - last.y), 0)
			if maxi(dx, dy) != k:
				continue
			var cell: Vector2i = Vector2i(x, y)
			if GridWorld.is_walkable(cell):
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
