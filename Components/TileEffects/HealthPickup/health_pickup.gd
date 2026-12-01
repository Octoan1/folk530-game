class_name HealthPickup
extends TileEffect

@export var heal_amount: int = 1 ## Health restored.

## Only the player can collect it, and only when hurt, so it isn't wasted.
## [param entity] The entity to check.
## [return] True if the player is below max health.
func affects(entity: Entity) -> bool:
	return entity is Player and entity.health_component.health < entity.health_component.max_health

## Heals the player.
## [param entity] The player collecting the pickup.
func apply(entity: Entity) -> void:
	entity.health_component.heal_health(heal_amount)
