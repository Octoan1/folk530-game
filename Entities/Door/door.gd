class_name Door
extends Entity

@export var required_enemies: Array[Enemy] = [] ## Enemies that must die. Works for enemies placed as nodes in the level.
@export var watch_area: Rect2i = Rect2i() ## Grid-cell area. Enemies standing in it at the start are required. Ignored if the list above is filled.
@export var open_duration: float = 0.4 ## Seconds the door takes to fade away.

var remaining: Array[Enemy] = [] ## Required enemies that are still alive.
var is_open: bool = false ## True once the door has started opening.

## A door never acts, can't be hit, and blocks sight like a wall until it opens.
func _init() -> void:
	takes_turns = false
	is_killable = false
	blocks_vision = true

## Starts working out which enemies to wait for.
func _ready() -> void:
	super()
	_collect_enemies()

## Doors can't be damaged.
## [param _amount] Ignored.
func take_hit(_amount: int = 1) -> void:
	pass

## Opens the door: frees its cells straight away so the way is clear, then fades and removes it.
func open() -> void:
	if is_open:
		return
	is_open = true
	blocks_vision = false
	GridWorld.remove_entity(self)
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, open_duration)
	tween.tween_callback(queue_free)

## Waits a frame so painted enemies exist, then chooses which enemies to wait for and listens to them.
func _collect_enemies() -> void:
	await get_tree().process_frame
	if is_queued_for_deletion():
		return

	var found: Array[Enemy] = []
	if not required_enemies.is_empty():
		for enemy: Enemy in required_enemies:
			if enemy != null and not found.has(enemy):
				found.append(enemy)
	else:
		for entity: Entity in GridWorld.occupants.values():
			var enemy: Enemy = entity as Enemy
			if enemy == null or found.has(enemy):
				continue
			if watch_area.has_area() and not watch_area.has_point(enemy.grid_position):
				continue
			found.append(enemy)

	for enemy: Enemy in found:
		if not is_instance_valid(enemy) or enemy.health_component.is_dead:
			continue
		remaining.append(enemy)
		if enemy is Boss:
			(enemy as Boss).defeated.connect(_on_enemy_done.bind(enemy), CONNECT_ONE_SHOT)
		else:
			enemy.health_component.died.connect(_on_enemy_done.bind(enemy), CONNECT_ONE_SHOT)
		enemy.tree_exiting.connect(_on_enemy_exiting.bind(enemy), CONNECT_ONE_SHOT)

	if remaining.is_empty():
		push_warning("%s: no enemies to wait for, so the door opens straight away." % name)
		open()

## Counts an enemy as dead and opens the door when none are left.
## [param enemy] The enemy that died.
func _on_enemy_done(enemy: Enemy) -> void:
	remaining.erase(enemy)
	if remaining.is_empty():
		open()

## Catches enemies removed without a normal death, such as one crushed by the boss's landing.
## Ignores the level being unloaded, where nothing is queued for deletion.
## [param enemy] The enemy leaving the scene.
func _on_enemy_exiting(enemy: Enemy) -> void:
	if enemy.is_queued_for_deletion():
		_on_enemy_done(enemy)
