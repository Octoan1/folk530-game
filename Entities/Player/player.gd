class_name Player
extends Entity

@onready var camera: Camera2D = $Camera2D
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

@export var max_arrows: int = 3 ## The most arrows the player can hold.

var step_left: bool = false
var focus_entity: Entity
var arrows: int = 0 ## Arrows the player currently has.
var sword_ready: bool = true ## False after a swing, until the player moves.

const PROJECTILE_SCENE: PackedScene = preload("res://Entities/Projectile/projectile.tscn")
const PLAYER_ATTACK: AudioStreamWAV = preload("res://Assets/Sounds/SFX/PlayerAttack.wav")
const SNOW_WALK: AudioStreamWAV = preload("res://Assets/Sounds/SFX/SnowWalk.wav")
const PLAYER_DAMAGED: AudioStreamWAV = preload("res://Assets/Sounds/SFX/PlayerDamaged.wav")
const PLAYER_DEATH: AudioStreamWAV = preload("res://Assets/Sounds/SFX/PlayerDeath.wav")
const BOW_SHOOT: AudioStreamWAV = preload("uid://bia4yt4d8lrv")


signal restart ## Emitted when the player wants the level to restart, such as dying
signal reached_goal ## emitted when the player reaches the goal
signal arrows_changed(current: int, maximum: int) ## Emitted whenever the arrow count changes, for a HUD to show.
signal health_changed(val: float)
signal sword_ready_changed(is_ready: bool) ## Emitted when the sword is used or recharged.

const DIRECTION_ANIMATIONS: Dictionary[Direction, String] = {
	Direction.LEFT: "IdleLeft",
	Direction.RIGHT: "IdleRight",
	Direction.UP: "IdleUp",
	Direction.DOWN: "IdleDown"
}

## Sets the player to act from input instead of from the turn list.
func _init() -> void:
	super()
	takes_turns = false

## Snaps the player to its starting grid cell.
func _ready() -> void:
	super()
	update_animation()
	anim_player = $AnimationPlayer
	anim_player.play("RESET")
	arrows = max_arrows
	arrows_changed.emit(arrows, max_arrows)
	sword_ready_changed.emit(sword_ready)
	health_component.health_changed.connect(_emit_health)
	$PlayerUI.show()

## Handles input: validates a step, commits it, then advances the world.
## [param event] The input event received this frame.
func _unhandled_input(event: InputEvent) -> void:
	if health_component.is_dead or UpdateManager.is_busy() or UiManager.is_dialog_open:
		return
	
	if _is_action_event(event) and tick_sleep():
		UpdateManager.run_turn()
		return
	
	if event.is_action_pressed("player_interact"):
		try_interact()

	var direction: Vector2i = _get_direction(event)
	if direction != Vector2i.ZERO:
		try_move(direction)
	
	if event.is_action_pressed("player_attack") and not event.is_echo():
		try_attack()
	
	if event.is_action_pressed("player_shoot"): 
		try_shoot()

## updates the idle animation to the direction the player is facing
func update_animation() -> void:
	var anim_name: String = DIRECTION_ANIMATIONS[facing]
	sprite.play(anim_name)

## Plays the attack animation, spawns the attacks markers
func play_attack_animation(cells: Array[Vector2i]) -> void:
	if facing == Direction.DOWN:
		sprite.play("AttackDown")
	elif facing == Direction.UP:
		sprite.play("AttackUp")
	elif facing == Direction.LEFT:
		sprite.play("AttackLeft")
	elif facing == Direction.RIGHT:
		sprite.play("AttackRight")

	var attacks: Array[Attack] = spawn_attack_markers(cells)
	await get_tree().create_timer(0.1).timeout
	for att: Attack in attacks:
		att.end_attack()

func _play_shoot_sprite() -> void:
	if facing == Direction.DOWN:
		sprite.play("ShootDown")
	elif facing == Direction.UP:
		sprite.play("ShootUp")
	elif facing == Direction.LEFT:
		sprite.play("ShootLeft")
	elif facing == Direction.RIGHT:
		sprite.play("ShootRight")

## Moves the player one step, sliding further if the path includes ice.
## If the step is blocked, nothing happens and no turn is spent.
## If an entity is in the way, it is asked to move aside first (e.g. a pushable rock).
## [param direction] The direction the player is trying to move.
func try_move(direction: Vector2i) -> void:
	var turned: bool = _face_direction(direction)
	var target_cell: Vector2i = grid_position + direction
	var blocker: Entity = GridWorld.get_entity_at(target_cell)
	if blocker != null:
		if not blocker.on_bumped(direction):
			_turn_in_place(turned, blocker)
			return

	var path: Array[Vector2i] = get_slide_path(grid_position, direction)
	if path.is_empty():
		if not GridWorld.is_walkable(target_cell):
			_turn_in_place(turned, null)
		return
	
	GridWorld.travel(self, path)
	_restore_ammo()
	slide_along(path, SPEED)
	if GridWorld.is_checkpoint(path.back()):
		CheckpointManager.set_checkpoint(path.back())
		await active_tween.finished
		GridWorld.light_checkpoint(path.back())
		health_component.heal_health(health_component.max_health)
	_update_interactable()
	UpdateManager.run_turn()
	
	if path.size() > 2:
		sprite.play("Slide")
		await slide_finished
		update_animation()
	else:
		if facing == Direction.DOWN:
			sprite.play("StepDownLeft" if step_left else "StepDownRight")
		elif facing == Direction.UP:
			sprite.play("StepUpLeft" if step_left else "StepUpRight")
		elif facing == Direction.LEFT:
			sprite.play("StepLeft1" if step_left else "StepLeft2")
		elif facing == Direction.RIGHT:
			sprite.play("StepRight1" if step_left else "StepRight2")
		step_left = not step_left

	
	if GridWorld.is_goal(path.back()):
		if is_animating:
			await slide_finished
		if not health_component.is_dead:
			reached_goal.emit()

## The player attacks according to their attack pattern
## If there is an [Entity] that [Entity] will run [member Entity.take_hit()]
func try_attack() -> void:
	if not sword_ready:
		return
	_set_sword_ready(false)
	_set_animating(true)
	AudioManager.play_sfx(PLAYER_ATTACK,randf_range(.8,1.0), .2)
	var attack_cells: Array[Vector2i] = get_attack_cells()
	for target: Entity in GridWorld.get_entities_in(attack_cells):
		if target.is_killable:
			target.take_hit(damage)
	await play_attack_animation(attack_cells)
	UpdateManager.run_turn()

## Fires a projectile in the facing direction, or hits whatever is directly in front.
## Does nothing, and costs no turn, if the cell in front is a wall.
func try_shoot() -> void:
	assert(PROJECTILE_SCENE != null, "Player has no projectile_scene assigned")
	var cell: Vector2i = grid_position + direction_vector
	if not GridWorld.is_walkable(cell):
		return
	
	if arrows <= 0:
		return
	_set_arrows(arrows - 1)
	_set_animating(true)
	_play_shoot_sprite()
	AudioManager.play_sfx(BOW_SHOOT, randf_range(.8,1), .4)

	var target: Entity = GridWorld.get_entity_at(cell)
	if target != null:
		if target.is_killable:
			target.take_hit(damage)
	else:
		var projectile: Projectile = PROJECTILE_SCENE.instantiate() as Projectile
		projectile.position = GridWorld.cell_to_world(cell)
		projectile.facing = facing
		get_parent().add_child(projectile)
	UpdateManager.run_turn()

func try_interact() -> void:
	var ent: Entity = GridWorld.get_entity_at(grid_position + direction_vector)
	if ent != null and ent.can_interact():
		ent.interact()

func _update_interactable() -> void:
	var new_entity: Entity = GridWorld.get_entity_at(grid_position + direction_vector)
	if focus_entity == new_entity:
		return
	if focus_entity != null:
		focus_entity.hide_prompt()
	focus_entity = new_entity
	if focus_entity != null and focus_entity.can_interact():
		focus_entity.show_prompt()

## Reads which direction the player pressed, without changing anything.
## [param event] The input event received.
## [return] The pressed direction, or Vector2i.ZERO if it wasn't a fresh direction press.
func _get_direction(event: InputEvent) -> Vector2i:
	if event.is_echo():
		return Vector2i.ZERO
	if event.is_action_pressed("player_left"):
		return Vector2i.LEFT
	if event.is_action_pressed("player_right"):
		return Vector2i.RIGHT
	if event.is_action_pressed("player_up"):
		return Vector2i.UP
	if event.is_action_pressed("player_down"):
		return Vector2i.DOWN
	return Vector2i.ZERO

## Turns the player to face a direction and refreshes what they can interact with.
## [param direction] The direction to face.
## [return] True if the player was facing a different way before.
func _face_direction(direction: Vector2i) -> bool:
	var new_facing: Direction = DIRECTION_VECTORS.find_key(direction)
	var turned: bool = new_facing != facing
	facing = new_facing
	_update_interactable()
	return turned


func take_hit(amount: int = 1) -> void:
	if self.health_component.health == 1:
			AudioManager.play_sfx(PLAYER_DEATH, randf_range(.9,1.0), .05)
	else:
		AudioManager.play_sfx(PLAYER_DAMAGED, randf_range(.9,1.0), .05)
	
	super(amount)
	health_changed.emit(health_component.health)

## Restarts the level from the start or previous checkpoint
func die() -> void:
	restart.emit()

func _on_animated_sprite_2d_animation_finished() -> void:
	if sprite.animation.begins_with("Step"):
		update_animation()
	if sprite.animation.begins_with("Attack") or sprite.animation.begins_with("Shoot"):
		_set_animating(false)
		update_animation()
	
func slide_along(path: Array[Vector2i], step_duration: float) -> void:
	AudioManager.play_sfx(SNOW_WALK, randf_range(.4, .8))
	super(path, step_duration)
	if path.size() > 2:
		sprite.play("Slide")
	#RepeatingIceSlideSound
	AudioManager.IceSlide.play()
	get_tree().create_timer(step_duration).timeout
	AudioManager.IceSlide.stop()

## Returns to the idle pose when a slide ends, no matter what started it.
func _on_tween_end() -> void:
	super()
	if sprite.animation == "Slide":
		update_animation()

## Returns whether an input event is a move, attack or shot, which are the things that cost a turn.
## [param event] The input event to check.
## [return] True if the player is trying to act.
func _is_action_event(event: InputEvent) -> bool:
	return _get_direction(event) != Vector2i.ZERO or event.is_action_pressed("player_attack") or event.is_action_pressed("player_shoot")

## Sets the arrow count, keeping it between 0 and the maximum.
## [param value] The new arrow count.
func _set_arrows(value: int) -> void:
	var clamped: int = clampi(value, 0, max_arrows)
	if clamped == arrows:
		return
	arrows = clamped
	arrows_changed.emit(arrows, max_arrows)

## Marks the sword as ready or spent.
## [param value] True if the player can swing.
func _set_sword_ready(value: bool) -> void:
	if value == sword_ready:
		return
	sword_ready = value
	sword_ready_changed.emit(sword_ready)

## Gives back the sword and one arrow. Called whenever the player spends a turn moving or turning in place.
func _restore_ammo() -> void:
	_set_sword_ready(true)
	_set_arrows(arrows + 1)

## Spends a turn when the player turned to face something that won't let them through.
## Turning toward an NPC you can talk to stays free, so starting a conversation doesn't cost a turn.
## [param turned] True if the player was facing a different way before this input.
## [param blocker] The entity in the way, or null if it's a wall.
func _turn_in_place(turned: bool, blocker: Entity) -> void:
	if not turned:
		return
	if blocker != null and blocker.can_interact():
		return
	_restore_ammo()
	UpdateManager.run_turn()

func _emit_health() -> void:
	health_changed.emit(health_component.health)
