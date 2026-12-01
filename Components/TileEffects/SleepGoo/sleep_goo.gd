class_name SleepGoo
extends TileEffect

@export var sleep_turns: int = 1 ## How many turns the victim skips.

## Puts the entity to sleep.
## [param entity] The entity that stepped in the goo.
func apply(entity: Entity) -> void:
	entity.fall_asleep(sleep_turns)
