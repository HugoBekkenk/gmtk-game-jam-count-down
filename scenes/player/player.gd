extends CharacterBody2D

@export var speed: float = 100.0
@export var jump_velocity: float = -300.0
@export var gravity: float = 1000.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta

	if is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var direction := Input.get_axis("move_left", "move_right")
	if direction != 0.0:
		velocity.x = direction * speed
		sprite.flip_h = direction < 0.0
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed)

	var was_on_floor := is_on_floor()
	move_and_slide()
	var just_landed := is_on_floor() and not was_on_floor

	_update_animation(direction, just_landed)


func _update_animation(direction: float, just_landed: bool) -> void:
	if just_landed:
		sprite.play(&"jump_landing")
		return
	if sprite.animation == &"jump_landing" and sprite.is_playing():
		return

	if not is_on_floor():
		if sprite.animation != &"jump":
			sprite.play(&"jump")
	elif direction != 0.0:
		sprite.play(&"run")
	else:
		sprite.play(&"idle")
