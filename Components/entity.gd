class_name Entity
extends Node2D

enum Direction { LEFT, RIGHT, UP, DOWN }

const SLEEP_TINT: Color = Color(0.6, 0.65, 1.0) ## Color of a sleeping entity.
const SPEED: float = 0.1
const MAX_SLIDE_LENGTH: int = 100
const DIRECTION_VECTORS: Dictionary[Direction, Vector2i] = {
	Direction.LEFT: Vector2i(-1, 0),
	Direction.RIGHT: Vector2i(1, 0),
	Direction.UP: Vector2i(0, -1),
	Direction.DOWN: Vector2i(0, 1)
}

signal slide_finished ## Emitted whenever the entity's current slide animation ends, even if it replaced an earlier one.

var anim_player: AnimationPlayer

@export var size: Vector2i = Vector2i.ONE ## How many cells wide and tall the entity is. grid_position is its top-left cell.
@export var attack_pattern: AttackPattern = preload("res://Data/Attack Patterns/front_1.tres") ## The attack pattern this enemy uses. Pick one from the list, or drag a pattern file in.
@export var damage: int = 1 ## How much damage the enemy does
@export var health: int = 3 ## How much health the entity starts with. Default 3
@export var priority: int = 0 ## Lower numbers act first when UpdateManager runs a turn.
@export var attack_scene: PackedScene ## The entity's attack sprite
@export var facing: Direction = Direction.RIGHT: ## The direction that the player is facing
	set(value):
		facing = value
		
		if is_node_ready(): 
			update_animation()

var health_component: HealthComponent = HealthComponent.new()
var sleep_turns: int = 0 ## How many of this entity's upcoming turns will be skipped.
var grid_position: Vector2i = Vector2i(0, 0) ## The position of the entity in relation to the map
var takes_turns: bool = true ## Whether UpdateManager should call take_turn() on this entity.The player turns this off, since it acts from input instead.
var is_killable: bool = false ## True if the player can attack them, false otherwise
var is_animating: bool = false ## True if the entity is animating, false otherwise
var blocks_vision: bool = false ## True if the entity blocks other entities vision when calling [member GridWorld.get_sight_direction()], false otherwise
var occupies_cell: bool = true ## Whether this entity claims its grid cell, which blocks other entities from entering it.
var is_flying: bool = false ## Flying entities ignore tile effects on the ground.
var active_tween: Tween ## The entity's active tween
var direction_vector: Vector2i: ## The [Vector2i] that corresponds to the entity's [member facing]
	get:
		return DIRECTION_VECTORS[facing]

## Sets up HealthComponent
func _init() -> void:
	pass

## Registers this entity with the UpdateManager when it enters the scene tree.
## Gives the entity their grid position.
func _enter_tree() -> void:
	health_component.set_health(health)
	if not health_component.died.is_connected(die):
		health_component.died.connect(die)
	grid_position = position_to_cell(global_position)
	if occupies_cell:
		GridWorld.place_entity(self, grid_position)
	else:
		GridWorld.loose_entities.append(self)
	if takes_turns:
		UpdateManager.register(self)

func _ready() -> void:
	position = cell_to_position(grid_position)

## Unregisters this entity from the UpdateManager when it leaves the scene tree.
func _exit_tree() -> void:
	GridWorld.loose_entities.erase(self)
	GridWorld.remove_entity(self)
	UpdateManager.unregister(self)
	_set_animating(false)

## Called once per world turn. Subclasses override this with their own behavior.
func take_turn() -> void:
	pass

## Animates this entity along a path of cells, one tween step per cell.
## Visual only: the caller must already have committed the move in GridWorld.
## [param path] The cells to pass through, in order, ending at the final cell.
## [param step_duration] How long each single-cell step takes, in seconds.
func slide_along(path: Array[Vector2i], step_duration: float) -> void:
	if path.is_empty():
		return
	if active_tween != null and active_tween.is_valid():
		active_tween.kill()
	active_tween = create_tween()
	_set_animating(true)
	active_tween.set_trans(Tween.TRANS_LINEAR)
	for cell: Vector2i in path:
		var target: Vector2 = cell_to_position(cell)
		active_tween.tween_property(self, "position", target, step_duration)
	if not active_tween.finished.is_connected(_on_tween_end):
		active_tween.finished.connect(_on_tween_end)

## Updates the entity's animation status and tells anyone waiting on the slide.
func _on_tween_end() -> void:
	_set_animating(false)
	slide_finished.emit()

## Updates the animation of the entity
func update_animation() -> void:
	pass

## Returns the opposite direction of the given direction
## [param dir] The direction you want the opposite of
## [return] The opposite direction: Left<-->Right and Up<-->Down
func get_opposite_direction(dir: Direction) -> Direction:
	match dir:
		Direction.LEFT:
			return Direction.RIGHT
		Direction.RIGHT:
			return Direction.LEFT
		Direction.UP:
			return Direction.DOWN
		Direction.DOWN:
			return Direction.UP
	return Direction.LEFT

## How the entity reacts to taking a hit
func take_hit(amount: int = 1) -> void:
	health_component.damage_health(amount)
	play_take_damage()

## Removes the entity from the scene
func die() -> void:
	GridWorld.remove_entity(self)
	queue_free()

## Called when another entity tries to walk into this one.
## Subclasses override this to be pushable, open, etc.
## [param direction] The direction the bumping entity is moving.
## [return] True if this entity vacated its cell, so the bumper may enter.
func on_bumped(_direction: Vector2i) -> bool:
	return false

## Returns whether the player can talk to or use this entity.
## [return] True if this entity responds to the interact button.
func can_interact() -> bool:
	return false

## Called when the player presses interact while facing this entity.
func interact() -> void:
	pass

func show_prompt() -> void:
	pass

func hide_prompt() -> void:
	pass

## Works out where an entity ends up after stepping in a direction,
## including any sliding on ice.
## [param start] The cell the entity is leaving.
## [param direction] The direction of the step.
## [return] Every cell passed through, in order. Empty if the first step is blocked.
func get_slide_path(start: Vector2i, direction: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var current: Vector2i = start
	for _i: int in range(MAX_SLIDE_LENGTH):
		var next_cell: Vector2i = current + direction
		if not GridWorld.can_enter(next_cell):
			break
		cells.append(next_cell)
		current = next_cell
		if not GridWorld.is_ice(current):
			break
	return cells

## Converts attack_tiles into grid cells for the direction the enemy is facing now.
## [return] The cells this enemy would attack, in the same order as attack_tiles.
func get_attack_cells() -> Array[Vector2i]:
	var forward: Vector2i = direction_vector
	var side: Vector2i = Vector2i(-forward.y, forward.x)
	var cells: Array[Vector2i] = []
	for offset: Vector2i in attack_pattern.tiles:
		var cell: Vector2i = grid_position + forward * offset.x + side * offset.y
		cells.append(cell)
	return cells

## Spawns one attack marker on each given cell.
## [param cells] The cells to mark.
## [param scene] The marker scene to use. Falls back to attack_scene when null.
## [param tint] A color multiplied onto each marker, so one scene can be reused in several colors.
## [param marker_facing] The direction the markers face. Only matters for directional marker art.
## [return] The marker nodes that were created, so the caller can free them later.
func spawn_attack_markers(cells: Array[Vector2i], scene: PackedScene = null, tint: Color = Color.WHITE, marker_facing: Vector2i = Vector2i.ZERO) -> Array[Attack]:
	var marker_scene: PackedScene = scene if scene != null else attack_scene
	assert(marker_scene != null, "%s has no attack_scene assigned" % name)
	var facing_vector: Vector2i = marker_facing if marker_facing != Vector2i.ZERO else direction_vector
	var spawned: Array[Attack] = []
	for cell: Vector2i in cells:
		var marker: Attack = marker_scene.instantiate() as Attack
		get_parent().add_child(marker)
		marker.play_at(cell, facing_vector)
		marker.modulate = tint
		spawned.append(marker)
	return spawned

## Marks the given cells and returns a handle the caller can inspect or clear later.
## Several telegraphs can be alive at once, each with its own cells and color.
## [param cells] The cells to warn about.
## [param scene] The marker scene to use. Falls back to attack_scene when null.
## [param tint] A color multiplied onto each marker.
## [return] The new Telegraph.
func show_telegraph(cells: Array[Vector2i], scene: PackedScene = null, tint: Color = Color.WHITE) -> Telegraph:
	var telegraph: Telegraph = Telegraph.new()
	telegraph.cells = cells.duplicate()
	telegraph.markers = spawn_attack_markers(cells, scene, tint)
	return telegraph

## Updates this entity's animating flag and keeps UpdateManager's count in sync.
## Only reports when the value actually changes, so it can't double count.
## [param value] Whether this entity is now animating.
func _set_animating(value: bool) -> void:
	if value == is_animating:
		return
	is_animating = value
	if value:
		UpdateManager.animation_started()
	else:
		UpdateManager.animation_finished()

## Plays the taking damage animation
func play_take_damage() -> void:
	if anim_player != null:
		anim_player.play("TakeDamage")

## Returns whether the entity, or any cell on its path, is on or near the screen.
## [param path] The cells the entity is about to pass through.
## [return] True if any part of the move could be seen.
func _is_move_visible(path: Array[Vector2i]) -> bool:
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	for cell: Vector2i in path:
		if view.has_point(cell_to_position(cell)):
			return true
	return false

## Returns every cell this entity covers right now.
## [return] The covered cells, row by row.
func get_footprint() -> Array[Vector2i]:
	return get_footprint_at(grid_position)

## Returns every cell this entity would cover with its top-left at the given cell.
## [param cell] The top-left cell.
## [return] The covered cells, row by row.
func get_footprint_at(cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in range(size.y):
		for x: int in range(size.x):
			cells.append(cell + Vector2i(x, y))
	return cells

## Returns the offset from the top-left cell's center to the center of the whole footprint.
## [return] The offset in pixels. Zero for a 1x1 entity.
func _get_footprint_offset() -> Vector2:
	return Vector2(size - Vector2i.ONE) * Vector2(GridWorld.get_tile_size()) / 2.0

## Converts a top-left cell into the world position this entity's node should have.
## [param cell] The top-left cell of the footprint.
## [return] The world position of the footprint's center.
func cell_to_position(cell: Vector2i) -> Vector2:
	return GridWorld.cell_to_world(cell) + _get_footprint_offset()

## Converts the node's world position into the top-left cell of its footprint.
## [param world_position] The position of the entity's node.
## [return] The top-left cell.
func position_to_cell(world_position: Vector2) -> Vector2i:
	return GridWorld.world_to_cell(world_position - _get_footprint_offset())

## Puts the entity to sleep and tints it.
## [param turns] How many turns to skip. Never shortens an existing sleep.
func fall_asleep(turns: int) -> void:
	sleep_turns = maxi(sleep_turns, turns)
	modulate = SLEEP_TINT

## Uses up one turn of sleep.
## [return] True if the entity is asleep this turn and must skip it.
func tick_sleep() -> bool:
	if sleep_turns <= 0:
		return false
	sleep_turns -= 1
	if sleep_turns <= 0:
		modulate = Color.WHITE
	return true
