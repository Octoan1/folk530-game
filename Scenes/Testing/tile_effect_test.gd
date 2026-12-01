extends Node

@export var goo_scene: PackedScene
@export var damage_scene: PackedScene
@export var pickup_scene: PackedScene
@export var fly_scene: PackedScene

## Drops an effect in front of the player when 1, 2 or 3 is pressed.
## [param event] The input event received.
func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or not is_instance_valid(GridWorld.player):
		return
	var cell: Vector2i = GridWorld.player.grid_position #+ GridWorld.player.direction_vector * 5
	match (event as InputEventKey).keycode:
		KEY_1:
			GridWorld.add_effect(goo_scene, cell)
		KEY_2:
			GridWorld.add_effect(damage_scene, cell)
		KEY_3:
			GridWorld.add_effect(pickup_scene, cell)
		KEY_4:
			GridWorld.spawn_entity(fly_scene, cell, GridWorld.player.get_parent())
