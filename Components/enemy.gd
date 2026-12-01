class_name Enemy
extends Entity

const COLORS: Dictionary[String, Color] = {
	RED = Color(0.812, 0.0, 0.0, 0.541)
}

var telegraphed_cells: Array[Vector2i] = [] ## The cells currently marked as dangerous. The attack lands on these next turn.
var attack_markers: Array[Attack] = [] ## The marker nodes that draw the telegraphed cells.
var warns_without_pattern: bool = true ## Set false for enemies that don't use an attack_pattern, such as the boss.

const ENEMY_ATTACK: AudioStreamMP3 = preload("uid://b7crsolp2t7fg")

## Sets the enemy to act from the turn list and be hittable by the player.
func _init() -> void:
	super()
	takes_turns = true
	is_killable = true

## Snaps the enemy to its starting cell and warns about an empty attack pattern.
func _ready() -> void:
	super()
	if warns_without_pattern and (attack_pattern == null or attack_pattern.tiles.is_empty()):
		push_warning("%s has no attack_tiles, so it will never attack." % name)

## Returns whether an attack is currently marked and waiting to land.
## [return] True if there are telegraphed cells.
func is_telegraphing() -> bool:
	return not telegraphed_cells.is_empty()

## Marks every attack cell that has ground, and remembers them.
## [return] True if at least one tile was marked, false if there was nothing to attack.
func start_telegraph() -> bool:
	assert(attack_scene != null, "%s has no attack_scene assigned" % name)
	clear_telegraph()
	telegraphed_cells = get_attack_cells()
	attack_markers.append_array(spawn_attack_markers(telegraphed_cells, null, COLORS.RED))
	return is_telegraphing()

## Hits the player if they are standing on any marked cell, then removes the markers.
func resolve_telegraph() -> void:
	AudioManager.play_sfx(ENEMY_ATTACK, randf_range(.8,1), .5)
	for cell: Vector2i in telegraphed_cells:
		var target: Entity = GridWorld.get_entity_at(cell)
		if target is Player:
			target.take_hit(damage)
			break
	clear_telegraph()

## Removes all attack markers and forgets the marked cells.
func clear_telegraph() -> void:
	for marker: Attack in attack_markers:
		if is_instance_valid(marker):
			marker.queue_free()
	attack_markers.clear()
	telegraphed_cells.clear()

## Removes any leftover markers, then removes the enemy.
func die() -> void:
	clear_telegraph()
	super()
