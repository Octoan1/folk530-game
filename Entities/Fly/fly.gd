class_name Fly
extends Enemy

@export var cells_per_turn: int = 1 ## How many cells it flies each turn.
@export var step_duration: float = 0.12 ## Seconds per cell for the flight animation.

@onready var hit_area: Area2D = $HitArea

var has_hit: bool = false ## True once it has hurt the player, so it can only hit once.
var move_count: int = 0

## Makes the fly act from the turn list, ignore ground effects, and not block any cell.
func _init() -> void:
	super()
	is_flying = true
	occupies_cell = false
	warns_without_pattern = false

## Starts listening for the player's hurtbox.
func _ready() -> void:
	super()
	hit_area.area_entered.connect(_on_hit_area_entered)

## Waits one turn after spawning, then flies along the shortest path toward the player.
## The hit itself is handled by collision, not by this function.
func take_turn() -> void:
	if not is_instance_valid(GridWorld.player) or GridWorld.player.health_component.is_dead:
		return
	
	move_count = (move_count + 1) % 2
	if move_count == 1:
		return
	var others: Array[Vector2i] = Fly.get_flight_cells(self)
	var path: Array[Vector2i] = GridWorld.find_path(grid_position, GridWorld.player.grid_position, others)
	if path.is_empty():
		return

	var steps: Array[Vector2i] = []
	for i: int in range(mini(cells_per_turn, path.size())):
		steps.append(path[i])

	var first_step: Vector2i = steps[0] - grid_position
	if DIRECTION_VECTORS.values().has(first_step):
		facing = DIRECTION_VECTORS.find_key(first_step)

	grid_position = steps.back()
	if _is_move_visible(steps):
		slide_along(steps, step_duration)
	else:
		position = cell_to_position(grid_position)

## Hurts the player when the fly's hit area touches the player's hurtbox, then removes the fly.
## [param area] The area that overlapped the fly's hit area.
func _on_hit_area_entered(area: Area2D) -> void:
	if has_hit:
		return
	var hurtbox: Hurtbox = area as Hurtbox
	if hurtbox == null or not hurtbox.entity is Player:
		return
	if hurtbox.entity.health_component.is_dead:
		return
	has_hit = true
	hurtbox.entity.take_hit(damage)
	die()

## Lists the cells currently held by living flies.
## [param ignore] A fly to leave out, usually the one asking.
## [return] One cell per other fly.
static func get_flight_cells(ignore: Fly = null) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for entity: Entity in GridWorld.loose_entities:
		if not is_instance_valid(entity) or entity.is_queued_for_deletion():
			continue
		var fly: Fly = entity as Fly
		if fly == null or fly == ignore:
			continue
		cells.append(fly.grid_position)
	return cells
