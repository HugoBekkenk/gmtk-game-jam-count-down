extends CharacterBody2D

@export var max_health: int = 50
@export var move_speed: float = 70.0
@export var gravity: float = 1000.0
@export var detection_range: float = 220.0
@export var attack_range: float = 55.0
@export var attack_cooldown: float = 1.2
@export var attack_damage: int = 1
@export var hitbox_offset_x: float = 60.0
@export var hit_active_frames: Vector2i = Vector2i(9, 12)
@export var hit_invuln_time: float = 0.35
@export var stagger_time: float = 0.2
@export var big_hit_threshold: int = 3
@export var flash_color: Color = Color(4, 4, 4, 1)
@export var flash_duration: float = 0.15

enum State { FREE, ATTACK, DEAD }

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var body_collision: CollisionShape2D = $CollisionShape2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_hitbox_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D

var state: State = State.FREE
var health: int
var attack_cooldown_timer: float = 0.0
var hit_invuln_timer: float = 0.0
var stagger_timer: float = 0.0
var player: Node2D = null
var hit_bodies: Array = []
var flash_tween: Tween = null


func _ready() -> void:
	health = max_health
	sprite.animation_finished.connect(_on_animation_finished)
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)
	attack_hitbox_shape.disabled = true
	player = get_tree().get_first_node_in_group("player")


func _physics_process(delta: float) -> void:
	if attack_cooldown_timer > 0.0:
		attack_cooldown_timer -= delta
	if hit_invuln_timer > 0.0:
		hit_invuln_timer -= delta
	if stagger_timer > 0.0:
		stagger_timer -= delta

	if state == State.DEAD:
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y += gravity * delta

	if player != null and state != State.ATTACK:
		sprite.flip_h = player.global_position.x > global_position.x

	match state:
		State.FREE:
			_process_ai()
		State.ATTACK:
			velocity.x = move_toward(velocity.x, 0.0, move_speed)
			_update_attack_hitbox()

	move_and_slide()

	if state == State.FREE:
		_update_movement_animation()


func _process_ai() -> void:
	if player == null or player.is_dead():
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		return

	var to_player: float = player.global_position.x - global_position.x
	var distance: float = absf(to_player)

	if distance <= attack_range:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		if attack_cooldown_timer <= 0.0:
			_start_attack()
	elif distance <= detection_range:
		velocity.x = signf(to_player) * move_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)


func _update_movement_animation() -> void:
	if stagger_timer > 0.0:
		return
	var target: StringName = &"walk" if absf(velocity.x) > 1.0 else &"idle"
	if sprite.animation != target:
		sprite.play(target)


func _start_attack() -> void:
	state = State.ATTACK
	attack_cooldown_timer = attack_cooldown
	hit_bodies.clear()
	attack_hitbox.position.x = hitbox_offset_x if sprite.flip_h else -hitbox_offset_x
	sprite.play(&"attack")


func _update_attack_hitbox() -> void:
	var active: bool = sprite.frame >= hit_active_frames.x and sprite.frame <= hit_active_frames.y
	attack_hitbox_shape.disabled = not active


func take_hit(amount: int = 1) -> void:
	if state == State.DEAD or hit_invuln_timer > 0.0:
		return
	health -= amount
	hit_invuln_timer = hit_invuln_time
	_show_hit_flash()
	if health <= 0:
		_die()
	elif state == State.FREE and amount >= big_hit_threshold:
		stagger_timer = stagger_time
		sprite.play(&"take_hit")


func _show_hit_flash() -> void:
	if flash_tween != null and flash_tween.is_valid():
		flash_tween.kill()
	sprite.modulate = flash_color
	flash_tween = create_tween()
	flash_tween.tween_property(sprite, "modulate", Color(1, 1, 1, 1), flash_duration)


func is_dead() -> bool:
	return state == State.DEAD


func _die() -> void:
	state = State.DEAD
	attack_hitbox_shape.set_deferred("disabled", true)
	body_collision.set_deferred("disabled", true)
	sprite.play(&"death")


func _on_attack_hitbox_body_entered(body: Node) -> void:
	if body in hit_bodies:
		return
	if body.is_in_group("player") and body.has_method("is_dead") and not body.is_dead():
		hit_bodies.append(body)
		body.take_hit(attack_damage)


func _on_animation_finished() -> void:
	match state:
		State.ATTACK:
			attack_hitbox_shape.set_deferred("disabled", true)
			state = State.FREE
		State.DEAD:
			queue_free()
