class_name Boss
extends Enemy

enum AttackType { JUMP, BELCH, TONGUE }
enum State { IDLE, ATTACKING, RECOVERING }

const MAX_TONGUE_LENGTH: int = 64 ## Safety cap so a map with no walls can't loop forever.
const BELCH_WAVES: int = 3 ## How many waves one belch shoots.
const JUMP_SPOT_GROUP: StringName = &"boss_jump_spot" ## The group the Marker2D landing spots belong to.
const DIRECTION_NAMES: Dictionary[Direction, String] = {
	Direction.LEFT: "Left",
	Direction.RIGHT: "Right",
	Direction.UP: "Up",
	Direction.DOWN: "Down"
} ## The suffix each facing adds to a directional animation name.

signal defeated ## Emitted once the boss's death animation has finished.

@export var tongue_scene: PackedScene ## The Tongue scene to spawn when the tongue attack fires.

@export_group("Debug")
@export var debug_log: bool = false ## Prints what the boss is doing, for testing.
@export var force_attack: bool = false ## When true, the boss only ever uses debug_attack.
@export var debug_attack: AttackType = AttackType.JUMP ## The attack used while force_attack is on.
@export var rng_seed: int = 0 ## When not 0, the boss's randomness is reproducible.

@export_group("Belch")
@export var belch_table: BelchTable ## What the belch can shoot, with weights.
@export var targets_per_wave: int = 4 ## How many tiles each wave lands on.
@export var player_targets: int = 1 ## How many of those tiles are within 1 tile of the player.
@export var belch_range: int = 6 ## How far from the boss, in tiles, shots can land.
@export var belch_tint: Color = Color(0.6, 1.0, 0.6) ## Color of the belch warning tiles.
@export var mouth_offset: Vector2 = Vector2.ZERO ## Where arcs start, relative to the boss's center.
@export var lob_height: float = 24.0 ## How high the arcs peak, in pixels.
@export var lob_duration: float = 0.45 ## How long each arc takes, in seconds.

@export_group("Jump")
@export var jump_candidates: int = 3 ## The jump picks randomly among this many spots nearest the player.
@export var landing_tint: Color = Color(1.0, 0.8, 0.2) ## Color of the landing warning.
@export var shockwave_tint: Color = Color(1.0, 0.5, 0.2) ## Color of the shockwave warning.
@export var shockwave_tile_scene: PackedScene ## The damage tile scene for the shockwave. Its lifetime_turns must be 0.
@export var landing_damage: int = 2 ## Damage to anything the boss lands on.
@export var jump_duration: float = 0.6 ## Seconds the arc takes.
@export var jump_height: float = 48.0 ## How high the boss rises, in pixels.
@export var max_shockwave_rings: int = 20 ## Safety cap on how far a shockwave spreads.
@export var shockwave_ring_spacing: int = 2 ## Every Nth ring is solid. 2 is every other ring.

@export_group("Recovery")
@export var tongue_recovery: int = 1 ## Ticks the boss does nothing after the tongue.
@export var belch_recovery: int = 2 ## Ticks the boss does nothing after the belch.
@export var jump_recovery: int = 5 ## Ticks the boss does nothing after the jump.

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurtbox: Hurtbox = $Hurtbox

var tongue_telegraph: Telegraph ## The warning shown for the pending tongue, or null.
var tongue_direction: Vector2i = Vector2i.ZERO ## The direction of the pending tongue.
var tongue_length: int = 0 ## How many cells long the pending tongue is.
var tongue_node: Tongue ## The visual currently playing, or null.

var belch_telegraph: Telegraph ## The warning for the wave that launches next.
var belch_plan: Dictionary[Vector2i, BelchEntry] = {} ## What each warned tile will receive.
var active_telegraphs: Array[Telegraph] = [] ## Every warning with arcs still on the way.
var active_lobs: Array[Lob] = [] ## The arcs currently in the air.
var lobs_in_flight: int = 0 ## How many arcs have not landed yet.

var jump_target: Vector2i = Vector2i.ZERO ## Top-left cell of the planned landing. Equal to grid_position means no jump.
var jump_telegraph: Telegraph ## The warning shown on the landing tiles.
var jump_tween: Tween ## The jump arc while it is playing, or null.
var shockwaves: Array[Shockwave] = [] ## Shockwaves currently spreading.

var state: State = State.IDLE ## What the boss is currently doing.
var current_attack: AttackType = AttackType.JUMP ## The attack in progress, or the last one used.
var has_used_attack: bool = false ## False until the first attack starts. Stops the no-repeat rule from using a stale value.
var recovery_left: int = 0 ## Turns of recovery remaining.
var attack_turns_left: int = 0 ## How many more turns the current attack runs.
var bag: Array[AttackType] = [] ## Attacks still to be dealt before the next reshuffle.
var rng: RandomNumberGenerator = RandomNumberGenerator.new() ## The boss's own random source.
var pose: String = "" ## The animation held during an attack. Empty means the boss is idle.
var is_dying: bool = false ## True once the boss has died and is playing its death animation.

## Makes sure the boss still takes turns, and turns off the missing-pattern warning.
func _init() -> void:
	super()
	warns_without_pattern = false

## Seeds the random generator and starts listening for animation and turn events.
func _ready() -> void:
	anim_player = $AnimationPlayer
	super()
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	UpdateManager.turn_finished.connect(_on_turn_finished)
	sprite.animation_finished.connect(_on_sprite_animation_finished)
	update_animation()

## Runs one turn of whichever state the boss is in.
func take_turn() -> void:
	match state:
		State.IDLE:
			_face_player()
			_start_attack(_pick_next_attack())
		State.ATTACKING:
			if _advance_attack():
				recovery_left = _get_recovery_turns(current_attack)
				state = State.RECOVERING if recovery_left > 0 else State.IDLE
				_log("Boss finished %s, recovering for %d turns" % [AttackType.keys()[current_attack], recovery_left])
		State.RECOVERING:
			_face_player()
			recovery_left -= 1
			if recovery_left <= 0:
				state = State.IDLE

## Chooses the next attack from the shuffle bag, or the debug attack when forced.
## [return] The attack to perform.
func _pick_next_attack() -> AttackType:
	if force_attack:
		return debug_attack
	if bag.is_empty():
		_refill_bag()
	return bag.pop_back()

## Fills the bag with every attack in random order.
## If the first card to be dealt would repeat the last attack, it swaps with another card.
func _refill_bag() -> void:
	bag.clear()
	for type_index: int in AttackType.values():
		bag.append(type_index as AttackType)
	# Fisher-Yates shuffle using our own seeded rng
	for i: int in range(bag.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swap: AttackType = bag[i]
		bag[i] = bag[j]
		bag[j] = swap
	# pop_back deals the last card, so that is the one to check
	if has_used_attack and bag.back() == current_attack:
		var other: int = rng.randi_range(0, bag.size() - 2)
		var swap_card: AttackType = bag[other]
		bag[other] = bag.back()
		bag[bag.size() - 1] = swap_card

## Begins the given attack and moves the boss into the attacking state.
## [param type] The attack to begin.
func _start_attack(type: AttackType) -> void:
	current_attack = type
	has_used_attack = true
	state = State.ATTACKING
	match type:
		AttackType.JUMP:
			_start_jump()
		AttackType.BELCH:
			_start_belch()
		AttackType.TONGUE:
			_start_tongue()
	_log("Boss starts %s" % AttackType.keys()[type])

## Advances the current attack by one turn.
## [return] True when the attack has finished and the boss should recover.
func _advance_attack() -> bool:
	attack_turns_left -= 1
	match current_attack:
		AttackType.JUMP:
			if attack_turns_left <= 0:
				_execute_jump()
		AttackType.BELCH:
			_advance_belch()
		AttackType.TONGUE:
			if attack_turns_left <= 0:
				_fire_tongue()
	return attack_turns_left <= 0

## Cancels everything in progress, leaves the grid, and plays the death animation.
## The boss is freed, and defeated is emitted, when the animation ends.
func die() -> void:
	if is_dying:
		return
	is_dying = true
	_clear_arena_hazards()
	state = State.IDLE
	pose = ""
	if tongue_telegraph != null:
		tongue_telegraph.clear()
		tongue_telegraph = null
	if is_instance_valid(tongue_node):
		tongue_node.queue_free()
	for telegraph: Telegraph in active_telegraphs:
		telegraph.clear()
	active_telegraphs.clear()
	belch_telegraph = null
	for lob: Lob in active_lobs:
		if is_instance_valid(lob):
			lob.queue_free()
	active_lobs.clear()
	if jump_telegraph != null:
		jump_telegraph.clear()
		jump_telegraph = null
	for wave: Shockwave in shockwaves:
		wave.clear()
	shockwaves.clear()
	if is_instance_valid(jump_tween):
		jump_tween.kill()
	clear_telegraph()

	_set_animating(false)
	GridWorld.remove_entity(self)
	UpdateManager.unregister(self)
	hurtbox.set_deferred("monitorable", false)

	var frames: SpriteFrames = sprite.sprite_frames
	if frames != null and frames.has_animation("Death") and not frames.get_animation_loop("Death"):
		_log("Boss animation: Death")
		sprite.play("Death")
	else:
		_finish_death()

## Announces the defeat and removes the boss.
func _finish_death() -> void:
	defeated.emit()
	queue_free()

## Removes everything the boss left lying around, so the player isn't killed after winning.
func _clear_arena_hazards() -> void:
	for entity: Entity in GridWorld.loose_entities.duplicate():
		if is_instance_valid(entity) and entity is Fly:
			entity.die()
	for effect: TileEffect in GridWorld.effects.values():
		if is_instance_valid(effect):
			effect.queue_free()

# ---------------------------------------------------------------- animation

## Plays an animation on the sprite, warning instead of crashing if it doesn't exist.
## [param animation_name] The SpriteFrames animation to play.
func _play(animation_name: String) -> void:
	var frames: SpriteFrames = sprite.sprite_frames
	if frames == null or not frames.has_animation(animation_name):
		push_warning("%s has no animation '%s'" % [name, animation_name])
		return
	_log("Boss animation: %s" % animation_name)
	sprite.play(animation_name)

## Holds an animation for the length of an attack stage.
## It comes back after being interrupted by a hit.
## [param animation_name] The animation to hold.
func _set_pose(animation_name: String) -> void:
	pose = animation_name
	_play(animation_name)

## Ends the held animation and goes back to idling.
func _clear_pose() -> void:
	pose = ""
	update_animation()

## Plays the held pose, or the idle animation for the current facing.
func update_animation() -> void:
	if is_dying:
		return
	if pose != "":
		_play(pose)
	else:
		_play("Idle" + DIRECTION_NAMES[facing])

## Plays the directional hit animation on top of the shared flash.
func play_take_damage() -> void:
	if is_dying:
		return
	_log("Boss flash: TakeDamage (AnimationPlayer)")
	super()
	_play("TakeDamage" + DIRECTION_NAMES[facing])

## Returns the boss to its pose or idle after a one-shot animation ends, or finishes dying.
func _on_sprite_animation_finished() -> void:
	var finished: String = sprite.animation
	if is_dying:
		if finished == "Death":
			_finish_death()
		return
	if finished.begins_with("TakeDamage") or finished == "Landing":
		update_animation()

## Turns the boss toward the player along the axis they are farthest apart on.
## Does nothing while an attack pose is being held.
func _face_player() -> void:
	if pose != "" or is_dying or not is_instance_valid(GridWorld.player):
		return
	var middle: Vector2i = grid_position + size / 2
	var delta: Vector2i = GridWorld.player.grid_position - middle
	if delta == Vector2i.ZERO:
		return
	var direction: Vector2i = Vector2i.ZERO
	if absi(delta.x) >= absi(delta.y):
		direction = Vector2i(signi(delta.x), 0)
	else:
		direction = Vector2i(0, signi(delta.y))
	facing = DIRECTION_VECTORS.find_key(direction)

# ------------------------------------------------------------------- tongue

## Picks a direction and length, then shows the warning. The tongue lands next turn.
## If the boss can't aim anywhere, nothing is shown and the attack does nothing.
func _start_tongue() -> void:
	attack_turns_left = 1
	tongue_telegraph = null
	tongue_direction = _pick_tongue_direction()
	if tongue_direction == Vector2i.ZERO:
		return
	facing = DIRECTION_VECTORS.find_key(tongue_direction)
	_set_pose("Tongue" + DIRECTION_NAMES[facing])
	tongue_length = _get_tongue_length(tongue_direction)
	var cells: Array[Vector2i] = _get_tongue_cells(tongue_direction, tongue_length)
	tongue_telegraph = show_telegraph(cells, null, COLORS.RED)

## Hits everything under the tongue, clears the warning and plays the visual.
func _fire_tongue() -> void:
	if tongue_telegraph == null:
		return
	var cells: Array[Vector2i] = tongue_telegraph.cells.duplicate()
	tongue_telegraph.clear()
	tongue_telegraph = null

	for entity: Entity in GridWorld.get_entities_in(cells):
		if entity is Player or entity is Enemy:
			if entity != self:
				entity.take_hit(damage)

	_play_tongue_visual(tongue_direction, tongue_length)

## Spawns the Tongue node and keeps input locked until it finishes.
## [param direction] The direction the tongue points.
## [param length] How many cells long it is.
func _play_tongue_visual(direction: Vector2i, length: int) -> void:
	assert(tongue_scene != null, "%s has no tongue_scene assigned" % name)
	var starts: Array[Vector2i] = _get_lane_starts(direction)
	var start_world: Vector2 = Vector2.ZERO
	for cell: Vector2i in starts:
		# The lane start is the first cell past the boss, so step back one to land on the boss's edge cell.
		start_world += GridWorld.cell_to_world(cell - direction)
	start_world /= float(starts.size())

	tongue_node = tongue_scene.instantiate() as Tongue
	get_parent().add_child(tongue_node)
	tongue_node.finished.connect(_on_tongue_finished)
	_set_animating(true)
	# One extra segment, because the visual now starts on the boss's own cell.
	tongue_node.play(start_world, direction, length + 1, float(GridWorld.get_tile_size().x))

## Lets input and turns continue once the tongue has pulled back.
func _on_tongue_finished() -> void:
	_set_animating(false)
	_clear_pose()

## Chooses the axis along which the player is farthest from the boss, falling back to the other axis.
## [return] The tongue direction, or Vector2i.ZERO if no direction has room.
func _pick_tongue_direction() -> Vector2i:
	var player_cell: Vector2i = Vector2i.ZERO
	if is_instance_valid(GridWorld.player):
		player_cell = GridWorld.player.grid_position
	var low: Vector2i = grid_position
	var high: Vector2i = grid_position + size - Vector2i.ONE
	var dx: int = player_cell.x - clampi(player_cell.x, low.x, high.x)
	var dy: int = player_cell.y - clampi(player_cell.y, low.y, high.y)

	var horizontal: Vector2i = Vector2i(signi(dx) if dx != 0 else 1, 0)
	var vertical: Vector2i = Vector2i(0, signi(dy) if dy != 0 else 1)
	var preferred: Vector2i = horizontal if absi(dx) >= absi(dy) and dx != 0 else vertical
	var other: Vector2i = vertical if preferred == horizontal else horizontal

	for candidate: Vector2i in [preferred, other, -preferred, -other]:
		if _get_tongue_length(candidate) > 0:
			return candidate
	return Vector2i.ZERO

## Returns the first tongue cell in each lane, which is the cell just past each footprint edge.
## [param direction] The direction the tongue points.
## [return] One cell per lane.
func _get_lane_starts(direction: Vector2i) -> Array[Vector2i]:
	var footprint: Array[Vector2i] = get_footprint()
	var starts: Array[Vector2i] = []
	for cell: Vector2i in footprint:
		if not footprint.has(cell + direction):
			starts.append(cell + direction)
	return starts

## Counts how far the tongue can reach before any lane hits a wall.
## [param direction] The direction the tongue points.
## [return] The length in cells, which is the shortest lane.
func _get_tongue_length(direction: Vector2i) -> int:
	var shortest: int = MAX_TONGUE_LENGTH
	for start: Vector2i in _get_lane_starts(direction):
		var count: int = 0
		var cell: Vector2i = start
		while count < MAX_TONGUE_LENGTH and GridWorld.is_walkable(cell):
			count += 1
			cell += direction
		shortest = mini(shortest, count)
	return shortest

## Lists every cell the tongue covers.
## [param direction] The direction the tongue points.
## [param length] How many cells long it is.
## [return] All lanes' cells.
func _get_tongue_cells(direction: Vector2i, length: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for start: Vector2i in _get_lane_starts(direction):
		for i: int in range(length):
			cells.append(start + direction * i)
	return cells

# ------------------------------------------------------------------- belch

## Starts the belch: switches to the belch pose and warns about the first wave.
func _start_belch() -> void:
	attack_turns_left = BELCH_WAVES
	_face_player()
	_set_pose("Belching")
	_plan_belch_wave()

## Launches the warned wave, then warns about the next one if there is one.
func _advance_belch() -> void:
	_launch_belch_wave()
	if attack_turns_left > 0:
		_plan_belch_wave()
	else:
		_clear_pose()

## Chooses the next wave's tiles and what each one receives, then shows the warning.
func _plan_belch_wave() -> void:
	assert(belch_table != null, "%s has no belch_table assigned" % name)
	var cells: Array[Vector2i] = _choose_belch_cells()
	belch_plan.clear()
	for cell: Vector2i in cells:
		belch_plan[cell] = belch_table.pick(rng)
	belch_telegraph = show_telegraph(cells, null, belch_tint)
	active_telegraphs.append(belch_telegraph)

## Sends one arc to every tile of the warned wave.
func _launch_belch_wave() -> void:
	var telegraph: Telegraph = belch_telegraph
	var plan: Dictionary[Vector2i, BelchEntry] = belch_plan.duplicate()
	belch_telegraph = null
	belch_plan.clear()
	if telegraph == null:
		return
	if telegraph.cells.is_empty():
		active_telegraphs.erase(telegraph)
		return

	var start_world: Vector2 = global_position + mouth_offset
	for cell: Vector2i in telegraph.cells.duplicate():
		var entry: BelchEntry = plan[cell]
		var lob: Lob = Lob.new()
		get_parent().add_child(lob)
		lob.landed.connect(_on_lob_landed.bind(lob, cell, entry, telegraph))
		active_lobs.append(lob)
		lobs_in_flight += 1
		lob.fly(entry.lob_texture, start_world, GridWorld.cell_to_world(cell), lob_height, lob_duration)
	_set_animating(true)

## Creates the shot's contents where an arc landed, and unlocks input after the last one.
## [param lob] The arc that landed.
## [param cell] The tile it landed on.
## [param entry] What it carried.
## [param telegraph] The warning that tile belonged to.
func _on_lob_landed(lob: Lob, cell: Vector2i, entry: BelchEntry, telegraph: Telegraph) -> void:
	active_lobs.erase(lob)
	telegraph.clear_cell(cell)
	if telegraph.cells.is_empty():
		active_telegraphs.erase(telegraph)

	match entry.kind:
		BelchEntry.Kind.EFFECT:
			GridWorld.add_effect(entry.payload, cell)
		BelchEntry.Kind.ENTITY:
			GridWorld.spawn_entity(entry.payload, cell, get_parent())

	lobs_in_flight = maxi(0, lobs_in_flight - 1)
	if lobs_in_flight == 0:
		_set_animating(false)

## Picks the tiles for one wave: some near the player, the rest anywhere in range.
## [return] The chosen tiles, with no repeats.
func _choose_belch_cells() -> Array[Vector2i]:
	var center: Vector2i = grid_position + size / 2
	var footprint: Array[Vector2i] = get_footprint()
	var player_cell: Vector2i = center
	if is_instance_valid(GridWorld.player):
		player_cell = GridWorld.player.grid_position

	var reserved: Array[Vector2i] = []
	for telegraph: Telegraph in active_telegraphs:
		reserved.append_array(telegraph.cells)

	var candidates: Array[Vector2i] = []
	var near_player: Array[Vector2i] = []
	for x: int in range(center.x - belch_range, center.x + belch_range + 1):
		for y: int in range(center.y - belch_range, center.y + belch_range + 1):
			var cell: Vector2i = Vector2i(x, y)
			if footprint.has(cell) or not GridWorld.is_walkable(cell):
				continue
			if GridWorld.is_occupied(cell) and cell != player_cell:
				continue
			if GridWorld.has_effect(cell) or reserved.has(cell):
				continue
			candidates.append(cell)
			if maxi(absi(cell.x - player_cell.x), absi(cell.y - player_cell.y)) <= 1:
				near_player.append(cell)

	var chosen: Array[Vector2i] = []
	_draw_random_cells(near_player, player_targets, chosen)
	_draw_random_cells(candidates, targets_per_wave - chosen.size(), chosen)
	return chosen

## Moves random cells from a pool into the chosen list, skipping any already chosen.
## [param pool] The cells to pick from.
## [param count] How many to pick, at most.
## [param chosen] The list to add to.
func _draw_random_cells(pool: Array[Vector2i], count: int, chosen: Array[Vector2i]) -> void:
	var available: Array[Vector2i] = []
	for cell: Vector2i in pool:
		if not chosen.has(cell):
			available.append(cell)
	for _i: int in range(mini(count, available.size())):
		var index: int = rng.randi_range(0, available.size() - 1)
		chosen.append(available[index])
		available.remove_at(index)

# -------------------------------------------------------------------- jump

## Picks the landing spot and warns about it. The jump happens next turn.
func _start_jump() -> void:
	attack_turns_left = 1
	jump_target = _pick_landing_cell()
	_face_player()
	_set_pose("PrepareJump")
	if jump_target != grid_position:
		jump_telegraph = show_telegraph(get_footprint_at(jump_target), null, landing_tint)

## Chooses a jump spot among the nearest to the player.
## [return] The top-left landing cell, or grid_position if no spot is usable.
func _pick_landing_cell() -> Vector2i:
	var player_cell: Vector2i = grid_position
	if is_instance_valid(GridWorld.player):
		player_cell = GridWorld.player.grid_position

	var options: Array[Vector2i] = []
	for node: Node in get_tree().get_nodes_in_group(JUMP_SPOT_GROUP):
		var marker: Marker2D = node as Marker2D
		if marker == null:
			continue
		var cell: Vector2i = position_to_cell(marker.global_position)
		if cell == grid_position or not _is_landing_valid(cell):
			continue
		options.append(cell)
	if options.is_empty():
		return grid_position

	options.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _jump_distance(a, player_cell) < _jump_distance(b, player_cell))
	var pool: int = mini(jump_candidates, options.size())
	return options[rng.randi_range(0, pool - 1)]

## Returns whether every tile of the footprint would have ground at the given landing cell.
## [param cell] The top-left landing cell.
## [return] True if the whole footprint is walkable.
func _is_landing_valid(cell: Vector2i) -> bool:
	for covered: Vector2i in get_footprint_at(cell):
		if not GridWorld.is_walkable(covered):
			return false
	return true

## Measures how far a landing spot is from the player.
## [param cell] The top-left landing cell.
## [param player_cell] Where the player is.
## [return] Manhattan distance from the middle of the landing area to the player.
func _jump_distance(cell: Vector2i, player_cell: Vector2i) -> int:
	var middle: Vector2i = cell + size / 2
	return absi(middle.x - player_cell.x) + absi(middle.y - player_cell.y)

## Starts the arc toward the warned spot. The landing resolves when the arc ends.
func _execute_jump() -> void:
	if jump_target == grid_position:
		_clear_pose()
		return
	var start_position: Vector2 = position
	var end_position: Vector2 = cell_to_position(jump_target)
	_set_animating(true)
	GridWorld.remove_entity(self)
	_set_pose("InAir")
	jump_tween = create_tween()
	jump_tween.tween_method(_set_jump_progress.bind(start_position, end_position), 0.0, 1.0, jump_duration)
	jump_tween.tween_callback(_on_jump_landed)

## Places the boss along the jump: sliding between the two cells while rising and falling in an arc.
## [param t] How far through the jump it is, from 0 to 1.
## [param start_position] Where the jump began.
## [param end_position] Where it ends.
func _set_jump_progress(t: float, start_position: Vector2, end_position: Vector2) -> void:
	var lift: float = 4.0 * jump_height * t * (1.0 - t)
	position = start_position.lerp(end_position, t) + Vector2(0.0, -lift)

## Lands: clears whoever is in the way, takes the new cells and starts the shockwave.
func _on_jump_landed() -> void:
	_displace_landing_blockers(jump_target)
	GridWorld.move_entity(self, jump_target)
	position = cell_to_position(grid_position)
	if jump_telegraph != null:
		jump_telegraph.clear()
		jump_telegraph = null
	pose = ""
	_play("Landing")
	_start_shockwave()
	_set_animating(false)

## Hurts and shoves away everything standing where the boss is about to land.
## [param landing] The top-left landing cell.
func _displace_landing_blockers(landing: Vector2i) -> void:
	var cells: Array[Vector2i] = get_footprint_at(landing)
	for blocker: Entity in GridWorld.get_entities_in(cells):
		if blocker == self or not blocker.occupies_cell:
			continue
		if blocker is Player or blocker is Enemy:
			blocker.take_hit(landing_damage)
		if not is_instance_valid(blocker) or blocker.is_queued_for_deletion():
			continue
		var free_cell: Vector2i = GridWorld.find_nearest_free_cell(blocker.grid_position, cells)
		if free_cell == GridWorld.NO_CELL:
			blocker.die()
			continue
		var shove_path: Array[Vector2i] = [free_cell]
		GridWorld.travel(blocker, shove_path)
		blocker.slide_along(shove_path, 0.12)

## Creates a shockwave around the boss's new position and warns about its first ring.
func _start_shockwave() -> void:
	assert(shockwave_tile_scene != null, "%s has no shockwave_tile_scene assigned" % name)
	var wave: Shockwave = Shockwave.new()
	wave.origin = grid_position
	wave.size = size
	wave.ring_spacing = shockwave_ring_spacing
	wave.ring = 1
	wave.telegraph = show_telegraph(wave.get_ring_cells(1), null, shockwave_tint)
	shockwaves.append(wave)

## Moves every shockwave forward one ring after each world turn.
func _on_turn_finished() -> void:
	for wave: Shockwave in shockwaves.duplicate():
		_advance_shockwave(wave)
		if wave.finished and wave.live_tiles.is_empty() and wave.telegraph == null:
			shockwaves.erase(wave)

## Turns the warned ring into damage tiles, removes the old ones, and warns about the next ring.
## Skipped rings show nothing, so the wave seems to jump across the gap.
## [param wave] The shockwave to advance.
func _advance_shockwave(wave: Shockwave) -> void:
	wave.clear_tiles()
	if wave.finished:
		return

	if wave.telegraph != null:
		var cells: Array[Vector2i] = wave.telegraph.cells.duplicate()
		wave.telegraph.clear()
		wave.telegraph = null
		for cell: Vector2i in cells:
			var tile: TileEffect = GridWorld.add_effect(shockwave_tile_scene, cell, true)
			if tile != null:
				wave.live_tiles.append(tile)

	var next_ring: int = wave.ring + maxi(1, wave.ring_spacing)
	var next_cells: Array[Vector2i] = wave.get_ring_cells(next_ring)
	if next_ring > max_shockwave_rings or next_cells.is_empty():
		wave.finished = true
		return
	wave.ring = next_ring
	wave.telegraph = show_telegraph(next_cells, null, shockwave_tint)

# ------------------------------------------------------------------ helpers

## Prints a message when debug_log is on.
## [param message] The text to print.
func _log(message: String) -> void:
	if debug_log:
		print(message)

## Returns how many ticks the boss rests after an attack.
## [param type] The attack that just finished.
## [return] The recovery length in ticks.
func _get_recovery_turns(type: AttackType) -> int:
	match type:
		AttackType.TONGUE:
			return tongue_recovery
		AttackType.BELCH:
			return belch_recovery
		AttackType.JUMP:
			return jump_recovery
	return 0
