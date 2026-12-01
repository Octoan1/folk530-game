extends Node

const SEARCH_DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT] ## The four ways a step can go.
const NO_CELL: Vector2i = Vector2i(-99999, -99999) ## Returned when a search finds nothing.
const CHECKPOINT_SOURCE_ID: int = 5 ## TileSet source holding the checkpoint art.
const CHECKPOINT_UNLIT_ATLAS: Vector2i = Vector2i(4, 4) ## The unlit checkpoint tile.
const CHECKPOINT_LIT_ATLAS: Vector2i = Vector2i(4, 3) ## The lit, animated checkpoint tile.

signal entity_entered_cell(entity: Entity, cell: Vector2i) ## Emitted for every cell an entity passes through in travel(), in order.

var checkpoint_cells: Array[Vector2i] = [] ## Every checkpoint cell in the level, found when it loads.
var map: TileMapLayer
var wall_map: TileMapLayer
var occupants: Dictionary[Vector2i, Entity] = {}
var effects: Dictionary[Vector2i, TileEffect] = {} ## Cell to the effect lying on it. At most one per cell.
var loose_entities: Array[Entity] = [] ## Entities that don't claim a cell (projectiles, flies), found by their grid_position.
var player: Player

## Stores the map layers for the current level.
## [param ground] The layer used for coordinate conversion and ground checks.
## [param walls] The layer whose tiles block movement.
func setup(ground: TileMapLayer, walls: TileMapLayer) -> void:
	map = ground
	wall_map = walls

## Clears the map references, for use when a level is unloaded.
func clear() -> void:
	player = null
	map = null
	wall_map = null
	occupants.clear()
	effects.clear()
	loose_entities.clear()
	checkpoint_cells.clear()

## Converts a grid coordinate into the world position of that tile's center.
## [param cell] The grid coordinate to convert.
## [return] The world-space position of the cell's center.
func cell_to_world(cell: Vector2i) -> Vector2:
	assert(map != null, "map is null! Make sure it is added to the levels export!")
	var world_position: Vector2 = map.map_to_local(cell)
	return world_position

## Converts a world position into the grid cell that contains it.
## [param world_position] The position to convert.
## [return] The cell containing that position.
func world_to_cell(world_position: Vector2) -> Vector2i:
	assert(map != null, "map is null! Make sure it is added to the levels export!")
	var cell: Vector2i = map.local_to_map(map.to_local(world_position))
	return cell

## Returns whether the entity is allowed to step into the given cell.
## [param cell] The grid coordinate to test.
## [return] True if the cell is free to walk on, false if it is blocked.
func is_walkable(cell: Vector2i) -> bool:
	assert(map != null and wall_map != null, "map or wall_map is null! Make sure they are added to the levels exports!")
	return wall_map.get_cell_source_id(cell) == -1 and map.get_cell_source_id(cell) != -1

## Returns the entity standing on the given cell, or null if the cell is empty.
## [param cell] The grid coordinate to look up.
## [return] The entity on that cell, or null.
func get_entity_at(cell: Vector2i) -> Entity:
	var entity: Entity = occupants.get(cell, null)
	return entity

## Returns whether any entity is standing on the given cell.
func is_occupied(cell: Vector2i) -> bool:
	return occupants.has(cell)

## Returns whether an entity could step onto the cell (terrain is open and nothing is there).
func can_enter(cell: Vector2i) -> bool:
	return is_walkable(cell) and not is_occupied(cell)

## Moves an entity's claim from its old cell to a new one.
## [param entity] The entity to move.
## [param new_cell] The cell it should move to.
func move_entity(entity: Entity, new_cell: Vector2i) -> void:
	remove_entity(entity)
	place_entity(entity, new_cell)

## Claims every cell of an entity's footprint and updates its grid_position to match.
## [param entity] The entity to place.
## [param cell] The top-left cell to claim.
func place_entity(entity: Entity, cell: Vector2i) -> void:
	var covered_cells: Array[Vector2i] = entity.get_footprint_at(cell)
	for covered: Vector2i in covered_cells:
		assert(not occupants.has(covered), "%s: cell %s is already occupied!" % [entity.name, covered])
		assert(wall_map.get_cell_tile_data(covered) == null, "Cell %s is already occupied!" % [covered])
	for covered: Vector2i in covered_cells:
		occupants[covered] = entity
	entity.grid_position = cell

## Releases every cell the entity holds, if it actually holds them.
## [param entity] The entity to remove.
func remove_entity(entity: Entity) -> void:
	for covered: Vector2i in entity.get_footprint():
		if occupants.get(covered, null) == entity:
			occupants.erase(covered)

## Returns whether the ground at the given cell is slippery.
## [param cell] The grid coordinate to test.
## [return] True if the cell has a ground tile marked as ice.
func is_ice(cell: Vector2i) -> bool:
	return _check_custom_data(cell, "is_ice")

## Returns whether the given cell is a checkpoint.
## [param cell] The grid coordinate to test.
## [return] True if the cell was found to be a checkpoint when the level loaded.
func is_checkpoint(cell: Vector2i) -> bool:
	return checkpoint_cells.has(cell)

## Finds every checkpoint in the level and shows them all as unlit.
## Call this once the level's tiles are loaded.
func setup_checkpoints() -> void:
	checkpoint_cells.clear()
	for cell: Vector2i in map.get_used_cells():
		if _check_custom_data(cell, "is_checkpoint") or _has_checkpoint_art(cell):
			checkpoint_cells.append(cell)
	light_checkpoint(NO_CELL)

## Lights one checkpoint and puts every other checkpoint back to unlit.
## [param active_cell] The checkpoint to light. NO_CELL lights none.
func light_checkpoint(active_cell: Vector2i) -> void:
	for cell: Vector2i in checkpoint_cells:
		_set_checkpoint_art(cell, cell == active_cell)

## Returns whether a cell shows the lit or unlit checkpoint tile.
## [param cell] The cell to check.
## [return] True if it uses either checkpoint tile.
func _has_checkpoint_art(cell: Vector2i) -> bool:
	if map.get_cell_source_id(cell) != CHECKPOINT_SOURCE_ID:
		return false
	var atlas: Vector2i = map.get_cell_atlas_coords(cell)
	return atlas == CHECKPOINT_LIT_ATLAS or atlas == CHECKPOINT_UNLIT_ATLAS

## Swaps a checkpoint cell between the lit and unlit tile.
## Checkpoints drawn with any other art are left alone.
## [param cell] The checkpoint cell.
## [param lit] True for the lit tile, false for the unlit one.
func _set_checkpoint_art(cell: Vector2i, lit: bool) -> void:
	if not _has_checkpoint_art(cell):
		return
	var atlas: Vector2i = CHECKPOINT_LIT_ATLAS if lit else CHECKPOINT_UNLIT_ATLAS
	map.set_cell(cell, CHECKPOINT_SOURCE_ID, atlas)

## Returns whether the ground at the given cell is a goal.
## [param cell] The grid coordinate to test.
## [return] True if the cell has a ground tile marked as goal.
func is_goal(cell: Vector2i) -> bool:
	return _check_custom_data(cell, "is_goal")

## Helper function for the is_(data_name) functions.
## [param cell] The cell the function is checking
## [param data_name] The custom_data_name to check
func _check_custom_data(cell: Vector2i, data_name: String) -> bool:
	var tile: TileData = map.get_cell_tile_data(cell)
	if tile == null:
		return false
	if tile.get_custom_data(data_name):
		return true
	return false

## Looks from one cell toward another along a straight row or column.
## [param from] The cell doing the looking.
## [param to] The cell being looked for.
## [param max_range] The farthest distance, in cells, that can be seen.
## [return] The direction to face to see the target, or Vector2i.ZERO if it can't be seen.
func get_sight_direction(from: Vector2i, to: Vector2i, max_range: int) -> Vector2i:
	if from.x != to.x and from.y != to.y:
		return Vector2i.ZERO
	var distance: int = absi(from.y - to.y) if from.x == to.x else absi(from.x - to.x)
	if distance > max_range:
		return Vector2i.ZERO
	var direction: Vector2i = (to - from).sign()
	for i: int in range(1, distance):
		var target: Vector2i = from + (direction * i)
		var ent: Entity = get_entity_at(target)
		if wall_map.get_cell_tile_data(target) != null or (ent != null and ent.blocks_vision):
			return Vector2i.ZERO
	return direction

## Returns the size of one tile in pixels.
## [return] The tile size of the ground layer.
func get_tile_size() -> Vector2i:
	assert(map != null, "map is null! Make sure it is added to the levels export!")
	return map.tile_set.tile_size

## Returns whether an entity's whole footprint could sit with its top-left at the given cell.
## Cells the entity already holds count as free.
## [param entity] The entity to test.
## [param cell] The top-left cell to test.
## [return] True if every covered cell is walkable and not held by someone else.
func can_fit(entity: Entity, cell: Vector2i) -> bool:
	for covered: Vector2i in entity.get_footprint_at(cell):
		if not is_walkable(covered):
			return false
		var occupant: Entity = get_entity_at(covered)
		if occupant != null and occupant != entity:
			return false
	return true

## Returns each entity standing on any of the given cells, once each.
## Includes entities that don't block cells, such as flies, by their logical grid position.
## [param cells] The cells to look at.
## [return] The unique entities found, in the order they were first seen.
func get_entities_in(cells: Array[Vector2i]) -> Array[Entity]:
	var found: Array[Entity] = []
	for cell: Vector2i in cells:
		var entity: Entity = get_entity_at(cell)
		if entity != null and not found.has(entity):
			found.append(entity)
	for loose: Entity in loose_entities:
		if not is_instance_valid(loose) or loose.is_queued_for_deletion():
			continue
		if cells.has(loose.grid_position) and not found.has(loose):
			found.append(loose)
	return found

## Creates an effect on a cell. By default it refuses if the cell already has an effect.
## If someone is standing on the cell, the effect triggers on them straight away.
## [param scene] The effect scene to spawn.
## [param cell] The cell to put it on.
## [param replace_existing] If true, an effect already on the cell is removed to make room.
## [return] The new effect, or null if the cell has no ground or is taken.
func add_effect(scene: PackedScene, cell: Vector2i, replace_existing: bool = false) -> TileEffect:
	if not is_walkable(cell):
		return null
	if has_effect(cell):
		if not replace_existing:
			return null
		var old: TileEffect = effects[cell]
		old.queue_free()
	var effect: TileEffect = scene.instantiate() as TileEffect
	effect.position = map.map_to_local(cell)
	map.add_child(effect)
	var occupant: Entity = get_entity_at(cell)
	if occupant != null:
		effect.trigger(occupant)
	return effect

## Commits a move along a path, then triggers the effect on every cell the entity passed through.
## The caller still animates the move itself with slide_along.
## [param entity] The entity that moved.
## [param path] The cells it passed through, in order, ending at its final cell.
func travel(entity: Entity, path: Array[Vector2i]) -> void:
	if path.is_empty():
		return
	move_entity(entity, path.back())
	var triggered: Array[TileEffect] = []
	for step: Vector2i in path:
		for covered: Vector2i in entity.get_footprint_at(step):
			entity_entered_cell.emit(entity, covered)
			if not is_instance_valid(entity) or entity.is_queued_for_deletion():
				return
			var effect: TileEffect = effects.get(covered, null)
			if effect == null or triggered.has(effect):
				continue
			triggered.append(effect)
			effect.trigger(entity)
			if not is_instance_valid(entity) or entity.is_queued_for_deletion():
				return

## Finds the shortest route between two cells using breadth-first search.
## Walls and other entities block the route, but the destination itself is allowed to be occupied.
## [param from] The cell to start from.
## [param to] The cell to reach, usually the one the player is standing on.
## [param extra_blocked] Additional cells the route must avoid, such as cells held by other flies. The destination is exempt.
## [param max_nodes] Cap on how many cells the search will look at, so a big map can't stall a turn.
## [return] The cells to walk through in order, ending with the destination. Empty if there is no route.
func find_path(from: Vector2i, to: Vector2i, extra_blocked: Array[Vector2i] = [], max_nodes: int = 600) -> Array[Vector2i]:
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	came_from[from] = from
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	var found: bool = false

	while head < queue.size() and queue.size() < max_nodes:
		var current: Vector2i = queue[head]
		head += 1
		if current == to:
			found = true
			break
		for direction: Vector2i in SEARCH_DIRECTIONS:
			var next_cell: Vector2i = current + direction
			if came_from.has(next_cell):
				continue
			var passable: bool = false
			if next_cell == to:
				passable = is_walkable(next_cell)
			else:
				passable = can_enter(next_cell) and not extra_blocked.has(next_cell)
			if not passable:
				continue
			came_from[next_cell] = current
			queue.append(next_cell)

	var path: Array[Vector2i] = []
	if not found:
		return path
	var step: Vector2i = to
	while step != from:
		path.push_front(step)
		step = came_from[step]
	return path

## Creates an entity from a scene on a cell.
## Entities that claim their cell need it to be free. Non-blocking ones, like flies, may land on top of others.
## [param scene] The entity scene to instance.
## [param cell] The cell to spawn it on.
## [param parent] The node to add it to, usually the same parent as the entities already in the level.
## [return] The new entity, or null if the cell has no ground, or is taken and the entity needs it free.
func spawn_entity(scene: PackedScene, cell: Vector2i, parent: Node) -> Entity:
	if not is_walkable(cell):
		return null
	var entity: Entity = scene.instantiate() as Entity
	if entity.occupies_cell and is_occupied(cell):
		entity.free()
		return null
	if entity is Fly and Fly.get_flight_cells().has(cell):
		entity.free()
		return null
	entity.position = cell_to_world(cell)
	parent.add_child(entity)
	return entity

## Returns whether a live tile effect is lying on the given cell.
## An effect that is about to be removed doesn't count.
## [param cell] The cell to check.
## [return] True if the cell has an effect.
func has_effect(cell: Vector2i) -> bool:
	var effect: TileEffect = effects.get(cell, null)
	return effect != null and is_instance_valid(effect) and not effect.is_queued_for_deletion()

## Finds the closest cell, by walking distance, that something could stand on.
## [param origin] The cell to search outward from.
## [param excluded] Cells that don't count, such as the area being cleared.
## [param max_nodes] Cap on how many cells the search will look at.
## [return] The cell, or NO_CELL if there is none nearby.
func find_nearest_free_cell(origin: Vector2i, excluded: Array[Vector2i], max_nodes: int = 200) -> Vector2i:
	var seen: Dictionary[Vector2i, bool] = {}
	seen[origin] = true
	var queue: Array[Vector2i] = [origin]
	var head: int = 0
	while head < queue.size() and queue.size() < max_nodes:
		var current: Vector2i = queue[head]
		head += 1
		if can_enter(current) and not excluded.has(current):
			return current
		for direction: Vector2i in SEARCH_DIRECTIONS:
			var next_cell: Vector2i = current + direction
			if seen.has(next_cell) or not is_walkable(next_cell):
				continue
			seen[next_cell] = true
			queue.append(next_cell)
	return NO_CELL
