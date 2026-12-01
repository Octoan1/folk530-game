class_name AppearingDoor
extends Entity

@export var trigger_cells: Array[Vector2i] = [] ## Cells that set the door off when the player enters. Empty means the door's own cells.
@export var appear_duration: float = 0.3 ## Seconds the door takes to fade in.

var is_armed: bool = false ## True once the player has entered a trigger cell.
var has_appeared: bool = false ## True once the door is solid.

## Starts hidden and not blocking anything. It never acts or takes damage.
func _init() -> void:
	takes_turns = false
	is_killable = false
	occupies_cell = false
	blocks_vision = false

## Hides the door and starts listening for the player.
func _ready() -> void:
	super()
	visible = false
	GridWorld.entity_entered_cell.connect(_on_entity_entered_cell)
	UpdateManager.turn_finished.connect(_on_turn_finished)

## Doors can't be damaged.
## [param _amount] Ignored.
func take_hit(_amount: int = 1) -> void:
	pass

## Arms the door when the player enters a trigger cell, and closes it once the way is clear.
## [param entity] The entity that moved.
## [param cell] A cell it passed through.
func _on_entity_entered_cell(entity: Entity, cell: Vector2i) -> void:
	if has_appeared or not entity is Player:
		return
	if not is_armed and _get_trigger_cells().has(cell):
		is_armed = true
	if is_armed:
		_try_appear()

## Retries each turn, in case something that was standing in the doorway has left.
func _on_turn_finished() -> void:
	if is_armed and not has_appeared:
		_try_appear()

## Returns the cells that set the door off.
## [return] trigger_cells, or the door's own cells when none are set.
func _get_trigger_cells() -> Array[Vector2i]:
	if trigger_cells.is_empty():
		return get_footprint()
	return trigger_cells

## Becomes a solid door if nothing is standing in its cells.
func _try_appear() -> void:
	for covered: Vector2i in get_footprint():
		if GridWorld.is_occupied(covered) or not GridWorld.is_walkable(covered):
			return
	has_appeared = true
	GridWorld.loose_entities.erase(self)
	occupies_cell = true
	GridWorld.place_entity(self, grid_position)
	blocks_vision = true
	modulate.a = 0.0
	visible = true
	create_tween().tween_property(self, "modulate:a", 1.0, appear_duration)
