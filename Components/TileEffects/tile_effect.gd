class_name TileEffect
extends Node2D

@export var lifetime_turns: int = 0 ## Full turns the effect stays after the one it spawned in. 0 means it stays until used.

var cell: Vector2i = Vector2i.ZERO ## The cell this effect sits on.
var consumed_on_use: bool = true ## Whether the effect disappears after affecting someone.
var turns_alive: int = 0 ## Full turns that have passed since spawning.
var skip_next_tick: bool = true ## The turn the effect spawned in doesn't count toward its lifetime.

## Puts the effect on a cell and starts counting turns.
## [param effect_cell] The cell to sit on.
func setup(effect_cell: Vector2i) -> void:
	cell = effect_cell
	position = GridWorld.map.map_to_local(cell)
	UpdateManager.turn_finished.connect(_on_turn_finished)

## Applies the effect to an entity that entered the cell, if it affects that entity.
## [param entity] The entity that entered or was standing on the cell.
func trigger(entity: Entity) -> void:
	if is_queued_for_deletion() or not affects(entity):
		return
	apply(entity)
	if consumed_on_use:
		queue_free()

## Returns whether this effect does anything to the entity. The boss is immune to all effects.
## [param entity] The entity to check.
## [return] True if apply() should run.
func affects(entity: Entity) -> bool:
	if entity.is_flying:
		return false
	return entity is Player or (entity is Enemy and not entity is Boss)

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
