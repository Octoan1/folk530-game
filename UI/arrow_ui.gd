extends HBoxContainer

@onready var arrows: Array[Node] = get_children()

func _on_player_arrows_changed(current: int, maximum: int) -> void:
	print(current)
	print(arrows)
	for i:int in range(arrows.size()):
		# Dim spent arrows instead of hiding them
		if i < current:
			arrows[i].modulate = Color(1.0, 1.0, 1.0, 1.0)
		else:
			arrows[i].modulate = Color(0.294, 0.294, 0.294, 1.0)
