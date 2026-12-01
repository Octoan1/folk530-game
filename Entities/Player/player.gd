class_name Player
extends Entity

@onready var camera: Camera2D = $Camera2D
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var step_left: bool = false
var focus_entity: Entity

const PROJECTILE_SCENE: PackedScene = preload("res://Entities/Projectile/projectile.tscn")
const PLAYER_ATTACK: AudioStreamWAV = preload("res://Assets/Sounds/SFX/PlayerAttack.wav")
const SNOW_WALK: AudioStreamWAV = preload("res://Assets/Sounds/SFX/SnowWalk.wav")
const PLAYER_DAMAGED: AudioStreamWAV = preload("res://Assets/Sounds/SFX/PlayerDamaged.wav")
const PLAYER_DEATH: AudioStreamWAV = preload("res://Assets/Sounds/SFX/PlayerDeath.wav")
const BOW_SHOOT: AudioStreamWAV = preload("uid://bia4yt4d8lrv")


signal restart ## Emitted when the player wants the level to restart, such as dying
signal reached_goal ## emitted when the player reaches the goal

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

## Handles input: validates a step, commits it, then advances the world.
## [param event] The input event received this frame.
func _unhandled_input(event: InputEvent) -> void:
	if health_component.is_dead or UpdateManager.is_busy() or UiManager.is_dialog_open:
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
	var target_cell: Vector2i = grid_position + direction
	var blocker: Entity = GridWorld.get_entity_at(target_cell)
	if blocker != null:
		if not blocker.on_bumped(direction):
			return

	var path: Array[Vector2i] = get_slide_path(grid_position, direction)
	if path.is_empty():
		return

	if GridWorld.is_checkpoint(path.back()):
		CheckpointManager.set_checkpoint(path.back())
		health_component.heal_health(health_component.max_health)
	
	GridWorld.move_entity(self, path.back())
	slide_along(path, SPEED)
	UpdateManager.run_turn()
	
	if path.size() > 2:
		sprite.play("Slide")
		await active_tween.finished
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
		if active_tween.is_running():
			await active_tween.finished
		if not health_component.is_dead:
			reached_goal.emit()

## The player attacks according to their attack pattern
## If there is an [Entity] that [Entity] will run [member Entity.take_hit()]
func try_attack() -> void:
	_set_animating(true)
	AudioManager.play_sfx(PLAYER_ATTACK,randf_range(.8,1.0), .2)
	var attack_cells: Array[Vector2i] = get_attack_cells()
	for attack_cell: Vector2i in attack_cells:
		var entity_status: Entity = GridWorld.get_entity_at(attack_cell)
		if entity_status != null and entity_status.is_killable:
			entity_status.take_hit()
	await play_attack_animation(attack_cells)
	UpdateManager.run_turn()

## Fires a projectile in the facing direction, or hits whatever is directly in front.
## Does nothing, and costs no turn, if the cell in front is a wall.
func try_shoot() -> void:
	assert(PROJECTILE_SCENE != null, "Player has no projectile_scene assigned")
	var cell: Vector2i = grid_position + direction_vector
	if not GridWorld.is_walkable(cell):
		return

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

## Converts an input event into a grid direction.
## [param event] The input event to interpret.
## [return] A direction vector, or Vector2i.ZERO if the event isn't a move.
func _get_direction(event: InputEvent) -> Vector2i:
	if event.is_echo():
		return Vector2i.ZERO
	if event.is_action_pressed("player_left"):
		facing = Direction.LEFT
		_update_interactable()
		return Vector2i(-1, 0)
	if event.is_action_pressed("player_right"):
		facing = Direction.RIGHT
		_update_interactable()
		return Vector2i(1, 0)
	if event.is_action_pressed("player_up"):
		facing = Direction.UP
		_update_interactable()
		return Vector2i(0, -1)
	if event.is_action_pressed("player_down"):
		facing = Direction.DOWN
		_update_interactable()
		return Vector2i(0, 1)
	return Vector2i.ZERO


func take_hit(amount: int = 1) -> void:
	if self.health_component.health == 1:
			AudioManager.play_sfx(PLAYER_DEATH, randf_range(.9,1.0), .05)
	else:
		AudioManager.play_sfx(PLAYER_DAMAGED, randf_range(.9,1.0), .05)
	
	super(amount)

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
	AudioManager.play_sfx(SNOW_WALK,randf_range(.4,.8))
	super(path, step_duration)
	sprite.play("Slide")
	#RepeatingIceSlideSound
	AudioManager.IceSlide.play()
	get_tree().create_timer(step_duration).timeout
	AudioManager.IceSlide.stop()

func _on_tween_end() -> void:
	_update_interactable()
	super()
