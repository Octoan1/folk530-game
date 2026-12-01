extends TextureRect

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func _on_player_sword_ready_changed(is_ready: bool) -> void:
	if is_ready:
		self.modulate = Color(1.0, 1.0, 1.0, 1.0)
	else:
		self.modulate = Color(0.362, 0.362, 0.362, 1.0)
