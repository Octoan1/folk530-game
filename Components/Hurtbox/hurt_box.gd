class_name Hurtbox
extends Area2D

## The entity this hurtbox belongs to.
var entity: Entity

## Finds the owning entity, which must be this node's parent.
func _ready() -> void:
	entity = get_parent() as Entity
	assert(entity != null, "A Hurtbox must be a direct child of an Entity")
