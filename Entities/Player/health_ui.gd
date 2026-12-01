extends HBoxContainer

@onready var hearts: Array[Node] = get_children()

func _on_player_health_changed(val: float) -> void:
	print(val)
	print(hearts)
	for i:int in range(hearts.size()):
		# Dim spent arrows instead of hiding them
		if i < val:
			hearts[i].modulate = Color(1.0, 1.0, 1.0, 1.0)
		else:
			hearts[i].modulate = Color(0.294, 0.294, 0.294, 1.0)
