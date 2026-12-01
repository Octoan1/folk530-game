class_name DamageTile
extends TileEffect

@export var damage: int = 1 ## Damage dealt to whoever enters.

## Stays on the ground instead of being used up.
func _init() -> void:
	consumed_on_use = false

## Hurts the entity.
## [param entity] The entity that entered the cell.
func apply(entity: Entity) -> void:
	entity.take_hit(damage)
