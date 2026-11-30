class_name Entity
extends Node2D

enum Direction { LEFT, RIGHT, UP, DOWN }
const SPEED: float = 0.1
const MAX_SLIDE_LENGTH: int = 100
const DIRECTION_VECTORS: Dictionary[Direction, Vector2i] = {
	Direction.LEFT: Vector2i(-1, 0),
	Direction.RIGHT: Vector2i(1, 0),
	Direction.UP: Vector2i(0, -1),
	Direction.DOWN: Vector2i(0, 1)
}

var anim_player: AnimationPlayer

@export var attack_pattern: AttackPattern = preload("res://Data/Attack Patterns/front_1.tres") ## The attack pattern this enemy uses. Pick one from the list, or drag a pattern file in.
@export var damage: int = 1 ## How much damage the enemy does
@export var priority: int = 0 ## Lower numbers act first when UpdateManager runs a turn.
@export var attack_scene: PackedScene ## The entity's attack sprite
@export var facing: Direction = Direction.RIGHT: ## The direction that the player is facing
	set(value):
		facing = value
		
		if is_node_ready(): 
			update_animation()

var health_component: HealthComponent
var grid_position: Vector2i = Vector2i(0, 0) ## The position of the entity in relation to the map
var takes_turns: bool = true ## Whether UpdateManager should call take_turn() on this entity.The player turns this off, since it acts from input instead.
var is_killable: bool = false ## True if the player can attack them, false otherwise
var is_animating: bool = false ## True if the entity is animating, false otherwise
var blocks_vision: bool = false ## True if the entity blocks other entities vision when calling [member GridWorld.get_sight_direction()], false otherwise
var active_tween: Tween ## The entity's active tween
var direction_vector: Vector2i: ## The [Vector2i] that corresponds to the entity's [member facing]
	get:
		return DIRECTION_VECTORS[facing]

## Sets up HealthComponent
func _init() -> void:
	health_component = HealthComponent.new()
	health_component.died.connect(die)

## Registers this entity with the UpdateManager when it enters the scene tree.
## Gives the entity their grid position.
func _enter_tree() -> void:
	grid_position = GridWorld.world_to_cell(global_position)
	GridWorld.place_entity(self, grid_position)
	if takes_turns:
		UpdateManager.register(self)

func _ready() -> void:
	position = GridWorld.cell_to_world(grid_position)

## Unregisters this entity from the UpdateManager when it leaves the scene tree.
func _exit_tree() -> void:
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
		var target: Vector2 = GridWorld.cell_to_world(cell)
		active_tween.tween_property(self, "position", target, step_duration)
	if not active_tween.finished.is_connected(_on_tween_end):
		active_tween.finished.connect(_on_tween_end)

## Updates the entity's animation status.
func _on_tween_end() -> void:
	_set_animating(false)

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
## [return] The marker nodes that were created, so the caller can free them later.
func spawn_attack_markers(cells: Array[Vector2i]) -> Array[Attack]:
	assert(attack_scene != null, "%s has no attack_scene assigned" % name)
	var attack_markers: Array[Attack]
	for cell: Vector2i in cells:
		#if not GridWorld.is_walkable(cell):
			#continue
		var marker: Attack = attack_scene.instantiate() as Attack
		get_parent().add_child(marker)
		marker.play_at(cell, direction_vector)
		attack_markers.append(marker)
	return attack_markers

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
		if view.has_point(GridWorld.cell_to_world(cell)):
			return true
	return false

## Called when another entity tries to walk into this one and is blocked.
## Subclasses override this to react, for example by hurting the walker.
## [param _walker] The entity that tried to walk into this one.
func on_walked_into(_walker: Entity) -> void:
	pass

## Tells whatever is just past the end of a slide that it was slid into.
## Only counts if the slide was still going, meaning the last cell is ice.
## [param path] The cells the entity is sliding through, in order.
## [param direction] The direction of the slide.
func notify_slide_collision(path: Array[Vector2i], direction: Vector2i) -> void:
	if path.is_empty():
		return
	var last_cell: Vector2i = path.back()
	if not GridWorld.is_ice(last_cell):
		return
	var blocker: Entity = GridWorld.get_entity_at(last_cell + direction)
	if blocker != null:
		blocker.on_walked_into(self)
