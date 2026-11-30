class_name Boss
extends Enemy

## Stub for now: the boss stands still. The attacks arrive in later phases.
func take_turn() -> void:
	pass

func _draw() -> void:
	var pixels: Vector2 = Vector2(size) * Vector2(GridWorld.get_tile_size())
	draw_rect(Rect2(-pixels / 2.0, pixels), Color(1, 0, 0, 0.3))
