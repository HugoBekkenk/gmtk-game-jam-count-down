extends CharacterBody2D

@export var speed: float = 200.0
@export var jump_velocity: float = -450.0
@export var gravity: float = 1000.0
@export var roll_speed_start: float = 340.0
@export var roll_speed_end: float = 120.0
@export_range(0.0, 1.0) var roll_control_release: float = 0.65
@export var hitbox_offset_x: float = 36.0
@export var max_health: int = 5
@export var parry_active_frames: Vector2i = Vector2i(2, 3)

const BODY_LAYER: int = 2
const BODY_MASK: int = 1 | 4
const ROLL_LAYER: int = 0
const ROLL_MASK: int = 1

const GROUND_ATTACK_HITS: Array[Dictionary] = [
	{"start": 0, "end": 1, "damage": 1},
	{"start": 8, "end": 10, "damage": 1},
	{"start": 18, "end": 20, "damage": 2},
]
const AIR_ATTACK_HITS: Array[Dictionary] = [
	{"start": 3, "end": 4, "damage": 1},
]
const COUNTER_HITS: Array[Dictionary] = [
	{"start": 6, "end": 8, "damage": 1},
	{"start": 12, "end": 14, "damage": 1},
	{"start": 18, "end": 20, "damage": 1},
	{"start": 24, "end": 26, "damage": 3},
]

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_hitbox_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D

enum State { NORMAL, ATTACK, ATTACK_AIR, ROLL, PARRY, COUNTER, TAKE_HIT, DEAD }

const GROUND_ATTACKS: Array[StringName] = [&"attack_1", &"attack_2", &"attack_3"]

var state: State = State.NORMAL
var combo_step: int = 0
var roll_direction: float = 1.0
var roll_time: float = 0.0
var roll_duration: float = 0.6
var hit_bodies: Array = []
var health: int
var combo_queued: bool = false
var current_hit_index: int = -1
var current_hit_damage: int = 0
var swing_hit_window_open: bool = false


func _ready() -> void:
	health = max_health
	sprite.animation_finished.connect(_on_animation_finished)
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)
	attack_hitbox_shape.disabled = true


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		move_and_slide()
		return

	if not is_on_floor() and state != State.ATTACK_AIR:
		velocity.y += gravity * delta

	var direction := Input.get_axis("move_left", "move_right")
	if direction != 0.0:
		sprite.flip_h = direction < 0.0
	attack_hitbox.position.x = -hitbox_offset_x if sprite.flip_h else hitbox_offset_x

	if (state == State.ATTACK or state == State.ATTACK_AIR) and _try_cancel_attack(direction):
		move_and_slide()
		return

	match state:
		State.NORMAL:
			_process_normal_input(direction)
		State.ATTACK:
			velocity.x = move_toward(velocity.x, 0.0, speed)
			_update_attack_hitbox()
			if Input.is_action_just_pressed("attack"):
				combo_queued = true
			if combo_queued and current_hit_index == -1 and swing_hit_window_open and combo_step < GROUND_ATTACKS.size():
				combo_step += 1
				combo_queued = false
				sprite.play(GROUND_ATTACKS[combo_step - 1])
		State.ATTACK_AIR:
			velocity = Vector2.ZERO
			_update_attack_hitbox()
		State.COUNTER:
			velocity.x = move_toward(velocity.x, 0.0, speed)
			_update_attack_hitbox()
		State.ROLL:
			_process_roll(delta, direction)
		_:
			velocity.x = move_toward(velocity.x, 0.0, speed)

	move_and_slide()

	if state == State.NORMAL:
		_update_movement_animation(direction)


func _try_cancel_attack(direction: float) -> bool:
	if not swing_hit_window_open:
		return false
	if Input.is_action_just_pressed("dodge") and is_on_floor():
		attack_hitbox_shape.set_deferred("disabled", true)
		combo_step = 0
		combo_queued = false
		_start_roll()
		return true
	if Input.is_action_just_pressed("parry"):
		attack_hitbox_shape.set_deferred("disabled", true)
		combo_step = 0
		combo_queued = false
		_start_parry()
		return true
	if state == State.ATTACK and direction != 0.0:
		attack_hitbox_shape.set_deferred("disabled", true)
		combo_step = 0
		combo_queued = false
		state = State.NORMAL
		return true
	return false


func _current_hit_windows() -> Array[Dictionary]:
	match state:
		State.ATTACK:
			return GROUND_ATTACK_HITS
		State.ATTACK_AIR:
			return AIR_ATTACK_HITS
		State.COUNTER:
			return COUNTER_HITS
		_:
			return []


func _update_attack_hitbox() -> void:
	var windows: Array[Dictionary] = _current_hit_windows()
	var active_index: int = -1
	for i in range(windows.size()):
		var w: Dictionary = windows[i]
		if sprite.frame >= w["start"] and sprite.frame <= w["end"]:
			active_index = i
			break

	if active_index != current_hit_index:
		current_hit_index = active_index
		hit_bodies.clear()

	if active_index != -1:
		current_hit_damage = windows[active_index]["damage"]
		swing_hit_window_open = true

	attack_hitbox_shape.disabled = active_index == -1


func _process_roll(delta: float, direction: float) -> void:
	roll_time += delta
	var t: float = clamp(roll_time / roll_duration, 0.0, 1.0)
	if t < roll_control_release:
		var remaining: float = 1.0 - (t / roll_control_release)
		var current_speed: float = roll_speed_end + (roll_speed_start - roll_speed_end) * remaining * remaining
		velocity.x = roll_direction * current_speed
	else:
		velocity.x = direction * speed if direction != 0.0 else move_toward(velocity.x, 0.0, speed)


func _process_normal_input(direction: float) -> void:
	if Input.is_action_just_pressed("attack"):
		_start_attack()
		return
	if Input.is_action_just_pressed("dodge") and is_on_floor():
		_start_roll()
		return
	if Input.is_action_just_pressed("parry"):
		_start_parry()
		return

	if is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	velocity.x = direction * speed if direction != 0.0 else move_toward(velocity.x, 0.0, speed)


func _update_movement_animation(direction: float) -> void:
	if not is_on_floor():
		var target: StringName = &"jump_rising" if velocity.y < 0.0 else &"jump_faling"
		if sprite.animation != target:
			sprite.play(target)
	elif direction != 0.0:
		if sprite.animation != &"run":
			sprite.play(&"run")
	else:
		if sprite.animation != &"idle":
			sprite.play(&"idle")


func _start_attack() -> void:
	hit_bodies.clear()
	combo_queued = false
	current_hit_index = -1
	swing_hit_window_open = false
	if is_on_floor():
		state = State.ATTACK
		combo_step = 1
		sprite.play(GROUND_ATTACKS[0])
	else:
		state = State.ATTACK_AIR
		velocity = Vector2.ZERO
		sprite.play(&"attack_air")


func _start_roll() -> void:
	state = State.ROLL
	roll_direction = -1.0 if sprite.flip_h else 1.0
	roll_time = 0.0
	collision_layer = ROLL_LAYER
	collision_mask = ROLL_MASK
	var frame_count: int = sprite.sprite_frames.get_frame_count(&"roll")
	var anim_speed: float = sprite.sprite_frames.get_animation_speed(&"roll")
	roll_duration = float(frame_count) / anim_speed if anim_speed > 0.0 else 0.6
	sprite.play(&"roll")


func _start_parry() -> void:
	state = State.PARRY
	sprite.play(&"parry")


func _start_counter() -> void:
	state = State.COUNTER
	hit_bodies.clear()
	current_hit_index = -1
	sprite.play(&"attack_sp")


func take_hit(amount: int = 1) -> void:
	if state == State.DEAD or state == State.COUNTER:
		return
	if state == State.PARRY and sprite.frame >= parry_active_frames.x and sprite.frame <= parry_active_frames.y:
		_start_counter()
		return
	health -= amount
	if health <= 0:
		_die()
	else:
		state = State.TAKE_HIT
		combo_step = 0
		attack_hitbox_shape.set_deferred("disabled", true)
		sprite.play(&"take_hit")


func is_dead() -> bool:
	return state == State.DEAD


func _die() -> void:
	state = State.DEAD
	attack_hitbox_shape.set_deferred("disabled", true)
	sprite.play(&"dead")


func _on_attack_hitbox_body_entered(body: Node) -> void:
	if body in hit_bodies:
		return
	if body.is_in_group("enemies") and body.has_method("is_dead") and not body.is_dead():
		hit_bodies.append(body)
		body.take_hit(current_hit_damage)


func _on_animation_finished() -> void:
	match state:
		State.ATTACK:
			combo_step = 0
			combo_queued = false
			state = State.NORMAL
			attack_hitbox_shape.set_deferred("disabled", true)
		State.ROLL:
			state = State.NORMAL
			collision_layer = BODY_LAYER
			collision_mask = BODY_MASK
		State.ATTACK_AIR, State.PARRY, State.COUNTER, State.TAKE_HIT:
			state = State.NORMAL
			attack_hitbox_shape.set_deferred("disabled", true)
		State.DEAD:
			get_tree().reload_current_scene()
