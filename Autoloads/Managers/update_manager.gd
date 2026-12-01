extends Node

var entities: Array[Entity] = []
var active_animations: int = 0

signal turn_finished ## Emitted after every entity has taken its turn.

## Adds an entity to the list of things that act each turn.
## [param entity] The entity to start tracking.
func register(entity: Entity) -> void:
	entities.append(entity)

## Removes an entity from the list so it no longer acts.
## [param entity] The entity to stop tracking.
func unregister(entity: Entity) -> void:
	entities.erase(entity)

## Runs one world turn, calling take_turn() on every tracked entity in priority order.
func run_turn() -> void:
	entities.sort_custom(_compare_priority)
	var entities_copy: Array[Entity] = entities.duplicate()
	for entity: Entity in entities_copy:
		if is_instance_valid(entity) and entity.is_inside_tree() and not entity.is_queued_for_deletion():
			if entity.tick_sleep():
				continue
			entity.take_turn()
	turn_finished.emit()

## Returns whether entity a should act before entity b.
## [param a] The first entity to compare.
## [param b] The second entity to compare.
## [return] True if a has a lower priority number than b.
func _compare_priority(a: Entity, b: Entity) -> bool:
	return a.priority < b.priority

## Records that an entity has started animating.
func animation_started() -> void:
	active_animations += 1

## Records that an entity has finished animating.
func animation_finished() -> void:
	if active_animations - 1 < 0:
		push_warning("The amount of active animations tried to go below 0!")
	active_animations = maxi(0, active_animations - 1)

## Returns whether any entity is still animating.
## [return] True if input should stay locked.
func is_busy() -> bool:
	return active_animations > 0
