class_name TileEffect
extends Node2D

@export var lifetime_turns: int = 0 ## Full turns the effect stays after the one it spawned in. 0 means it stays until used.

var cell: Vector2i = Vector2i.ZERO ## The cell this effect sits on.
var consumed_on_use: bool = true ## Whether the effect disappears after affecting someone.
var turns_alive: int = 0 ## Full turns that have passed since spawning.
var skip_next_tick: bool = true ## The turn the effect spawned in doesn't count toward its lifetime.

## Works out which cell the effect is on from where it was placed, registers with GridWorld
## and starts counting turns. Works for effects painted or placed in the editor, and for spawned ones.
func _enter_tree() -> void:
	cell = GridWorld.world_to_cell(global_position)
	var existing: TileEffect = GridWorld.effects.get(cell, null)
	if existing != null and existing != self and is_instance_valid(existing) and not existing.is_queued_for_deletion():
		push_warning("%s: cell %s already has an effect (%s). Only one can sit on a cell." % [name, cell, existing.name])
	GridWorld.effects[cell] = self
	if not UpdateManager.turn_finished.is_connected(_on_turn_finished):
		UpdateManager.turn_finished.connect(_on_turn_finished)

## Snaps the effect to the middle of its cell, so rough placement in the editor is fine.
## If a script extends this and defines _ready, it should call super() first.
func _ready() -> void:
	global_position = GridWorld.map.to_global(GridWorld.cell_to_world(cell))

## Applies the effect to an entity that entered the cell, if it affects that entity.
## [param entity] The entity that entered or was standing on the cell.
func trigger(entity: Entity) -> void:
	if is_queued_for_deletion() or not affects(entity):
		return
	apply(entity)
	if consumed_on_use:
		queue_free()

## Returns whether this effect does anything to the entity. Only the player is affected.
## Enemies, the boss, flies and rocks walk or fly over effects without triggering them.
## [param entity] The entity to check.
## [return] True if apply() should run.
func affects(entity: Entity) -> bool:
	return entity is Player

## Does the effect's work. Subclasses override this.
## [param _entity] The entity being affected.
func apply(_entity: Entity) -> void:
	pass

## Counts down the effect's lifetime once per finished turn.
func _on_turn_finished() -> void:
	if skip_next_tick:
		skip_next_tick = false
		return
	if lifetime_turns <= 0:
		return
	turns_alive += 1
	if turns_alive >= lifetime_turns:
		queue_free()

## Releases the cell in GridWorld, if it still points at this effect.
func _exit_tree() -> void:
	if GridWorld.effects.get(cell, null) == self:
		GridWorld.effects.erase(cell)
