class_name Projectile
extends Entity

## How many cells the projectile travels each turn.
@export var cells_per_turn: int = 1
## How long the projectile takes to cross one cell, in seconds.
@export var step_duration: float = 0.05

@onready var hit_area: Area2D = $HitArea

const ARROW_WALL: AudioStreamWAV = preload("uid://b0vr5b845c3i4")

## True once the projectile's flight is over and it is waiting to be removed.
var is_spent: bool = false
## True once the projectile has damaged something.
var has_hit: bool = false
## True until the first turn after firing, so the projectile appears and waits one turn.
var just_spawned: bool = true

## Sets the projectile to act from the turn list, without blocking any cell.
func _init() -> void:
	super()
	takes_turns = true
	occupies_cell = false
	priority = -10

## Points the sprite the way the projectile travels and starts listening for hits.
func _ready() -> void:
	super()
	update_animation()
	hit_area.area_entered.connect(_on_hit_area_entered)

## Rotates the sprite to match the facing direction.
func update_animation() -> void:
	rotation = Vector2(direction_vector).angle()

## Moves the projectile forward, ending its flight at a wall or at the first entity.
## An entity blocking the path is hit directly, so the hit doesn't depend on physics timing.
func take_turn() -> void:
	if just_spawned:
		just_spawned = false
		return
	if is_spent:
		return

	var path: Array[Vector2i] = []
	var current: Vector2i = grid_position
	var blocked: bool = false
	var blocker: Entity = null

	for _step: int in range(cells_per_turn):
		var next_cell: Vector2i = current + direction_vector
		if not GridWorld.is_walkable(next_cell):
			blocked = true
			break
		path.append(next_cell)
		current = next_cell
		if GridWorld.is_occupied(next_cell):
			blocker = GridWorld.get_entity_at(next_cell)
			blocked = true
			break

	if not path.is_empty():
		grid_position = path.back()
		slide_along(path, step_duration)
	if blocker != null and blocker.is_killable and not has_hit:
		has_hit = true
		blocker.take_hit(damage)
	if blocked:
		_despawn()

## Damages the entity whose hurtbox the projectile touched, then removes the projectile.
## [param area] The area that overlapped the projectile's hit area.
func _on_hit_area_entered(area: Area2D) -> void:
	if has_hit:
		return
	var hurtbox: Hurtbox = area as Hurtbox
	if hurtbox == null:
		return
	var target: Entity = hurtbox.entity
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		return
	has_hit = true
	target.take_hit(damage)
	_despawn(true)

## Ends the projectile's flight.
## [param immediately] If true, the projectile is removed now. Otherwise it is removed
## once it has finished sliding.
func _despawn(immediately: bool = false) -> void:
	is_spent = true
	UpdateManager.unregister(self)
	if not immediately and active_tween != null and active_tween.is_running():
		if not active_tween.finished.is_connected(queue_free):
			AudioManager.play_sfx(ARROW_WALL,randf_range(.6,.8),.6)
			active_tween.finished.connect(queue_free)
	else:
		AudioManager.play_sfx(ARROW_WALL,randf_range(.6,.8),.6)
		queue_free()
